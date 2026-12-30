part of 'finance_api.dart';

/// A local save is never an acknowledgement of a payment.
class FinanceOfflineException implements Exception {
  const FinanceOfflineException(this.message, {this.saved = false});
  final String message;
  final bool saved;
  @override
  String toString() => message;
}

String _hash(String text) => sha256.convert(utf8.encode(text)).toString();

Object? _ordered(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((e) => e as String).toList()..sort();
    return {for (final k in keys) k: _ordered(value[k])};
  }
  if (value is List) return value.map(_ordered).toList();
  return value;
}

class _LocalFinance extends FinanceSync {
  _LocalFinance(
    this.api,
    this.vault,
    this.drafts,
    this.org,
    this._noNetwork,
    this.checkRights,
    this.canRead,
    this.canEdit,
  ) {
    _live = FinanceLive(
      fetch: _poll,
      onChanged: () => unawaited(_refresh()),
      onConnection: (ok) {
        _liveDisconnected = !ok;
        _connection(ok);
      },
      onDenied: _deny,
    );
    _live.setOffline(_noNetwork);
    queue = _PendingFinance(this);
  }
  final FinanceApi api;
  final FinanceVault vault;
  final FinanceVault drafts;
  final int org;
  final bool Function()? canRead;
  final bool Function()? canEdit;
  void _allowLocal({bool edit = false}) {
    _guard();
    if (canRead?.call() == false ||
        (edit && offline && canEdit?.call() == false)) {
      throw const FinanceOfflineException(
        'Нет разрешения на эту операцию без сети.',
      );
    }
  }

  final Future<void> Function() checkRights;
  late final FinanceLive _live;
  late final _PendingFinance queue;
  CancelToken? _pollToken;
  bool _noNetwork;
  bool _unreachable = false;
  bool _liveDisconnected = false;
  bool _disposed = false;
  bool _started = false;
  bool _blocked = false;
  int _revision = 0;
  int _readSerial = 0;
  final _reading = <String, int>{};
  final _stale = <String, DateTime>{};
  final _served = <String>{};
  String? _serverRevision;
  Timer? _noticeTimer;

  @override
  bool get offline => _noNetwork || _unreachable;
  @override
  int get pending => queue.count;
  @override
  bool get denied => _blocked;
  @override
  DateTime? get snapshotTime => _stale.isEmpty
      ? null
      : _stale.values.reduce((a, b) => a.isBefore(b) ? a : b);

  void _guard() {
    api._checkSession();
    if (_blocked || _disposed) throw const _SessionChanged();
  }

  void notify() {
    if (_disposed || _noticeTimer != null) return;
    _noticeTimer = Timer(Duration.zero, () {
      _noticeTimer = null;
      if (!_disposed) notifyListeners();
    });
  }

  void _start() {
    _guard();
    if (_started) return;
    _started = true;
    _live.start();
    unawaited(queue.refreshCount());
  }

  void network(bool noNetwork) {
    if (_disposed || _noNetwork == noNetwork) return;
    _noNetwork = noNetwork;
    _live.setOffline(noNetwork);
    if (noNetwork) _pollToken?.cancel();
    notify();
  }

  Future<dynamic> _poll(String? since, int wait) async {
    _guard();
    final token = _pollToken = CancelToken();
    try {
      final result = await api._remote(
        'GET',
        '/changes',
        query: {'since': ?since, 'wait': wait},
        cancellation: token,
      );
      if (!token.isCancelled &&
          !_disposed &&
          !_blocked &&
          !_noNetwork &&
          result is Map &&
          result['revision'] is String &&
          result['changed'] is bool) {
        _serverRevision = result['revision'] as String;
        if (_unreachable && !_liveDisconnected) {
          _connection(true);
          if (result['changed'] == false) unawaited(_refresh());
        }
      }
      return result;
    } finally {
      if (identical(_pollToken, token)) _pollToken = null;
    }
  }

  void _connection(bool online) {
    if (_disposed) return;
    _unreachable = !online;
    if (!online) _serverRevision = null;
    notify();
  }

  void _deny() {
    if (_blocked || _disposed) return;
    _blocked = true;
    _live.close();
    _revision++;
    _serverRevision = null;
    _stale.clear();
    for (final token in api._pending.toList()) {
      token.cancel();
    }
    unawaited(vault.clear().catchError((Object _) {}));
    if (!identical(vault, drafts)) {
      unawaited(drafts.clear().catchError((Object _) {}));
    }
    unawaited(checkRights().catchError((Object _) {}));
    notify();
    changed();
  }

  Future<void> _refresh() async {
    if (_disposed || _blocked) return;
    _revision++;
    _served.clear();
    try {
      await checkRights();
    } catch (_) {}
    if (_disposed || _blocked) return;
    _stale.clear();
    notify();
    changed();
  }

  @override
  void reconnect() {
    if (_disposed || _blocked || _noNetwork) return;
    _start();
    _live.setOffline(true);
    _pollToken?.cancel();
    _live.setOffline(false);
  }

  @override
  void openQueue(BuildContext context) {
    _guard();
    if (offline && canRead?.call() == false) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FinanceQueue(
          api: api,
          load: queue.load,
          submit: queue.submit,
          discard: queue.discard,
        ),
      ),
    );
  }

  @override
  Future<Map<String, dynamic>?> readDraft(String key) async {
    _guard();
    if (offline) _allowLocal();
    final data = await drafts.read('ui/$key');
    _guard();
    return data;
  }

  @override
  Future<void> saveDraft(String key, Map<String, dynamic> value) async {
    _guard();
    if (offline) _allowLocal(edit: true);
    await drafts.write('ui/$key', value);
    _guard();
  }

  @override
  Future<void> deleteDraft(String key) async {
    _guard();
    if (offline) _allowLocal(edit: true);
    await drafts.remove('ui/$key');
  }

  bool _fallback(Object e) =>
      isNetworkError(e) ||
      e is DioException &&
          e.requestOptions.extra[offlineShortCircuitExtraKey] == true;

  // A stale answer may never acknowledge an uncertain payment or an export.
  bool _cacheable(String path, Map<String, dynamic>? query) =>
      !_needsOnlineConfirmation(path) &&
      !path.startsWith('/journal/results/') &&
      !path.contains('/operation/') &&
      !path.contains('/export') &&
      !path.contains('/requests/') &&
      !(query?.keys.any(
            (k) =>
                const {'request_key', 'request_id', 'by_request'}.contains(k),
          ) ??
          false);

  Future<dynamic> request(
    String method,
    String path,
    Object? data,
    Map<String, dynamic>? query,
    bool download,
  ) async {
    _start();
    if (method != 'GET') {
      if (offline) return queue.save(method, path, data);
      try {
        final response = await api._remote(
          method,
          path,
          data: data,
          query: query,
        );
        _guard();
        _revision++;
        _served.clear();
        _serverRevision = null;
        return response;
      } on DioException catch (e) {
        _guard();
        if (e.requestOptions.extra[offlineShortCircuitExtraKey] == true) {
          return queue.save(method, path, data);
        }
        // Once transport has started the server may have committed the write.
        // Leave verification to the original screen and its stable request ID.
        if (_fallback(e)) _connection(false);
        if (e.response?.statusCode == 401) _deny();
        rethrow;
      }
    }
    if (download || !_cacheable(path, query)) {
      if (_noNetwork) {
        throw const FinanceOfflineException(
          'Нужна связь с сервером для подтверждения результата или получения файла.',
        );
      }
      return api._remote(method, path, query: query, download: download);
    }
    final key = 'get/${_hash(jsonEncode([path, _ordered(query ?? {})]))}';
    if (_noNetwork) return _readOffline(key);
    // Reuse a verified list immediately, then revalidate. Mutation
    // prerequisites and individual forms always fetch fresh versions online.
    final preview = const {
      '/journal/overview',
      '/journal/entries',
      '/purchases',
      '/tasks',
      '/payroll/cards',
      '/bank',
      '/reports',
      '/activity',
    }.contains(path);
    if (canRead?.call() != false &&
        preview &&
        _serverRevision != null &&
        _served.add(key)) {
      final cached = await _snapshot(key);
      _guard();
      if (cached != null &&
          cached['revision'] == _serverRevision &&
          _serverRevision != null) {
        unawaited(_revalidate(path, query, key, cached));
        return cached['value'];
      }
    }
    try {
      return await _fetch(path, query, key);
    } catch (e) {
      _guard();
      if (!_fallback(e)) rethrow;
      _connection(false);
      return _readOffline(key);
    }
  }

  Future<void> _revalidate(
    String path,
    Map<String, dynamic>? query,
    String key,
    Map<String, dynamic> cached,
  ) async {
    final revision = _revision;
    try {
      final actual = await _fetch(path, query, key);
      if (!_disposed &&
          revision == _revision &&
          jsonEncode(actual) != jsonEncode(cached['value'])) {
        changed();
      }
    } catch (e) {
      if (_disposed || _blocked) return;
      if (_fallback(e)) {
        _connection(false);
        _stale[key] = DateTime.parse(cached['time']);
      } else {
        changed();
      }
    }
  }

  Future<dynamic> _fetch(
    String path,
    Map<String, dynamic>? query,
    String key,
  ) async {
    _guard();
    final serial = _reading[key] = ++_readSerial;
    final generation = _revision;
    final cursor = _serverRevision;
    try {
      final value = await api._remote('GET', path, query: query);
      _guard();
      if (_stale.remove(key) != null || _unreachable) {
        _unreachable = false;
        notify();
      }
      if (_reading[key] == serial &&
          generation == _revision &&
          (value is Map || value is List)) {
        try {
          await vault.write(key, {
            'value': value,
            'revision': cursor,
            'time': DateTime.now().toUtc().toIso8601String(),
          });
        } catch (_) {
          // A verified online response remains usable if local storage is locked.
          try {
            await vault.remove(key);
          } catch (_) {}
        }
      }
      _guard();
      return value;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 401 || (code == 403 && path == '/context')) {
        _deny();
      } else if (code == 403 || code == 404) {
        try {
          await vault.remove(key);
        } catch (_) {}
      }
      rethrow;
    } finally {
      if (_reading[key] == serial) _reading.remove(key);
    }
  }

  Future<Map<String, dynamic>?> _snapshot(String key) async {
    Map<String, dynamic>? cached;
    try {
      cached = await vault.read(key);
    } catch (_) {
      return null;
    }
    _guard();
    final time = DateTime.tryParse(cached?['time']?.toString() ?? '');
    if (time == null || cached?['value'] == null) return null;
    final age = DateTime.now().toUtc().difference(time);
    if (age.isNegative || age > const Duration(hours: 24)) return null;
    return cached;
  }

  Future<dynamic> _readOffline(String key) async {
    _allowLocal();
    final cached = await _snapshot(key);
    _allowLocal();
    if (cached == null) {
      throw const FinanceOfflineException(
        'Нет свежей копии на этом устройстве. Для первой загрузки или сверки данных нужна связь с сервером.',
      );
    }
    _stale[key] = DateTime.parse(cached['time']);
    notify();
    return cached['value'];
  }

  @override
  void dispose() {
    _disposed = true;
    _noticeTimer?.cancel();
    _live.close();
    _pollToken?.cancel();
    super.dispose();
  }
}

// Approval, closing and unconfirmed forecasts require a fresh server response.
// Match path components so older endpoints keep their original draft behaviour.
bool _needsOnlineConfirmation(String path) =>
    const [
      '/calendar',
      '/journal/periods',
      '/annual/bundles',
      '/activity/versions',
      '/tasks/obligations',
      '/reports/rso',
      '/bank/day',
      '/purchases/budgets',
    ].any((root) => path == root || path.startsWith('$root/')) ||
    (path.startsWith('/payroll/') && path.split('/').contains('obligations'));
