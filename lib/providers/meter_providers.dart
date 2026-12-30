/// Riverpod-провайдеры модуля приборов учёта (ИПУ / ОДПУ) и показаний.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../models/meter_models.dart';
import '../repositories/offline_accounts.dart';
import '../services/base_api_service.dart';
import '../services/meter_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/tenant_service.dart';

/// affected_ids у meter_value содержит идентификаторы показаний, а не ПУ.
bool affectsMeter(RealtimeDomainEvent e, int meterId) {
  if (e.isSystemReload) return true;
  final meters = e.changes?['affected_meter_ids'];
  if (meters is List && meters.isNotEmpty) {
    return meters.any((id) => '$id' == '$meterId');
  }
  if (e.entityType == 'meter') return e.affectsId(meterId);
  if (e.parentType == 'meter' && e.parentId != null) return e.parentId == meterId;
  final id = e.entityData?['meter_id'] ?? e.changes?['meter_id'];
  if (id != null) return '$id' == '$meterId';
  // Старые пакеты иногда не содержат обратной ссылки на ПУ.
  return e.isBulkReload || e.entityType == 'meter_value';
}

bool affectsMeterAccount(RealtimeDomainEvent e, int accountId) {
  if (e.isSystemReload) return true;
  final ids = e.changes?['affected_account_ids'];
  if (ids is List && ids.isNotEmpty) return ids.any((x) => '$x' == '$accountId');
  if (e.isBulkReload) return true;
  if (e.parentType == 'account' && e.parentId == accountId) return true;
  if ('${e.entityData?['account_id']}' == '$accountId') return true;
  final accounts = e.entityData?['accounts'];
  return accounts is List && accounts.any((r) => r is Map && '${r['account_id']}' == '$accountId');
}

void _watchMeterChanges(
  Ref ref,
  Set<String> types, {
  int? accountId,
  Set<int> knownMeters = const {},
}) {
  ref.watch(offlineIdentityProvider);
  final sub = ref.watch(realtimeEventBusProvider)
      .onEntitiesCoalesced(
        types,
        readsFromServer: true,
        where: (e) => accountId == null ||
            affectsMeterAccount(e, accountId) ||
            knownMeters.any((id) => affectsMeter(e, id)),
      )
      .listen((_) {
        if (ref.mounted) ref.invalidateSelf();
      });
  ref.onDispose(sub.cancel);
}

final meterServiceProvider = Provider<MeterService>((ref) {
  return MeterService(ref.watch(dioProvider));
});

// Пока новая сводка загружается, события сопоставляются с последней
// принятой сводкой этого ЛС. При смене владельца набор не переносится.
final _knownMeters = Provider.autoDispose.family<Set<int>, int>((ref, _) {
  ref.watch(offlineIdentityProvider);
  return <int>{};
});

final accountMetersProvider =
    FutureProvider.autoDispose.family<AccountMetersSummary, int>((ref, accountId) async {
  if (accountId <= 0) throw StateError('Лицевой счёт ещё не подтверждён');
  final known = ref.watch(_knownMeters(accountId));
  _watchMeterChanges(ref, const {'meter', 'meter_value'}, accountId: accountId, knownMeters: known);
  final result = await ref.watch(meterServiceProvider).getByAccount(accountId);
  if (result.accountId != accountId) throw const FormatException('Другой лицевой счёт');
  if (ref.mounted) {
    known
      ..clear()
      ..addAll(result.items.map((meter) => meter.id));
  }
  return result;
}, retry: (_, _) => null);

final meterStatsProvider = FutureProvider.autoDispose<MeterStatsModel>((ref) {
  _watchMeterChanges(ref, const {'meter', 'meter_value', 'meter_settings', 'meter_gis_batch'});
  return ref.watch(meterServiceProvider).getStats();
}, retry: (_, _) => null);

final meterSettingsProvider =
    FutureProvider.autoDispose<MeterSettingsModel>((ref) {
  _watchMeterChanges(ref, const {'meter_settings'});
  return ref.watch(meterServiceProvider).getSettings();
}, retry: (_, _) => null);

// Временный ЛС не является адресом серверного запроса. Подписка на очередь
// отдаёт и начальное состояние, включая уже завершённое создание.
final meterAccountIdProvider = StreamProvider.autoDispose.family<int?, int>((ref, id) async* {
  final session = ref.watch(tenantSessionProvider);
  final owner = ref.watch(offlineIdentityProvider);
  final accounts = ref.watch(offlineAccountsProvider);
  var first = true;
  await for (final changes in accounts.watchChanges()) {
    if (!first && !changes.contains(id)) continue;
    first = false;
    final resolved = await accounts.resolveId(id);
    if (!ref.mounted || ref.read(tenantSessionProvider) != session ||
        owner != ref.read(offlineIdentityProvider)) {
      return;
    }
    if (resolved != null && resolved > 0) {
      yield resolved;
      return;
    }
    yield null;
  }
}, retry: (_, _) => null);
