import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/api_models.dart' show APIUserResponse;
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/accounts_bulk_service.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/user_cache_service.dart';
import 'package:teploservice_flutter/services/write_receipt.dart';

import 'fake_adapter.dart';

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot();

  void grant([String? key]) {
    state = PermissionSnapshot(
      isLoaded: true,
      permissions: {PermissionKey.savedLocationRead: true, ?key: true},
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const owner = OutboxActorScope(organizationId: 7, userId: 4);
  late AppDatabase db;
  late ProviderContainer container;
  late _Rights rights;
  late LocationService locations;
  late SyncRepository repo;
  late FakeAdapter server;
  late OfflineOutboxRepository receipts;
  late Dio dio;
  final house = SavedLocationResponse(
    id: 111,
    name: '111',
    latitude: 42,
    longitude: 47,
    canDelete: true,
    createdAt: '2026-01-02T10:00:00Z',
  );
  final denied = throwsA(isA<DioException>().having((e) => e.response?.statusCode, 'status', 403));
  Future<List<OfflineOutboxDb>> pending() => receipts.getUnsyncedForOrganization(7, userId: 4);
  Future<void> checkUnchanged() async {
    expect(await pending(), isEmpty);
    expect(await repo.getPendingChanges(), isEmpty);
    expect((await repo.watchAllLocations().first).single.name, '111');
  }

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    receipts = OfflineOutboxRepository(db);
    dio = fakeDio(server = FakeAdapter());
    dio.interceptors.add(
      WriteReceiptInterceptor(
        repository: () => receipts,
        actor: () => owner,
        online: () => true,
        allowReplay: () => true,
      ),
    );
    rights = _Rights();
    container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        databaseProvider.overrideWithValue(db),
        permissionStateProvider.overrideWith(() => rights),
        isOfflineProvider.overrideWithValue(false),
        canEditOfflineProvider.overrideWithValue(true),
      ],
    );
    container.read(permissionStateProvider);
    locations = container.read(locationServiceProvider);
    repo = container.read(syncRepositoryProvider);
    await repo.upsertSavedLocations([house]);
  });

  tearDown(() async {
    container.dispose();
    dio.close();
    await db.close();
  });

  test('Загрузка каталога не использует оставшийся профиль другого сотрудника или организации', () async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(UserCacheService.clear);
    await UserCacheService.saveUser(APIUserResponse.fromJson({
      'id': 4,
      'organization_id': 7,
      'username': 'office',
      'email': 'office@example.invalid',
      'role': 'OFFICE_WORKER',
      'is_active': true,
      'created_at': '2026-01-01T00:00:00Z',
    }));
    APIUserResponse? profile(int user, int org) =>
        cachedOfflineUser((org: org, user: user, folder: 'fixture', suffix: '_fixture'));
    expect(profile(4, 7)?.id, 4);
    expect(profile(5, 7), isNull);
    expect(profile(4, 8), isNull);
  });

  test('До загрузки прав и с одним чтением нет удаления, слияния и записей в очереди', () async {
    await expectLater(locations.deleteSavedLocation(111), denied);
    rights.grant();
    expect(container.read(writeAccessProvider), isTrue);
    await expectLater(locations.deleteSavedLocation(111), denied);
    await expectLater(locations.deleteSavedLocation(111, force: true), denied);
    await expectLater(locations.bulkDeleteLocations([111], force: true), denied);
    await expectLater(locations.deleteUnlinkedLocations(force: true), denied);
    await expectLater(locations.mergeLocations(sourceId: 111, targetId: 2, deviceId: 'local'), denied);
    await expectLater(container.read(accountsBulkServiceProvider).dedupeLocations(), denied);
    await expectLater(locations.setOffBalance(111, isOffBalance: true), denied);
    await expectLater(locations.assignBoilerHouse(111, boilerHouseId: 12), denied);
    await expectLater(locations.updateSavedLocation(111, SavedLocationUpdate(name: 'Другой')), denied);
    final other = SavedLocationCreate(name: 'Другой', latitude: 42, longitude: 47);
    await expectLater(locations.createSavedLocation(other), denied);
    await expectLater(locations.batchCreateSavedLocations([other]), denied);
    expect(server.calls, isEmpty);
    await checkUnchanged();
  });

  test('При потере права после резервирования команды сеть и локальная запись не затронуты', () async {
    rights.grant(PermissionKey.savedLocationDelete);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          expect(await pending(), hasLength(1));
          rights.grant();
          handler.next(options);
        },
      ),
    );
    await expectLater(locations.deleteSavedLocation(111), denied);
    expect(server.calls, isEmpty);
    await checkUnchanged();
  });

  test('Окончательный отказ 403 на сервере оставляет дом и снимает резерв', () async {
    rights.grant(PermissionKey.savedLocationDelete);
    server.on(
      'DELETE',
      '/api/v1/locations/111',
      (_) => const FakeReply(403, {'detail': 'permission_denied'}),
    );
    await expectLater(locations.deleteSavedLocation(111), denied);
    expect(server.calls, ['DELETE /api/v1/locations/111']);
    await checkUnchanged();
  });

  test('После конфликта форсированное удаление ещё раз требует права', () async {
    rights.grant(PermissionKey.savedLocationDelete);
    server.on(
      'DELETE',
      '/api/v1/locations/111',
      (_) => const FakeReply(409, {
        'blockers': {'accounts': 1},
      }),
    );
    await expectLater(
      locations.deleteSavedLocation(111),
      throwsA(isA<DioException>().having((e) => e.response?.statusCode, 'status', 409)),
    );
    rights.grant(PermissionKey.savedLocationUpdate);
    await expectLater(locations.deleteSavedLocation(111, force: true), denied);
    expect(server.calls, hasLength(1));
    await checkUnchanged();
    rights.grant(PermissionKey.savedLocationDelete);
    server.on('DELETE', '/api/v1/locations/111', (request) {
      expect(request.queryParameters['force'], isTrue);
      return const FakeReply(204);
    });
    await locations.deleteSavedLocation(111, force: true);
    expect(await repo.watchAllLocations().first, isEmpty);
    expect(await pending(), isEmpty);
  });

  test('Офлайн-правка требует и автономного режима, и права на изменение дома', () async {
    Future<void> edit() =>
        repo.saveLocationEditOffline(local: house, payload: {'name': '111'}, baseVersion: null);
    rights.grant(PermissionKey.savedLocationDelete);
    await expectLater(edit(), throwsStateError);
    await checkUnchanged();
    rights.grant(PermissionKey.savedLocationUpdate);
    await edit();
    expect((await repo.getPendingChanges()).single.actionType, 'update');
    expect(server.calls, isEmpty);
  });

  test('Отзыв во время локальной транзакции откатывает и карточку, и запись очереди', () async {
    var checks = 0;
    final closing = SyncRepository(db, canQueueHouseEdit: () => ++checks == 1);
    final changed = SavedLocationResponse.fromJson({...house.toJson(), 'name': 'Изменено'});
    await expectLater(
      closing.saveLocationEditOffline(local: changed, payload: {'name': changed.name}, baseVersion: null),
      throwsStateError,
    );
    expect(checks, 2);
    await checkUnchanged();
  });

  test('После обрыва и отзыва удаления проверяется только квитанция', () async {
    rights.grant(PermissionKey.savedLocationDelete);
    server.on('DELETE', '/api/v1/locations/111', (_) => const FakeReply.offline());
    await expectLater(locations.deleteSavedLocation(111), throwsA(isA<DioException>()));
    rights.grant();
    final worker = OutboxSyncService(
      repository: receipts,
      dio: dio,
      actorScope: () => owner,
      isServerUnreachable: () => false,
      canReplay: () => true,
      allowMutation: (p) => container.read(permissionStateProvider).hasPermission(p['permission'] as String),
    );
    addTearDown(worker.dispose);
    server.on('GET', '/api/v1/sync/write-receipt', (_) => const FakeReply(200, {'state': 'unknown'}));
    expect(await worker.syncNow(), 0);
    expect(server.calls, ['DELETE /api/v1/locations/111', 'GET /api/v1/sync/write-receipt']);
    expect((await pending()).single.status, OutboxStatus.failedNeedsReview);
    expect((await repo.watchAllLocations().first).single.id, 111);
  });
}
