import 'package:flutter/material.dart';

/// Подписи формы используют HH:mm. Без явного флага для диалога Flutter
/// может показать 24-часовой циферблат, но проверять ввод как 12-часовой.
Future<TimeOfDay?> showIncidentTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
}) => showTimePicker(
  context: context,
  initialTime: initialTime,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
    child: child!,
  ),
);
