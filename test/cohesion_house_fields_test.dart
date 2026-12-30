import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/location_directory.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';

void main() {
  test('All 17 saved house fields reach offline search and detail without a map point', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = SyncRepository(db, isRsoOnly: false);
    final store = OfflineCacheStore(db);
    final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))
      ..interceptors.add(OfflineCacheInterceptor(() => store, () => true));
    addTearDown(dio.close);
    final service = LocationService(dio, repo);
    const fields = {
      'heat_load_heating_gcal_h': 1.25,
      'heat_load_dhw_gcal_h': 0.3,
      'commissioning_date': '2001-02-03T00:00:00.000',
      'stove_type': 'gas',
      'housing_type': 'apartment',
      'nonliving_count': 3,
      'nonliving_area': 120.5,
      'gis_oktmo': '00123',
      'gis_state': 'operating',
      'gis_lifecycle_stage': 'in_use',
      'underground_floors': 2,
      'gis_timezone': 'Europe/Moscow',
      'gis_cultural_heritage': true,
      'gis_federal_property': false,
      'gis_municipal_property': true,
      'gis_hostel_type': 'none',
      'gis_status': 'active',
    };
    expect(fields, hasLength(17));
    final house = SavedLocationResponse.fromJson({
      'id': 42,
      'name': 'Мира 42',
      'latitude': gisPlaceholderLatitude,
      'longitude': gisPlaceholderLongitude,
      'location_uuid': 'uuid',
      'fias_house_guid': 'house',
      'fias_ao_guid': 'ao',
      'created_at': '2025-01-01',
      'updated_at': '2025-01-01T10:00:00Z',
      'additional_data': {'manual': 4},
      'photos': [
        {'id': 101, 'url': '/test.jpg'},
      ],
      ...fields,
    });
    await repo.saveMapDirectory(const LocationDirectory(6000, {}));
    await repo.upsertSavedLocations([house]);
    expect(await repo.watchAllLocations(forMap: true).first, isEmpty);
    final stored = (await repo.watchAllLocations().first).single;
    expect(stored.photos!.single.url, endsWith('/test.jpg'));
    final page = (await service.searchHouses()).single;
    final card = await service.getSavedLocation(42);
    final json = (await store.getSavedLocationsAsApiJson()).single;
    for (final row in [stored, page, card, SavedLocationResponse.fromJson(json)]) {
      final values = row.toJson();
      expect({for (final key in fields.keys) key: values[key]}, fields);
      expect(row.fiasHouseGuid, 'house');
      expect(row.fiasAOGuid, 'ao');
      expect(row.locationUUID, 'uuid');
      expect(row.additionalData, {'manual': 4});
    }
    expect(json['location_u_u_i_d'], 'uuid');
    expect(json['fias_a_o_guid'], 'ao');
    expect(json.containsKey('photos'), isFalse);
    expect(page.photos, isNull);
    expect(card.photos, isNull);
  });
}
