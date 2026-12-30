import 'dart:async';
import 'dart:developer' as dev;
import 'package:universal_io/universal_io.dart';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';
import '../database/offline_identity.dart';
import '../database/database.dart';
import '../models/incident_models.dart';
import '../services/permission_service.dart';
import '../repositories/offline_outbox_repository.dart';
import '../repositories/sync_repository.dart';
import '../services/comment_service.dart';
import '../services/outbox_sync_service.dart';
import '../services/realtime_service.dart';
import '../services/sync_worker.dart';
import '../services/server_reachability_service.dart';
import '../services/user_service.dart';
import '../services/tenant_service.dart';
import '../utils/chat_resilience.dart';
import '../utils/network_errors.dart';
import '../utils/offline_write.dart';
import 'connectivity_provider.dart';
import 'offline_edit_permission.dart';
import 'incident_access.dart';

part 'chat_providers.g.dart';

/// Время последней успешной загрузки/догрузки чата инцидента (для бейджа SWR).
final chatFreshnessProvider =
    FutureProvider.autoDispose.family<DateTime?, int>((ref, incidentId) async {
  ref.watch(offlineIdentityProvider);
  if (incidentId <= 0 || !ref.watch(canReadIncidentChatProvider)) return null;
  return ref.watch(syncRepositoryProvider).getChatSyncedAt(incidentId);
});

@riverpod
class IncidentChat extends _$IncidentChat {
  static const _uuid = Uuid();
  void Function()? _readLocal;

  @override
  Stream<List<IncidentComment>> build(int incidentId) {
    ref.watch(offlineIdentityProvider);
    if (!ref.watch(canReadIncidentChatProvider)) return Stream.value(const []);
    final syncRepo = ref.watch(syncRepositoryProvider);
    final outboxRepo = ref.watch(offlineOutboxRepositoryProvider);
    final scope = ref.watch(outboxActorScopeProvider.select(
      (actor) => (organizationId: actor.organizationId, userId: actor.userId),
    ));
    final realtime = ref.watch(realtimeServiceProvider);
    ref.onDispose(syncRepo.trackActiveChat(incidentId));

    // При переподключении WebSocket автоматически догружаем пропущенные
    // сообщения через catch-up (?after_id=maxId), не перекачивая всю историю.
    final reconnectSub = realtime.onReconnect.listen((_) {
      catchUp().ignore();
    });

    // При переходе ConnectivityService в online тоже делаем catch-up.
    ref.listen<ConnectionStatus>(effectiveConnectionStatusProvider, (prev, next) {
      if (prev != ConnectionStatus.online && next == ConnectionStatus.online) {
        catchUp().ignore();
      }
    });

    final controller = StreamController<List<IncidentComment>>();
    // Читаем обе части истории после фиксации записи. Два независимых
    // watch() могут убрать локальный пузырь до появления ответа сервера.
    // Если во время чтения пришли изменения, дочитываем последнее состояние.
    final session = ref;
    bool active() => session.mounted && session.read(canReadIncidentChatProvider);
    var reading = false;
    var dirty = false;
    List<IncidentCommentDb>? lastRows;
    List<OfflineOutboxDb>? lastQueue;
    Map<int, ChatDelivery>? lastDelivery;
    var server = <IncidentComment>[];
    Future<void> readLocal() async {
      dirty = true;
      if (reading || !active()) return;
      reading = true;
      try {
        do {
          dirty = false;
          try {
            // Очередь первой: при подтверждении между SELECT новая запись
            // уже попадёт во второй запрос, а client_message_id уберёт дубль.
            final pending = await outboxRepo.activeChatItems(
              organizationId: scope.organizationId,
              userId: scope.userId,
              incidentId: incidentId,
            ).get();
            if (!active()) return;
            final changes = await syncRepo.pendingChatChanges(incidentId);
            if (!active()) return;
            final delivery = <int, ChatDelivery>{
              for (final entry in changes.entries)
                entry.key: SyncRepository.chatDelivery(entry.value),
            };
            final rows = await syncRepo.commentRowsForIncident(incidentId).get();
            if (!active()) return;
            // Запись, ручная сверка и захват очереди часто дают одну и ту же
            // ленту. В чате pending и syncing показываются одними часами.
            // Сравниваем только в рамках этой подписки, БД не меняем.
            final queue = [
              for (final item in pending)
                item.copyWith(
                  status: item.status == OutboxStatus.syncing ? OutboxStatus.pending : item.status,
                  updatedAt: item.clientCreatedAt,
                ),
            ];
            if (!listEquals(rows, lastRows) || !mapEquals(delivery, lastDelivery)) {
              server = [
                for (final row in rows)
                  syncRepo.commentFromRow(row, delivery: delivery[row.backendId]),
              ];
              lastDelivery = delivery;
            } else if (listEquals(queue, lastQueue)) {
              continue;
            }
            controller.add(mergeServerAndOutboxComments(
              incidentId: incidentId,
              serverComments: server,
              pendingOutbox: pending,
            ));
            lastRows = rows;
            lastQueue = queue;
          } catch (e, stack) {
            lastRows = null;
            if (active()) controller.addError(e, stack);
          }
        } while (dirty && active());
      } finally {
        reading = false;
      }
    }

    _readLocal = readLocal;
    final changes = syncRepo.chatChanges.listen((_) => readLocal());
    // У отправителя может не быть WS-эха. Сверяем запись после завершения
    // отправки даже при пропуске уведомления локальной базы в фоне.
    ref.listen(outboxSyncActivityProvider, (_, next) {
      final activity = next.value;
      if (activity != null && !activity.isSyncing && activity.lastSyncedCount > 0) {
        unawaited(readLocal());
      }
    });
    // Riverpod запрещает чтение прав внутри onResume. Проверяем их после
    // возобновления подписки, до первого обращения к локальным данным.
    ref.onResume(() => scheduleMicrotask(readLocal));
    ref.onDispose(() {
      _readLocal = null;
      reconnectSub.cancel();
      changes.cancel();
      controller.close();
    });
    unawaited(readLocal());

    _initialize(incidentId);
    return controller.stream;
  }

  /// Чистая функция объединения серверных сообщений из Drift и оптимистичных
  /// записей из `offline_outbox` с дедупликацией по `client_message_id`.
  static List<IncidentComment> mergeServerAndOutboxComments({
    required int incidentId,
    required List<IncidentComment> serverComments,
    required List<OfflineOutboxDb> pendingOutbox,
  }) {
    // WS может принести подтверждение до HTTP. Не прячем сообщение
    // другого автора с таким же ключом и не сравниваем по тексту.
    if (serverComments.any((c) => c.localPendingChangeId != null)) {
      final confirmed = {
        for (final c in serverComments)
          if (c.id > 0 && c.clientMessageId?.isNotEmpty == true)
            (c.incidentId, c.userId, c.clientMessageId),
      };
      serverComments = [
        for (final c in serverComments)
          if (c.localPendingChangeId == null ||
              !confirmed.contains((c.incidentId, c.userId, c.clientMessageId)))
            c,
      ];
    }
    if (pendingOutbox.isEmpty) return serverComments;

    final deliveredClientIds = <String>{
      for (final c in serverComments)
        if (c.clientMessageId != null && c.clientMessageId!.isNotEmpty)
          c.clientMessageId!,
    };

    final merged = List<IncidentComment>.from(serverComments);
    final sending = <IncidentComment>[];
    for (final item in pendingOutbox) {
      if (deliveredClientIds.contains(item.idempotencyKey)) {
        // Сервер уже доставил (HTTP/WS) и записал в Drift — без дублей и мигания.
        continue;
      }
      final payload = OfflineOutboxRepository.decodePayload(item);
      final text = (payload['text'] as String?) ?? '';
      final localFilePath = payload['local_file_path'] as String?;
      final attachmentName = payload['attachment_name'] as String?;
      final authorName = payload['author_name'] as String?;
      final userId = (payload['user_id'] as int?) ??
          (item.userId > 0 ? item.userId : null);

      // Новые реплики идут в порядке отправки из activeChatItems. Если часы
      // телефона отстают, подтверждение первой не должно сдвигать вторую
      // перед ней. Старые ошибки и отложенные повторы остаются в истории.
      final firstAttempt = (item.status == OutboxStatus.pending || item.status == OutboxStatus.syncing) &&
          item.retryCount == 0 && item.lastErrorRu == null && item.nextRetryAt == null;
      (firstAttempt ? sending : merged).add(
        IncidentComment(
          id: -item.id,
          incidentId: incidentId,
          text: text.isNotEmpty
              ? text
              : (attachmentName != null ? '📎 $attachmentName' : ''),
          createdAt: item.clientCreatedAt.toUtc().toIso8601String(),
          userId: userId,
          senderName: authorName,
          clientMessageId: item.idempotencyKey,
          attachmentName: attachmentName,
          localAttachmentPath: localFilePath,
          localOutboxStatus: item.status,
          localOutboxId: item.id,
          localOutboxError: item.lastErrorRu,
        ),
      );
    }

    if (merged.length > serverComments.length) {
      merged.sort((a, b) {
        final da = DateTime.tryParse(a.createdAt) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final db = DateTime.tryParse(b.createdAt) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final time = da.compareTo(db);
        if (time != 0) return time;
        // Drift хранит время с точностью до секунды. Не меняем порядок
        // соседних сообщений при добавлении/удалении пузыря из очереди.
        if (a.id > 0 && b.id > 0) return a.id.compareTo(b.id);
        if (a.id > 0 || b.id > 0) return a.id > 0 ? -1 : 1;
        return b.id.compareTo(a.id);
      });
    }
    merged.addAll(sending);
    return merged;
  }

  Future<void> _initialize(int incidentId) async {
    if (incidentId < 0) return;
    final session = ref;
    try {
      await catchUp();
      if (session.mounted && session.read(canReadIncidentChatProvider) && !ref.read(isOfflineProvider)) {
        ref.read(realtimeServiceProvider).connect();
      }
    } catch (e) {
      dev.log('ChatProvider: Initialization failed (using SWR cache): $e', name: 'Chat');
    }
  }

  /// Догоняющая догрузка пропущенных сообщений (`?after_id=maxId`).
  ///
  /// При ручном обновлении проверяем и пропуски до последнего известного ID.
  Future<int> catchUp({bool forceFull = false}) async {
    if (!ref.read(canReadIncidentChatProvider)) return 0;
    if (forceFull) _readLocal?.call();
    if (incidentId < 0 || ref.read(isOfflineProvider)) return 0;
    final session = ref;
    try {
      final commentService = ref.read(commentServiceProvider);
      final syncRepo = ref.read(syncRepositoryProvider);

      final scope = 'incident_comment:$incidentId';
      for (var attempt = 0; attempt < 3; attempt++) {
        final version = syncRepo.snapshotVersion(scope);
        // Превью, WS и свой POST могут опередить пропущенный ответ коллеги.
        // Курсор передвигает только успешная загрузка истории.
        final after = forceFull ? null : await syncRepo.chatHistoryCursor(incidentId);
        if (!session.mounted || !session.read(canReadIncidentChatProvider)) return 0;
        final fetched = await commentService.getComments(incidentId, afterId: after);
        if (!session.mounted || !session.read(canReadIncidentChatProvider)) return 0;
        final saved = await syncRepo.applySnapshotIfCurrent(scope, version, () async {
          if (after == null) {
            await syncRepo.replaceChatHistory(incidentId, fetched);
          } else {
            await syncRepo.appendChatHistory(incidentId, after, fetched);
          }
        });
        if (!session.mounted || !session.read(canReadIncidentChatProvider)) return 0;
        if (!saved) continue;
        if (forceFull || fetched.isNotEmpty) _readLocal?.call();
        ref.invalidate(chatFreshnessProvider(incidentId));
        return fetched.length;
      }
      return 0;
    } catch (e) {
      dev.log('ChatProvider: catchUp skipped/failed: $e', name: 'Chat');
      return 0;
    }
  }

  /// Отправляет текстовое сообщение и/или фото/файл в чат инцидента.
  ///
  /// - Генерирует стабильный `client_message_id` (UUID) и `Idempotency-Key`.
  /// - При наличии вложения копирует файл в постоянную локальную папку приложения
  ///   (не `/tmp`), чтобы файл не пропал при долгом офлайне.
  /// - При отсутствии сети или сетевом обрыве кладёт запись в `offline_outbox`
  ///   (`operation_type: 'incident_chat_message'`) и сразу рисует Optimistic UI.
  Future<WriteOutcome> sendComment(
    String text, {
    String? attachmentPath,
    Uint8List? attachmentBytes,
    String? attachmentName,
    Directory? permanentAttachmentsDir,
  }) async {
    final trimmed = text.trim();
    final hasFileBytes = attachmentBytes != null && attachmentBytes.isNotEmpty;
    final hasFilePath =
        attachmentPath != null && attachmentPath.trim().isNotEmpty;
    final hasAttachment = hasFileBytes || hasFilePath;
    if (trimmed.isEmpty && !hasAttachment) {
      return WriteOutcome.sent;
    }

    if (!ref.read(permissionStateProvider).canPostIncidentComment) {
      throw StateError('Нет права отправлять сообщения в этот чат');
    }
    final syncRepo = ref.read(syncRepositoryProvider);
    final me = ref.read(currentUserProvider).value;
    final session = ref;
    final generation = TenantService.sessionGeneration;
    final initialScope = ref.read(outboxActorScopeProvider);
    final outboxRepo = ref.read(offlineOutboxRepositoryProvider);
    void verifySender() {
      if (!session.mounted || generation != TenantService.sessionGeneration ||
          !session.read(permissionStateProvider).canPostIncidentComment) {
        throw StateError('Сеанс чата или права отправки изменились');
      }
      final actor = session.read(outboxActorScopeProvider);
      final owner = session.read(offlineIdentityProvider);
      if (actor.organizationId <= 0 ||
          actor.userId <= 0 ||
          owner.org != actor.organizationId ||
          owner.user != actor.userId ||
          actor.organizationId != initialScope.organizationId ||
          actor.userId != initialScope.userId ||
          me != null && me.id != actor.userId) {
        throw StateError('Сменился автор сообщения');
      }
    }
    verifySender();
    final allowOffline = ref.read(canEditOfflineProvider);
    if ((incidentId < 0 || ref.read(isOfflineProvider)) && !allowOffline) {
      throw const OfflineWriteNotPermitted();
    }

    // Инцидент создан без сети (отрицательный tempId): используем зависимую
    // очередь pending_changes, чтобы комментарий ушёл после получения realId.
    if (incidentId < 0 && !hasAttachment) {
      await syncRepo.addCommentOffline(
        incidentId: incidentId,
        text: trimmed.isNotEmpty ? trimmed : '📎 ${attachmentName ?? 'Вложение'}',
        userId: initialScope.userId,
        organizationId: initialScope.organizationId,
        authorName: me?.fullName ?? me?.username,
        authorAvatarUrl: me?.avatarUrl,
      );
      return WriteOutcome.queued;
    }

    final clientMsgId = _uuid.v4();
    String? permanentFilePath;
    String? resolvedFileName = attachmentName;

    if (hasFileBytes) {
      resolvedFileName ??= 'attachment';
    } else if (hasFilePath) {
      permanentFilePath = await copyChatAttachmentToPermanentStorage(
        attachmentPath,
        baseDir: permanentAttachmentsDir,
      );
      resolvedFileName ??= attachmentPath
          .split(RegExp(r'[/\\]'))
          .where((s) => s.isNotEmpty)
          .last;
    }

    Future<WriteOutcome> enqueueToOutbox() async {
      final scope = initialScope;
      verifySender();
      if (!allowOffline || !session.read(canEditOfflineProvider)) throw const OfflineWriteNotPermitted();
      final preview = trimmed.isNotEmpty
          ? (trimmed.length > 48 ? '${trimmed.substring(0, 48)}…' : trimmed)
          : '📎 ${resolvedFileName ?? 'Файл'}';
      final blobKey = hasFileBytes ? 'chat:$clientMsgId' : null;
      await outboxRepo.transaction(() async {
        if (blobKey != null) {
          await outboxRepo.blobs.put(blobKey, attachmentBytes!,
              name: resolvedFileName, pinned: true);
        }
        final parent = await syncRepo.resolveIncidentId(incidentId);
        verifySender();
        await outboxRepo.enqueue(
          organizationId: scope.organizationId,
          userId: scope.userId,
          idempotencyKey: clientMsgId,
          operationType: OutboxOperationType.incidentChatMessage,
          title: 'Чат #$parent: $preview',
          endpoint: hasAttachment
              ? '/incidents/$parent/comments/with-attachment'
              : '/incidents/$parent/comments/',
          method: 'POST',
          payload: {
            'incident_id': parent,
            'text': trimmed,
            'client_message_id': clientMsgId,
            'user_id': scope.userId,
            'author_name': ?(me?.fullName ?? me?.username),
            'local_file_path': ?permanentFilePath,
            'attachment_name': ?resolvedFileName,
            'attachment_blob': ?blobKey,
          },
          docId: parent,
        );
        verifySender();
      });
      if (session.mounted) _readLocal?.call();
      return WriteOutcome.queued;
    }

    // Копия уже создана, но запись может быть запрещена за время копирования.
    // Удаляем только свою копию, если транзакция не состоялась.
    Future<void> removeCopy() async {
      if (permanentFilePath == null) return;
      try {
        final file = File(permanentFilePath);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }

    try {
      verifySender();
      if (allowOffline || ref.read(isOfflineProvider) || incidentId < 0) {
        return await enqueueToOutbox();
      }
      final commentService = ref.read(commentServiceProvider);
      final IncidentComment newComment;
      if (hasFileBytes) {
        newComment = await commentService.postCommentWithAttachmentBytes(
          incidentId,
          bytes: attachmentBytes,
          fileName: resolvedFileName ?? 'attachment',
          text: trimmed,
          idempotencyKey: clientMsgId,
          clientMessageId: clientMsgId,
        );
      } else if (permanentFilePath != null) {
        newComment = await commentService.postCommentWithAttachment(
          incidentId,
          filePath: permanentFilePath,
          text: trimmed,
          fileName: resolvedFileName,
          idempotencyKey: clientMsgId,
          clientMessageId: clientMsgId,
        );
      } else {
        newComment = await commentService.postComment(
          incidentId,
          trimmed,
          idempotencyKey: clientMsgId,
          clientMessageId: clientMsgId,
        );
      }

      verifySender();
      await syncRepo.saveConfirmedComment(newComment);
      if (session.mounted) _readLocal?.call();

      // Успешно отправлено — локальная временная копия больше не нужна.
      await removeCopy();
      return WriteOutcome.sent;
    } catch (e) {
      await removeCopy();
      if (!allowOffline && isNetworkError(e)) {
        throw const OfflineWriteNotPermitted();
      }
      dev.log('ChatProvider: Failed to send comment: $e', name: 'Chat');
      rethrow;
    }
  }

  // Обе очереди нумеруют команды с единицы. Перед действием заново
  // сверяем тип, инцидент и автора, в том числе для устаревшей кнопки.
  bool Function() _commandGuard({required bool retry}) {
    final session = ref;
    final generation = TenantService.sessionGeneration;
    final actor = session.read(outboxActorScopeProvider);
    return () {
      if (!session.mounted || generation != TenantService.sessionGeneration) return false;
      final owner = session.read(offlineIdentityProvider);
      final current = session.read(outboxActorScopeProvider);
      return actor.organizationId > 0 && actor.userId > 0 &&
          current.organizationId == actor.organizationId && current.userId == actor.userId &&
          owner.user == actor.userId && owner.org == actor.organizationId &&
          session.read(permissionStateProvider).canPostIncidentComment &&
          (!retry || session.read(writeAccessProvider));
    };
  }

  Future<void> retryLocalMessage(IncidentComment comment) {
    final id = comment.localOutboxId;
    if (id != null) return retryPendingMessage(id);
    return _changeLocalText(comment.id, comment.localPendingChangeId, retry: true);
  }

  Future<void> retryPendingMessage(int outboxId) => _changeOutbox(outboxId, retry: true);

  Future<void> deletePendingMessage(int outboxId) => _changeOutbox(outboxId, retry: false);

  Future<void> _changeOutbox(int id, {required bool retry}) async {
    final allowed = _commandGuard(retry: retry);
    if (!allowed()) throw StateError('Отправка сообщений недоступна');
    final actor = ref.read(outboxActorScopeProvider);
    final repo = ref.read(offlineOutboxRepositoryProvider);
    final parent = await ref.read(syncRepositoryProvider).resolveIncidentId(incidentId);
    final row = await repo.getById(id);
    if (row == null || !allowed() || row.docId != parent ||
        row.organizationId != actor.organizationId || row.userId != actor.userId ||
        !OutboxOperationType.isChatOperation(row.operationType)) {
      throw StateError('Сообщение недоступно');
    }
    final data = OfflineOutboxRepository.decodePayload(row);
    if ((data['incident_id'] ?? parent) != parent ||
        (data['user_id'] ?? actor.userId) != actor.userId ||
        (data['organization_id'] ?? actor.organizationId) != actor.organizationId) {
      throw StateError('Изменился автор или инцидент');
    }
    if (retry) {
      final restored = await repo.transaction(() async {
        if (await repo.getById(id) != row || !allowed()) return false;
        return repo.retryItem(id);
      });
      if (restored && allowed()) await ref.read(outboxSyncServiceProvider).syncNow();
    } else {
      await repo.deleteItem(id, expected: row, stillCurrent: allowed);
    }
  }

  Future<void> correctRejectedText(IncidentComment comment, String text) =>
      _changeLocalText(comment.id, comment.localPendingChangeId,
          retry: true, correction: (comment, text));

  Future<void> _changeLocalText(int temp, int? id, {
    required bool retry,
    (IncidentComment, String)? correction,
  }) async {
    final allowed = _commandGuard(retry: retry);
    if (!allowed() || temp >= 0 || retry && id == null) {
      throw StateError('Действие с сообщением недоступно');
    }
    final actor = ref.read(outboxActorScopeProvider);
    final repo = ref.read(syncRepositoryProvider);
    final changed = await repo.transaction(() async {
      final parent = await repo.resolveIncidentId(incidentId);
      final change = (await repo.pendingChatChanges(parent))[temp];
      if (change == null || id != null && id != change.id) {
        if (correction != null) throw StateError('Сообщение уже изменилось');
        return false;
      }
      final data = SyncRepository.decodePayload(change);
      if ((data['user_id'] ?? actor.userId) != actor.userId ||
          (data['organization_id'] ?? actor.organizationId) != actor.organizationId ||
          await repo.localCommentAuthor(temp) != actor.userId || !allowed()) {
        throw StateError('Нет доступа к сообщению');
      }
      if (correction != null) {
        await repo.correctCommentText(correction.$1, correction.$2, allowed: allowed);
        return true;
      }
      return retry ? repo.retryPendingChange(change.id) : repo.cancelPendingChange(change);
    });
    if (changed && retry && allowed()) await ref.read(syncWorkerProvider).syncNow();
  }

  /// Редактирует текст собственного отправленного комментария и обновляет локальный кэш.
  Future<IncidentComment> editComment(int commentId, String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Текст сообщения не может быть пустым');
    }
    if (commentId <= 0 || incidentId <= 0) {
      throw StateError('Можно редактировать только отправленные сообщения');
    }
    final session = ref;
    final commentService = ref.read(commentServiceProvider);
    final syncRepo = ref.read(syncRepositoryProvider);
    final updated = await commentService.updateComment(incidentId, commentId, trimmed);
    await syncRepo.saveConfirmedComment(updated);
    if (session.mounted) _readLocal?.call();
    return updated;
  }

  /// Удаляет комментарий (локальный из outbox/pending_changes или серверный).
  Future<void> deleteComment(int commentId, {int? outboxId, int? pendingChangeId}) async {
    if (outboxId != null) {
      await deletePendingMessage(outboxId);
      return;
    }
    final syncRepo = ref.read(syncRepositoryProvider);
    if (commentId < 0) {
      await _changeLocalText(commentId, pendingChangeId, retry: false);
      return;
    }
    final commentService = ref.read(commentServiceProvider);
    await commentService.deleteComment(incidentId, commentId);
    await syncRepo.deleteComment(commentId);
  }
}
