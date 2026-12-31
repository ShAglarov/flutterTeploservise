import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/location_directory.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/incident_form_controller.dart';
import 'package:teploservice_flutter/screens/incident_form_screen.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/paged_incident_houses.dart';

class _FakeMapData extends MapData {
  final MapDataState _initial;
  _FakeMapData(this._initial);

  @override
  MapDataState build() => _initial;

  void replaceHouses(List<SavedLocationResponse> rows) {
    state = state.copyWith(locations: rows);
  }
}

class _NoopUnreadCounts extends UnreadCountsNotifier {
  @override
  Map<int, int> build() => const {};

  @override
  Future<void> fetchAll() async {}
}

class _NoopPermissionNotifier extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {'boiler_house.read': true, 'saved_location.read': true},
  );
}

class _NoopUsersPresence extends UsersNotifier {
  @override
  UsersState build() => UsersState();
}

class _NoopScheduleManager extends Fake implements IncidentScheduleManager {}

class _LocalHouses extends Fake implements SyncRepository {}

Future<ProviderContainer> _openMap(
  WidgetTester t,
  OrganizationFunction mode,
) async {
  t.view.physicalSize = const Size(1280, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final state = MapDataState(
    locations: [
      for (final id in [1, 2])
        SavedLocationResponse(
          id: id,
          name: 'Мира, $id',
          latitude: 42.98,
          longitude: 47.45,
          boilerHouseId: 3,
          createdAt: '2026-01-01',
        ),
    ],
    boilerHouses: [
      BoilerHouseResponse(
        id: 3,
        address: 'Школьная',
        latitude: 42.98,
        longitude: 47.45,
        siteNumber: '1',
        createdAt: '2026-01-01',
      ),
    ],
    incidents: [
      IncidentResponse(
        id: 4,
        status: IncidentStatus.open,
        title: 'Порыв',
        affectedHouseIds: [1],
        boilerHouseId: 3,
      ),
    ],
    boilerHouseIdsWithIncidents: {3},
    locationIdsWithIncidents: {1},
  );
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        currentOrganizationFunctionProvider.overrideWithBuild((_, _) => mode),
        isOfflineProvider.overrideWithValue(true),
        mapDataProvider.overrideWith(() => _FakeMapData(state)),
        allIncidentsProvider.overrideWith(
          (ref) => Stream.value(state.incidents),
        ),
        unreadCountsProvider.overrideWith(_NoopUnreadCounts.new),
        permissionStateProvider.overrideWith(_NoopPermissionNotifier.new),
        usersWithPresenceProvider.overrideWith(_NoopUsersPresence.new),
        pendingCountsProvider.overrideWith(
          (ref) => Stream.value(const PendingCounts()),
        ),
        syncActivityProvider.overrideWith(
          (ref) => Stream.value(const SyncActivity(isSyncing: false)),
        ),
        incidentScheduleManagerProvider.overrideWithValue(
          _NoopScheduleManager(),
        ),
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
  return ProviderScope.containerOf(
    t.element(find.byType(MapScreen)),
    listen: false,
  );
}

Future<(ProviderContainer, IncidentResponse)> _openForm(
  WidgetTester t, {
  MapDataState? map,
  OrganizationFunction? mode,
  Dio? directory,
}) async {
  final incident = IncidentResponse(
    id: 1,
    title: 'Порыв',
    description: 'Исходное',
    status: IncidentStatus.open,
    severity: '1',
    notificationConfig: NotificationConfig(type: AudienceType.broadcast),
  );
  final nav = GlobalKey<NavigatorState>();
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        mapDataProvider.overrideWith(() => _FakeMapData(map ?? MapDataState())),
        if (mode != null)
          currentOrganizationFunctionProvider.overrideWithBuild((_, _) => mode),
        if (directory != null) ...[
          dioProvider.overrideWithValue(directory),
          locationServiceProvider.overrideWithValue(
            LocationService(directory, _LocalHouses()),
          ),
        ],
        usersProvider.overrideWithValue(const AsyncData([])),
      ],
      child: MaterialApp(navigatorKey: nav, home: const Scaffold()),
    ),
  );
  nav.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => IncidentFormScreen(initialIncident: incident),
    ),
  );
  await t.pumpAndSettle();
  return (
    ProviderScope.containerOf(
      t.element(find.byType(IncidentFormScreen)),
      listen: false,
    ),
    incident,
  );
}

Future<void> _exit(WidgetTester t, {required bool dirty}) async {
  await t.pumpAndSettle();
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
  expect(
    find.text('Выйти без сохранения?'),
    dirty ? findsOneWidget : findsNothing,
  );
  if (dirty) {
    await t.tap(find.text('Продолжить правку'));
    await t.pumpAndSettle();
  } else {
    expect(find.byType(IncidentFormScreen), findsNothing);
  }
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Форма — Мира 2, тип и УК ограничивают выбор и снятие всех', (
    t,
  ) async {
    t.view.physicalSize = const Size(840, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final houses = [
      for (final (id, number, company, kind) in const [
        (1, '2А', 'Север', 'MKD'),
        (2, '12', 'Север', 'MKD'),
        (3, '12, кв. 2', 'Север', 'MKD'),
        (4, '2Б', 'Юг', 'MKD'),
        (5, '2В', 'Север', 'ZHD'),
        (6, '2', 'Север', 'MKD'),
        (7, '12, корпус 2', 'Север', 'MKD'),
      ])
        SavedLocationResponse(
          id: id,
          name: 'ул. Мира, д. $number',
          managementCompanyName: company,
          gisHouseKind: kind,
          latitude: 42,
          longitude: 47,
          createdAt: '2026-01-01',
        ),
    ];
    final (container, inc) = await _openForm(
      t,
      map: MapDataState(locations: houses),
      mode: OrganizationFunction.uk,
    );
    final form = incidentFormControllerProvider(inc);
    container.read(form.notifier).toggleHouse(2);
    await t.pumpAndSettle();
    await _tap(t, find.text('Выбрать дома'));
    Finder inSheet(Finder finder) =>
        find.descendant(of: find.byType(IncidentHouseSheet), matching: finder);
    Iterable<String?> visible() => t
        .widgetList<SwitchListTile>(inSheet(find.byType(SwitchListTile)))
        .map((row) => (row.title as Text).semanticsLabel);
    await t.enterText(inSheet(find.byType(TextField)), 'Мира 2');
    await t.pumpAndSettle();
    expect(visible(), [
      'ул. Мира, д. 2',
      'ул. Мира, д. 2А',
      'ул. Мира, д. 2Б',
      'ул. Мира, д. 2В',
    ]);
    await _tap(t, inSheet(find.text('МКД')));
    await _tap(t, inSheet(find.text('Север')));
    expect(visible(), ['ул. Мира, д. 2', 'ул. Мира, д. 2А']);
    await _tap(t, inSheet(find.text('Выбрать все')));
    expect(container.read(form).affectedHouseIds, {1, 2, 6});
    await _tap(t, inSheet(find.text('Снять все')));
    expect(container.read(form).affectedHouseIds, {2});

    // Удалённый во время поиска дом не должен вернуться в массовый выбор.
    final map = container.read(mapDataProvider.notifier) as _FakeMapData;
    map.replaceHouses(houses.skip(1).toList());
    await t.pumpAndSettle();
    expect(visible(), ['ул. Мира, д. 2']);
    await _tap(t, inSheet(find.text('Выбрать все')));
    expect(container.read(form).affectedHouseIds, {2, 6});
    await _tap(t, inSheet(find.byTooltip('Очистить')));
    expect(visible(), [
      'ул. Мира, д. 12',
      'ул. Мира, д. 12, кв. 2',
      'ул. Мира, д. 2',
      'ул. Мира, д. 12, корпус 2',
    ]);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(container.read(form).affectedHouseIds, {2, 6});
  });

  testWidgets('Форма — область РСО и смена организации при открытом выборе', (
    t,
  ) async {
    final (container, inc) = await _openForm(
      t,
      mode: OrganizationFunction.rso,
      map: MapDataState(
        locations: [
          for (final (id, boiler) in const [(1, 7), (2, null), (3, null)])
            SavedLocationResponse(
              id: id,
              name: 'Мира, $id',
              latitude: 42,
              longitude: 47,
              boilerHouseId: boiler,
              createdAt: '2026-01-01',
            ),
        ],
      ),
    );
    final form = incidentFormControllerProvider(inc);
    container.read(form.notifier).toggleHouse(3);
    await t.pumpAndSettle();
    await _tap(t, find.text('Выбрать дома'));
    expect(find.text('Мира, 1'), findsOneWidget);
    expect(find.text('Мира, 2'), findsNothing);
    expect(find.text('Мира, 3'), findsOneWidget);
    await _tap(t, find.text('Выбрать все'));
    expect(container.read(form).affectedHouseIds, {1, 3});
    container.read(currentOrganizationProvider.notifier).set(345);
    await t.pumpAndSettle();
    expect(find.byType(IncidentHouseSheet), findsNothing);
    expect(find.text('Мира, 1'), findsNothing);
    await _tap(t, find.text('Данные изменились. Закрыть выбор домов'));
    expect(find.byType(IncidentFormScreen), findsOneWidget);
  });

  testWidgets('Форма — страница домов и массовый выбор передают одни фильтры', (
    t,
  ) async {
    final calls = <Map<String, dynamic>>[];
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, handler) {
          final q = r.queryParameters;
          if (r.path == '/locations/') calls.add(q);
          handler.resolve(
            Response(
              requestOptions: r,
              data: r.path == '/locations/count'
                  ? {'house_kind_counts': {'MKD': 5, 'ZHD': 2}}
                  : [
                      if (r.path == '/locations/' &&
                          q['q'] == 'Мира 2' &&
                          q['gis_house_kind'] == 'MKD')
                        for (final (id, number) in const [(6, '2'), (1, '2А')])
                          {
                            'id': id,
                            'name': 'Мира, $number',
                            'boiler_house_id': 7,
                            'gis_house_kind': 'MKD',
                            'latitude': 0,
                            'longitude': 0,
                            'created_at': '2026-01-01',
                          },
                    ],
            ),
          );
        },
      ),
    );
    final (container, inc) = await _openForm(
      t,
      map: MapDataState(directory: const LocationDirectory(6000, {7: 6000})),
      mode: OrganizationFunction.rso,
      directory: dio,
    );
    await _tap(t, find.text('Выбрать дома'));
    expect(find.byType(PagedIncidentHouses), findsOneWidget);
    await _tap(t, find.text('МКД'));
    calls.clear();
    await t.enterText(find.byType(TextField).last, ' Мира 2 ');
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(find.text('Мира, 2'), findsOneWidget);
    expect(find.text('Мира, 2А'), findsOneWidget);
    await _tap(t, find.text('Выбрать / снять все'));
    expect(calls, hasLength(2));
    expect(calls.first['compact'], isTrue);
    expect(calls.last['directory'], isTrue);
    for (final call in calls) {
      expect(call['q'], 'Мира 2');
      expect(call['gis_house_kind'], 'MKD');
      expect(call['assigned_only'], isTrue);
      expect(call['off_balance'], 'exclude');
      expect(call.containsKey('after_id'), isFalse);
    }
    expect(container.read(incidentFormControllerProvider(inc)).affectedHouseIds, {
      1,
      6,
    });
  });

  testWidgets('Форма — возврат к исходной аудитории снимает предупреждение', (
    t,
  ) async {
    final (container, inc) = await _openForm(t);
    final ctrl = container.read(incidentFormControllerProvider(inc).notifier);
    ctrl.updateNotificationConfig(
      NotificationConfig(type: AudienceType.roleBased),
    );
    await _exit(t, dirty: true);
    ctrl.updateNotificationConfig(
      NotificationConfig(type: AudienceType.broadcast),
    );
    await _exit(t, dirty: false);
  });

  testWidgets(
    'Форма — смена ответственного с сервера сохраняет независимую правку',
    (t) async {
      final (container, inc) = await _openForm(t);
      final provider = incidentFormControllerProvider(inc);
      final ctrl = container.read(provider.notifier);
      ctrl.updateDescription('Правка');
      await t.pump();
      container
          .read(realtimeEventBusProvider)
          .publish(
            RealtimeDomainEvent(
              entityType: 'incident',
              entityId: '1',
              entityIdInt: 1,
              rawAction: 'update',
              action: RealtimeAction.update,
              receivedAt: DateTime.now(),
              entityData: const {'assigned_to': 7},
            ),
          );
      await t.pumpAndSettle();
      expect(container.read(provider).assignedTo, 7);
      await _exit(t, dirty: true);
      ctrl.updateDescription('Исходное');
      await _exit(t, dirty: false);
    },
  );

  testWidgets(
    'РСО — фильтр внутри котельной не сбрасывает общий выбор котельных',
    (t) async {
      final c = await _openMap(t, OrganizationFunction.rso);
      c.read(mapFilterProvider.notifier).toggleOnlyIncidents();
      await t.pumpAndSettle();
      await _tap(t, find.text('Школьная').first);
      await _tap(t, find.text('Все (2)'));
      expect(find.text('Мира, 2'), findsOneWidget);
      expect(c.read(mapFilterProvider).showOnlyIncidents, isTrue);
      await _tap(t, find.text('С инцидентами (1)'));
      expect(find.text('Мира, 2'), findsNothing);
      await t.enterText(find.byType(TextField).first, 'Несуществующая');
      await t.pumpAndSettle();
      await _tap(t, find.text('Показать все дома'));
      expect(find.text('Мира, 2'), findsOneWidget);
      await _tap(t, find.byTooltip('К списку котельных'));
      expect(c.read(mapFilterProvider).showOnlyIncidents, isTrue);
    },
  );

  testWidgets('УК — Все и сброс пустого поиска снимают общий фильтр', (
    t,
  ) async {
    final c = await _openMap(t, OrganizationFunction.uk);
    await _tap(t, find.text('С инцидентами (1)'));
    expect(c.read(mapFilterProvider).showOnlyIncidents, isTrue);
    await _tap(t, find.text('Все (2)'));
    expect(c.read(mapFilterProvider).showOnlyIncidents, isFalse);
    await _tap(t, find.text('С инцидентами (1)'));
    await t.enterText(find.byType(TextField).first, 'Несуществующая');
    await t.pumpAndSettle();
    await _tap(t, find.text('Показать все дома'));
    expect(c.read(mapSearchQueryProvider), isEmpty);
    expect(c.read(mapFilterProvider).showOnlyIncidents, isFalse);
    expect(find.text('Мира, 2'), findsOneWidget);
  });
}
