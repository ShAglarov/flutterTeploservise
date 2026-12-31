import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/accounts_list_screen.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/widgets/address_directory_row.dart';
import 'package:teploservice_flutter/widgets/house_detail/house_info_card.dart';
import 'package:teploservice_flutter/widgets/house_kind_filter.dart';
import 'package:teploservice_flutter/widgets/house_type_illustration.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';

import 'support/action_rights.dart' show ActionRights;

class _Map extends MapData {
  _Map(this.houses);
  final List<SavedLocationResponse> houses;

  @override
  MapDataState build() => MapDataState(locations: houses);
}

class _UK extends CurrentOrganizationFunction {
  @override
  OrganizationFunction build() => OrganizationFunction.uk;
}

class _Unread extends UnreadCountsNotifier {
  @override
  Map<int, int> build() => const {};
  @override
  Future<void> fetchAll() async {}
}

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true, permissions: {PermissionKey.incidentRead: true, PermissionKey.savedLocationRead: true},
  );
}

class _Directory extends Fake implements SyncRepository {
  _Directory(this.houses);
  final List<SavedLocationResponse> houses;

  @override
  Future<void>? get openingMap => null;

  @override
  Stream<List<SavedLocationResponse>> watchAllLocations({bool forMap = false}) =>
      Stream.value(houses);
}

class _Footprints extends Fake implements BoilerHouseService {
  final calls = <({bool refresh, List<int> ids})>[];
  Completer<void>? wait;

  @override
  Future<Map<(bool, int), BuildingFootprintDetectionResult>>
  detectBuildingFootprintsBatch(
    List<FootprintRequest> items, {
    bool refreshOsm = false,
  }) async {
    expect(items.every((item) => item.isHouse), isTrue);
    calls.add((refresh: refreshOsm, ids: [for (final item in items) item.id]));
    if (wait != null) await wait!.future;
    return {
      for (final item in items)
        (true, item.id): const BuildingFootprintDetectionResult(found: true),
    };
  }
}

class _Users extends UsersNotifier {
  @override
  UsersState build() => UsersState();
}

class _Schedule extends Fake implements IncidentScheduleManager {}

final _houses = [
  for (final (id, number, kind, floors, residents, accounts) in [
    (1, '128в', HouseBuildingKind.mkd, 12, 165, 165),
    (2, '130', HouseBuildingKind.privateHouse, 1, 4, 1),
    (3, '132', HouseBuildingKind.block, 2, 12, 3),
    (4, '134', HouseBuildingKind.unknown, null, null, null),
  ])
    SavedLocationResponse(
      id: id,
      name: 'ул. Ирчи Казака, д. $number',
      latitude: 42.9849,
      longitude: 47.5047 + id * .0005,
      createdAt: '2026-01-01',
      gisHouseKind: kind.gisCode,
      floors: floors,
      residentsCount: residents,
      accountsCount: accounts,
    ),
];

Future<void> _openPanel(
  WidgetTester tester, {
  required bool multiple,
  _Footprints? footprints,
  List<SavedLocationResponse>? houses,
  Stream<List<IncidentResponse>>? incidents,
  ActionRights? rights,
  bool combined = false,
  bool wide = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = wide ? const Size(1280, 900) : const Size(393, 808);
  addTearDown(tester.view.reset);
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final house = _houses.first;
          final data = [
            if (request.path == '/accounts/' &&
                request.queryParameters['location_id'] == house.id)
              {
                'id': 42,
                'location_id': house.id,
                'location_name': house.name,
                'account_number': '1280042',
                'address': '${house.name}, кв. 42',
                'is_active': true,
              },
          ];
          handler.resolve(
            Response(requestOptions: request, data: data, statusCode: 200),
          );
        },
      ),
    );
  addTearDown(dio.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        serverReachabilityProvider.overrideWithBuild(
          (_, _) => ServerReachability.unreachable,
        ),
        isOfflineProvider.overrideWithValue(footprints == null && rights == null),
        if (footprints != null)
          boilerHouseServiceProvider.overrideWithValue(footprints),
        if (footprints != null)
          syncRepositoryProvider.overrideWithValue(_Directory(houses!)),
        resolvedMapTileSourceProvider.overrideWithValue(
          const MapTileConfig(
            urlTemplate: 'https://example.invalid/{z}/{x}/{y}.png',
          ),
        ),
        if (combined)
          currentOrganizationFunctionProvider.overrideWithBuild((_, _) => OrganizationFunction.both)
        else
          currentOrganizationFunctionProvider.overrideWith(_UK.new),
        mapDataProvider.overrideWith(
          () => _Map(houses ?? (multiple ? _houses : [_houses.first])),
        ),
        appUpdateVersionProvider.overrideWithValue(null),
        unreadCountsProvider.overrideWith(_Unread.new),
        if (rights != null)
          permissionStateProvider.overrideWith(() => rights)
        else if (footprints == null)
          permissionStateProvider.overrideWith(_Permissions.new)
        else
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              isLoaded: true,
              permissions: {
                PermissionKey.incidentRead: true,
                PermissionKey.savedLocationRead: true,
                PermissionKey.savedLocationUpdate: true,
              },
            ),
          ),
        usersWithPresenceProvider.overrideWith(_Users.new),
        usersMapProvider.overrideWithValue(const AsyncData({})),
        housePhotosProvider.overrideWith((ref, id) => Stream.value(const [])),
        incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
        allIncidentsProvider.overrideWith(
          (ref) => incidents ?? Stream.value(const <IncidentResponse>[]),
        ),
        pendingCountsProvider.overrideWith(
          (ref) => Stream.value(const PendingCounts()),
        ),
        syncActivityProvider.overrideWith(
          (ref) => Stream.value(const SyncActivity(isSyncing: false)),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: multiple ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: const MapScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (multiple) {
    final sheet = tester.widget<DraggableScrollableSheet>(
      find.byKey(const ValueKey('map_objects_sheet')),
    );
    sheet.controller!.jumpTo(sheet.maxChildSize);
    await tester.pumpAndSettle();
  }
}

Finder _option(String label) => find.descendant(
  of: find.byType(HouseKindFilter),
  matching: find.text(label),
);

Finder _summary(String value) => find.descendant(
  of: find.byType(HouseAddressSummary),
  matching: find.textContaining(value, findRichText: true),
);

void main() {
  const read = {PermissionKey.savedLocationRead};
  const edit = {...read, PermissionKey.savedLocationUpdate};
  const delete = {...read, PermissionKey.savedLocationDelete};

  testWidgets('iPhone. Свайп дома 111 у читателя открывает только инциденты', (tester) async {
    final house = SavedLocationResponse(
      id: 111,
      name: 'Мира, 111',
      latitude: 42.9849,
      longitude: 47.5047,
      createdAt: '2026-01-01',
    );
    final rights = ActionRights({...read, PermissionKey.incidentRead});
    await _openPanel(tester, multiple: false, rights: rights, houses: [house], combined: true);
    final listRow = find.byKey(const ValueKey('loc_111'));
    await tester.drag(_summary(house.name), const Offset(-190, 0));
    await tester.pumpAndSettle();
    expect(find.descendant(of: listRow, matching: find.text('Инциденты')), findsOneWidget);
    expect(find.text('Удалить'), findsNothing);
    expect(find.text('Редакт.'), findsNothing);
  });

  testWidgets('В УК + РСО без котельных видны дома, свайп следует за правами', (tester) async {
    final rights = ActionRights(read, admin: true);
    await _openPanel(tester, multiple: false, rights: rights, combined: true);
    final row = _summary(_houses.first.name);
    expect(row, findsOneWidget);
    expect(find.byKey(const ValueKey('loc_1')), findsNothing);
    rights.change(delete);
    await tester.pumpAndSettle();
    await tester.drag(row, const Offset(-190, 0));
    await tester.pumpAndSettle();
    expect(find.text('Удалить'), findsOneWidget);
    expect(find.text('Редакт.'), findsNothing);
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(find.text('Удалить дом?'), findsOneWidget);
    rights.change(edit);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить').last);
    await tester.pumpAndSettle();
    expect(find.text('Дом удалён'), findsNothing);
    await tester.drag(row, const Offset(-190, 0));
    await tester.pumpAndSettle();
    expect(find.text('Удалить'), findsNothing);
    expect(find.text('Редакт.'), findsOneWidget);
    rights.change(delete, loaded: false);
    await tester.pumpAndSettle();
    expect(find.text('Редакт.'), findsNothing);
    expect(find.text('Удалить'), findsNothing);
  });

  testWidgets('Карточка дома проверяет право заново после открытия меню', (tester) async {
    final rights = ActionRights(read);
    await _openPanel(tester, multiple: false, rights: rights);
    await tester.tap(_summary(_houses.first.name));
    await tester.pumpAndSettle();
    final card = find.byType(HouseInfoCard);
    expect(tester.widget<HouseInfoCard>(card).onEdit, isNull);
    final menu = find.byTooltip('Действия');
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('Удалить дом'), findsNothing);
    expect(find.text('Редактировать дом'), findsNothing);
    expect(find.text('Скопировать адрес'), findsOneWidget);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    rights.change(delete);
    await tester.pumpAndSettle();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('Редактировать дом'), findsNothing);
    expect(find.text('Удалить дом'), findsOneWidget);
    rights.change(edit);
    await tester.tap(find.text('Удалить дом'));
    await tester.pumpAndSettle();
    expect(find.text('Удалить дом?'), findsNothing);
    expect(tester.widget<HouseInfoCard>(card).onEdit, isNotNull);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('Удалить дом'), findsNothing);
    expect(find.widgetWithText(PopupMenuItem<String>, 'Редактировать дом'), findsOneWidget);
  });

  testWidgets('Широкая карта отдельно проверяет удаление и правку', (tester) async {
    final rights = ActionRights(delete);
    await _openPanel(tester, multiple: false, rights: rights, wide: true);
    await tester.tap(find.byTooltip('Действия'));
    await tester.pumpAndSettle();
    expect(find.text('Удалить'), findsOneWidget);
    expect(find.text('Редактировать'), findsNothing);
    rights.change(edit);
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(find.text('Удалить дом?'), findsNothing);
    await tester.tap(find.byTooltip('Действия'));
    await tester.pumpAndSettle();
    expect(find.text('Удалить'), findsNothing);
    expect(find.text('Редактировать'), findsOneWidget);
  });

  testWidgets('В меню карты сначала профиль и поиск, без 3D-контуров', (
    tester,
  ) async {
    await _openPanel(
      tester,
      multiple: false,
      houses: _houses,
      footprints: _Footprints(),
    );
    await tester.tap(find.bySemanticsLabel('Открыть меню'));
    await tester.pumpAndSettle();
    expect(find.text('3D-контуры домов'), findsNothing);
    final profile = tester.getCenter(find.text('Профиль'));
    final search = tester.getCenter(find.text('Быстрый поиск'));
    expect(profile.dy, lessThan(search.dy));
    expect(search.dy, lessThan(tester.getCenter(find.text('Настройки')).dy));
  });

  testWidgets(
    'Карта не запускает OSM при просмотре, массовый подбор пропускает ручные контуры',
    (tester) async {
      final service = _Footprints();
      final houses = [
        _houses.first,
        for (final (id, source) in [
          (2, 'manual'),
          (3, null),
          (4, 'osm_map_api'),
        ])
          SavedLocationResponse(
            id: id,
            name: 'Дом $id',
            latitude: 42.98,
            longitude: 47.50,
            createdAt: '2026-01-01',
            additionalData: {
              'building_polygon': [
                [42.98, 47.50],
                [42.9802, 47.50],
                [42.98, 47.5002],
              ],
              'building_footprint_source': ?source,
            },
          ),
        SavedLocationResponse(
          id: 5,
          name: 'Другой город',
          latitude: 55.76,
          longitude: 37.61,
          createdAt: '2026-01-01',
          additionalData: {'building_footprint_checked': true},
        ),
        SavedLocationResponse(
          id: 6,
          name: 'Нет точки',
          latitude: 0,
          longitude: 0,
          createdAt: '2026-01-01',
        ),
        SavedLocationResponse(
          id: 7,
          name: 'Снят с баланса',
          latitude: 42.98,
          longitude: 47.50,
          createdAt: '2026-01-01',
          isOffBalance: true,
        ),
      ];
      await _openPanel(
        tester,
        multiple: false,
        houses: houses,
        footprints: service,
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.dragFrom(const Offset(160, 200), const Offset(80, 60));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(service.calls, isEmpty);
      unawaited(tester.state<MapScreenState>(find.byType(MapScreen)).showHouseFootprintDialog());
      await tester.pumpAndSettle();
      expect(find.text('Подобрать (2)'), findsOneWidget);
      await tester.tap(find.textContaining('Обновить также'));
      await tester.pumpAndSettle();
      expect(service.calls, isEmpty);
      expect(find.text('Подобрать (3)'), findsOneWidget);
      await tester.tap(find.text('Включить снятые с баланса'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Подобрать (4)'));
      await tester.pumpAndSettle();
      expect(service.calls.single.refresh, isTrue);
      expect(service.calls.single.ids, unorderedEquals([1, 4, 5, 7]));
      expect(find.text('Найдено — 4'), findsOneWidget);
      await tester.tap(find.text('Закрыть'));
      await tester.pumpAndSettle();
      expect(service.calls, hasLength(1));
    },
  );

  testWidgets('Остановка массового подбора не отправляет следующую группу', (
    tester,
  ) async {
    final service = _Footprints()..wait = Completer<void>();
    final houses = [
      for (var id = 1; id <= 25; id++)
        SavedLocationResponse(
          id: id,
          name: 'Дом $id',
          latitude: 42.98,
          longitude: 47.50,
          createdAt: '2026-01-01',
        ),
    ];
    await _openPanel(
      tester,
      multiple: false,
      houses: houses,
      footprints: service,
    );
    unawaited(tester.state<MapScreenState>(find.byType(MapScreen)).showHouseFootprintDialog());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Подобрать (25)'));
    await tester.pumpAndSettle();
    expect(service.calls.single.refresh, isFalse);
    await tester.tap(find.text('Остановить'));
    service.wait!.complete();
    await tester.pumpAndSettle();
    expect(service.calls, hasLength(1));
    expect(find.text('Подбор остановлен'), findsOneWidget);
  });

  testWidgets(
    'Карта УК исключает 78 отозванных обращений и снимает красный индикатор после закрытия',
    (tester) async {
      final events = StreamController<List<IncidentResponse>>();
      addTearDown(events.close);
      await _openPanel(tester, multiple: false, incidents: events.stream);

      final button = find.ancestor(
        of: find.text('Инциденты'),
        matching: find.byType(IosMapLiquidGlass),
      );
      Finder inside(Finder child) =>
          find.descendant(of: button, matching: child);
      final red = AppTheme.red(tester.element(button));
      final houseIds = [_houses.first.id];
      List<IncidentResponse> history({bool beforeClosing = false}) => [
        for (var id = 1; id <= 160; id++)
          IncidentResponse(
            id: id,
            affectedHouseIds: houseIds,
            boilerHouseId: 7,
            // Первые 78 отозваны в ГИС, следующие 78 закрывает оператор.
            status: id <= 78 || (beforeClosing && id <= 156)
                ? IncidentStatus.open
                : IncidentStatus.resolved,
            gisAppealGuid: 'appeal-$id',
            gisAppealStatus: id <= 78 ? 'Отозвано' : 'В работе',
          ),
      ];
      Future<void> publish([IncidentResponse? incident]) async {
        events.add([...history(), ?incident]);
        await tester.pumpAndSettle();
      }

      void expectNoActive() {
        expect(inside(find.textContaining(RegExp(r'^\d+$'))), findsNothing);
        expect(
          inside(find.byIcon(Icons.mark_chat_unread_rounded)),
          findsNothing,
        );
        expect(tester.widget<IosMapLiquidGlass>(button).tint, isNot(red));
      }

      events.add(history(beforeClosing: true));
      await tester.pumpAndSettle();
      expect(inside(find.text('78')), findsOneWidget);
      expect(tester.widget<IosMapLiquidGlass>(button).tint, red);
      await publish();
      expectNoActive();
      // Привязка только к котельной не исключает заявку из журнала УК.
      await publish(IncidentResponse(
        id: 161,
        boilerHouseId: 7,
        status: IncidentStatus.open,
      ));
      expect(inside(find.text('1')), findsOneWidget);
      expect(tester.widget<IosMapLiquidGlass>(button).tint, red);
      await publish(IncidentResponse(
        id: 161,
        boilerHouseId: 7,
        status: IncidentStatus.closed,
      ));
      expectNoActive();
      IncidentResponse current(IncidentStatus status) =>
          IncidentResponse(id: 162, affectedHouseIds: houseIds, status: status);
      await publish(current(IncidentStatus.open));
      expect(inside(find.text('1')), findsOneWidget);
      expect(
        inside(find.byIcon(Icons.mark_chat_unread_rounded)),
        findsOneWidget,
      );
      expect(tester.widget<IosMapLiquidGlass>(button).tint, red);
      await publish(current(IncidentStatus.closed));
      expectNoActive();

      // Завершение на портале может прийти раньше смены локального статуса.
      for (final portalStatus in ['Исполнено', 'Закрыто']) {
        await publish(
          IncidentResponse(
            id: 164,
            affectedHouseIds: houseIds,
            status: IncidentStatus.open,
            gisAppealGuid: 'appeal-164',
            gisAppealStatus: portalStatus,
          ),
        );
        expectNoActive();
      }

      await publish(
        IncidentResponse(
          id: 163,
          affectedHouseIds: houseIds,
          status: IncidentStatus.open,
          startedAt: DateTime.now()
              .toUtc()
              .add(const Duration(days: 1))
              .toIso8601String(),
        ),
      );
      expect(inside(find.byTooltip('Запланировано: 1')), findsOneWidget);
      expect(tester.widget<IosMapLiquidGlass>(button).tint, isNot(red));
    },
  );

  testWidgets(
    'Панель карты сокращает пгт и показывает полный адрес в карточке',
    (tester) async {
      const full =
          '367902, Республика Дагестан, городской округ город Махачкала, '
          'посёлок городского типа Сулак, улица Базарная, дом 70';
      await _openPanel(
        tester,
        multiple: false,
        houses: [
          SavedLocationResponse(
            id: 8,
            name: full,
            latitude: 42.9849,
            longitude: 47.5047,
            createdAt: '2026-01-01',
            gisUniqueNumber: 'pBa01937',
            gisHouseKind: HouseBuildingKind.privateHouse.gisCode,
          ),
        ],
      );
      expect(_summary('пгт Сулак'), findsOneWidget);
      expect(_summary('ГИС № pBa01937'), findsOneWidget);
      expect(_summary('Республика Дагестан'), findsNothing);
      await tester.tap(_summary('ул. Базарная, д. 70'));
      await tester.pumpAndSettle();
      final card = tester.widget<HouseInfoCard>(find.byType(HouseInfoCard));
      expect(card.location.name, full);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Панель карты с одним МКД открывает его карточку и лицевые счета',
    (tester) async {
      await _openPanel(tester, multiple: false);
      expect(_option('Все'), findsNothing);
      expect(_summary(_houses.first.name), findsOneWidget);
      expect(_summary('МКД'), findsOneWidget);
      expect(_summary('12\u00a0этажей'), findsOneWidget);
      expect(_summary('165\u00a0ЛС'), findsOneWidget);
      expect(_summary('165 жильцов'), findsOneWidget);
      final picture = tester.widget<HouseTypeIllustration>(
        find.byType(HouseTypeIllustration),
      );
      expect(picture.kind, HouseBuildingKind.mkd);

      await tester.tap(_summary(_houses.first.name));
      await tester.pumpAndSettle();
      final card = tester.widget<HouseInfoCard>(find.byType(HouseInfoCard));
      expect(card.location.id, _houses.first.id);

      final accounts = find.text('Лицевые счета');
      await tester.scrollUntilVisible(
        accounts,
        240,
        scrollable: find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(accounts);
      await tester.pumpAndSettle();
      final screen = tester.widget<AccountsListScreen>(
        find.byType(AccountsListScreen),
      );
      expect(screen.locationId, card.location.id);
      expect(
        find.textContaining('1280042', findRichText: true),
        findsOneWidget,
      );
    },
  );

  testWidgets('Панель карты совмещает выбор типа с поиском по адресу', (
    tester,
  ) async {
    await _openPanel(tester, multiple: true);
    expect(_option('4'), findsOneWidget);
    expect(_option('1'), findsNWidgets(4));
    for (final house in _houses) {
      expect(_summary(house.name), findsOneWidget);
    }
    expect(
      tester
          .widgetList<HouseTypeIllustration>(find.byType(HouseTypeIllustration))
          .map((item) => item.kind),
      unorderedEquals(HouseBuildingKind.values),
    );
    await tester.enterText(find.byType(TextField).first, '130');
    await tester.pumpAndSettle();
    expect(_summary(_houses[1].name), findsOneWidget);
    expect(_summary(_houses.first.name), findsNothing);
    await tester.tap(_option('МКД'));
    await tester.pumpAndSettle();
    expect(find.text('Дома не найдены'), findsOneWidget);
    await tester.ensureVisible(_option('ИЖС'));
    await tester.tap(_option('ИЖС'));
    await tester.pumpAndSettle();
    expect(_summary(_houses[1].name), findsOneWidget);
    expect(_summary('1\u00a0ЛС'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      '130',
    );
    await tester.tap(find.byTooltip('Очистить поиск'));
    await tester.pumpAndSettle();
    final chips = find.byType(HouseKindFilter);
    final top = tester.getTopLeft(chips).dy;
    await tester.drag(chips, const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.tap(_option('Блок. застр.'));
    await tester.pumpAndSettle();
    expect(_summary(_houses[2].name), findsOneWidget);
    expect(_summary(_houses[1].name), findsNothing);
    expect(tester.getTopLeft(chips).dy, top);
  });
}
