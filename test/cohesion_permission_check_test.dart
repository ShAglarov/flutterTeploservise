import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/action_log_list_screen.dart';
import 'package:teploservice_flutter/screens/profile_screen.dart';
import 'package:teploservice_flutter/services/action_log_service.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_auth_vault_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';

const _grant = PermissionSnapshot(
  permissions: {PermissionKey.actionLogRead: true},
  version: 3,
  isLoaded: true,
);

const _server = 'https://test.invalid/api/v1';

class _Owner extends OfflineIdentityNotifier {
  @override
  OfflineIdentity build() => (
    user: 1,
    org: null,
    suffix: '_test',
    folder: '${OfflineIdentityNotifier.serverKey(_server)}_global_1',
  );
}

class _Device extends DeviceIdService {
  _Device() : super(SecureStorageService());

  @override
  Future<String> getDeviceId() async => 'test';

  @override
  Future<DeviceInfoData> getDeviceInfo() async =>
      throw UnsupportedError('device');
}

class _Permissions extends PermissionService {
  _Permissions() : super(Dio());
  var response = Completer<PermissionSnapshot?>();
  var requests = 0;
  @override
  Future<PermissionSnapshot?> loadFromServer() {
    requests++;
    return response.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Permissions remote;
  late OfflineAuthVaultService vault;
  late ProviderContainer container;
  late PermissionStateNotifier rights;
  late RealtimeEventBus bus;
  late Dio dio;

  void setup({bool profile = false}) {
    SharedPreferences.setMockInitialValues({});
    remote = _Permissions();
    final storage = <String, String>{};
    vault = OfflineAuthVaultService(
      read: (key) async => storage[key],
      write: (key, value) async => storage[key] = value,
      delete: (key) async => storage.remove(key),
    );
    bus = RealtimeEventBus();
    dio = Dio();
    container = ProviderContainer.test(
      overrides: [
        offlineIdentityProvider.overrideWith(_Owner.new),
        if (profile) ...[
          deviceIdServiceProvider.overrideWithValue(_Device()),
          isOfflineProvider.overrideWithValue(false),
          currentUserProvider.overrideWith(
            (_) async => APIUserResponse(
              id: 1,
              email: 'test@test.invalid',
              createdAt: '2026-01-01',
              role: UserRole.dispatcher,
              username: 'test',
            ),
          ),
        ],
        permissionServiceProvider.overrideWithValue(remote),
        offlineAuthVaultProvider.overrideWithValue(vault),
        realtimeEventBusProvider.overrideWithValue(bus),
        actionLogServiceProvider.overrideWithValue(ActionLogService(dio)),
      ],
    );
    rights = container.read(permissionStateProvider.notifier);
    addTearDown(bus.dispose);
    addTearDown(dio.close);
  }

  test(
    'Поздний HTTP и снимки без версии не понижают v5 в обоих хранилищах',
    () async {
      setup();
      await vault.saveOnlineLogin(
        serverBaseUrl: _server,
        username: 'test',
        password: 'test',
        accessToken: 'test',
      );
      await vault.updateUserProfile(
        serverBaseUrl: _server,
        user: APIUserResponse(
          id: 1,
          email: 'test@test.invalid',
          createdAt: '2026-01-01',
          role: UserRole.dispatcher,
          username: 'test',
          canEditOffline: true,
        ),
      );
      await rights.restoreSnapshot(_grant);
      final first = rights.verifyFromServer();
      rights.applyDelta({'new': true}, null, 4);
      rights.applyDelta({PermissionKey.actionLogRead: false}, null, 5);
      remote.response.complete(_grant.copyWith(version: 4));
      expect(await first, isFalse);
      rights.applyDelta({PermissionKey.actionLogRead: true}, null, 0);
      remote.response = Completer()..complete(_grant.copyWith(version: 0));
      expect(await rights.verifyFromServer(), isFalse);
      expect(container.read(permissionCheckProvider), PermissionCheck.failed);
      // Запоздалый вызов от другого владельца не меняет активный профиль.
      await vault.updatePermissions(
        _grant,
        owner: OfflineIdentityNotifier.guest,
      );
      await vault.updatePermissions(
        _grant,
        owner: (
          user: 2,
          org: null,
          suffix: '_other',
          folder: '${OfflineIdentityNotifier.serverKey(_server)}_global_2',
        ),
      );
      final offline = await vault.verifyOfflineLogin(
        serverBaseUrl: _server,
        username: 'test',
        password: 'test',
      );
      for (final snapshot in [
        container.read(permissionStateProvider),
        await remote.loadCachedPermissions(),
        offline.permissions,
      ]) {
        expect(snapshot?.version, 5);
        expect(snapshot?.permissions, {
          'new': true,
          PermissionKey.actionLogRead: false,
        });
      }
    },
  );

  test(
    'Завершение проверки старого сеанса не меняет результат нового',
    () async {
      setup();
      final old = rights.verifyFromServer();
      final previous = remote.response;
      await rights.clear();
      remote.response = Completer()..complete(_grant);
      expect(await rights.verifyFromServer(), isTrue);
      previous.complete(null);
      expect(await old, isFalse);
      expect(
        container.read(permissionCheckProvider),
        PermissionCheck.confirmed,
      );
      expect(container.read(permissionStateProvider), same(_grant));
    },
  );

  test('Оборванная сменой сети проверка доступна для повтора', () async {
    setup();
    final pending = rights.verifyFromServer();
    final gate = container.read(backgroundProcessGateProvider);
    gate.transitionTo(BackgroundProcessMode.offline);
    remote.response.complete(_grant);
    expect(await pending, isFalse);
    expect(container.read(permissionCheckProvider), PermissionCheck.failed);
    gate.transitionTo(BackgroundProcessMode.active);
    remote.response = Completer()..complete(_grant);
    expect(await rights.verifyFromServer(), isTrue);
    expect(container.read(permissionCheckProvider), PermissionCheck.confirmed);
  });

  test(
    'Запрос до user_permission не заменяет проверку после события',
    () async {
      setup();
      final old = rights.verifyFromServer();
      final fresh = rights.verifyAfterChange();
      remote.response.complete(_grant);
      remote.response = Completer()
        ..complete(_grant.copyWith(version: 4, permissions: {}));
      expect(await old, isTrue);
      expect(await fresh, isTrue);
      expect(remote.requests, 2);
      expect(container.read(permissionStateProvider).permissions, isEmpty);
    },
  );

  testWidgets(
    'Профиль помечает устаревшие права и позволяет подтвердить тот же снимок',
    (tester) async {
      setup(profile: true);
      await rights.restoreSnapshot(_grant);
      remote.response.complete(null);
      expect(await rights.verifyFromServer(), isFalse);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();
      final warning = find.textContaining(
        'Сохранённые данные могут быть устаревшими',
      );
      expect(warning, findsOneWidget);
      expect(find.text('Просмотр инцидентов'), findsOneWidget);
      remote.response = Completer();
      final button = find.text('Повторить проверку');
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      await tester.pump();
      expect(find.text('Проверяем права…'), findsOneWidget);
      remote.response.complete(_grant.copyWith());
      await tester.pumpAndSettle();
      expect(
        container.read(permissionCheckProvider),
        PermissionCheck.confirmed,
      );
      expect(container.read(permissionStateProvider), same(_grant));
      expect(button, findsNothing);
      expect(warning, findsNothing);
      expect(remote.requests, 2);
    },
  );

  testWidgets('Сторонний 403 скрывает журнал до проверки и сохраняет фильтр', (
    tester,
  ) async {
    setup();
    final filters = <Object?>[];
    final delayedJournal = Completer<void>();
    // Второй подписчик события, как Auth в приложении.
    final listener = bus.appEvents.listen((event) {
      if (event != AppEvent.logout) {
        unawaited(rights.verifyAfterDenial(bus.permissionNotice));
      }
    });
    addTearDown(listener.cancel);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          final logs = request.path == '/action-logs/';
          if (logs) {
            filters.add(request.queryParameters['user_id']);
            if (filters.length == 2) await delayedJournal.future;
          }
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: logs
                  ? [
                      {
                        'id': 42,
                        'user_id': 3,
                        'user_name': 'Автор журнала',
                        'action_type': 'update',
                        'entity_type': 'incident',
                        'entity_id': 7,
                        'timestamp': '2026-12-10T12:15:32+03:00',
                      },
                    ]
                  : request.path == '/action-logs/users'
                  ? []
                  : {},
            ),
          );
        },
      ),
    );
    await rights.restoreSnapshot(_grant);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ActionLogListScreen(initialUserId: 3)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Автор журнала'), findsOneWidget);
    final beforeDenial = rights.verifyFromServer();
    final earlierResponse = remote.response;
    remote.response = Completer();
    bus.fireAppEvent(AppEvent.permissionsStale);
    await tester.pump();
    await tester.pump();
    expect(remote.requests, 2);
    expect(find.text('Автор журнала'), findsNothing);
    earlierResponse.complete(_grant);
    expect(await beforeDenial, isFalse);
    await tester.pump();
    expect(container.read(permissionCheckProvider), PermissionCheck.checking);
    expect(filters, [3]);

    remote.response.complete(_grant.copyWith());
    await tester.pump();
    expect(container.read(permissionCheckProvider), PermissionCheck.confirmed);
    // В Dio запуск цепочки перехватчиков запланирован таймером.
    await tester.pump(const Duration(milliseconds: 1));
    expect(filters, [3, 3]);
    // Второй сторонний отказ во время повторного GET журнала.
    remote.response = Completer();
    bus.fireAppEvent(AppEvent.permissionsStale);
    await tester.pump();
    delayedJournal.complete();
    await tester.pump();
    expect(find.text('Автор журнала'), findsNothing);
    expect(remote.requests, 3);
    remote.response.complete(_grant.copyWith());
    await tester.pumpAndSettle();
    expect(container.read(permissionStateProvider), same(_grant));
    expect(find.text('Автор журнала'), findsOneWidget);
    expect(filters, [3, 3, 3]);

    remote.response = Completer()..complete(null);
    bus.fireAppEvent(AppEvent.permissionsStale);
    await tester.pumpAndSettle();
    expect(find.text('Автор журнала'), findsNothing);
    remote.response = Completer()
      ..complete(_grant.copyWith(version: 4, permissions: {}));
    await tester.tap(find.text('Повторить проверку'));
    await tester.pumpAndSettle();
    expect(find.text('Нет доступа к журналу действий.'), findsOneWidget);
    expect(filters, [3, 3, 3]);
    expect(remote.requests, 5);
  });
  testWidgets('Собственный 403 журнала закрывает экран без цикла HTTP', (
    tester,
  ) async {
    setup();
    await rights.restoreSnapshot(_grant);
    var requests = 0;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.path != '/action-logs/') {
            handler.resolve(
              Response(requestOptions: options, statusCode: 200, data: []),
            );
            return;
          }
          requests++;
          if (requests == 1) {
            handler.resolve(
              Response(requestOptions: options, statusCode: 200, data: []),
            );
            return;
          }
          bus.fireAppEvent(AppEvent.journalAccessRejected);
          handler.reject(
            DioException.badResponse(
              statusCode: 403,
              requestOptions: options,
              response: Response(requestOptions: options, statusCode: 403),
            ),
          );
        },
      ),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ActionLogListScreen()),
      ),
    );
    await tester.pumpAndSettle();
    remote.response = Completer()..complete(_grant.copyWith());
    bus.fireAppEvent(AppEvent.permissionsStale);
    await tester.pumpAndSettle();
    rights.applyDelta({'other': true}, null, 4);
    await tester.pumpAndSettle();
    expect(find.text('Нет доступа к журналу действий.'), findsOneWidget);
    expect(requests, 2);
  });
}
