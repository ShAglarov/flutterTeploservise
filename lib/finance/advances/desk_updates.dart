import 'dart:async';

import 'package:flutter/widgets.dart';

import '../finance_api.dart';
import '../finance_sync.dart';

/// Shares the authenticated finance cursor, but desk reads always go through
/// AdvanceApi. Advance-only and RSO sessions have no general ledger cursor.
mixin AdvanceDeskUpdates<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver, FinanceLiveState<T> {
  FinanceApi? _source;
  Timer? _timer;
  bool _onScreen = false;
  bool _resumed = true;
  bool _queued = false;
  bool _reading = false;

  Future<void> readDesk();

  void watchDesk(FinanceApi? source) {
    if (source == null) return;
    if (_source == null) {
      WidgetsBinding.instance.addObserver(this);
      _resumed =
          WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    }
    _source = source;
    source.startFinanceSync();
    watchFinance(source, _changed);
    final visible =
        ModalRoute.isCurrentOf(context) != false &&
        TickerMode.valuesOf(context).enabled;
    if (visible != _onScreen) {
      _onScreen = visible;
      _schedule();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (!_onScreen || !_resumed || !mounted) {
      _queued = true;
      return;
    }
    if (_reading) return;
    final sync = financeSyncFor(_source!);
    // Recheck older servers that miss changes to an assigned cash desk.
    _timer = Timer(
      _queued
          ? Duration.zero
          : Duration(seconds: sync == null || sync.denied ? 5 : 30),
      _changed,
    );
  }

  Future<void> _changed() async {
    if (!mounted) return;
    _timer?.cancel();
    if (!_onScreen || !_resumed || _reading) {
      _queued = true;
      return;
    }
    _reading = true;
    _queued = false;
    try {
      await readDesk();
    } finally {
      _reading = false;
      if (mounted) _schedule();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_source != null) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
