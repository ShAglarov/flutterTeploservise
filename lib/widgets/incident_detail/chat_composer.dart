import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/offline_identity.dart';
import '../../models/incident_models.dart';
import '../../providers/chat_providers.dart';
import '../../repositories/sync_repository.dart';
import '../../services/offline_blob_store.dart';
import '../../services/tenant_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/chat_resilience.dart';
import '../../utils/error_message_mapper.dart';
import '../../utils/offline_write.dart';

final chatDraftBookProvider = Provider<ChatDraftBook>((ref) {
  final identity = ref.watch(offlineIdentityProvider);
  ref.watch(tenantSessionProvider);
  return ChatDraftBook(
    temporaryId: (id) async => ref.mounted
        ? ref.read(syncRepositoryProvider).temporaryIncidentId(id)
        : null,
    blobs: identity.user == null ? null : ref.watch(offlineBlobStoreProvider),
  );
});

/// Редактирование отправленной реплики не меняет общее новое сообщение.
Future<void> sendChatInput({
  required BuildContext context,
  required WidgetRef ref,
  required ChatDraftController controller,
  required IncidentComment? editing,
  required ValueChanged<bool> savingEdit,
  required VoidCallback finishEditing,
}) async {
  final scope = controller.scope;
  if (controller.sending || scope.session != TenantService.sessionGeneration) {
    return;
  }
  final chat = ref.read(incidentChatProvider(scope.incidentId).notifier);
  try {
    if (editing != null) {
      final text = controller.text.trim();
      if (text.isEmpty) return;
      if (text != editing.text.trim()) {
        savingEdit(true);
        await chat.editComment(editing.id, text);
      }
      if (context.mounted && scope.session == TenantService.sessionGeneration) {
        finishEditing();
      }
    } else {
      await controller.send((text, attachment) async {
        await chat.sendComment(
          text,
          attachmentPath: attachment?.path,
          attachmentBytes: attachment?.bytes,
          attachmentName: attachment?.name,
        );
      });
    }
  } catch (error) {
    if (!context.mounted || scope.session != TenantService.sessionGeneration) {
      return;
    }
    final action = editing == null ? 'отправить' : 'изменить';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error is OfflineWriteNotPermitted
              ? offlineNotPermittedMessage
              : 'Не удалось $action: ${ErrorMessageMapper.map(error)}',
        ),
        backgroundColor: AppTheme.red(context),
      ),
    );
  } finally {
    if (editing != null && context.mounted) savingEdit(false);
  }
}

Future<void> changeQueuedMessage(
  BuildContext context,
  WidgetRef ref,
  IncidentComment comment, {
  required bool retry,
}) async {
  final session = TenantService.sessionGeneration;
  final chat = ref.read(incidentChatProvider(comment.incidentId).notifier);
  try {
    if (retry) {
      await chat.retryLocalMessage(comment);
    } else {
      await chat.deleteComment(
        comment.id,
        outboxId: comment.localOutboxId,
        pendingChangeId: comment.localPendingChangeId,
      );
    }
  } catch (error) {
    if (!context.mounted || session != TenantService.sessionGeneration) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ErrorMessageMapper.map(error)),
        backgroundColor: AppTheme.red(context),
      ),
    );
  }
}
