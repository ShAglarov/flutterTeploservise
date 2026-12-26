import 'package:flutter/material.dart';

import '../../utils/app_theme.dart';

/// Контрастные стили доступных синих действий на тёмных карточках
/// экрана инцидента и экрана отчётов по инцидентам.
///
/// Светлая тема, состояние `disabled` и цвета опасных/статусных действий
/// (красный, оранжевый, зелёный, залитые кнопки) сохраняются без изменений.
abstract final class IncidentDarkActions {
  static const Color darkBlue = Color(0xFF6CB8FF);

  static Color actionBlue(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkBlue
          : AppTheme.accent(context);

  static Color _disabledFg(ColorScheme cs) => cs.onSurface.withAlpha(97);

  static ButtonStyle outlinedStyle(
    BuildContext context, {
    ButtonStyle? base,
  }) {
    final theme = Theme.of(context);
    final effectiveBase = base ?? theme.outlinedButtonTheme.style;
    if (theme.brightness != Brightness.dark) {
      return effectiveBase ?? const ButtonStyle();
    }
    final disabledFg = _disabledFg(theme.colorScheme);
    return ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.disabled) ? disabledFg : darkBlue,
      ),
      iconColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.disabled) ? disabledFg : darkBlue,
      ),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? Colors.transparent
            : darkBlue.withAlpha(22),
      ),
      side: WidgetStateProperty.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.disabled)
              ? Colors.white.withAlpha(28)
              : darkBlue.withAlpha(115),
        ),
      ),
    ).merge(effectiveBase);
  }

  static ButtonStyle textStyle(
    BuildContext context, {
    ButtonStyle? base,
  }) {
    final theme = Theme.of(context);
    final effectiveBase = base ?? theme.textButtonTheme.style;
    if (theme.brightness != Brightness.dark) {
      return effectiveBase ?? const ButtonStyle();
    }
    final disabledFg = _disabledFg(theme.colorScheme);
    return ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.disabled) ? disabledFg : darkBlue,
      ),
      iconColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.disabled) ? disabledFg : darkBlue,
      ),
    ).merge(effectiveBase);
  }

  /// Оборачивает поддерево локальной тёмной темой только для `OutlinedButton`
  /// и `TextButton` (плюс опционально `floatingLabelStyle` полей ввода).
  /// В светлой теме возвращает [child] без изменений.
  static Widget wrapTheme({
    required BuildContext context,
    required Widget child,
    bool includeFloatingLabel = false,
  }) {
    final theme = Theme.of(context);
    if (theme.brightness != Brightness.dark) return child;
    return Theme(
      data: theme.copyWith(
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: outlinedStyle(context),
        ),
        textButtonTheme: TextButtonThemeData(
          style: textStyle(context),
        ),
        inputDecorationTheme: includeFloatingLabel
            ? theme.inputDecorationTheme.copyWith(
                floatingLabelStyle: const TextStyle(
                  color: darkBlue,
                  fontWeight: FontWeight.w600,
                ),
              )
            : theme.inputDecorationTheme,
      ),
      child: child,
    );
  }
}
