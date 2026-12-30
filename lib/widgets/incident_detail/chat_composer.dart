import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/offline_identity.dart';
import '../../models/incident_models.dart';
import '../../providers/chat_providers.dart';
import '../../providers/incident_access.dart';
import '../../providers/offline_edit_permission.dart';
import '../../repositories/sync_repository.dart';
import '../../services/offline_blob_store.dart';
import '../../services/permission_service.dart';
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

/// Правка отклонённой команды не занимает поле нового сообщения.
class CorrectChatTextButton extends ConsumerWidget {
  const CorrectChatTextButton(this.comment, {super.key});
  final IncidentComment comment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(writeAccessProvider)) return const SizedBox.shrink();
    return TextButton.icon(
      onPressed: () => _edit(context, ref),
      icon: const Icon(Icons.edit_outlined, size: 16),
      label: const Text('Исправить'),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final session = TenantService.sessionGeneration;
    final owner = ref.read(offlineIdentityProvider);
    var revoked = false;
    String corrected = comment.text;
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => Consumer(
        builder: (_, scope, _) {
          // Отзыв аннулирует конкретную правку, даже если доступ вернулся
          // до следующего кадра. Новое разрешение требует нового открытия.
          scope.listen(permissionStateProvider, (_, next) {
            if (!next.canPostIncidentComment) revoked = true;
          });
          final allowed = scope.watch(tenantSessionProvider) == session &&
              scope.watch(offlineIdentityProvider) == owner &&
              scope.watch(permissionStateProvider).canPostIncidentComment &&
              scope.watch(writeAccessProvider);
          if (!allowed || revoked) {
            revoked = true;
            corrected = '';
            return AlertDialog(
              title: const Text('Исправление недоступно'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: const Text('Закрыть'),
                ),
              ],
            );
          }
          return StatefulBuilder(
            builder: (_, update) => AlertDialog(
              scrollable: true,
              title: const Text('Исправить сообщение'),
              content: TextFormField(
                autofocus: true,
                initialValue: corrected,
                minLines: 2,
                maxLines: 6,
                decoration: const InputDecoration(labelText: 'Текст сообщения'),
                onChanged: (value) => update(() => corrected = value.trim()),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: corrected.isEmpty || corrected == comment.text.trim()
                      ? null
                      : () => Navigator.pop(dialog, corrected),
                  child: const Text('Отправить исправление'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (result == null || revoked || !context.mounted ||
        session != TenantService.sessionGeneration ||
        ref.read(offlineIdentityProvider) != owner) {
      return;
    }
    try {
      await ref.read(incidentChatProvider(comment.incidentId).notifier)
          .correctRejectedText(comment, result);
    } catch (error) {
      if (!context.mounted || session != TenantService.sessionGeneration) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ErrorMessageMapper.map(error))),
      );
    }
  }
}
