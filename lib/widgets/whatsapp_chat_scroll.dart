import 'package:flutter/material.dart';

import 'chat_scroll_physics.dart';

/// Одно появление при добавлении в конец, в том числе если загружено
/// ограниченное число последних сообщений. Не повторяем при обновлении API.
class WhatsappChatArrival {
  (int, int)? _arrival;

  void track<T>(
    ChatScrollController scroll,
    List<T>? before,
    List<T> next,
    int Function(T) idOf,
  ) {
    if (before == null || next.isEmpty || !scroll.hasClients) return;
    final id = idOf(next.last);
    final appended = before.isEmpty
        ? next.length == 1
        : next.length >= 2 &&
              id > idOf(before.last) &&
              idOf(next[next.length - 2]) == idOf(before.last);
    if (appended &&
        scroll.position.extentAfter < 1 &&
        !scroll.position.isScrollingNotifier.value) {
      _arrival = (id, scroll.readRevision);
    }
  }

  bool take(int id, ChatScrollController scroll) {
    if (_arrival?.$1 != id) return false;
    final animate = _arrival!.$2 == scroll.readRevision;
    _arrival = null;
    return animate;
  }
}

/// Результат отправки и ошибки загрузки не меняют высоту ленты.
class WhatsappChatNotice extends StatelessWidget {
  const WhatsappChatNotice({
    super.key,
    required this.message,
    required this.color,
  });

  final String? message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = message;
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(12) * 1.4,
      child: text == null
          ? null
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Tooltip(
                message: text,
                triggerMode: TooltipTriggerMode.tap,
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, height: 1.3, color: color),
                ),
              ),
            ),
    );
  }
}
