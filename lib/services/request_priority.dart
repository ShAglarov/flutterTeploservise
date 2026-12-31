import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const backgroundReadExtraKey = 'pulse_background_read';
final _background = Object();
final _live = Object();

/// This is local scheduling metadata only. Never add transport headers.
Future<T> runBackgroundReads<T>(Future<T> Function() body) =>
    runZoned(body, zoneValues: {_background: true});
Future<T> runForegroundReads<T>(Future<T> Function() body) =>
    runZoned(body, zoneValues: {_background: false});

final requestPriorityProvider = Provider<RequestPriority>((ref) {
  final priority = RequestPriority();
  ref.onDispose(priority.dispose);
  return priority;
});

class _Live {
  _Live(this.owner);
  final RequestPriority owner;
  bool active = true;
}

/// One scheduler per ProviderContainer, also shared by Dio clones and retries.
/// Writes and live projections start immediately. Only subsequent background
/// pages wait; starting another request never cancels work already dispatched.
class RequestPriority {
  RequestPriority({this.fairInterval = const Duration(seconds: 5)});
  final Duration fairInterval;
  static const _slots = 2;
  final _queue = Queue<Completer<bool>>();
  Completer<void>? _idle;
  int _commands = 0;
  int _pages = 0;
  Timer? _fair;
  bool _closed = false;

  bool get _inLive {
    final scope = Zone.current[_live] as _Live?;
    return scope != null && scope.active && identical(scope.owner, this);
  }

  Future<T> runLive<T>(Future<T> Function() body) async {
    _commands++;
    final live = _Live(this);
    try {
      return await runZoned(body, zoneValues: {_live: live});
    } finally {
      live.active = false;
      _commands--;
      _drain();
    }
  }

  /// Call between chunks, outside a transaction. The current live operation
  /// must never wait for itself, even inside runBackgroundReads.
  Future<void> yieldToCommands({Duration? maxWait}) async {
    if (_inLive || _commands == 0 || _closed) return;
    // Not a network slot. An already active page may itself yield before
    // local work, and must not wait behind another page needing that slot.
    final idle = _idle ??= Completer<void>();
    await idle.future.timeout(maxWait != null && maxWait < fairInterval ? maxWait : fairInterval, onTimeout: () {});
  }

  bool _isBackground(RequestOptions options) {
    if (_inLive) return false;
    final zone = Zone.current[_background];
    if (zone == false) return false;
    final explicit = options.extra[backgroundReadExtraKey];
    if (explicit is bool) return explicit;
    if (zone == true) return true;
    final path = options.uri.path.replaceFirst(RegExp(r'/+$'), '');
    return path.endsWith('/sync/incremental') ||
        path.endsWith('/sync/bootstrap') &&
            !options.uri.queryParameters.containsKey('ids');
  }

  /// A cancellation while waiting removes the page without touching any
  /// in-flight operation. The caller checks session ownership at dispatch.
  Future<T> send<T>(
    RequestOptions options,
    Future<void>? cancel,
    Future<T> Function() dispatch,
  ) async {
    final method = options.method.toUpperCase();
    final command = const {'POST', 'PUT', 'PATCH', 'DELETE'}.contains(method);
    final page =
        (method == 'GET' || method == 'HEAD') && _isBackground(options);
    if (_closed || options.cancelToken?.isCancelled == true) {
      throw _cancelled(options);
    }
    if (page && !await _wait(cancel)) throw _cancelled(options);
    if (!page && !command) return dispatch();
    if (command) _commands++;
    var released = false;
    void release() {
      if (released) return;
      released = true;
      if (command) _commands--;
      if (page) _pages--;
      _drain();
    }

    var reading = false;
    try {
      if (_closed || options.cancelToken?.isCancelled == true) {
        throw _cancelled(options);
      }
      cancel?.then((_) => release());
      final result = await dispatch();
      // The IO adapter can return headers long before a large HTTP body.
      // Dio consumes ordinary responses, including on an HTTP error. Raw
      // streams and discarded error bodies need not have a subscriber.
      if (result is ResponseBody &&
          options.responseType != ResponseType.stream &&
          options.receiveDataWhenStatusError) {
        result.stream = _readBody(result.stream, release);
        reading = true;
      }
      return result;
    } finally {
      if (!reading) release();
    }
  }

  Stream<Uint8List> _readBody(
    Stream<Uint8List> stream,
    void Function() release,
  ) async* {
    try {
      yield* stream;
    } finally {
      release();
    }
  }

  DioException _cancelled(RequestOptions options) =>
      options.cancelToken?.cancelError ??
      DioException.requestCancelled(
        requestOptions: options,
        reason: 'Отложенная загрузка отменена',
        stackTrace: StackTrace.current,
      );

  Future<bool> _wait(Future<void>? cancel) {
    final waiter = Completer<bool>();
    _queue.add(waiter);
    _drain();
    if (!waiter.isCompleted) {
      cancel?.then((_) {
        if (_queue.remove(waiter)) {
          waiter.complete(false);
          _drain();
        }
      });
    }
    return waiter.future;
  }

  void _drain({bool fair = false}) {
    if (_closed) return;
    if (_commands == 0) {
      _idle?.complete();
      _idle = null;
    }
    while (_queue.isNotEmpty && _pages < _slots && (_commands == 0 || fair)) {
      _pages++;
      _queue.removeFirst().complete(true);
      fair = false;
    }
    if (_queue.isEmpty || _commands == 0) {
      _fair?.cancel();
      _fair = null;
    } else {
      // A sustained stream of edits must not starve the oldest page.
      _fair ??= Timer(fairInterval, () {
        _fair = null;
        _drain(fair: true);
      });
    }
  }

  void dispose() {
    _closed = true;
    _fair?.cancel();
    _idle?.complete();
    _idle = null;
    while (_queue.isNotEmpty) {
      _queue.removeFirst().complete(false);
    }
  }
}
