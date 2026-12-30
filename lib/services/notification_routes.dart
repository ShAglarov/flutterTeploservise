import 'package:flutter/widgets.dart';

import '../finance/advances/form_status.dart';

/// Only verified notifications reach this stack. A covered editor remains
/// attached to its own route until the user finishes it or the session ends.
class NotificationRoutes {
  final _open = <({Route<void> route, String? event})>[];

  Future<void> open(
    NavigatorState navigator,
    Route<void> route, {
    String? event,
  }) async {
    _open.removeWhere(
      (entry) => !entry.route.isActive || entry.route.navigator != navigator,
    );
    final previous = _open.lastOrNull?.route;
    if (event != null && _open.any((entry) => entry.event == event)) return;
    if (previous != null &&
        previous.isCurrent &&
        previous.settings.name == route.settings.name &&
        previous.settings.arguments == route.settings.arguments) {
      return;
    }
    final settings = previous?.settings;
    // A dialog in the root navigator can also belong to the previous page.
    final replace =
        previous != null &&
        previous.isCurrent &&
        !(settings is AdvanceTaskSettings && settings.hasUnfinishedForm);
    final closed = navigator.push<void>(route);
    _open.add((route: route, event: event));
    if (replace && previous.isActive && previous.navigator == navigator) {
      navigator.removeRoute(previous);
    }
    try {
      await closed;
    } finally {
      // A late completion only forgets its own entry. The previous push and
      // its event become current again after Back, including multiple drafts.
      _open.removeWhere((entry) => identical(entry.route, route));
    }
  }

  void reset() {
    final old = _open.map((entry) => entry.route).toList();
    _open.clear();
    if (old.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final route in old.reversed) {
        final owner = route.navigator;
        if (owner != null &&
            owner.mounted &&
            route.isActive &&
            !route.isFirst) {
          owner.removeRoute(route);
        }
      }
    });
  }
}
