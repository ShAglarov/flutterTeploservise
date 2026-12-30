import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'finance_vault_memory.dart'
    if (dart.library.io) 'finance_vault_native.dart';

/// Private local data for one server, organization, user and set of grants.
/// The caller creates a new scope whenever any of those inputs changes.
class FinanceVault {
  FinanceVault({required String scope}) : _store = VaultStore(_scopeId(scope));

  final VaultStore _store;

  static String _scopeId(String scope) {
    if (scope.trim().isEmpty) throw ArgumentError('Не указан владелец данных.');
    return sha256.convert(utf8.encode(scope)).toString();
  }

  // A replacement session may open the same scope before the previous screen
  // has finished saving. Keep all instances in FIFO order, including clear().
  static Future<void> _tail = Future.value();

  // Keep the revision check and the snapshot write together across sessions
  // sharing the same store. Never hold this lock while calling the server.
  static Future<void>? _snapshotTail;

  static Future<T> withSnapshots<T>(Future<T> Function() action) async {
    final prior = _snapshotTail;
    final done = Completer<void>();
    _snapshotTail = done.future;
    try {
      if (prior != null) await prior;
      return await action();
    } finally {
      if (identical(_snapshotTail, done.future)) _snapshotTail = null;
      done.complete();
    }
  }

  Future<T> _run<T>(Future<T> Function() action) {
    final result = _tail.then((_) async {
      try {
        return await action();
      } catch (_) {
        // File paths, plugin diagnostics and JSON fragments are private.
        throw StateError('Не удалось открыть локальные данные финансов.');
      }
    });
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<Map<String, dynamic>?> read(String key) =>
      _run(() => _store.read(key));

  Future<void> write(String key, Map<String, dynamic> value) =>
      _run(() => _store.write(key, value));

  Future<void> remove(String key) => _run(() => _store.remove(key));

  Future<void> clear() => _run(_store.clear);

  Future<List<String>> keys(String prefix) => _run(() => _store.keys(prefix));
}
