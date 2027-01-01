import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/models/telemetry_models.dart';
import 'package:teploservice_flutter/utils/heating_network_geometry.dart';
import 'package:teploservice_flutter/widgets/boiler_house/boiler_3d_map_layer.dart';
import 'package:teploservice_flutter/widgets/boiler_house/digital_twin/boiler_digital_twin_canvas.dart';

void main() {
  testWidgets('Видимая подпись над соседним узлом открывает свою котельную', (
    t,
  ) async {
    const center = LatLng(42.955314, 47.509548);
    const neighbor = LatLng(42.958001, 47.514555);
    BoilerHouseResponse make(int id, LatLng at) => BoilerHouseResponse(
      id: id,
      address: 'Котельная $id',
      latitude: at.latitude,
      longitude: at.longitude,
      createdAt: '2026-01-01',
    );
    final plant = make(2, center);
    final other = make(1, neighbor);
    final key = GlobalKey<Boiler3DBuildingLayerState>();
    final map = MapController();
    addTearDown(map.dispose);
    int? chosen;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FlutterMap(
            mapController: map,
            options: MapOptions(
              initialCenter: center,
              initialZoom: 12,
              onTap: (pos, _) => chosen = key.currentState!
                  .hitTestMapObject(pos.relative!, fallbackRadiusPt: 9)
                  ?.boilerHouse
                  ?.id,
            ),
            children: [
              Boiler3DBuildingLayer(
                key: key,
                boilerHouses: [other, plant],
                colorStatuses: const {},
                telemetry: {
                  plant.id: TelemetryOverviewModel(
                    boilerHouseId: plant.id,
                    isOnline: false,
                    source: 'passport',
                    overallStatus: 'offline',
                    measuredAt: DateTime.utc(2026),
                  ),
                },
              ),
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    Rect label() {
      final paints = t.widgetList<CustomPaint>(
        find.descendant(
          of: find.byKey(key),
          matching: find.byType(CustomPaint),
        ),
      );
      return paints
          .expand(
            (widget) =>
                widget.painter?.semanticsBuilder?.call(
                  t.getSize(find.byKey(key)),
                ) ??
                <CustomPainterSemantics>[],
          )
          .singleWhere((s) => s.key == ValueKey(plant.id))
          .rect;
    }

    // Координаты двух учебных точек. В масштабе 12 подпись телеметрии
    // первой попадает в допуск выбора чужого узла и его участка.
    final target = label().center;
    Offset project(LatLng position) {
      final point = map.camera.latLngToScreenPoint(position);
      return Offset(point.x, point.y);
    }

    final hits = hitTestNetworkAtScreenPoint(
      tapScreenPoint: target,
      project: project,
      nodes: [
        NetworkNodeModel(
          localUuid: 'a',
          nodeType: NetworkNodeType.boilerHouse,
          boilerHouseId: other.id,
          latitude: neighbor.latitude,
          longitude: neighbor.longitude,
        ),
      ],
      segments: [
        PipeSegmentModel(
          localUuid: 'pipe',
          startNodeLocalUuid: 'a',
          endNodeLocalUuid: 'b',
          coordinates: const [neighbor, LatLng(42.959, 47.518)],
          calculatedLengthM: 301,
        ),
      ],
    );
    expect(hits.map((hit) => hit.kind), [
      NetworkHitKind.node,
      NetworkHitKind.segment,
    ]);
    expect(
      key.currentState!.hitTestBuilding(target),
      isNull,
      reason: 'Подпись не должна подменять фасад для прокладки трубы',
    );
    expect(
      key.currentState!
          .hitTestMapObject(target, fallbackRadiusPt: 26)
          ?.boilerHouse
          ?.id,
      plant.id,
    );
    await t.tapAt(target);
    await t.pump(const Duration(milliseconds: 330));
    await t.pumpAndSettle();
    expect(chosen, plant.id);
    map.moveAndRotate(center, 16, 30);
    await t.pumpAndSettle();
    expect(
      key.currentState!.hitTestMapObject(label().center)?.boilerHouse?.id,
      plant.id,
    );
    final roof = computeBoiler3DScreenGeometry(
      boilerHouse: plant,
      camera: map.camera,
    ).roofCenter;
    expect(key.currentState!.hitTestMapObject(roof)?.boilerHouse?.id, plant.id);
    map.move(const LatLng(43.1, 47.7), 16);
    await t.pumpAndSettle();
    expect(key.currentState!.hitTestMapObject(target), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Двойник при списании и добавлении котла сохраняет реальные номера',
    (t) async {
      Future<void> show(int? number) async {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: BoilerDigitalTwinCanvas(
                  latest: BoilerTelemetryLatestModel(
                    boilerHouseId: 2,
                    source: 'passport',
                    measuredAt: DateTime.utc(2026),
                    isOnline: false,
                    overallStatus: 'normal',
                    units: [
                      if (number != null)
                        UnitTelemetryModel(
                          nodeKey: 'boiler_$number',
                          kind: 'boiler',
                          badge: '$number',
                          label: 'Котёл №$number',
                          boilerNumber: number,
                          equipmentUnitId: 42 + number,
                        ),
                      const UnitTelemetryModel(
                        nodeKey: 'pump_h1',
                        kind: 'network_pump',
                        badge: 'Н',
                        label: 'Сетевой насос Н-1',
                        state: 'offline',
                      ),
                    ],
                  ),
                  config: const BoilerTelemetryConfigModel(boilerHouseId: 2),
                ),
              ),
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 150));
        expect(t.takeException(), isNull);
      }

      final retired = find.byKey(
        const ValueKey('twin_pin_circle_boiler_1_running'),
      );
      await show(1);
      expect(retired, findsOneWidget);
      await show(null);
      expect(retired, findsNothing);
      expect(find.textContaining('Нажмите на котёл'), findsNothing);
      expect(find.textContaining('Нажмите на оборудование'), findsOneWidget);
      await show(2);
      expect(retired, findsNothing);
      expect(find.textContaining('Нажмите на котёл №2'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('twin_pin_circle_boiler_2_running')),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
