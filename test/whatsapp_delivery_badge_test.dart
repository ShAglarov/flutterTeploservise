import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/incident_whatsapp_delivery.dart';
import 'package:teploservice_flutter/widgets/incident_detail/whatsapp_delivery_badge.dart';

void main() {
  for (final onAccent in [false, true]) {
    testWidgets(
      'Смена статуса WhatsApp на узком экране, своя реплика = $onAccent',
      (tester) async {
        tester.view.physicalSize = const Size(320, 320);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        Future<void> render(WhatsappDeliverySummary summary) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: onAccent ? ThemeData.light() : ThemeData.dark(),
              home: Scaffold(
                body: Center(
                  child: MediaQuery(
                    data: const MediaQueryData(
                      textScaler: TextScaler.linear(1.6),
                    ),
                    child: SizedBox(
                      width: 140,
                      child: IntrinsicWidth(
                        child: Wrap(
                          children: [
                            WhatsappDeliveryBadge(
                              summary: summary,
                              onAccent: onAccent,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        await render(WhatsappDeliverySummary());
        expect(find.byType(TextButton), findsNothing);
        for (final (summary, text, icon) in [
          (
            WhatsappDeliverySummary(queued: 1),
            'В очереди',
            Icons.schedule_rounded,
          ),
          (
            WhatsappDeliverySummary(sending: 1),
            'Отправляется',
            Icons.send_rounded,
          ),
          (WhatsappDeliverySummary(sent: 1), 'Отправлено', Icons.done_rounded),
          (
            WhatsappDeliverySummary(delivered: 1),
            'Доставлено',
            Icons.done_all_rounded,
          ),
          (
            WhatsappDeliverySummary(read: 1),
            'Прочитано',
            Icons.done_all_rounded,
          ),
          (
            WhatsappDeliverySummary(failed: 1),
            'Ошибка отправки',
            Icons.error_outline_rounded,
          ),
          (
            WhatsappDeliverySummary(cancelled: 1),
            'Отменено',
            Icons.block_rounded,
          ),
        ]) {
          await render(summary);
          expect(find.text('WhatsApp · $text'), findsOneWidget);
          expect(find.byIcon(icon), findsOneWidget);
        }
        await render(WhatsappDeliverySummary(queued: 2, read: 1, failed: 1));
        expect(find.text('WhatsApp · Прочитано 1/4'), findsOneWidget);
        expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
        const partial = (total: 7, delivered: 6, read: 1);
        const people = 'Доставлено 6/7 · Прочитано 1/7';
        await render(WhatsappDeliverySummary(sent: 1, groupProgress: partial));
        expect(find.text('WhatsApp · $people'), findsOneWidget);
        await render(
          WhatsappDeliverySummary(
            sent: 1,
            read: 1,
            failed: 1,
            groupProgress: partial,
          ),
        );
        expect(
          find.text('WhatsApp · Чаты · Прочитано 1/3\nВ группах · $people'),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
        await tester.tap(find.byType(TextButton));
        await tester.pumpAndSettle();
        expect(find.text('Участники групп'), findsOneWidget);
        expect(find.text('Чаты'), findsOneWidget);
        expect(find.text(people), findsOneWidget);
        expect(find.text('Ошибка отправки'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
