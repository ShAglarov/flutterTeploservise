import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../database/offline_identity.dart';
import '../utils/platform_info.dart';
import '../utils/network_errors.dart';
import 'queue_authorization.dart';
import 'request_priority.dart';
import 'realtime_scopes.dart' show networkScopes;
import 'realtime_cursor.dart'
    if (dart.library.js_interop) 'realtime_cursor_web.dart';
import 'tenant_service.dart';

typedef Frame = Map<String, dynamic>;
typedef PriorityRefresh = Future<void> Function(
  Set<String> scopes,
  Map<String, Set<String>> entityIds,
  bool Function() current,
);

enum _HintLane { access, map, incidents, network, billing, other }

class _HintQueue {
  final pending = <String, Set<String>?>{};
  int readers = 0;
}

_HintLane _hintLane(Map effects) {
  // Keep the entire commit together. Slow map reads must not delay a
  // permission change, a cashier refresh or a subsequent incident.
  if (effects.keys.any(const {
    'system', 'all', 'user_permission', 'user', 'organization', 'user_location', 'session_event',
  }.contains)) {
    return _HintLane.access;
  }
  if (effects.containsKey('incident')) return _HintLane.incidents;
  if (effects.keys.any(const {'saved_location', 'boiler_house'}.contains)) return _HintLane.map;
  if (effects.keys.any(networkScopes.contains)) return _HintLane.network;
  if (effects.keys.any(const {'payment_document', 'cashier_operation', 'cashier_shift', 'account'}.contains)) {
    return _HintLane.billing;
  }
  return _HintLane.other;
}

/// Keep long-running operations on the normal HTTP connection, even if the
/// socket negotiated RPC. All of Dio's interceptors still apply.
const httpOnlyExtraKey = 'http_only';

typedef ApplyChanges =
    Future<void> Function(
      Set<String> scopes, {
      required bool recovery,
      required Map<String, Set<String>> entityIds,
      required int? actionHead,
    });

final realtimeTransportProvider = Provider<RealtimeTransport>((ref) {
  final transport = RealtimeTransport(
    () => TenantService.currentOrganizationId,
    currentUser: () => ref.read(offlineIdentityProvider).user,
  );
  ref.onDispose(transport.detach);
  return transport;
});

enum ReplayPhase {
  waiting,
  disabled,
  wrongOrganization,
  subscribed,
  applying,
  catchingUp,
  retrying,
  invalidPage,
}

// Only fixed categories may reach the UI. Exceptions can contain credentials,
// request URLs, or the contents of a failed business operation.
enum ReplayIssue {
  readCursor,
  request,
  gap,
  decode,
  apply,
  access,
  network,
  server,
  saveCursor,
  acknowledge,
}

/// Counts pages for one connection. Multiple changes can share a page.
/// A lost ACK can cause a second delivery without a second local commit.
class ReplayDiagnostics extends ChangeNotifier {
  ReplayPhase _phase = ReplayPhase.waiting;
  ReplayIssue? _issue;
  int _received = 0, _applied = 0, _acknowledged = 0, _retries = 0;
  DateTime? _lastReceived, _lastApplied;
  Duration? _lastApplyTime;

  ReplayPhase get phase => _phase;
  ReplayIssue? get issue => _issue;
  int get received => _received;
  int get applied => _applied;
  int get acknowledged => _acknowledged;
  int get retries => _retries;
  DateTime? get lastReceived => _lastReceived;
  DateTime? get lastApplied => _lastApplied;
  Duration? get lastApplyTime => _lastApplyTime;

  void _report(ReplayPhase phase, [ReplayIssue? issue]) {
    _phase = phase;
    _issue = issue;
    notifyListeners();
  }

  void _reset() {
    _received = _applied = _acknowledged = _retries = 0;
    _lastReceived = _lastApplied = null;
    _lastApplyTime = null;
    _report(ReplayPhase.waiting);
  }
}

/// One negotiated socket shared with Dio. A session owns its requests and cursor.
/// Legacy servers ignore hello and continue to use the original HTTP adapter.
class RealtimeTransport {
  RealtimeTransport(this._currentOrg, {int? Function()? currentUser}) : _currentUser = currentUser;
  final int? Function() _currentOrg;
  final int? Function()? _currentUser;
  final diagnostics = ReplayDiagnostics();
  final _pending = <String, Completer<Frame>>{};
  void Function(Frame)? _send;
  ApplyChanges? _apply;
  PriorityRefresh? _priority;
  final _hints = <_HintLane, _HintQueue>{};
  String? _incomingEpoch;
  int _incomingThrough = 0;
  int _generation = 0;
  String? _origin;
  int? _org;
  int? _uid;
  String _device = '';
  bool _rpc = false;
  bool _replay = false;
  bool _resumed = false;
  bool _headSupported = false;
  bool _confirmed = false;
  bool _waitingForHead = false;
  int _missedHeads = 0;
  int _quietBeats = 0;
  bool _retryHello = true;
  bool _busy = false;
  bool _replayFailed = false;
  Timer? _retry;
  final _jitter = Random();
  int _retryStep = 0;
  String _epoch = '';
  int _after = 0;

  bool _matches(int? org, int? user) => org != null && org == _currentOrg() &&
      user != null && (_currentUser == null || user == _currentUser());
  bool get _current => _matches(_org, _uid);
  bool get replayActive => _resumed && _current && (!_headSupported || _confirmed) && !_replayFailed &&
      diagnostics.phase != ReplayPhase.invalidPage && diagnostics.phase != ReplayPhase.retrying;
  // Four of the server's sixteen RPC slots must remain available for writes.
  bool canRoute(Uri uri, {bool command = false}) =>
      _rpc && _current && _origin == uri.origin && _pending.length < (command ? 16 : 12);

  void bind(ApplyChanges apply, {PriorityRefresh? onPriority}) {
    _apply = apply;
    _priority = onPriority;
    if (_replay) unawaited(resume());
  }

  void open(String url, void Function(Frame) send) {
    detach();
    _origin = Uri.parse(url).origin;
    _send = send;
    _hello();
  }

  void _hello() {
    _send!({
      'type': 'hello',
      'v': 3,
      'platform': AppPlatform.isWeb ? 'web' : AppPlatform.operatingSystem,
    });
  }

  // TCP и ping/pong могут пережить потерю подписки на сервере.
  // Используем существующий heartbeat (15 с). На живом тихом канале
  // сверяем позицию раз в минуту. Пока клиент применяет страницу, не
  // переоткрываем подписку и не отменяем действующую паузу после ошибки.
  void checkSubscription({void Function()? onStalled}) {
    if (_send == null || _apply == null || _busy || _retry != null ||
        _currentOrg() == null || (_uid != null && !_current)) {
      return;
    }
    _quietBeats++;
    if (!_replay) {
      if (_retryHello || _quietBeats >= 4) {
        _retryHello = false;
        _quietBeats = 0;
        _hello();
      }
      return;
    }
    final behind = diagnostics.phase == ReplayPhase.catchingUp;
    if (_headSupported && (_waitingForHead || behind)) {
      _confirmed = false;
      _missedHeads++;
      // Only a peer that explicitly promised confirmations may cause a
      // reconnect. Keep legacy sockets and in-flight RPCs intact.
      if (_missedHeads >= 3 && onStalled != null && _pending.isEmpty) {
        onStalled();
        return;
      }
      if (_missedHeads > 2 && _quietBeats < 4) return;
    }
    if (!_resumed || _waitingForHead || behind || _quietBeats >= 4) {
      unawaited(resume());
    }
  }

  void switchOrganization() {
    final send = _send;
    final origin = _origin;
    if (origin != null && send != null) open(origin, send);
  }

  void detach() {
    ++_generation;
    _hints.clear();
    _incomingEpoch = null;
    _incomingThrough = 0;
    _cancelRetry();
    _send = null;
    _origin = null;
    _rpc = _replay = _resumed = _busy = _replayFailed = false;
    _headSupported = _confirmed = _waitingForHead = false;
    _missedHeads = 0;
    _quietBeats = 0;
    _retryHello = true;
    _epoch = '';
    _after = 0;
    _org = _uid = null;
    diagnostics._reset();
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('WebSocket disconnected'));
      }
    }
    _pending.clear();
  }

  bool handle(Frame frame) {
    if (frame['v'] != 3) return false;
    if (_send == null) return true;
    switch (frame['type']) {
      case 'ready':
        final org = frame['organization_id'];
        final user = frame['user_id'];
        if (org is int && user is int && user > 0 && !_replay) {
          // A delayed reply for a different tenant must not lock out the
          // next valid ready, select a cursor or enable RPC for that user.
          if (!_matches(org, user) || (_uid != null && !_current)) {
            if (_uid == null) diagnostics._report(ReplayPhase.wrongOrganization);
            return true;
          }
          _org = org;
          _uid = user;
          _device = AppPlatform.isWeb
              ? 'tab'
              : frame['device_id']?.toString() ?? 'local';
          _rpc = frame['rpc'] == true;
          _replay = frame['replay'] == true;
          _headSupported = frame['head_supported'] == true;
          if (!_replay) {
            diagnostics._report(ReplayPhase.disabled);
          } else {
            unawaited(resume());
          }
        }
      case 'subscribed':
        final epoch = frame['epoch'];
        final head = frame['head'];
        if (_headSupported && _resumed && _current && _waitingForHead &&
            frame['organization_id'] == _org && frame['user_id'] == _uid &&
            epoch is String && epoch.length <= 32 && head is int && head >= 0) {
          // A head is not an applied page. Only the local commit below
          // can move the durable cursor or acknowledge a change.
          _waitingForHead = false;
          _confirmed = true;
          // On first use the server may already have allocated an epoch
          // for an empty journal. It sends no page in that case.
          final caughtUp = head == _after && (epoch == _epoch || _epoch.isEmpty && head == 0);
          if (caughtUp) {
            _missedHeads = 0;
            // A previous ACK may have failed after the durable write.
            // A matching head confirms the already saved position.
            if (!_busy && diagnostics.issue == ReplayIssue.acknowledge) {
              _cancelRetry();
              _replayFailed = false;
            }
          }
          _quietBeats = 0;
          if (!_busy && !_replayFailed) {
            diagnostics._report(caughtUp ? ReplayPhase.subscribed : ReplayPhase.catchingUp);
          }
        }
      case 'result':
        final pending = _pending.remove(frame['request_id']);
        if (pending != null && !pending.isCompleted) {
          if (_current) {
            pending.complete(frame);
          } else {
            pending.completeError(StateError('Organization changed'));
          }
        }
      case 'priority':
        _notify(frame);
      case 'changes':
        if (_resumed &&
            _current &&
            !_busy &&
            frame['organization_id'] == _org) {
          unawaited(_consume(frame, _generation));
        }
    }
    return true;
  }

  // An optional read hint, never a page. Coalesce successive edits while a
  // read is outstanding. Broad invalidations always win over point IDs.
  void _notify(Frame frame) {
    final effects = frame['effects'];
    final through = frame['through'];
    if (_priority == null || !_resumed || !_current || !_busy ||
        _incomingEpoch == null || frame['epoch'] != _incomingEpoch ||
        frame['organization_id'] != _org || frame['user_id'] != _uid ||
        through is! int || through <= _incomingThrough ||
        effects is! Map || effects.isEmpty || effects.length > 256) {
      return;
    }
    for (final entry in effects.entries) {
      final name = entry.key;
      final raw = entry.value;
      if (name is! String || name.isEmpty || name.length > 96 ||
          raw != null && (raw is! List || !raw.every((id) => id is String))) {
        return;
      }
    }
    _incomingThrough = through;
    final lane = _hintLane(effects);
    final queue = _hints.putIfAbsent(lane, _HintQueue.new);
    final pending = queue.pending;
    for (final entry in effects.entries) {
      final name = entry.key as String;
      if (pending.length >= 256 && !pending.containsKey(name)) continue;
      final raw = entry.value;
      final ids = pending.putIfAbsent(name, () => <String>{});
      if (ids == null) continue;
      if (raw is! List || raw.isEmpty || raw.length > 100) {
        pending[name] = null;
      } else {
        ids.addAll(raw.cast<String>());
        if (ids.length > 100) pending[name] = null;
      }
    }
    // A billing reader can already have notified the screen while it still
    // owns the pending cache eviction. Allow one coalesced follow-up to join
    // that eviction. Both take from the same bounded buffer before yielding.
    final limit = lane == _HintLane.billing ? 2 : 1;
    if (queue.readers < limit) {
      unawaited(_drainHints(_generation, lane, queue));
    }
  }

  Future<void> _drainHints(int generation, _HintLane lane, _HintQueue queue) async {
    final pending = queue.pending;
    bool current() => generation == _generation && _current;
    queue.readers++;
    try {
      if (queue.readers > 1) await Future<void>.value();
      while (current() && pending.isNotEmpty && _priority != null) {
        final scopes = pending.keys.toSet();
        final ids = <String, Set<String>>{
          for (final item in pending.entries)
            if (item.value != null) item.key: item.value!,
        };
        pending.clear();
        try {
          await _priority!(scopes, ids, current);
        } catch (_) {
          // The ordered journal still owns this change and its retry.
          // Do not advance its cursor or disconnect the RPC channel.
        }
      }
    } finally {
      queue.readers--;
      if (queue.readers == 0 && generation == _generation) _hints.remove(lane);
    }
  }

  String get _key => 'committed.v3.$_origin.$_org.$_uid.$_device';

  void _cancelRetry() {
    _retry?.cancel();
    _retry = null;
    _retryStep = 0;
  }

  void _retryReplay(
    ReplayIssue issue, {
    ReplayPhase phase = ReplayPhase.retrying,
  }) {
    _replayFailed = true;
    diagnostics._report(phase, issue);
    if (_retry != null || !_current || !_replay) return;
    final generation = _generation;
    // После общего обрыва клиенты не должны одновременно запрашивать архивы.
    final baseMs = 80 << _retryStep;
    final delay = Duration(milliseconds: baseMs + _jitter.nextInt(baseMs ~/ 4));
    if (_retryStep < 7) _retryStep++;
    _retry = Timer(delay, () {
      _retry = null;
      // Resume from the last durable position. Do not acknowledge a
      // partially applied page or wait for the server's lost-ACK timeout.
      if (generation == _generation && _current && _replayFailed) {
        unawaited(resume());
      }
    });
  }

  Future<void> resume() async {
    if (_send == null || _busy || _apply == null) return;
    if (!_replay) {
      if (_currentOrg() != null && (_uid == null || _current)) _hello();
      return;
    }
    if (!_current) return;
    // A foreground resume supersedes the pending timer, without resetting
    // backoff until a page has actually committed.
    _retry?.cancel();
    _retry = null;
    final generation = _generation;
    _busy = true;
    var stage = ReplayIssue.readCursor;
    try {
      if (!_resumed) {
        final stored = await readCursor(_key);
        if (generation != _generation || !_current) return;
        if (stored != null) {
          try {
            final cursor = jsonDecode(stored);
            if (cursor is Map &&
                cursor['epoch'] is String &&
                cursor['after'] is int &&
                cursor['after'] >= 0 &&
                cursor['epoch'].length <= 32) {
              _epoch = cursor['epoch'];
              _after = cursor['after'];
            }
          } on FormatException {
            // Missing or corrupt cursor is equivalent to a fresh installation.
          }
        }
      }
      _resumed = true;
      stage = ReplayIssue.request;
      _sendResume();
      if (_replayFailed) {
        diagnostics._retries++;
        diagnostics._report(ReplayPhase.retrying, diagnostics.issue);
      } else {
        diagnostics._report(_headSupported && !_confirmed
            ? ReplayPhase.waiting : ReplayPhase.subscribed);
      }
    } catch (_) {
      if (generation == _generation) {
        _resumed = false;
        _retryReplay(stage);
      }
    } finally {
      if (generation == _generation) _busy = false;
    }
  }

  void _sendResume() {
    _waitingForHead = _headSupported;
    _quietBeats = 0;
    _send!({
      'type': 'resume',
      'v': 3,
      'epoch': _epoch,
      'after': _after,
      'include_cursor': true,
      if (_priority != null) 'include_priority': true,
      if (_headSupported) 'include_head': true,
    });
  }

  void _ack() {
    _send!({
      'type': 'applied',
      'v': 3,
      'epoch': _epoch,
      'applied_through': _after,
    });
    diagnostics._acknowledged++;
    _missedHeads = 0;
    _confirmed = true;
    _waitingForHead = false;
    _quietBeats = 0;
  }

  Future<void> _consume(Frame frame, int generation) async {
    final epoch = frame['epoch'];
    final after = frame['after'];
    final through = frame['through'];
    final head = frame['head'];
    final reset = frame['reset'] == true;
    final effects = frame['effects'];
    if (epoch is! String ||
        epoch.length > 32 ||
        after is! int ||
        after < 0 ||
        through is! int ||
        head is! int ||
        through < 0 ||
        (!reset && after > through) ||
        through > head ||
        effects is! Map) {
      _retryReplay(ReplayIssue.decode, phase: ReplayPhase.invalidPage);
      return;
    }
    diagnostics._received++;
    diagnostics._lastReceived = DateTime.now().toUtc();
    final elapsed = Stopwatch()..start();
    _busy = true;
    var stage = ReplayIssue.decode;
    final next = through < head
        ? ReplayPhase.catchingUp
        : ReplayPhase.subscribed;
    try {
      if (_epoch == epoch && through == _after && after != _after) {
        stage = ReplayIssue.acknowledge;
        _ack(); // ACK may have been lost after local commit.
        _cancelRetry();
        _replayFailed = false;
        diagnostics._report(next);
        return;
      }
      if (after != _after ||
          (!reset &&
              ((_epoch.isNotEmpty && epoch != _epoch) || through <= _after))) {
        stage = ReplayIssue.request;
        _sendResume();
        diagnostics._retries++;
        diagnostics._report(ReplayPhase.retrying, ReplayIssue.gap);
        return;
      }
      final ids = <String, Set<String>>{};
      for (final entry in effects.entries) {
        if (entry.value != null) {
          ids[entry.key as String] = (entry.value as List)
              .cast<String>()
              .toSet();
        }
      }
      final cursor = frame['last_action_id'];
      _incomingEpoch = epoch;
      _incomingThrough = through;
      stage = ReplayIssue.apply;
      diagnostics._report(ReplayPhase.applying);
      await _apply!(
        reset ? {'system'} : effects.keys.cast<String>().toSet(),
        recovery: reset || frame['recovery'] == true,
        entityIds: ids,
        actionHead:
            frame['bootstrap_ids'] == true && cursor is int && cursor >= 0
            ? cursor
            : null,
      );
      if (generation != _generation || !_current) return;
      stage = ReplayIssue.saveCursor;
      final stored = await saveCursor(
        _key,
        jsonEncode({'epoch': epoch, 'after': through}),
      );
      if (generation != _generation || !_current) return;
      if (!stored) {
        _retryReplay(stage);
        return;
      }
      _cancelRetry();
      _replayFailed = false;
      _epoch = epoch;
      _after = through;
      diagnostics._applied++;
      diagnostics._lastApplied = DateTime.now().toUtc();
      diagnostics._lastApplyTime = elapsed.elapsed;
      stage = ReplayIssue.acknowledge;
      _ack();
      diagnostics._report(next);
    } catch (error) {
      if (generation != _generation) return;
      if (stage == ReplayIssue.apply && error is DioException) {
        stage = switch (error.response?.statusCode) {
          401 || 403 => ReplayIssue.access,
          null => ReplayIssue.network,
          _ => ReplayIssue.server,
        };
      }
      _retryReplay(stage);
    } finally {
      if (generation == _generation) {
        _busy = false;
        _incomingEpoch = null;
      }
    }
  }

  Future<Frame> request(
    Frame frame,
    Duration timeout,
    Future<void>? cancel,
  ) async {
    final id = const Uuid().v4();
    final completer = Completer<Frame>();
    _pending[id] = completer;
    try {
      cancel?.then((_) {
        if (_pending.remove(id) != null) {
          completer.completeError(StateError('Cancelled'));
        }
      });
      _send!({...frame, 'request_id': id, 'v': 3});
      return await completer.future.timeout(timeout);
    } finally {
      _pending.remove(id);
    }
  }
}

/// Uses Dio's already transformed bytes. This keeps authentication, retry,
/// offline cache, JSON decoding and optimistic concurrency in the same pipeline.
class RealtimeAdapter implements HttpClientAdapter {
  RealtimeAdapter(this._http, this._socket, {RequestPriority? priority, this.sessionKey})
      : _priority = priority ?? RequestPriority(), _ownsPriority = priority == null;
  final HttpClientAdapter _http;
  final RealtimeTransport _socket;
  final RequestPriority _priority;
  final bool _ownsPriority;
  final Object? Function(RequestOptions options)? sessionKey;
  bool _closed = false;
  static const _limit = 1024 * 1024;
  static const _headers = {
    'authorization',
    'x-device-id',
    'x-request-id',
    'content-type',
    'content-length',
    'accept',
    'idempotency-key',
    'x-offline-write',
    'if-match',
    'if-unmodified-since',
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final owner = sessionKey?.call(options);
    void checkSession() {
      if (_closed || sessionKey != null && (owner == null || owner != sessionKey!(options))) {
        throw DioException.requestCancelled(
          requestOptions: options, reason: 'Сессия изменилась', stackTrace: StackTrace.current,
        );
      }
      ensureDeliveryCurrent(options);
    }

    return _priority.send(options, cancelFuture, () =>
        _dispatch(options, requestStream, cancelFuture, checkSession));
  }

  Future<ResponseBody> _dispatch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
    void Function() checkSession,
  ) async {
    final uri = options.uri;
    final query = options.method == 'GET';
    final headers = options.headers.map((k, v) => MapEntry(k.toLowerCase(), v));
    final auth = headers['authorization'];
    final length = int.tryParse('${headers['content-length']}');
    Future<ResponseBody> http() {
      // Включая переход с WS после явного отказа до выполнения команды.
      checkSession();
      return _http.fetch(options, requestStream, cancelFuture);
    }
    if (options.extra[httpOnlyExtraKey] == true ||
        !_socket.canRoute(uri, command: !query) ||
        !uri.path.startsWith('/api/v1/') ||
        uri.path.startsWith('/api/v1/auth/') ||
        uri.path.contains('/password') ||
        options.responseType != ResponseType.json ||
        auth is! String ||
        !auth.startsWith('Bearer ') ||
        headers.keys.any((k) => !_headers.contains(k)) ||
        !const {
          'GET',
          'POST',
          'PUT',
          'PATCH',
          'DELETE',
        }.contains(options.method) ||
        (requestStream != null &&
            (query ||
                length == null ||
                length > _limit ||
                options.contentType?.split(';').first != 'application/json'))) {
      return http();
    }
    final session = _socket._generation;
    String body = '';
    if (requestStream != null) {
      final buffer = BytesBuilder(copy: false);
      await for (final bytes in requestStream) {
        buffer.add(bytes);
      }
      final bytes = buffer.takeBytes();
      requestStream = Stream.value(bytes);
      if (bytes.length > _limit) return http();
      body = utf8.decode(bytes);
    }
    try {
      if (session != _socket._generation || !_socket._current) {
        throw StateError('Session changed');
      }
      if (options.cancelToken?.isCancelled == true) {
        throw options.cancelToken!.cancelError!;
      }
      // Чтение requestStream могло пережить разрешение на отправку.
      checkSession();
      // Reading the request stream can yield to another command. Only
      // before dispatch is it safe to fall back using the buffered bytes.
      if (!query && !_socket.canRoute(uri, command: true)) return http();
      if (!query) options.extra[wsCommandSentKey] = true;
      final frame = await _socket.request(
        {
          'type': query ? 'query' : 'command',
          'method': options.method,
          'path': uri.path,
          'query': uri.query,
          'body': body,
          'authorization': auth,
          if (!query)
            'command_id':
                headers['idempotency-key'] ??
                options.extra.putIfAbsent(
                  'wsCommandId',
                  () => const Uuid().v4(),
                ),
          if (!query && headers['x-offline-write'] == '1')
            'x-offline-write': '1',
          for (final k in ['if-match', 'if-unmodified-since', 'x-request-id'])
            if (headers[k] != null) k: headers[k],
        },
        options.receiveTimeout ?? const Duration(seconds: 30),
        cancelFuture,
      );
      if (session != _socket._generation || !_socket._current) {
        throw StateError('Session changed');
      }
      // Only a pre-dispatch refusal permits falling back to HTTP for a write.
      if (frame['unsupported'] == true) {
        options.extra.remove(wsCommandSentKey);
        return http();
      }
      final responseHeaders = (frame['headers'] as Map? ?? {})
          .map<String, List<String>>(
            (key, value) =>
                MapEntry(key.toString().toLowerCase(), [value.toString()]),
          );
      return ResponseBody.fromString(
        frame['body'] as String? ?? '',
        frame['status'] as int,
        headers: responseHeaders,
      );
    } on DioException {
      rethrow;
    } on TimeoutException {
      throw DioException.receiveTimeout(
        timeout: options.receiveTimeout ?? const Duration(seconds: 30),
        requestOptions: options,
      );
    } catch (error) {
      if (options.cancelToken?.isCancelled == true) {
        throw options.cancelToken!.cancelError!;
      }
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'WebSocket interrupted',
        error: error,
      );
    }
  }

  @override
  void close({bool force = false}) {
    _closed = true;
    if (_ownsPriority) _priority.dispose();
    _http.close(force: force);
  }
}
