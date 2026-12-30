import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart' show OfflineOutboxDb;
import '../database/offline_identity.dart';
import '../models/announcement_models.dart';
import '../models/permission_key.dart';
import '../repositories/offline_outbox_repository.dart';
import '../services/offline_cache_store.dart';
import '../services/permission_service.dart';

/// null means that the queue isn't available yet. An empty list means there
/// are no pending publications and old cached temporary IDs must be hidden.
final announcementPublicationsProvider =
    Provider.autoDispose<List<OfflineOutboxDb>?>((ref) {
      final identity = ref.watch(offlineIdentityProvider);
      final rights = ref.watch(permissionStateProvider);
      if (!rights.isLoaded ||
          !rights.hasPermission(PermissionKey.announcementRead) ||
          identity.user == null ||
          identity.org == null) {
        return null;
      }
      final actor = ref.watch(outboxActorScopeProvider);
      if (actor.userId != identity.user ||
          actor.organizationId != identity.org) {
        return null;
      }
      final rows = ref.watch(outboxActiveItemsProvider).asData?.value;
      return rows
          ?.where(
            (r) =>
                r.operationType ==
                    'mutation:${OfflineCollections.residentAnnouncement}' &&
                r.userId == actor.userId &&
                r.organizationId == actor.organizationId &&
                r.docId != null,
          )
          .toList();
    });

/// Prefer a pending edit over an earlier server version with the same ID.
/// A locally deleted item stays hidden unless the server rejected deletion.
List<StaffAnnouncementItem> visibleAnnouncements({
  required String tab,
  required List<StaffAnnouncementItem> items,
  required List<OfflineOutboxDb>? publications,
  required Iterable<StaffAnnouncementItem> confirmed,
}) {
  final visible = <int, StaffAnnouncementItem>{
    for (final item in confirmed) item.id: item,
    for (final item in items)
      if (!item.offlineQueued || publications == null) item.id: item,
  };
  final pending = <int, StaffAnnouncementItem>{};
  for (final row in publications ?? const <OfflineOutboxDb>[]) {
    final payload = OfflineOutboxRepository.decodePayload(row);
    final projection = payload['projection'];
    if (projection is! Map || projection['id'] != row.docId) continue;
    final failed = row.status == OutboxStatus.failedNeedsReview;
    visible.remove(row.docId);
    if (!failed && payload['delete'] == true) {
      pending.remove(row.docId);
      continue;
    }
    final reason = row.lastErrorRu?.trim() ?? '';
    final priorError = pending[row.docId]?.publicationError;
    pending[row.docId!] = StaffAnnouncementItem.fromJson(
      {...projection.cast<String, dynamic>(), '_local_pending': true},
      publicationError:
          priorError ??
          (failed
              ? (reason.isEmpty ? 'Откройте очередь синхронизации' : reason)
              : null),
    );
  }
  return [
    for (final item in pending.values.toList().reversed.followedBy(
      visible.values,
    ))
      if (item.status == tab) item,
  ];
}
