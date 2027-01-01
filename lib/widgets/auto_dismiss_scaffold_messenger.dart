import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

bool get _nativeMac => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

/// Глобальный [ScaffoldMessenger], который превращает все [SnackBar] приложения
/// в компактные ненавязчивые плашки внизу экрана:
/// - держатся на экране 3 секунды ([defaultDuration]) по умолчанию, а при явной
///   длительности в [SnackBar.duration] (до 12 с) уважают её и не обрезают
///   длинные сообщения;
/// - при доступной навигации дают больше времени на чтение статуса, а
///   уведомления с действием остаются до явного выбора;
/// - обычные сообщения заменяются, а уведомления с действием видны по очереди,
/// - не растягиваются на всю ширину экрана (компактная ширина до 400 px по центру),
///   не перекрывают кнопки по бокам;
/// - мгновенно скрываются по тапу (если нет кнопки действия) или свайпом вниз.
class AutoDismissScaffoldMessenger extends ScaffoldMessenger {
  const AutoDismissScaffoldMessenger({
    super.key,
    required super.child,
    this.session,
    this.defaultDuration = const Duration(milliseconds: 3000),
    this.actionDuration = const Duration(milliseconds: 6000),
  });

  /// Сколько времени обычное уведомление держится на экране до ухода вниз.
  final Duration defaultDuration;

  /// Сколько времени держится уведомление с кнопкой действия ([SnackBarAction]).
  final Duration actionDuration;

  /// Смена владельца прекращает показ действий прежнего сеанса.
  final Object? session;

  @override
  ScaffoldMessengerState createState() => AutoDismissScaffoldMessengerState();
}

typedef _NoticeController =
    ScaffoldFeatureController<SnackBar, SnackBarClosedReason>;

class _Notice implements _NoticeController {
  _Notice(this.bar, this._cancel);
  final SnackBar bar;
  bool get requiresChoice => bar.action != null || bar.persist;
  final void Function(_Notice) _cancel;
  final _reason = Completer<SnackBarClosedReason>();
  @override
  Future<SnackBarClosedReason> get closed => _reason.future;
  @override
  VoidCallback get close =>
      () => _cancel(this);
  @override
  StateSetter? get setState => null;
  void complete(SnackBarClosedReason reason) {
    if (!_reason.isCompleted) _reason.complete(reason);
  }
}

class AutoDismissScaffoldMessengerState extends ScaffoldMessengerState {
  static const Duration _enterDuration = Duration(milliseconds: 190);
  static const Duration _exitDuration = Duration(milliseconds: 250);
  static const AnimationStyle _instantShellAnimation = AnimationStyle(
    duration: Duration(milliseconds: 1),
    reverseDuration: Duration(milliseconds: 1),
  );

  static const Duration _flutterDefaultDuration = Duration(milliseconds: 4000);
  static const Duration _maxExplicitDuration = Duration(seconds: 12);
  static const Duration _accessibleStatusDuration = Duration(seconds: 10);

  // В очереди ScaffoldMessenger находится только текущее уведомление.
  // Остальные ждут здесь, чтобы замена обычного сообщения сохраняла действия.
  final _actions = Queue<_Notice>();
  _Notice? _latest, _active;

  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    SnackBar snackBar, {
    AnimationStyle? snackBarAnimationStyle,
  }) {
    final notice = _Notice(snackBar, _cancel);
    if (_active?.requiresChoice == true) {
      if (notice.requiresChoice) {
        _actions.add(notice);
      } else {
        _latest?.complete(SnackBarClosedReason.remove);
        _latest = notice;
      }
    } else {
      if (_active != null) removeCurrentSnackBar();
      _present(notice);
    }
    return notice;
  }

  void _present(_Notice item) {
    _active = item;
    _display(item.bar).closed.then((reason) {
      item.complete(reason);
      if (!mounted || !identical(_active, item)) return;
      _active = null;
      if (_actions.isNotEmpty) {
        _present(_actions.removeFirst());
      } else if (_latest case final next?) {
        _latest = null;
        _present(next);
      }
    });
  }

  void _cancel(_Notice notice) {
    if (identical(_active, notice)) {
      hideCurrentSnackBar();
    } else {
      if (identical(_latest, notice)) _latest = null;
      _actions.remove(notice);
      notice.complete(SnackBarClosedReason.hide);
    }
  }

  void _discardPending() {
    for (final item in _actions) {
      item.complete(SnackBarClosedReason.remove);
    }
    _actions.clear();
    _latest?.complete(SnackBarClosedReason.remove);
    _latest = null;
  }

  @override
  void clearSnackBars() {
    _discardPending();
    super.clearSnackBars();
  }

  @override
  void didUpdateWidget(covariant AutoDismissScaffoldMessenger oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != (widget as AutoDismissScaffoldMessenger).session) {
      _discardPending();
      _active = null;
      removeCurrentSnackBar();
    }
  }

  @override
  void dispose() {
    _discardPending();
    _active?.complete(SnackBarClosedReason.remove);
    _active = null;
    super.dispose();
  }

  _NoticeController _display(SnackBar snackBar) {
    final config = widget as AutoDismissScaffoldMessenger;
    final hasAction = snackBar.action != null;
    final accessibleNavigation =
        context
            .getInheritedWidgetOfExactType<MediaQuery>()
            ?.data
            .accessibleNavigation ??
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .accessibleNavigation;
    final baseDuration = hasAction
        ? config.actionDuration
        : config.defaultDuration;
    // S21: уважаем явную длительность, заданную экраном (например, 6 с для
    // «Вернуть как было» при откате бэкапа), и не обрезаем важные уведомления.
    final Duration displayDuration;
    if (snackBar.duration != _flutterDefaultDuration) {
      final clamped = snackBar.duration > _maxExplicitDuration
          ? _maxExplicitDuration
          : snackBar.duration;
      displayDuration = hasAction && clamped < baseDuration
          ? baseDuration
          : clamped;
    } else {
      displayDuration = baseDuration;
    }

    // У обычной плашки свой короткий таймер. При включении доступной
    // навигации он останавливается, даже если статус уже на экране.
    // Тогда срок отсчитывает общий ScaffoldMessenger. Переход на другой
    // экран не должен продлевать устаревающий статус синхронизации.
    final shellDuration = displayDuration < _accessibleStatusDuration
        ? _accessibleStatusDuration
        : displayDuration;
    final totalShellDuration =
        _enterDuration +
        shellDuration +
        _exitDuration +
        const Duration(milliseconds: 200);

    final wrapped = SnackBar(
      key: snackBar.key,
      backgroundColor: Colors.transparent,
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      shape: const Border(),
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      hitTestBehavior: HitTestBehavior.deferToChild,
      clipBehavior: Clip.none,
      dismissDirection: snackBar.dismissDirection ?? DismissDirection.down,
      duration: totalShellDuration,
      // На Mac решение принимает таймер самого уведомления после ответа
      // AppKit. Второй таймер Scaffold не должен сработать раньше него.
      persist: hasAction || snackBar.persist || _nativeMac,
      onVisible: snackBar.onVisible,
      content: _SlideDownToastBody(
        content: snackBar.content,
        backgroundColor: snackBar.backgroundColor,
        elevation: snackBar.elevation,
        shape: snackBar.shape,
        action: snackBar.action,
        manualClose: accessibleNavigation || (!hasAction && snackBar.persist),
        showCloseIcon: snackBar.showCloseIcon,
        closeIconColor: snackBar.closeIconColor,
        enterDuration: _enterDuration,
        displayDuration: displayDuration,
        exitDuration: _exitDuration,
      ),
    );

    return super.showSnackBar(
      wrapped,
      snackBarAnimationStyle: _instantShellAnimation,
    );
  }
}

class _SlideDownToastBody extends StatefulWidget {
  const _SlideDownToastBody({
    required this.content,
    required this.manualClose,
    required this.enterDuration,
    required this.displayDuration,
    required this.exitDuration,
    this.backgroundColor,
    this.elevation,
    this.shape,
    this.action,
    this.showCloseIcon,
    this.closeIconColor,
  });

  final Widget content;
  final Color? backgroundColor;
  final double? elevation;
  final ShapeBorder? shape;
  final SnackBarAction? action;
  final bool? showCloseIcon;
  final Color? closeIconColor;
  final bool manualClose;
  final Duration enterDuration;
  final Duration displayDuration;
  final Duration exitDuration;

  @override
  State<_SlideDownToastBody> createState() => _SlideDownToastBodyState();
}

class _SlideDownToastBodyState extends State<_SlideDownToastBody>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;
  Timer? _hideTimer;
  bool _exiting = false;
  bool _voiceOver = false;
  bool _manualClose = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Диктор могли включить, когда уже начался отсчёт.
    if (MediaQuery.accessibleNavigationOf(context) || widget.manualClose) {
      _manualClose = true;
      _hideTimer?.cancel();
    }
  }

  // На macOS accessibleNavigation может быть false при активном VoiceOver.
  // В свою очередь, семантику может включить и обычный инспектор интерфейса.
  static const _accessibility = MethodChannel('pulse/accessibility');

  Future<void> _checkVoiceOver() async {
    bool enabled;
    try {
      enabled =
          await _accessibility.invokeMethod<bool>('isVoiceOverEnabled') ??
          false;
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
    if (!enabled || !mounted || _exiting) return;
    _hideTimer?.cancel();
    setState(() => _voiceOver = true);
    final content = widget.content;
    if (content is! Text || !MediaQuery.supportsAnnounceOf(context)) return;
    final message =
        content.semanticsLabel ??
        content.data ??
        content.textSpan?.toPlainText();
    if (message == null || message.trim().isEmpty) return;
    final action = widget.action;
    await SemanticsService.sendAnnouncement(
      View.of(context),
      action == null
          ? message
          : '$message Доступно действие «${action.label}».',
      Directionality.of(context),
    );
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.enterDuration,
      reverseDuration: widget.exitDuration,
    );
    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 1.35), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _controller,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          ),
        );
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );

    _controller.forward().whenComplete(() {
      if (!mounted || _exiting) return;
      if (_nativeMac) unawaited(_checkVoiceOver());
      if (_manualClose || _voiceOver) return;
      _hideTimer = Timer(
        widget.displayDuration,
        () => _startSlideDownExit(reason: SnackBarClosedReason.timeout),
      );
    });
  }

  void _startSlideDownExit({required SnackBarClosedReason reason}) {
    if (!mounted || _exiting) return;
    _hideTimer?.cancel();
    _hideTimer = null;
    setState(() => _exiting = true);
    _controller.reverse().whenComplete(() {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar(reason: reason);
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final snackTheme = theme.snackBarTheme;
    final bg =
        widget.backgroundColor ??
        snackTheme.backgroundColor ??
        (theme.brightness == Brightness.dark
            ? const Color(0xFF2C2C2E)
            : const Color(0xFF1C1C1E));
    final shape =
        widget.shape ??
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.white.withAlpha(24), width: 0.75),
        );
    final textStyle =
        snackTheme.contentTextStyle ??
        const TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        );
    final showClose =
        _voiceOver ||
        _manualClose ||
        (widget.showCloseIcon ?? snackTheme.showCloseIcon ?? false);

    final message = ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: (MediaQuery.sizeOf(context).height * .32).clamp(72, 220),
      ),
      child: SingleChildScrollView(
        child: DefaultTextStyle(
          style: textStyle,
          child: Semantics(
            container: true,
            liveRegion: !_nativeMac,
            child: widget.content,
          ),
        ),
      ),
    );
    final commands = <Widget>[
      ?widget.action,
      if (showClose)
        Tooltip(
          message: 'Закрыть уведомление',
          excludeFromSemantics: true,
          child: IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: Icon(
              Icons.close_rounded,
              semanticLabel: 'Закрыть уведомление',
              size: 18,
              color: widget.closeIconColor ?? Colors.white.withAlpha(220),
            ),
            onPressed: () =>
                _startSlideDownExit(reason: SnackBarClosedReason.dismiss),
          ),
        ),
    ];
    final pill = Material(
      color: bg,
      elevation: widget.elevation ?? 4,
      shadowColor: Colors.black.withAlpha(70),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.action == null
            ? () => _startSlideDownExit(reason: SnackBarClosedReason.dismiss)
            : null,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 10, commands.isEmpty ? 16 : 8, 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (widget.action != null) {
                final label = TextPainter(
                  text: TextSpan(
                    text: widget.action!.label,
                    style: theme.textTheme.labelLarge,
                  ),
                  textScaler: MediaQuery.textScalerOf(context),
                  textDirection: Directionality.of(context),
                  maxLines: 1,
                )..layout();
                final needed = label.width + (showClose ? 44 : 0) + 52;
                label.dispose();
                if (constraints.maxWidth - needed < 140) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      message,
                      Wrap(alignment: WrapAlignment.end, children: commands),
                    ],
                  );
                }
              }
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: message),
                  if (commands.isNotEmpty) const SizedBox(width: 8),
                  ...commands,
                ],
              );
            },
          ),
        ),
      ),
    );

    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: IgnorePointer(
          ignoring: _exiting,
          child: SlideTransition(
            position: _slideAnimation,
            child: FadeTransition(opacity: _fadeAnimation, child: pill),
          ),
        ),
      ),
    );
  }
}
