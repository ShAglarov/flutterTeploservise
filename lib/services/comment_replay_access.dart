import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../models/permission_key.dart';
import '../repositories/offline_outbox_repository.dart';
import 'permission_service.dart';
import 'tenant_service.dart';

/// null — проверка пока невозможна, false — команда требует разбора.
/// Прежние PendingChanges могут не содержать автора в JSON. В этом случае
/// проверяется владелец персональной базы и автор локальной реплики.
typedef CommentReplayAccess = bool? Function(int? userId, int? organizationId);

CommentReplayAccess commentReplayAccess(Ref ref) {
  final owner = ref.watch(offlineIdentityProvider);
  final generation = ref.watch(tenantSessionProvider);
  return (userId, organizationId) {
    if (!ref.mounted ||
        generation != TenantService.sessionGeneration ||
        owner != ref.read(offlineIdentityProvider)) {
      return null;
    }
    final actor = ref.read(outboxActorScopeProvider);
    if (actor.userId <= 0 ||
        actor.organizationId <= 0 ||
        owner.user != actor.userId ||
        owner.org != actor.organizationId) {
      return null;
    }
    final rights = ref.read(permissionStateProvider);
    if (!rights.isLoaded) return null;
    return (userId == null || userId == actor.userId) &&
        (organizationId == null || organizationId == actor.organizationId) &&
        rights.hasPermission(PermissionKey.incidentCommentCreate);
  };
}

const commentReviewMessage =
    'Проверьте автора сообщения и право отправки комментариев перед повтором.';
