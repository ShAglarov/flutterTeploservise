import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/widgets/heating_network/network_node_sheet.dart';
import 'package:teploservice_flutter/widgets/heating_network/pipe_segment_sheet.dart';

import 'support/action_rights.dart';

void main() {
  const node = NetworkNodeModel(
    localUuid: 'n',
    name: 'ТК-17',
    latitude: 42.98,
    longitude: 47.50,
    nodeType: NetworkNodeType.heatChamber,
  );
  const line = PipeSegmentModel(
    localUuid: 's',
    name: 'Участок 17',
    startNodeLocalUuid: 'n',
    endNodeLocalUuid: 'b',
    calculatedLengthM: 111,
    coordinates: [LatLng(42.98, 47.50), LatLng(42.981, 47.50)],
  );
  const read = {PermissionKey.heatingNetworkRead};
  const write = {...read, PermissionKey.heatingNetworkWrite};
  for (final pipe in [false, true]) {
    for (final scenario in [
      'отзыв права',
      'смена сеанса',
      'отзыв чтения',
      'поверх открыт диалог',
      'ошибка записи',
      'продолжение',
    ]) {
      final next = scenario == 'продолжение';
      testWidgets('${pipe ? "Участок" : "ТК"} · $scenario при сохранении', (
        t,
      ) async {
        t.view.physicalSize = const Size(390, 844);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final rights = ActionRights(write);
        var session = TenantService.sessionGeneration;
        final commit = Completer<void>();
        var attempts = 0;
        var failed = scenario == 'ошибка записи';
        Object? result;
        Future<void> persist(String? name) async {
          expect(name, 'Черновик');
          attempts++;
          if (failed) throw StateError('SQL internal message');
          await commit.future;
        }

        await t.pumpWidget(
          ProviderScope(
            overrides: [
              permissionStateProvider.overrideWith(() => rights),
              tenantSessionProvider.overrideWith((_) => session),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => TextButton(
                    onPressed: () async {
                      result = await showModalBottomSheet<Object>(
                        context: ctx,
                        isScrollControlled: true,
                        builder: (_) => pipe
                            ? PipeSegmentSheet(
                                segment: line,
                                canWrite: true,
                                onSave: (draft) async {
                                  await persist(draft.name);
                                  return draft.copyWith(updatedAt: 'committed');
                                },
                              )
                            : NetworkNodeSheet(
                                node: node,
                                canWrite: true,
                                onSave: (draft) async {
                                  await persist(draft.name);
                                  return draft.copyWith(updatedAt: 'committed');
                                },
                              ),
                      );
                    },
                    child: const Text('Открыть'),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Открыть'));
        await t.pumpAndSettle();
        final form = find.byType(pipe ? PipeSegmentSheet : NetworkNodeSheet);
        final container = ProviderScope.containerOf(
          t.element(form),
          listen: false,
        );
        await t.enterText(
          find.descendant(of: form, matching: find.byType(TextField)).first,
          'Черновик',
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
        final save = find.widgetWithText(OutlinedButton, 'Сохранить');
        final submit = t.widget<OutlinedButton>(save).onPressed!;
        final proceed = t
            .widget<FilledButton>(
              find.widgetWithText(
                FilledButton,
                pipe ? '+ Продолжить с другой трубой' : '+ Продолжить от узла',
              ),
            )
            .onPressed!;

        if (scenario == 'смена сеанса' || scenario == 'отзыв чтения') {
          if (scenario == 'смена сеанса') {
            session++;
            container.invalidate(tenantSessionProvider);
          } else {
            rights.change({PermissionKey.heatingNetworkWrite});
          }
          await t.pumpAndSettle();
          submit();
          proceed();
          await t.pumpAndSettle();
          expect(attempts, 0);
          expect(result, isNull);
          expect(find.text('Черновик'), findsNothing);
          expect(find.text('Карточка теплосети недоступна'), findsOneWidget);
          await t.tap(find.text('Закрыть'));
          await t.pumpAndSettle();
          expect(form, findsNothing);
          return;
        }
        if (scenario == 'отзыв права') {
          rights.change(read);
          submit();
          proceed();
          await t.pumpAndSettle();
          expect(save, findsNothing);
          expect(attempts, 0);
          expect(find.text('Черновик'), findsOneWidget);
          expect(find.textContaining('Нет права изменять'), findsOneWidget);
          expect(result, isNull);
          rights.change(write);
          await t.pumpAndSettle();
        }
        if (failed) {
          await t.tap(save);
          await t.pumpAndSettle();
          expect(attempts, 1);
          expect(result, isNull);
          expect(find.textContaining('Не удалось сохранить'), findsOneWidget);
          expect(find.textContaining('SQL'), findsNothing);
          expect(find.text('Черновик'), findsOneWidget);
          failed = false;
        }

        final initial = attempts;
        if (next) {
          proceed();
          submit();
        } else {
          submit();
          proceed();
        }
        await t.pump();
        expect(attempts, initial + 1);
        expect(result, isNull);
        expect(form, findsOneWidget);
        await t.binding.handlePopRoute();
        await t.pump();
        expect(form, findsOneWidget);
        if (scenario == 'поверх открыт диалог') {
          unawaited(
            showDialog<void>(
              context: t.element(form),
              builder: (_) => const AlertDialog(title: Text('Сообщение')),
            ),
          );
          await t.pump(const Duration(milliseconds: 400));
        }
        commit.complete();
        await t.pumpAndSettle();
        if (scenario == 'поверх открыт диалог') {
          expect(find.text('Сообщение'), findsOneWidget);
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
        }
        expect(form, findsNothing);
        expect(find.text('Открыть'), findsOneWidget);
        if (pipe) {
          final saved = result as PipeSegmentSheetResult;
          expect(saved.savedSegment.updatedAt, 'committed');
          expect(saved.continueFromEnd, next);
        } else {
          final saved = result as NetworkNodeSheetResult;
          expect(saved.savedNode.updatedAt, 'committed');
          expect(saved.continueFromHere, next);
        }
        expect(attempts, initial + 1);
        expect(t.takeException(), isNull);
      });
    }
  }
}
