import 'package:flutter/widgets.dart';

/// Сохраняет конец переписки в кадре при изменении высоты клавиатуры или
/// поля ввода. Прокрутка вверх для чтения истории остаётся под контролем человека.
class WhatsappChatScrollPhysics extends ScrollPhysics {
  const WhatsappChatScrollPhysics({super.parent});

  @override
  WhatsappChatScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      WhatsappChatScrollPhysics(parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (!isScrolling &&
        !oldPosition.outOfRange &&
        oldPosition.extentAfter < 1) {
      return newPosition.maxScrollExtent;
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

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
