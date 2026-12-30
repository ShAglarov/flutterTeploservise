import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../models/permission_key.dart';
import '../repositories/offline_accounts.dart';
import '../services/base_api_service.dart';
import '../services/list_revalidation.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/tenant_service.dart';
import '../utils/directory_search.dart';

// The dialog lives in a separate route. A different login (including another
// login by the same operator) must never inherit its lookup or pending choice.
typedef NoticeAccountScope = ({
  OfflineIdentity owner,
  int session,
  Dio dio,
  bool allowed,
  OfflineAccounts? local,
});

final _scopeProvider = Provider.autoDispose<NoticeAccountScope>((ref) {
  final rights = ref.watch(permissionStateProvider);
  final owner = ref.watch(offlineIdentityProvider);
  final allowed = rights.isLoaded &&
      rights.hasPermission(PermissionKey.accountRead) &&
      rights.hasPermission(PermissionKey.accountCreate);
  return (
    owner: owner,
    session: ref.watch(tenantSessionProvider),
    dio: ref.watch(dioProvider),
    allowed: allowed,
    local: allowed && owner.user != null ? ref.watch(offlineAccountsProvider) : null,
  );
});

// A route instance owns one subscription even while a modal route covers it.
// Invalidation revokes the old dialog before the new scope starts reading.
final noticeAccountsProvider = Provider.autoDispose.family<NoticeAccounts, Object>((ref, _) {
  final scope = ref.watch(_scopeProvider);
  final directory = NoticeAccounts(
    scope, () => ref.mounted && scope == ref.read(_scopeProvider),
  );
  ref.onDispose(directory._close);
  return directory..start();
});

class NoticeAccountsPage {
  final List<DirectoryRow> rows;
  final List<DirectoryRow> _serverRows;
  final int _offset;
  final bool more;
  final bool stalled;

  const NoticeAccountsPage(this.rows, this._serverRows, this._offset, this.more, this.stalled);
}

/// The screen owns the first page. Searches and appends use the same local
/// overlay but never publish their results as the next dialog's first page.
class NoticeAccounts extends ChangeNotifier {
  NoticeAccounts(this.scope, this._current);

  static const _limit = 200;
  final NoticeAccountScope scope;
  final bool Function() _current;
  final _deleted = <int>{};
  Set<int> _changedIds = const {};
  StreamSubscription<Set<int>>? _changes;
  ListRevalidation? _background;
  bool _closed = false;
  int _revision = 0;
  NoticeAccountsPage? _page;
  Completer<void>? _pending;

  bool get active => !_closed && scope.allowed && _current();
  int get revision => _revision;
  NoticeAccountsPage? get page => _page;
  bool get loading => _pending != null;
  Future<void>? get ready => _pending?.future;
  bool deleted(int id) => _deleted.contains(id);

  void start() {
    if (!active) return;
    _changes = scope.local?.watchChanges().listen((ids) {
      if (ids.isNotEmpty) refresh(changed: ids);
    }, onError: (Object _) {
      if (active) _fail();
    });
    refresh();
  }

  void _invalidate() {
    ++_revision;
    _page = null;
    _pending ??= Completer<void>();
    notifyListeners();
  }

  void _finish(NoticeAccountsPage? value) {
    _page = value;
    _pending?.complete();
    _pending = null;
    notifyListeners();
  }

  void _fail() {
    ++_revision;
    _background?.cancel();
    _finish(null);
  }

  Future<void> refresh({
    List<RealtimeDomainEvent> events = const [],
    Set<int> changed = const {},
  }) async {
    if (!active) return;
    _changedIds = changed;
    for (final event in events) {
      if (event.entityType != 'account') continue;
      final ids = [
        event.entityIdInt ?? event.entityId ?? event.entityData?['id'],
        ...?event.affectedIds,
      ].map((id) => int.tryParse('$id')).whereType<int>().where((id) => id != 0);
      if (event.action == RealtimeAction.delete) {
        _deleted.addAll(ids);
      } else if (event.action == RealtimeAction.restore || event.action == RealtimeAction.create) {
        _deleted.removeAll(ids);
      }
    }
    _background?.cancel();
    final updates = _background = ListRevalidation();
    _invalidate();
    final version = revision;
    try {
      final result = await scope.dio.get('/accounts/',
          queryParameters: const {'limit': _limit}, options: updates.options());
      if (!active || version != revision) return;
      final first = await _parse(result, '');
      if (!active || version != revision) return;
      _finish(first);
      updates.listen((fresh) async {
        if (!active || version != revision) return;
        _invalidate();
        final newer = revision;
        try {
          final page = await _parse(fresh, '');
          if (active && newer == revision) _finish(page);
        } catch (_) {
          if (active && newer == revision) _fail();
        }
      });
    } catch (_) {
      if (active && version == revision) _fail();
    }
  }

  Future<NoticeAccountsPage> search(String query, {NoticeAccountsPage? previous}) async {
    if (!active) throw StateError('Сеанс завершён');
    final response = await scope.dio.get('/accounts/', queryParameters: {
      if (query.isNotEmpty) 'search': query,
      'skip': previous?._offset ?? 0,
      'limit': _limit,
    });
    if (!active) throw StateError('Сеанс завершён');
    return _parse(response, query, previous);
  }

  Future<NoticeAccountsPage> _parse(Response response, String query, [NoticeAccountsPage? previous]) async {
    if (response.statusCode != 200 || response.data is! List) {
      throw const FormatException('Ожидался список лицевых счетов');
    }
    final raw = (response.data as List).cast<DirectoryRow>();
    final byId = <int, DirectoryRow>{
      for (final row in previous?._serverRows ?? const <DirectoryRow>[]) row['id'] as int: row,
    };
    final before = byId.length;
    for (final row in raw) {
      final id = row['id'];
      if (id is int && id != 0) byId[id] = row;
    }
    // Count server positions, including repeated rows. Pending local records
    // and deduplication can both change the visible length.
    final offset = (previous?._offset ?? 0) + raw.length;
    final server = byId.values.toList();
    final rows = await _merge(server, query);
    final full = raw.length >= _limit;
    return NoticeAccountsPage(rows, server, offset, full && byId.length > before, full && byId.length == before);
  }

  Future<List<DirectoryRow>> _merge(List<DirectoryRow> rows, String query) async {
    final local = scope.local;
    final visible = local == null ? rows : await local.mergePage(rows, search: query, changedIds: _changedIds);
    return visible.where((row) => !_deleted.contains(row['id'])).toList();
  }

  Future<int?> resolve(int id) async {
    if (!active || id == 0 || deleted(id)) return null;
    if (id > 0) return id;
    return scope.local?.resolveId(id);
  }

  /// Absence on a partial page or after a rename is not proof of deletion.
  /// The ID lookup is independent of the current search.
  Future<DirectoryRow?> currentRow(int id, {required bool remote}) async {
    if (!active || deleted(id)) return null;
    final first = page;
    if (first == null) throw StateError('Список обновляется');
    final match = first.rows.where((row) => row['id'] == id).firstOrNull;
    if (!remote && !first.more && !first.stalled) return match;
    final response = await scope.dio.get('/accounts/$id');
    if (!active || deleted(id)) return null;
    if (response.statusCode == 404) return null;
    final row = response.data;
    if (response.statusCode != 200 || row is! DirectoryRow || row['id'] != id) {
      throw const FormatException('Не удалось сверить лицевой счёт');
    }
    final merged = await _merge([row], '');
    return merged.where((entry) => entry['id'] == id).firstOrNull;
  }

  void _close() {
    _closed = true;
    _changes?.cancel();
    _background?.cancel();
    _pending?.complete();
    _pending = null;
    _page = null;
    // Widget listeners must not rebuild synchronously while Riverpod is
    // disposing the previous session during a frame.
    scheduleMicrotask(() {
      notifyListeners();
      dispose();
    });
  }
}
