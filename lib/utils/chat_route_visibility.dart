import 'package:flutter/widgets.dart';

import '../services/tenant_service.dart';

/// Nested navigators keep their own route current when another route covers
/// the entire workspace. Observe the outer stack as well as the local route.
class ChatRouteObserver extends NavigatorObserver with ChangeNotifier {
  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    notifyListeners();
  }
}

mixin ChatRouteVisibility<T extends StatefulWidget> on State<T> {
  final _session = TenantService.sessionGeneration;
  final _routes = <ModalRoute<dynamic>>[];
  final _observers = <ChatRouteObserver>{};
  bool _enabled = false;
  bool _scheduled = false;

  bool get chatRouteVisible =>
      mounted &&
      _enabled &&
      _session == TenantService.sessionGeneration &&
      _routes.every((route) => route.isActive && route.isCurrent);

  /// Hiding only drops a reference. Entering can write unread counts, so it
  /// happens after layout, with a fresh check for routes pushed in this frame.
  void chatHidden();
  void checkVisibleChat();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _detach();
    _enabled = TickerMode.valuesOf(context).enabled;
    var route = ModalRoute.of(context);
    while (route != null) {
      _routes.add(route);
      final navigator = route.navigator;
      if (navigator == null || !navigator.mounted) break;
      _observers.addAll(
        navigator.widget.observers.whereType<ChatRouteObserver>(),
      );
      route = ModalRoute.of(navigator.context);
    }
    for (final observer in _observers) {
      observer.addListener(_stackChanged);
    }
    _stackChanged();
  }

  void _stackChanged() {
    if (!chatRouteVisible) {
      chatHidden();
      return;
    }
    scheduleChatCheck();
  }

  void scheduleChatCheck() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      if (chatRouteVisible) {
        checkVisibleChat();
      } else {
        chatHidden();
      }
    });
  }

  void _detach() {
    for (final observer in _observers) {
      observer.removeListener(_stackChanged);
    }
    _observers.clear();
    _routes.clear();
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }
}
