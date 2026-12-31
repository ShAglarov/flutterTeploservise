import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show TileProvider;
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:teploservice_flutter/providers/cached_tile_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/main.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/auth_providers.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/account_deletion_screen.dart';
import 'package:teploservice_flutter/screens/account_details_screen.dart';
import 'package:teploservice_flutter/screens/benefits_screen.dart';
import 'package:teploservice_flutter/screens/login_screen.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/screens/profile_screen.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/installer_downloads.dart';
import 'package:teploservice_flutter/services/mobile_push_service.dart';
import 'package:teploservice_flutter/services/offline_auth_vault_service.dart';
import 'package:teploservice_flutter/services/offline_cache_service.dart';
import 'package:teploservice_flutter/services/offline_tile_warmer.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_cache_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/services/work_location_service.dart';
import 'package:teploservice_flutter/utils/constants.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';

import 'offline/fake_adapter.dart';

const _a = 'http://127.0.0.1:18001/api/v1';
const _b = 'http://127.0.0.1:18002/api/v1';
const _account = 'ЛС 007';
const _reviewKey = 'F01-A-7-review';
const _key = 'F01-A-7-message';
const _search = Key('operator_search');

String _token(int id) =>
    'test.${base64Url.encode(utf8.encode(jsonEncode({'sub': '$id', 'exp': 4102444800})))}.local';

Map<String, dynamic> _profile(int id, {bool edit = true}) => {
  'id': id,
  'organization_id': 5,
  'organization_function': 'uk',
  'username': 'employee$id',
  'email': 'test@example.invalid',
  'role': 'OPERATOR',
  'is_active': true,
  'can_edit_offline': edit,
  'created_at': '2026-01-01T00:00:00Z',
};

// Меняем адаптер после каждого переключения, сохраняя цепочку
// перехватчиков реального клиента Dio.
class _Api extends FakeAdapter {
  bool revoked = false;
  Completer<void>? rights;
  Completer<void>? profile;
  final probes = <String>[];
  Completer<bool>? probe;

  Future<bool> ping() {
    probes.add(AppConstants.baseUrl);
    return probe?.future ?? Future.value(true);
  }

  _Api() {
    int user(RequestOptions r) => r.baseUrl == _a ? 7 : 8;
    on(
      'GET',
      '/api/v1/locations/count',
      (_) => const FakeReply(200, {'count': 0}),
    );
    on(
      'GET',
      '/api/v1/heating-network/full',
      (_) => const FakeReply(200, {'nodes': [], 'segments': []}),
    );
    on(
      'POST',
      '/api/v1/auth/login',
      (r) => FakeReply(200, {
        'access_token': _token(user(r)),
        'refresh_token': user(r) == 7 ? null : 'local-b',
        'token_type': 'bearer',
        'organization_id': 5,
        'organization_function': 'uk',
      }),
    );
    on(
      'GET',
      '/api/v1/users/me',
      (r) => FakeReply(200, _profile(user(r), edit: user(r) == 7 && !revoked)),
    );
    on(
      'GET',
      '/api/v1/permissions/me',
      (r) => FakeReply(200, {
        'version': user(r) == 7 ? (revoked ? 2 : 1) : 3,
        'permissions': {
          'account.read': user(r) == 7,
          'account.create': user(r) == 7 && !revoked,
          'heating_network.read': false,
          'heating_network.write': false,
          'incident.read': true,
          'incident.create': true,
          'incident_comment.create': true,
          'incident_comment.read': true,
        },
      }),
    );
    for (final path in [
      '/auth/logout',
      '/auth/session-event',
      '/users/me/delete',
    ]) {
      on('POST', '/api/v1$path', (_) => const FakeReply(200, {}));
    }
    on(
      'GET',
      '/api/v1/accounts/',
      (_) => const FakeReply(200, [
        {'id': 42, 'account_number': '007', 'fio': 'Тест'},
      ]),
    );
    on(
      'GET',
      '/api/v1/benefits/categories',
      (_) => const FakeReply(200, [
        {'code': 'hero', 'label': 'Герой'},
      ]),
    );
    for (final path in [
      '/gis/details/rooms',
      '/gis/details/bases',
      '/benefits/',
      '/incidents/',
      '/boiler-houses/',
      '/locations/',
      '/users/',
      '/users/active',
      '/chat/unread-counts',
    ]) {
      on('GET', '/api/v1$path', (_) => const FakeReply(200, []));
    }
    on(
      'POST',
      '/api/v1/incidents/',
      (_) => const FakeReply(201, {'id': 75, 'title': 'F01'}),
    );
    on(
      'POST',
      '/api/v1/incidents/75/comments/',
      (r) => FakeReply(200, {
        'id': 81,
        'incident_id': 75,
        'text': 'F01',
        'user_id': 7,
        'created_at': '2026-12-28T12:10:01Z',
        'client_message_id': r.data['client_message_id'],
      }),
    );
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final delay = switch (options.path) {
      '/permissions/me' => rights,
      '/users/me' => profile,
      _ => null,
    };
    final reply = await super.fetch(options, requestStream, cancelFuture);
    if (delay != null) await delay.future;
    return reply;
  }

  Iterable<RequestOptions> sent(String path) =>
      requests.where((r) => r.path == path);
}

class _Storage extends SecureStorageService {
  bool failRemoval = false;
  int failures = 0;
  @override
  Future<void> writeSecret(String key, String value) async {
    if (failRemoval && key == 'offline_auth_vault_v1') {
      failures++;
      throw StateError('Сбой очистки защищённого хранилища');
    }
    await super.writeSecret(key, value);
  }
}

class _Device extends DeviceIdService {
  _Device(super.storage);
  @override
  Future<String> getDeviceId() async => 'test-device';
  @override
  Future<DeviceInfoData> getDeviceInfo() async => const DeviceInfoData(
    deviceType: 'Phone',
    deviceOs: 'test',
    deviceModel: 'test',
    deviceModelId: 'test',
  );
}

class _Socket extends RealtimeService {
  _Socket(super.storage, super.device);
  final nudges = <String>[];
  @override
  Future<void> connect() async {}
  @override
  Future<void> nudgedReconnect({required String reason}) async {
    nudges.add(reason);
  }
  @override
  Future<void> reconnectNow() async {}
}

class _Mobile extends Fake implements MobilePushService {
  final hints = StreamController<int>.broadcast();
  @override
  Stream<int> get foregroundIncidentIds => hints.stream;
  @override
  Stream<Map<String, dynamic>> get notificationOpens => const Stream.empty();
  @override
  void start() {}
  @override
  void cancel() {}
  @override
  Future<void> unregister() async {}
}

class _Location extends Fake implements WorkLocationService {
  @override
  Future<WorkLocationState> status() async => const WorkLocationState();
  @override
  Future<void> disconnect({bool remote = false}) async {}
}

class _Background extends Fake
    implements DataSyncService, SyncService, OfflineCacheService {
  final incidents = <int>[];
  bool Function()? valid;
  @override
  Future<void> refreshNotifiedIncident(int id, {required bool Function() current}) async {
    if (current()) incidents.add(id);
    valid = current;
  }

  @override
  Future<void> start() async {}
  @override
  Future<void> incrementalSync() async {}
  @override
  int get lastWSActionLogId => 0;
  @override
  Future<bool> checkAndFillGap(int? lastWSActionLogId) async => true;
  @override
  Future<bool> tryRefreshLocationDelta() async => false;
  @override
  Future<void> warmCache({bool force = false}) async {}
  @override
  Future<void> warmResilientEssentials() async {}
}

class _Tiles extends Fake implements OfflineTileWarmer {
  @override
  Future<void> warmAroundObjects({bool force = false}) async {}
}

class _Flow {
  _Flow(this.t);
  final WidgetTester t;
  final api = _Api();
  final storage = _Storage();
  final mobile = _Mobile();
  final background = _Background();
  late final _Socket socket;
  final databases = <String, AppDatabase>{};
  late final ProviderContainer scope;
  late final ServerManagerNotifier manager;
  bool offline = false;
  OfflineIdentity get owner => scope.read(offlineIdentityProvider);
  NavigatorState get navigator =>
      Navigator.of(t.element(find.byType(MapScreen, skipOffstage: false)));
  OfflineAuthVaultService get vault => scope.read(offlineAuthVaultProvider);

  Future<void> start() async {
    final original = AppConstants.baseUrl;
    final ws = AppConstants.wsBaseUrl;
    t.view.physicalSize = const Size(1240, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tiles =
        CachedTileProviderManager.instance.tileProvider as CachedTileProvider;
    final blank = InterceptorsWrapper(
      onRequest: (request, handler) {
        handler.resolve(
          Response<List<int>>(
            requestOptions: request,
            data: TileProvider.transparentImage,
            statusCode: 200,
          ),
        );
      },
    );
    tiles.dio.interceptors.add(blank);
    addTearDown(() => tiles.dio.interceptors.remove(blank));
    const connection = MethodChannel('dev.fluttercommunity.plus/connectivity');
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      connection,
      (_) async => [offline ? 'none' : 'wifi'],
    );
    addTearDown(() => messenger.setMockMethodCallHandler(connection, null));
    SharedPreferences.setMockInitialValues({'offline_legacy_owner_5': 7});
    FlutterSecureStorage.setMockInitialValues({});
    final servers = [
      ServerEntry(id: 'a', name: 'Сервер А', url: _a),
      ServerEntry(id: 'b', name: 'Сервер Б', url: _b),
    ];
    manager = ServerManagerNotifier(
      read: (key) => storage.readSecret('sm_$key'),
      write: (k, v) => storage.writeSecret('sm_$k', v),
      onServerSwitch: () =>
          scope.read(authProvider.notifier).resetForServerSwitch(),
    );
    await storage.writeSecret('sm_ServerManager_Servers', jsonEncode(servers));
    await storage.writeSecret('sm_ServerManager_ActiveServerId', 'a');
    await manager.init();
    void syncUrl() {
      AppConstants.baseUrl = manager.state.currentBaseUrl;
      AppConstants.wsBaseUrl = manager.state.currentWsBaseUrl;
    }

    syncUrl();
    manager.addListener(syncUrl);
    final device = _Device(storage);
    socket = _Socket(storage, device);
    addTearDown(mobile.hints.close);
    scope = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        serverManagerProvider.overrideWithValue(manager),
        secureStorageServiceProvider.overrideWithValue(storage),
        deviceIdServiceProvider.overrideWithValue(device),
        serverReachabilityProvider.overrideWith(
          () =>
              ServerReachabilityNotifier(api.ping, () => t.binding.clock.now()),
        ),
        noNetworkInterfaceProvider.overrideWith((_) => offline),
        databaseProvider.overrideWith((ref) {
          final identity = ref.watch(offlineIdentityProvider);
          return databases.putIfAbsent(
            identity.folder,
            () => AppDatabase.forTesting(NativeDatabase.memory()),
          );
        }),
        realtimeServiceProvider.overrideWithValue(socket),
        mobilePushServiceProvider.overrideWithValue(mobile),
        workLocationServiceProvider.overrideWith((_) => _Location()),
        syncServiceProvider.overrideWithValue(background),
        dataSyncServiceProvider.overrideWithValue(background),
        offlineCacheServiceProvider.overrideWithValue(background),
        offlineTileWarmerProvider.overrideWithValue(_Tiles()),
        appUpdateVersionProvider.overrideWithValue(null),
        installerDownloadsProvider.overrideWith(
          (_) async => const InstallerDownloads(windows: null, android: null),
        ),
        registryMapProvider.overrideWithValue(
          RegistryMapSnapshot({
            'date': '2026-03-01',
            'revision': 1,
            'items': [],
          }),
        ),
        resolvedMapTileSourceProvider.overrideWithValue(
          const MapTileConfig(
            urlTemplate: 'http://127.0.0.1:18001/{z}/{x}/{y}.png',
          ),
        ),
      ],
    );
    addTearDown(() async {
      scope.dispose();
      socket.dispose();
      manager.dispose();
      for (final db in databases.values) {
        await db.close();
      }
      await UserCacheService.clear();
      await TenantService.clear();
      OfflineIdentityNotifier.attachmentScope = 'guest';
      AppConstants.baseUrl = original;
      AppConstants.wsBaseUrl = ws;
    });
    scope.listen(
      dioProvider,
      (_, dio) => dio.httpClientAdapter = api,
      fireImmediately: true,
    );
    // Холодный старт с действующим токеном и профилем автономного входа.
    await storage.saveAccessToken(_token(7));
    await storage.saveRefreshToken('local-a');
    await TenantService.setOrganization(
      5,
      organizationFunction: OrganizationFunction.uk,
    );
    final user = APIUserResponse.fromJson(_profile(7));
    await UserCacheService.saveUser(user);
    await UserCacheService.preload();
    await vault.saveOnlineLogin(
      serverBaseUrl: _a,
      username: user.username,
      password: 'test-a',
      accessToken: _token(7),
      refreshToken: 'local-a',
      organizationId: 5,
      organizationFunction: 'uk',
    );
    await vault.updateUserProfile(serverBaseUrl: _a, user: user);
    await t.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const MyApp()),
    );
    await frames();
    expect(find.byType(MapScreen), findsOneWidget);
    expect(owner.user, 7);
    expect(owner.org, 5);
    expect(navigator.canPop(), false);
  }

  Future<void> frames() async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 100));
  }

  Future<void> tap(Finder item) async {
    await t.ensureVisible(item);
    await t.pump();
    await t.tap(item);
    await frames();
  }

  Future<void> revokeOnResume() async {
    final nav = navigator;
    unawaited(
      nav.push(MaterialPageRoute<void>(builder: (_) => const BenefitsScreen())),
    );
    await frames();
    await tap(
      find.byWidgetPredicate(
        (w) => w is IosCircleIconButton && w.tooltip == 'Добавить льготу',
      ),
    );
    await tap(find.text('Выберите ЛС'));
    await tap(find.textContaining('ЛС: 007'));
    await tap(find.byType(DropdownButtonFormField<String>));
    await tap(find.text('Герой').last);
    final stale = t
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Создать'))
        .onPressed!;
    final checks = api.sent('/permissions/me').length;
    final pings = api.probes.length;
    final lifecycle = t.binding.handleAppLifecycleStateChanged;
    lifecycle(AppLifecycleState.inactive);
    lifecycle(AppLifecycleState.hidden);
    lifecycle(AppLifecycleState.paused);
    await t.pump(const Duration(seconds: 6));
    api.revoked = true;
    api.rights = Completer<void>();
    lifecycle(AppLifecycleState.hidden);
    lifecycle(AppLifecycleState.inactive);
    lifecycle(AppLifecycleState.resumed);
    await frames();
    expect(api.probes.length, greaterThan(pings));
    expect(api.sent('/permissions/me').length, checks + 1);
    expect(scope.read(queueAuthorizationProvider).canSend, isFalse);
    api.rights!.complete();
    api.rights = null;
    await frames();
    expect(scope.read(permissionStateProvider).version, 2);
    expect(scope.read(canEditOfflineProvider), isFalse);
    expect(find.text('Создание недоступно'), findsOneWidget);
    stale();
    await frames();
    expect(api.sent('/benefits/').where((r) => r.method == 'POST'), isEmpty);
    expect(
      await scope.read(syncRepositoryProvider).getPendingChanges(),
      isEmpty,
    );
    final unsent = await scope
        .read(offlineOutboxRepositoryProvider)
        .getUnsyncedForOrganization(5, userId: 7);
    expect(unsent.single.idempotencyKey, _reviewKey);
    expect(unsent.single.status, OutboxStatus.failedNeedsReview);
    await tap(find.text('Закрыть'));
    nav.pop();
    await frames();
    expect(navigator, same(nav));
  }

  Future<void> logout() async {
    final old = navigator;
    await tap(find.text('Выйти'));
    expect(find.text('Открыть очередь'), findsOneWidget);
    expect(
      find.textContaining('Операций в очереди отправки — 1'),
      findsOneWidget,
    );
    expect(find.text('Отмена').hitTestable(), findsOneWidget);
    await tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Выйти')),
    );
    expect(old.mounted, isFalse);
    await signedOut();
  }

  Future<void> signedOut() async {
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(ProfileScreen, skipOffstage: false), findsNothing);
    expect(
      find.byType(AccountDetailsScreen, skipOffstage: false),
      findsNothing,
    );
    expect(find.byType(MapScreen, skipOffstage: false), findsNothing);
    expect(find.textContaining(_account, skipOffstage: false), findsNothing);
    expect(scope.read(authProvider).status, AuthStatus.unauthenticated);
    expect(
      scope.read(backgroundProcessGateProvider).mode,
      BackgroundProcessMode.login,
    );
    expect(owner, OfflineIdentityNotifier.guest);
    expect(UserCacheService.current, isNull);
    expect(await storage.getAccessToken(), isNull);
    expect(await storage.getRefreshToken(), isNull);
    expect(
      await Navigator.of(t.element(find.byType(LoginScreen))).maybePop(),
      isFalse,
    );
  }

  Future<void> login(int id, String password) async {
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(2));
    await t.enterText(fields.first, 'employee$id');
    await t.enterText(fields.last, password);
    await frames();
    expect(
      t
          .widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'ВОЙТИ'))
          .onPressed,
      isNotNull,
    );
    await tap(find.text('ВОЙТИ'));
    await frames();
    expect(
      scope.read(authProvider).status,
      AuthStatus.authenticated,
      reason:
          "loading=${scope.read(authProvider).isLoading}, ${scope.read(authProvider).errorMessage}",
    );
    expect(find.byType(MapScreen), findsOneWidget);
    expect(find.byType(LoginScreen, skipOffstage: false), findsNothing);
    expect(
      find.byType(AccountDetailsScreen, skipOffstage: false),
      findsNothing,
    );
    expect(owner.org, 5);
    expect(owner.user, id);
    expect(navigator.canPop(), isFalse);
    expect(await navigator.maybePop(), isFalse);
  }

  Future<void> deleteAfterStorageFailure() async {
    final old = navigator;
    await palette('', 'Профиль');
    await tap(find.text('Удаление аккаунта'));
    expect(find.byType(AccountDeletionScreen), findsOneWidget);
    await t.enterText(
      find.byKey(const Key('delete_account_password_field')),
      'test-b',
    );
    await tap(find.byKey(const Key('delete_account_ack_checkbox')));
    await tap(find.byKey(const Key('delete_account_submit_btn')));
    storage.failRemoval = true;
    await tap(find.text('Удалить аккаунт'));
    storage.failRemoval = false;
    await frames();
    expect(old.mounted, isFalse);
    expect(
      find.byType(AccountDeletionScreen, skipOffstage: false),
      findsNothing,
    );
    expect(api.sent('/users/me/delete').single.baseUrl, _b);
    expect(storage.failures, 1);
    await signedOut();
    // Новый экземпляр без блокировок в памяти читает то же хранилище.
    final restarted = OfflineAuthVaultService(
      read: storage.readSecret,
      write: storage.writeSecret,
      delete: storage.deleteSecret,
    );
    expect(await restarted.loginDisabled(_b, 'employee8'), isTrue);
    expect(
      (await restarted.verifyOfflineLogin(
        serverBaseUrl: _b,
        username: 'employee8',
        password: 'test-b',
      )).status,
      isNot(OfflineLoginStatus.success),
    );
    expect(
      (await restarted.verifyOfflineLogin(
        serverBaseUrl: _a,
        username: 'employee7',
        password: 'test-a',
      )).status,
      OfflineLoginStatus.success,
    );
  }

  Future<void> palette(String query, String entry) async {
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyK);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await frames();
    if (query.isNotEmpty) {
      await t.enterText(find.byKey(_search), query);
      await frames();
    }
    await tap(find.text(entry).first);
  }
}

void main() {
  testWidgets(
    'F01. Холодный запуск, палитра над ЛС, отзыв на возврате, смена сервера и сотрудника',
    (t) async {
      final f = _Flow(t);
      final api = f.api;
      api.rights = Completer<void>();
      await f.start();
      final scope = f.scope;
      final access = scope.read(queueAuthorizationProvider);
      expect(api.sent('/permissions/me'), isNotEmpty);
      expect(access.canSend, isFalse);
      final repo = scope.read(syncRepositoryProvider);
      final outbox = scope.read(offlineOutboxRepositoryProvider);
      final incident = await repo.saveIncidentOffline(
        create: IncidentCreate(title: 'F01'),
      );
      final message = await outbox.enqueue(
        organizationId: 5,
        userId: 7,
        docId: incident,
        idempotencyKey: _key,
        operationType: OutboxOperationType.incidentChatMessage,
        title: 'F01',
        endpoint: '/incidents/$incident/comments/',
        payload: {'incident_id': incident, 'text': 'F01'},
      );
      // Ещё одна запись уже требует ручного разбора. Она остаётся только у А.
      final review = await outbox.enqueue(
        organizationId: 5,
        userId: 7,
        docId: 75,
        idempotencyKey: _reviewKey,
        operationType: OutboxOperationType.incidentChatMessage,
        title: 'F01',
        endpoint: '/incidents/75/comments/',
        payload: {'incident_id': 75, 'text': 'F01'},
      );
      await outbox.markFailedNeedsReview(
        review.id,
        retryCount: 1,
        lastErrorRu: 'Нужно подтверждение',
      );
      await f.frames();
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      expect((await repo.getPendingChanges()).single.syncStatus, 'pending');
      expect((await outbox.getById(message.id))?.status, OutboxStatus.pending);
      api.rights!.complete();
      api.rights = null;
      await f.frames();
      expect(api.requests.where((r) => r.method == 'POST').map((r) => r.path), [
        '/incidents/',
        '/incidents/75/comments/',
      ]);
      expect(
        api.sent('/incidents/75/comments/').single.headers['Idempotency-Key'],
        _key,
      );
      expect(await repo.getPendingChanges(), isEmpty);
      expect((await outbox.getById(message.id))?.status, OutboxStatus.synced);
      expect(access.canSend, isTrue);
      if (!kIsWeb) {
        // Баннер без нажатия обновляет данные и оставляет текущий экран.
        final initial = f.navigator;
        f.mobile.hints.add(75);
        await f.frames();
        expect(f.background.incidents, [75]);
        expect(f.socket.nudges.where((s) => s == 'incident_push'), hasLength(1));
        expect(f.navigator, same(initial));
        expect(f.navigator.canPop(), isFalse);
        expect(f.background.valid!(), isTrue);
      }
      await f.palette('007', '$_account · Карточка');
      expect(find.byType(AccountDetailsScreen), findsOneWidget);
      final firstOwner = f.owner;
      final db = scope.read(databaseProvider);
      await f.revokeOnResume();
      expect(scope.read(canReadOfflineProvider), isTrue);
      await f.palette('', 'Профиль');
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(
        find.byType(AccountDetailsScreen, skipOffstage: false),
        findsOneWidget,
      );
      scaffoldMessengerKey.currentState!.showSnackBar(
        const SnackBar(
          content: Text('Сообщение владельца А'),
          duration: Duration(minutes: 2),
        ),
      );
      await f.frames();
      expect(find.text('Сообщение владельца А'), findsOneWidget);
      // Ответ первого сервера уже сформирован. Выпускаем его после входа Б.
      final delayed = Completer<void>();
      final reads = api.sent('/users/me').length;
      api.profile = delayed;
      scope.invalidate(currentUserProvider);
      await f.frames();
      expect(api.sent('/users/me').length, reads + 1);
      api.profile = null;
      await f.logout();
      if (!kIsWeb) {
        expect(f.background.valid!(), isFalse);
        expect(f.mobile.hints.hasListener, isFalse);
      }
      expect(access.canSend, isFalse);
      expect(
        find.text('Сообщение владельца А', skipOffstage: false),
        findsNothing,
      );
      final oldPing = Completer<bool>();
      api.probe = oldPing;
      final oldResult = scope
          .read(serverReachabilityProvider.notifier)
          .probeNow(force: true);
      expect(api.probes.last, _a);
      api.probe = null;
      await f.tap(find.text('Сервер А'));
      await f.tap(find.text('Сервер Б'));
      await f.frames();
      expect(await oldResult, isFalse);
      expect(api.probes.last, _b);
      expect(scope.read(dioProvider).options.baseUrl, _b);
      expect(await f.storage.getRefreshToken(), isNull);
      api.profile = Completer<void>();
      await f.login(8, 'test-b');
      final second = f.navigator;
      expect(f.owner.folder, isNot(firstOwner.folder));
      expect(scope.read(databaseProvider), isNot(same(db)));
      expect(
        await scope.read(offlineOutboxRepositoryProvider).getById(message.id),
        isNull,
      );
      expect(
        await scope.read(offlineOutboxRepositoryProvider).getById(review.id),
        isNull,
      );
      oldPing.complete(false);
      delayed.complete();
      await f.frames();
      expect(
        scope.read(serverReachabilityProvider),
        ServerReachability.reachable,
      );
      expect(f.navigator, same(second));
      expect(scope.read(currentUserProvider).isLoading, isTrue);
      expect(UserCacheService.current, isNull);
      expect(scope.read(canReadOfflineProvider), isFalse);
      expect(scope.read(canEditOfflineProvider), isFalse);
      expect(scope.read(queueAuthorizationProvider).canSend, isFalse);
      api.profile!.complete();
      api.profile = null;
      await f.frames();
      expect(scope.read(currentUserProvider).requireValue.id, 8);
      expect(scope.read(queueAuthorizationProvider).canSend, isTrue);
      expect(UserCacheService.current?.id, 8);
      expect((await UserCacheService.getCachedUser())?.id, 8);
      expect(scope.read(permissionStateProvider).version, 3);
      expect(scope.read(canEditOfflineProvider), isFalse);
      expect(await f.storage.getRefreshToken(), 'local-b');
      await f.deleteAfterStorageFailure();
      await f.tap(find.text('Сервер Б'));
      await f.tap(find.text('Сервер А'));
      await f.frames();
      await f.login(7, 'test-a');
      expect(f.owner, firstOwner);
      expect(scope.read(databaseProvider), same(db));
      expect(
        (await scope.read(offlineOutboxRepositoryProvider).getById(message.id))
            ?.idempotencyKey,
        _key,
      );
      expect(await f.storage.getRefreshToken(), isNull);
      final entry = await f.vault.activeEntry(
        serverBaseUrl: _a,
        userId: 7,
        organizationId: 5,
      );
      expect(entry, isNotNull);
      expect(entry!.refreshToken, isNull);
      final preserved = await scope
          .read(offlineOutboxRepositoryProvider)
          .getById(review.id);
      expect(preserved?.idempotencyKey, _reviewKey);
      expect(preserved?.status, OutboxStatus.failedNeedsReview);
      expect(preserved?.retryCount, 1);
      await f.palette('', 'Профиль');
      await f.logout();
      f.offline = true;
      scope.invalidate(noNetworkInterfaceProvider);
      await f.frames();
      final onlineCalls = api.requests.length;
      await f.login(7, 'test-a');
      if (!kIsWeb) {
        f.mobile.hints.add(76);
        await f.frames();
        expect(f.background.incidents, [75]);
      }
      expect(api.requests, hasLength(onlineCalls));
      expect(scope.read(canReadOfflineProvider), isTrue);
      expect(scope.read(canEditOfflineProvider), isFalse);
      expect(
        scope.read(permissionStateProvider).hasPermission('account.create'),
        isFalse,
      );
      expect(await f.storage.getRefreshToken(), isNull);
      expect(scope.read(queueAuthorizationProvider).canSend, isFalse);
      expect(api.sent('/auth/login').map((r) => r.baseUrl), [_b, _a]);
      expect(api.sent('/auth/refresh'), isEmpty);
      expect(api.sent('/incidents/75/comments/'), hasLength(1));
      for (final r in api.requests) {
        expect(r.baseUrl, isIn([_a, _b]));
        final token = r.headers['Authorization'];
        if (r.path == '/auth/login') {
          expect(token, isNull);
          expect(
            r.data['username'],
            r.baseUrl == _a ? 'employee7' : 'employee8',
          );
          expect(
            r.data['password'] == (r.baseUrl == _a ? 'test-a' : 'test-b'),
            isTrue,
          );
        } else {
          expect(
            token == 'Bearer ${_token(r.baseUrl == _a ? 7 : 8)}',
            isTrue,
            reason: r.path,
          );
        }
      }
      debugPrint(
        'F01: пробы ${api.probes.length}, входы ${api.sent('/auth/login').length}, '
        'профиль ${api.sent('/users/me').length}, права ${api.sent('/permissions/me').length}, '
        'удаления ${api.sent('/users/me/delete').length}, '
        'выходы ${api.sent('/auth/logout').length}, $_key → synced, $_reviewKey → ${preserved?.status}',
      );
      await t.pumpWidget(const SizedBox.shrink());
      await f.frames();
      scope.dispose();
      await t.pump(Duration.zero);
    },
  );
}
