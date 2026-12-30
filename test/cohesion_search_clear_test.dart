import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';

void main() {
  testWidgets(
    'Крестик доступен до отложенной загрузки и сохраняет оба события по порядку',
    (t) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final events = <String>[];
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IosSearchBar(
              controller: controller,
              onChanged: (value) => events.add('ввод $value'),
              onClear: () => events.add('очистка'),
            ),
          ),
        ),
      );
      final clear = find.byTooltip('Очистить');
      expect(clear, findsNothing);
      await t.enterText(find.byType(TextField), 'дом');
      await t.pump();
      expect(clear, findsOneWidget);
      await t.tap(clear);
      await t.pump();
      expect(controller.text, isEmpty);
      expect(events, ['ввод дом', 'ввод ', 'очистка']);
      expect(clear, findsNothing);
    },
  );
}
