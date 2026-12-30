part of 'sync_repository.dart';

const _companyCollection = OfflineCollections.managementCompany;
const _companyAliases = 'management_company_alias';

String _temporaryCompany(int id) => 'local-company:$id';
String? _targetCompany(PendingChangeDb row, Map<String, dynamic> data) =>
    row.actionType == 'create'
    ? _temporaryCompany(row.id)
    : (data['company_id'] ??
              data['id'] ??
              ((row.entityId ?? 0) > 0 ? row.entityId : null))
          ?.toString();

/// The projection belongs to the old, isolated directory. The registry and
/// the house picker never receive a pending company as a valid foreign key.
extension CompanyQueue on SyncRepository {
  SimpleSelectStatement<$PendingChangesTable, PendingChangeDb>
  _companyChanges() => _db.select(_db.pendingChanges)
    ..where(
      (t) =>
          t.entityType.equals(_companyCollection) &
          t.syncStatus.isIn(['pending', 'syncing']),
    )
    ..orderBy([(t) => OrderingTerm.asc(t.id)]);

  Stream<List<PendingChangeDb>> watchCompanyChanges() =>
      _companyChanges().watch().distinct(listEquals);

  Future<({String id, String? version})?> _companyAlias(String id) async {
    if (!isLocalCompany(id)) return null;
    final row =
        await (_db.select(_db.cachedRecords)..where(
              (t) =>
                  t.collection.equals(_companyAliases) & t.recordId.equals(id),
            ))
            .getSingleOrNull();
    if (row == null) return null;
    final alias = jsonDecode(row.body) as Map;
    return (id: alias['id'] as String, version: alias['version'] as String?);
  }

  Future<String> resolveCompanyId(String id) async =>
      (await _companyAlias(id))?.id ?? id;

  /// Serialize a new edit with the worker's UUID hand-off. A form opened
  /// before POST can still be submitted after the reply.
  Future<void> queueCompanyEdit(
    Map<String, dynamic> payload,
    String? baseVersion,
  ) => _db.transaction(() async {
    _ensureActive();
    final target = payload['company_id'] as String?;
    if (target == null) {
      return enqueueChange(
        entityType: _companyCollection,
        actionType: 'create',
        payload: payload,
      );
    }
    final alias = await _companyAlias(target);
    final id = alias?.id ?? target;
    final version = alias?.version ?? baseVersion;
    if (isLocalCompany(id)) {
      final rows = await _companyChanges().get();
      if (!rows.any(
        (row) => row.actionType == 'create' && _temporaryCompany(row.id) == id,
      )) {
        throw StateError('Локальное создание УК больше не ожидает отправки');
      }
    }
    _ensureActive();
    await enqueueChange(
      entityType: _companyCollection,
      actionType: 'update',
      payload: {...payload, 'company_id': id},
      baseVersion: version,
    );
  });

  Future<List<ManagementCompanyResponse>> projectCompanies(
    Iterable<ManagementCompanyResponse> base, {
    String? only,
  }) async {
    final rows = {for (final item in base) item.id: item};
    for (final change in await _companyChanges().get()) {
      final data = SyncRepository.decodePayload(change);
      final id = _targetCompany(change, data);
      if (id == null || only != null && id != only) continue;
      if (change.actionType == 'delete') {
        rows.remove(id);
        continue;
      }
      final before = rows[id];
      if (before == null &&
          isLocalCompany(id) &&
          change.actionType != 'create') {
        continue;
      }
      if (before == null && data['name'] is! String) continue;
      final fields = <String, dynamic>{
        'id': id,
        'created_at': change.createdAt.toUtc().toIso8601String(),
        ...?before?.toJson(),
        for (final key in [
          'name',
          'phone',
          'email',
          'address',
          'notes',
          'director',
          'additionalData',
        ])
          if (data.containsKey(key)) key: data[key],
        if (data[SyncRepository.baseVersionField] case final String version)
          'updated_at': version,
      };
      rows[id] = ManagementCompanyResponse.fromJson(fields);
    }
    return rows.values.toList();
  }

  /// Publish the server row, remap queued edits and remove the temporary
  /// row from the projection in a single Drift commit, before queue purge.
  Future<void> acceptCompany(
    PendingChangeDb change,
    ManagementCompanyResponse? result,
    OfflineCacheStore store,
  ) => _db.transaction(() async {
    _ensureActive();
    final payload = SyncRepository.decodePayload(change);
    final id = _targetCompany(change, payload);
    final create = change.actionType == 'create';
    if (id == null ||
        (result == null) != (change.actionType == 'delete') ||
        result != null &&
            (result.id.trim().isEmpty ||
                isLocalCompany(result.id) ||
                !create && result.id != id)) {
      throw const FormatException('Ответ не соответствует УК');
    }
    await store.invalidateHttpByPathPrefix('/management-companies');
    if (result == null) {
      await store.deleteRecord(_companyCollection, id);
    } else {
      final version = result.updatedAt ?? result.createdAt;
      await store.putRecords(_companyCollection, [
        OfflineRecord(result.id, result.toJson()),
      ]);
      if (create) {
        await store.putRecords(_companyAliases, [
          OfflineRecord(id, {'id': result.id, 'version': version}),
        ]);
      }
      for (final next in await _companyChanges().get()) {
        if (next.id <= change.id || next.syncStatus != 'pending') continue;
        final edit = SyncRepository.decodePayload(next);
        if (_targetCompany(next, edit) != id) continue;
        edit['company_id'] = result.id;
        if (create ||
            edit[SyncRepository.baseVersionField] ==
                payload[SyncRepository.baseVersionField]) {
          edit[SyncRepository.baseVersionField] = version;
        }
        await (_db.update(
          _db.pendingChanges,
        )..where((t) => t.id.equals(next.id))).write(
          PendingChangesCompanion(
            payload: Value(SyncRepository.encodePayload(edit)),
          ),
        );
      }
    }
    _ensureActive();
    await updatePendingStatus(change.id, 'synced', clearError: true);
  });
}
