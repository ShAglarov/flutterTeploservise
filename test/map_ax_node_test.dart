import 'dart:ui' show PointerDeviceKind, SemanticsAction;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/providers/network_editor_controller.dart';
import 'package:teploservice_flutter/utils/heating_network_geometry.dart';
import 'package:teploservice_flutter/widgets/heating_network/map_editor_pointer_layer.dart';
import 'package:teploservice_flutter/widgets/heating_network/network_map_layers.dart';

const _mapKey = Key('map');
const _target = Offset(550, 441);
const _centre = Offset(475, 531);

class _MapProbe {
  final MapController controller = MapController();
  final taps = <Offset>[];
  final picks = <List<String>>[];
  final nodes = <NetworkNodeModel>[];
  int? filter = 4;
  bool canRead = true;

  NetworkNodeModel chamber(String name, Offset offset, {int boiler = 4}) {
    final geo = controller.camera.offsetToCrs(offset);
    return NetworkNodeModel(
      nodeType: NetworkNodeType.heatChamber,
      longitude: geo.longitude,
      latitude: geo.latitude,
      name: name,
      localUuid: 'local-$name',
      boilerHouseId: boiler,
    );
  }

  Offset project(LatLng p) {
    final point = controller.camera.latLngToScreenPoint(p);
    return Offset(point.x, point.y);
  }

  void onTap(TapPosition tap, LatLng point) {
    taps.add(tap.relative!);
    final hits = hitTestNetworkAtScreenPoint(
      tapScreenPoint: taps.last,
      project: project,
      nodes: nodes
          .where((n) => filter == null || n.boilerHouseId == filter)
          .toList(),
      segments: const [],
    );
    picks.add([for (final hit in hits) hit.node!.displayName]);
  }

  Future<void> show(
    WidgetTester t, {
    bool web = true,
    NetworkEditorState editor = const NetworkEditorState(),
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Semantics(
            container: true,
            key: _mapKey,
            child: FlutterMap(
              mapController: controller,
              options: MapOptions(
                initialZoom: 16,
                initialCenter: const LatLng(42.98, 47.51),
                onTap: onTap,
              ),
              children: [
                HeatingNetworkNodeLayer(
                  web: web,
                  selectionEnabled: mapAllowsObjectSelection(editor),
                  markers: buildHeatingNetworkNodeMarkers(
                    nodes: nodes,
                    filterBoilerHouseId: filter,
                    currentZoom: 16,
                    brightness: Brightness.light,
                    canActivateOnMap: web
                        ? (node) => isCurrentMapNode(
                            node,
                            liveNodes: nodes,
                            filterBoilerHouseId: filter,
                            canReadNetwork: canRead,
                          )
                        : null,
                  ),
                ),
                if (web) MapEditorPointerLayer(editor: editor),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> start(WidgetTester t) async {
    t.view.physicalSize = const Size(950, 1062);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await show(t);
    nodes.add(chamber('Учебная ТК', _target));
    nodes.add(chamber('Центр', _centre));
    await show(t);
  }

  List<SemanticsNode> actions(WidgetTester t) {
    final result = <SemanticsNode>[];
    bool walk(SemanticsNode n) {
      if (n.getSemanticsData().hasAction(SemanticsAction.tap)) result.add(n);
      n.visitChildren(walk);
      return true;
    }

    walk(t.getSemantics(find.byKey(_mapKey)));
    return result;
  }

  Future<void> tapAt(WidgetTester t, Offset point, {bool touch = false}) async {
    await t.tapAt(
      point,
      kind: touch ? PointerDeviceKind.touch : PointerDeviceKind.mouse,
    );
    // FlutterMap defers single taps while double-tap zoom is possible.
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
  }

  Future<void> activate(WidgetTester t, String name) async {
    final button = actions(
      t,
    ).singleWhere((n) => n.getSemanticsData().label == name);
    button.owner!.performAction(button.id, SemanticsAction.tap);
    await t.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'Web mouse and activation by name land on the same node, not on the centre',
    (t) async {
      final map = _MapProbe();
      await map.start(t);
      final buttons = map.actions(t);
      expect(
        buttons.every((b) => b.rect.width < 100 && b.rect.height < 100),
        isTrue,
      );
      await map.tapAt(t, _target);
      expect(map.taps.single, _target);
      await map.activate(t, 'Учебная ТК');
      expect(map.taps.length, 2);
      for (final tap in map.taps) {
        expect((tap - _target).distance, lessThan(0.01));
      }
      expect(map.picks, [
        ['Учебная ТК'],
        ['Учебная ТК'],
      ]);
      await map.activate(t, 'Центр');
      expect(map.picks.last, ['Центр']);
      await map.tapAt(t, const Offset(150, 160));
      expect(map.taps.last, const Offset(150, 160));
      expect(map.picks.last, isEmpty);
    },
  );
  testWidgets('Overlaps remain candidates after pan, zoom and rotation', (
    t,
  ) async {
    final map = _MapProbe();
    await map.start(t);
    map.nodes.add(map.chamber('Рядом', _target + const Offset(5, 0)));
    await map.show(t);
    await t.dragFrom(
      _target,
      const Offset(-70, 35),
      kind: PointerDeviceKind.mouse,
    );
    await t.pumpAndSettle();
    expect(map.taps, isEmpty);
    final camera = map.controller.camera;
    expect(
      (map.project(map.nodes.first.latLng) - _target).distance,
      greaterThan(10),
    );
    map.controller.moveAndRotate(camera.center, 16.5, 35);
    await t.pumpAndSettle();
    final expected = map.project(map.nodes.first.latLng);
    await map.activate(t, 'Учебная ТК');
    expect((map.taps.single - expected).distance, lessThan(0.01));
    expect(map.picks.single, ['Учебная ТК', 'Рядом']);
    await map.tapAt(t, expected);
    expect(map.picks.last, map.picks.first);
    expect(map.taps.length, 2);
  });
  testWidgets(
    'Cached action cannot bypass rights, filtering, deletion or a changed location',
    (t) async {
      final map = _MapProbe();
      await map.start(t);
      final node = map.nodes.first;
      map.canRead = false;
      await map.activate(t, 'Учебная ТК');
      map.canRead = true;
      map.filter = 5;
      await map.activate(t, 'Учебная ТК');
      map.filter = null;
      for (final replacement in [
        node.copyWith(isDeleted: true),
        node.copyWith(backendId: 100),
        node.copyWith(latitude: 43),
        node.copyWith(boilerHouseId: 7),
      ]) {
        map.nodes[0] = replacement;
        await map.activate(t, 'Учебная ТК');
      }
      map.nodes.removeAt(0);
      await map.activate(t, 'Учебная ТК');
      expect(map.taps, isEmpty);
      map.nodes.addAll([
        node.copyWith(isDeleted: true),
        map.chamber('Другая ТК', _target, boiler: 7),
      ]);
      map.filter = 4;
      await map.show(t);
      final labels = map.actions(t).map((b) => b.getSemanticsData().label);
      expect(labels, isNot(contains('Другая ТК')));
      expect(labels, isNot(contains('Учебная ТК')));
      expect(labels, contains('Центр'));
    },
  );
  testWidgets(
    'Positioning tools and native touch keep the original pointer path',
    (t) async {
      final map = _MapProbe();
      await map.start(t);
      await map.show(
        t,
        editor: const NetworkEditorState(
          isActive: true,
          tool: NetworkEditorTool.placeChamber,
        ),
      );
      expect(
        map.actions(t).map((b) => b.getSemanticsData().label),
        isNot(contains('Учебная ТК')),
      );
      const near = Offset(553, 447);
      await map.tapAt(t, near);
      expect(map.taps.single, near);
      await map.show(
        t,
        editor: const NetworkEditorState(
          isActive: true,
          tool: NetworkEditorTool.idle,
          aimMode: AimInputMode.directTap,
        ),
      );
      await map.activate(t, 'Учебная ТК');
      expect((map.taps.last - _target).distance, lessThan(0.01));
      map.taps.clear();
      await map.show(t, web: false);
      await map.tapAt(t, near, touch: true);
      expect(map.taps, [near]);
    },
  );
}
