import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

final phoneAndDesktop = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.macOS,
});

double contrastRatio(Color ink, Color surface) {
  final a = Color.alphaBlend(ink, surface).computeLuminance() + 0.05;
  final b = surface.computeLuminance() + 0.05;
  return a > b ? a / b : b / a;
}

/// Проверяем отрисованный текст и слои фона от внутренней плашки до
/// непрозрачной карточки. Сравнение только с цветом Scaffold неверно.
void expectReadableText(WidgetTester t, Finder text) {
  expect(text, findsOneWidget);
  final foreground = t.renderObject<RenderParagraph>(text).text.style!.color!;
  Color background = Colors.transparent;
  t.element(text).visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is DecoratedBox &&
        widget.position == DecorationPosition.background) {
      final decoration = widget.decoration;
      if (decoration is BoxDecoration && decoration.color != null) {
        background = Color.alphaBlend(background, decoration.color!);
      }
    }
    return background.a < 1;
  });
  expect(background.a, 1, reason: 'Не найдена непрозрачная поверхность $text');
  expect(
    contrastRatio(foreground, background),
    greaterThanOrEqualTo(4.5),
    reason: '$text, текст $foreground, фон $background',
  );
}
