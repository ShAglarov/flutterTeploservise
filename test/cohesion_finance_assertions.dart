import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_widgets.dart';

/// Check the actual control with its inherited text style and constraints.
Future<void> expectWrappedAction(WidgetTester tester, String label) async {
  final text = find.text(label);
  if (!text.tryEvaluate()) {
    await tester.dragUntilVisible(
      text,
      find.byType(ListView).first,
      const Offset(0, -250),
    );
  }
  await tester.ensureVisible(text);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(text.hitTestable(), findsOneWidget);
  final action = find.ancestor(
    of: text,
    matching: find.bySubtype<FinanceButtonLabel>(),
  );
  expect(action, findsOneWidget);
  final paragraph = tester.renderObject<RenderParagraph>(text);
  final lines = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: label.length),
  );
  expect(lines.map((box) => box.top).toSet().length, greaterThan(1));
  expect(paragraph.didExceedMaxLines, isFalse);
  final bounds = tester.getRect(action);
  expect(bounds.left, greaterThanOrEqualTo(0));
  expect(bounds.right, lessThanOrEqualTo(320));
  expect(find.bySemanticsLabel(label), findsOneWidget);
}
