import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/screens/management_company_list_screen.dart';
import 'package:teploservice_flutter/screens/management_company_detail_screen.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/providers/management_company_providers.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/comment_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/incident_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/management_company_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'offline/fake_adapter.dart';

const first = '6bb88501-fd8f-4094-a26c-31b7b08aa981';
const second = '70a85113-52ca-4711-9c86-5137db2cc261';
const base = '2026-01-01T10:00:00Z';
const revised = '2026-01-02T10:00:00Z';
Map<String, dynamic> row(String id, String name, {String version = base}) => {
  'id': id,
  'name': name,
  'created_at': base,
  'updated_at': version,
  'location_uuids': ['house'],
  'phone': '123',
};
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer scope;
  late SyncRepository repo;
  late OfflineCacheStore store;
  late FakeAdapter server;
  late SyncWorker worker;
  setUp(() async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    server = FakeAdapter();
    final remote = fakeDio(server);
    final offline = fakeDio(FakeAdapter());
    addTearDown(remote.close);
    addTearDown(offline.close);
    scope = ProviderContainer.test(
      overrides: [
        databaseProvider.overrideWithValue(db),
        isOfflineProvider.overrideWithValue(true),
        canEditOfflineProvider.overrideWithValue(true),
        permissionStateProvider.overrideWithBuild(
          (_, _) => const PermissionSnapshot(
            isLoaded: true,
            permissions: {
              'management_company.read': true,
              'management_company.update': true,
              'management_company.create': true,
            },
          ),
        ),
        currentOrganizationProvider.overrideWithBuild((_, _) => 17),
        offlineIdentityProvider.overrideWithBuild(
          (_, _) => (org: 17, user: 8, suffix: '_8', folder: 'test_8'),
        ),
        dioProvider.overrideWithValue(offline),
      ],
    );
    repo = scope.read(syncRepositoryProvider);
    store = scope.read(offlineCacheStoreProvider);
    offline.interceptors.add(OfflineCacheInterceptor(() => store, () => true));
    await store.putRecords(OfflineCollections.managementCompany, [
      OfflineRecord(first, row(first, 'Исходная')),
    ]);
    await store.markWarmed('management_companies');
    worker = SyncWorker(
      repository: repo,
      incidentService: IncidentService(
        remote,
        repo,
        DeviceIdService(SecureStorageService()),
      ),
      boilerHouseService: BoilerHouseService(remote, repo),
      locationService: LocationService(remote, repo),
      mcService: ManagementCompanyService(remote),
      commentService: CommentService(remote),
      cacheStore: store,
      dio: remote,
      isServerUnreachable: () => false,
      probeServer: () async => true,
    );
    addTearDown(worker.dispose);
  });

  test(
    'Изолированный справочник. Офлайн-правка перекрывает старый снимок в списке и карточке',
    () async {
      await repo.enqueueChange(
        entityType: 'management_company',
        actionType: 'update',
        payload: {'company_id': first, 'name': 'Правка', 'phone': null},
        baseVersion: base,
      );
      scope.listen(managementCompaniesProvider, (_, _) {});
      final list = await scope.read(managementCompaniesProvider.future);
      expect(list.single.name, 'Правка');
      scope.listen(managementCompanyDetailProvider(first), (_, _) {});
      final detail = await scope.read(
        managementCompanyDetailProvider(first).future,
      );
      expect(detail.name, 'Правка');
      expect(detail.phone, isNull);
      expect(detail.locationUUIDs, ['house']);
      expect(detail.updatedAt, base);
      server.on(
        'PUT',
        '/api/v1/management-companies/$first',
        (_) => FakeReply(200, row(first, 'Принята', version: revised)),
      );
      expect(await worker.syncPending(), 1);
      expect(server.requests.single.headers['If-Unmodified-Since'], base);
      expect(
        (await store.getRecord(
          OfflineCollections.managementCompany,
          first,
        ))!['name'],
        'Принята',
      );
      expect(
        (await scope.refresh(
          managementCompanyDetailProvider(first).future,
        )).name,
        'Принята',
      );
    },
  );

  test(
    'Локальное создание и правка получают UUID и версию ответа в одном проходе',
    () async {
      await repo.enqueueChange(
        entityType: 'management_company',
        actionType: 'create',
        payload: {'name': 'Новая'},
      );
      scope.listen(managementCompaniesProvider, (_, _) {});
      final list = await scope.read(managementCompaniesProvider.future);
      expect(list, hasLength(2));
      final local = list.singleWhere((c) => c.name == 'Новая');
      await repo.enqueueChange(
        entityType: 'management_company',
        actionType: 'update',
        payload: {'company_id': local.id, 'name': 'Новая с правкой'},
      );
      expect(
        (await scope.refresh(
          managementCompaniesProvider.future,
        )).singleWhere((c) => c.id == local.id).name,
        'Новая с правкой',
      );
      final card = managementCompanyDetailProvider(local.id);
      scope.listen(card, (_, _) {});
      expect((await scope.read(card.future)).name, 'Новая с правкой');
      server.on(
        'POST',
        '/api/v1/management-companies/',
        (_) => FakeReply(200, row(second, 'Новая')),
      );
      server.on(
        'PUT',
        '/api/v1/management-companies/$second',
        (_) => FakeReply(200, row(second, 'Новая с правкой', version: revised)),
      );
      expect(await worker.syncPending(), 2);
      expect(server.requests.last.headers['If-Unmodified-Since'], base);
      expect(server.requests.last.data['name'], 'Новая с правкой');
      expect(server.requests.first.headers['Idempotency-Key'], isNotEmpty);
      expect(await repo.getPendingChanges(), isEmpty);
      final updated = await scope.refresh(managementCompaniesProvider.future);
      expect(updated.map((c) => c.id), unorderedEquals([first, second]));
      final synced = await scope.refresh(card.future);
      expect(synced.id, second);
      expect(synced.name, 'Новая с правкой');
      expect(synced.updatedAt, revised);
    },
  );

  test(
    'Форма, открытая до POST, использует полученный UUID даже после очистки очереди',
    () async {
      await repo.queueCompanyEdit({'name': 'Создана локально'}, null);
      scope.listen(managementCompaniesProvider, (_, _) {});
      final local = (await scope.read(
        managementCompaniesProvider.future,
      )).singleWhere((c) => c.id != first);
      server.on(
        'POST',
        '/api/v1/management-companies/',
        (_) =>
            FakeReply(200, row(second, 'Создана локально', version: revised)),
      );
      expect(await worker.syncPending(), 1);
      expect(await repo.getPendingChanges(), isEmpty);
      await repo.queueCompanyEdit({
        'company_id': local.id,
        'name': 'Ещё одна правка',
      }, null);
      final data = SyncRepository.decodePayload(
        (await repo.getPendingChanges()).single,
      );
      expect(data['company_id'], second);
      expect(data[SyncRepository.baseVersionField], revised);
      final rows = await scope.refresh(managementCompaniesProvider.future);
      expect(rows.singleWhere((c) => c.id == second).name, 'Ещё одна правка');
      expect(rows.any((c) => c.id == local.id), isFalse);
    },
  );

  testWidgets(
    'Изолированный запуск. Форма УК создаёт и изменяет запись без сети, открытая карточка принимает UUID',
    (t) async {
      t.view.physicalSize = const Size(1024, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: const MaterialApp(home: ManagementCompanyListScreen()),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Исходная'), findsOneWidget);
      await t.tap(find.byTooltip('Добавить УК'));
      await t.pumpAndSettle();
      Future<void> save(String name) async {
        await t.enterText(find.byType(TextFormField).first, name);
        await t.tap(find.text('Сохранить'));
        await t.pumpAndSettle();
      }

      await save('УК Парк');
      await t.tap(find.text('УК Парк'));
      await t.pumpAndSettle();
      expect(find.byType(ManagementCompanyDetailScreen), findsOneWidget);
      await t.tap(find.byTooltip('Редактировать'));
      await t.pumpAndSettle();
      await save('УК Парк Новая');
      expect(find.text('УК Парк Новая'), findsWidgets);
      expect(find.text('УК Парк'), findsNothing);
      expect(server.requests, isEmpty);
      server.on(
        'POST',
        '/api/v1/management-companies/',
        (_) => FakeReply(200, row(second, 'УК Парк')),
      );
      server.on(
        'PUT',
        '/api/v1/management-companies/$second',
        (_) => FakeReply(200, row(second, 'УК Парк Новая', version: revised)),
      );
      final sent = worker.syncPending();
      await t.pumpAndSettle();
      expect(await sent, 2);
      await t.pumpAndSettle();
      expect(find.text('ID: $second'), findsOneWidget);
      expect(find.text('УК Парк Новая'), findsWidgets);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('УК Парк Новая'), findsOneWidget);
      expect(find.text('УК Парк'), findsNothing);
    },
  );
}
