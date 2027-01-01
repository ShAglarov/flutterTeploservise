import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/meter_models.dart';
import 'package:teploservice_flutter/widgets/meters/meter_reading_sheet.dart';

void main() {
  for (final tariffs in [1, 2]) {
    final water = tariffs == 1;
    testWidgets(
      water
          ? 'ХВС: снижение показания без дублирования подписи'
          : 'Электричество: ошибки содержат номер каждого тарифа',
      (tester) async {
        final meter = MeterModel(
          id: 1,
          meterKind: 'individual',
          meterKindLabel: 'Индивидуальный',
          serialNumber: 'test',
          brand: 'Тест',
          model: '1',
          tariffCount: tariffs,
          resources: [
            MeterResourceModel(
              id: 2,
              isPrimary: true,
              resource: water ? 'cold_water' : 'electricity',
              resourceLabel: water ? 'Холодная вода' : 'Электроэнергия',
              baseValueT1: '5.724',
              baseValueT2: water ? null : '7.5',
            ),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(body: MeterReadingSheet(meter: meter)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final first = find.byKey(const Key('meter_reading_t1_field'));
        final second = find.byKey(const Key('meter_reading_t2_field'));
        final save = find.byKey(const Key('meter_reading_submit_btn'));
        await tester.enterText(first, '4');
        if (!water) await tester.enterText(second, '6');
        await tester.pump();
        const message = 'Показание (4) меньше предыдущего (5,724)';
        expect(find.text(water ? message : 'Т1: $message'), findsOneWidget);
        expect(find.textContaining('Показание: Показание'), findsNothing);
        if (!water) {
          expect(
            find.text('Т2: Показание (6) меньше предыдущего (7,5)'),
            findsOneWidget,
          );
        }
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        await tester.enterText(first, '5,724');
        if (!water) await tester.enterText(second, '8');
        await tester.pump();
        expect(
          find.byKey(const Key('meter_reading_error_banner')),
          findsNothing,
        );
        expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      },
    );
  }
}
