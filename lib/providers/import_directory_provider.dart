import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../models/boiler_house_models.dart';
import '../models/permission_key.dart';
import '../services/base_api_service.dart';
import '../services/offline_cache_store.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/snapshot_pagination.dart';
import '../services/tenant_service.dart';
import 'connectivity_provider.dart';

typedef ImportScope = ({
  OfflineIdentity identity,
  int? organization,
  int session,
});

final importScopeProvider = Provider.autoDispose<ImportScope>(
  (ref) => (
    identity: ref.watch(offlineIdentityProvider),
    organization: ref.watch(currentOrganizationProvider),
    session: ref.watch(tenantSessionProvider),
  ),
);

/// Сервер может вернуть оператору только часть котельных. Такой ответ
/// подходит для выбора, но по нему нельзя удалять другие записи из Drift.
final gisBoilerHousesProvider =
    FutureProvider.autoDispose<List<BoilerHouseResponse>>((ref) async {
      final scope = ref.watch(importScopeProvider);
      final offline = ref.watch(isOfflineProvider);
      final rights = ref.watch(permissionStateProvider);
      final read = rights.hasPermission(PermissionKey.boilerHouseRead);
      if (!rights.isLoaded || (offline && !read)) return [];
      if (!read &&
          !rights.hasPermission(PermissionKey.dataImport) &&
          !rights.hasPermission(PermissionKey.accountImport) &&
          !rights.hasPermission(PermissionKey.accountCreate)) {
        return [];
      }
      final subscription = ref
          .watch(realtimeEventBusProvider)
          .onEntitiesCoalesced({'boiler_house'}, readsFromServer: !offline)
          .listen((_) => ref.invalidateSelf());
      ref.onDispose(subscription.cancel);

      final List<Map<String, dynamic>> rows;
      final canUseCache = read && scope.identity.org == scope.organization;
      if (offline) {
        if (!canUseCache) return [];
        rows = await ref
            .watch(offlineCacheStoreProvider)
            .getBoilerHousesAsApiJson();
      } else {
        var fromCache = false;
        rows = await readDirectoryRows(
          ref.watch(dioProvider),
          '/boiler-houses/',
          isCurrent: () =>
              ref.mounted && ref.read(importScopeProvider) == scope,
          onOffline: () => fromCache = true,
        );
        // Соединение могло пропасть непосредственно во время запроса.
        if (fromCache && !canUseCache) return [];
      }
      return [
        for (final row in rows)
          if (row['id'] case final int id when id > 0)
            // В сокращённом ответе есть только id и адрес.
            BoilerHouseResponse.fromJson({
              ...row,
              'address': row['address'] ?? '',
              'latitude': row['latitude'] ?? 0,
              'longitude': row['longitude'] ?? 0,
              'created_at': row['created_at'] ?? '',
            }),
      ];
    }, retry: (_, _) => null);
