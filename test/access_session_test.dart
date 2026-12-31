import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_auth_vault_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

const _server = 'https://one.invalid/api/v1';
const _other = 'https://two.invalid/api/v1';
const _read = PermissionKey.accountRead;
const _grant = PermissionSnapshot(
  version: 3,
  isLoaded: true,
  isAdmin: true,
  permissions: {_read: true, PermissionKey.financeCashier: true},
);

class _Owner extends OfflineIdentityNotifier {
  @override
  OfflineIdentity build() => _owner(7);
  void change(int id) => state = _owner(id);
}

OfflineIdentity _owner(int id) => (
  org: 10,
  user: id,
  suffix: '_u$id',
  folder: '${OfflineIdentityNotifier.serverKey(_server)}_10_$id',
);

Map<String, dynamic> _response({
  int user = 7,
  int? org = 10,
  int version = 3,
}) => {
  'user_id': user,
  'organization_id': org,
  'version': version,
  'is_admin': true,
  'role': 'ADMIN',
  'permissions': _grant.permissions,
};

void main() {
  test('Каждое право требует загруженного явного разрешения, включая администратора', () {
    for (final admin in [false, true]) {
      final granted = PermissionSnapshot(
        isLoaded: true,
        isAdmin: admin,
        permissions: {for (final key in [...PermissionKey.allKeys, 'unknown.flag']) key: true},
      );
      final revoked = granted.copyWith(
        permissions: {for (final key in PermissionKey.allKeys) key: false},
      );
      final pending = granted.copyWith(isLoaded: false);
      for (final key in PermissionKey.allKeys) {
        expect(granted.allowsAction(key), isTrue, reason: key);
        expect(revoked.allowsAction(key), isFalse, reason: key);
        expect(pending.allowsAction(key), isFalse, reason: key);
      }
      expect(granted.allowsAction('unknown.flag'), isFalse);
    }
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer scope;
  late PermissionStateNotifier rights;
  late SharedPreferences prefs;
  late Dio dio;
  late _Owner owner;
  late Future<Map<String, dynamic>> Function() response;
  late int calls;
  late int status;

  PermissionSnapshot now() => scope.read(permissionStateProvider);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    await TenantService.setOrganization(10);
    calls = 0;
    status = 200;
    response = () async => _response();
    dio = Dio(BaseOptions(baseUrl: _server))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) async {
            calls++;
            expect(request.extra[offlineSkipFallbackExtraKey], true);
            expect(request.extra[offlineNoStoreExtraKey], true);
            if (status != 200) {
              return handler.reject(
                DioException.badResponse(
                  statusCode: status,
                  requestOptions: request,
                  response: Response(
                    requestOptions: request,
                    statusCode: status,
                  ),
                ),
              );
            }
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: await response(),
              ),
            );
          },
        ),
      );
    scope = ProviderContainer.test(
      overrides: [
        dioProvider.overrideWithValue(dio),
        offlineIdentityProvider.overrideWith(_Owner.new),
        offlineAuthVaultProvider.overrideWithValue(
          OfflineAuthVaultService(
            read: (_) async => null,
            write: (_, _) async {},
            delete: (_) async {},
          ),
        ),
      ],
    );
    owner = scope.read(offlineIdentityProvider.notifier) as _Owner;
    rights = scope.read(permissionStateProvider.notifier);
    await rights.restoreCached();
    addTearDown(dio.close);
    addTearDown(TenantService.clear);
  });

  test(
    'Кэш без однозначного владельца не даёт прав при автономном входе',
    () async {
      final service = scope.read(permissionServiceProvider);
      await service.saveToCache(_grant);
      const key = 'permission_cache_v1';
      final data = jsonDecode(prefs.getString(key)!) as Map<String, dynamic>;
      expect((await service.loadCachedPermissions())?.isAdmin, isTrue);
      final standalone = PermissionService(dio);
      await standalone.saveToCache(_grant.copyWith(isAdmin: false));
      expect(await PermissionService(dio).loadCachedPermissions(), isNull);
      await standalone.clearCache();
      expect((await service.loadCachedPermissions())?.isAdmin, isTrue);
      for (final broken in [
        {...data}..remove('server'),
        {...data}..remove('user'),
        {...data, 'user': null},
        {...data, 'user': 8},
        {...data, 'org': 11},
        {...data, 'server': OfflineIdentityNotifier.serverKey(_other)},
      ]) {
        await prefs.setString(key, jsonEncode(broken));
        expect(await service.loadCachedPermissions(), isNull);
      }
    },
  );

  test(
    'Смена пользователя, организации или сеанса снимает прежний допуск',
    () async {
      expect(await rights.verifyFromServer(), isTrue);
      expect(now().hasPermission(_read), isTrue);
      owner.change(8);
      await scope.read(permissionStateProvider.notifier).restoreCached();
      expect(now().isLoaded, isFalse);
      expect(now().isAdmin, isFalse);
      owner.change(7);
      await scope.read(permissionStateProvider.notifier).restoreCached();
      expect(now().hasPermission(_read), isTrue);
      expect(scope.read(permissionCheckProvider), PermissionCheck.idle);
      await TenantService.setOrganization(12);
      await scope.read(permissionStateProvider.notifier).restoreCached();
      expect(now().isLoaded, isFalse);
    },
  );

  test('Явно чужой HTTP-ответ не подтверждает права', () async {
    for (final payload in [
      _response(user: 8),
      _response(org: 11),
      _response(org: null),
    ]) {
      response = () async => payload;
      expect(await rights.verifyFromServer(), isFalse);
      expect(now().isLoaded, isFalse);
      expect(scope.read(permissionCheckProvider), PermissionCheck.failed);
    }
    expect(calls, 3);
  });

  test(
    'При старте старая версия WS не опережает новый локальный отзыв',
    () async {
      final revoked = _grant.copyWith(
        permissions: {_read: false},
        version: 7,
        isAdmin: false,
      );
      await rights.restoreSnapshot(revoked);
      owner.change(8);
      await scope.read(permissionStateProvider.notifier).restoreCached();
      owner.change(7);
      final current = scope.read(permissionStateProvider.notifier);
      current.applyServerUpdate({
        ..._response(version: 6),
        'full_permissions': _grant.permissions,
      });
      expect(now().hasPermission(_read), isFalse);
      await current.restoreCached();
      expect(now().version, 7);
      expect(now().hasPermission(_read), isFalse);
      expect(now().isAdmin, isFalse);
      expect(calls, 0);
    },
  );

  test('HTTP до отзыва по WS с той же версией не возвращает доступ', () async {
    await rights.restoreSnapshot(_grant);
    final started = Completer<void>();
    final delayed = Completer<Map<String, dynamic>>();
    response = () {
      started.complete();
      return delayed.future;
    };
    final verifying = rights.verifyFromServer();
    await started.future;
    rights.applyDelta({_read: false}, null, 4);
    delayed.complete(_response(version: 4));
    expect(await verifying, isFalse);
    expect(now().hasPermission(_read), isFalse);
    expect(
      (await scope.read(permissionServiceProvider).loadCachedPermissions())
          ?.hasPermission(_read),
      isFalse,
    );
  });

  test(
    'Матрица действует даже для администратора и до завершения загрузки',
    () {
      final matrix = PermissionSnapshot(
        isLoaded: true,
        isAdmin: true,
        permissions: {
          for (final key in PermissionKey.allKeys) key: true,
          _read: false,
          'unknown': true,
        },
      );
      for (final key in PermissionKey.allKeys) {
        expect(matrix.hasPermission(key), key != _read, reason: key);
        expect(
          matrix.copyWith(isLoaded: false).hasPermission(key),
          isFalse,
          reason: key,
        );
      }
      expect(matrix.hasPermission('unknown'), isFalse);
    },
  );

  test('После завершения сеанса HTTP и WS не восстанавливают допуск', () async {
    await rights.restoreSnapshot(_grant);
    final started = Completer<void>();
    final delayed = Completer<Map<String, dynamic>>();
    response = () {
      started.complete();
      return delayed.future;
    };
    final verifying = rights.verifyFromServer();
    await started.future;
    scope.read(tokenRefreshCoordinatorProvider).invalidateSession();
    await scope.read(permissionStateProvider.notifier).restoreCached();
    expect(now().isLoaded, isFalse);
    expect(scope.read(permissionCheckProvider), PermissionCheck.idle);
    expect(
      rights.applyServerUpdate({
        ..._response(version: 4),
        'full_permissions': _grant.permissions,
      }),
      isFalse,
    );
    delayed.complete(_response(version: 5));
    expect(await verifying, isFalse);
    expect(now().isLoaded, isFalse);
    expect(scope.read(permissionCheckProvider), PermissionCheck.idle);
  });

  test('Ответ от прежнего сервера нельзя записать в новый кэш', () async {
    final started = Completer<void>();
    final delayed = Completer<Map<String, dynamic>>();
    response = () {
      started.complete();
      return delayed.future;
    };
    final verifying = rights.verifyFromServer();
    await started.future;
    dio.options.baseUrl = _other;
    delayed.complete(_response());
    expect(await verifying, isFalse);
    expect(now().isLoaded, isFalse);
    expect(
      await scope.read(permissionServiceProvider).loadCachedPermissions(),
      isNull,
    );
  });

  test(
    'WS проверяет владельца, версию и роль, полный снимок заменяет старые права',
    () async {
      await rights.restoreSnapshot(_grant);
      final event = {
        ..._response(version: 4),
        'role': 'DISPATCHER',
        'is_admin': false,
        'changes': {_read: false},
      };
      for (final foreign in [
        {...event, 'user_id': 8},
        {...event, 'organization_id': 11},
        {...event, 'organization_id': null},
        {...event, 'version': 2},
      ]) {
        expect(rights.applyServerUpdate(foreign), isFalse);
        expect(now(), same(_grant));
      }
      expect(rights.applyServerUpdate({...event, 'version': 3}), isTrue);
      expect(now(), same(_grant));
      expect(rights.applyServerUpdate(event), isTrue);
      expect(now().isAdmin, isFalse);
      expect(now().hasPermission(_read), isFalse);
      expect(now().hasPermission(PermissionKey.financeCashier), isTrue);
      expect(
        rights.applyServerUpdate({
          ...event,
          'version': 8,
          'full_permissions': {_read: true},
        }),
        isTrue,
      );
      expect(now().hasPermission(_read), isTrue);
      expect(now().hasPermission(PermissionKey.financeCashier), isFalse);
      expect(calls, 0);
    },
  );

  test(
    'WS с пропуском версий закрывает прежние права до полной проверки',
    () async {
      await rights.restoreSnapshot(_grant);
      final delayed = Completer<Map<String, dynamic>>();
      response = () => delayed.future;
      expect(
        rights.applyServerUpdate({
          ..._response(version: 6),
          'changes': {PermissionKey.accountCreate: true},
        }),
        isTrue,
      );
      expect(now().hasPermission(_read), isFalse);
      expect(now().hasPermission(PermissionKey.accountCreate), isFalse);
      expect(now().isAdmin, isFalse);
      expect(scope.read(permissionCheckProvider), PermissionCheck.checking);
      delayed.complete(_response(version: 5));
      expect(await rights.verifyFromServer(), isFalse);
      expect(calls, 1);
      expect(now().version, 6);
      final cached = await scope
          .read(permissionServiceProvider)
          .loadCachedPermissions();
      expect(cached?.hasPermission(_read), isFalse);
      response = () async => _response(version: 6);
      expect(await rights.verifyFromServer(), isTrue);
      expect(now().hasPermission(_read), isTrue);
    },
  );

  test(
    'Прежний WS без роли сразу снимает права, новый доступ даёт свежий GET',
    () async {
      await rights.restoreSnapshot(_grant);
      final delayed = Completer<Map<String, dynamic>>();
      response = () => delayed.future;
      expect(
        rights.applyServerUpdate({
          'user_id': 7,
          'version': 4,
          'full_permissions': {_read: false, PermissionKey.accountCreate: true},
        }),
        isTrue,
      );
      expect(now().hasPermission(_read), isFalse);
      expect(now().hasPermission(PermissionKey.accountCreate), isFalse);
      expect(now().isAdmin, isFalse);
      delayed.complete({
        ..._response(version: 4),
        'role': 'DISPATCHER',
        'is_admin': false,
        'permissions': {PermissionKey.accountCreate: true},
      });
      expect(await rights.verifyFromServer(), isTrue);
      expect(calls, 1);
      expect(now().hasPermission(PermissionKey.accountCreate), isTrue);
      expect(now().isAdmin, isFalse);
      expect(now().hasPermission(_read), isFalse);
    },
  );

  test(
    'Сбой сети сохраняет автономные права, отказ /permissions/me отзывает их',
    () async {
      await rights.restoreSnapshot(_grant);
      status = 503;
      expect(await rights.verifyFromServer(), isFalse);
      expect(now().hasPermission(_read), isTrue);
      status = 403;
      expect(await rights.verifyFromServer(), isFalse);
      expect(scope.read(permissionCheckProvider), PermissionCheck.failed);
      expect(now().hasPermission(_read), isFalse);
      expect(now().isAdmin, isFalse);
      final cached = await scope
          .read(permissionServiceProvider)
          .loadCachedPermissions();
      expect(cached?.hasPermission(_read), isFalse);
      expect(cached?.isAdmin, isFalse);
    },
  );

  test(
    'Изменения доступа обходят очередь и повторы, обычный профиль сохраняет заголовок и офлайн-путь',
    () async {
      final seen = <RequestOptions>[];
      final network = Dio(BaseOptions(baseUrl: _server))
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              seen.add(request);
              handler.reject(
                DioException(
                  requestOptions: request,
                  type: DioExceptionType.connectionError,
                ),
              );
            },
          ),
        );
      addTearDown(network.close);
      final users = UserService(network);
      for (final invoke in <Future<void> Function()>[
        () => users.registerUser(
          username: 'test',
          email: 'test@example.invalid',
          password: 'test',
        ),
        () => users.updateUserByAdmin(
          userId: 7,
          role: 'DISPATCHER',
          ifUnmodifiedSince: 'v2',
        ),
        () => users.updateUserByAdmin(userId: 7, username: 'new_login'),
        () => users.updateUserByAdmin(userId: 7, isActive: false),
        () => users.updateUserByAdmin(userId: 7, isBlocked: false),
        () => users.updateUserByAdmin(userId: 7, canEditOffline: false),
        () => users.changeUserPasswordByAdmin(userId: 7, newPassword: 'test'),
        () => users.changeMyPassword(oldPassword: 'test', newPassword: 'test'),
        () => users.deleteMyAccount(password: 'test'),
        () => users.deactivateUser(7),
        () => users.activateUser(7),
        () => users.blockUser(7),
        () => users.unblockUser(7),
        () => users.deleteUser(7),
      ]) {
        final before = seen.length;
        await expectLater(invoke(), throwsA(isA<DioException>()));
        expect(seen, hasLength(before + 1));
        for (final key in [
          offlineBypassExtraKey,
          offlineNoStoreExtraKey,
          offlineSkipFallbackExtraKey,
          retrySkipExtraKey,
        ]) {
          expect(
            seen.last.extra[key],
            isTrue,
            reason: '${seen.last.path} $key',
          );
        }
      }
      expect(seen[1].headers['If-Unmodified-Since'], 'v2');
      await expectLater(
        users.updateUserByAdmin(
          userId: 7,
          firstName: 'Тест',
          ifUnmodifiedSince: 'v3',
        ),
        throwsA(isA<DioException>()),
      );
      expect(seen.last.headers['If-Unmodified-Since'], 'v3');
      expect(seen.last.extra[offlineBypassExtraKey], isNull);
      expect(seen.last.extra[offlineSkipFallbackExtraKey], isNull);
    },
  );
}
