import 'package:flutter/widgets.dart';

class WhatsappChatScrollController extends ScrollController {
  void showLatestMessage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!hasClients || position.extentAfter < 1) return;
      if (position.extentAfter > position.viewportDimension) {
        _jumpToEnd();
      } else {
        animateTo(
          position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // Высоты ещё не построенных строк оценочные. После раскладки последних
  // сообщений уточняем конец, пока пользователь сам не сдвинул ленту.
  void _jumpToEnd({int corrections = 3}) {
    final target = position.maxScrollExtent;
    jumpTo(target);
    if (corrections == 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (hasClients &&
          (offset - target).abs() < 1 &&
          !position.isScrollingNotifier.value &&
          position.extentAfter >= 1) {
        _jumpToEnd(corrections: corrections - 1);
      }
    });
  }
}
