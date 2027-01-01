import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/network_editor_controller.dart';
import 'package:teploservice_flutter/widgets/heating_network/pipe_segment_sheet.dart';

void main() {
  for (final offline in [false, true]) {
    final mode = offline ? 'без связи' : 'онлайн';
    testWidgets(
      'Теплотрасса · $mode · черновик и очередь различаются до выдачи ID',
      (t) async {
        t.view.physicalSize = const Size(390, 844);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final scope = ProviderContainer(
          overrides: [isOfflineProvider.overrideWithValue(offline)],
        );
        addTearDown(scope.dispose);
        final editor = scope.read(networkEditorProvider.notifier);
        editor.enterEditor();
        editor.addDrawPoint(const LatLng(42.98, 47.5), null, const []);
        final draft = editor.buildFinishedSegmentDraft(
          endNodeType: NetworkNodeType.heatChamber,
          existingNodes: const [],
          fallbackEndPoint: const LatLng(42.981, 47.5),
        )!;
        expect(draft.segment.backendId, isNull);
        expect(draft.segment.syncStatus, 'pending');

        Future<void> open(
          PipeSegmentModel segment, {
          bool isNew = false,
        }) async {
          await t.pumpWidget(
            UncontrolledProviderScope(
              container: scope,
              child: MaterialApp(
                home: Scaffold(
                  body: PipeSegmentSheet(
                    key: ValueKey((isNew, segment.syncStatus)),
                    segment: segment,
                    canWrite: true,
                    isNewSegment: isNew,
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(find.text('Офлайн'), findsNothing);
          expect(t.takeException(), isNull);
        }

        await open(draft.segment, isNew: true);
        expect(find.text('Новый участок теплотрассы'), findsOneWidget);
        expect(find.text('Не сохранён'), findsOneWidget);
        expect(find.text('Ожидает отправки'), findsNothing);
        expect(find.byKey(const Key('pipe_sheet_save_btn')), findsOneWidget);

        // После локального сохранения участок всё ещё может не иметь серверного ID.
        await open(draft.segment);
        expect(find.text('Не сохранён'), findsNothing);
        expect(find.text('Ожидает отправки'), findsOneWidget);

        for (final (status, label) in [
          ('syncing', 'Отправляется'),
          ('conflict', 'Конфликт изменений'),
          ('failed', 'Ошибка отправки'),
        ]) {
          await open(draft.segment.copyWith(syncStatus: status));
          expect(find.text('Ожидает отправки'), findsNothing);
          expect(find.text(label), findsOneWidget);
        }

        await open(draft.segment.copyWith(syncStatus: 'synced'));
        expect(find.text('Ошибка отправки'), findsNothing);
        expect(find.text('Ожидает отправки'), findsNothing);
        expect(find.text('Не сохранён'), findsNothing);
      },
    );
  }
}
