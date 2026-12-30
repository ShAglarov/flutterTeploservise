import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
// Отказы проверяем на границе платформы, сохраняя настоящее чтение и запись клиента.
// ignore: depend_on_referenced_packages
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/providers/auth_providers.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/auth_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_auth_vault_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/utils/constants.dart';

import 'offline/fake_adapter.dart';

const _a = 'https://a.invalid/api/v1';
const _b = 'https://b.invalid/api/v1';
const _active = 'sm_ServerManager_ActiveServerId';
const _servers = 'sm_ServerManager_Servers';
const _migration = 'sm_ServerManager_MigrationDone';

class _Disk extends TestFlutterSecureStoragePlatform {
  _Disk()
    : super({
        _active: 'A',
        _migration: 'true',
        _servers: jsonEncode([
          ServerEntry(id: 'A', name: 'А', url: _a).toJson(),
          ServerEntry(id: 'B', name: 'Б', url: _b).toJson(),
        ]),
      });

  String? ignoreWrite;
  String? failAfterWrite;
  String? failOnce;
  String? failedRead;
  String? ignoreDelete;
  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async {
    if (ignoreWrite == key) return;
    data[key] = value;
    if (failAfterWrite == key) {
      failOnce = key;
      failAfterWrite = null;
    }
  }

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) async {
    if (key == failedRead || failOnce == key) {
      failOnce = null;
      throw StateError('Хранилище недоступно');
    }
    return data[key];
  }

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) async {
    if (key != ignoreDelete) data.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Disk disk;
  final original = FlutterSecureStoragePlatform.instance;
  final initialUrl = AppConstants.baseUrl;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConstants.baseUrl = _a;
    disk = _Disk();
    FlutterSecureStoragePlatform.instance = disk;
  });
  tearDown(() {
    AppConstants.baseUrl = initialUrl;
    FlutterSecureStoragePlatform.instance = original;
  });

  Future<ServerManagerNotifier> open() async {
    final manager = ServerManagerNotifier.persisted(
      onServerSwitch: SecureStorageService().clearAuthData,
    );
    addTearDown(manager.dispose);
    await manager.init();
    AppConstants.baseUrl = manager.state.currentBaseUrl;
    manager.addListener(
      () => AppConstants.baseUrl = manager.state.currentBaseUrl,
    );
    return manager;
  }

  test('Неудачный выбор Б не меняет A в памяти и после перезапуска', () async {
    final manager = await open();
    disk.ignoreWrite = _active;
    await expectLater(
      manager.selectServer('B'),
      throwsA(isA<ServerStorageException>()),
    );
    expect(manager.state.currentBaseUrl, _a);
    expect((await open()).state.currentBaseUrl, _a);
  });

  test('Сбой чтения выбранного Б не открывает первый сервер А', () async {
    final manager = await open();
    await manager.selectServer('B');
    await SecureStorageService().saveAccessToken('token-b');
    disk.failedRead = _active;
    final before = {...disk.data};
    await expectLater(open(), throwsA(isA<ServerStorageException>()));
    expect(disk.data, before);
    disk.failedRead = null;
    expect((await open()).state.currentBaseUrl, _b);
    expect(await SecureStorageService().getAccessToken(), 'token-b');
  });

  test('Откат идентификатора на A не раскрывает пару Б', () async {
    final manager = await open();
    await manager.selectServer('B');
    final storage = SecureStorageService();
    await storage.saveAccessToken('token-b');
    await storage.saveRefreshToken('refresh-b');
    disk.data[_active] = 'A';
    await open();
    final restarted = SecureStorageService();
    expect(await restarted.getAccessToken(), isNull);
    expect(await restarted.getRefreshToken(), isNull);
    expect(await storage.getAccessToken(), isNull);
    expect(await storage.getRefreshToken(), isNull);
  });

  for (final failure in [_active, _servers, _migration]) {
    test('Ошибка чтения $failure не сбрасывает конфигурацию и ключи', () async {
      disk.data[_active] = 'B';
      disk.data[AppConstants.accessTokenKey] = 'legacy-b';
      final before = {...disk.data};
      disk.failedRead = failure;
      await expectLater(open(), throwsA(isA<ServerStorageException>()));
      expect(disk.data, before);
      disk.failedRead = null;
      expect((await open()).state.currentBaseUrl, _b);
      expect(await SecureStorageService().getAccessToken(), 'legacy-b');
    });
  }

  test(
    'Старое приложение оставило пару без меток. Миграция сохраняет формат и сервер',
    () async {
      disk.data[_active] = 'B';
      disk.data[AppConstants.accessTokenKey] = 'legacy-b';
      disk.data[AppConstants.refreshTokenKey] = 'refresh-b';
      await open();
      final storage = SecureStorageService();
      expect(await storage.getAccessToken(), 'legacy-b');
      expect(await storage.getRefreshToken(), 'refresh-b');
      expect(disk.data[AppConstants.accessTokenKey], 'legacy-b');
      expect(disk.data[AppConstants.refreshTokenKey], 'refresh-b');
      disk.data[_active] = 'A';
      await open();
      expect(await SecureStorageService().getAccessToken(), isNull);
      expect(await SecureStorageService().getRefreshToken(), isNull);
      disk.data[_active] = 'B';
      await open();
      expect(await SecureStorageService().getRefreshToken(), 'refresh-b');
    },
  );

  test(
    'Не записался новый токен. Прежний токен не получает новую привязку',
    () async {
      await open();
      final storage = SecureStorageService();
      await storage.saveAccessToken('token-a');
      disk.data[_active] = 'B';
      await open();
      disk.ignoreWrite = AppConstants.accessTokenKey;
      await expectLater(storage.saveAccessToken('token-b'), throwsStateError);
      expect(disk.data[AppConstants.accessTokenKey], 'token-a');
      expect(await SecureStorageService().getAccessToken(), isNull);
    },
  );

  for (final command in ['выбор', 'правка', 'удаление', 'добавление']) {
    test(
      '$command. Откат после успешной записи и сбоя проверочного чтения',
      () async {
        final manager = await open();
        final previous = {...disk.data};
        disk.failAfterWrite = command == 'правка' ? _servers : _active;
        final action = switch (command) {
          'правка' => manager.updateServer('A', url: _b),
          'удаление' => manager.deleteServer('A'),
          'добавление' => manager.addServer(
            'В',
            'https://v.invalid',
            select: true,
          ),
          _ => manager.selectServer('B'),
        };
        await expectLater(action, throwsA(isA<ServerStorageException>()));
        expect(disk.data, previous);
        expect(manager.state.currentBaseUrl, _a);
        expect(manager.canSignIn, isTrue);
        expect((await open()).state.currentBaseUrl, _a);
        await manager.selectServer('B');
        expect((await open()).state.currentBaseUrl, _b);
      },
    );
  }

  test(
    'Отказ подтверждения отката блокирует вход до повторного выбора',
    () async {
      final manager = await open();
      disk.failedRead = _active;
      await expectLater(
        manager.selectServer('B'),
        throwsA(isA<ServerStorageException>()),
      );
      expect(manager.canSignIn, isFalse);
      expect(manager.state.currentBaseUrl, _a);
      disk.failedRead = null;
      await manager.selectServer('A');
      expect(manager.canSignIn, isTrue);
      expect((await open()).state.currentBaseUrl, _a);
    },
  );

  test(
    'Удаление активного адреса требует подтверждения очистки обеих частей пары',
    () async {
      final manager = await open();
      final storage = SecureStorageService();
      await storage.saveAccessToken('token-a');
      await storage.saveRefreshToken('refresh-a');
      final before = disk.data[_servers];
      disk.ignoreDelete = AppConstants.refreshTokenKey;
      await expectLater(
        manager.deleteServer('A'),
        throwsA(isA<ServerStorageException>()),
      );
      expect(manager.state.currentBaseUrl, _a);
      expect(disk.data[_servers], before);
      expect(disk.data[_active], 'A');
      disk.ignoreDelete = null;
      await manager.deleteServer('A');
      expect(manager.state.currentBaseUrl, _b);
      expect((await open()).state.currentBaseUrl, _b);
      expect(await SecureStorageService().getRefreshToken(), isNull);
    },
  );

  for (final id in ['removed', null]) {
    test('Оборванный выбор $id. Явное восстановление без автологина', () async {
      disk.data[AppConstants.accessTokenKey] = 'unknown-token';
      disk.data[AppConstants.refreshTokenKey] = 'unknown-refresh';
      disk.data['offline_auth_vault_v1'] = 'untouched';
      if (id == null) {
        disk.data.remove(_active);
      } else {
        disk.data[_active] = id;
      }
      final before = {...disk.data};
      final manager = ServerManagerNotifier.persisted(
        onServerSwitch: () async => fail('Приложение ещё не запущено'),
      );
      addTearDown(manager.dispose);
      late ServerEntry chosen;
      try {
        await manager.init();
        fail('Нельзя автоматически открывать первый сервер');
      } on ServerStorageException catch (error) {
        chosen = error.choices.singleWhere((s) => s.id == 'B');
      }
      expect(disk.data, before);
      await manager.init(recovery: chosen);
      expect(manager.state.currentBaseUrl, _b);
      expect(disk.data[AppConstants.accessTokenKey], isNull);
      expect(disk.data[AppConstants.refreshTokenKey], isNull);
      expect(disk.data['offline_auth_vault_v1'], 'untouched');
      expect((await open()).state.currentBaseUrl, _b);
    });
  }

  test(
    'Первый сервер после удаления последнего. Неуспешная запись оставляет пустой список',
    () async {
      final manager = await open();
      await manager.deleteServer('B');
      await manager.deleteServer('A');
      expect(manager.state.servers, isEmpty);
      disk.ignoreWrite = _active;
      await expectLater(
        manager.addServer('Б', _b),
        throwsA(isA<ServerStorageException>()),
      );
      expect(manager.state.servers, isEmpty);
      expect((await open()).state.servers, isEmpty);
      disk.ignoreWrite = null;
      await manager.addServer('Б', _b);
      expect((await open()).state.currentBaseUrl, _b);
    },
  );

  test(
    'Старый адрес профиля противоречит активному серверу. Требуется явный вход',
    () async {
      SharedPreferences.setMockInitialValues({
        'cached_user_server_v1': OfflineIdentityNotifier.serverKey(_b),
      });
      disk.data[AppConstants.accessTokenKey] = 'legacy-b';
      final before = {...disk.data};
      await expectLater(
        open(),
        throwsA(
          isA<ServerStorageException>().having(
            (e) => e.choices.length,
            'варианты восстановления',
            2,
          ),
        ),
      );
      expect(disk.data, before);
    },
  );

  test(
    'Пустой список после прерванного удаления не привязывает ключ к адресу по умолчанию',
    () async {
      disk.data[_servers] = '[]';
      disk.data[AppConstants.accessTokenKey] = 'legacy-a';
      final before = {...disk.data};
      await expectLater(
        open(),
        throwsA(
          isA<ServerStorageException>().having(
            (e) => e.choices.length,
            'возможность повторить вход',
            1,
          ),
        ),
      );
      expect(disk.data, before);
    },
  );

  test(
    'Первый запуск и повторное открытие без записей прежней версии',
    () async {
      disk.data.clear();
      final manager = await open();
      expect(manager.state.servers, hasLength(1));
      expect((await open()).state.activeServerId, manager.state.activeServerId);
    },
  );

  test(
    'Офлайн-вход при отказе записи второго ключа сохраняет локальный профиль',
    () async {
      final manager = await open();
      final container = ProviderContainer(
        overrides: [
          serverManagerProvider.overrideWithValue(manager),
          noNetworkInterfaceProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      final vault = container.read(offlineAuthVaultProvider);
      await vault.saveOnlineLogin(
        serverBaseUrl: _a,
        username: 'employee',
        password: 'local',
        accessToken: 'token-a',
        refreshToken: 'refresh-a',
        organizationId: 5,
      );
      await vault.updateUserProfile(
        serverBaseUrl: _a,
        user: APIUserResponse.fromJson({
          'id': 7,
          'organization_id': 5,
          'username': 'employee',
          'role': 'OPERATOR',
          'is_active': true,
          'email': 'test@example.invalid',
          'created_at': '2026-01-01',
        }),
      );
      container.listen(authProvider, (_, _) {});
      await container.pump();
      disk.ignoreWrite = AppConstants.refreshTokenKey;
      await container
          .read(authProvider.notifier)
          .login('employee', 'local', server: manager.state);
      final auth = container.read(authProvider);
      expect(auth.status, AuthStatus.unauthenticated);
      expect(auth.isLoading, isFalse);
      expect(auth.errorMessage, contains('хранилищу'));
      expect(await SecureStorageService().getAccessToken(), isNull);
      expect(await SecureStorageService().getRefreshToken(), isNull);
      final retained = await vault.verifyOfflineLogin(
        serverBaseUrl: _a,
        username: 'employee',
        password: 'local',
      );
      expect(retained.status, OfflineLoginStatus.success);
    },
  );

  for (final refresh in [null, 'fresh-8']) {
    test(
      'Онлайн-вход с refresh=$refresh не смешивает две пары после сбоя',
      () async {
        await open();
        final storage = SecureStorageService();
        await storage.saveAccessToken('access-7');
        await storage.saveRefreshToken('refresh-7');
        final adapter = FakeAdapter()
          ..on(
            'POST',
            '/api/v1/auth/login',
            (_) => FakeReply(200, {
              'access_token': 'access-8',
              'refresh_token': refresh,
              'token_type': 'bearer',
              'organization_id': 5,
              'organization_function': 'uk',
            }),
          );
        final dio = fakeDio(adapter)..options.baseUrl = _a;
        addTearDown(dio.close);
        final auth = AuthService(dio, storage, DeviceIdService(storage));
        if (refresh == null) {
          disk.ignoreDelete = AppConstants.refreshTokenKey;
        } else {
          disk.ignoreWrite = AppConstants.refreshTokenKey;
        }
        var failed = false;
        try {
          await auth.login('employee8', 'local');
        } catch (_) {
          failed = true;
        }
        expect(adapter.calls, ['POST /api/v1/auth/login']);
        expect(disk.data[AppConstants.accessTokenKey], isNull);
        expect(failed, isTrue);
        await open();
        expect(await SecureStorageService().getAccessToken(), isNull);
        expect(await SecureStorageService().getRefreshToken(), isNull);
      },
    );
  }
}
