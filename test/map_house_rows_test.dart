import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/widgets/address_directory_row.dart';
import 'package:teploservice_flutter/widgets/map_house_rows.dart';
import 'package:teploservice_flutter/widgets/merged_map_house.dart';
import 'package:teploservice_flutter/widgets/paged_house_list.dart';

const _main = 'г. Махачкала, мкр. Оазис, ул. Красноярская, 37';
const _alias = 'г. Махачкала, ул. Красноярская, 37';
const _possible = 'Возможно, один дом · 2 записи ГИС';
const _confirmed = 'Один дом · 2 записи ГИС';

SavedLocationResponse _card(
  int id, {
  String? name,
  String? code,
  int boiler = 7,
  String? cadastral,
}) => SavedLocationResponse(
  id: id,
  name: name ?? (id == 101 ? _main : _alias),
  boilerHouseId: boiler,
  totalArea: id == 101 ? 3377.7 : 3688.1,
  accountsCount: 45,
  latitude: 0,
  longitude: 0,
  gisHouseKind: 'MKD',
  cadastralNumber: cadastral,
  fiasHouseGuid: id == 101
      ? '85727974-8fb8-4230-975f-f2aa47a24dad'
      : 'e24e268e-6f1f-4cae-8584-ce970499b556',
  gisUniqueNumber: code ?? (id == 101 ? 'Xyx06488' : 'OBa03354'),
  createdAt: '',
);

RegistryMapSnapshot _registry({
  bool confirmed = false,
  bool cached = false,
  bool partial = false,
  bool suggested = true,
  int peer = 101,
  int house = 6,
  bool unlinked = false,
}) {
  final link = unlinked
      ? 'unlinked'
      : confirmed
      ? 'manual'
      : 'unmatched';
  return RegistryMapSnapshot({
    'date': '2026-12-27',
    'revision': 3,
    'items': [
      {
        'location_id': 101,
        'id': 6,
        'match': 'matched',
        'gis': {
          'location_id': 101,
          'address': _main,
          'house_id': 6,
          'link_status': 'matched',
          'status': confirmed ? 'match' : 'unchecked',
          'gis_number': confirmed ? 'OBa03354' : 'Xyx06488',
          if (!confirmed && suggested) ...{
            'possible_gis_match': true,
            'possible_location_id': 100,
            'possible_gis_address': _alias,
            'possible_gis_number': 'OBa03354',
            'can_confirm_same_house': true,
          },
        },
      },
      if (!partial)
        {
          'location_id': 100,
          'match': link,
          if (confirmed) 'id': house,
          'gis': {
            'location_id': 100,
            'address': _alias,
            'house_id': confirmed ? house : null,
            'link_status': link,
            'gis_number': 'OBa03354',
            'candidate_location_id': peer,
            'candidate_gis_number': 'Xyx06488',
            if (!confirmed) 'candidate_house_id': house,
            if (confirmed) 'same_house_confirmed': true,
          },
        },
    ],
  }, cached: cached);
}

RegistryMapSnapshot _merged({int main = 101, bool cached = false}) {
  final s = _registry(confirmed: true, cached: cached);
  final a = _card(main);
  final b = _card(main == 101 ? 100 : 101);
  for (final item in s.byLocation.values) {
    item['gis']['house_merge'] = {
      'primary_id': a.id,
      'other_id': b.id,
      'primary_number': a.gisUniqueNumber,
      'other_number': b.gisUniqueNumber,
      'primary_address': a.name,
      'other_address': b.name,
      'values': {
        'total_area': b.totalArea,
        'rooms': 45,
        'accounts_count': 90,
        'id': 42,
      },
      'choices': {'total_area': b.id},
    };
  }
  return s;
}

class _Rights extends PermissionStateNotifier {
  _Rights(this.update, {this.boilers = false});
  final bool update;
  final bool boilers;
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.managementCompanyRead: true,
      PermissionKey.boilerHouseRead: boilers,
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: update,
    },
  );
}

class _Pages extends Fake implements LocationService {
  final calls = <(int, int, String)>[];
  @override
  Future<List<SavedLocationResponse>> mapHousePage({
    CancelToken? cancelToken,
    required int? boilerHouseId,
    bool assignedOnly = false,
    HouseBuildingKind? houseKind,
    required String query,
    required int skip,
    required int afterId,
    required int limit,
  }) async {
    calls.add((skip, afterId, query));
    if (query.isNotEmpty) return [_card(100)];
    return List.generate(skip < 200 ? 100 : 1, (i) => _card(skip + i + 1));
  }
}

class _Unread extends UnreadCountsNotifier {
  @override
  Map<int, int> build() => const {};
  @override
  Future<void> fetchAll() async {}
}

class _Schedule extends Fake implements IncidentScheduleManager {}

void main() {
  test(
    'Локальное объединение требует обеих карточек и работает без общего дома',
    () {
      RegistryMapSnapshot local({bool partial = false, bool conflict = false}) {
        final rows = _merged().byLocation;
        for (final item in rows.values) {
          final data =
              item['gis'].remove('house_merge') as Map<String, dynamic>;
          item['gis'].remove('same_house_confirmed');
          if (conflict) {
            item['id'] = item['location_id'];
          } else {
            item.remove('id');
          }
          if (!partial || item['location_id'] == 101) {
            item['local_house_merge'] = {...data, 'local_only': true};
          }
        }
        return RegistryMapSnapshot({
          'date': '2026-12-27',
          'revision': 0,
          'items': rows.values.toList(),
        });
      }

      final snapshot = local();
      final a = _card(101), b = _card(100);
      expect(snapshot.mergeFor(b)!.localOnly, isTrue);
      expect(snapshot.mergeFor(a)!.display(a).totalArea, b.totalArea);
      expect(MapHouseRows([a, b], snapshot).length, 1);
      expect(
        mergedMapMarkers(MapDataState(locations: [b, a]), snapshot).locations,
        [a],
      );
      expect(snapshot.confirmedPairIds, isEmpty);
      expect(local(partial: true).mergedHouses, isEmpty);
      expect(local(conflict: true).mergedHouses, isEmpty);
    },
  );

  test(
    'Решение сохраняет отдельные исходники и инциденты на единственной точке',
    () {
      for (final main in [100, 101]) {
        final s = _merged(main: main, cached: true);
        final a = _card(main), b = _card(main == 101 ? 100 : 101);
        final shown = s.mergeFor(a)!.display(a);
        expect(shown.id, main);
        expect(shown.totalArea, b.totalArea);
        expect(shown.accountsCount, 45);
        expect(shown.rooms, 45);
        expect(a.totalArea, isNot(b.totalArea));
        expect(a.rooms, isNull);
        expect(MapHouseRows([b, a], s).length, 1);
        final raw = MapDataState(
          locations: [b, a],
          locationIdsWithIncidents: {b.id},
          locationColorStatuses: {b.id: 'full', a.id: 'partial'},
        );
        final map = mergedMapMarkers(raw, s);
        expect(map.locations, [a]);
        expect(map.locationIdsWithIncidents, contains(a.id));
        expect(map.colorStatusForLocation(a.id), 'full');
        expect(raw.locations.length, 2);
        expect(raw.locationIdsWithIncidents, isNot(contains(a.id)));
        expect(mergedMapMarkers(raw, _registry(confirmed: true)), same(raw));
      }
      final partial = _merged();
      partial.byLocation[101]!['gis'].remove('house_merge');
      expect(partial.mergedHouses, isEmpty);
      final changed = _merged();
      expect(changed.mergeFor(_card(100, name: 'Другой дом')), isNull);
    },
  );

  for (final mode in ['regional', 'local', 'suggestion']) {
    final merged = mode != 'suggestion';
    testWidgets(
      'На карте Махачкалы один результат и поиск по каждому номеру ГИС, режим $mode',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(1280, 900);
        addTearDown(t.view.reset);
        final state = MapDataState(
          boilerHouses: [
            BoilerHouseResponse(
              id: 7,
              address: 'Махачкала',
              latitude: 42.98,
              longitude: 47.45,
              siteNumber: '1',
              totalBoilersCount: 1,
              createdAt: '2026-12-27T00:00:00Z',
            ),
          ],
          locations: [_card(100), _card(101)],
        );
        final snapshot = merged ? _merged() : _registry();
        if (mode == 'local') {
          for (final item in snapshot.byLocation.values) {
            final gis = item['gis'] as Map<String, dynamic>;
            item['local_house_merge'] = {
              ...gis.remove('house_merge') as Map<String, dynamic>,
              'local_only': true,
            };
            gis.remove('same_house_confirmed');
            if (item['location_id'] == 101) {
              item.remove('id');
              item['match'] = gis['link_status'] = 'unmatched';
              gis.remove('house_id');
              gis['gis_number'] = _card(101).gisUniqueNumber;
            } else {
              item['company_name'] = 'ООО Стандарт Сервис';
              item['company_id'] = 7;
            }
          }
        }
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              isOfflineProvider.overrideWithValue(true),
              appUpdateVersionProvider.overrideWithValue(null),
              registryMapProvider.overrideWithValue(snapshot),
              permissionStateProvider.overrideWith(() => _Rights(true, boilers: true)),
              mapDataProvider.overrideWithBuild((_, _) => state),
              allIncidentsProvider.overrideWith(
                (ref) => Stream.value(const []),
              ),
              unreadCountsProvider.overrideWith(_Unread.new),
              usersWithPresenceProvider.overrideWithBuild(
                (_, _) => UsersState(),
              ),
              pendingCountsProvider.overrideWith(
                (ref) => Stream.value(const PendingCounts()),
              ),
              syncActivityProvider.overrideWith(
                (ref) => Stream.value(const SyncActivity(isSyncing: false)),
              ),
              incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
              resolvedMapTileSourceProvider.overrideWithValue(
                const MapTileConfig(
                  urlTemplate: 'https://example.invalid/{z}/{x}/{y}.png',
                ),
              ),
            ],
            child: const MaterialApp(home: MapScreen()),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Карточек: 2'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).first, 'Красноярская 37');
        await t.pumpAndSettle();
        Iterable<int> visible() => t
            .widgetList<HouseAddressSummary>(find.byType(HouseAddressSummary))
            .map((w) => w.house.id);
        expect(find.text('Карточек: 2'), findsOneWidget);
        expect(find.text('Домов: 2'), findsNothing);
        expect(find.text(_possible), merged ? findsNothing : findsOneWidget);
        expect(visible(), [101]);
        if (!merged) {
          await t.tap(find.text('Сравнить'));
          await t.pumpAndSettle();
          expect(visible(), [101, 100]);
        } else {
          expect(find.text('Показать обе'), findsNothing);
          expect(find.text(_confirmed), findsNothing);
          expect(
            t
                .widget<HouseAddressSummary>(find.byType(HouseAddressSummary))
                .house
                .totalArea,
            3688.1,
          );
        }
        for (final card in state.locations) {
          await t.enterText(
            find.byType(TextField).first,
            card.gisUniqueNumber!,
          );
          await t.pumpAndSettle();
          expect(visible(), [merged ? 101 : card.id]);
          if (mode == 'local') {
            expect(find.textContaining('ООО Стандарт Сервис'), findsOneWidget);
            expect(snapshot.byLocation[101]!['id'], isNull);
          }
          expect(find.text(_possible), findsNothing);
        }
        expect(t.takeException(), isNull);
      },
    );
  }

  test(
    'Только двусторонняя подсказка сервера либо явное подтверждение одной привязки',
    () {
      final cards = [_card(100), _card(101)];
      expect(cards.first.fiasHouseGuid, isNot(cards.last.fiasHouseGuid));
      expect(MapHouseRows(cards, _registry()).length, 1);
      expect(
        MapHouseRows(
          cards.reversed.toList(),
          _registry(confirmed: true),
        ).length,
        1,
      );
      expect(cards, hasLength(2));
      for (final snapshot in [
        null,
        _registry(partial: true),
        _registry(suggested: false),
        _registry(peer: 99),
        _registry(cached: true),
        _registry(unlinked: true),
        _registry(house: 7),
        _registry(confirmed: true, house: 7),
        _registry(confirmed: true, unlinked: true),
      ]) {
        expect(MapHouseRows(cards, snapshot).length, 2);
      }
      for (final other in [
        _card(100, name: '$_alias корпус 2'),
        _card(100, name: 'г. Каспийск, ул. Красноярская, 37'),
        _card(100, code: 'Другая запись'),
        _card(100, boiler: 8),
        _card(100, cadastral: '05:99'),
      ]) {
        expect(
          MapHouseRows([
            _card(101, cadastral: '05:01'),
            other,
          ], _registry()).length,
          2,
        );
      }
    },
  );

  testWidgets(
    'Сравнение сохраняет отдельные площади, номера и переходы без записи в базу',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 680);
      addTearDown(t.view.reset);
      final visits = <int>[];
      Future<void> render(
        RegistryMapSnapshot? snapshot, {
        bool edit = true,
        bool incident = false,
        bool offline = false,
      }) async {
        final rows = MapHouseRows([_card(100), _card(101)], snapshot);
        await t.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              permissionStateProvider.overrideWith(() => _Rights(edit)),
              isOfflineProvider.overrideWithValue(offline),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, index) => rows.buildItem(
                    context,
                    index,
                    (_, card) => TextButton(
                      onPressed: () => visits.add(card.id),
                      child: Text(
                        '${card.gisUniqueNumber} · ${card.totalArea} м² · ${card.accountsCount} ЛС',
                      ),
                    ),
                    hasIncident: (id) => incident && id == 100,
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      final primary = find.text('Xyx06488 · 3377.7 м² · 45 ЛС');
      final other = find.text('OBa03354 · 3688.1 м² · 45 ЛС');
      await render(_registry());
      expect(find.text(_possible), findsOneWidget);
      expect(primary, findsOneWidget);
      expect(other, findsNothing);
      await t.tap(find.text('Сравнить'));
      await t.pumpAndSettle();
      expect(find.textContaining('«Сравнить записи»'), findsOneWidget);
      await t.tap(primary);
      await t.tap(other);
      expect(visits, [101, 100]);
      await t.tap(find.text('Свернуть'));
      await t.pumpAndSettle();
      expect(other, findsNothing);
      await render(_registry(confirmed: true));
      expect(find.text(_confirmed), findsOneWidget);
      expect(find.text('Объединить в один дом'), findsOneWidget);
      expect(other, findsNothing);
      await t.tap(find.text('Показать обе'));
      await t.pumpAndSettle();
      expect(other, findsOneWidget);
      expect(find.textContaining('«Сравнить записи»'), findsNothing);
      await render(_registry(confirmed: true), edit: false);
      expect(find.text('Объединить в один дом'), findsNothing);
      await render(_registry(confirmed: true), offline: true);
      expect(find.text('Объединить в один дом'), findsNothing);
      await render(_registry(unlinked: true));
      expect(find.text(_confirmed), findsNothing);
      expect(find.text(_possible), findsNothing);
      expect(other, findsOneWidget);
      await render(null);
      expect(primary, findsOneWidget);
      expect(other, findsOneWidget);
      for (final edit in [true, false]) {
        await render(_registry(), incident: true, edit: edit, offline: edit);
        expect(find.text('Свернуть'), findsNothing);
        expect(other, findsOneWidget);
        expect(find.textContaining('«Сравнить записи»'), findsNothing);
      }
    },
  );

  testWidgets(
    'Карточки на стыке двух страниц и выборка только по второму номеру',
    (t) async {
      final pages = _Pages();
      final state = ValueNotifier<(String, RegistryMapSnapshot?)>(('', null));
      addTearDown(state.dispose);
      await t.pumpWidget(
        ProviderScope(
          overrides: [locationServiceProvider.overrideWithValue(pages)],
          child: MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<(String, RegistryMapSnapshot?)>(
                valueListenable: state,
                builder: (_, filter, _) => CustomScrollView(
                  slivers: [
                    PagedHouseList(
                      boilerHouseId: 7,
                      query: filter.$1,
                      registry: filter.$2,
                      itemBuilder: (_, card) => SizedBox(
                        height: 52,
                        child: Text('Карточка ${card.id}'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(pages.calls, [(0, 0, '')]);
      await t.scrollUntilVisible(find.text('Карточка 100'), 320);
      await t.pumpAndSettle();
      expect(find.text('Карточка 101'), findsOneWidget);
      expect(pages.calls, [(0, 0, ''), (100, 100, '')]);
      state.value = ('', _registry());
      await t.pumpAndSettle();
      expect(find.text(_possible), findsOneWidget);
      state.value = ('', _registry(confirmed: true));
      await t.pumpAndSettle();
      expect(find.text(_confirmed), findsOneWidget);
      expect(find.text('Карточка 101'), findsOneWidget);
      expect(find.text('Карточка 100'), findsNothing);
      state.value = ('', _registry(unlinked: true));
      await t.pumpAndSettle();
      expect(find.text('Карточка 100'), findsOneWidget);
      expect(find.text(_confirmed), findsNothing);
      state.value = ('', _registry(confirmed: true));
      await t.pumpAndSettle();
      expect(pages.calls, [(0, 0, ''), (100, 100, '')]);
      await t.scrollUntilVisible(find.text('Карточка 201'), 550);
      await t.pumpAndSettle();
      expect(pages.calls, [(0, 0, ''), (100, 100, ''), (200, 200, '')]);
      state.value = ('OBa03354', _registry(confirmed: true));
      await t.pump();
      await t.pump(const Duration(milliseconds: 320));
      await t.pumpAndSettle();
      expect(pages.calls.last, (0, 0, 'OBa03354'));
      expect(find.text('Карточка 100'), findsOneWidget);
      expect(find.text('Карточка 101'), findsNothing);
      expect(find.text(_confirmed), findsNothing);
    },
  );
}
