import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_directory.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/cached_tile_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/incident_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/heating_network_geometry.dart';
import 'package:teploservice_flutter/widgets/boiler_house/boiler_3d_map_layer.dart';

import 'offline/fake_adapter.dart';

class _Device extends Fake implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => 'office';
}

class _Unread extends UnreadCountsNotifier {
  @override
  Map<int, int> build() => const {};
  @override
  Future<void> fetchAll() async {}
}

class _Users extends UsersNotifier {
  @override
  UsersState build() => UsersState();
}

class _Schedule extends Fake implements IncidentScheduleManager {}

class _Socket extends Fake implements RealtimeService {}

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => _snapshot(true, true);

  PermissionSnapshot _snapshot(bool houses, bool incidents) => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationRead: houses,
      PermissionKey.incidentRead: incidents,
      PermissionKey.heatingNetworkWrite: false,
    },
  );

  void setAccess({bool houses = true, bool incidents = true}) => state = _snapshot(houses, incidents);
}

const _center = LatLng(42.9849, 47.5047);
const _name = 'Учебная, 111';
const _id = 87860;
const _point = '/api/v1/locations/$_id';

Map<String, dynamic> _house(int id) => {
  'id': id,
  'user_id': 3,
  'name': id == _id ? _name : 'Старая, 1',
  'latitude': id == _id ? _center.latitude : 43.1,
  'longitude': _center.longitude,
  'gis_house_kind': 'MKD',
  'created_at': '2026-01-01T00:00:00Z',
  if (id == _id)
    'additional_data': {
      kBoilerBuildingPolygonKey: serializeBoilerBuildingPolygon(
        defaultBoilerBuildingFootprint(_center, widthM: 26, depthM: 14),
      ),
      kBoilerBuildingHeightMKey: 25.0,
      'building_footprint_source': 'manual',
    },
};

class _Office {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final rights = _Rights();
  final api = FakeAdapter();
  late final ProviderContainer scope;
  bool offline = false;
  late final dio = fakeDio(api);
  SyncRepository get repo => scope.read(syncRepositoryProvider);
  MapDataState get map => scope.read(mapDataProvider);
  Iterable<RequestOptions> get points => api.requests.where((r) => r.uri.path == _point);

  _Office() {
    SharedPreferences.setMockInitialValues({});
    api.on(
      'GET',
      '/api/v1/locations/count',
      (r) => const FakeReply(200, {
        'count': 87859,
        'supports_map_only': true,
        'active_count': 87859,
        'boiler_counts': {},
      }),
    );
    api.on('GET', '/api/v1/locations/', (r) => FakeReply(200, [_house(1)]));
    api.on('GET', _point, (r) => FakeReply(200, _house(_id)));
    api.on('GET', '/api/v1/incidents/', (r) => const FakeReply(200, []));
    scope = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        dioProvider.overrideWithValue(dio),
        offlineIdentityProvider.overrideWithBuild(
          (_, _) => (org: 8, user: 12, suffix: '_office', folder: 'office'),
        ),
        currentOrganizationFunctionProvider.overrideWithBuild((_, _) => OrganizationFunction.uk),
        currentUserProvider.overrideWith(
          (_) async => APIUserResponse(
            id: 12,
            username: 'office',
            email: 'office@example.invalid',
            firstName: 'Анна',
            lastName: 'Иванова',
            role: UserRole.officeWorker,
            organizationId: 8,
            isActive: true,
            createdAt: '2026-01-01T00:00:00Z',
          ),
        ),
        permissionStateProvider.overrideWith(() => rights),
        canReadOfflineProvider.overrideWithValue(false),
        deviceIdServiceProvider.overrideWithValue(_Device()),
        isOfflineProvider.overrideWith((_) => offline),
        realtimeServiceProvider.overrideWithValue(_Socket()),
        serverReachabilityProvider.overrideWithBuild((_, _) => ServerReachability.reachable),
        resolvedMapTileSourceProvider.overrideWithValue(
          const MapTileConfig(urlTemplate: 'http://127.0.0.1:1/tiles/{z}/{x}/{y}.png'),
        ),
        appUpdateVersionProvider.overrideWithValue(null),
        unreadCountsProvider.overrideWith(_Unread.new),
        usersWithPresenceProvider.overrideWith(_Users.new),
        usersMapProvider.overrideWithValue(const AsyncData({})),
        incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
        pendingCountsProvider.overrideWith((ref) => Stream.value(const PendingCounts())),
        syncActivityProvider.overrideWith((ref) => Stream.value(const SyncActivity(isSyncing: false))),
      ],
    );
    scope.read(canReadOfflineProvider);
    addTearDown(() async {
      scope.dispose();
      dio.close();
      await db.close();
    });
  }

  Future<void> start(WidgetTester tester) async {
    await repo.saveMapDirectory(const LocationDirectory(87859, {}));
    await repo.upsertSavedLocations([SavedLocationResponse.fromJson(_house(1))]);
    scope.listen(mapDataProvider, (_, _) {});
    await _flush(tester);
    expect(map.directory?.activeCount, 87859);
    expect(map.error, isNull);
    expect(map.locations.single.id, 1);
    expect(api.requests.any((r) => r.queryParameters['map_only'] == true), isTrue);
  }

  Future<void> incident(WidgetTester tester, {String status = 'open', int id = 42}) async {
    api.on(
      'GET',
      '/api/v1/incidents/$id',
      (r) => FakeReply(200, {
        'id': id,
        'title': 'Проверка дома',
        'status': status,
        'created_at': '2026-01-01T12:00:00Z',
        'affected_house_ids': [_id],
      }),
    );
    final response = scope.read(incidentServiceProvider).getIncident(id, requireServer: true);
    await tester.pump(Duration.zero);
    await response;
    await tester.pump(Duration.zero);
  }
}

Future<void> _flush(WidgetTester tester) async {
  await tester.pump(Duration.zero);
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(Duration.zero);
  await tester.pump();
}

void main() {
  testWidgets('Офис УК. На открытой карте инцидент приходит раньше нового дома из большого справочника', (
    tester,
  ) async {
    final office = _Office();
    await office.start(tester);
    final tiles = CachedTileProviderManager.instance.tileProvider as CachedTileProvider;
    final blank = InterceptorsWrapper(
      onRequest: (req, handler) {
        handler.resolve(
          Response<List<int>>(requestOptions: req, data: TileProvider.transparentImage, statusCode: 200),
        );
      },
    );
    tiles.dio.interceptors.add(blank);
    addTearDown(() => tiles.dio.interceptors.remove(blank));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: office.scope,
        child: const MaterialApp(home: MapScreen()),
      ),
    );
    await _flush(tester);
    final screen = tester.state<MapScreenState>(find.byType(MapScreen));
    final layer = find.byType(Boiler3DBuildingLayer);
    final controller = MapController.of(tester.element(layer));
    final scene = tester.state<Boiler3DBuildingLayerState>(layer);
    final house = SavedLocationResponse.fromJson(_house(_id));
    House3DScreenGeometry geometry() =>
        computeHouse3DScreenGeometry(location: house, camera: controller.camera);
    int? hit() => scene.hitTestBuilding(geometry().roofCenter)?.house?.id;
    String? status() => tester.widget<Boiler3DBuildingLayer>(layer).houseColorStatuses[_id];
    expect(hit(), isNull);

    await office.incident(tester);
    await _flush(tester);
    expect(office.map.locationIdsWithIncidents, contains(_id));
    expect(status(), 'partial');
    expect(geometry().hasRealFootprint, isFalse);
    expect(hit(), _id);
    expect(office.points.single.extra[offlineNoStoreExtraKey], isTrue);

    final filters = office.scope.read(mapFilterProvider.notifier);
    final query = office.scope.read(mapSearchQueryProvider.notifier);
    filters.toggleOnlyIncidents();
    filters.setHouseKind(HouseBuildingKind.mkd);
    query.update('Учебная');
    controller.move(_center, 19);
    await _flush(tester);
    expect(geometry().hasRealFootprint, isTrue);
    expect(hit(), _id);
    expect(status(), 'partial');
    expect(find.textContaining(_name), findsWidgets);

    filters.setHouseKind(HouseBuildingKind.privateHouse);
    await tester.pump();
    expect(hit(), isNull);
    filters.setHouseKind(null);
    query.update('Старая');
    await tester.pump();
    expect(hit(), isNull);
    query.update('');
    await tester.pump();
    expect(hit(), _id);

    await office.incident(tester, status: 'closed');
    await _flush(tester);
    expect(status(), isNull);
    expect(hit(), isNull);
    filters.toggleOnlyIncidents();
    await tester.pump();
    expect(hit(), _id);
    expect(office.points, hasLength(1));
    expect(tester.state<MapScreenState>(find.byType(MapScreen)), same(screen));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Изменение дома пришло вслед за инцидентом, повторного запроса нет', (tester) async {
    final office = _Office();
    await office.start(tester);
    final filters = office.scope.read(mapFilterProvider.notifier);
    filters.toggleOnlyIncidents();
    office.scope.read(mapSearchQueryProvider.notifier).update('Учебная');
    await office.incident(tester);
    expect(office.map.locationIdsWithIncidents, contains(_id));
    expect(office.scope.read(filteredMapDataProvider).locations, isEmpty);
    final point = office.scope.read(locationServiceProvider).getSavedLocation(_id, requireServer: true);
    await tester.pump(Duration.zero);
    await point;
    await _flush(tester);
    expect(office.scope.read(filteredMapDataProvider).locations.single.id, _id);
    expect(office.points, hasLength(1));
  });

  testWidgets('После возврата сети ждём право на дома, отзыв чтения инцидентов отменяет догрузку', (
    tester,
  ) async {
    final office = _Office();
    await office.start(tester);
    office.offline = true;
    office.scope.invalidate(isOfflineProvider);
    await office.repo.upsertIncidents([
      IncidentResponse(id: 42, status: IncidentStatus.open, affectedHouseIds: [_id]),
    ]);
    await _flush(tester);
    expect(office.map.locationIdsWithIncidents, contains(_id));
    expect(office.points, isEmpty);
    office.rights.setAccess(houses: false);
    office.offline = false;
    office.scope.invalidate(isOfflineProvider);
    await _flush(tester);
    expect(office.map.locations, isEmpty);
    expect(office.points, isEmpty);
    office.rights.setAccess();
    await tester.pump(Duration.zero);
    office.rights.setAccess(incidents: false);
    await _flush(tester);
    expect(office.points, isEmpty);
    expect(office.map.locationIdsWithIncidents, isEmpty);
    office.rights.setAccess();
    await _flush(tester);
    expect(office.map.locations.map((h) => h.id), contains(_id));
    expect(office.points, hasLength(1));
  });

  testWidgets('Дома без координат, закрытые инциденты и недоступный адрес не вызывают каскад GET', (
    tester,
  ) async {
    final office = _Office();
    await office.start(tester);
    office.api.on('GET', _point, (r) => const FakeReply(403));
    await office.repo.upsertSavedLocations([
      SavedLocationResponse.fromJson({
        ..._house(2),
        'latitude': gisPlaceholderLatitude,
        'longitude': gisPlaceholderLongitude,
      }),
    ]);
    await office.repo.upsertIncidents([
      IncidentResponse(id: 42, status: IncidentStatus.open, affectedHouseIds: [2, _id]),
      IncidentResponse(id: 43, status: IncidentStatus.closed, affectedHouseIds: [3]),
      IncidentResponse(id: 44, status: IncidentStatus.open, affectedHouseIds: [_id]),
    ]);
    await _flush(tester);
    await office.repo.upsertIncidents([
      IncidentResponse(id: 45, status: IncidentStatus.open, affectedHouseIds: [1]),
    ]);
    await _flush(tester);
    expect(office.api.calls.where((line) => line.contains(RegExp(r'/locations/\d+'))), ['GET $_point']);
    expect(office.map.locations.map((h) => h.id), unorderedEquals([1, 2]));
    expect(office.map.error, isNull);
  });

  testWidgets('Поздний ответ по точке не записывается после отзыва доступа к домам', (tester) async {
    final office = _Office();
    await office.start(tester);
    late Response response;
    late ResponseInterceptorHandler pending;
    office.dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (r, h) {
          if (r.requestOptions.uri.path != _point) return h.next(r);
          response = r;
          pending = h;
        },
      ),
    );
    await office.incident(tester);
    await _flush(tester);
    expect(office.points, hasLength(1));
    office.rights.setAccess(houses: false);
    pending.next(response);
    await _flush(tester);
    expect(office.map.locations, isEmpty);
    expect(office.map.directory, isNull);
    final cached = await office.db.select(office.db.savedLocations).get();
    expect(cached.map((h) => h.backendId), [1]);
  });

  testWidgets('Серия пропусков ограничена и не расширяется при повторном снимке Drift', (tester) async {
    final office = _Office();
    await office.start(tester);
    final ids = List.generate(50, (index) => 2000 + index);
    await office.repo.upsertIncidents([
      IncidentResponse(id: 42, status: IncidentStatus.open, affectedHouseIds: ids),
    ]);
    await _flush(tester);
    await office.repo.upsertIncidents([
      IncidentResponse(id: 42, status: IncidentStatus.open, affectedHouseIds: ids),
    ]);
    await _flush(tester);
    final requests = office.api.requests.where((r) => r.path.startsWith('/locations/2'));
    expect(requests, hasLength(12));
    expect(requests.map((r) => r.path).toSet(), hasLength(12));
    expect(office.api.requests.where((r) => r.queryParameters['map_only'] == true), hasLength(1));
  });
}
