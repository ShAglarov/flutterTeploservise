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
import 'package:teploservice_flutter/screens/action_log_list_screen.dart';
import 'package:teploservice_flutter/services/action_log_service.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/offline_auth_vault_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';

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

  void setup() {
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

  testWidgets('Сторонний 403 скрывает журнал до проверки и сохраняет фильтр', (
    tester,
  ) async {
    setup();
    final filters = <Object?>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final logs = request.path == '/action-logs/';
          if (logs) filters.add(request.queryParameters['user_id']);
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
    bus.fireAppEvent(AppEvent.permissionsStale);
    await tester.pump();
    await tester.pump();
    expect(find.text('Автор журнала'), findsNothing);
    remote.response.complete(_grant.copyWith());
    await tester.pumpAndSettle();
    expect(container.read(permissionStateProvider), same(_grant));
    expect(find.text('Автор журнала'), findsOneWidget);
    expect(filters, [3, 3]);

    remote.response = Completer()..complete(null);
    bus.fireAppEvent(AppEvent.permissionsStale);
    await tester.pumpAndSettle();
    expect(find.text('Автор журнала'), findsNothing);
    remote.response = Completer()
      ..complete(_grant.copyWith(version: 4, permissions: {}));
    await tester.tap(find.text('Повторить проверку'));
    await tester.pumpAndSettle();
    expect(find.text('Нет доступа к журналу действий.'), findsOneWidget);
    expect(filters, [3, 3]);
    expect(remote.requests, 3);
  });
}
