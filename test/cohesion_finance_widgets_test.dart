import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_widgets.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('3.05 · отступы и нажатия, 320 px, 150%, dark=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var opened = 0;
      var helped = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: Scaffold(
              body: ListView(
                padding: EdgeInsets.zero,
                children: [
                  const FinancePanel(children: [Text('Поступления')]),
                  FinancePanel(
                    padding: const EdgeInsets.all(16),
                    margin: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    spacing: 10,
                    tintColor: Colors.blue,
                    onTap: () => opened++,
                    children: [
                      const Text('Документы'),
                      TextButton(
                        onPressed: () => helped++,
                        child: const Text('Справка'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final cards = find.byType(IosGlassCard);
      expect(cards, findsNWidgets(2));
      final first = tester.getRect(cards.first);
      final body = tester.getRect(find.text('Поступления'));
      const border = AppTheme.cardBorderWidth;
      const inset = AppTheme.cardPadding + border;
      expect(body.left - first.left, inset);
      expect(first.right - body.right, inset);
      expect(body.top - first.top, inset);
      expect(first.bottom - body.bottom, inset + 12);
      expect(tester.widget<IosGlassCard>(cards.first).onTap, isNull);

      final second = tester.getRect(cards.last);
      final title = tester.getRect(find.text('Документы'));
      final help = tester.getRect(find.byType(TextButton));
      expect(tester.widget<IosGlassCard>(cards.last).tintColor, Colors.blue);
      expect(title.left - second.left, 14 + 16 + border);
      expect(second.right - title.right, 14 + 16 + border);
      expect(title.top - second.top, 6 + 16 + border);
      expect(second.bottom - help.bottom, 6 + 16 + border);
      expect(help.top - title.bottom, 10);
      await tester.tap(find.text('Справка'));
      await tester.pumpAndSettle();
      expect(helped, 1);
      expect(opened, 0);
      await tester.tapAt(title.topCenter - const Offset(0, 8));
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(helped, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
