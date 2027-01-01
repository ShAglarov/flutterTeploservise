import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../providers/network_editor_controller.dart';

/// Only the normal picker and the editor's direct selection tool may route
/// an action by name to the same callback that also handles construction.
bool mapAllowsObjectSelection(NetworkEditorState editor) =>
    !editor.isActive ||
    (editor.tool == NetworkEditorTool.idle &&
        editor.aimMode == AimInputMode.directTap &&
        !editor.isSaving);

/// Web: the map itself must never be a viewport-sized accessible button.
/// Pass real pointer events to FlutterMap and provide explicit centre actions.
class MapEditorPointerLayer extends StatelessWidget {
  const MapEditorPointerLayer({super.key, required this.editor});

  final NetworkEditorState editor;

  static final _positioned = SemanticsAction.values.toSet()
    ..remove(SemanticsAction.tap);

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
            ?.replaceSemanticsActions(_positioned);
        if ((!placing && !mapAllowsObjectSelection(editor)) || onTap == null) {
          return const SizedBox.shrink();
        }

        // Give keyboard and screen-reader users an explicit, focusable action
        // instead of the implicit tap at the centre of the entire viewport.
        return Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: IconButton.filledTonal(
              key: placing
                  ? const ValueKey('editor_pick_map_center')
                  : const ValueKey('map_pick_center'),
              tooltip: placing
                  ? 'Выбрать точку в центре карты'
                  : 'Выбрать объект в центре карты',
              icon: Icon(
                placing
                    ? Icons.add_location_alt_outlined
                    : Icons.center_focus_strong_outlined,
              ),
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
