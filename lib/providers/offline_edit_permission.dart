import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/offline_identity.dart';
import '../models/api_models.dart';
import '../services/user_cache_service.dart';
import '../services/user_service.dart';
import 'connectivity_provider.dart';
import 'user_presence_provider.dart';

/// Кэш не привязан к ProviderContainer. Пока загружается новый профиль,
/// в памяти ещё могут быть данные предыдущего сотрудника или организации.
APIUserResponse? cachedOfflineUserForOwner(Ref ref) =>
    cachedOfflineUser(ref.watch(offlineIdentityProvider));

APIUserResponse? cachedOfflineUser(OfflineIdentity owner) {
  final cached = UserCacheService.current;
  if (cached == null || cached.id != owner.user) return null;
  if (cached.organizationId != null && cached.organizationId != owner.org) {
    return null;
  }
  return cached;
}

APIUserResponse? _offlineUser(Ref ref) {
  final profile = ref.watch(currentUserProvider);
  // При перезагрузке Riverpod сохраняет value предыдущего владельца.
  // Пока профиль в пути, доверяем только кэшу активного сервера и владельца.
  if (profile.hasError) return null;
  if (profile.isLoading) return cachedOfflineUserForOwner(ref);
  return profile.asData?.value;
}

final canReadOfflineProvider = Provider<bool>((ref) {
  return UserCacheService.canUseOfflineRead(_offlineUser(ref));
});

/// Может ли текущий пользователь редактировать данные без интернета.
/// Админы всегда могут. Остальные — только если `canEditOffline == true`.
///
/// Источник — currentUserProvider (GET /users/me + UserCacheService),
/// дополненный мгновенным WS-снимком из usersWithPresenceProvider для текущего user.id.
final canEditOfflineProvider = Provider<bool>((ref) {
  final me = _offlineUser(ref);
  if (me == null) return false;
  final users = ref.watch(usersWithPresenceProvider.select((s) => s.users));
  APIUserResponse? liveMe;
  for (final u in users) {
    if (u.id == me.id) {
      liveMe = u;
      break;
    }
  }
  return UserCacheService.hasOfflineAccess(liveMe ?? me);
});

/// Итоговый флаг: может ли пользователь вносить изменения прямо сейчас.
/// - Online → всегда true (сервер доступен)
/// - Offline + canEditOffline → true (offline-режим разрешён)
/// - Offline + !canEditOffline → false (заблокировано)
///
/// Права на конкретное действие (матрица permissions) проверяются отдельно —
/// этот флаг отвечает только на вопрос «можно ли писать при текущей связи».
final writeAccessProvider = Provider<bool>((ref) {
  final isOffline = ref.watch(isOfflineProvider);
  if (!isOffline) return true;
  return ref.watch(canEditOfflineProvider);
});
