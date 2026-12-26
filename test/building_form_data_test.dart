import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/building_form_data.dart';
import 'package:teploservice_flutter/utils/heating_network_geometry.dart';
import 'package:teploservice_flutter/widgets/boiler_house_form_dialog.dart';
import 'package:teploservice_flutter/widgets/house_form_dialog.dart';

import 'offline/fake_adapter.dart';

const _version = '2026-03-01T10:00:00Z';
const _next = '2026-03-01T10:03:00Z';
const _original = LatLng(42.985, 47.505);
const _latest = LatLng(42.985, 47.508);
const _detached = LatLng(42.987, 47.511);

Map<String, dynamic> _footprint(LatLng center, [String? source]) => {
  kBoilerBuildingPolygonKey: serializeBoilerBuildingPolygon(
    defaultBoilerBuildingFootprint(center),
  ),
  kBoilerBuildingHeightMKey: 10.5,
  'building_footprint_source': ?source,
  'building_footprint_checked': true,
};

class _UK extends CurrentOrganizationFunction {
  @override
  OrganizationFunction build() => OrganizationFunction.uk;
}

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: true,
    },
  );
}

class _Repo extends Fake implements SyncRepository {
  Map<String, dynamic>? queued;
  String? version;

  @override
  Stream<List<PhotoInfo>> watchBoilerPhotos(int boilerHouseId) =>
      Stream.value([]);

  @override
  Future<void> upsertBoilerHouses(
    List<BoilerHouseResponse> boilerHouses,
  ) async {}

  @override
  Future<void> enqueueChange({
    required String entityType,
    int? entityId,
    required String actionType,
    required Map<String, dynamic> payload,
    int? priority,
    String? baseVersion,
  }) async {
    queued = payload;
    version = baseVersion;
  }

  @override
  Future<void> saveLocationEditOffline({
    required SavedLocationResponse local,
    required Map<String, dynamic> payload,
    required String? baseVersion,
  }) async {
    queued = payload;
    version = baseVersion;
  }
}

void main() {
  test('Правка этажности сохраняет ручную высоту и удалённый контур', () {
    for (final source in ['manual', null]) {
      final extra = _footprint(_detached, source);
      final updated = buildingDataForForm(
        initialData: extra,
        initialCenter: _original,
        serverData: null,
        incoming: null,
        latitude: _original.latitude,
        longitude: _original.longitude,
        initialFloors: 2,
        floors: 5,
      );
      expect(updated, _footprint(_detached, source));
    }
  });

  test('Явный перенос после обновления учитывает новую точку и контур', () {
    final extra = _footprint(_latest, 'manual');
    final moved = buildingDataForForm(
      initialData: _footprint(_original),
      initialCenter: _original,
      serverData: {
        'latitude': _latest.latitude,
        'longitude': _latest.longitude,
        'additional_data': extra,
      },
      incoming: null,
      latitude: _latest.latitude,
      longitude: _latest.longitude + .00005,
    );
    final ring = parseBoilerBuildingPolygon(moved)!;
    expect(
      polygonCentroid(ring).longitude,
      closeTo(_latest.longitude + .00005, 1e-7),
    );
    expect(moved[kBoilerBuildingHeightMKey], 10.5);
    expect(extra, _footprint(_latest, 'manual'));
  });

  test(
    'При переносе устаревший OSM сбрасывается, новый ручной контур остаётся на месте',
    () {
      final data = _footprint(_original, 'osm_map_api');
      Map<String, dynamic> move(Map<String, dynamic>? incoming) =>
          buildingDataForForm(
            initialData: data,
            initialCenter: _original,
            serverData: null,
            incoming: incoming,
            latitude: _latest.latitude,
            longitude: _latest.longitude,
            initialFloors: 2,
            floors: 5,
          );
      expect(move(null), isEmpty);
      for (final source in ['manual', null]) {
        final manual = _footprint(_detached, source);
        expect(move(manual), manual);
      }
    },
  );

  for (final house in [true, false]) {
    final entity = house ? 'saved_location' : 'boiler_house';
    testWidgets(
      'Правка $entity после обновления сохраняет вершины, высоту и версию',
      (t) async {
        final repo = _Repo();
        final dio = fakeDio(FakeAdapter());
        final bus = RealtimeEventBus();
        addTearDown(bus.dispose);
        final initial = {
          'id': 42,
          'name': 'Мира, 2',
          'address': 'Мира, 2',
          'latitude': _original.latitude,
          'longitude': _original.longitude,
          'floors': 8,
          'created_at': _version,
          'updated_at': _version,
          'additional_data': _footprint(_original, 'osm_map_api'),
        };
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              dioProvider.overrideWithValue(dio),
              usersProvider.overrideWithValue(const AsyncData([])),
              isOfflineProvider.overrideWithValue(true),
              canEditOfflineProvider.overrideWithValue(true),
              syncRepositoryProvider.overrideWithValue(repo),
              boilerHouseServiceProvider.overrideWithValue(
                BoilerHouseService(dio, repo),
              ),
              permissionStateProvider.overrideWith(_Permissions.new),
              currentOrganizationFunctionProvider.overrideWith(_UK.new),
              realtimeEventBusProvider.overrideWithValue(bus),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showDialog(
                      context: context,
                      builder: (_) => house
                          ? HouseFormDialog(
                              position: _original,
                              boilerHouseId: 0,
                              initialLocation: SavedLocationResponse.fromJson(
                                initial,
                              ),
                            )
                          : BoilerHouseFormDialog(
                              position: _original,
                              initialBoilerHouse: BoilerHouseResponse.fromJson(
                                initial,
                              ),
                            ),
                    ),
                    child: const Text('Открыть'),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Открыть'));
        await t.pumpAndSettle();
        final field = find.byWidgetPredicate(
          (w) =>
              w is EditableText &&
              w.controller.text == (house ? '8' : 'Мира, 2'),
        );
        await t.ensureVisible(field);
        await t.enterText(field, house ? '9' : 'Мира, 3');
        final latestData = _footprint(_detached, house ? 'manual' : null);
        // Первая точка точнее, чем поле ввода. Округление не является
        // ручным переносом и не должно блокировать второе обновление.
        for (final (point, version) in [
          (const LatLng(42.9861234, 47.5071234), '2026-03-01T10:01:00Z'),
          (_latest, _next),
        ]) {
          bus.publish(
            RealtimeDomainEvent.fromActionMap({
              'entity_type': entity,
              'entity_id': '42',
              'action_type': 'update',
              'updated_at': version,
              'entity_data': {
                'latitude': point.latitude,
                'longitude': point.longitude,
                'additional_data': latestData,
              },
            }),
          );
          await t.pumpAndSettle();
        }
        await t.tap(find.text('Сохранить'));
        await t.pumpAndSettle();
        expect(repo.queued?['additional_data'], latestData);
        expect(repo.queued?['latitude'], _latest.latitude);
        expect(repo.queued?['longitude'], _latest.longitude);
        expect(repo.queued?[house ? 'floors' : 'name'], house ? 9 : 'Мира, 3');
        expect(repo.version, _next);
      },
    );
  }
}
