import 'dart:ui' show PointerDeviceKind, SemanticsAction;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/providers/network_editor_controller.dart';
import 'package:teploservice_flutter/widgets/heating_network/map_editor_pointer_layer.dart';

void main() {
  testWidgets(
    'Web drawing keeps pointer positions, marker actions and an explicit centre command',
    (tester) async {
      final taps = <Offset>[];
      var markers = 0;
      const origin = LatLng(42.98, 47.5);
      const mapKey = Key('map');
      const centerKey = Key('editor_pick_map_center');
      const browseKey = Key('map_pick_center');
      const markerKey = Key('marker');
      const drawing = NetworkEditorState(
        isActive: true,
        tool: NetworkEditorTool.drawHouseBuilding,
      );

      Future<void> mode(NetworkEditorState state) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Semantics(
                container: true,
                key: mapKey,
                label: 'Карта',
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: origin,
                    interactionOptions: const InteractionOptions(
                      flags:
                          InteractiveFlag.all & ~InteractiveFlag.doubleTapZoom,
                    ),
                    onTap: (position, point) => taps.add(position.relative!),
                  ),
                  children: [
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: const LatLng(42.981, 47.501),
                          width: 48,
                          height: 48,
                          child: IconButton(
                            key: markerKey,
                            onPressed: () => markers++,
                            icon: const Icon(Icons.house),
                          ),
                        ),
                      ],
                    ),
                    MapEditorPointerLayer(editor: state),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      void checkMapActions() {
        final map = tester.getSemantics(find.byKey(mapKey));
        final size = tester.getSize(find.byKey(mapKey));
        var visited = 0;
        bool check(SemanticsNode node) {
          if (node.rect.width >= size.width &&
              node.rect.height >= size.height) {
            visited++;
            expect(
              node.getSemanticsData().hasAction(SemanticsAction.tap),
              isFalse,
              reason: 'Viewport-sized tap on node ${node.id}',
            );
          }
          node.visitChildren(check);
          return true;
        }

        check(map);
        expect(visited, greaterThan(0));
      }

      bool tappable(Key key) => tester
          .getSemantics(find.byKey(key))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap);
      Future<void> activate(Key key) async {
        final node = tester.getSemantics(find.byKey(key));
        node.owner!.performAction(node.id, SemanticsAction.tap);
        await tester.pumpAndSettle();
      }

      await mode(const NetworkEditorState());
      checkMapActions();
      expect(tappable(mapKey), isFalse);
      await activate(mapKey);
      expect(taps, isEmpty);
      expect(tappable(browseKey), isTrue);
      await activate(browseKey);
      expect(taps, [const Offset(400, 300)]);
      taps.clear();

      await mode(drawing);
      expect(find.byKey(browseKey), findsNothing);
      checkMapActions();
      expect(tappable(mapKey), isFalse);
      await activate(mapKey);
      expect(taps, isEmpty);
      for (final pt in [const Offset(113, 141), const Offset(310, 245)]) {
        await tester.tapAt(pt, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        expect(taps.last, pt);
      }
      expect(taps.length, 2);
      expect(tappable(markerKey), isTrue);
      await activate(markerKey);
      expect(markers, 1);
      expect(taps.length, 2);
      expect(tappable(centerKey), isTrue);
      await activate(centerKey);
      expect(taps.last, const Offset(400, 300));
      Focus.of(
        tester.element(find.byIcon(Icons.add_location_alt_outlined)),
      ).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(taps.length, 4);

      await mode(drawing.copyWith(isSaving: true));
      checkMapActions();
      expect(tappable(centerKey), isFalse);
      await activate(centerKey);
      expect(taps.length, 4);

      await mode(drawing.copyWith(isBuildingContourClosed: true));
      checkMapActions();
      expect(tappable(mapKey), isFalse);
      expect(find.byKey(centerKey), findsNothing);

      await mode(drawing.copyWith(aimMode: AimInputMode.centerCrosshair));
      checkMapActions();
      expect(tappable(mapKey), isFalse);
      expect(find.byKey(centerKey), findsNothing);
      for (final tool in [
        NetworkEditorTool.drawBoilerBuilding,
        NetworkEditorTool.placeChamber,
        NetworkEditorTool.drawSegment,
        NetworkEditorTool.splitScissors,
      ]) {
        await mode(drawing.copyWith(tool: tool));
        checkMapActions();
        expect(tappable(mapKey), isFalse);
      }
      await mode(const NetworkEditorState());
      checkMapActions();
      expect(tappable(mapKey), isFalse);
      expect(find.byKey(centerKey), findsNothing);
      await activate(mapKey);
      expect(taps.length, 4);
      await activate(browseKey);
      expect(taps.length, 5);
      expect(taps.last, const Offset(400, 300));
    },
  );
}
