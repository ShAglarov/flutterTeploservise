import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../providers/network_editor_controller.dart';

/// Keep this layer mounted directly under FlutterMap on Web so leaving the
/// editor restores the original map gestures without remounting the map.
class MapEditorPointerLayer extends StatelessWidget {
  const MapEditorPointerLayer({super.key, required this.editor});

  final NetworkEditorState editor;

  static final _all = SemanticsAction.values.toSet();
  static final _positioned = _all.difference({SemanticsAction.tap});

  bool get _placingPoint =>
      editor.isActive &&
      editor.aimMode == AimInputMode.directTap &&
      ((editor.isDrawingAny3DBuilding && !editor.isBuildingContourClosed) ||
          editor.tool == NetworkEditorTool.drawSegment ||
          editor.tool == NetworkEditorTool.placeChamber ||
          editor.tool == NetworkEditorTool.splitScissors);

  @override
  Widget build(BuildContext context) {
    final placing = _placingPoint;
    final onTap = MapOptions.of(context).onTap;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Flutter Web converts a quick click on a tappable semantics node to
        // an action without coordinates. Filter only flutter_map's own tap.
        // Marker detectors, drag/zoom and the editor controls remain independent.
        context
            .findAncestorStateOfType<RawGestureDetectorState>()
            ?.replaceSemanticsActions(placing ? _positioned : _all);
        if (!placing || onTap == null) return const SizedBox.shrink();

        // Give keyboard and screen-reader users an explicit, focusable action
        // instead of the implicit tap at the centre of the entire viewport.
        return Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: IconButton.filledTonal(
              key: const ValueKey('editor_pick_map_center'),
              tooltip: 'Выбрать точку в центре карты',
              icon: const Icon(Icons.add_location_alt_outlined),
              onPressed: editor.isSaving
                  ? null
                  : () {
                      final camera = MapController.of(context).camera;
                      final center = Offset(
                        camera.nonRotatedSize.x / 2,
                        camera.nonRotatedSize.y / 2,
                      );
                      final box = context.findRenderObject()! as RenderBox;
                      onTap(
                        TapPosition(box.localToGlobal(center), center),
                        camera.center,
                      );
                    },
            ),
          ),
        );
      },
    );
  }
}
