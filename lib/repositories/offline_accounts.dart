import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart' show PendingChangeDb;
import '../models/location_models.dart';
import '../services/offline_cache_store.dart';
import '../services/offline_resolver_domains.dart';
import '../utils/offline_write.dart';
import 'sync_repository.dart';

final offlineAccountsProvider = Provider<OfflineAccounts>((ref) {
  return OfflineAccounts(
    ref.watch(syncRepositoryProvider),
    ref.watch(offlineCacheStoreProvider),
  );
});

/// Признак записи лицевого счёта с неотправленной правкой (в JSON кэша).
const offlinePendingField = '_offline_pending';
const offlineAccountConflictField = '_offline_account_conflict';

/// OFFLINE (фаза 3.5): лицевые счета без сети.
///
/// Счета живут в офлайн-кэше как JSON сервера (экраны работают с `Map`),
/// поэтому правка применяется к этому JSON — список и карточка сразу
/// показывают новое — и ставится в очередь для SyncWorker.
class OfflineAccounts {
  final SyncRepository _repo;
  final OfflineCacheStore _store;

  OfflineAccounts(this._repo, this._store);

  /// Создание. Возвращает временный (отрицательный) id.
  Future<int> create(AccountCreate account, {String? locationName}) => _repo.transaction(() async {
    final tempId = SyncRepository.newTempId();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final payload = account.toJson();
    await _store.putRecords(OfflineCollections.account, [
      OfflineRecord(
        '$tempId',
        <String, dynamic>{
          ...payload,
          'id': tempId,
          'location_name': ?locationName,
          'created_at': nowIso,
          'updated_at': nowIso,
          offlinePendingField: true,
        },
        parentId: account.locationId,
      ),
    ]);
    await _repo.enqueueChange(
      entityType: 'account',
      entityId: tempId,
      actionType: 'create',
      payload: payload,
    );
    return tempId;
  });

  static String _key(({int? user, int? org}) owner, int id) =>
      'offline:account_id:${owner.org}:${owner.user}:$id';

  /// Отрицательный результат — живое создание. null — использовать
  /// переданный номер уже нельзя (например, создание отменили).
  Future<int?> resolveId(int id) async {
    if (id >= 0) return id == 0 ? null : id;
    if (_store.identity != null && _store.identity!.user == null) return null;
    return _repo.transaction(() async {
      final owner = await _store.accountScope();
      if (owner == null) return null;
      final mapped = await _repo.getSyncCursor(_key(owner, id));
      if (mapped != null && mapped > 0) return mapped;
      return await _repo.accountCreation(id) == null ? null : id;
    });
  }

  /// Прямой PUT возможен, если пока форма открыта отозвали право
  /// локальной записи. Не отправляем отрицательный ID или местную дату.
  Future<({int id, String? version})> onlineTarget(int id, String? version) async {
    if (id > 0) return (id: id, version: version);
    final resolved = await resolveId(id);
    if (resolved == null || resolved <= 0) throw StateError(AccountDeleteResult.changed.message);
    final row = await _store.getRecord('account', '$resolved');
    if (row == null || row[offlinePendingField] == true || serverVersionOf(row) == null) {
      throw StateError(AccountDeleteResult.changed.message);
    }
    return (id: resolved, version: serverVersionOf(row));
  }

  /// Первое значение — текущая очередь. Затем только затронутые ЛС.
  /// При подтверждении POST транзакция уже сохранила обе стороны замены.
  Stream<Set<int>> watchChanges() async* {
    final owner = await _store.accountScope();
    if (owner == null) return;
    var previous = <int, PendingChangeDb>{};
    var first = true;
    await for (final rows in _repo.accountChanges().watch()) {
      final next = {for (final row in rows) row.id: row};
      final ids = <int>{};
      for (final key in {...previous.keys, ...next.keys}) {
        final before = previous[key];
        final after = next[key];
        if (before == after) continue;
        // Захват и возврат на повтор не меняют данные ЛС. Не запускать
        // повторный поиск в каждом открытом окне при потере сети.
        // Для создания список ждёт подтверждения ID. При сетевой ошибке
        // переход обратно в pending сразу снимает ожидание.
        if (before != null && after != null && before.entityId == after.entityId &&
            !before.isAccountCreation &&
            (before.syncStatus == 'syncing' && after.syncStatus == 'pending' ||
                before.syncStatus == 'pending' && after.syncStatus == 'syncing')) {
          continue;
        }
        if (before?.entityId case final int id) ids.add(id);
        if (after?.entityId case final int id) ids.add(id);
      }
      previous = next;
      if (!first && ids.isEmpty) continue;
      if (await _store.accountScope() != owner) return;
      final current = {for (final row in rows) row.entityId};
      for (final id in ids.where((id) => id < 0 && !current.contains(id)).toList()) {
        final mapped = await resolveId(id);
        if (mapped != null) ids.add(mapped);
      }
      first = false;
      yield ids;
    }
  }

  /// Страница уже содержит ранее загруженные страницы, skip всегда
  /// вычисляется вызывающим кодом до добавления локальных строк.
  Future<List<Map<String, dynamic>>> mergePage(
    List<Map<String, dynamic>> rows, {
    int? locationId,
    String search = '',
    Set<int> changedIds = const {},
  }) async {
    if (_store.identity != null && _store.identity!.user == null) return rows;
    return _repo.transaction(() async {
      if (await _store.accountScope() == null) return rows;
      final pending = await _repo.accountChanges().get();
      final ids = {
        ...changedIds,
        for (final change in pending) ?change.entityId,
        for (final row in rows)
          if (row['id'] is int && (row['id'] as int) < 0) row['id'] as int,
      };
      if (ids.isEmpty) return rows;
      final conflicts = <int, int>{};
      final deleted = <int>{};
      final rejectedDeletes = <int>{};
      for (final change in pending) {
        final id = change.entityId;
        if (id == null) continue;
        if (change.actionType == 'delete') {
          if (const {'pending', 'syncing'}.contains(change.syncStatus)) {
            deleted.add(id);
          } else {
            rejectedDeletes.add(id);
          }
        }
        if (change.syncStatus == 'conflict') conflicts.putIfAbsent(id, () => change.id);
      }
      final local = await OfflineResolverDomains.accountsInScope(_store, {
        if (locationId != null) 'location_id': '$locationId',
        if (search.isNotEmpty) 'search': search,
      }, ids: ids);
      final byId = <int, Map<String, dynamic>>{
        for (final row in local)
          if (!deleted.contains(row['id']))
            row['id'] as int: {
              ...row,
              offlineAccountConflictField: ?conflicts[row['id']],
            }..remove('_account_previous'),
      };
      final result = <Map<String, dynamic>>[];
      final seen = <int>{};
      for (final row in rows) {
        final id = row['id'];
        if (id is! int || !seen.add(id)) continue;
        if (!ids.contains(id)) {
          result.add(row);
        } else if (rejectedDeletes.contains(id) && !deleted.contains(id)) {
          // Не скрываем актуальную строку из списка даже при сбое
          // отдельной загрузки карточки после отказа.
          byId.remove(id);
          result.add({...row, offlineAccountConflictField: ?conflicts[id]});
        } else if (byId.remove(id) case final local?) {
          // Сводка судебного дела приходит и отдельным событием. Поля
          // этого события не входят в отложенную правку самого ЛС.
          result.add({
            ...row,
            ...local,
            for (final key in const ['legal_case', 'has_court_decision'])
              if (row.containsKey(key)) key: row[key],
          }..removeWhere((key, _) => !local.containsKey(key) &&
              (key == offlinePendingField || key == offlineAccountConflictField || key == '_account_previous')));
        }
      }
      return [...byId.values, ...result];
    });
  }

  Future<void> update(int originalId, AccountUpdate update, {
    String? baseVersion,
    Map<String, dynamic>? original,
  }) => _repo.transaction(() async {
    if (await _store.accountScope() == null) throw StateError(AccountDeleteResult.changed.message);
    final id = await resolveId(originalId);
    if (id == null) throw StateError(AccountDeleteResult.changed.message);
    // Большие GET и выборки ГИС могут вообще не сохраняться в Drift.
    final row = await _store.getRecord(OfflineCollections.account, '$id') ??
        (originalId > 0 && original?['id'] == id ? original : null);
    final pending = await _repo.accountChanges(id).get();
    if (originalId < 0 && (row == null || id > 0 && serverVersionOf(row) == null) ||
        pending.any((r) => r.actionType == 'delete')) {
      throw StateError(AccountDeleteResult.changed.message);
    }
    if (pending.any((r) => r.syncStatus == 'conflict')) {
      throw StateError('Сначала разберите конфликт лицевого счёта в очереди синхронизации.');
    }
    final changes = update.toJson();
    if (id < 0 && pending.length == 1 && pending.single.isUnsentAccountCreation) {
      // DTO создания не содержит, например, ЕЛС и жилую площадь.
      // Остаток правки уходит отдельно после присвоения ID.
      final create = AccountCreate.fromJson({...SyncRepository.decodePayload(pending.single), ...changes}).toJson();
      final compatible = Map.of(changes)..removeWhere((key, _) => !create.containsKey(key));
      if (compatible.isNotEmpty && await _repo.mergeIntoPendingCreate('account', id, compatible)) {
        changes.removeWhere((key, _) => compatible.containsKey(key));
      }
    }
    if (changes.isNotEmpty) {
      await _repo.enqueueChange(
        entityType: 'account',
        entityId: id,
        actionType: 'update',
        payload: changes,
        baseVersion: id < 0 ? null : (originalId > 0 ? baseVersion : null) ??
            (row == null ? null : serverVersionOf(row)),
      );
    }
    if (row != null) await _repo.projectAccount(id, SyncRepository.accountBase(row));
  });

  /// Подтверждение, перенос дочерних операций, новая база и очередь
  /// публикуются одной транзакцией. Даже после purgeSyncedChanges открытая
  /// форма может найти положительный ID.
  Future<void> accept(PendingChangeDb change, Map<String, dynamic> server) => _repo.transaction(() async {
    final id = change.entityId!;
    final create = change.actionType == 'create';
    final realId = server['id'] ?? (create ? null : id);
    if (realId is! int || realId <= 0 || !create && realId != id) {
      throw const FormatException('Сервер не подтвердил номер лицевого счёта');
    }
    final owner = await _store.accountScope();
    if (owner == null || await _repo.getPendingChangeById(change.id) != change) {
      throw StateError(AccountDeleteResult.changed.message);
    }
    final local = await _store.getRecord('account', '$id');
    if (create && id < 0) {
      await _repo.updateSyncCursor(_key(owner, id), realId);
      await _repo.remapPendingEntityId('account', id, realId, userId: owner.user, organizationId: owner.org);
      await _store.deleteRecord('account', '$id');
    }
    await _repo.updatePendingStatus(change.id, 'synced', clearError: true);
    final version = serverVersionOf(server);
    if (create && version == null) {
      // Есть серверный ID, но дата телефона не даёт права на безусловный PUT.
      await _repo.markPendingConflict('account', realId,
          'Сервер не вернул версию созданного ЛС. Сравните правки перед отправкой.');
    } else {
      await _repo.rebasePending('account', realId, version);
    }
    final accepted = SyncRepository.decodePayload(change)..removeWhere((k, _) => k.startsWith('_'));
    final base = local == null ? <String, dynamic>{} : SyncRepository.accountBase(local);
    if (create) {
      base.remove('updated_at');
      base['created_at'] = version ?? '';
    }
    await _repo.projectAccount(realId, {...base, ...accepted, ...server});
    await _store.invalidateHttpByPathPrefix('/accounts');
  });

  Future<PendingChangeDb?> sendingCreation(Set<int> tempIds) async {
    if (await _store.accountScope() == null) return null;
    return (await _repo.accountChanges().get()).where((change) =>
        change.isAccountCreation && change.syncStatus == 'syncing' &&
        tempIds.contains(change.entityId)).firstOrNull;
  }

  Future<PendingChangeDb?> creationSnapshot(int id) => _repo.accountCreation(id);

  Future<AccountDeleteResult> delete(
    int id, {
    PendingChangeDb? expectedCreation,
    String? baseVersion,
  }) async {
    if (id < 0) {
      final expected = expectedCreation ?? await creationSnapshot(id);
      if (expected == null || expected.entityId != id) return AccountDeleteResult.changed;
      return _repo.cancelAccountCreation(expected);
    }
    // Подтверждение отмены никогда не разрешает DELETE с серверным ID.
    if (id == 0 || expectedCreation != null) return AccountDeleteResult.changed;
    return _repo.transaction(() async {
      if (await _store.accountScope() == null) return AccountDeleteResult.changed;
      final row = await _store.getRecord(OfflineCollections.account, '$id');
      final version = baseVersion == null && row != null
          ? deletionVersionOf(row)
          : deletionVersion(baseVersion);
      if (version == null) return AccountDeleteResult.changed;
      final pending = await _repo.accountChanges(id).get();
      // Не стираем локальные правки и не замещаем версию из окна
      // подтверждения версией из более свежего снимка.
      if (pending.any((r) => r.actionType != 'update' || r.syncStatus != 'pending' ||
          r.lastAttemptAt != null || baseVersion != null)) {
        return AccountDeleteResult.hasDependents;
      }
      await _store.deleteRecord(OfflineCollections.account, '$id');
      await _repo.enqueueChange(
        entityType: 'account',
        entityId: id,
        actionType: 'delete',
        payload: const {},
        baseVersion: version,
      );
      return AccountDeleteResult.queued;
    });
  }
}
