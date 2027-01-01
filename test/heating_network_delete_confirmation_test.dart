import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/widgets/heating_network/pipe_segment_sheet.dart';

import 'support/action_rights.dart';

void main() {
  const segment = PipeSegmentModel(
    localUuid: 's',
    name: 'ТК-1 → ТК-2',
    startNodeLocalUuid: 'a',
    endNodeLocalUuid: 'b',
    coordinates: [LatLng(42.98, 47.50), LatLng(42.981, 47.50)],
    calculatedLengthM: 111,
  );

  for (final revoke in [false, true]) {
    testWidgets(
      revoke
          ? 'Отзыв права при подтверждении оставляет участок'
          : 'Отмена сохраняет ввод, подтверждение удаляет один раз',
      (t) async {
        t.view.physicalSize = const Size(390, 870);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final rights = ActionRights({PermissionKey.heatingNetworkWrite});
        var deletes = 0;
        await t.pumpWidget(
          ProviderScope(
            overrides: [permissionStateProvider.overrideWith(() => rights)],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () =>
                        showModalBottomSheet<PipeSegmentSheetResult>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => PipeSegmentSheet(
                            segment: segment,
                            previousTemplate: segment,
                            canWrite: true,
                            onDelete: () => deletes++,
                          ),
                        ),
                    child: const Text('Открыть'),
                  ),
                ),
              ),
            ),
          ),
        );
        Future<void> tap(String text) async {
          final target = find.text(text);
          await t.pumpAndSettle();
          if (target.hitTestable().evaluate().isEmpty) {
            await Scrollable.ensureVisible(t.element(target), alignment: 0.5);
          }
          await t.pumpAndSettle();
          await t.tap(target);
          await t.pumpAndSettle();
        }

        await tap('Открыть');
        final name = find.widgetWithText(TextField, 'ТК-1 → ТК-2');
        await t.enterText(name, 'Черновик');
        FocusManager.instance.primaryFocus?.unfocus();
        await tap('Удалить');
        expect(deletes, 0);
        expect(find.textContaining('Участок «ТК-1 → ТК-2»'), findsOneWidget);
        await tap('Отмена');
        expect(find.text('Черновик'), findsOneWidget);
        expect(deletes, 0);
        await tap('Удалить');
        if (revoke) rights.change({PermissionKey.heatingNetworkRead});
        await tap('Удалить участок');
        expect(deletes, revoke ? 0 : 1);
        expect(
          find.byType(PipeSegmentSheet),
          revoke ? findsOneWidget : findsNothing,
        );
        if (revoke) {
          expect(find.text('Черновик'), findsOneWidget);
          expect(find.textContaining('Нет права удалять'), findsOneWidget);
        }
      },
    );
  }
}
