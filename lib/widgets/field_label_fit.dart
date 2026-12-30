import 'package:flutter/material.dart';

/// Горизонтальные отступы поля и место для обводки с обеих сторон.
/// Ширину стрелки выпадающего списка добавляет само поле.
double fieldLabelInset(
  BuildContext context, {
  EdgeInsetsGeometry? contentPadding,
}) {
  final padding =
      contentPadding ?? Theme.of(context).inputDecorationTheme.contentPadding;
  return (padding?.resolve(Directionality.of(context)).horizontal ?? 24) + 4;
}

/// Если в любом состоянии подпись не помещается, форма выводит её над полем.
/// Выбор не зависит от текущего фокуса, чтобы форма не прыгала при вводе.
bool fieldLabelFits(
  BuildContext context,
  String text,
  double fieldWidth, {
  required TextStyle labelStyle,
  required double horizontalInset,
  TextStyle? floatingLabelStyle,
}) {
  if (fieldWidth == double.infinity || text.isEmpty) return true;
  final available = fieldWidth - horizontalInset;
  if (available <= 20) return false;

  final theme = Theme.of(context);
  final direction = Directionality.of(context);
  final scaler = MediaQuery.textScalerOf(context);
  final locale = Localizations.maybeLocaleOf(context);
  final bold = MediaQuery.boldTextOf(context);
  final base = theme.textTheme.bodyLarge ?? const TextStyle(fontSize: 16);

  bool fits(TextStyle style, {required bool floating, required bool focused}) {
    final resolved = WidgetStateProperty.resolveAs<TextStyle>(
      style,
      focused ? const {WidgetState.focused} : const {},
    );
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: base
            .merge(resolved)
            .merge(bold ? const TextStyle(fontWeight: FontWeight.bold) : null),
      ),
      textDirection: direction,
      textScaler: scaler,
      locale: locale,
      maxLines: 1,
    );
    try {
      painter.layout();
      // InputDecorator масштабирует уже свёрстанный текст. Уменьшение
      // fontSize до применения нелинейного TextScaler даёт другую ширину.
      final width = painter.width * (floating ? 0.75 : 1);
      // Поднятой подписи нужно дополнительное место у краёв выреза рамки.
      return !painter.didExceedMaxLines &&
          width <= available - (floating ? 20 : 12);
    } finally {
      painter.dispose();
    }
  }

  if (!fits(labelStyle, floating: false, focused: false)) return false;
  final raised =
      floatingLabelStyle ??
      theme.inputDecorationTheme.floatingLabelStyle ??
      labelStyle;
  if (!fits(raised, floating: true, focused: true)) return false;
  // Непустое поле оставляет подпись поднятой и после ухода фокуса.
  return raised is! WidgetStateTextStyle ||
      fits(raised, floating: true, focused: false);
}
