import 'package:flutter/widgets.dart';

/// При смене navigatorKey старый EditableText может синхронно вернуть
/// фокус браузера в Flutter из TextInput.clearClient. Удерживаем границу
/// обхода и её RenderBox смонтированными до удаления старых маршрутов.
class SessionFocusScope extends StatelessWidget {
  const SessionFocusScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      FocusScope(includeSemantics: false, child: SizedBox.expand(child: child));
}
