import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/providers/auth_providers.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/login_screen.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_auth_vault_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/saved_credentials_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_cache_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/services/work_location_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/utils/constants.dart';

import 'offline/fake_adapter.dart';

class _Device extends DeviceIdService {
  _Device(super.storage);
  @override
  Future<DeviceInfoData> getDeviceInfo() async =>
      throw UnsupportedError('device plugins disabled');
}

class _Socket extends RealtimeService {
  _Socket(_Storage storage) : super(storage, _Device(storage));
  final pong = Completer<void>();
  bool connected = false;
  @override
  bool get isConnected => connected;
  @override
  void sendLastPong() => pong.complete();
}

class _Location extends Fake implements WorkLocationService {
  final started = Completer<bool>();
  final release = Completer<void>();
  @override
  Future<void> disconnect({bool remote = false}) async {
    if (!started.isCompleted) started.complete(remote);
    await release.future;
  }
}

class _Storage extends SecureStorageService {
  bool failWrite = false;
  String? failNextRead;
  bool hangWrite = false;
  bool hangConsents = false;
  final consentStarted = Completer<void>();
  bool hangActive = false;

  @override
  Future<void> writeSecret(String key, String value) async {
    if (key == 'offline_auth_vault_v1') {
      if (failWrite) return;
      if (hangWrite) return Completer<void>().future;
    }
    await super.writeSecret(key, value);
  }

  @override
  Future<String?> readSecret(String key) {
    if (key == failNextRead) {
      failNextRead = null;
      throw StateError('Storage unavailable');
    }
    if (hangActive && key == 'offline_auth_vault_active_key_v1') {
      return Completer<String?>().future;
    }
    return super.readSecret(key);
  }

  @override
  Future<void> clearAiDataConsents() {
    consentStarted.complete();
    return hangConsents
        ? Completer<void>().future
        : super.clearAiDataConsents();
  }
}

class _SavedTiles extends SavedCredentialsService {
  final entries = <SavedCredential>[];
  @override
  Future<List<SavedCredential>> getAll() async => entries;
}

class _LoginSpy extends Auth {
  final calls = <String>[];
  @override
  AuthState build() => AuthState(status: AuthStatus.unauthenticated);
  @override
  Future<void> login(
    String username,
    String password, {
    ServerManagerState? server,
    bool remember = false,
  }) async {
    calls.add(server!.currentBaseUrl);
  }
}

Future<ServerManagerNotifier> _manager() async {
  final manager = ServerManagerNotifier(
    read: (_) async => null,
    write: (_, _) async {},
    onServerSwitch: () async {},
  );
  await manager.init();
  addTearDown(manager.dispose);
  return manager;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await UserCacheService.clear();
    await TenantService.clear();
  });
  tearDown(() async {
    await UserCacheService.clear();
    await TenantService.clear();
  });

  group('Учётные данные одного сеанса', () {
    late ProviderContainer container;
    late Auth auth;
    late _Storage storage;
    late _Socket socket;
    late _Location location;
    late ServerManagerNotifier manager;
    late FakeAdapter api;
    late SavedCredentialsService saved;
    late OfflineAuthVaultService vault;
    String? refreshToken;
    bool offline = false;

    Future<OfflineLoginResult> check(String password) =>
        vault.verifyOfflineLogin(
          serverBaseUrl: manager.state.currentBaseUrl,
          username: 'operator',
          password: password,
        );

    Future<void> login() async {
      await auth.login(
        'operator',
        'old',
        server: manager.state,
        remember: true,
      );
      expect(container.read(authProvider).status, AuthStatus.authenticated);
      await container.read(currentUserProvider.future);
      await container.read(permissionStateProvider.notifier).ensureLoaded();
      expect((await check('old')).status, OfflineLoginStatus.success);
    }

    setUp(() async {
      manager = await _manager();
      storage = _Storage();
      socket = _Socket(storage);
      addTearDown(socket.dispose);
      location = _Location()..release.complete();
      offline = false;
      refreshToken = 'first';
      final token =
          'header.${base64Url.encode(utf8.encode('{"sub":"7","exp":4102444800}'))}.sig';
      api = FakeAdapter()
        ..on(
          'POST',
          '/api/v1/auth/login',
          (_) => FakeReply(200, {
            'access_token': token,
            'refresh_token': refreshToken,
            'token_type': 'bearer',
            'organization_id': 5,
            'organization_function': 'uk',
          }),
        )
        ..on('POST', '/api/v1/auth/logout', (_) => const FakeReply(200, {}))
        ..on(
          'GET',
          '/api/v1/users/me',
          (_) => const FakeReply(200, {
            'id': 7,
            'organization_id': 5,
            'organization_function': 'uk',
            'username': 'operator',
            'email': 'test@example.invalid',
            'role': 'ADMIN',
            'created_at': '2026-01-01',
          }),
        )
        ..on(
          'GET',
          '/api/v1/permissions/me',
          (_) => const FakeReply(200, {
            'version': 1,
            'permissions': {'account.read': true},
          }),
        );
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final dio = fakeDio(api)..options.baseUrl = manager.state.currentBaseUrl;
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          realtimeServiceProvider.overrideWithValue(socket),
          workLocationServiceProvider.overrideWith((_) => location),
          secureStorageServiceProvider.overrideWithValue(storage),
          deviceIdServiceProvider.overrideWithValue(_Device(storage)),
          dioProvider.overrideWithValue(dio),
          serverManagerProvider.overrideWithValue(manager),
          noNetworkInterfaceProvider.overrideWith((_) => offline),
          serverReachabilityProvider.overrideWith(
            () => ServerReachabilityNotifier(() async => true),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(authProvider, (_, _) {});
      await container.pump();
      auth = container.read(authProvider.notifier);
      saved = container.read(savedCredentialsServiceProvider);
      vault = container.read(offlineAuthVaultProvider);
      await login();
    });

    test(
      'Выход останавливает фоновые задачи сразу после финального pong',
      () async {
        final gate = container.read(backgroundProcessGateProvider);
        final generation = gate.generation;
        expect(gate.isBackgroundWorkAllowed, isTrue);
        socket.connected = true;
        final logout = auth.logout();
        await socket.pong.future;
        expect(gate.mode, BackgroundProcessMode.transitioning);
        expect(gate.isGenerationCurrent(generation), isFalse);
        await logout;
        expect(gate.mode, BackgroundProcessMode.login);
      },
    );

    for (final switchServer in [false, true]) {
      test(
        'Шлюз закрыт до отключения геопозиции, смена сервера = $switchServer',
        () async {
          location = _Location();
          final gate = container.read(backgroundProcessGateProvider);
          final generation = gate.generation;
          expect(gate.isBackgroundWorkAllowed, isTrue);
          final signedOut = Completer<void>();
          container.listen(authProvider, (_, next) {
            if (next.status == AuthStatus.unauthenticated) signedOut.complete();
          });
          if (switchServer) {
            unawaited(auth.resetForServerSwitch());
          } else {
            container.read(tokenRefreshCoordinatorProvider).invalidateSession();
            container
                .read(realtimeEventBusProvider)
                .fireAppEvent(AppEvent.logout);
          }
          expect(
            await location.started.future.timeout(const Duration(seconds: 2)),
            switchServer,
          );
          expect(gate.isGenerationCurrent(generation), isFalse);
          expect(gate.isBackgroundWorkAllowed, isFalse);
          location.release.complete();
          await signedOut.future.timeout(const Duration(seconds: 2));
          expect(gate.mode, BackgroundProcessMode.login);
        },
      );
    }

    test(
      'Разовый сбой чтения при входе сохраняет профили двух серверов',
      () async {
        const other = 'https://other.invalid/api/v1';
        final user = UserCacheService.current!;
        final previous = (await check('old')).entry!;
        await vault.saveOnlineLogin(
          serverBaseUrl: other,
          username: 'operator',
          password: 'other',
          accessToken: previous.accessToken,
          organizationId: 5,
        );
        await vault.updateUserProfile(serverBaseUrl: other, user: user);
        const key = 'offline_auth_vault_v1';
        final before = await storage.readSecret(key);
        await auth.logout();
        storage.failNextRead = key;
        await auth.login('operator', 'new', server: manager.state);
        expect(container.read(authProvider).status, AuthStatus.authenticated);
        await container.read(currentUserProvider.future);
        await container.read(permissionStateProvider.notifier).ensureLoaded();
        expect(storage.failNextRead, isNull);
        expect(
          (await check('old')).status,
          OfflineLoginStatus.offlineNotPermitted,
        );
        expect(
          (await check('new')).status,
          OfflineLoginStatus.offlineNotPermitted,
        );
        expect(await storage.readSecret(key), before);
        final surviving = await vault.verifyOfflineLogin(
          serverBaseUrl: other,
          username: 'operator',
          password: 'other',
        );
        expect(surviving.status, OfflineLoginStatus.success);
      },
    );

    test(
      'Повреждённые записи не заменяются единственным новым профилем',
      () async {
        const key = 'offline_auth_vault_v1';
        for (final broken in ['{', '[]', '{"stale":42}', '{"stale":{}}']) {
          await storage.writeSecret(key, broken);
          await vault.saveOnlineLogin(
            serverBaseUrl: AppConstants.baseUrl,
            username: 'operator',
            password: 'new',
            accessToken: 'next',
          );
          expect(await storage.readSecret(key), broken);
          expect(
            await vault.loginDisabled(AppConstants.baseUrl, 'operator'),
            isTrue,
          );
        }
      },
    );

    for (final action in [
      'права',
      'профиль',
      'удаление',
      'токены',
      'чтение ключа',
    ]) {
      test('Старый снимок запрещён после сбоя обновления — $action', () async {
        final before = await check('old');
        expect(before.permissions?.permissions['account.read'], isTrue);
        storage.failWrite = action != 'чтение ключа';
        if (action == 'чтение ключа') {
          storage.failNextRead = 'offline_auth_vault_active_key_v1';
        }
        if (action == 'профиль') {
          final blocked = APIUserResponse.fromJson({
            ...UserCacheService.current!.toJson(),
            'is_active': false,
          });
          await vault.updateUserProfile(
            serverBaseUrl: AppConstants.baseUrl,
            user: blocked,
          );
        } else if (action == 'удаление') {
          await vault.removeActiveEntry();
        } else if (action == 'токены') {
          await vault.updateTokens(
            accessToken: '${before.entry!.accessToken}-new',
          );
        } else {
          await vault.updatePermissions(
            const PermissionSnapshot(
              permissions: {'account.read': false},
              version: 2,
              isLoaded: true,
            ),
          );
        }
        final restarted = OfflineAuthVaultService(
          read: storage.readSecret,
          write: storage.writeSecret,
          delete: storage.deleteSecret,
        );
        final result = await restarted.verifyOfflineLogin(
          serverBaseUrl: AppConstants.baseUrl,
          username: 'operator',
          password: 'old',
        );
        expect(result.status, OfflineLoginStatus.offlineNotPermitted);
        expect(result.permissions, isNull);
        storage.failWrite = false;
        await vault.saveOnlineLogin(
          serverBaseUrl: AppConstants.baseUrl,
          username: 'operator',
          password: 'new',
          accessToken: before.entry!.accessToken,
          organizationId: 5,
        );
        // Старые права нельзя восстановить даже в паузе перед обновлением профиля.
        expect((await check('new')).status, OfflineLoginStatus.noCachedProfile);
      });
    }

    test(
      'Только подтверждённая смена заменяет пароль без сети и сбрасывает быстрый вход',
      () async {
        const endpoint = '/api/v1/users/me/change-password';
        api.on('POST', endpoint, (_) => const FakeReply(400));
        await expectLater(
          auth.changeMyPassword(oldPassword: 'wrong', newPassword: 'new'),
          throwsA(isA<DioException>()),
        );
        expect((await check('old')).status, OfflineLoginStatus.success);
        expect((await saved.getAll()).single.password, 'old');
        api.on('POST', endpoint, (_) => const FakeReply(200, {}));
        await auth.changeMyPassword(oldPassword: 'old', newPassword: 'new');
        expect(await saved.getAll(), isEmpty);
        expect(
          (await check('old')).status,
          OfflineLoginStatus.invalidCredentials,
        );
        final current = await check('new');
        expect(current.status, OfflineLoginStatus.success);
        expect(
          await vault.loginDisabled(
            AppConstants.baseUrl,
            'operator',
            savedPassword: 'old',
          ),
          isTrue,
        );
        expect(
          await vault.loginDisabled(
            AppConstants.baseUrl,
            'operator',
            savedPassword: 'new',
          ),
          isFalse,
        );
        expect(current.permissions?.version, 1);
        expect(current.entry?.refreshToken, 'first');
      },
    );

    test(
      'Сбой записи блокирует старую копию даже после перезапуска до сетевого входа',
      () async {
        api.on(
          'POST',
          '/api/v1/users/me/change-password',
          (_) => const FakeReply(200),
        );
        storage.failWrite = true;
        await auth.changeMyPassword(oldPassword: 'old', newPassword: 'new');
        final restarted = OfflineAuthVaultService(
          read: storage.readSecret,
          write: storage.writeSecret,
          delete: storage.deleteSecret,
        );
        expect(
          await restarted.loginDisabled(AppConstants.baseUrl, 'operator'),
          isTrue,
        );
        expect(
          await restarted.activeEntry(
            serverBaseUrl: AppConstants.baseUrl,
            userId: 7,
            organizationId: 5,
          ),
          isNull,
        );
        expect(
          (await check('old')).status,
          OfflineLoginStatus.offlineNotPermitted,
        );
        storage.failWrite = false;
        await auth.logout();
        await auth.login('operator', 'new', server: manager.state);
        await container.read(currentUserProvider.future);
        await container.read(permissionStateProvider.notifier).ensureLoaded();
        expect((await check('new')).status, OfflineLoginStatus.success);
        expect(
          (await check('old')).status,
          OfflineLoginStatus.invalidCredentials,
        );
      },
    );

    test('Ротация только access сохраняет refresh открытой сессии', () async {
      final current = (await check('old')).entry!;
      await vault.updateTokens(accessToken: '${current.accessToken}-rotated');
      final rotated = (await check('old')).entry!;
      expect(rotated.accessToken, '${current.accessToken}-rotated');
      expect(rotated.refreshToken, 'first');
    });

    test('Таймаут хранилища не возвращает доступ к старому профилю', () async {
      api.on(
        'POST',
        '/api/v1/users/me/change-password',
        (_) => const FakeReply(200),
      );
      storage.hangWrite = true;
      await auth.changeMyPassword(oldPassword: 'old', newPassword: 'new');
      expect(await saved.getAll(), isEmpty);
      expect(
        (await check('old')).status,
        OfflineLoginStatus.offlineNotPermitted,
      );
      final restarted = OfflineAuthVaultService(
        read: storage.readSecret,
        write: storage.writeSecret,
        delete: storage.deleteSecret,
      );
      expect(
        await restarted.activeEntry(
          serverBaseUrl: AppConstants.baseUrl,
          userId: 7,
          organizationId: 5,
        ),
        isNull,
      );
      expect(
        await restarted.loginDisabled(AppConstants.baseUrl, 'operator'),
        isTrue,
      );
    });

    test(
      'Нет подтверждённого имени и зависло чтение владельца — запрос не отправляется',
      () async {
        await UserCacheService.clear();
        storage.hangActive = true;
        await expectLater(
          auth.deleteMyAccount(password: 'old'),
          throwsStateError,
        );
        expect(api.calls.where((c) => c.endsWith('/users/me/delete')), isEmpty);
        expect(container.read(authProvider).status, AuthStatus.authenticated);
      },
    );

    test(
      'Удаление при пустом кэше и зависших согласиях не затрагивает другой сервер',
      () async {
        const other = 'https://other.invalid/api/v1';
        final user = UserCacheService.current!;
        final previous = (await check('old')).entry!;
        await vault.saveOnlineLogin(
          serverBaseUrl: other,
          username: 'operator',
          password: 'other',
          accessToken: previous.accessToken,
          organizationId: 5,
        );
        await vault.updateUserProfile(serverBaseUrl: other, user: user);
        // Восстановить указатель на текущего сотрудника после подготовки второго профиля.
        expect((await check('old')).status, OfflineLoginStatus.success);
        await saved.save(
          const SavedCredential(
            serverId: 'other',
            serverName: 'Другой',
            username: 'operator',
            password: 'other',
            baseUrl: 'https://other.invalid/api/v1',
          ),
        );
        await UserCacheService.clear();
        storage.hangConsents = true;
        api.on('POST', '/api/v1/users/me/delete', (_) => const FakeReply(200));
        final gate = container.read(backgroundProcessGateProvider);
        final generation = gate.generation;
        expect(gate.isBackgroundWorkAllowed, isTrue);
        final deletion = auth.deleteMyAccount(password: 'old');
        await storage.consentStarted.future;
        expect(gate.mode, BackgroundProcessMode.transitioning);
        expect(gate.isGenerationCurrent(generation), isFalse);
        expect(container.read(authProvider).status, AuthStatus.authenticated);
        await deletion;
        expect(gate.mode, BackgroundProcessMode.login);
        expect(
          api.calls.where((c) => c.endsWith('/users/me/delete')),
          hasLength(1),
        );
        expect((await saved.getAll()).single.serverId, 'other');
        expect(
          await vault.loginDisabled(AppConstants.baseUrl, 'operator'),
          isTrue,
        );
        expect(container.read(authProvider).status, AuthStatus.unauthenticated);
        expect(container.read(offlineIdentityProvider).user, isNull);
        expect(await storage.getAccessToken(), isNull);
        expect((await check('old')).status, isNot(OfflineLoginStatus.success));
        expect(
          await vault.activeEntry(
            serverBaseUrl: AppConstants.baseUrl,
            userId: 7,
            organizationId: 5,
          ),
          isNull,
        );
        final surviving = await vault.verifyOfflineLogin(
          serverBaseUrl: other,
          username: 'operator',
          password: 'other',
        );
        expect(surviving.status, OfflineLoginStatus.success);
      },
    );

    for (final next in <String?>[null, '']) {
      test(
        'Повторный вход с refresh_token=$next, выход и вход без сети',
        () async {
          await auth.logout();
          refreshToken = next;
          await login();
          expect(await storage.getRefreshToken(), isNull);
          expect((await check('old')).entry?.refreshToken, isNull);
          await auth.logout();
          offline = true;
          container.invalidate(noNetworkInterfaceProvider);
          await auth.login('operator', 'old', server: manager.state);
          expect(container.read(authProvider).status, AuthStatus.authenticated);
          expect(await storage.getRefreshToken(), isNull);
          expect(
            api.calls.where((c) => c.endsWith('/auth/login')),
            hasLength(2),
          );
        },
      );
    }
  });

  test(
    'Ключи и согласия раздельны по владельцу, организации, серверу и провайдеру',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'address_matcher_llm_api_key': 'legacy',
        'address_matcher_ai_consent_llm_v1': 'granted',
      });
      final url = AppConstants.baseUrl;
      addTearDown(() => AppConstants.baseUrl = url);
      final app = ProviderContainer.test();
      final storage = app.read(secureStorageServiceProvider);
      Future<void> select(String server, int org, int user) async {
        AppConstants.baseUrl = server;
        await TenantService.setOrganization(org);
        await app.read(offlineIdentityProvider.notifier).activate(user);
      }

      await select(url, 5, 7);
      expect((await storage.getAddressMatcherCredentials()).llmApiKey, isEmpty);
      expect(await storage.getAiDataConsent('llm'), isFalse);
      await storage.saveAddressMatcherCredentials(
        const AddressMatcherApiCredentials(
          llmApiKey: 'key',
          dadataApiKey: 'token',
          dadataSecretKey: 'secret',
        ),
      );
      await storage.setAiDataConsent('llm', true);
      for (final (base, org, user) in [
        (url, 5, 8),
        (url, 6, 7),
        ('https://other.invalid/api/v1', 5, 7),
      ]) {
        await select(base, org, user);
        final creds = await storage.getAddressMatcherCredentials();
        expect([
          creds.llmApiKey,
          creds.dadataApiKey,
          creds.dadataSecretKey,
        ], everyElement(isEmpty));
        expect(await storage.getAiDataConsent('llm'), isFalse);
      }
      await select(url, 5, 7);
      expect((await storage.getAddressMatcherCredentials()).llmApiKey, 'key');
      expect(await storage.getAiDataConsent('llm'), isTrue);
      expect(await storage.getAiDataConsent('dadata'), isFalse);
      expect(await storage.getAiDataConsent('unknown'), isFalse);
      app.read(offlineIdentityProvider.notifier).clear();
    },
  );

  test(
    'Удаление по адресу и имени сохраняет вход для прежнего URL того же ID',
    () async {
      final manager = await _manager();
      final saved = SavedCredentialsService();
      final server = manager.state.activeServer!;
      await saved.save(
        SavedCredential(
          serverId: server.id,
          serverName: server.name,
          username: 'operator',
          password: 'key',
          baseUrl: manager.state.currentBaseUrl,
        ),
      );
      await manager.updateServer(server.id, url: 'https://other.invalid');
      await saved.deleteForAccount(manager.state, 'operator');
      expect(await saved.find(server.id, 'operator'), isNotNull);
      await manager.updateServer(server.id, url: server.url);
      await saved.deleteForAccount(manager.state, 'Operator');
      expect(await saved.find(server.id, 'operator'), isNull);
    },
  );

  test(
    'Разовый отказ чтения быстрого входа не затирает другие серверы',
    () async {
      final manager = await _manager();
      final selected = manager.state.activeServer!;
      final storage = _Storage();
      final saved = SavedCredentialsService(read: storage.readSecret);
      final current = SavedCredential(
        serverId: selected.id,
        serverName: selected.name,
        username: 'operator',
        password: 'old',
        baseUrl: manager.state.currentBaseUrl,
      );
      const other = SavedCredential(
        serverId: 'other',
        serverName: 'Другой',
        username: 'operator',
        password: 'other',
        baseUrl: 'https://other.invalid/api/v1',
      );
      await saved.save(current);
      await saved.save(other);
      const key = 'saved_credentials';
      final before = await storage.readSecret(key);
      for (final update in [
        () => saved.save(
          SavedCredential(
            serverId: selected.id,
            serverName: selected.name,
            username: 'operator',
            password: 'new',
            baseUrl: manager.state.currentBaseUrl,
          ),
        ),
        () => saved.delete(selected.id, 'operator'),
        () => saved.deleteForAccount(manager.state, 'operator'),
      ]) {
        storage.failNextRead = key;
        await update();
        expect(storage.failNextRead, isNull);
        expect(await storage.readSecret(key), before);
      }
      expect((await saved.find('other', 'operator'))?.password, 'other');
      await storage.writeSecret(key, '[');
      await saved.save(current);
      expect(await storage.readSecret(key), '[');
    },
  );

  testWidgets(
    'Переименование сохраняет быстрый вход, смена адреса и старый формат требуют пароль',
    (tester) async {
      final manager = await _manager();
      final saved = _SavedTiles();
      final server = manager.state.activeServer!;
      final spy = _LoginSpy();
      for (final bound in [true, false]) {
        saved.entries.add(
          SavedCredential(
            serverId: server.id,
            serverName: server.name,
            username: bound ? 'accountA' : 'legacyB',
            password: 'savedPassword',
            baseUrl: bound ? manager.state.currentBaseUrl : null,
          ),
        );
      }
      await manager.updateServer(server.id, name: 'Переименован');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            serverManagerProvider.overrideWithValue(manager),
            savedCredentialsServiceProvider.overrideWithValue(saved),
            offlineAuthVaultProvider.overrideWithValue(
              OfflineAuthVaultService(
                read: (_) async => null,
                write: (_, _) async {},
                delete: (_) async {},
              ),
            ),
            authProvider.overrideWith(() => spy),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LoginScreen(),
          ),
        ),
      );
      await tester.pump();
      Future<void> tap(String name) async {
        final tile = find.text(name).last;
        await tester.ensureVisible(tile);
        await tester.pump();
        await tester.tap(tile);
        await tester.pump(const Duration(milliseconds: 300));
      }

      await tap('legacyB');
      expect(spy.calls, isEmpty);
      await tap('accountA');
      expect(spy.calls, [server.url]);
      await manager.updateServer(server.id, url: 'https://other.invalid');
      await tester.pump();
      await tap('accountA');
      expect(spy.calls, [server.url]);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).last)
            .controller!
            .text,
        isEmpty,
      );
    },
  );
}
