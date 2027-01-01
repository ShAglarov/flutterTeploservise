import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:teploservice_flutter/management_registry/management_registry_screen.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/screens/incident_list_screen.dart';
import 'package:teploservice_flutter/screens/management_company_list_screen.dart';
import 'package:teploservice_flutter/widgets/house_form_dialog.dart';
import 'package:teploservice_flutter/widgets/management_company_selection_dialog.dart';
import 'package:teploservice_flutter/widgets/map_floating_menu.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/main.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/auth_providers.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/theme_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/account_details_screen.dart';
import 'package:teploservice_flutter/screens/incident_detail_screen.dart';
import 'package:teploservice_flutter/screens/login_screen.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/screens/profile_screen.dart';
import 'package:teploservice_flutter/screens/settings_screen.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/installer_downloads.dart';
import 'package:teploservice_flutter/services/mobile_push_service.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/saved_credentials_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/operator_shortcuts.dart';

class _Sync extends Fake implements SyncService, DataSyncService {
  int applied = 0;
  @override
  Future<void> applyCommittedScopes(
    Set<String> scopes, {
    required bool recovery,
    Map<String, Set<String>> entityIds = const {},
    int? actionHead,
    bool gisAppealImport = false,
    bool Function()? liveSession,
  }) async {
    applied++;
  }

  @override
  Future<void> start() async {}
  @override
  Future<void> incrementalSync() async {}
}

class _Push extends Fake implements MobilePushService {
  @override
  Stream<int> get foregroundIncidentIds => const Stream.empty();
  final opens = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  @override
  Stream<Map<String, dynamic>> get notificationOpens => opens.stream;
  @override
  void start() {}
  @override
  void cancel() {}
}

class _Replay extends RealtimeTransport {
  _Replay() : super(() => 17);
  final connected = Completer<void>();
  late ApplyChanges apply;
  @override
  void bind(ApplyChanges apply, {PriorityRefresh? onPriority}) {
    this.apply = apply;
  }
}

class _Recovery extends Fake implements QueueAuthorization {
  final release = Completer<bool>();
  bool started = false;
  @override
  Future<bool> authorizeRecovery() {
    started = true;
    return release.future;
  }
}

class _Socket extends Fake implements RealtimeService {
  final force = StreamController<String>.broadcast(sync: true);
  @override
  Stream<String> get onForceLogout => force.stream;
  @override
  Stream<Map<String, dynamic>> get onLocationPolicyChanged =>
      const Stream.empty();
  @override
  Stream<Map<String, dynamic>> get onPermissionUpdate => const Stream.empty();
  @override
  Stream<void> get onReconnect => const Stream.empty();
  @override
  _Replay? transport;
  @override
  Future<void> connect() async {
    await transport?.connected.future;
  }
  @override
  void disconnect() {}
}

class _Storage extends Fake implements SecureStorageService {
  Completer<void>? release;
  @override
  Future<void> clearAuthData() async {
    if (release != null) await release!.future;
  }
}

class _Rights extends PermissionStateNotifier {
  final response = Completer<bool>();
  int verifications = 0;
  @override
  Future<bool> verifyAfterChange() {
    verifications++;
    return response.future;
  }

  @override
  PermissionSnapshot build() => const PermissionSnapshot(isLoaded: true);
  Completer<void>? loaded;
  int checks = 0;
  @override
  Future<void> ensureLoaded() async {
    checks++;
    if (loaded != null) await loaded!.future;
  }

  void routes({required bool loaded}) => state = PermissionSnapshot(
    isLoaded: loaded,
    permissions: const {
      'incident.read': true,
      'incident_comment.read': true,
      'management_company.read': true,
      'saved_location.create': true,
      'finance.read': true,
    },
  );

  void grant() => state = const PermissionSnapshot(
    isLoaded: true,
    version: 2,
    permissions: {'incident.read': true},
  );
}

class _Theme extends ThemeController {
  @override
  ThemePreference build() => ThemePreference.light;
  void dark() => state = ThemePreference.dark;
}

class _Worker extends Fake implements SyncWorker {
  @override
  void start({bool syncImmediately = true}) {}
  @override
  void stop() {}
}

class _Outbox extends Fake implements OutboxSyncService {
  @override
  void start({bool syncImmediately = true}) {}
  @override
  void stop() {}
}

class _Schedule extends Fake implements IncidentScheduleManager {}

class _Unread extends UnreadCountsNotifier {
  @override
  Map<int, int> build() => {};
  @override
  Future<void> fetchAll() async {
    refreshes++;
  }

  int refreshes = 0;
}

class _NoSavedAccounts extends SavedCredentialsService {
  @override
  Future<List<SavedCredential>> getAll() async => [];
}

class _Auth extends Auth {
  @override
  AuthState build() => AuthState(status: AuthStatus.authenticated);
  int logouts = 0;
  bool forced = false;
  Completer<void>? release;
  @override
  Future<void> logout({bool clearOfflineVault = false}) async {
    logouts++;
    forced = clearOfflineVault;
    if (forced) await ref.read(secureStorageServiceProvider).clearAuthData();
    state = AuthState(status: AuthStatus.unauthenticated);
    if (release != null) await release!.future;
  }

  void signIn() => state = AuthState(status: AuthStatus.authenticated);
  void refresh() => state = state.copyWith(organizationName: 'Обновление');
}

class _Owner extends OfflineIdentityNotifier {
  @override
  OfflineIdentity build() => (org: 17, user: 8, suffix: '_8', folder: 'test_8');
  void change(OfflineIdentity next) => state = next;
}

const _title = 'ЛС 401 · предыдущий сотрудник';

class _Fixture {
  final auth = _Auth();
  final socket = _Socket();
  final push = _Push();
  final storage = _Storage();
  final rights = _Rights();
  final theme = _Theme();
  final owner = _Owner();
  final sync = _Sync();
  late final ProviderContainer scope;
  late final NavigatorState initial;
  Future<void> start(
    WidgetTester t, {
    bool routes = false,
    bool offline = true,
    _Recovery? recovery,
  }) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1240, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final server = ServerManagerNotifier(
      read: (_) async => null,
      write: (_, _) async {},
      onServerSwitch: () async {},
    );
    await server.addServer('Тест', 'https://example.invalid');
    final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          if (routes && request.path == '/management-companies/') {
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: [
                  {'id': 'local-company:5', 'name': 'Локальный черновик'},
                  {
                    'id': '9f827b30-5b58-40b8-8ee8-d517e1eb425e',
                    'name': 'УК Озеро',
                  },
                  {
                    'id': '98b4d2a7-c079-4660-b841-724b04d8fa1a',
                    'name': 'УК Берег',
                  },
                ],
              ),
            );
            return;
          }
          handler.reject(
            DioException.connectionError(
              requestOptions: request,
              reason: 'Offline fixture',
            ),
          );
        },
      ),
    );
    addTearDown(socket.force.close);
    addTearDown(push.opens.close);
    addTearDown(dio.close);
    scope = ProviderContainer.test(
      overrides: [
        if (routes) currentOrganizationProvider.overrideWithBuild((_, _) => 17),
        if (routes)
          currentOrganizationFunctionProvider.overrideWithBuild(
            (_, _) => OrganizationFunction.uk,
          ),
        dioProvider.overrideWithValue(dio),
        dataSyncServiceProvider.overrideWithValue(sync),
        syncServiceProvider.overrideWithValue(sync),
        mobilePushServiceProvider.overrideWithValue(push),
        realtimeServiceProvider.overrideWithValue(socket),
        secureStorageServiceProvider.overrideWithValue(storage),
        serverReachabilityProvider.overrideWithBuild(
          (_, _) => ServerReachability.unreachable,
        ),
        authProvider.overrideWith(() => auth),
        offlineIdentityProvider.overrideWith(() => owner),
        serverManagerProvider.overrideWithValue(server),
        savedCredentialsServiceProvider.overrideWithValue(_NoSavedAccounts()),
        installerDownloadsProvider.overrideWith(
          (_) async => const InstallerDownloads(windows: null, android: null),
        ),
        themeControllerProvider.overrideWith(() => theme),
        syncWorkerProvider.overrideWithValue(_Worker()),
        if (recovery != null) queueAuthorizationProvider.overrideWithValue(recovery),
        outboxSyncServiceProvider.overrideWithValue(_Outbox()),
        outboxSummaryProvider.overrideWith(
          (_) => Stream.value(const OutboxSummary()),
        ),
        outboxActiveItemsProvider.overrideWith((_) => Stream.value(const [])),
        outboxSyncActivityProvider.overrideWith(
          (_) => Stream.value(const OutboxSyncActivity()),
        ),
        effectiveConnectionStatusProvider.overrideWithValue(
          ConnectionStatus.online,
        ),
        permissionStateProvider.overrideWith(() => rights),
        isOfflineProvider.overrideWithValue(offline),
        appUpdateVersionProvider.overrideWithValue(null),
        registryMapProvider.overrideWithValue(
          RegistryMapSnapshot({
            'date': '2026-03-01',
            'revision': routes ? 0 : 1,
            'items': [],
          }),
        ),
        mapDataProvider.overrideWithBuild((_, _) => MapDataState()),
        allIncidentsProvider.overrideWith((_) => Stream.value(const [])),
        unreadCountsProvider.overrideWith(_Unread.new),
        usersWithPresenceProvider.overrideWithBuild((_, _) => UsersState()),
        pendingCountsProvider.overrideWith(
          (_) => Stream.value(const PendingCounts()),
        ),
        syncActivityProvider.overrideWith(
          (_) => Stream.value(const SyncActivity(isSyncing: false)),
        ),
        incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
        resolvedMapTileSourceProvider.overrideWithValue(
          const MapTileConfig(
            urlTemplate: 'https://example.invalid/{z}/{x}/{y}.png',
          ),
        ),
        currentUserProvider.overrideWith(
          (_) async => APIUserResponse(
            id: 1,
            username: 'operator',
            email: 'operator@example.test',
            lastName: 'Тест',
            firstName: 'Оператор',
            role: UserRole.admin,
            isActive: true,
            createdAt: '2026-01-01T00:00:00Z',
          ),
        ),
      ],
    );
    await t.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const MyApp()),
    );
    await t.pumpAndSettle();
    initial = Navigator.of(
      t.element(find.byType(MapScreen)),
      rootNavigator: true,
    );
    if (routes) return;
    unawaited(
      initial.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              const AccountDetailsScreen(accountId: 401, accountTitle: _title),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(AccountDetailsScreen), findsOneWidget);
    expect(find.textContaining(_title), findsOneWidget);
  }

  Future<void> palette(WidgetTester t, String page) async {
    t.widget<OperatorShortcuts>(find.byType(OperatorShortcuts)).openPalette();
    await t.pumpAndSettle();
    await t.tap(find.text(page).first);
    await t.pumpAndSettle();
  }
}

void main() {
  for (final (change, allowed, draining) in [
    ('system', true, true),
    ('user_permission', false, true),
    ('user_permission', true, false),
  ]) {
    testWidgets('Профиль при $change · права=$allowed, восстановление=$draining', (t) async {
      final f = _Fixture();
      final replay = _Replay();
      f.socket.transport = replay;
      final recovery = _Recovery();
      await f.start(t, routes: true, offline: false, recovery: recovery);
      expect(recovery.started, isTrue);
      if (!draining) {
        recovery.release.complete(false);
        await t.pumpAndSettle();
      }
      final initial = f.scope.read(currentUserProvider.future);
      final result = replay.apply(
        {change},
        recovery: true,
        entityIds: const {},
        actionHead: null,
      );
      final checked = expectLater(result, allowed ? completes : throwsStateError);
      await t.pumpAndSettle();
      final whileChecking = f.scope.read(currentUserProvider.future);
      expect(f.sync.applied, 0);
      f.rights.response.complete(allowed);
      await t.pumpAndSettle();
      await checked;
      if (draining) recovery.release.complete(false);
      await t.pumpAndSettle();
      final after = f.scope.read(currentUserProvider.future);
      // Не запускать начальную загрузку карты после проверки очередей.
      await t.pumpWidget(const SizedBox.shrink());
      replay.connected.complete();
      await t.pump();
      expect(f.rights.verifications, 1);
      expect(f.sync.applied, allowed ? 1 : 0);
      expect(whileChecking, draining ? isNot(same(initial)) : same(initial));
      expect(after, draining ? same(whileChecking) : isNot(same(initial)));
    });
  }

  testWidgets('С правом создания дома без сети карта объясняет, что нужна связь', (t) async {
    final f = _Fixture();
    await f.start(t, routes: true);
    f.rights.routes(loaded: true);
    await t.pumpAndSettle();
    final map = t.getRect(find.byType(FlutterMap));
    await t.longPressAt(Offset(map.center.dx, map.top + map.height * .3));
    await t.pumpAndSettle();
    expect(find.byType(HouseFormDialog), findsNothing);
    expect(find.text('Для создания дома нужна связь с сервером.'), findsOneWidget);
  });

  testWidgets(
    'Рабочие входы с карты. Журнал, реестр, локальный фильтр выбора УК в новом доме',
    (t) async {
      final f = _Fixture();
      await f.start(t, routes: true, offline: false);
      expect(f.initial.canPop(), false);
      List<MapMenuEntry> menu() =>
          t.widget<MapFloatingMenu>(find.byType(MapFloatingMenu)).entries;
      f.rights.routes(loaded: false);
      await t.pumpAndSettle();
      expect(menu().where((e) => e.label == 'Доходы и расходы'), isEmpty);
      expect(find.text('Инциденты'), findsNothing);
      f.rights.routes(loaded: true);
      await t.pumpAndSettle();
      expect(menu().where((e) => e.label == 'Доходы и расходы'), hasLength(1));
      await t.tap(find.text('Инциденты').first);
      await t.pumpAndSettle();
      expect(find.byType(IncidentListScreen), findsOneWidget);
      final counts = f.scope.read(unreadCountsProvider.notifier) as _Unread;
      final before = counts.refreshes;
      f.initial.pop();
      await t.pumpAndSettle();
      expect(counts.refreshes, greaterThan(before));
      menu().singleWhere((e) => e.label == 'Настройки').onTap!();
      await t.pumpAndSettle();
      await t.enterText(find.byType(EditableText).first, 'реестр лицензий');
      await t.pumpAndSettle();
      await t.tap(find.text('Управляющие компании', findRichText: true).first);
      await t.pumpAndSettle();
      expect(find.byType(ManagementRegistryScreen), findsOneWidget);
      expect(
        find.byType(ManagementCompanyListScreen, skipOffstage: false),
        findsNothing,
      );
      f.initial.popUntil((r) => r.isFirst);
      await t.pumpAndSettle();
      // The bottom sheet initially covers the lower half of the map.
      final map = t.getRect(find.byType(FlutterMap));
      await t.longPressAt(Offset(map.center.dx, map.top + map.height * .3));
      await t.pumpAndSettle();
      expect(find.byType(HouseFormDialog), findsOneWidget);
      final field = find.text('Локальная УК / УО');
      await t.ensureVisible(field);
      await t.pumpAndSettle();
      await t.tap(field);
      await t.pumpAndSettle();
      expect(find.byType(ManagementCompanySelectionDialog), findsOneWidget);
      expect(find.text('Локальный черновик'), findsNothing);
      expect(find.text('УК Берег'), findsOneWidget);
      await t.enterText(
        find.descendant(
          of: find.byType(ManagementCompanySelectionDialog),
          matching: find.byType(EditableText),
        ),
        'озеро',
      );
      await t.pumpAndSettle();
      expect(find.text('УК Берег'), findsNothing);
      await t.tap(find.text('УК Озеро'));
      await t.pumpAndSettle();
      expect(find.byType(ManagementCompanySelectionDialog), findsNothing);
      expect(
        find.descendant(
          of: find.byType(HouseFormDialog),
          matching: find.text('УК Озеро'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('Профиль из палитры над ЛС. Выход удаляет историю карты', (
    t,
  ) async {
    final f = _Fixture();
    await f.start(t);
    await f.palette(t, 'Профиль');
    expect(find.byType(ProfileScreen), findsOneWidget);
    await t.tap(find.text('Выйти'));
    await t.pumpAndSettle();
    await t.tap(find.text('Отмена'));
    await t.pumpAndSettle();
    expect(f.auth.logouts, 0);
    expect(
      find.byType(AccountDetailsScreen, skipOffstage: false),
      findsOneWidget,
    );
    expect(await f.initial.maybePop(), true);
    await t.pumpAndSettle();
    expect(find.textContaining(_title), findsOneWidget);
    await f.palette(t, 'Профиль');
    await t.tap(find.text('Выйти'));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Выйти')),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(f.auth.logouts, 1);
    expect(f.initial.mounted, false);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(
      find.byType(AccountDetailsScreen, skipOffstage: false),
      findsNothing,
    );
    expect(find.textContaining(_title, skipOffstage: false), findsNothing);
    expect(
      await Navigator.of(t.element(find.byType(LoginScreen))).maybePop(),
      false,
    );
  });

  testWidgets(
    'Старое подтверждение до перестроения карты не завершает новый сеанс',
    (t) async {
      final f = _Fixture();
      await f.start(t);
      await f.palette(t, 'Профиль');
      await t.tap(find.text('Выйти'));
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      f.owner.change((org: 17, user: 18, suffix: '_18', folder: 'test_18'));
      f.initial.pop(true);
      await t.idle();
      expect(f.auth.logouts, 0);
      await t.pumpAndSettle();
      await t.pump(const Duration(milliseconds: 100));
      expect(f.initial.mounted, false);
      expect(Navigator.of(t.element(find.byType(MapScreen))).canPop(), false);
    },
  );

  testWidgets('Вложенный экран и диалог закрываются по force_logout', (
    t,
  ) async {
    final f = _Fixture();
    await f.start(t);
    unawaited(
      f.initial.push(
        MaterialPageRoute<void>(
          builder: (_) => Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Вложенная страница')),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    unawaited(
      showDialog<void>(
        context: t.element(find.text('Вложенная страница')),
        builder: (_) =>
            const AlertDialog(content: Text('Старое подтверждение')),
      ),
    );
    await t.pumpAndSettle();
    f.storage.release = Completer<void>();
    f.socket.force.add('blocked');
    await t.pump();
    expect(f.initial.mounted, false);
    expect(
      find.text('Старое подтверждение', skipOffstage: false),
      findsNothing,
    );
    expect(find.byType(MapScreen, skipOffstage: false), findsNothing);
    f.storage.release!.complete();
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(f.auth.forced, true);
    expect(f.initial.mounted, false);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(Dialog, skipOffstage: false), findsNothing);
    expect(find.text('Вложенная страница', skipOffstage: false), findsNothing);
    expect(
      find.byType(AccountDetailsScreen, skipOffstage: false),
      findsNothing,
    );
    expect(
      await Navigator.of(t.element(find.byType(LoginScreen))).maybePop(),
      false,
    );
  });

  testWidgets('Окончание принудительного выхода не закрывает новый сеанс', (
    t,
  ) async {
    final f = _Fixture();
    await f.start(t);
    f.auth.release = Completer<void>();
    f.socket.force.add('blocked');
    await t.idle();
    expect(f.auth.logouts, 1);
    expect(f.auth.forced, true);
    f.auth.signIn();
    await t.pumpAndSettle();
    expect(f.initial.mounted, false);
    final next = Navigator.of(t.element(find.byType(MapScreen)));
    unawaited(
      next.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Новый документ')),
        ),
      ),
    );
    f.auth.release!.complete();
    await t.pumpAndSettle();
    expect(f.auth.logouts, 1);
    expect(find.text('Новый документ'), findsOneWidget);
  });

  testWidgets(
    'Очистка арендатора во время выхода не перезапускает карту и синхронизацию',
    (t) async {
      final f = _Fixture();
      await f.start(t);
      final gate = f.scope.read(backgroundProcessGateProvider);
      gate.transitionTo(BackgroundProcessMode.transitioning);
      await TenantService.clear();
      await t.pump();
      expect(f.initial.mounted, false);
      expect(gate.mode, BackgroundProcessMode.transitioning);
      expect(find.byType(MapScreen, skipOffstage: false), findsNothing);
      expect(find.byType(OperatorShortcuts), findsNothing);
      gate.transitionTo(BackgroundProcessMode.login);
      await f.auth.logout();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        await Navigator.of(t.element(find.byType(LoginScreen))).maybePop(),
        false,
      );
    },
  );

  testWidgets(
    'Настройки из палитры и повторный вход между кадрами, поздний logout не закрывает новую форму',
    (t) async {
      final f = _Fixture();
      await f.start(t);
      await f.palette(t, 'Настройки');
      expect(find.byType(SettingsScreen), findsOneWidget);
      final logout = find.text('Выйти из аккаунта');
      await t.scrollUntilVisible(
        logout,
        400,
        scrollable: find
            .descendant(
              of: find.byKey(
                const PageStorageKey<String>('settings_main_list'),
              ),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await t.pumpAndSettle();
      await t.tap(logout);
      await t.pumpAndSettle();
      f.auth.release = Completer<void>();
      await t.tap(
        find.descendant(of: find.byType(Dialog), matching: find.text('Выйти')),
      );
      await t.idle();
      expect(f.auth.logouts, 1);
      f.auth.signIn();
      await t.pumpAndSettle();
      expect(f.initial.mounted, false);
      expect(
        find.byType(AccountDetailsScreen, skipOffstage: false),
        findsNothing,
      );
      final next = Navigator.of(t.element(find.byType(MapScreen)));
      expect(next.canPop(), false);
      unawaited(
        next.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Новая форма')),
          ),
        ),
      );
      f.auth.release!.complete();
      await t.pumpAndSettle();
      expect(find.text('Новая форма'), findsOneWidget);
      expect(await next.maybePop(), true);
      await t.pumpAndSettle();
      expect(next.canPop(), false);
    },
  );

  testWidgets(
    'Смена пользователя, организации или сервера меняет состояние карты и весь стек',
    (t) async {
      final f = _Fixture();
      await f.start(t);
      final map = t.state(find.byType(MapScreen, skipOffstage: false));
      f.owner.change((org: 17, user: 18, suffix: '_18', folder: 'test_18'));
      await t.pumpAndSettle();
      expect(map.mounted, false);
      expect(f.initial.mounted, false);
      expect(find.textContaining(_title, skipOffstage: false), findsNothing);
      for (final owner in [
        (org: 17, user: 18, suffix: '_18', folder: 'test_new_server'),
        (org: 19, user: 18, suffix: '_18', folder: 'test_new_org'),
      ]) {
        final current = Navigator.of(t.element(find.byType(MapScreen)));
        unawaited(
          current.push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Документ')),
            ),
          ),
        );
        await t.pumpAndSettle();
        f.owner.change(owner);
        await t.pumpAndSettle();
        await t.pump(const Duration(milliseconds: 100)); // Local tile cache.
        expect(current.mounted, false);
        expect(find.text('Документ', skipOffstage: false), findsNothing);
        expect(Navigator.of(t.element(find.byType(MapScreen))).canPop(), false);
      }
    },
  );

  testWidgets(
    'Обновление авторизации без выхода, права, тема и офлайн сохраняют стек',
    (t) async {
      final f = _Fixture();
      await f.start(t);
      f.auth.refresh();
      f.rights.grant();
      f.theme.dark();
      final gate = f.scope.read(backgroundProcessGateProvider);
      gate.transitionTo(BackgroundProcessMode.active);
      gate.transitionTo(BackgroundProcessMode.offline);
      await t.pumpAndSettle();
      expect(f.initial.mounted, true);
      expect(find.byType(AccountDetailsScreen), findsOneWidget);
      expect(
        Navigator.of(t.element(find.byType(AccountDetailsScreen))),
        same(f.initial),
      );
    },
  );

  testWidgets(
    'Запоздалый push и старая палитра после повторного входа с теми же ID',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      await TenantService.setOrganization(17);
      addTearDown(TenantService.clear);
      final f = _Fixture();
      await f.start(t);
      final oldPalette = t
          .widget<OperatorShortcuts>(find.byType(OperatorShortcuts))
          .openPalette;
      f.rights.grant();
      f.rights.loaded = Completer<void>();
      f.push.opens.add({
        'type': 'incident_created',
        'incident_id': 55,
        'recipient_ids': [8],
        'organization_id': 17,
        'action_user_id': 3,
      });
      await t.idle();
      // Only the Android test target has a mobile push listener. Web shares
      // the same guard for delayed palette actions.
      expect(f.push.opens.hasListener, !kIsWeb);
      expect(f.rights.checks, kIsWeb ? 0 : 1);
      await TenantService.setOrganization(17);
      await t.pumpAndSettle();
      expect(f.initial.mounted, false);
      final next = Navigator.of(t.element(find.byType(MapScreen)));
      oldPalette();
      f.rights.loaded!.complete();
      await t.pumpAndSettle();
      expect(find.byType(Dialog, skipOffstage: false), findsNothing);
      expect(next.canPop(), false);
      expect(
        find.byType(IncidentDetailScreen, skipOffstage: false),
        findsNothing,
      );
      expect(find.textContaining(_title, skipOffstage: false), findsNothing);
    },
  );
}
