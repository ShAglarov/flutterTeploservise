import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/equipment_models.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/telemetry_models.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/boiler_digital_twin_provider.dart';
import 'package:teploservice_flutter/providers/cached_tile_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/network_editor_controller.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/equipment_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/telemetry_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/heating_network_geometry.dart';
import 'package:teploservice_flutter/widgets/boiler_house/boiler_3d_map_layer.dart';
import 'package:teploservice_flutter/widgets/boiler_house/boiler_house_mini_card.dart';
import 'package:teploservice_flutter/widgets/house_footprint_dialog.dart';

const _center = LatLng(42.9849, 47.5047);
const _plant = LatLng(42.98499, 47.50489);

Map<String, dynamic> _manual(LatLng center, double height) => {
  kBoilerBuildingPolygonKey: serializeBoilerBuildingPolygon(
    defaultBoilerBuildingFootprint(center, widthM: 26, depthM: 14),
  ),
  kBoilerBuildingHeightMKey: height,
  'building_footprint_source': 'manual',
};

final _house = SavedLocationResponse(
  id: 8,
  name: 'Мира, 8',
  latitude: _center.latitude,
  longitude: _center.longitude,
  createdAt: '2026-01-01',
  additionalData: _manual(_center, 25),
);
final _boiler = BoilerHouseResponse(
  id: 42,
  address: 'Мира, 42',
  latitude: _plant.latitude,
  longitude: _plant.longitude,
  createdAt: '2026-01-01',
  additionalData: _manual(_plant, 11),
);

class _Map extends MapData {
  _Map(this.withNetwork);
  final bool withNetwork;
  void replaceHits({required int? diameter, String name = 'ТК-10'}) {
    state = state.copyWith(
      networkNodes: [
        if (state.networkNodes.isNotEmpty) state.networkNodes.first.copyWith(name: name),
      ],
      pipeSegments: [
        if (diameter != null)
          PipeSegmentModel(
            localUuid: 'supply',
            startNodeLocalUuid: 'chamber',
            endNodeLocalUuid: 'entry',
            name: 'Ввод',
            coordinates: const [_center, _plant],
            calculatedLengthM: 25,
            dnSupplyMm: diameter,
          ),
      ],
    );
  }

  @override
  MapDataState build() => MapDataState(
    locations: [_house],
    boilerHouses: [_boiler],
    networkNodes: [
      if (withNetwork)
        NetworkNodeModel(
          localUuid: 'chamber',
          name: 'ТК-10',
          nodeType: NetworkNodeType.heatChamber,
          latitude: _center.latitude,
          longitude: _center.longitude,
        ),
    ],
  );
}

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: true,
      PermissionKey.boilerHouseRead: true,
      PermissionKey.boilerHouseUpdate: true,
      PermissionKey.heatingNetworkRead: true,
      PermissionKey.heatingNetworkWrite: false,
    },
  );
  void revokeAll() => state = const PermissionSnapshot(isLoaded: true, permissions: {});
  void revoke() => state = const PermissionSnapshot(
    isLoaded: true,
    permissions: {PermissionKey.savedLocationRead: true, PermissionKey.boilerHouseRead: true},
  );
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

class _Repository extends Fake implements SyncRepository {}

class _Socket extends Fake implements RealtimeService {
  @override
  Stream<Map<String, dynamic>> get onBoilerTelemetry => const Stream.empty();
  @override
  Stream<Map<String, dynamic>> get onBoilerTelemetryAlert => const Stream.empty();
}

class _Measurements extends Fake implements TelemetryService {
  @override
  Future<List<TelemetryOverviewModel>> getCachedOverview() async => [];
  @override
  Future<List<TelemetryOverviewModel>> fetchOverview({bool Function()? isCurrent}) async => [
    TelemetryOverviewModel(
      boilerHouseId: 42,
      isOnline: true,
      source: 'iot_push',
      overallStatus: 'normal',
      supplyTempC: 72,
      measuredAt: DateTime.utc(2026),
    ),
  ];
}

class _Footprints extends Fake implements BoilerHouseService {
  int batches = 0;
  Completer<void>? batch;
  final requests = <(LatLng, String?)>[];
  final reply = Completer<BuildingFootprintDetectionResult>();
  @override
  Future<BuildingFootprintDetectionResult> detectBuildingFootprintAt(
    double latitude,
    double longitude, {
    String? addressHint,
    bool Function()? isCurrent,
  }) {
    requests.add((LatLng(latitude, longitude), addressHint));
    return reply.future;
  }

  @override
  Future<Map<(bool, int), BuildingFootprintDetectionResult>> detectBuildingFootprintsBatch(
    List<FootprintRequest> items, {
    bool refreshOsm = false,
  }) async {
    batches++;
    await batch?.future;
    return {};
  }
}

final _layer = find.byType(Boiler3DBuildingLayer);
final _houseCard = find.byKey(const ValueKey('house_mini_card_surface'));
final _auto = find.byKey(const ValueKey('editor_auto_detect_3d_btn'));

class _Network extends Notifier<bool> {
  @override
  bool build() => false;
  void disconnect() => state = true;
}

final _network = NotifierProvider<_Network, bool>(_Network.new);

Future<ProviderContainer> _open(
  WidgetTester tester,
  _Footprints service, {
  bool withNetwork = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1024, 880);
  addTearDown(tester.view.reset);
  final tiles = CachedTileProviderManager.instance.tileProvider as CachedTileProvider;
  final blank = InterceptorsWrapper(
    onRequest: (req, handler) {
      handler.resolve(
        Response<List<int>>(
          requestOptions: req,
          data: TileProvider.transparentImage,
          statusCode: 200,
        ),
      );
    },
  );
  tiles.dio.interceptors.add(blank);
  addTearDown(() => tiles.dio.interceptors.remove(blank));
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (req, handler) {
          handler.resolve(Response(requestOptions: req, data: [], statusCode: 200));
        },
      ),
    );
  addTearDown(dio.close);
  final scope = ProviderContainer(
    overrides: [
      dioProvider.overrideWithValue(dio),
      serverReachabilityProvider.overrideWithBuild((_, _) => ServerReachability.unreachable),
      isOfflineProvider.overrideWith((ref) => ref.watch(_network)),
      boilerHouseServiceProvider.overrideWithValue(service),
      resolvedMapTileSourceProvider.overrideWithValue(
        const MapTileConfig(urlTemplate: 'https://example.invalid/{z}/{x}/{y}.png'),
      ),
      mapDataProvider.overrideWith(() => _Map(withNetwork)),
      appUpdateVersionProvider.overrideWithValue(null),
      unreadCountsProvider.overrideWith(_Unread.new),
      permissionStateProvider.overrideWith(_Permissions.new),
      usersWithPresenceProvider.overrideWith(_Users.new),
      usersMapProvider.overrideWithValue(const AsyncData({})),
      housePhotosProvider.overrideWith((ref, id) => Stream.value(const [])),
      boilerPhotosProvider.overrideWith((ref, id) => Stream.value(const [])),
      boilerHouseEquipmentSummaryProvider.overrideWith(
        (ref, id) async => BoilerHouseEquipmentSummaryModel(boilerHouseId: id),
      ),
      incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
      allIncidentsProvider.overrideWith((ref) => Stream.value(const <IncidentResponse>[])),
      pendingCountsProvider.overrideWith((ref) => Stream.value(const PendingCounts())),
      syncActivityProvider.overrideWith(
        (ref) => Stream.value(const SyncActivity(isSyncing: false)),
      ),
      realtimeServiceProvider.overrideWithValue(_Socket()),
      telemetryServiceProvider.overrideWithValue(_Measurements()),
    ],
  );
  addTearDown(scope.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: scope,
      child: const MaterialApp(home: MapScreen()),
    ),
  );
  await tester.pumpAndSettle();
  MapController.of(tester.element(_layer)).move(_center, 19);
  await tester.pumpAndSettle();
  return scope;
}

Future<void> _tap(WidgetTester tester, Offset point) async {
  await tester.tapAt(tester.getTopLeft(_layer) + point);
  // FlutterMap даёт 250 мс на второе нажатие до подтверждения первого.
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

Future<void> _offline(WidgetTester tester, ProviderContainer scope) async {
  scope.read(_network.notifier).disconnect();
  await tester.pumpAndSettle();
  // При смене источника подложки Dio начинает чтение локальных тайлов
  // после последнего кадра. Обрабатываем очередь до уничтожения карты.
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('Передний дом и открытая часть котельной открывают свои карточки', (tester) async {
    final service = _Footprints();
    await _open(tester, service);
    final camera = MapCamera.of(tester.element(_layer));
    final front = computeHouse3DScreenGeometry(location: _house, camera: camera);
    final back = computeBoiler3DScreenGeometry(boilerHouse: _boiler, camera: camera);
    final overlap = Offset((back.roofCenter.dx + front.roofCenter.dx) / 2, back.roofCenter.dy);
    expect(front.hitTest(overlap) && back.hitTest(overlap), isTrue);
    expect(front.hitTest(back.roofCenter), isFalse);
    await _tap(tester, overlap);
    expect(_houseCard, findsOneWidget);
    expect(tester.widget<Boiler3DBuildingLayer>(_layer).selectedHouseId, _house.id);
    expect(find.byType(BoilerHouseMiniCard), findsNothing);
    await tester.tap(find.byKey(const ValueKey('house_mini_card_close_btn')));
    await tester.pumpAndSettle();
    await _tap(tester, back.roofCenter);
    expect(_houseCard, findsNothing);
    expect(tester.widget<BoilerHouseMiniCard>(find.byType(BoilerHouseMiniCard)).boilerHouse.id, 42);
    expect(service.batches, 0);
    expect(service.requests, isEmpty);
  });

  testWidgets('Точное попадание в котельную важнее допуска соседнего дома', (tester) async {
    await _open(tester, _Footprints());
    final controller = MapController.of(tester.element(_layer));
    controller.move(_center, 13);
    await tester.pumpAndSettle();
    final front = computeHouse3DScreenGeometry(location: _house, camera: controller.camera);
    final back = computeBoiler3DScreenGeometry(boilerHouse: _boiler, camera: controller.camera);
    final point = back.roofCenter + const Offset(2.5, 0);
    expect(front.hitTest(point), isFalse);
    expect((front.roofCenter - point).distance, lessThan(9));
    expect(back.hitTest(point), isTrue);
    await _tap(tester, point);
    expect(find.byType(BoilerHouseMiniCard), findsOneWidget);
    expect(_houseCard, findsNothing);
  });

  testWidgets('При пересечении с сетью карта предлагает дом и узел', (tester) async {
    await _open(tester, _Footprints(), withNetwork: true);
    final camera = MapCamera.of(tester.element(_layer));
    await _tap(tester, computeHouse3DScreenGeometry(location: _house, camera: camera).baseCenter);
    expect(find.text('Выберите объект на карте'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'ТК-10'), findsOneWidget);
    await tester.tap(find.text('Карточка дома'));
    await tester.pumpAndSettle();
    expect(_houseCard, findsOneWidget);
  });

  testWidgets('Открытый выбор на карте · при потере доступа не остаются имена и переходы', (tester) async {
    final scope = await _open(tester, _Footprints(), withNetwork: true);
    final camera = MapCamera.of(tester.element(_layer));
    await _tap(tester, computeHouse3DScreenGeometry(location: _house, camera: camera).baseCenter);
    expect(find.text('Выберите объект на карте'), findsOneWidget);
    (scope.read(permissionStateProvider.notifier) as _Permissions).revokeAll();
    await tester.pumpAndSettle();
    expect(find.text('Карточка дома'), findsNothing);
    expect(find.widgetWithText(ListTile, 'ТК-10'), findsNothing);
    await tester.tap(find.text('Выбранные объекты больше недоступны'));
    await tester.pumpAndSettle();
    expect(_houseCard, findsNothing);
  });

  for (final change in ['диаметр и название', 'удаление', 'отзыв прав']) {
    testWidgets('Открытый выбор на карте · $change', (tester) async {
      final scope = await _open(tester, _Footprints(), withNetwork: true);
      final source = scope.read(mapDataProvider.notifier) as _Map;
      source.replaceHits(diameter: 150);
      await tester.pumpAndSettle();
      final camera = MapCamera.of(tester.element(_layer));
      await _tap(tester, computeHouse3DScreenGeometry(location: _house, camera: camera).baseCenter);
      expect(find.text('Выберите объект на карте'), findsOneWidget);
      expect(find.textContaining('Ду150'), findsOneWidget);
      if (change == 'отзыв прав') {
        (scope.read(permissionStateProvider.notifier) as _Permissions).revoke();
      } else {
        source.replaceHits(diameter: change == 'удаление' ? null : 100, name: 'ТК-11');
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('Ду150'), findsNothing);
      expect(find.widgetWithText(ListTile, 'ТК-10'), findsNothing);
      expect(find.widgetWithText(ListTile, 'ТК-11'), change == 'отзыв прав' ? findsNothing : findsOneWidget);
      if (change == 'диаметр и название') {
        expect(find.textContaining('Ду100'), findsOneWidget);
        await tester.tap(find.textContaining('Ду100'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Ду 100'), findsOneWidget);
      } else {
        expect(find.widgetWithText(ListTile, 'Ввод'), findsNothing);
        await tester.tap(find.text('Карточка дома'));
        await tester.pumpAndSettle();
        expect(_houseCard, findsOneWidget);
      }
    });
  }

  testWidgets('После потери сети на крыше остаётся только офлайн-подпись', (tester) async {
    final scope = await _open(tester, _Footprints());
    await tester.tap(find.text('Двойник'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Живой режим теплосети'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('Живой режим теплосети'))).pop();
    await tester.pumpAndSettle();
    final live = find.semantics.byLabel('Мира, 42\n72,0° · Норма');
    expect(live, findsOne);
    await _offline(tester, scope);
    expect(scope.read(telemetryOverviewProvider)[42]!.supplyTempC, 72);
    expect(find.semantics.byLabel('Мира, 42\nНет связи'), findsOne);
    expect(live, findsNothing);
  });

  for (final action in ['успех', 'без связи', 'отзыв доступа', 'обрыв связи']) {
    testWidgets('Подбор одной точки в редакторе · $action', (tester) async {
      final service = _Footprints();
      final scope = await _open(tester, service);
      final camera = MapCamera.of(tester.element(_layer));
      await _tap(tester, computeHouse3DScreenGeometry(location: _house, camera: camera).roofCenter);
      await tester.tap(find.byKey(const ValueKey('house_mini_card_edit_3d_btn')));
      await tester.pumpAndSettle();
      final before = scope.read(networkEditorProvider).draftBuildingPoints;
      expect(before, isNotEmpty);
      expect(service.requests, isEmpty);
      if (action == 'без связи') {
        await _offline(tester, scope);
      }
      await tester.tap(_auto);
      await tester.pump();
      if (action == 'без связи') {
        expect(service.requests, isEmpty);
        expect(service.batches, 0);
        expect(scope.read(networkEditorProvider).draftBuildingPoints, before);
        return;
      }
      expect(service.requests, [(_center, _house.name)]);
      if (action == 'отзыв доступа') {
        (scope.read(permissionStateProvider.notifier) as _Permissions).revoke();
      }
      if (action == 'обрыв связи') await _offline(tester, scope);
      final detected = defaultBoilerBuildingFootprint(_center, widthM: 12, depthM: 8);
      service.reply.complete(BuildingFootprintDetectionResult(found: true, polygon: detected));
      await tester.pumpAndSettle();
      expect(
        scope.read(networkEditorProvider).draftBuildingPoints,
        action == 'успех' ? detected : before,
      );
      expect(scope.read(mapDataProvider).locations.single.additionalData, _manual(_center, 25));
      expect(service.batches, 0);
    });
  }

  testWidgets('Тестовый диалог останавливается перед второй группой при отзыве прав', (
    tester,
  ) async {
    final service = _Footprints()..batch = Completer<void>();
    final permissions = _Permissions();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          permissionStateProvider.overrideWith(() => permissions),
          isOfflineProvider.overrideWithValue(false),
          boilerHouseServiceProvider.overrideWithValue(service),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: HouseFootprintDialog(
              houses: [
                _house,
                for (var i = 1; i <= 13; i++)
                  SavedLocationResponse(
                    id: 20 + i,
                    name: 'Дом $i',
                    latitude: _center.latitude,
                    longitude: _center.longitude,
                    createdAt: '2026-01-01',
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Подобрать (13)'));
    await tester.pump();
    expect(service.batches, 1);
    permissions.revoke();
    service.batch!.complete();
    await tester.pumpAndSettle();
    expect(service.batches, 1);
    expect(find.textContaining('Нет прав на изменение домов'), findsOneWidget);
  });

  test('Отказ API в доступе завершает подбор одной точки', () async {
    final dio = Dio();
    addTearDown(dio.close);
    final calls = <String>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (req, handler) {
          calls.add('${req.method} ${req.path}');
          handler.reject(
            DioException(
              requestOptions: req,
              type: DioExceptionType.badResponse,
              response: Response(requestOptions: req, statusCode: 403),
            ),
          );
        },
      ),
    );
    final service = BoilerHouseService(dio, _Repository());
    await expectLater(
      service.detectBuildingFootprintAt(_center.latitude, _center.longitude),
      throwsA(isA<DioException>().having((e) => e.response?.statusCode, 'status', 403)),
    );
    expect(calls, ['GET /boiler-houses/building-footprint']);
  });
}
