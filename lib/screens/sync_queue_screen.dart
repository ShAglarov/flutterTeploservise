import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/incident_queue_preview.dart';
import '../database/database.dart';
import '../providers/connectivity_provider.dart';
import '../providers/offline_edit_permission.dart';
import '../providers/pending_count_provider.dart';
import '../repositories/offline_outbox_repository.dart';
import '../repositories/sync_repository.dart';
import '../services/incident_service.dart';
import '../services/offline_cache_service.dart';
import '../services/offline_tile_warmer.dart';
import '../services/outbox_sync_service.dart';
import '../services/queue_authorization.dart';
import '../services/sync_worker.dart';
import '../services/reconnect_sync.dart';
import '../utils/app_logger.dart';
import '../utils/app_theme.dart';
import '../utils/money_format.dart';
import '../widgets/cashier_outbox_dialog.dart';
import '../widgets/ios_ui.dart';
import '../widgets/access_timing_tile.dart';
import '../widgets/pending_conflict_dialog.dart';

export '../widgets/cashier_outbox_dialog.dart' show discardConfirmedOutboxItem;

final _unsyncedChangesProvider = StreamProvider.autoDispose<List<PendingChangeDb>>((ref) {
  return ref.watch(syncRepositoryProvider).watchUnsyncedChanges();
});

/// Оба экрана используют одну сводку. Известные ошибки остаются видны,
/// даже если вторую очередь ещё не удалось прочитать.
final syncQueueSummaryProvider = Provider.autoDispose((ref) {
  final changes = ref.watch(pendingCountsProvider);
  final outbox = ref.watch(outboxActiveItemsProvider);
  final base = changes.asData?.value ?? const PendingCounts();
  final items = outbox.asData?.value ?? const <OfflineOutboxDb>[];
  final failed = items.where((i) => i.status == OutboxStatus.failedNeedsReview).length;
  final sending = items.where((i) => i.status == OutboxStatus.syncing).length;
  return (
    counts: PendingCounts(
      pending: base.pending + items.length - failed - sending,
      syncing: base.syncing + sending,
      failed: base.failed + failed,
      conflict: base.conflict,
    ),
    hasError: changes.hasError || outbox.hasError,
    loading: changes.isLoading || outbox.isLoading,
  );
});

const stopCheckingConfirmation = 'Приложение перестанет проверять результат. '
    'Если сервер уже сохранил операцию, она останется в системе.';

bool warnIfAccountAlreadySent(BuildContext context, PendingChangeDb change) {
  if (!change.isAccountCreation || change.isUnsentAccountCreation) return false;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(AccountDeleteResult.awaitingConfirmation.message)),
  );
  return true;
}

/// Both queue views capture the repository before showing the dialog. A
/// replacement session may have a completely different row with the same id.
Future<void> discardConfirmedChange(
  BuildContext context,
  WidgetRef ref,
  SyncRepository repo,
  PendingChangeDb change,
) async {
  var message = 'Состояние операции изменилось. Запись не удалена.';
  try {
    final current = identical(repo, ref.read(syncRepositoryProvider));
    if (current && change.isAccountCreation) {
      final result = await repo.cancelAccountCreation(change);
      if (result == AccountDeleteResult.cancelled) return;
      message = result.message;
    } else if (current && await repo.cancelPendingChange(change)) {
      final id = change.entityId ?? 0;
      if (context.mounted && change.entityType == 'incident' && id > 0 &&
          identical(repo, ref.read(syncRepositoryProvider)) && !ref.read(isOfflineProvider)) {
        try {
          await ref.read(incidentServiceProvider).getIncident(id);
        } catch (_) {
          // The local cancellation is complete. Refresh on next sync.
        }
      }
      return;
    }
  } on StateError catch (error) {
    message = error.message;
  } catch (_) {
    message = 'Не удалось удалить запись. Проверьте очередь и повторите попытку.';
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}

Color _syncSecondaryTextColor(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? const Color(0xFFC7C7CC) : const Color(0xFF484850);
}

Color _syncOfflineAccentColor(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? const Color(0xFFFFD08A) : const Color(0xFF7A3B00);
}

Widget _syncSectionHeader(BuildContext context, String text) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        color: _syncSecondaryTextColor(context),
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
      ),
    ),
  );
}

/// OFFLINE (фаза 4.2): очередь синхронизации и данные для работы без сети.
class SyncQueueScreen extends ConsumerStatefulWidget {
  const SyncQueueScreen({super.key});

  @override
  ConsumerState<SyncQueueScreen> createState() => _SyncQueueScreenState();
}

class _SyncQueueScreenState extends ConsumerState<SyncQueueScreen> {
  Object? _manualRequest;
  Timer? _noticeTimer;
  String? _notice;

  void _resetManual() {
    _noticeTimer?.cancel();
    _manualRequest = null;
    _notice = null;
  }

  @override
  void dispose() {
    _resetManual();
    super.dispose();
  }

  Future<void> _syncAllNow() async {
    if (!mounted || _manualRequest != null || ref.read(isOfflineProvider)) return;
    final actor = ref.read(outboxActorScopeProvider);
    final access = ref.read(queueAuthorizationProvider);
    final request = Object();
    bool current() {
      if (!mounted || _manualRequest != request || ref.read(isOfflineProvider) ||
          !identical(access, ref.read(queueAuthorizationProvider))) {
        return false;
      }
      final scope = ref.read(outboxActorScopeProvider);
      return scope.userId == actor.userId && scope.organizationId == actor.organizationId;
    }

    setState(() {
      _manualRequest = request;
      _notice = 'Проверяем профиль и права…';
    });
    String? result;
    try {
      // Общая проверка до ожидания whenIdle. При тайм-ауте не запускаем
      // ещё одну проверку по очереди для каждой из двух служб.
      if (!await access.authorize() || !current() || !access.canSend) {
        result = 'Не удалось подтвердить профиль или права. Повторите отправку.';
        return;
      }
      setState(() => _notice = 'Ждём подтверждения сервера…');
      // Задержка ответа на уже отправленный платёж не повод прерывать
      // запрос, менять его статус или начинать параллельный повтор.
      _noticeTimer = Timer(const Duration(seconds: 12), () {
        if (current()) {
          setState(() => _notice = 'Сервер пока не ответил. Не создавайте операцию повторно.');
        }
      });
      await syncAfterReconnect(
        worker: ref.read(syncWorkerProvider),
        sender: ref.read(outboxSyncServiceProvider),
        isCurrent: () => current() && access.canSend,
      );
    } catch (error) {
      logDebug('Ручная отправка отложена: ${error.runtimeType}');
      result = 'Не удалось проверить отправку. Проверьте очередь и связь с сервером.';
    } finally {
      if (mounted && _manualRequest == request) {
        final message = current() ? result : null;
        setState(() {
          _resetManual();
          _notice = message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(queueAuthorizationProvider, (_, _) => _resetManual());
    ref.listen(isOfflineProvider, (_, _) => _resetManual());
    ref.listen(syncQueueSummaryProvider, (_, next) {
      if (_manualRequest == null && !next.loading && !next.hasError && next.counts.isEmpty) {
        _notice = null;
      }
    });
    final changesAsync = ref.watch(_unsyncedChangesProvider);
    final outboxItems = ref.watch(outboxActiveItemsProvider).asData?.value ?? const <OfflineOutboxDb>[];
    final summary = ref.watch(syncQueueSummaryProvider);
    final counts = summary.counts;
    final hasError = summary.hasError || changesAsync.hasError;
    final loading = summary.loading || changesAsync.isLoading;
    final isOffline = ref.watch(isOfflineProvider);
    final syncing = ref.watch(syncActivityProvider).value?.isSyncing == true ||
        ref.watch(outboxSyncActivityProvider).value?.isSyncing == true;

    final changes = changesAsync.asData?.value ?? const <PendingChangeDb>[];
    final pendingConflicts =
        changes.where((c) => c.syncStatus == 'conflict').toList();
    final outboxConflicts = outboxItems
        .where((it) =>
            it.status == OutboxStatus.failedNeedsReview &&
            it.payloadJson.contains('"_server_conflict":'))
        .toList();
    final totalConflicts = pendingConflicts.length + outboxConflicts.length;
    final hasRetryableFailures =
        changes.any((c) => c.syncStatus == 'failed') ||
            outboxItems.any((it) =>
                it.status == OutboxStatus.failedNeedsReview &&
                !it.payloadJson.contains('"_server_conflict":'));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Синхронизация'),
        actions: [
          if (counts.problems > 0 && !hasRetryableFailures && totalConflicts > 0)
            TextButton(
              key: const Key('sync_queue_compare_conflicts_btn'),
              onPressed: () async {
                if (pendingConflicts.isNotEmpty) {
                  final worker = ref.read(syncWorkerProvider);
                  if (await retryWithConflictReview(
                      context, ref, pendingConflicts.first)) {
                    await worker.syncPending();
                  }
                } else if (outboxConflicts.isNotEmpty) {
                  await retryOutboxWithReview(context, ref, outboxConflicts.first);
                }
              },
              child: const Text('Сравнить правки'),
            )
          else if (counts.problems > 0)
            TextButton(
              onPressed: () async {
                final scope = ref.read(outboxActorScopeProvider);
                final legacyRes =
                    await ref.read(syncRepositoryProvider).retryAllFailed();
                final outboxRes = await ref
                    .read(offlineOutboxRepositoryProvider)
                    .retryAllFailed(
                      organizationId: scope.organizationId,
                      userId: scope.userId,
                    );
                await _syncAllNow();
                final skipped =
                    legacyRes.skippedConflicts + outboxRes.skippedConflicts;
                final retried = legacyRes.retried + outboxRes.retried;
                if (skipped > 0 && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        retried > 0
                            ? 'Повторено: $retried · пропущено конфликтов: $skipped (нужно сравнить правки)'
                            : 'Конфликты ($skipped) не повторяются автоматически — откройте «Сравнить правки»',
                      ),
                      backgroundColor: AppTheme.orange(context),
                    ),
                  );
                }
              },
              child: const Text('Повторить все'),
            ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: IosAdaptiveBody(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
            children: [
              _StatusCard(
                counts: counts,
                loading: loading,
                hasError: hasError,
                isOffline: isOffline,
                syncing: syncing || _manualRequest != null,
                notice: _notice,
                onSyncNow: _syncAllNow,
              ),
              const AccessTimingTile(),
              const SizedBox(height: 18),
              if (ref.watch(canReadOfflineProvider)) ...[
                _syncSectionHeader(context, 'Данные для работы без сети'),
                const _OfflineDataCard(),
                const SizedBox(height: 22),
              ],
              _syncSectionHeader(context, 'Очередь отправки'),
              if (outboxItems.isNotEmpty) ...[
                for (final item in outboxItems)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: IosGlassCard(
                      tintColor: item.status == OutboxStatus.failedNeedsReview
                          ? AppTheme.red(context)
                          : AppTheme.orange(context),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          IosSquircleIcon(
                            icon: OutboxOperationType.isChatOperation(item.operationType)
                                ? Icons.chat_bubble_outline_rounded
                                : Icons.point_of_sale_rounded,
                            color: item.status == OutboxStatus.failedNeedsReview
                                ? AppTheme.red(context)
                                : AppTheme.orange(context),
                            size: 36,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ref.outboxPreview(item),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                                if (item.status == OutboxStatus.syncing)
                                  const Text('Отправляется · удаление недоступно',
                                      style: TextStyle(fontSize: 12))
                                else if (ref.canPreviewOutbox(item) && (item.lastErrorRu ?? '').isNotEmpty)
                                  Text(
                                    item.lastErrorRu!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.red(context),
                                    ),
                                  )
                                else
                                  Text(
                                    item.status == OutboxStatus.failedNeedsReview
                                        ? 'Нужна проверка · попыток: ${item.retryCount}'
                                        : 'Ждёт отправки · попыток: ${item.retryCount}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: _syncSecondaryTextColor(context),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (item.status == OutboxStatus.failedNeedsReview)
                            IconButton(
                              tooltip: OfflineOutboxRepository.decodePayload(item)['_server_conflict'] != null
                                  ? 'Сравнить' : 'Повторить',
                              icon: Icon(OfflineOutboxRepository.decodePayload(item)['_server_conflict'] != null
                                  ? Icons.compare_arrows : Icons.refresh_rounded, size: 20),
                              onPressed: () => retryOutboxWithReview(context, ref, item),
                            ),
                          IconButton(
                            tooltip: item.status == OutboxStatus.syncing
                                ? 'Нельзя удалить во время отправки'
                                : 'Удалить из очереди',
                            icon: const Icon(Icons.delete_outline_rounded, size: 20),
                            color: AppTheme.red(context),
                            onPressed: item.status == OutboxStatus.syncing
                                ? null
                                : () => _deleteOutboxItem(context, ref, item),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
              ],
              changesAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => IosGlassCard(
                  tintColor: AppTheme.red(context),
                  padding: const EdgeInsets.all(16),
                  child: Text('Ошибка чтения очереди: $e'),
                ),
                data: (changes) => (!hasError && !loading && counts.isEmpty &&
                        changes.isEmpty && outboxItems.isEmpty)
                    ? IosGlassCard(
                        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                        child: Column(
                          children: [
                            IosSquircleIcon(
                              icon: Icons.cloud_done_rounded,
                              color: AppTheme.green(context),
                              size: 46,
                              iconSize: 24,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Все изменения отправлены',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Загрузка данных для работы без сети проверяется отдельно',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _syncSecondaryTextColor(context),
                                fontSize: 13.5,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        children: [
                          for (final c in changes)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _ChangeTile(change: c),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteOutboxItem(
    BuildContext context,
    WidgetRef ref,
    OfflineOutboxDb item,
  ) async {
    if (OutboxOperationType.isCashierOperation(item.operationType)) {
      await confirmCashierDiscard(context, ref, item);
      return;
    }
    final chat = OutboxOperationType.isChatOperation(item.operationType);
    final repo = ref.read(offlineOutboxRepositoryProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(chat ? 'Удалить сообщение из очереди?' : 'Удалить операцию из очереди?'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Consumer(builder: (_, dialogRef, _) => Text(
              dialogRef.outboxPreview(item),
              style: const TextStyle(fontWeight: FontWeight.w600),
            )),
            if (item.amount != null) Text('Сумма: ${formatRub(item.amount!)}'),
            if (item.accountNumber?.isNotEmpty == true) Text('ЛС: ${item.accountNumber}'),
            const SizedBox(height: 12),
            Text(item.operationType == OutboxOperationType.foreground
                ? stopCheckingConfirmation
                : 'Очередь больше не отправит эту запись. Локальные вложения будут удалены.'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(
            key: const Key('confirm_delete_outbox_item_btn'),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.red(ctx)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    await discardConfirmedOutboxItem(context, ref, repo, item);
  }
}

class _StatusCard extends ConsumerWidget {
  final PendingCounts counts;
  final bool loading;
  final bool hasError;
  final bool isOffline;
  final bool syncing;
  final String? notice;
  final VoidCallback onSyncNow;

  const _StatusCard({
    required this.counts,
    required this.loading,
    required this.hasError,
    required this.isOffline,
    required this.syncing,
    required this.notice,
    required this.onSyncNow,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final String text;
    final IconData icon;
    final Color color;
    if (hasError) {
      text = 'Не удалось проверить очередь';
      icon = Icons.sync_problem_rounded;
      color = AppTheme.red(context);
    } else if (loading) {
      text = 'Проверяем очередь…';
      icon = Icons.sync_rounded;
      color = AppTheme.accent(context);
    } else if (counts.problems > 0) {
      text = 'Не отправлено: ${counts.unsynced} · ошибок: ${counts.problems}';
      icon = Icons.sync_problem_rounded;
      color = AppTheme.red(context);
    } else if (counts.unsynced > 0) {
      text = isOffline
          ? 'Ждут связи: ${pluralChanges(counts.unsynced)}'
          : 'В очереди: ${pluralChanges(counts.unsynced)}';
      icon = Icons.cloud_upload_rounded;
      color = AppTheme.orange(context);
    } else {
      text = 'Очередь отправки пуста';
      icon = Icons.cloud_done_rounded;
      color = AppTheme.green(context);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor = _syncSecondaryTextColor(context);
    final offlineAccent = _syncOfflineAccentColor(context);
    final orange = AppTheme.orange(context);
    final isOfflineEmpty = !hasError && !loading && counts.isEmpty && isOffline;
    final subtitleText = hasError
        ? 'Данные об отправке могут быть неполными'
        : loading
        ? 'Проверяем правки, платежи и сообщения'
        : isOffline
        ? 'Нет связи с сервером — правки сохранены на устройстве'
        : (counts.isEmpty
            ? 'Нет ожидающих отправки правок, платежей и сообщений'
            : notice ?? 'Нажмите синхронизацию для немедленной отправки');

    final syncButton = syncing
        ? const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          )
        : IosCircleIconButton(
            tooltip: 'Отправить сейчас',
            icon: Icons.sync_rounded,
            iconColor: isOffline || counts.unsynced == 0
                ? onSurface.withAlpha(isDark ? 95 : 80)
                : color,
            onPressed: isOffline || counts.unsynced == 0 ? null : onSyncNow,
          );

    return IosGlassCard(
      tintColor: isOfflineEmpty ? null : color,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IosSquircleIcon(icon: icon, color: color, size: 42, iconSize: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      text,
                      style: TextStyle(
                        color: onSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (!isOfflineEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitleText,
                        style: TextStyle(
                          color: isOffline && !hasError && !loading
                              ? offlineAccent
                              : secondaryColor,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              syncButton,
            ],
          ),
          if (isOfflineEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: orange.withAlpha(isDark ? 34 : 24),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: orange.withAlpha(isDark ? 85 : 70),
                  width: 0.8,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.cloud_off_rounded,
                      size: 16,
                      color: offlineAccent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      subtitleText,
                      style: TextStyle(
                        color: offlineAccent,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OfflineDataCard extends ConsumerWidget {
  const _OfflineDataCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final warmedAt = ref.watch(offlineCacheFreshnessProvider).value;
    final isOffline = ref.watch(isOfflineProvider);
    final cacheService = ref.watch(offlineCacheServiceProvider);
    final warmer = ref.watch(offlineTileWarmerProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final secondaryColor = _syncSecondaryTextColor(context);
    final staleTextColor = _syncOfflineAccentColor(context);
    final orange = AppTheme.orange(context);

    String fmt(DateTime d) {
      final l = d.toLocal();
      String two(int v) => v.toString().padLeft(2, '0');
      return '${two(l.day)}.${two(l.month)}.${l.year} ${two(l.hour)}:${two(l.minute)}';
    }

    final stale = warmedAt != null &&
        DateTime.now().difference(warmedAt) > OfflineCacheService.staleAfter;

    return ValueListenableBuilder<OfflineWarmProgress>(
      valueListenable: cacheService.progress,
      builder: (context, warmProgress, _) {
        final busy = warmProgress.running;
        final hasSteps = warmProgress.totalSections > 0;
        final stats = [
          if (hasSteps) 'Разделы ${warmProgress.doneSections} из ${warmProgress.totalSections}',
          if (warmProgress.downloadedAccounts > 0) 'Лицевые счета ${warmProgress.downloadedAccounts}',
          if (warmProgress.downloadedDocs > 0) 'Документы ${warmProgress.downloadedDocs}',
        ];
        final error = warmProgress.lastError;
        return IosGlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IosSquircleIcon(
                    icon: Icons.offline_pin_rounded,
                    color: stale ? orange : AppTheme.accent(context),
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          busy
                              ? (warmProgress.currentLabel.isNotEmpty
                                  ? 'Загрузка: ${warmProgress.currentLabel}'
                                  : 'Загрузка базы на устройство...')
                              : (warmedAt == null
                                  ? 'Кэш ещё не загружался'
                                  : 'Обновлены ${fmt(warmedAt)}'),
                          style: TextStyle(
                            color: stale && !busy ? staleTextColor : onSurface,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (busy && hasSteps)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: LinearProgressIndicator(
                              value: warmProgress.fraction,
                              backgroundColor: onSurface.withAlpha(25),
                              minHeight: 4,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          )
                        else if (!busy && stale)
                          Text(
                            'Данные могли устареть — рекомендуется обновить',
                            style: TextStyle(
                              color: staleTextColor,
                              fontSize: 12.5,
                              height: 1.3,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                busy
                    ? (hasSteps ? stats.join(' · ') : 'Проверяем, какие разделы нужно обновить.')
                    : error != null
                    ? '$error. ${warmedAt == null ? 'Повторите загрузку перед работой без сети.' : 'Доступны ранее сохранённые данные.'}'
                    : warmedAt == null
                    ? 'Перед работой без сети загрузите данные на устройство.'
                    : 'Доступные вам разделы сохранены на устройстве.',
                style: TextStyle(
                  fontSize: 13,
                  color: secondaryColor,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final textScale =
                      MediaQuery.textScalerOf(context).scale(14) / 14.0;
                  final stackButtons =
                      constraints.maxWidth < 360 || textScale >= 1.25;
                  final buttonStyle = ButtonStyle(
                    minimumSize: WidgetStateProperty.all(const Size(0, 44)),
                    padding: WidgetStateProperty.all(
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                  );
                  final refreshButton = FilledButton.tonalIcon(
                    style: buttonStyle,
                    onPressed: isOffline || busy
                        ? null
                        : () => cacheService.warmCache(force: true),
                    icon: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, size: 18),
                    label: Text(
                      !busy
                          ? 'Обновить сейчас'
                          : hasSteps
                          ? 'Загрузка ${warmProgress.doneSections}/${warmProgress.totalSections}'
                          : 'Проверка…',
                      textAlign: TextAlign.center,
                    ),
                  );
                  final mapButton = ValueListenableBuilder<TileWarmProgress>(
                    valueListenable: warmer.progress,
                    builder: (context, p, _) => p.running
                        ? OutlinedButton.icon(
                            style: buttonStyle,
                            onPressed: warmer.cancel,
                            icon: const Icon(Icons.stop_rounded, size: 18),
                            label: Text(
                              'Карта: ${p.done}/${p.total}',
                              textAlign: TextAlign.center,
                            ),
                          )
                        : OutlinedButton.icon(
                            style: buttonStyle,
                            onPressed: isOffline
                                ? null
                                : () => warmer.warmAroundObjects(force: true),
                            icon: const Icon(Icons.map_outlined, size: 18),
                            label: const Text(
                              'Загрузить карту',
                              textAlign: TextAlign.center,
                            ),
                          ),
                  );
                  if (stackButtons) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        refreshButton,
                        const SizedBox(height: 8),
                        mapButton,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: refreshButton),
                      const SizedBox(width: 10),
                      Expanded(child: mapButton),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Text(
                'Карта: окрестности котельных и домов, до ~60 МБ.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: secondaryColor,
                  height: 1.35,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ChangeTile extends ConsumerWidget {
  final PendingChangeDb change;

  const _ChangeTile({required this.change});

  static const _entityNames = {
    'incident': 'Инцидент',
    'incident_comment': 'Комментарий',
    'incident_photo': 'Фото',
    'boiler_house': 'Котельная',
    'saved_location': 'Дом',
    'management_company': 'Управляющая компания',
    'account': 'Лицевой счёт',
  };

  static const _actionNames = {
    'create': 'создание',
    'update': 'изменение',
    'delete': 'удаление',
    'comment': 'комментарий',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final entity = _entityNames[change.entityType] ?? change.entityType;
    final action = _actionNames[change.actionType] ?? change.actionType;
    final id = change.entityId ?? 0;
    final title = StringBuffer('$entity — $action');
    if (id > 0 && change.entityType == 'incident') title.write(' №$id');
    final detail = ref.changePreview(change);

    final (Color color, IconData icon, String status) = switch (change.syncStatus) {
      'failed' => (AppTheme.red(context), Icons.error_outline_rounded, 'Сервер отклонил'),
      'conflict' => (Colors.deepOrange, Icons.call_split_rounded, 'Конфликт'),
      'syncing' => (AppTheme.accent(context), Icons.sync_rounded, 'Отправляется'),
      _ => (AppTheme.orange(context), Icons.schedule_rounded, 'Ждёт отправки'),
    };
    final problem = change.syncStatus == 'failed' || change.syncStatus == 'conflict';

    return IosGlassCard(
      tintColor: problem ? color : null,
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IosSquircleIcon(icon: icon, color: color, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toString(),
                  style: TextStyle(
                    color: onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _syncSecondaryTextColor(context),
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    IosStatusPill(label: status, color: color),
                    Text(
                      '${_time(change.createdAt)}'
                      '${(change.retryCount ?? 0) > 0 ? ' · попыток: ${change.retryCount}' : ''}',
                      style: TextStyle(
                        fontSize: 12,
                        color: _syncSecondaryTextColor(context),
                      ),
                    ),
                  ],
                ),
                if (ref.canPreviewChange(change) && change.lastError != null && change.syncStatus != 'syncing') ...[
                  const SizedBox(height: 6),
                  Text(
                    change.lastError!,
                    style: TextStyle(fontSize: 12, color: color),
                  ),
                ],
              ],
            ),
          ),
          if (change.syncStatus != 'syncing')
            PopupMenuButton<String>(
              icon: Icon(Icons.more_horiz_rounded, color: onSurface.withAlpha(150)),
              onSelected: (v) => v == 'retry' ? _retry(context, ref) : _delete(context, ref),
              itemBuilder: (_) => [
                if (problem)
                  PopupMenuItem(
                    value: 'retry',
                    child: Text(change.syncStatus == 'conflict'
                        ? 'Сравнить правки'
                        : 'Повторить'),
                  ),
                const PopupMenuItem(value: 'delete', child: Text('Удалить из очереди')),
              ],
            ),
        ],
      ),
    );
  }

  static String _time(DateTime d) {
    final l = d.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(l.day)}.${two(l.month)} ${two(l.hour)}:${two(l.minute)}';
  }

  Future<void> _retry(BuildContext context, WidgetRef ref) async {
    final worker = ref.read(syncWorkerProvider);
    if (await retryWithConflictReview(context, ref, change)) {
      await worker.syncPending();
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    if (warnIfAccountAlreadySent(context, change)) return;
    final repo = ref.read(syncRepositoryProvider);
    final entity = _entityNames[change.entityType] ?? change.entityType;
    final action = _actionNames[change.actionType] ?? change.actionType;
    final id = change.entityId ?? 0;
    final title = StringBuffer('$entity — $action');
    if (id > 0 && change.entityType == 'incident') title.write(' №$id');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить из очереди?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title.toString(),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Consumer(builder: (_, dialogRef, _) {
              final detail = dialogRef.changePreview(change);
              if (detail == null || detail.trim().isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(detail, style: const TextStyle(fontSize: 13)),
              );
            }),
            const SizedBox(height: 8),
            const Text(
              'Очередь перестанет отправлять правку. '
              'Удаление не отменит уже принятые сервером изменения.',
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.red(context)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await discardConfirmedChange(context, ref, repo, change);
  }
}
