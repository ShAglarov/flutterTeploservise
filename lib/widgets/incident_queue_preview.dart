import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../providers/incident_access.dart';
import '../repositories/offline_outbox_repository.dart';
import '../repositories/sync_repository.dart';

/// У скрытых операций сохраняем статус и команды управления очередью.
/// Серверная ошибка тоже может содержать текст сообщения или имя файла.
extension IncidentQueuePreview on WidgetRef {
  bool canPreviewOutbox(OfflineOutboxDb item) =>
      !OutboxOperationType.isChatOperation(item.operationType) ||
      watch(canReadIncidentChatProvider);

  String outboxPreview(OfflineOutboxDb item) {
    if (!canPreviewOutbox(item)) return 'Сообщение чата скрыто';
    return item.title.isEmpty ? item.operationType : item.title;
  }

  bool canPreviewChange(PendingChangeDb change) {
    if (change.entityType == 'incident_comment' ||
        change.entityType == 'incident' && change.actionType == 'comment') {
      return watch(canReadIncidentChatProvider);
    }
    return !const {'incident', 'incident_photo'}.contains(change.entityType) ||
        watch(canReadIncidentsProvider);
  }

  String? changePreview(PendingChangeDb change) {
    if (!canPreviewChange(change)) return null;
    final payload = SyncRepository.decodePayload(change);
    return (payload['text'] ??
            payload['title'] ??
            payload['name'] ??
            payload['account_number'] ??
            payload['fio'])
        ?.toString();
  }
}
