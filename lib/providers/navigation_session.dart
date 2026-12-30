import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../services/tenant_service.dart';
import 'auth_providers.dart';

/// Object identity distinguishes two logins by the same operator, even if
/// Flutter renders no frame between logout and the next authentication.
final navigationSessionProvider = Provider<NavigationSession>((ref) {
  final authenticated = ref.watch(
    authProvider.select((state) => state.status == AuthStatus.authenticated),
  );
  return NavigationSession._(
    authenticated ? ref.watch(offlineIdentityProvider) : null,
    authenticated ? ref.watch(tenantSessionProvider) : null,
  );
});

final class NavigationSession {
  const NavigationSession._(this.owner, this.generation);

  final OfflineIdentity? owner;
  final int? generation;

  /// Call after awaiting a dialog or permission check, before navigating.
  bool current(WidgetRef ref) =>
      owner != null &&
      generation == TenantService.sessionGeneration &&
      identical(this, ref.read(navigationSessionProvider)) &&
      ref.read(offlineIdentityProvider) == owner &&
      ref.read(authProvider).status == AuthStatus.authenticated;
}
