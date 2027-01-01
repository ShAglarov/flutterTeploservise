import 'dart:convert';

import 'package:drift/drift.dart' show Variable;
import 'package:uuid/uuid.dart';

import 'offline_cache_store.dart';

/// Private to one download and one SQLite writer connection. Readers still
/// see the previous complete snapshot while the incoming pages are staged.
class AccountSnapshotStage {
  AccountSnapshotStage(this._store);
  final OfflineCacheStore _store;
  final _table = 'temp.accounts_${const Uuid().v4().replaceAll('-', '')}';
  static const _collection = OfflineCollections.account;
  // Four parameters per row, including when SQLite allows only 999.
  static const _chunk = 200;
  final _staging = Stopwatch();
  int get stagingMs => _staging.elapsedMilliseconds;

  Future<void> create() => _store.database.customStatement(
    'CREATE TABLE $_table (record_id TEXT PRIMARY KEY, parent_id INTEGER, '
    'body TEXT NOT NULL, saved_at INTEGER NOT NULL) WITHOUT ROWID',
  );

  Future<void> drop() =>
      _store.database.customStatement('DROP TABLE IF EXISTS $_table');

  Future<void> add(List<OfflineRecord> rows) async {
    _staging.start();
    final savedAt = Variable.withDateTime(DateTime.now());
    for (var start = 0; start < rows.length; start += _chunk) {
      final end = (start + _chunk).clamp(0, rows.length);
      final values = <Variable>[];
      for (var i = start; i < end; i++) {
        final row = rows[i];
        values.addAll([
          Variable.withString(row.id),
          Variable<int>(row.parentId),
          Variable.withString(jsonEncode(row.json)),
          savedAt,
        ]);
      }
      final tuples = List.filled(end - start, '(?,?,?,?)').join(',');
      await _store.database.customUpdate(
        'INSERT INTO $_table (record_id,parent_id,body,saved_at) VALUES $tuples',
        variables: values,
      );
    }
    _staging.stop();
  }

  /// Always called inside saveIfCurrent, in the same transaction as the
  /// revision. Native read-pool connections cannot see this TEMP table.
  Future<void> publish(int expected, Set<int> pending) async {
    final db = _store.database;
    final size = await db
        .customSelect('SELECT COUNT(*) AS n FROM $_table')
        .getSingle();
    if (size.read<int>('n') != expected) {
      throw StateError('Неполный снимок лицевых счетов');
    }
    final dirty = {...pending, ...await _store.pendingMutationIds(_collection)};
    final skip = dirty.isEmpty
        ? ''
        : ' AND record_id NOT IN (SELECT value FROM json_each(?))';
    final args = [
      Variable.withString(_collection),
      if (dirty.isNotEmpty)
        Variable.withString(jsonEncode(dirty.map((id) => '$id').toList())),
    ];
    // Keep provisional IDs and unsynced operations, including local deletes.
    await db.customUpdate(
      "DELETE FROM cached_records WHERE collection = ? AND record_id NOT LIKE '-%' "
      "AND record_id NOT IN (SELECT record_id FROM $_table)$skip",
      variables: args,
      updates: {db.cachedRecords},
    );
    // Identical rows retain their write timestamp and both index entries.
    // markWarmed below records the freshness of the whole snapshot.
    await db.customUpdate(
      'INSERT INTO cached_records(collection,record_id,parent_id,body,saved_at) '
      'SELECT ?,record_id,parent_id,body,saved_at FROM $_table WHERE 1$skip '
      'ON CONFLICT(collection,record_id) DO UPDATE SET '
      'body=excluded.body,parent_id=excluded.parent_id,saved_at=excluded.saved_at '
      'WHERE cached_records.parent_id IS NOT excluded.parent_id OR '
      'cached_records.body IS NOT excluded.body',
      variables: args,
      updates: {db.cachedRecords},
    );
    await _store.markWarmed('accounts');
  }
}
