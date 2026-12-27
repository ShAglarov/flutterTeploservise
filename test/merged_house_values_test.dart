import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/models/location_directory.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/widgets/house_detail/house_info_card.dart';
import 'package:teploservice_flutter/widgets/merged_map_house.dart';

const _fias = '85727974-8fb8-4230-975f-f2aa47a24dad';
const _ao = 'e24e268e-6f1f-4cae-8584-ce970499b556';

SavedLocationResponse _card(int id, {String? name, int boiler = 7}) =>
    SavedLocationResponse(
      id: id,
      locationUUID: 'uuid-$id',
      name:
          name ??
          (id == 1
              ? 'г. Махачкала, ул. Красноярская, 37'
              : 'г. Махачкала, мкр Оазис, ул. Красноярская, 37'),
      gisHouseKind: 'MKD',
      gisUniqueNumber: 'gis-$id',
      boilerHouseId: boiler,
      managementCompanyId: 'company-$id',
      accountsCount: 45,
      floors: 10,
      totalArea: id == 1 ? 3000 : null,
      providesHeating: true,
      latitude: id == 1 ? 42.8 : 42.111,
      longitude: id == 1 ? 47.8 : 47.222,
      fiasHouseGuid: id == 1 ? _ao : _fias,
      cadastralNumber: id == 1 ? '05:01:123456:7' : null,
      additionalData: const {
        'building_polygon': [
          [42.8, 47.8],
          [42.81, 47.8],
          [42.8, 47.81],
        ],
        'building_footprint_source': 'manual',
      },
      createdAt: '2026-12-27',
    );

RegistryMapSnapshot _snapshot(Map<String, dynamic> values) {
  final primary = _card(1), other = _card(2);
  return RegistryMapSnapshot({
    'date': '2026-12-27',
    'revision': 0,
    'items': [
      for (final house in [primary, other])
        {
          'location_id': house.id,
          'gis': {'address': house.name},
          'local_house_merge': {
            'primary_id': primary.id,
            'other_id': other.id,
            'primary_number': primary.gisUniqueNumber,
            'other_number': other.gisUniqueNumber,
            'primary_address': primary.name,
            'other_address': other.name,
            'local_only': true,
            'values': {...values},
          },
        },
    ],
  });
}

void main() {
  final main = _card(1), peer = _card(2);
  final raw = MapDataState(locations: [peer, main]);
  const selected = {
    'coordinates': '42.111, 47.222',
    'fias_house_guid': _fias,
    'fias_ao_guid': _ao,
    'gis_oktmo': '82701000',
    'gis_timezone': 'Europe/Moscow',
    'gis_status': 'Актуальная',
    'cadastral_number': '05:01:123456:7',
  };

  test('Выбранные данные относятся только к представлению дома', () {
    final before = main.toJson();
    final snapshot = _snapshot({
      ...selected,
      'floors': 12,
      'provides_heating': false,
      'id': 42,
      'location_uuid': 'wrong',
      'gis_unique_number': 'wrong',
      'boiler_house_id': 3,
      'management_company_id': 'wrong',
      'accounts_count': 99,
      'additional_data': {},
    });
    final pair = snapshot.mergeFor(main)!;
    final view = pair.display(main);
    expect(
      view.toJson(),
      {
        ...before,
        ...selected,
        'latitude': peer.latitude,
        'longitude': peer.longitude,
        'floors': 12,
        'provides_heating': false,
      }..remove('coordinates'),
    );
    expect(pair.display(peer), same(peer));
    final pin = mergedMapMarkers(raw, snapshot).locations.single;
    expect(pin.id, main.id);
    expect(pin.latitude, peer.latitude);
    expect(pin.longitude, peer.longitude);
    expect(pin.fiasHouseGuid, main.fiasHouseGuid);
    expect(pin.floors, main.floors);
    expect(pin.additionalData, isNot(contains('building_polygon')));
    expect(originalMapHouse(raw, pin), same(main));
    expect(main.toJson(), before);
    expect(raw.locations, [peer, main]);
  });

  test(
    'Пустой выбор снимает координаты и характеристики только с объединённого дома',
    () {
      final snapshot = _snapshot({
        'coordinates': null,
        'fias_house_guid': null,
        'cadastral_number': null,
        'total_area': null,
        'provides_heating': null,
      });
      final view = snapshot.mergeFor(main)!.display(main);
      expect(view.totalArea, isNull);
      expect(view.providesHeating, isNull);
      expect(view.fiasHouseGuid, isNull);
      expect(view.cadastralNumber, isNull);
      expect(view.floors, main.floors);
      expect(hasHouseCoordinates(view.latitude, view.longitude), isFalse);
      for (final cards in [
        raw.locations,
        [main],
        [peer],
      ]) {
        expect(
          mergedMapMarkers(MapDataState(locations: cards), snapshot).locations,
          isEmpty,
        );
      }
      expect(main.totalArea, 3000);
      expect(main.fiasHouseGuid, _ao);
      expect(main.latitude, 42.8);
    },
  );

  test(
    'Устаревший адрес, разные котельные или разные версии не объединяются',
    () {
      final snapshot = _snapshot(selected);
      for (final altered in [
        _card(1, name: 'Изменён'),
        _card(1, boiler: 5),
        _card(2, name: 'Изменён'),
      ]) {
        final cards = MapDataState(
          locations: [altered, altered.id == 1 ? peer : main],
        );
        expect(mergedMapMarkers(cards, snapshot), same(cards));
      }
      final changed = _snapshot(selected);
      changed.byLocation[2]!['local_house_merge']['values']['coordinates'] =
          null;
      expect(mergedMapMarkers(raw, changed), same(raw));
      expect(originalMapHouse(raw, _card(1, name: 'Изменён')), isNull);
    },
  );

  test(
    'Старое решение и повреждённые координаты не подменяют отдельные оси',
    () {
      for (final point in [
        null,
        '43',
        '45,12,34',
        'NaN, 43',
        '91, 47',
        '43, -181',
        '42, Infinity',
        16,
      ]) {
        final snapshot = _snapshot({
          'coordinates': ?point,
          'latitude': 15,
          'longitude': 34,
        });
        final view = snapshot.mergeFor(main)!.display(main);
        expect(
          (view.latitude, view.longitude),
          (main.latitude, main.longitude),
        );
        expect(mergedMapMarkers(raw, snapshot).locations.single, same(main));
      }
    },
  );

  testWidgets('В карточке видны выбранный ФИАС, координаты и сведения ГИС', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> show(Map<String, dynamic> values) async {
      final view = _snapshot(values).mergeFor(main)!.display(main);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HouseInfoCard(
                location: view,
                commissioningYear: values['gis_commissioning_year'] as int?,
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }

    await show({...selected, 'gis_commissioning_year': 2001});
    for (final value in [
      _fias,
      _ao,
      '82701000',
      'Москва',
      '2001',
      'Актуальная',
      '42.111000, 47.222000',
    ]) {
      expect(find.text(value), findsOneWidget);
    }
    await show({'coordinates': null, 'fias_house_guid': null});
    expect(find.text('Не указаны'), findsOneWidget);
    expect(find.text('0.000000, 0.000000'), findsNothing);
    expect(find.text(_ao), findsNothing);
    expect(find.text('2001'), findsNothing);
  });
}
