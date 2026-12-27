import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../models/import_policy_models.dart';
import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/data_sync_service.dart';
import '../services/gis_service.dart';
import '../services/permission_service.dart';
import '../services/realtime_service.dart';
import '../services/tenant_service.dart';

bool _receivesChanges(RealtimeService service) =>
    service.isConnected && service.transport?.replayActive == true;

/// Журнал и детали делят один резервный опрос, только пока видны обращения
/// в обработке. При работающем WebSocket достаточно событий из журнала.
final appealBriefRefreshProvider = Provider.autoDispose.family<void, int>((
  ref,
  id,
) {
  if (id <= 0) return;
  final pending = ref.watch(_pendingBriefsProvider);
  pending.add(id);
  ref.onDispose(() => pending.remove(id));
});

final _pendingBriefsProvider = Provider.autoDispose<Set<int>>((ref) {
  final pending = <int>{};
  ref.watch(tenantSessionProvider);
  ref.watch(offlineIdentityProvider);
  ref.watch(currentOrganizationProvider);
  if (ref.watch(isOfflineProvider) ||
      !ref
          .watch(permissionStateProvider)
          .hasPermission(PermissionKey.incidentRead)) {
    return pending;
  }
  var busy = false;
  final timer = Timer.periodic(const Duration(seconds: 10), (_) async {
    if (busy || !ref.mounted || pending.isEmpty) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    if (_receivesChanges(ref.read(realtimeServiceProvider))) return;
    // В DataSyncService больше 12 ID означают загрузку всего журнала.
    // Переносим выбранные строки в конец очереди даже при сбое связи.
    final batch = pending.take(12).toList();
    pending
      ..removeAll(batch)
      ..addAll(batch);
    busy = true;
    try {
      await ref
          .read(dataSyncServiceProvider)
          .applyCommittedScopes(
            {'incident'},
            recovery: true,
            entityIds: {
              'incident': {for (final id in batch) '$id'},
            },
          );
    } catch (_) {
      // Текущая суть остаётся в Drift до очередной успешной сверки.
    } finally {
      busy = false;
    }
  });
  ref.onDispose(timer.cancel);
  return pending;
});

/// Захватываем сессию до выбора периода или подтверждения загрузки файла.
class GisAppealSync {
  GisAppealSync(this._ref)
    : _identity = _ref.read(offlineIdentityProvider),
      _organization = _ref.read(currentOrganizationProvider);

  final WidgetRef _ref;
  final OfflineIdentity _identity;
  final int? _organization;
  final int _session = TenantService.sessionGeneration;

  bool allowed(String permission) =>
      _ref.context.mounted &&
      TenantService.sessionGeneration == _session &&
      _ref.read(currentOrganizationProvider) == _organization &&
      _ref.read(offlineIdentityProvider) == _identity &&
      _ref.read(permissionStateProvider).hasPermission(permission);

  void afterImport(ImportExecutionResult result) {
    if (result.dryRun ||
        result.reconcileOnly ||
        (result.created == 0 &&
            result.updated == 0 &&
            (result.briefsReady ?? 0) <= 0 &&
            (result.briefsPending ?? 0) <= 0)) {
      return;
    }
    _refresh(accounts: result.appealsAccountsEnriched > 0).ignore();
  }

  void afterExport(GisExportResult result, {required bool marked}) {
    // Сервер ставит отметку ещё до системного диалога сохранения файла.
    if (marked && (!result.exportCountKnown || result.exported > 0)) {
      _refresh().ignore();
    }
  }

  Future<void> _refresh({bool accounts = false}) async {
    final scopes = {
      if (allowed(PermissionKey.incidentRead)) 'incident',
      if (accounts && allowed(PermissionKey.accountRead)) 'account',
    };
    if (scopes.isEmpty || _ref.read(isOfflineProvider)) return;
    // Открытый сокет ещё не означает, что клиент догоняет журнал этой организации.
    if (_receivesChanges(_ref.read(realtimeServiceProvider))) return;
    await _ref
        .read(dataSyncServiceProvider)
        .applyCommittedScopes(
          scopes,
          recovery: true,
          gisAppealImport: accounts,
        );
  }
}
