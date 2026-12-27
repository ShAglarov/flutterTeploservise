import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/house_management.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/management_registry/registry_map_filter.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/screens/address_book_screen.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/widgets/address_directory_row.dart';
import 'package:teploservice_flutter/widgets/house_detail/house_incidents_pdf_sheet.dart';

const company = 'ООО УК «Стандарт Сервис»';
const note = 'ООО УК «Стандарт Сервис». Реестр лицензий.';
final primary = SavedLocationResponse(
  id: 101,
  name: 'Махачкала, Красноярская, 29',
  gisUniqueNumber: 'Mpp03319',
  latitude: 42,
  longitude: 47,
  createdAt: '',
  gisHouseKind: 'MKD',
  totalArea: 3028.2,
);
final other = SavedLocationResponse(
  id: 102,
  name: 'Махачкала, мкр Оазис, ул. Красноярская, 29',
  gisUniqueNumber: 'oPE03155',
  latitude: 42,
  longitude: 47,
  createdAt: '',
  gisHouseKind: 'MKD',
  totalArea: 2093.2,
);

RegistryMapSnapshot _map({bool cached = false, bool merged = true}) {
  final decision = <String, dynamic>{
    'local_only': true,
    'primary_id': primary.id,
    'primary_address': primary.name,
    'primary_number': primary.gisUniqueNumber,
    'other_id': other.id,
    'other_address': other.name,
    'other_number': other.gisUniqueNumber,
    'values': {'total_area': other.totalArea},
  };
  RegistryData row(SavedLocationResponse card, bool linked) {
    final match = linked ? 'matched' : 'unmatched';
    return {
      'location_id': card.id,
      'match': match,
      if (merged) 'local_house_merge': {...decision},
      if (linked) ...{
        'id': 1004633,
        'company_id': 7,
        'company_name': company,
        'basis': 'license_registry',
        'note': note,
      },
      'gis': <String, dynamic>{
        'location_id': card.id,
        'address': card.name,
        'gis_number': card.gisUniqueNumber,
        'link_status': match,
        'house_id': linked ? 1004633 : null,
        'status': linked ? 'mismatch' : 'unchecked',
        'gis_source': 'export',
        'gis_company_name': linked ? 'Прежняя УК' : 'УО основной записи',
        'gis_placement': 'placed',
        'gis_placement_source': 'export',
        'can_set_gis_placement': true,
      },
    };
  }

  return RegistryMapSnapshot({
    'date': '2026-12-27',
    'revision': 3,
    'items': [row(primary, false), row(other, true)],
  }, cached: cached);
}

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.managementCompanyRead: true,
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: true,
      PermissionKey.managementCompanyExport: true,
    },
  );
}

class _Locations extends Fake implements LocationService {
  @override
  Future<List<SavedLocationResponse>> searchHouses({
    HouseBuildingKind? houseKind,
    int skip = 0,
    int limit = 20,
    String? q,
    bool unassignedOnly = false,
    HouseDirectorySort? sort,
  }) async => [
    for (final house in [other, primary])
      if (q == null || q.isEmpty || house.gisUniqueNumber == q) house,
  ];
}

Future<void> _open(
  WidgetTester t,
  Widget page, {
  RegistryMapSnapshot? snapshot,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(355, 760);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        registryMapProvider.overrideWithValue(snapshot ?? _map()),
        locationServiceProvider.overrideWithValue(_Locations()),
        mapDataProvider.overrideWithBuild(
          (_, _) => MapDataState(locations: [primary, other]),
        ),
        registryAccessProvider.overrideWith(
          (ref) async => RegistryAccess.fromJson({
            'can_write': true,
            'version': 3,
            'actions': ['gji', 'publish'],
          }),
        ),
        isOfflineProvider.overrideWithValue(false),
        permissionStateProvider.overrideWith(_Rights.new),
      ],
      child: MaterialApp(home: page),
    ),
  );
  await t.pumpAndSettle();
  final toggles = find.byKey(const Key('house-management-toggle'));
  for (var i = toggles.evaluate().length - 1; i >= 0; i--) {
    await t.ensureVisible(toggles.at(i));
    await t.pumpAndSettle();
    await t.tap(toggles.at(i));
    await t.pumpAndSettle();
  }
}

void main() {
  test(
    'Один источник для подписи, фильтра, карточки и PDF, исходные ID сохранены',
    () {
      final snapshot = _map();
      expect(snapshot.displayAssignment(101), same(snapshot.byLocation[102]));
      expect(snapshot.assignmentSource(primary), 'oPE03155');
      expect(snapshot.assignmentSource(other), isNull);
      expect(snapshot.byLocation[101]!['id'], isNull);
      expect(snapshot.byLocation[101]!['match'], 'unmatched');
      expect(snapshot.byLocation[101]!['gis']['location_id'], 101);
      expect(snapshot.sources.byLocation, same(snapshot.byLocation));
      expect(registryCompanyLabel(primary, snapshot), company);
      expect(
        registryCompanyLabel(primary, snapshot.sources),
        contains('УО основной записи'),
      );
      expect(snapshot.sources.company(primary), isNull);
      expect(snapshot.sources.company(other), company);
      expect(snapshot.discrepancyLabel(101), gisIssueLabels['mismatch']);
      expect(snapshot.sources.discrepancyLabel(101), isNull);
      const filter = RegistryPointFilter(
        company: 7,
        basis: 'license_registry',
        discrepancies: true,
      );
      expect(filter.accepts(101, snapshot), isTrue);
      expect(filter.accepts(102, snapshot), isTrue);
      expect(filter.accepts(101, snapshot.sources), isFalse);
      final rights = _Rights().build();
      expect(
        managementForIncidentsPdf(primary, rights, snapshot),
        '$note (по записи ГИС № oPE03155)',
      );
      expect(
        managementForIncidentsPdf(primary, rights, _map(cached: true)),
        contains('27.12.2026'),
      );
      expect(
        managementForIncidentsPdf(
          primary,
          const PermissionSnapshot(isLoaded: true, permissions: {}),
          snapshot,
        ),
        isNull,
      );
    },
  );

  test(
    'Чужая организация, изменение адреса или неподтверждённая связь не подменяют данные',
    () {
      expect(_map(merged: false).company(primary), isNull);
      final changed = SavedLocationResponse.fromJson({
        ...primary.toJson(),
        'name': 'Другая улица, 29',
      });
      expect(_map().company(changed), isNull);
      for (final invalidate in <void Function(Map<int, RegistryData>)>[
        (rows) => rows[102]!.remove('local_house_merge'),
        (rows) => rows[101]!['match'] = 'unlinked',
        (rows) => rows[102]!['gis']['house_id'] = 1004634,
        (rows) => rows[102]!['gis']['location_id'] = 101,
        (rows) => rows[102]!['match'] = 'conflict',
        (rows) => rows[101]!['id'] = 1004634,
      ]) {
        final snapshot = _map();
        invalidate(snapshot.byLocation);
        expect(snapshot.displayAssignment(101), same(snapshot.byLocation[101]));
        expect(snapshot.assignmentSource(primary), isNull);
      }
    },
  );

  testWidgets(
    'Сверка явно указывает связанную запись, редактирование только по исходным ID',
    (t) async {
      await _open(
        t,
        Scaffold(body: SingleChildScrollView(child: HouseManagement(primary))),
      );
      expect(find.text(company), findsOneWidget);
      expect(
        find.textContaining('вторая запись ГИС № oPE03155'),
        findsOneWidget,
      );
      expect(find.text('Основание и история'), findsOneWidget);
      expect(find.text('Карточка УО'), findsOneWidget);
      expect(find.text('Изменить управление'), findsNothing);
      expect(find.text('Изменить привязку'), findsNothing);
      expect(find.text('Связать с домом'), findsNothing);
      expect(find.byKey(const Key('gis-placement-card-102')), findsNothing);
      final expand = find.text('Основная запись ГИС № Mpp03319');
      await t.ensureVisible(expand);
      await t.tap(expand);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('gis-placement-card-101')), findsOneWidget);
      expect(find.byKey(const Key('gis-placement-card-102')), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Подтверждать связь можно только в самой связанной записи', (
    t,
  ) async {
    final snapshot = _map();
    final gis = snapshot.byLocation[102]!['gis'] as RegistryData;
    gis.addAll({
      'status': 'unchecked',
      'possible_gis_match': true,
      'possible_location_id': 101,
      'can_confirm_same_house': true,
    });
    await _open(
      t,
      Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              HouseManagement(primary),
              HouseManagement(other, sourceOnly: true),
            ],
          ),
        ),
      ),
      snapshot: snapshot,
    );
    for (final id in [101, 102]) {
      final parent = find.byWidgetPredicate(
        (w) => w is HouseManagement && w.location.id == id,
      );
      final buttons = find.descendant(
        of: parent,
        matching: find.text('Сравнить записи'),
      );
      expect(buttons, id == 102 ? findsOneWidget : findsNothing);
    }
    expect(gis['can_confirm_same_house'], isTrue);
  });

  testWidgets('Исходные карточки открывают редактирование своей записи ГИС', (
    t,
  ) async {
    await _open(
      t,
      Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              HouseManagement(primary, sourceOnly: true),
              HouseManagement(other, sourceOnly: true),
            ],
          ),
        ),
      ),
    );
    expect(find.text('УО основной записи'), findsOneWidget);
    expect(find.text('Связать с домом'), findsOneWidget);
    expect(find.text('Изменить привязку'), findsOneWidget);
    expect(find.text('Изменить управление'), findsOneWidget);
    expect(find.byKey(const Key('gis-placement-card-101')), findsOneWidget);
    expect(find.byKey(const Key('gis-placement-card-102')), findsOneWidget);
  });

  testWidgets(
    'В базе адресов виден один дом, при поиске только по второму номеру — та же основная карточка',
    (t) async {
      await _open(t, const AddressBookScreen());
      final rows = find.byType(AddressDirectoryRow);
      void expectSingle() {
        final row = t.widget<AddressDirectoryRow>(rows);
        expect(row.house.id, primary.id);
        expect(row.house.totalArea, other.totalArea);
        expect(row.registry?.company(row.house), company);
        expect(find.byTooltip('Действия с домом'), findsNothing);
      }

      expectSingle();
      await t.tap(find.byTooltip('Показать исходные записи ГИС'));
      await t.pumpAndSettle();
      expect(rows, findsNWidgets(2));
      final raw = t.widgetList<AddressDirectoryRow>(rows).toList();
      expect(raw[0].house, same(other));
      expect(raw[1].house, same(primary));
      expect(raw[1].registry?.company(primary), isNull);
      expect(find.byTooltip('Действия с домом'), findsNWidgets(2));
      await t.tap(find.textContaining('к объединённым домам'));
      await t.pumpAndSettle();
      for (final house in [primary, other]) {
        await t.enterText(find.byType(TextField).first, house.gisUniqueNumber!);
        await t.pump(const Duration(milliseconds: 350));
        await t.pumpAndSettle();
        expectSingle();
      }
      await t.tap(find.byTooltip('Показать исходные записи ГИС'));
      await t.pumpAndSettle();
      expect(t.widget<AddressDirectoryRow>(rows).house, same(other));
      expect(t.takeException(), isNull);
    },
  );
}
