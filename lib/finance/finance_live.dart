import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

/// One revision cursor for a finance session. The caller owns the transport
/// and reloads the visible data only after the server authorizes a response.
class FinanceLive with WidgetsBindingObserver {
  FinanceLive({
    required this.fetch,
    required this.onChanged,
    required this.onConnection,
    required this.onDenied,
    this.cancelWait,
  });

  final Future<dynamic> Function(String? since, int wait) fetch;
  final void Function() onChanged;
  final void Function(bool online) onConnection;
  final void Function() onDenied;
  final void Function()? cancelWait;

  int _resumeEpoch = 0;
  int get resumeEpoch => _resumeEpoch;

  final _random = Random();
  Timer? _timer;
  String? _revision;
  bool? _connected;
  bool _started = false;
  bool _closed = false;
  bool _offline = false;
  bool _hidden = false;
  bool _catchUp = false;
  bool _legacy = false;
  bool _busy = false;
  int _epoch = 0;
  int _failures = 0;

  bool get _active => _started && !_closed && !_offline && !_hidden;

  static bool _background(AppLifecycleState? state) =>
      state == AppLifecycleState.hidden ||
      state == AppLifecycleState.paused ||
      state == AppLifecycleState.detached;

  void start() {
    if (_closed || _started) return;
    _started = true;
    final binding = WidgetsBinding.instance;
    _hidden = _background(binding.lifecycleState);
    binding.addObserver(this);
    if (_offline) _connection(false);
    if (_active) unawaited(_poll());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // An iOS permission request or a file dialog can temporarily lose focus.
    if (_closed || state == AppLifecycleState.inactive) return;
    final hidden = _background(state);
    if (_hidden == hidden) return;
    _hidden = hidden;
    if (hidden) {
      // A paused transport can leave the old long poll hanging for 20 s.
      // Let that wait unwind before starting the foreground catch-up.
      if (_busy) cancelWait?.call();
    } else {
      _resumeEpoch++;
    }
    _restart();
  }

  void setOffline(bool offline) {
    if (_closed || _offline == offline) return;
    _offline = offline;
    if (_started && offline) _connection(false);
    _restart();
  }

  void _restart() {
    ++_epoch;
    _catchUp = true;
    _timer?.cancel();
    _timer = null;
    if (_active && !_busy) unawaited(_poll());
  }

  void _connection(bool online) {
    if (_closed || online == _connected) return;
    _connected = online;
    onConnection(online);
  }

  Duration _retry(DioException? error) {
    final status = error?.response?.statusCode;
    // An older server may not yet have /changes. Keep manual refresh usable.
    if (status == 404) return Duration(seconds: 60 + _random.nextInt(16));
    final base = 1 << min(_failures++, 5);
    final after = int.tryParse(
      error?.response?.headers['retry-after']?.firstOrNull ?? '',
    );
    return Duration(
      seconds: max(base, (after ?? 0).clamp(0, 3600)),
      milliseconds: _random.nextInt(base * 500),
    );
  }

  Future<void> _poll() async {
    if (!_active || _busy) return;
    _busy = true;
    final epoch = _epoch;
    final since = _revision;
    // A lower bound also protects against proxies that reply immediately.
    var delay = const Duration(milliseconds: 750);
    try {
      final String revision;
      final bool changed;
      try {
        final reply = await fetch(since, since == null || _catchUp ? 0 : 20);
        if (reply is! Map ||
            reply['revision'] is! String ||
            (reply['revision'] as String).trim().isEmpty ||
            reply['changed'] is! bool) {
          throw const FormatException('Invalid finance revision');
        }
        revision = reply['revision'] as String;
        changed = reply['changed'] as bool;
      } catch (error) {
        if (!_active || epoch != _epoch) return;
        final http = error is DioException ? error : null;
        final status = http?.response?.statusCode;
        if (status == 401 || status == 403) {
          close();
          onDenied();
          return;
        }
        delay = _retry(http);
        if (status == 404) {
          // The server is reachable, but live updates are not available yet.
          // Refresh once on reconnect and once when revision support appears.
          final refresh = _catchUp;
          _legacy = true;
          _revision = null;
          _failures = 0;
          _catchUp = false;
          _connection(true);
          if (_active && epoch == _epoch && refresh) onChanged();
          return;
        }
        _catchUp = true;
        _connection(false);
        return;
      }
      if (!_active || epoch != _epoch) return;
      final refresh =
          _catchUp ||
          _legacy ||
          changed ||
          (since != null && revision != since);
      _legacy = false;
      _revision = revision;
      _failures = 0;
      _catchUp = false;
      _connection(true);
      if (_active && epoch == _epoch && refresh) onChanged();
    } finally {
      _busy = false;
      if (_active) {
        _timer = Timer(epoch == _epoch ? delay : Duration.zero, _poll);
      }
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    _timer = null;
    _revision = null;
    if (_started) WidgetsBinding.instance.removeObserver(this);
  }
}
