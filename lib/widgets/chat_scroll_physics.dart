import 'package:flutter/widgets.dart';

/// Удерживает низ переписки при добавлении сообщения, подтверждении
/// отправки и изменении клавиатуры. Коррекция происходит до показа кадра,
/// только если читатель оставался в самом конце и не прокручивает список.
class ChatScrollPhysics extends ScrollPhysics {
  const ChatScrollPhysics({super.parent});

  @override
  ChatScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      ChatScrollPhysics(parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (!isScrolling &&
        !oldPosition.outOfRange &&
        (oldPosition.pixels - newPosition.pixels).abs() < 1 &&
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
