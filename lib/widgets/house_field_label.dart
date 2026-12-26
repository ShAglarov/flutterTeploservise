import 'package:flutter/material.dart';

/// Filled fields keep a neutral label until they receive focus.
TextStyle houseFieldLabel(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return WidgetStateTextStyle.resolveWith((states) {
    final color = states.contains(WidgetState.error)
        ? colors.error
        : states.contains(WidgetState.focused)
            ? colors.primary
            : colors.onSurfaceVariant;
    return TextStyle(color: color, fontWeight: FontWeight.w600);
  });
}
