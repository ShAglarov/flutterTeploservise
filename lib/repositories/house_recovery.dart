part of 'sync_repository.dart';

const _houseUndo = '_local_house_undo';

extension HouseRecovery on SyncRepository {
  String get _houseReads => 'house_recheck:${houseOwner ?? 'local'}';

  Future<SavedLocationDb?> _houseRow(int id) => (_db.select(
    _db.savedLocations,
  )..where((t) => t.backendId.equals(id))).getSingleOrNull();

  bool _olderHouse(SavedLocationDb? previous, Object? result) {
    if (previous == null ||
        previous.isStub ||
        result is! SavedLocationResponse) {
      return false;
    }
    final local = DateTime.tryParse(previous.serverRevision ?? '');
    final remote = DateTime.tryParse(result.updatedAt ?? result.createdAt);
    return local != null && remote != null && remote.isBefore(local);
  }

  // Capture only the columns changed by this form. These are local Drift
  // values, never part of the SavedLocationUpdate sent over the wire.
  Future<Map<String, dynamic>?> _undoForHouse(SavedLocationDb? previous) async {
    if (previous == null || previous.isStub) return null;
    final id = previous.backendId!;
    final row = await _houseRow(id);
    if (row == null || row.id != previous.id) return null;
    final before = previous.toJson();
    final after = row.toJson();
    final keys = before.keys.where((key) => before[key] != after[key]);
    return {
      'row': row.id,
      'revision': row.serverRevision,
      'before': {for (final key in keys) key: before[key]},
      'after': {for (final key in keys) key: after[key]},
    };
  }

  /// Undo a never-sent form only when it is still the exact projection we
  /// installed. A newer edit, a different row or a newer server revision wins.
  Future<bool> _undoUnsentHouse(PendingChangeDb change) async {
    final undo = SyncRepository.decodePayload(change)[_houseUndo];
    if (undo is! Map || change.lastAttemptAt != null || !_mayReadHouse) {
      return false;
    }
    final id = change.entityId!;
    final now = await _houseRow(id);
    if (now == null ||
        now.id != undo['row'] ||
        now.serverRevision != undo['revision']) {
      return false;
    }
    final current = now.toJson();
    final after = undo['after'] as Map;
    if (after.keys.any((key) => current[key] != after[key])) return false;
    final restored = SavedLocationDb.fromJson({
      ...current,
      ...Map<String, dynamic>.from(undo['before'] as Map),
    });
    if (restored.backendId != id || restored.id != now.id || !_mayReadHouse) {
      return false;
    }
    await (_db.update(
      _db.savedLocations,
    )..where((t) => t.id.equals(now.id))).write(restored);
    if (!_mayReadHouse) throw const SnapshotSuperseded('saved_location');
    invalidateSnapshot('saved_location');
    return true;
  }

  bool get _mayReadHouse => !_retired && (canReadHouse?.call() ?? true);

  /// A failed write does not advance the server's directory revision. Keep a
  /// point-read obligation across restarts without making the PUT retryable.
  Future<void> _needHouseRead(int id) async {
    _ensureActive();
    _pointReads.remove(('saved_location', id));
    await OfflineCacheStore(_db).putRecords(_houseReads, [
      OfflineRecord('$id', {'id': id}),
    ]);
    _ensureActive();
  }

  Future<void> rejectHouseEdit(
    PendingChangeDb change, {
    required int retryCount,
    required String error,
    required DateTime at,
  }) => transaction(() async {
    final row = await getPendingChangeById(change.id);
    if (row == null ||
        row.syncStatus != 'syncing' ||
        row.entityId != change.entityId) {
      return;
    }
    await updatePendingStatus(
      change.id,
      'failed',
      retryCount: retryCount,
      lastError: error,
      attemptedAt: at,
    );
    await _needHouseRead(change.entityId!);
  });

  Future<void> _cancelHouseEdit(PendingChangeDb change) async {
    final id = change.entityId!;
    if (await protectsMapPoint('saved_location', id)) return;
    if (change.syncStatus == 'pending' && await _undoUnsentHouse(change)) {
      return;
    }
    // Previously failed entries may predate the point-read marker.
    if (change.syncStatus != 'failed' ||
        !SyncRepository.decodePayload(change).containsKey(_houseUndo)) {
      await _needHouseRead(id);
    }
  }

  /// Use the same guarded point install as realtime. Do not start a competing
  /// request while the worker is already refreshing the same house.
  Future<void> retryHouseReads(
    Future<void> Function(int id, bool Function() current) fetch,
  ) async {
    if (!_mayReadHouse) return;
    final store = OfflineCacheStore(_db);
    for (final item in await store.getRecords(_houseReads)) {
      final id = item['id'];
      if (id is! int ||
          id <= 0 ||
          await protectsMapPoint('saved_location', id)) {
        continue;
      }
      if (await _houseRow(id) == null) {
        await store.deleteRecord(_houseReads, '$id');
        continue;
      }
      if (!_mayReadHouse) return;
      if (_pointReads.containsKey(('saved_location', id))) continue;
      await fetch(id, () => _mayReadHouse);
    }
  }
}
