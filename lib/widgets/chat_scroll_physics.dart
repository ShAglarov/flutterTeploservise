import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Удерживает низ переписки при добавлении сообщения, подтверждении
/// отправки и изменении клавиатуры. Коррекция происходит до показа кадра,
/// только если читатель оставался в конце переписки и не прокручивает список.
class ChatScrollPhysics extends ScrollPhysics {
  const ChatScrollPhysics({super.parent, this.followDistance = 0});

  final double followDistance;

  @override
  ChatScrollPhysics applyTo(ScrollPhysics? ancestor) => ChatScrollPhysics(
    parent: buildParent(ancestor),
    followDistance: followDistance,
  );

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
        (oldPosition.extentAfter < 1 ||
            (oldPosition.extentAfter <= followDistance &&
                newPosition.maxScrollExtent > oldPosition.maxScrollExtent))) {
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

/// Открытие и явная отправка ведут к последней реплике. Для обычных
/// обновлений истории достаточно ChatScrollPhysics у самого списка.
class ChatScrollController extends ScrollController {
  ChatScrollController() : super(keepScrollOffset: false) {
    addListener(() {
      _readRevision++;
      _reveal = false;
    });
  }

  int _readRevision = 0;
  bool _reveal = true;

  int get readRevision => _readRevision;

  /// Если за время запроса пользователь ушёл читать историю, не мешаем.
  void revealReply(int revision) {
    if (revision == _readRevision) _reveal = true;
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _ChatPosition(
    controller: this,
    physics: physics,
    context: context,
    oldPosition: oldPosition,
  );
}

class _ChatPosition extends ScrollPositionWithSingleContext {
  _ChatPosition({
    required this.controller,
    required super.physics,
    required super.context,
    super.oldPosition,
  }) : super(keepScrollOffset: false);

  final ChatScrollController controller;

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    // До передачи позиции физике iOS уточняем конец ленивого списка.
    // Завышенная оценка длины иначе запускает пружину за краем экрана.
    if (controller._reveal &&
        !isScrollingNotifier.value &&
        maxScrollExtent.isFinite &&
        (maxScrollExtent - pixels).abs() >= 0.5) {
      correctBy(maxScrollExtent - pixels);
      return false;
    }
    if (!super.applyContentDimensions(minScrollExtent, maxScrollExtent)) {
      return false;
    }
    // Индикатор загрузки может появиться раньше самой истории.
    if (maxScrollExtent > minScrollExtent) controller._reveal = false;
    return true;
  }
}

/// Только первая вставка строки. Подтверждение и статусы могут прийти
/// до завершения движения и не должны ни прерывать, ни повторять его.
class ChatMessageEntrance extends StatefulWidget {
  const ChatMessageEntrance({
    super.key,
    required this.animate,
    required this.child,
  });

  final bool animate;
  final Widget child;

  @override
  State<ChatMessageEntrance> createState() => _ChatMessageEntranceState();
}

class _ChatMessageEntranceState extends State<ChatMessageEntrance>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 180);
  static const _maxStep = Duration(microseconds: 16667);
  static const _curve = Cubic(0.28, 0, 0.72, 1);

  late final bool _entering = widget.animate;
  Ticker? _ticker;
  Duration _previous = Duration.zero;
  Duration _progress = Duration.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_entering || _progress >= _duration) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _ticker?.stop();
      _progress = _duration;
    } else {
      _ticker ??= createTicker(_tick)..start();
    }
  }

  void _tick(Duration elapsed) {
    // Во время подтверждения iPhone иногда пропускает несколько кадров.
    // Не догоняем всё пропущенное время одним рывком ленты.
    final step = elapsed - _previous;
    _previous = elapsed;
    if (step <= Duration.zero) return;
    setState(() {
      _progress += step > _maxStep ? _maxStep : step;
      if (_progress >= _duration) {
        _progress = _duration;
        _ticker!.stop();
      }
    });
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ticker == null) return widget.child;
    return ClipRect(
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: _curve.transform(
          _progress.inMicroseconds / _duration.inMicroseconds,
        ),
        child: widget.child,
      ),
    );
  }
}
