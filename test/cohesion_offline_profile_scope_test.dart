import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Нужна остановка записи до её попадания на диск.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_cache_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/constants.dart';

const _a = 'http://127.0.0.1:18001/api/v1';
const _b = 'http://127.0.0.1:18002/api/v1';

APIUserResponse _employee(int id, {bool editable = true}) =>
    APIUserResponse.fromJson({
      'id': id,
      'organization_id': 5,
      'username': 'employee$id',
      'role': 'OPERATOR',
      'is_active': true,
      'email': 'test@example.invalid',
      'can_edit_offline': editable,
      'created_at': '2026-01-01T00:00:00Z',
    });

class _Disk extends InMemorySharedPreferencesStore {
  _Disk() : super.empty();
  String? reject;
  final entered = Completer<void>();
  Completer<void>? hold;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.$reject') return false;
    if (key == 'flutter.cached_current_user_v1' &&
        hold != null &&
        !entered.isCompleted) {
      entered.complete();
      await hold!.future;
    }
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final original = AppConstants.baseUrl;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'offline_legacy_owner_5': 7});
    AppConstants.baseUrl = _a;
    await TenantService.setOrganization(5);
    await UserCacheService.clear();
  });

  tearDown(() async {
    await UserCacheService.clear();
    await TenantService.clear();
    AppConstants.baseUrl = original;
    OfflineIdentityNotifier.attachmentScope = 'guest';
  });

  test(
    'Смена адреса до записи профиля не переносит запись на сервер Б',
    () async {
      final saving = UserCacheService.saveUser(_employee(7));
      AppConstants.baseUrl = _b;
      await saving;
      expect(await UserCacheService.getCachedUser(), isNull);
      expect(await UserCacheService.getSavedAt(), isNull);
      AppConstants.baseUrl = _a;
      expect((await UserCacheService.getCachedUser())?.id, 7);
    },
  );

  test(
    'Частичное сохранение не переносит JSON и время между адресами',
    () async {
      final prefs = await SharedPreferences.getInstance();
      const key = 'cached_current_user_v1';
      const server = 'cached_user_server_v1';
      const saved = 'cached_current_user_saved_at_v1';
      final a = OfflineIdentityNotifier.serverKey(_a);
      final b = OfflineIdentityNotifier.serverKey(_b);
      // Данные прежней версии с отдельным ключом хоста.
      await prefs.setString(key, jsonEncode(_employee(7).toJson()));
      await prefs.setString(server, a);
      await prefs.setString(saved, '2026-01-01T00:00:00Z');
      await UserCacheService.preload();
      expect(UserCacheService.current?.id, 7);
      expect((await UserCacheService.getSavedAt())?.year, 2026);
      await UserCacheService.saveUser(_employee(7));
      final bodyA = prefs.getString(key)!;
      AppConstants.baseUrl = _b;
      await UserCacheService.saveUser(_employee(7, editable: false));
      final bodyB = prefs.getString(key)!;
      expect(prefs.getString(server), b);
      // Записалась только метка Б, а профиль остался от А.
      await prefs.setString(key, bodyA);
      await UserCacheService.preload();
      expect(UserCacheService.current, isNull);
      expect(await UserCacheService.getCachedUser(), isNull);
      expect(await UserCacheService.getSavedAt(), isNull);
      // Обратный порядок сбоя, JSON от Б, метка от А.
      await prefs.setString(key, bodyB);
      await prefs.setString(server, a);
      AppConstants.baseUrl = _a;
      expect(await UserCacheService.getCachedUser(), isNull);
      AppConstants.baseUrl = _b;
      expect(await UserCacheService.getCachedUser(), isNull);
    },
  );

  test(
    'Профиль до появления метки сервера остаётся у исходного адреса',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'cached_current_user_v1',
        jsonEncode(_employee(7).toJson()),
      );
      await UserCacheService.preload();
      expect(UserCacheService.current?.id, 7);
      AppConstants.baseUrl = _b;
      await UserCacheService.preload();
      expect(UserCacheService.current, isNull);
      expect(await UserCacheService.getCachedUser(), isNull);
      AppConstants.baseUrl = '$_a/';
      expect((await UserCacheService.getCachedUser())?.id, 7);
    },
  );

  for (final failure in [
    'cached_user_server_v1',
    'cached_current_user_saved_at_v1',
  ]) {
    test(
      'Откат после сбоя записи $failure не открывает чужой профиль',
      () async {
        SharedPreferences.setMockInitialValues({});
        final disk = _Disk();
        SharedPreferencesStorePlatform.instance = disk;
        const key = 'cached_current_user_v1';
        const host = 'cached_user_server_v1';
        final a = OfflineIdentityNotifier.serverKey(_a);
        final b = OfflineIdentityNotifier.serverKey(_b);
        final prefs = await SharedPreferences.getInstance();
        final legacy = jsonEncode(_employee(7).toJson());
        await prefs.setString(key, legacy);
        await prefs.setString(host, a);
        AppConstants.baseUrl = _b;
        disk.reject = failure;
        await UserCacheService.saveUser(_employee(7, editable: false));
        // После перезапуска прежний клиент проверяет только внешний ключ.
        await prefs.reload();
        if (failure == host) {
          expect(prefs.getString(host), a);
          expect(prefs.getString(key), legacy);
        } else {
          expect(prefs.getString(host), isNotNull);
          expect(prefs.getString(host), isNot(isIn([a, b])));
          expect(prefs.getString(key), isNot(legacy));
        }
        await UserCacheService.preload();
        expect(UserCacheService.current, isNull);
        expect(await UserCacheService.getCachedUser(), isNull);
        AppConstants.baseUrl = _a;
        expect(
          (await UserCacheService.getCachedUser())?.canEditOffline,
          failure == host ? true : null,
        );
      },
    );
  }

  test(
    'Запоздалая запись А не перезаписывает новый профиль Б на диске',
    () async {
      SharedPreferences.setMockInitialValues({});
      final disk = _Disk()..hold = Completer<void>();
      SharedPreferencesStorePlatform.instance = disk;
      final old = UserCacheService.saveUser(_employee(7));
      await disk.entered.future;
      AppConstants.baseUrl = _b;
      final next = UserCacheService.saveUser(_employee(7, editable: false));
      await Future<void>.delayed(Duration.zero);
      disk.hold!.complete();
      await Future.wait([old, next]);
      await (await SharedPreferences.getInstance()).reload();
      await UserCacheService.preload();
      expect(UserCacheService.current?.canEditOffline, isFalse);
      expect((await UserCacheService.getCachedUser())?.canEditOffline, isFalse);
    },
  );

  for (final preload in [false, true]) {
    test(
      'Одинаковые ID двух серверов, профиль Б ожидается, preload=$preload',
      () async {
        await UserCacheService.saveUser(_employee(7));
        if (preload) await UserCacheService.preload();
        expect(UserCacheService.current?.id, 7);
        AppConstants.baseUrl = _b;
        final next = Completer<APIUserResponse>();
        final scope = ProviderContainer(
          overrides: [
            currentUserProvider.overrideWith((_) => next.future),
            usersWithPresenceProvider.overrideWithBuild((_, _) => UsersState()),
          ],
        );
        addTearDown(scope.dispose);
        await scope.read(offlineIdentityProvider.notifier).activate(7);
        expect(scope.read(currentUserProvider).isLoading, isTrue);
        expect(
          (
            UserCacheService.current?.id,
            scope.read(canReadOfflineProvider),
            scope.read(canEditOfflineProvider),
          ),
          (null, false, false),
        );
        next.complete(_employee(7, editable: false));
        await scope.read(currentUserProvider.future);
        expect(scope.read(canReadOfflineProvider), isTrue);
        expect(scope.read(canEditOfflineProvider), isFalse);
      },
    );
  }

  for (final switchServer in [false, true]) {
    test(
      'Предыдущий AsyncData во время смены владельца, другой сервер=$switchServer',
      () async {
        final first = _employee(7);
        await UserCacheService.saveUser(first);
        final next = Completer<APIUserResponse>();
        final scope = ProviderContainer(
          overrides: [
            usersWithPresenceProvider.overrideWithBuild((_, _) => UsersState()),
            currentUserProvider.overrideWith((ref) {
              ref.watch(offlineIdentityProvider);
              return AppConstants.baseUrl == _a &&
                      ref.read(offlineIdentityProvider).user == 7
                  ? Future.value(first)
                  : next.future;
            }),
          ],
        );
        addTearDown(scope.dispose);
        final identity = scope.read(offlineIdentityProvider.notifier);
        await identity.activate(7);
        final previous = scope.read(offlineIdentityProvider);
        scope.listen(canReadOfflineProvider, (_, _) {});
        scope.listen(canEditOfflineProvider, (_, _) {});
        await scope.read(currentUserProvider.future);
        expect(scope.read(canReadOfflineProvider), isTrue);
        expect(scope.read(canEditOfflineProvider), isTrue);
        if (switchServer) AppConstants.baseUrl = _b;
        final id = switchServer ? 7 : 8;
        await identity.activate(id);
        expect(
          scope.read(offlineIdentityProvider).folder,
          isNot(previous.folder),
        );
        final loading = scope.read(currentUserProvider);
        expect(loading.isLoading, isTrue);
        expect(loading.value, same(first));
        expect(
          (
            scope.read(canReadOfflineProvider),
            scope.read(canEditOfflineProvider),
          ),
          (false, false),
        );
        next.complete(_employee(id, editable: false));
        await scope.read(currentUserProvider.future);
        expect(scope.read(canReadOfflineProvider), isTrue);
        expect(scope.read(canEditOfflineProvider), isFalse);
      },
    );
  }
}
