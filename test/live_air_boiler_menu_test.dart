import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_directory.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/cached_tile_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/utils/error_message_mapper.dart';
import 'package:teploservice_flutter/utils/offline_write.dart';
import 'package:teploservice_flutter/widgets/boiler_house/boiler_house_mini_card.dart';
import 'package:teploservice_flutter/widgets/boiler_house/boiler_3d_map_layer.dart';
import 'package:teploservice_flutter/widgets/boiler_house_form_dialog.dart';
import 'package:teploservice_flutter/widgets/heating_network/network_node_sheet.dart';
import 'package:teploservice_flutter/widgets/heating_network/pipe_segment_mini_card.dart';
import 'package:teploservice_flutter/widgets/heating_network/pipe_segment_sheet.dart';
import 'package:teploservice_flutter/widgets/heating_network/schematic_line_mini_card.dart';
import 'package:teploservice_flutter/widgets/house_form_dialog.dart';
import 'package:teploservice_flutter/widgets/map_house_rows.dart';
import 'package:teploservice_flutter/widgets/paged_house_list.dart';

import 'support/action_rights.dart';

const _address = 'Учебная котельная 42';
const _read = {PermissionKey.boilerHouseRead};
const _edit = {..._read, PermissionKey.boilerHouseUpdate};
const _delete = {..._read, PermissionKey.boilerHouseDelete};
const _all = {..._edit, PermissionKey.boilerHouseDelete};
final _house = SavedLocationResponse(
  id: 8,
  name: 'Учебная, 8',
  latitude: 42.986,
  longitude: 47.507,
  boilerHouseId: 42,
  createdAt: '2026-01-01T12:00:00Z',
);

class _Map extends MapData {
  List<PipeSegmentModel> pipes = const [];

  void renameHouse() {
    state = state.copyWith(locations: [
      SavedLocationResponse(
        id: _house.id,
        name: 'Учебная, 9',
        latitude: _house.latitude,
        longitude: _house.longitude,
        boilerHouseId: 42,
        createdAt: '2026-01-01T12:00:00Z',
      ),
    ]);
  }

  void showPipe() {
    pipes = const [
      PipeSegmentModel(
        backendId: 12, localUuid: 'pipe', boilerHouseId: 42, name: 'Трасса',
        startNodeLocalUuid: 'x', endNodeLocalUuid: 'y', calculatedLengthM: 90,
        coordinates: [LatLng(42.9860, 47.503), LatLng(42.9860, 47.505)],
      ),
    ];
    state = state.copyWith(pipeSegments: pipes);
  }

  @override
  MapDataState build() => MapDataState(
    pipeSegments: pipes,
    locations: [
      if (ref.watch(permissionStateProvider).hasPermission(PermissionKey.savedLocationRead)) _house,
    ],
    boilerHouses: [
      BoilerHouseResponse(
        id: 42,
        address: _address,
        latitude: 42.985,
        longitude: 47.505,
        createdAt: '2026-01-01T12:00:00Z',
      ),
    ],
  );
}

class _Boilers extends Fake implements BoilerHouseService {
  final deleted = <int>[];
  Future<void> Function()? beforeWrite;
  String? saved;

  final createdIds = <String?>[];
  bool includeCreated = false;
  @override
  Future<BoilerHouseResponse> createBoilerHouse(
    BoilerHouseCreate boilerHouse, {
    String? idempotencyKey,
  }) async {
    createdIds.add(boilerHouse.boilerHouseUUID);
    throw DioException.connectionError(
      requestOptions: RequestOptions(
        method: 'POST',
        baseUrl: 'https://test.invalid/api/v1',
        path: '/boiler-houses/',
        headers: {'Idempotency-Key': 'test-create-93417'},
        extra: {'ws_command_sent': true},
      ),
      reason: '1012',
    );
  }

  @override
  Future<List<BoilerHouseResponse>> getAllBoilerHouses({bool forceRefresh = false}) async {
    expect(forceRefresh, isTrue);
    return [
      for (final id in [21, if (includeCreated) 29])
        BoilerHouseResponse(
          id: id,
          address: 'Учебная 93417 а',
          latitude: 42.985,
          longitude: 47.505,
          createdAt: '2026-01-01T12:00:00Z',
          boilerHouseUUID: id == 21 ? 'other' : createdIds.single,
        ),
    ];
  }

  int reads = 0;
  @override
  Future<BoilerHouseResponse> getBoilerHouse(
    int id, {
    bool requireServer = false,
    bool Function()? isCurrent,
  }) async {
    expect(requireServer, isTrue);
    expect(isCurrent?.call(), isTrue);
    expect(id, 42);
    reads++;
    return BoilerHouseResponse(
      id: id,
      address: 'Учебная 93417 а',
      latitude: 42.985,
      longitude: 47.505,
      createdAt: '2026-01-01T12:00:00Z',
    );
  }

  @override
  Future<BoilerHouseResponse> updateBoilerHouse(
    int id,
    BoilerHouseUpdate update, {
    String? ifUnmodifiedSince,
    String? idempotencyKey,
  }) async {
    await beforeWrite?.call();
    saved = update.address;
    return BoilerHouseResponse(
      id: id,
      address: saved!,
      latitude: 42.985,
      longitude: 47.505,
      createdAt: '2026-01-01T12:00:00Z',
    );
  }

  @override
  Future<void> deleteBoilerHouse(int id, {String? idempotencyKey, String? ifUnmodifiedSince}) async {
    expect(ifUnmodifiedSince, '2026-01-01T12:00:00.000000Z');
    await beforeWrite?.call();
    deleted.add(id);
  }

  @override
  Future<List<PhotoInfo>> getBoilerHousePhotos(int boilerHouseId) async => [];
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

class _Locations extends Fake implements LocationService {
  String? saved;

  @override
  Future<SavedLocationResponse> updateSavedLocation(
    int id,
    SavedLocationUpdate update, {
    String? ifUnmodifiedSince,
    String? idempotencyKey,
  }) async {
    saved = update.name;
    return SavedLocationResponse.fromJson({..._house.toJson(), 'name': saved});
  }
}

class _Repository extends Fake implements SyncRepository {
  String? queued;

  @override
  Future<void> saveLocationEditOffline({
    required SavedLocationResponse local,
    required Map<String, dynamic> payload,
    required String? baseVersion,
  }) async {
    queued = local.name;
  }

  @override
  Future<void> enqueueChange({
    required String entityType,
    int? entityId,
    required String actionType,
    required Map<String, dynamic> payload,
    int? priority,
    String? baseVersion,
  }) async {
    queued = payload['name'] as String;
  }

  @override
  Future<void> upsertBoilerHouses(List<BoilerHouseResponse> boilerHouses) async {}
}

// Пока локальная карта ждёт применения событий, страница домов и итоги
// уже могут получить ответ сервера. Для последнего дома ключ котельной исчезает.
class _Directory extends _Repository {
  final updates = StreamController<LocationDirectory>.broadcast();
  final boilers = StreamController<List<BoilerHouseResponse>>.broadcast();
  final points = StreamController<List<SavedLocationResponse>>.broadcast();
  LocationDirectory cached = const LocationDirectory(6000, {});
  String? serverName;
  int version = 0;
  int countRequests = 0;
  int pageRequests = 0;
  bool supersedeOnce = false;
  Completer<void>? delayCount;
  Completer<void>? delayPage;
  bool cachedPage = false;
  bool offline = false;

  Object response(RequestOptions req) {
    if (req.path == '/locations/') {
      pageRequests++;
      return [
        if (serverName != null) {..._house.toJson(), 'name': serverName},
      ];
    }
    if (req.path == '/locations/count') {
      if (req.queryParameters['with_boiler_counts'] != true) return {'house_kind_counts': {}};
      countRequests++;
      if (supersedeOnce) {
        version++;
        supersedeOnce = false;
      }
      return {
        'supports_map_only': true,
        'count': serverName == null ? 6000 : 6001,
        'active_count': serverName == null ? 6000 : 6001,
        'boiler_counts': {if (serverName != null) '42': 1},
      };
    }
    return [];
  }

  BoilerHouseResponse boiler(String address) => BoilerHouseResponse(
    id: 42,
    address: address,
    latitude: 42.985,
    longitude: 47.505,
    createdAt: '2026-01-01T12:00:00Z',
  );

  @override
  Stream<List<BoilerHouseResponse>> watchAllBoilerHouses() async* {
    yield [boiler(_address)];
    yield* boilers.stream;
  }

  @override
  Stream<List<SavedLocationResponse>> watchAllLocations({bool forMap = false}) => points.stream;
  @override
  Stream<List<NetworkNodeModel>> watchActiveNetworkNodes() => const Stream.empty();
  @override
  Stream<List<PipeSegmentModel>> watchActivePipeSegments() => const Stream.empty();
  @override
  Stream<LocationDirectory?> watchMapDirectory() async* {
    yield cached;
    yield* updates.stream;
  }

  @override
  Future<void> saveMapDirectory(LocationDirectory? directory) async {
    updates.add(cached = directory!);
  }

  @override
  void forgetSnapshot(String scope) => version++;
  @override
  int snapshotVersion(String scope) => version;
  @override
  Future<bool> applySnapshotIfCurrent(String scope, int version, Future<void> Function() apply) async {
    if (version != this.version) return false;
    await apply();
    return true;
  }
}

class _Graph extends _Directory {
  static const chamber = NetworkNodeModel(
    localUuid: 'nx',
    backendId: 41,
    nodeType: NetworkNodeType.heatChamber,
    boilerHouseId: 42,
    name: 'ТК-41',
    latitude: 42.986,
    longitude: 47.503,
    valves: [
      ValveItem(
        id: 'v',
        type: ValveType.gateValve,
        dnMm: 150,
        pipeSegmentLocalUuid: 'px',
        pipeSegmentId: 42,
      ),
    ],
  );
  static const branch = NetworkNodeModel(
    localUuid: 'ny',
    backendId: 43,
    nodeType: NetworkNodeType.junction,
    boilerHouseId: 42,
    name: 'Точка 43',
    latitude: 42.986,
    longitude: 47.505,
  );
  static const section = PipeSegmentModel(
    backendId: 42,
    localUuid: 'px',
    boilerHouseId: 42,
    name: 'Трасса 42',
    dnSupplyMm: 150,
    startNodeLocalUuid: 'nx',
    endNodeLocalUuid: 'ny',
    calculatedLengthM: 90.0,
    coordinates: [LatLng(42.986, 47.503), LatLng(42.986, 47.505)],
  );
  final nodes = StreamController<List<NetworkNodeModel>>.broadcast();
  final segments = StreamController<List<PipeSegmentModel>>.broadcast();
  List<NetworkNodeModel> currentNodes = const [chamber, branch];
  List<PipeSegmentModel> currentSegments = const [section];
  @override
  Stream<List<NetworkNodeModel>> watchActiveNetworkNodes() => nodes.stream;
  @override
  Stream<List<PipeSegmentModel>> watchActivePipeSegments() => segments.stream;
  @override
  Future<List<NetworkNodeModel>> getActiveNetworkNodes() async => currentNodes;
  @override
  Future<List<PipeSegmentModel>> getActivePipeSegments() async => currentSegments;
  void publish() {
    nodes.add(currentNodes);
    segments.add(currentSegments);
  }

  void register() {
    addTearDown(nodes.close);
    addTearDown(segments.close);
    addTearDown(updates.close);
    addTearDown(boilers.close);
    addTearDown(points.close);
  }
}

Future<_Boilers> _open(
  WidgetTester tester,
  ActionRights rights, {
  bool wide = true,
  bool offline = false,
  bool canEditOffline = false,
  int Function()? session,
  _Locations? locations,
  Future<String> Function(RequestOptions)? onReceipt,
  _Repository? repo,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = wide ? const Size(1280, 900) : const Size(393, 808);
  addTearDown(tester.view.reset);
  final tiles = CachedTileProviderManager.instance.tileProvider as CachedTileProvider;
  final blank = InterceptorsWrapper(
    onRequest: (req, handler) => handler.resolve(
      Response<List<int>>(requestOptions: req, data: TileProvider.transparentImage, statusCode: 200),
    ),
  );
  tiles.dio.interceptors.add(blank);
  addTearDown(() => tiles.dio.interceptors.remove(blank));
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (req, handler) async {
          if (req.path == '/sync/write-receipt' && onReceipt != null) {
            final status = await onReceipt(req);
            handler.resolve(Response(requestOptions: req, data: {'state': status}, statusCode: 200));
            return;
          }
          final data = repo is _Directory ? repo.response(req) : [];
          if (repo is _Directory && req.queryParameters['with_boiler_counts'] == true) {
            await repo.delayCount?.future;
          }
          if (repo is _Directory && req.path == '/locations/') await repo.delayPage?.future;
          handler.resolve(Response(
            requestOptions: req,
            data: data,
            statusCode: 200,
            extra: {if (repo is _Directory && repo.cachedPage) offlineCacheExtraKey: true},
          ));
        },
      ),
    );
  addTearDown(dio.close);
  final boilers = _Boilers();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        if (session != null) tenantSessionProvider.overrideWith((_) => session()),
        syncRepositoryProvider.overrideWithValue(repo ?? _Repository()),
        if (repo is! _Directory) locationServiceProvider.overrideWithValue(locations ?? _Locations()),
        boilerHouseServiceProvider.overrideWithValue(boilers),
        serverReachabilityProvider.overrideWithBuild((_, _) => ServerReachability.unreachable),
        isOfflineProvider.overrideWith((_) => repo is _Directory ? repo.offline : offline),
        canEditOfflineProvider.overrideWithValue(canEditOffline),
        resolvedMapTileSourceProvider.overrideWithValue(
          const MapTileConfig(urlTemplate: 'https://example.invalid/{z}/{x}/{y}.png'),
        ),
        currentOrganizationFunctionProvider.overrideWithBuild((_, _) => OrganizationFunction.both),
        if (repo is! _Directory)
          mapDataProvider.overrideWith(_Map.new)
        else
          mapHasGisPairsProvider.overrideWithValue(true),
        appUpdateVersionProvider.overrideWithValue(null),
        unreadCountsProvider.overrideWith(_Unread.new),
        permissionStateProvider.overrideWith(() => rights),
        usersWithPresenceProvider.overrideWith(_Users.new),
        usersMapProvider.overrideWithValue(const AsyncData({})),
        boilerPhotosProvider.overrideWith((ref, id) => Stream.value(const [])),
        housePhotosProvider.overrideWith((ref, id) => Stream.value(const [])),
        incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
        allIncidentsProvider.overrideWith((ref) => Stream.value(const <IncidentResponse>[])),
        pendingCountsProvider.overrideWith((ref) => Stream.value(const PendingCounts())),
        syncActivityProvider.overrideWith((ref) => Stream.value(const SyncActivity(isSyncing: false))),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme.copyWith(
          textTheme: AppTheme.lightTheme.textTheme.apply(fontFamily: 'Roboto'),
        ),
        home: const MapScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text(_address), findsOneWidget);
  return boilers;
}

Future<void> _menu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Действия'));
  await tester.pumpAndSettle();
  expect(find.text('Открыть дома'), findsOneWidget);
  expect(find.text('Показать на карте'), findsOneWidget);
}

Future<void> _rename(WidgetTester tester, String oldName, String name) async {
  final field = find.byWidgetPredicate((w) => w is EditableText && w.controller.text == oldName);
  await tester.enterText(field, name);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Сохранить'));
  await tester.pumpAndSettle();
}

Future<void> _onlyMessage(WidgetTester tester, String expected) async {
  expect(find.text(expected), findsOneWidget);
  // Диалог и карта используют один ScaffoldMessenger. Второе сообщение
  // показывается только после исчезновения первого.
  ScaffoldMessenger.of(tester.element(find.byType(MapScreen))).hideCurrentSnackBar();
  await tester.pumpAndSettle();
  expect(find.text('Дом успешно обновлен'), findsNothing);
  expect(find.text('Котельная успешно обновлена'), findsNothing);
  expect(find.byType(SnackBar), findsNothing);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Roboto')
          ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf')))
        .load();
  });

  for (final wide in [false, true]) {
    for (final scenario in [
      'rename',
      'diameter',
      'rights',
      'detach',
      'repeat',
      'write',
      'abris',
      'replaced',
      'close',
    ]) {
      testWidgets('Камера. Связанные ветки, $scenario, широкий экран $wide', (t) async {
        final dir = _Graph()..register();
        final allowed = {
          ..._read,
          PermissionKey.savedLocationRead,
          PermissionKey.heatingNetworkRead,
          PermissionKey.heatingNetworkWrite,
        };
        final rights = ActionRights(allowed);
        await _open(t, rights, wide: wide, repo: dir);
        final scope = ProviderScope.containerOf(t.element(find.byType(MapScreen)), listen: false);
        final ws = scope.read(realtimeEventBusProvider);
        dir.publish();
        await t.pumpAndSettle();
        final panel = t.widget<DraggableScrollableSheet>(find.byKey(const ValueKey('map_objects_sheet')));
        panel.controller!.jumpTo(panel.minChildSize);
        await t.pumpAndSettle();
        final map = MapController.of(t.element(find.byType(Boiler3DBuildingLayer)));
        const target = LatLng(42.986, 47.503);
        map.move(target, 17);
        await t.pumpAndSettle();
        final point = map.camera.latLngToScreenPoint(target);
        await t.tapAt(t.getTopLeft(find.byType(FlutterMap)) + Offset(point.x, point.y));
        await t.pump(const Duration(milliseconds: 350));
        await t.pumpAndSettle();
        final choose = find.byKey(const ValueKey(('node', 'nx')));
        if (choose.evaluate().isNotEmpty) {
          await t.tap(choose);
          await t.pumpAndSettle();
        }
        final sheet = find.byType(NetworkNodeSheet);
        expect(sheet, findsOneWidget);
        final input = find.widgetWithText(TextField, 'ТК-41');
        final name = t.widget<TextField>(input).controller!;
        await t.enterText(input, 'Черновик узла');
        await t.pumpAndSettle();
        final old = find.text('→ в сторону Точка 43, Ду150');
        await t.scrollUntilVisible(
          old,
          160,
          scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)).first,
        );
        await t.pumpAndSettle();
        expect(old, findsOneWidget);
        Future<void> refresh(String kind, int id) async {
          final event = RealtimeDomainEvent(
            entityType: kind,
            action: RealtimeAction.reload,
            rawAction: 'reload',
            changes: const {'point_reload': true},
            affectedIds: [id],
            receivedAt: DateTime.now(),
          );
          ws.publishForRemoteReaders(event);
          await t.pump();
          dir.publish();
          ws.publish(event, includeRemoteReaders: false);
          await t.pumpAndSettle();
          await t.pump(const Duration(milliseconds: 300));
          await t.pumpAndSettle();
        }

        if (scenario == 'abris') {
          final add = find.byKey(const ValueKey('add_abris_btn'));
          await t.scrollUntilVisible(
            add,
            200,
            scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)).first,
          );
          await t.pumpAndSettle();
          await t.tap(add);
          await t.pumpAndSettle();
          expect(find.text('Добавить ориентир (абрис)'), findsOneWidget);
          rights.change(_read);
          await t.pumpAndSettle();
          expect(find.text('Добавить ориентир (абрис)'), findsNothing);
          expect(find.byKey(const ValueKey('abris_save_btn')), findsNothing);
        } else if (scenario == 'rename') {
          dir.currentNodes = [_Graph.chamber, _Graph.branch.copyWith(name: 'Новое имя', latitude: 42.987)];
          await refresh('network_node', 43);
          expect(scope.read(mapDataProvider).networkNodes.last.name, 'Новое имя');
          expect(find.text('→ в сторону Новое имя, Ду150'), findsOneWidget);
          expect(old, findsNothing);
        } else if (scenario == 'diameter') {
          dir.currentSegments = [_Graph.section.copyWith(dnSupplyMm: 250)];
          await refresh('pipe_segment', 42);
          expect(scope.read(mapDataProvider).pipeSegments.single.dnSupplyMm, 250);
          expect(find.text('→ в сторону Точка 43, Ду250'), findsOneWidget);
          expect(old, findsNothing);
        } else {
          await t.tap(old);
          await t.pumpAndSettle();
          expect(find.text('Редактировать задвижку'), findsOneWidget);
          final apply = t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Сохранить')).onPressed!;
          if (scenario == 'repeat') {
            dir.currentNodes = [_Graph.chamber, _Graph.branch.copyWith(name: 'Новое имя')];
            await refresh('network_node', 43);
            await refresh('network_node', 43);
            expect(old, findsNothing);
            expect(find.text('→ в сторону Новое имя, Ду150'), findsWidgets);
          } else if (scenario == 'write') {
            rights.change({...allowed}..remove(PermissionKey.heatingNetworkWrite));
            await t.pumpAndSettle();
            expect(find.text('Редактировать задвижку'), findsNothing);
            apply();
            await t.pumpAndSettle();
            expect(find.text('Сохранить'), findsNothing);
          } else if (scenario == 'replaced') {
            dir.currentNodes = [
              _Graph.chamber.copyWith(
                valves: const [ValveItem(id: 'v2', type: ValveType.gateValve, dnMm: 80, label: 'Замена 2')],
              ),
              _Graph.branch,
            ];
            await refresh('network_node', 41);
            apply();
            await t.pumpAndSettle();
            expect(find.textContaining('Замена 2'), findsOneWidget);
            expect(find.widgetWithText(FilledButton, 'Сохранить'), findsNothing);
          } else if (scenario == 'rights') {
            rights.change(_read);
            await t.pumpAndSettle();
            expect(find.text('Редактировать задвижку'), findsNothing);
            expect(find.text('Сохранить'), findsNothing);
          } else if (scenario == 'detach') {
            dir.currentSegments = const [];
            await refresh('pipe_segment', 42);
            expect(scope.read(mapDataProvider).pipeSegments, isEmpty);
            expect(old, findsNothing);
            apply();
            await t.pumpAndSettle();
            expect(find.textContaining('Ветка изменилась'), findsOneWidget);
          } else {
            await t.tap(find.text('Отмена'));
            await t.pumpAndSettle();
            expect(find.text('Редактировать задвижку'), findsNothing);
          }
        }
        expect(name.text, 'Черновик узла');
        expect(t.takeException(), isNull);
      });
    }
  }
  for (final pipe in [false, true]) {
    testWidgets('Карточка линии закрывается при отзыве доступа, участок=$pipe', (tester) async {
      const access = {..._read, PermissionKey.savedLocationRead, PermissionKey.heatingNetworkRead};
      final rights = ActionRights(access);
      await _open(tester, rights);
      final scope = ProviderScope.containerOf(tester.element(find.byType(MapScreen)), listen: false);
      if (pipe) (scope.read(mapDataProvider.notifier) as _Map).showPipe();
      final sheet = tester.widget<DraggableScrollableSheet>(find.byKey(const ValueKey('map_objects_sheet')));
      sheet.controller!.jumpTo(sheet.maxChildSize);
      await tester.pumpAndSettle();
      await tester.tap(find.text(_address));
      await tester.pumpAndSettle();
      sheet.controller!.jumpTo(sheet.minChildSize);
      await tester.pumpAndSettle();
      final map = MapController.of(tester.element(find.byType(Boiler3DBuildingLayer)));
      map.move(const LatLng(42.985, 47.505), 17);
      await tester.pumpAndSettle();
      final target = pipe ? const LatLng(42.986, 47.504) : const LatLng(42.9855, 47.506);
      final point = map.camera.latLngToScreenPoint(target);
      await tester.tapAt(tester.getTopLeft(find.byType(FlutterMap)) + Offset(point.x, point.y));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      final card = find.byType(pipe ? PipeSegmentMiniCard : SchematicLineMiniCard);
      expect(card, findsOneWidget);
      final open = pipe ? tester.widget<PipeSegmentMiniCard>(card).onOpenFullCard : null;
      if (!pipe) {
        (scope.read(mapDataProvider.notifier) as _Map).renameHouse();
        await tester.pumpAndSettle();
        expect(tester.widget<SchematicLineMiniCard>(card).hit.location.name, 'Учебная, 9');
      }
      rights.change(pipe ? {..._read, PermissionKey.savedLocationRead} : _read);
      open?.call();
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      expect(find.byType(PipeSegmentSheet), findsNothing);
      rights.change(access);
      await tester.pumpAndSettle();
      expect(card, findsNothing);
    });
  }

  for (final broadAccess in [true, false]) {
    testWidgets('Сводка и страница одной котельной при задержке WS, все объекты=$broadAccess', (tester) async {
      final directory = _Directory();
      addTearDown(directory.updates.close);
      addTearDown(directory.boilers.close);
      addTearDown(directory.points.close);
      final rights = ActionRights({
        ..._read, PermissionKey.savedLocationRead,
        if (broadAccess) PermissionKey.scopeAllObjects,
      });
      await _open(tester, rights, wide: !broadAccess, repo: directory);
      final scope = ProviderScope.containerOf(tester.element(find.byType(MapScreen)), listen: false);
      final bus = scope.read(realtimeEventBusProvider);
      final sheet = tester.widget<DraggableScrollableSheet>(find.byKey(const ValueKey('map_objects_sheet')));
      sheet.controller!.jumpTo(sheet.maxChildSize);
      await tester.pumpAndSettle();
      await tester.tap(find.text(_address));
      await tester.pumpAndSettle();
      expect(find.text('Карточек: 0'), findsOneWidget);
      for (final present in [true, false]) {
        final delay = directory.delayPage = Completer<void>();
        directory.serverName = present ? _house.name : null;
        bus.publishForRemoteReaders(RealtimeDomainEvent(
          entityType: 'saved_location',
          action: RealtimeAction.reload,
          rawAction: 'reload',
          changes: const {'point_reload': true},
          affectedIds: [_house.id],
          receivedAt: DateTime.now(),
        ));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(Duration.zero);
        await tester.pump(const Duration(milliseconds: 500));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 40));
        }
        final count = present ? 1 : 0;
        // The global summary is already authoritative for other consumers.
        // The open page, by contrast, has not yet received its rows.
        expect(directory.cached.countForBoiler(42), count);
        expect(find.text('Карточек: $count'), findsNothing);
        expect(find.text('Карточек: …'), findsOneWidget);
        final title = find.byKey(const ValueKey('map_boiler_houses_filter_banner'));
        expect(find.descendant(of: title, matching: find.textContaining('(…)')), findsOneWidget);
        final row = find.textContaining(_house.name, findRichText: true);
        expect(row, !present && broadAccess ? findsOneWidget : findsNothing);
        expect(row.hitTestable(), findsNothing);
        delay.complete();
        await tester.pumpAndSettle();
        expect(find.text('Карточек: $count'), findsOneWidget);
        expect(row, present ? findsOneWidget : findsNothing);
      }
      expect(directory.pageRequests, 3);
      expect(directory.countRequests, 2);
    });
  }

  testWidgets('Карта не сбрасывает строки при точечной правке, удалении и отзыве прав', (tester) async {
    final directory = _Directory()
      ..cached = const LocationDirectory(6001, {42: 1})
      ..serverName = _house.name;
    addTearDown(directory.updates.close);
    addTearDown(directory.boilers.close);
    addTearDown(directory.points.close);
    final rights = ActionRights({..._read, PermissionKey.savedLocationRead, PermissionKey.scopeAllObjects});
    await _open(tester, rights, wide: false, repo: directory);
    final scope = ProviderScope.containerOf(tester.element(find.byType(MapScreen)), listen: false);
    final bus = scope.read(realtimeEventBusProvider);
    final sheet = tester.widget<DraggableScrollableSheet>(find.byKey(const ValueKey('map_objects_sheet')));
    sheet.controller!.jumpTo(sheet.maxChildSize);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_address));
    await tester.pumpAndSettle();
    Finder row(String name) => find.textContaining(name, findRichText: true);
    Future<void> point(String? name, {bool delete = false}) async {
      directory.serverName = name;
      bus.publishForRemoteReaders(RealtimeDomainEvent(
        entityType: 'saved_location',
        action: delete ? RealtimeAction.delete : RealtimeAction.reload,
        rawAction: delete ? 'delete' : 'reload',
        changes: const {'point_reload': true},
        affectedIds: [_house.id],
        receivedAt: DateTime.now(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(Duration.zero);
    }
    const next = 'Новая улица, 8';
    expect(row(_house.name), findsOneWidget);
    expect(directory.pageRequests, 1);
    final updating = directory.delayPage = Completer<void>();
    await point(next);
    await tester.pump(const Duration(milliseconds: 1300));
    expect(directory.pageRequests, 2);
    expect(row(_house.name), findsOneWidget);
    expect(row(_house.name).hitTestable(), findsNothing);
    expect(find.descendant(of: find.byType(PagedHouseList), matching: find.byType(CircularProgressIndicator)), findsNothing);
    updating.complete();
    await tester.pumpAndSettle();
    expect(row(_house.name), findsNothing);
    expect(row(next), findsOneWidget);
    expect(directory.pageRequests, 2);

    final removing = directory.delayPage = Completer<void>();
    await point(null);
    await tester.pump(const Duration(milliseconds: 150));
    removing.complete();
    await tester.pumpAndSettle();
    expect(row(next), findsNothing);
    expect(find.text('Дома не найдены'), findsOneWidget);
    expect(directory.pageRequests, 3);

    directory.delayPage = null;
    await point(_house.name);
    await tester.pumpAndSettle();
    expect(row(_house.name), findsOneWidget);
    final delayed = directory.delayPage = Completer<void>();
    await point(null, delete: true);
    expect(row(_house.name), findsNothing);
    delayed.complete();
    await tester.pumpAndSettle();
    directory.delayPage = null;
    await point(_house.name);
    await tester.pumpAndSettle();
    final pending = directory.delayPage = Completer<void>();
    await point(next);
    expect(row(_house.name), findsOneWidget);
    rights.change(_read);
    await tester.pumpAndSettle();
    expect(row(_house.name), findsNothing);
    pending.complete();
    await tester.pumpAndSettle();
    expect(row(next), findsNothing);
  });

  testWidgets('Первый дом виден на слое карты по полной странице до записи точки в Drift', (tester) async {
    final directory = _Directory();
    addTearDown(directory.updates.close);
    addTearDown(directory.boilers.close);
    addTearDown(directory.points.close);
    final rights = ActionRights({..._read, PermissionKey.savedLocationRead});
    await _open(tester, rights, wide: false, repo: directory);
    final scope = ProviderScope.containerOf(tester.element(find.byType(MapScreen)), listen: false);
    final bus = scope.read(realtimeEventBusProvider);
    final sheet = tester.widget<DraggableScrollableSheet>(find.byKey(const ValueKey('map_objects_sheet')));
    sheet.controller!.jumpTo(sheet.maxChildSize);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_address));
    await tester.pumpAndSettle();
    final layer = find.byType(Boiler3DBuildingLayer);
    List<SavedLocationResponse> markers() => tester.widget<Boiler3DBuildingLayer>(layer).houses;
    expect(markers(), isEmpty);
    Future<void> point(String? name) async {
      directory.serverName = name;
      bus.publishForRemoteReaders(RealtimeDomainEvent(
        entityType: 'saved_location',
        action: RealtimeAction.reload,
        rawAction: 'reload',
        changes: const {'point_reload': true},
        affectedIds: [_house.id],
        receivedAt: DateTime.now(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
    }
    await point(_house.name);
    expect(find.textContaining(_house.name, findRichText: true), findsOneWidget);
    expect(find.text('Карточек: 1'), findsOneWidget);
    expect(scope.read(mapDataProvider).locations, isEmpty);
    expect(markers().map((h) => h.id), [_house.id]);
    final controller = MapController.of(tester.element(layer));
    controller.move(LatLng(_house.latitude, _house.longitude), 18);
    await tester.pumpAndSettle();
    int? hit() {
      final geometry = computeHouse3DScreenGeometry(location: _house, camera: controller.camera);
      return tester.state<Boiler3DBuildingLayerState>(layer).hitTestBuilding(geometry.roofCenter)?.house?.id;
    }
    expect(hit(), _house.id);
    await tester.pump(const Duration(seconds: 31));
    expect(markers().single.name, _house.name);

    directory.points.add([_house]);
    await tester.pumpAndSettle();
    expect(markers().map((h) => h.id), [_house.id]);
    expect(scope.read(boilerMarkerPageProvider(42)), isNull);
    await point(null);
    expect(find.text('Карточек: 0'), findsOneWidget);
    expect(markers(), isEmpty);
    expect(scope.read(mapDataProvider).locations.single.id, _house.id);
    expect(hit(), isNull);
    directory.points.add([]);
    await tester.pumpAndSettle();
    expect(markers(), isEmpty);

    final delayed = directory.delayPage = Completer<void>();
    await point('Запоздавшая, 8');
    directory.delayPage = null;
    await point('Обновлённая, 8');
    expect(markers().single.name, 'Обновлённая, 8');
    delayed.complete();
    await tester.pumpAndSettle();
    expect(markers().single.name, 'Обновлённая, 8');

    directory.offline = true;
    scope.invalidate(isOfflineProvider);
    await tester.pumpAndSettle();
    expect(markers(), isEmpty);
    directory.offline = false;
    scope.invalidate(isOfflineProvider);
    await tester.pumpAndSettle();
    expect(markers().single.name, 'Обновлённая, 8');
    rights.change(_read);
    await tester.pumpAndSettle();
    expect(markers(), isEmpty);
  });

  testWidgets('Котельная 0 → 1 → 0 не ждёт сводку и не откатывается после позднего ответа', (tester) async {
    final directory = _Directory();
    addTearDown(directory.updates.close);
    addTearDown(directory.boilers.close);
    addTearDown(directory.points.close);
    await _open(tester, ActionRights({..._read, PermissionKey.savedLocationRead}), wide: false, repo: directory);
    final scope = ProviderScope.containerOf(tester.element(find.byType(MapScreen)), listen: false);
    final bus = scope.read(realtimeEventBusProvider);
    final sheet = tester.widget<DraggableScrollableSheet>(find.byKey(const ValueKey('map_objects_sheet')));
    sheet.controller!.jumpTo(sheet.maxChildSize);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_address));
    await tester.pumpAndSettle();
    expect(find.text('Карточек: 0'), findsOneWidget);

    Future<void> point(bool present) async {
      directory.serverName = present ? _house.name : null;
      directory.points.add([if (present) _house]);
      bus.publishForRemoteReaders(RealtimeDomainEvent(
        entityType: 'saved_location',
        action: RealtimeAction.reload,
        rawAction: 'reload',
        changes: const {'point_reload': true},
        affectedIds: [_house.id],
        receivedAt: DateTime.now(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.textContaining(_house.name, findRichText: true), present ? findsOneWidget : findsNothing);
      expect(find.text('Карточек: ${present ? 1 : 0}'), findsOneWidget);
    }

    final created = directory.delayCount = Completer<void>();
    await point(true);
    expect(directory.countRequests, 1);
    // В Drift завершается начатая до создания дома загрузка справочника.
    directory.updates.add(const LocationDirectory(6000, {31: 6}));
    await tester.pumpAndSettle();
    expect(find.text('Карточек: 1'), findsOneWidget);
    expect(scope.read(mapDataProvider).directory?.countForBoiler(31), 6);
    final removed = directory.delayCount = Completer<void>();
    await point(false);
    expect(directory.countRequests, 2);
    created.complete();
    directory.updates.add(const LocationDirectory(6001, {42: 1}));
    await tester.pumpAndSettle();
    expect(find.text('Карточек: 0'), findsOneWidget);
    await tester.tap(find.byTooltip('К списку котельных'));
    await tester.pumpAndSettle();
    expect(find.text('Карточек: 0'), findsOneWidget);
    removed.complete();
    await tester.pumpAndSettle();
    expect(find.text('Карточек: 0'), findsOneWidget);
  });

  testWidgets('Итог котельной не меняют фильтры, кэш, неполная или опоздавшая страница', (tester) async {
    final directory = _Directory()
      ..cached = const LocationDirectory(6000, {42: 7})
      ..serverName = _house.name;
    addTearDown(directory.updates.close);
    addTearDown(directory.boilers.close);
    addTearDown(directory.points.close);
    final rights = ActionRights({..._read, PermissionKey.savedLocationRead});
    await _open(tester, rights, wide: false, repo: directory);
    final scope = ProviderScope.containerOf(tester.element(find.byType(MapScreen)), listen: false);
    final service = scope.read(locationServiceProvider);
    Future<List<SavedLocationResponse>> page({int skip = 0, String query = '', int limit = 100}) =>
        service.mapHousePage(boilerHouseId: 42, query: query, skip: skip, afterId: skip, limit: limit);
    int? count() => scope.read(mapDataProvider).directory?.countForBoiler(42);
    Future<void> readPage(Future<List<SavedLocationResponse>> pending) async {
      await tester.pump(Duration.zero);
      await tester.pumpAndSettle();
      await pending;
    }
    await readPage(page(query: 'Учебная'));
    await readPage(page(skip: 100));
    await readPage(page(limit: 1));
    directory.cachedPage = true;
    await readPage(page());
    expect(count(), 7);

    directory.cachedPage = false;
    final delayed = directory.delayPage = Completer<void>();
    final previous = page();
    await tester.pump(Duration.zero);
    await tester.pumpAndSettle();
    directory.delayPage = null;
    directory.serverName = null;
    await readPage(page());
    expect(count(), 0);
    delayed.complete();
    await readPage(previous);
    expect(await previous, hasLength(1));
    expect(count(), 0);

    directory.offline = true;
    scope.invalidate(isOfflineProvider);
    await tester.pumpAndSettle();
    expect(count(), 7);
    directory.offline = false;
    scope.invalidate(isOfflineProvider);
    await tester.pumpAndSettle();
    await readPage(page());
    expect(count(), 0);
    service.invalidateAllLocationsCache();
    await tester.pumpAndSettle();
    expect(count(), 7);

    directory.serverName = _house.name;
    final blocked = directory.delayPage = Completer<void>();
    final previousAccess = page();
    await tester.pump(Duration.zero);
    await tester.pumpAndSettle();
    rights.change(_read);
    await tester.pumpAndSettle();
    expect(count(), isNull);
    rights.change({..._read, PermissionKey.savedLocationRead});
    await tester.pumpAndSettle();
    blocked.complete();
    await readPage(previousAccess);
    expect(count(), 7);
  });

  for (final early in [true, false]) {
    final mode = early ? 'пока обновляется локальная карта' : 'при смене версии во время запроса';
    testWidgets('Счётчик последнего дома котельной $mode', (tester) async {
      final directory = _Directory();
      addTearDown(directory.updates.close);
      addTearDown(directory.boilers.close);
      addTearDown(directory.points.close);
      final rights = ActionRights({..._read, PermissionKey.savedLocationRead});
      await _open(tester, rights, wide: false, repo: directory);
      final scope = ProviderScope.containerOf(tester.element(find.byType(MapScreen)), listen: false);
      final bus = scope.read(realtimeEventBusProvider);
      final sheet = tester.widget<DraggableScrollableSheet>(find.byKey(const ValueKey('map_objects_sheet')));
      sheet.controller!.jumpTo(sheet.maxChildSize);
      await tester.pumpAndSettle();
      expect(find.text('Карточек: 0'), findsOneWidget);
      await tester.tap(find.text(_address));
      await tester.pumpAndSettle();

      RealtimeDomainEvent point() => RealtimeDomainEvent(
        entityType: 'saved_location',
        action: RealtimeAction.reload,
        rawAction: 'reload',
        changes: const {'point_reload': true},
        affectedIds: [_house.id],
        receivedAt: DateTime.now(),
      );
      directory.serverName = _house.name;
      directory.points.add([_house]);
      for (var i = 0; i < 12; i++) {
        bus.publish(point());
      }
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining(_house.name, findRichText: true), findsOneWidget);
      expect(find.text('Карточек: 1'), findsOneWidget);
      expect(directory.countRequests, 1);
      directory.serverName = 'Учебная, 8А';
      bus.publish(point());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.textContaining('Учебная, 8А', findRichText: true), findsOneWidget);
      directory.boilers.add([directory.boiler('Новая котельная')]);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Новая котельная'), findsWidgets);
      final requests = directory.countRequests;
      expect(requests, 2);
      directory.serverName = null;
      directory.supersedeOnce = !early;
      final deleted = point();
      if (early) {
        bus.publishForRemoteReaders(deleted);
      } else {
        bus.publish(deleted);
      }
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.textContaining('Учебная, 8А', findRichText: true), findsNothing);
      expect(find.text('Карточек: 1'), findsNothing);
      expect(find.text('Карточек: 0'), findsOneWidget);
      await tester.tap(find.byTooltip('К списку котельных'));
      await tester.pumpAndSettle();
      expect(find.text('Карточек: 0'), findsOneWidget);
      final map = scope.read(mapDataProvider);
      expect(map.locations.single.id, _house.id);
      expect(BoilerHouseMetrics.fromMapData(map.boilerHouses.single, map).housesCount, 0);
      directory.points.add([]);
      if (early) bus.publish(deleted, includeRemoteReaders: false);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Карточек: 0'), findsOneWidget);
      expect(directory.countRequests - requests, early ? 1 : 2);
      directory.boilers.add([directory.boiler('К6')]);
      await tester.pumpAndSettle();
      expect(find.text('К6'), findsOneWidget);
      directory.boilers.add([]);
      await tester.pumpAndSettle();
      expect(find.text('К6'), findsNothing);
      expect(find.text('Список котельных пока пуст'), findsOneWidget);
    });
  }

  testWidgets('Котельная на широкой карте. Читатель не видит правку и удаление', (tester) async {
    await _open(tester, ActionRights(_read));
    await _menu(tester);
    expect(find.text('Редактировать'), findsNothing);
    expect(find.text('Удалить'), findsNothing);
  });

  testWidgets('Свайп котельной на iPhone учитывает изменение прав', (tester) async {
    final rights = ActionRights({..._read, PermissionKey.incidentRead});
    await _open(tester, rights, wide: false);
    await tester.drag(find.text(_address), const Offset(-210, 0));
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('bh_42'));
    expect(find.descendant(of: row, matching: find.text('Инциденты')), findsOneWidget);
    expect(find.text('Удалить'), findsNothing);
    expect(find.text('Редакт.'), findsNothing);
    rights.change(_read);
    await tester.pumpAndSettle();
    expect(row, findsNothing);
    for (final (grants, action, forbidden) in [
      (_edit, 'Редакт.', 'Удалить'),
      (_delete, 'Удалить', 'Редакт.'),
    ]) {
      rights.change(grants);
      await tester.pumpAndSettle();
      await tester.drag(find.text(_address), const Offset(-210, 0));
      await tester.pumpAndSettle();
      expect(find.text(action), findsOneWidget);
      expect(find.text(forbidden), findsNothing);
      rights.change(_read);
      await tester.pumpAndSettle();
      expect(row, findsNothing);
    }
  });

  for (final action in ['Редактировать', 'Удалить']) {
    testWidgets('Открытое меню котельной. «$action» блокируется при отзыве права', (tester) async {
      final rights = ActionRights(_all);
      await _open(tester, rights);
      await _menu(tester);
      expect(find.text(action), findsOneWidget);
      rights.change(action == 'Удалить' ? _edit : _delete);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(find.byType(BoilerHouseFormDialog), findsNothing);
      expect(find.text('Удалить котельную?'), findsNothing);
      await _menu(tester);
      expect(find.text(action), findsNothing);
      expect(find.text(action == 'Удалить' ? 'Редактировать' : 'Удалить'), findsOneWidget);
    });
  }

  testWidgets('Подтверждение удаления котельной требует действующего права', (tester) async {
    final rights = ActionRights(_delete);
    final boilers = await _open(tester, rights);
    for (final revoke in [true, false]) {
      rights.change(_delete);
      await tester.pumpAndSettle();
      await _menu(tester);
      await tester.tap(find.text('Удалить'));
      await tester.pumpAndSettle();
      expect(find.text('Удалить котельную?'), findsOneWidget);
      if (revoke) rights.change(_read);
      await tester.tap(find.text('Удалить').last);
      await tester.pumpAndSettle();
      expect(boilers.deleted, revoke ? isEmpty : [42]);
    }
  });

  testWidgets('Котельная 1012. Сверяем создание по UUID, а не по похожему адресу', (tester) async {
    final checks = <RequestOptions>[];
    final api = await _open(
      tester, ActionRights(_all),
      onReceipt: (request) async {
        checks.add(request);
        return 'confirmed';
      },
    );
    final result = showDialog<BoilerHouseResponse>(
      context: tester.element(find.byType(MapScreen)),
      builder: (_) => const BoilerHouseFormDialog(position: LatLng(42.985, 47.505)),
    );
    await tester.pumpAndSettle();
    final form = find.byType(BoilerHouseFormDialog);
    final field = find.descendant(of: form, matching: find.byType(EditableText)).first;
    await tester.enterText(field, 'Учебная 93417 а');
    await tester.pump();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(checks.single.headers['X-Command-Endpoint'], 'POST /api/v1/boiler-houses/');
    expect(api.createdIds.single, isNotNull);
    expect(form, findsOneWidget);
    await tester.tap(find.descendant(of: form, matching: find.byTooltip('Закрыть')));
    await tester.pumpAndSettle();
    expect(find.text('Закрыть проверку?'), findsOneWidget);
    await tester.tap(find.text('Остаться'));
    await tester.pumpAndSettle();
    api.includeCreated = true;
    await tester.tap(find.text('Проверить'));
    await tester.pumpAndSettle();
    expect(form, findsNothing);
    expect((await result)?.id, 29);
    expect(api.createdIds, hasLength(1));
    expect(checks, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  test('Котельная 1012. Правка без выбора УК не должна отвязывать её', () {
    final body = BoilerHouseUpdate(address: 'Учебная 93417 а', totalBoilersCount: 3).toJson();
    expect(body.containsKey('management_company_id'), isFalse);
    expect(BoilerHouseUpdate(managementCompanyId: '4').toJson()['management_company_id'], '4');
  });

  for (final scenario in ['confirmed', 'processing', 'rejected', 'revoked', 'changed']) {
    testWidgets('Котельная 1012. Потеря ответа при сохранении, $scenario', (tester) async {
      final rights = ActionRights(_edit);
      final repo = _Repository();
      final checks = <RequestOptions>[];
      var writes = 0;
      var status = scenario;
      final delayed = Completer<void>();
      final service = await _open(
        tester,
        rights,
        repo: repo,
        canEditOffline: true,
        onReceipt: (request) async {
          checks.add(request);
          if (scenario == 'revoked' || scenario == 'changed') await delayed.future;
          return status;
        },
      );
      service.beforeWrite = () async {
        writes++;
        throw DioException.connectionError(
          requestOptions: RequestOptions(
            method: 'PUT',
            baseUrl: 'https://test.invalid/api/v1',
            path: '/boiler-houses/42',
            headers: {'Idempotency-Key': 'test-command-93417'},
            extra: {'ws_command_sent': true},
          ),
          reason: '1012',
        );
      };
      await _menu(tester);
      await tester.tap(find.text('Редактировать'));
      await tester.pumpAndSettle();
      final field = find.byWidgetPredicate((w) => w is EditableText && w.controller.text == _address);
      await tester.enterText(field, 'Учебная 93417 а');
      await tester.pump();
      await tester.tap(find.text('Сохранить'));
      await tester.pump();
      if (scenario == 'revoked' || scenario == 'changed') {
        await tester.pump(const Duration(milliseconds: 100));
        if (scenario == 'revoked') {
          rights.change(_read);
        } else {
          await tester.enterText(find.byWidgetPredicate((w) => w is EditableText &&
              w.controller.text == 'Учебная 93417 а'), 'Новый ввод');
        }
        status = 'confirmed';
        delayed.complete();
      }
      await tester.pumpAndSettle();
      expect(checks, isNotEmpty);
      expect(checks.first.method, 'GET');
      expect(checks.first.headers['X-Command-Key'], 'test-command-93417');
      expect(checks.first.headers['X-Command-Endpoint'], 'PUT /api/v1/boiler-houses/42');
      if (scenario == 'processing') {
        expect(find.text('Проверить'), findsOneWidget);
        status = 'confirmed';
        await tester.tap(find.text('Проверить'));
        await tester.pumpAndSettle();
      }
      if (scenario == 'revoked' || scenario == 'rejected' || scenario == 'changed') {
        expect(find.byType(BoilerHouseFormDialog), findsOneWidget);
        expect(find.text('Котельная успешно обновлена'), findsNothing);
        if (scenario == 'changed') expect(find.text('Новый ввод'), findsOneWidget);
        if (scenario == 'revoked') expect(service.reads, 0);
      } else {
        expect(find.byType(BoilerHouseFormDialog), findsNothing);
        expect(service.reads, 1);
      }
      expect(repo.queued, isNull);
      expect(writes, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Редактор с правом изменения может открыть форму котельной', (tester) async {
    await _open(tester, ActionRights(_edit));
    await _menu(tester);
    await tester.tap(find.text('Редактировать'));
    await tester.pumpAndSettle();
    expect(find.byType(BoilerHouseFormDialog), findsOneWidget);
  });

  for (final scenario in [
    'отзыв',
    'офлайн',
    'отзыв при сбое',
    'новая сессия при сбое',
    '403',
    'удаление 403',
  ]) {
    testWidgets('Доступ котельной. $scenario', (tester) async {
      final rights = ActionRights(_all);
      final repo = _Repository();
      var session = 1;
      final service = await _open(
        tester,
        rights,
        repo: repo,
        session: () => session,
        canEditOffline: true,
        offline: scenario == 'офлайн',
      );
      final scope = ProviderScope.containerOf(tester.element(find.byType(MapScreen)), listen: false);
      final deleting = scenario == 'удаление 403';
      final forbidden = scenario.endsWith('403');
      final interrupted = scenario.endsWith('при сбое');
      final signal = Completer<void>();
      final req = RequestOptions(path: '/boiler-houses/42');
      var calls = 0;
      service.beforeWrite = () async {
        calls++;
        if (forbidden) {
          throw DioException.badResponse(
            statusCode: 403,
            requestOptions: req,
            response: Response(requestOptions: req, statusCode: 403, data: {'detail': 'permission_denied'}),
          );
        }
        if (interrupted) {
          await signal.future;
          throw DioException.connectionError(requestOptions: req, reason: 'connection refused');
        }
      };
      await _menu(tester);
      await tester.tap(find.text(deleting ? 'Удалить' : 'Редактировать'));
      await tester.pumpAndSettle();
      if (!deleting) expect(find.byType(BoilerHouseFormDialog), findsOneWidget);
      if (!interrupted && !forbidden) rights.change(_read);
      await tester.tap(find.text(deleting ? 'Удалить' : 'Сохранить').last);
      await tester.pump();
      if (interrupted) {
        expect(calls, 1);
        if (scenario.startsWith('новая')) {
          session++;
          scope.invalidate(tenantSessionProvider);
        } else {
          rights.change(_read);
        }
        signal.complete();
      }
      await tester.pumpAndSettle();
      expect(calls, interrupted || forbidden ? 1 : 0);
      expect(repo.queued, isNull);
      expect(service.saved, isNull);
      expect(service.deleted, isEmpty);
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.text(ErrorMessageMapper.authOrForbidden), findsOneWidget);
      if (!deleting) expect(find.byType(BoilerHouseFormDialog), findsOneWidget);
    });
  }

  for (final queued in [true, false]) {
    final mode = queued ? 'очередь' : 'подтверждение сервера';
    testWidgets('Карта → котельная → карточка дома → правка онлайн. Только $mode', (tester) async {
      final repo = _Repository();
      final locations = _Locations();
      final rights = ActionRights({
        ..._read,
        PermissionKey.savedLocationRead,
        PermissionKey.savedLocationUpdate,
      });
      await _open(tester, rights, repo: repo, locations: locations, canEditOffline: queued);
      await tester.tap(find.text(_address));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(_house.name, findRichText: true).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Действия').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'Редактировать дом'));
      await tester.pumpAndSettle();
      expect(find.byType(HouseFormDialog), findsOneWidget);
      const name = 'Учебная, 8А';
      await _rename(tester, _house.name, name);
      expect(find.byType(HouseFormDialog), findsNothing);
      expect(repo.queued, queued ? name : null);
      expect(locations.saved, queued ? null : name);
      await _onlyMessage(tester, queued ? offlineSavedMessage : 'Дом успешно обновлен');
    });

    testWidgets('Правка котельной с карты. Только $mode', (tester) async {
      final repo = _Repository();
      final boilers = await _open(
        tester,
        ActionRights(_edit),
        repo: repo,
        offline: queued,
        canEditOffline: true,
      );
      await _menu(tester);
      await tester.tap(find.text('Редактировать'));
      await tester.pumpAndSettle();
      const name = 'Обновлённая котельная';
      await _rename(tester, _address, name);
      expect(find.byType(BoilerHouseFormDialog), findsNothing);
      expect(repo.queued, queued ? name : null);
      expect(boilers.saved, queued ? null : name);
      await _onlyMessage(
        tester,
        queued ? 'Сохранено локально. Синхронизация при восстановлении сети.' : 'Котельная успешно обновлена',
      );
    });
  }
}
