import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/list_revalidation.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'offline/fake_adapter.dart';

class _Storage extends Fake implements SecureStorageService {
  String token = 'old';
  @override
  Future<String?> getAccessToken() async => token;
  @override
  Future<String?> getRefreshToken() async => 'refresh';
  @override
  Future<void> saveAccessToken(String token) async => this.token = token;
  @override
  Future<String?> readSecret(String key) async => null;
}

class _Device extends Fake implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => 'local';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'dioProvider: 401 фонового GET, один refresh и одна доставка после повтора',
    () async {
      SharedPreferences.setMockInitialValues({});
      await TenantService.setOrganization(7);
      addTearDown(TenantService.clear);
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final manager = ServerManagerNotifier(
        read: (_) async => null,
        write: (_, _) async {},
        onServerSwitch: () async {},
      );
      addTearDown(manager.dispose);
      final storage = _Storage();
      final adapter = FakeAdapter()
        ..on(
          'POST',
          '/api/v1/auth/refresh',
          (_) => const FakeReply(200, {'access_token': 'fresh'}),
        )
        ..on(
          'GET',
          '/api/v1/tariffs/',
          (r) => r.headers['Authorization'] == 'Bearer old'
              ? const FakeReply(401)
              : const FakeReply(200, [
                  {'id': 1, 'rate': 49, 'is_active': true},
                ]),
        );
      final refresh = fakeDio(adapter);
      addTearDown(refresh.close);
      final coordinator = TokenRefreshCoordinator(storage, refreshDio: refresh);
      final app = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          serverManagerProvider.overrideWithValue(manager),
          secureStorageServiceProvider.overrideWithValue(storage),
          deviceIdServiceProvider.overrideWithValue(_Device()),
          tokenRefreshCoordinatorProvider.overrideWithValue(coordinator),
          noNetworkInterfaceProvider.overrideWithValue(false),
          serverReachabilityProvider.overrideWith(
            () => ServerReachabilityNotifier(() async => true),
          ),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              isLoaded: true,
              permissions: {PermissionKey.accountRead: true},
            ),
          ),
        ],
      );
      addTearDown(app.dispose);
      await app.read(offlineIdentityProvider.notifier).activate(3);
      app.read(serverReachabilityProvider.notifier).recordSuccessFast();
      final store = app.read(offlineCacheStoreProvider);
      await store.ensureOwner(3);
      await store.putRecords(OfflineCollections.tariff, [
        const OfflineRecord('1', {'id': 1, 'rate': 42, 'is_active': true}),
      ]);
      await store.markWarmed('all');
      final dio = app.read(dioProvider)..httpClientAdapter = adapter;
      addTearDown(dio.close);
      final read = ListRevalidation();
      final initial = await dio.get('/tariffs/', options: read.options());
      expect(initial.extra[offlineCacheExtraKey], isTrue);
      expect(initial.data.single['rate'], 42);
      final arrived = Completer<void>();
      final values = <int>[];
      read.listen((response) {
        values.add(response.data.single['rate'] as int);
        arrived.complete();
      });
      await arrived.future.timeout(const Duration(seconds: 5));
      expect(
        (await store.getRecord(OfflineCollections.tariff, '1'))?['rate'],
        49,
      );
      expect(values, [49]);
      expect(adapter.calls, [
        'GET /api/v1/tariffs/',
        'POST /api/v1/auth/refresh',
        'GET /api/v1/tariffs/',
      ]);
      expect(coordinator.active, isTrue);
      expect(storage.token, 'fresh');
    },
  );
}
