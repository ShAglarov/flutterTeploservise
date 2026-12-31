import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/location_directory.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/widgets/paged_house_list.dart';

import 'offline/fake_adapter.dart';

class _Device extends Fake implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => 'office';
}

class _Grants extends PermissionStateNotifier {
  void setHouseRead(bool allowed, {bool boilers = false}) => state = PermissionSnapshot(
    isLoaded: true,
    permissions: {'saved_location.read': allowed, 'boiler_house.read': boilers, 'scope.all_objects': true},
  );

  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {'saved_location.read': true, 'scope.all_objects': true},
  );
}

class _DelayedGrants extends _Grants {
  final ready = Completer<void>();

  @override
  PermissionSnapshot build() => const PermissionSnapshot();

  @override
  Future<void> ensureLoaded() async {
    await ready.future;
    state = super.build();
  }
}

Map<String, dynamic> _house(int id, {bool point = true}) => {
  'id': id,
  'user_id': 3,
  'boiler_house_id': 7,
  'name': 'Дом $id',
  'latitude': point ? 49.0 : gisPlaceholderLatitude,
  'longitude': point ? 39.0 : gisPlaceholderLongitude,
  'created_at': '2026-01-01T00:00:00Z',
};

class _Fixture {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final server = FakeAdapter();
  late final ProviderContainer scope;
  late final SyncRepository repo;
  bool offline = false;
  bool uncertain = false;
  _Fixture({
    OrganizationFunction function = OrganizationFunction.uk,
    _Grants? grants,
  }) {
    SharedPreferences.setMockInitialValues({});
    final store = OfflineCacheStore(db, isRsoOnly: false);
    final dio = fakeDio(server)
      ..interceptors.add(
        OfflineCacheInterceptor(
          () => store,
          () => offline,
          isUncertain: () => uncertain,
        ),
      );
    scope = ProviderContainer(
      overrides: [
        offlineIdentityProvider.overrideWithBuild(
          (_, _) => (org: 8, user: 12, suffix: '_office', folder: 'office'),
        ),
        currentOrganizationFunctionProvider.overrideWithBuild(
          (_, _) => function,
        ),
        permissionStateProvider.overrideWith(() => grants ?? _Grants()),
        canReadOfflineProvider.overrideWithValue(false),
        isOfflineProvider.overrideWith((_) => offline),
        deviceIdServiceProvider.overrideWithValue(_Device()),
        databaseProvider.overrideWithValue(db),
        offlineCacheStoreProvider.overrideWithValue(store),
        dioProvider.overrideWithValue(dio),
      ],
    );
    scope.read(canReadOfflineProvider);
    repo = scope.read(syncRepositoryProvider);
    addTearDown(() async {
      scope.dispose();
      dio.close();
      await db.close();
    });
    server.on(
      'GET',
      '/api/v1/locations/count',
      (r) => const FakeReply(200, {
        'count': 87859,
        'supports_map_only': true,
        'active_count': 87859,
        'boiler_counts': {'7': 87859},
      }),
    );
    server.on('GET', '/api/v1/locations/', (r) {
      if (r.queryParameters['map_only'] == true) {
        return FakeReply(200, [_house(111)]);
      }
      return FakeReply(200, [_house(8, point: false), _house(111)]);
    });
  }

  Future<void> staleDirectory() async {
    await repo.saveMapDirectory(const LocationDirectory(87859, {7: 87859}));
    await repo.upsertSavedLocations([
      SavedLocationResponse.fromJson(_house(111)),
    ]);
  }

  Future<void> show(WidgetTester t) async {
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: scope,
        child: MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                PagedHouseList(
                  boilerHouseId: null,
                  query: '',
                  itemBuilder: (_, house) => Text(house.name),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump(Duration.zero);
    await t.pumpAndSettle();
  }
}

void main() {
  for (final function in [OrganizationFunction.uk, OrganizationFunction.both]) {
    testWidgets(
      'Дома другого сотрудника видны в ${function.title} без доступа к котельным и прогреву',
      (t) async {
        final f = _Fixture(function: function)..uncertain = true;
        f.scope.listen(mapDataProvider, (_, _) {});
        await t.pump();
        await t.pump(Duration.zero);
        final map = f.scope.read(mapDataProvider);
        expect(map.error, isNull);
        expect(map.isLoading, isFalse);
        expect(map.directory?.activeCount, 87859);
        expect(map.locations.single.id, 111);
        expect(map.locations.single.boilerHouseId, 7);
        expect(f.scope.read(mapUsesBoilerListProvider), isFalse);
        expect(f.scope.read(mapSectionsProvider), isEmpty);
        final filters = f.scope.read(mapFilterProvider.notifier);
        filters.setHouseKind(HouseBuildingKind.privateHouse);
        expect(f.scope.read(filteredMapDataProvider).locations, isEmpty);
        filters.setHouseKind(null);
        expect(f.scope.read(filteredMapDataProvider).locations.single.id, 111);
        expect(f.repo.hasInstalledSnapshot('saved_location'), isTrue);
        await f.show(t);
        expect(find.text('Дом 8'), findsOneWidget);
        expect(find.text('Дом 111'), findsOneWidget);
        expect(f.server.calls, [
          'GET /api/v1/locations/count',
          'GET /api/v1/locations/',
          'GET /api/v1/locations/',
        ]);
        expect(f.server.requests.first.queryParameters['with_delta'], isNull);
        expect(f.server.requests.last.queryParameters['limit'], 100);
        expect(f.server.requests.last.extra[offlineNoStoreExtraKey], isTrue);
        expect(f.server.requests.last.headers.containsKey('Cache-Control'), isFalse);
        expect(
          f.server.requests.last.queryParameters['off_balance'],
          'exclude',
        );
        expect(
          f.server.requests.last.queryParameters['boiler_house_id'],
          isNull,
        );
      },
    );
  }

  testWidgets(
    'Отзыв права чтения на открытой карте скрывает сохранённые точки и счётчик',
    (t) async {
      final rights = _Grants();
      final f = _Fixture(grants: rights, function: OrganizationFunction.both)..offline = true;
      await f.staleDirectory();
      await f.repo.upsertBoilerHouses([
        BoilerHouseResponse(
          id: 7, address: 'Учебная', latitude: 49, longitude: 39, createdAt: '2026-01-01T00:00:00Z',
        ),
      ]);
      f.scope.listen(mapDataProvider, (_, _) {});
      await t.pump();
      await t.pump(Duration.zero);
      expect(f.scope.read(mapDataProvider).locations.single.id, 111);
      expect(f.scope.read(mapDataProvider).directory?.activeCount, 87859);
      expect(f.scope.read(mapDataProvider).boilerHouses, isEmpty);
      rights.setHouseRead(false, boilers: true);
      await t.pump();
      await t.pump(Duration.zero);
      expect(f.scope.read(mapDataProvider).boilerHouses.single.id, 7);
      expect(f.scope.read(mapDataProvider).locations, isEmpty);
      expect(f.scope.read(mapDataProvider).directory, isNull);
      await f.repo.upsertSavedLocations([SavedLocationResponse.fromJson(_house(112))]);
      await t.pump(Duration.zero);
      expect(f.scope.read(mapDataProvider).locations, isEmpty);
      rights.setHouseRead(true);
      await t.pump();
      await t.pump(Duration.zero);
      expect(f.scope.read(mapDataProvider).locations.map((h) => h.id), unorderedEquals([111, 112]));
      expect(f.scope.read(mapDataProvider).boilerHouses, isEmpty);
      await t.pump(const Duration(seconds: 9));
      expect(f.scope.read(mapDataProvider).error, isNull);
      expect(f.server.calls, isEmpty);
    },
  );

  testWidgets(
    'Пока нет матрицы прав, новая сессия не запрашивает все слои карты',
    (t) async {
      final rights = _DelayedGrants();
      final f = _Fixture(grants: rights);
      f.scope.listen(mapDataProvider, (_, _) {});
      await t.pump();
      await t.pump(Duration.zero);
      expect(f.server.calls, isEmpty);
      rights.ready.complete();
      await t.pump(Duration.zero);
      await t.pump(Duration.zero);
      expect(f.server.calls, [
        'GET /api/v1/locations/count',
        'GET /api/v1/locations/',
      ]);
      expect(f.scope.read(mapDataProvider).locations.single.id, 111);
      expect(f.scope.read(mapDataProvider).error, isNull);
    },
  );

  test(
    'Поиск и счётчик видят весь доступный каталог во время пробы сети',
    () async {
      final f = _Fixture()..uncertain = true;
      await f.staleDirectory();
      final service = f.scope.read(locationServiceProvider);
      expect(await service.countSavedLocations(), 87859);
      expect((await service.directoryCounts(query: 'Дом'))?.activeCount, 87859);
      expect((await service.searchHouses(q: 'Дом')).map((h) => h.id), [8, 111]);
      expect(f.server.requests.last.extra[offlineNoStoreExtraKey], isTrue);
      expect(f.server.requests.last.headers.containsKey('Cache-Control'), isFalse);
      expect(f.server.calls, [
        'GET /api/v1/locations/count',
        'GET /api/v1/locations/count',
        'GET /api/v1/locations/',
      ]);
    },
  );

  testWidgets(
    'После восстановления сети сервер заменяет даже непустую локальную страницу',
    (t) async {
      final f = _Fixture()..offline = true;
      await f.staleDirectory();
      await f.show(t);
      expect(find.text('Дом 111'), findsOneWidget);
      expect(find.text('Дом 8'), findsNothing);
      expect(f.server.calls, isEmpty);
      f.offline = false;
      f.scope.invalidate(isOfflineProvider);
      await t.pumpAndSettle();
      expect(find.text('Дом 8'), findsOneWidget);
      expect(find.text('Дом 111'), findsOneWidget);
      expect(f.server.calls, ['GET /api/v1/locations/']);
    },
  );

  test(
    'Сообщение v3 заменяет старую карточку даже во время проверки связи',
    () async {
      final f = _Fixture()..uncertain = true;
      await f.staleDirectory();
      f.server.on(
        'GET',
        '/api/v1/locations/111',
        (_) => FakeReply(200, {..._house(111), 'name': 'Новый адрес'}),
      );
      await f.scope
          .read(dataSyncServiceProvider)
          .applyCommittedScopes(
            {'saved_location'},
            recovery: false,
            actionHead: 10,
            entityIds: {
              'saved_location': {'111'},
            },
          );
      expect(
        (await f.repo.watchAllLocations().first).single.name,
        'Новый адрес',
      );
      expect(f.server.calls, ['GET /api/v1/locations/111']);
      expect(f.server.requests.single.extra[offlineNoStoreExtraKey], isTrue);
      expect(f.server.requests.single.headers.containsKey('Cache-Control'), isFalse);
    },
  );

  testWidgets('Новый дом по v3 появляется рядом со старым в открытой выдаче', (
    t,
  ) async {
    final f = _Fixture()..uncertain = true;
    await f.repo.saveMapDirectory(const LocationDirectory(87858, {7: 87858}));
    await f.repo.upsertSavedLocations([
      SavedLocationResponse.fromJson(_house(8, point: false)),
    ]);
    var created = false;
    f.server.on(
      'GET',
      '/api/v1/locations/',
      (_) =>
          FakeReply(200, [_house(8, point: false), if (created) _house(111)]),
    );
    f.server.on(
      'GET',
      '/api/v1/locations/111',
      (_) => FakeReply(200, _house(111)),
    );
    await f.show(t);
    expect(find.text('Дом 8'), findsOneWidget);
    expect(find.text('Дом 111'), findsNothing);
    created = true;
    var applied = false;
    final pending = f.scope
        .read(dataSyncServiceProvider)
        .applyCommittedScopes(
          {'saved_location'},
          recovery: false,
          actionHead: 10,
          entityIds: {
            'saved_location': {'111'},
          },
        )
        .whenComplete(() => applied = true);
    for (var i = 0; i < 10 && !applied; i++) {
      await t.pump(const Duration(milliseconds: 5));
    }
    expect(applied, isTrue);
    await pending;
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(find.text('Дом 8'), findsOneWidget);
    expect(find.text('Дом 111'), findsOneWidget);
    expect(
      f.server.calls.where((path) => path == 'GET /api/v1/locations/'),
      hasLength(2),
    );
    expect(f.server.calls, contains('GET /api/v1/locations/111'));
  });
}
