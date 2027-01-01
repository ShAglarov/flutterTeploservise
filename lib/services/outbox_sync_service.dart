import 'dart:async';
import 'package:universal_io/universal_io.dart';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';
import '../models/incident_models.dart';
import '../models/permission_key.dart';
import '../utils/offline_write.dart' show deletionVersion;
import '../repositories/offline_outbox_repository.dart';
import '../repositories/sync_repository.dart';
import '../utils/app_logger.dart';
import '../utils/error_message_mapper.dart';
import '../utils/network_errors.dart';
import '../utils/delivery_retry.dart';
import '../providers/connectivity_provider.dart';
import 'base_api_service.dart';
import 'house_write_access.dart';
import 'queue_authorization.dart';
import 'offline_billing.dart';
import 'offline_cache_interceptor.dart';
import 'offline_media_cache.dart';
import 'offline_mutation_router.dart';
import 'offline_document_files.dart';
import 'permission_service.dart';
import 'comment_replay_access.dart';
import 'retry_interceptor.dart';
import 'server_reachability_service.dart';
import '../providers/offline_edit_permission.dart';

/// Состояние работы фонового синхронизатора `OutboxSyncService`.
class OutboxSyncActivity {
  final bool isSyncing;
  final int lastSyncedCount;
  final DateTime? lastCompletedAt;

  const OutboxSyncActivity({
    this.isSyncing = false,
    this.lastSyncedCount = 0,
    this.lastCompletedAt,
  });
}

final outboxSyncServiceProvider = Provider<OutboxSyncService>((ref) {
  final service = OutboxSyncService(
    repository: ref.watch(offlineOutboxRepositoryProvider),
    dio: ref.watch(dioProvider),
    actorScope: () => ref.read(outboxActorScopeProvider),
    authorization: ref.watch(queueAuthorizationProvider),
    commentAccess: commentReplayAccess(ref),
    isServerUnreachable: () => ref.read(isOfflineProvider),
    probeServer: () => ref.read(serverReachabilityProvider.notifier).probeNow(),
    syncRepository: ref.watch(syncRepositoryProvider),
    canReplay: () => ref.read(canEditOfflineProvider),
    allowMutation: (payload) {
      final rights = ref.read(permissionStateProvider);
      if (!rights.isLoaded) return null;
      return ref.read(canEditOfflineProvider) &&
          (payload['report'] == true && rights.hasReportAccess ||
           rights.hasPermission(payload['permission'] as String) ||
           rights.hasPermission(payload['alternative'] as String? ?? ''));
    },
  );
  ref.onDispose(service.dispose);
  return service;
});

final outboxSyncActivityProvider = StreamProvider<OutboxSyncActivity>((ref) {
  return ref.watch(outboxSyncServiceProvider).activity;
});

/// Фоновый синхронизатор офлайн-очереди кассы (`offline_outbox`).
///
/// Гарантии:
/// - Отправка строго в порядке FIFO (`client_created_at ASC`).
/// - Постоянный `Idempotency-Key` на каждой попытке.
/// - Защита от Poison Pill: бизнес-ошибка `400/403/404/422` переводит конкретную
///   запись в `failed_needs_review` с понятной русской причиной, а остальные
///   независимые записи продолжают отправляться!
/// - Никогда молча не удаляет несинхронизированные платежи.
class OutboxSyncService {
  final OfflineOutboxRepository _repository;
  final Dio _dio;
  final OutboxActorScope Function() _actorScope;
  final CommentReplayAccess? commentAccess;
  final bool Function() _isServerUnreachable;
  final QueueAuthorization? _authorization;
  bool get _canSend => !_disposed && (_authorization?.canSend ?? true);
  final Future<bool> Function()? _probeServer;
  StreamSubscription<void>? _inserts;
  final _wake = DeliveryWakeup();
  final SyncRepository? _syncRepository;
  final bool? Function(Map<String, dynamic>)? _allowMutation;
  final bool Function()? canReplay;

  static const periodicInterval = Duration(seconds: 30);
  static const maxServer500Retries = 10;

  bool _isSyncing = false;
  Completer<void>? _idle;
  Future<void>? _startup;
  bool _interrupted = false;

  /// При возврате сети предыдущий запрос ещё может завершаться с ошибкой.
  Future<void> get whenIdle => _idle?.future ?? Future<void>.value();
  bool get interruptedByNetwork => _interrupted;
  bool _rerunRequested = false;
  Completer<void>? _previewWait;

  void _wakePreviewWait() {
    final waiting = _previewWait;
    _previewWait = null;
    waiting?.complete();
  }

  bool _disposed = false;
  Timer? _timer;
  final _activityController = StreamController<OutboxSyncActivity>.broadcast();

  OutboxSyncService({
    required OfflineOutboxRepository repository,
    required Dio dio,
    required OutboxActorScope Function() actorScope,
    this.commentAccess,
    required bool Function() isServerUnreachable,
    QueueAuthorization? authorization,
    Future<bool> Function()? probeServer,
    SyncRepository? syncRepository,
    this.canReplay,
    bool? Function(Map<String, dynamic>)? allowMutation,
  })  : _repository = repository,
        _dio = dio,
        _actorScope = actorScope,
        _probeServer = probeServer,
        _authorization = authorization,
        _isServerUnreachable = isServerUnreachable,
        _allowMutation = allowMutation,
        _syncRepository = syncRepository;

  Stream<OutboxSyncActivity> get activity => _activityController.stream;

  void start({bool syncImmediately = true}) {
    if (_disposed) return;
    logDebug('🚀 [OutboxSync] Starting...');
    _startup ??= _repository.resetStuckSyncing().then<void>((_) {}).catchError((Object e) {
      logDebug('⚠️ [OutboxSync] resetStuckSyncing failed: $e');
    });

    _timer?.cancel();
    // Drift emits inserts after commit, never while a form is still writing
    // related records. Keep the periodic sweep for crash recovery.
    _inserts ??= _repository.inserts.listen((_) {
      if (!_disposed && !_isServerUnreachable()) _wake.schedule(Duration.zero, syncPending);
    });
    _timer = Timer.periodic(periodicInterval, (_) {
      if (!_isServerUnreachable()) {
        syncPending();
      }
    });

    if (syncImmediately) syncPending();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _inserts?.cancel();
    _inserts = null;
    _wake.cancel();
  }

  void dispose() {
    _disposed = true;
    stop();
    if (!_activityController.isClosed) {
      _activityController.close();
    }
  }

  void _emitActivity(OutboxSyncActivity event) {
    if (_disposed || _activityController.isClosed) return;
    _activityController.add(event);
  }

  /// Немедленная отправка (кнопка «Отправить сейчас» или возврат связи).
  Future<int> syncNow() => syncPending(ignoreSchedule: true, bypassOfflineCheck: true);

  // Только штатный предварительный просмотр одного XLS. Для применения,
  // второго файла, неоднозначных флагов и других маршрутов сохраняем FIFO.
  static bool _xlsPreview(OfflineOutboxDb item) {
    if (item.operationType != OutboxOperationType.fileImport ||
        item.method != 'POST' || item.endpoint != '/import/xls') {
      return false;
    }
    final data = OfflineOutboxRepository.decodePayload(item);
    final query = data['query'];
    if (data['permission'] != PermissionKey.accountImport ||
        query is! Map || query.isNotEmpty || data.containsKey('body')) {
      return false;
    }
    final form = data['multipart'];
    if (form is! Map) return false;
    final files = form['files'];
    if (files is! List || files.length != 1 || files.single is! Map ||
        files.single['field'] != 'file' || files.single['blob_key'] is! String) {
      return false;
    }
    final fields = form['fields'];
    if (fields is! List) return false;
    final values = <String, String>{};
    for (final pair in fields) {
      if (pair is! List || pair.length != 2 || pair.last is! String ||
          !const {'dry_run', 'period_date', 'registry_name', 'update_mode',
            'boiler_house_id', 'update_policy', 'create_missing_houses', 'preview_limit',
          }.contains(pair.first) || values.containsKey(pair.first)) {
        return false;
      }
      values[pair.first as String] = pair.last as String;
    }
    return values['dry_run'] == 'true' && values['period_date']?.isNotEmpty == true;
  }

  /// Изменения идут последовательно. Только одна проверка XLS может
  /// ожидать ответа независимо от очереди изменений.
  /// Возвращает число успешно синхронизированных за этот проход записей.
  Future<int> syncPending({
    bool ignoreSchedule = false,
    bool bypassOfflineCheck = false,
  }) async {
    if (_disposed) return 0;
    if (_isSyncing) {
      _rerunRequested = true;
      _wakePreviewWait();
      return 0;
    }
    if (!bypassOfflineCheck && _isServerUnreachable()) {
      return 0;
    }

    _isSyncing = true;
    _idle = Completer<void>();
    _interrupted = false;
    var syncedCount = 0;
    var stopped = false;
    var canRecheck = !ignoreSchedule;
    var claimPaused = false;
    Future<void>? checking;

    // Ожидаем либо результат проверки, либо новую работу. Проверка не
    // теряет захват строки и входит в общий whenIdle, даже при смене сессии.
    Future<void> waitForPreview() async {
      if (checking == null || _rerunRequested) return;
      final wake = _previewWait = Completer<void>();
      await wake.future;
    }

    Future<void> send(OfflineOutboxDb item, {required bool preview}) async {
      if (preview) canRecheck = false;
      try {
        bool? Function()? checkPermission;
        if (item.operationType == OutboxOperationType.incidentChatMessage) {
          checkPermission = () => commentAccess?.call(item.userId, item.organizationId);
        } else if (_allowMutation != null &&
            (preview || isBillingCreationMutation(item.operationType, item.method))) {
          checkPermission = () => _current(item) &&
              _allowMutation(OfflineOutboxRepository.decodePayload(item)) == true;
        }
        // Если проверка сама запускает GET профиля, он не должен требовать
        // уже загруженный профиль. Защита отправки остаётся у самой операции.
        final accessZone = Zone.current;
        final outcome = await guardDelivery(
          _dio, _authorization,
          () => _sendOne(item, bypassOffline: bypassOfflineCheck, accessZone: accessZone),
          permission: checkPermission,
        );
        if (canRecheck && outcome == _OutboxOutcome.accessChanged) {
          claimPaused = true;
          return;
        }
        canRecheck = false;
        if (outcome == _OutboxOutcome.synced) {
          syncedCount++;
        } else if (outcome == _OutboxOutcome.networkDown) {
          stopped = true;
        }
      } catch (e) {
        stopped = true;
        logDebug('❌ [OutboxSync] Delivery error: ${e.runtimeType}');
      }
    }

    try {
      // Восстановить зависшие операции до чтения очереди даже при ручной
      // отправке в момент открытия базы.
      if (_startup != null) await _startup;
      if (_disposed) return 0;
      final authorization = _authorization;
      if (authorization != null && !await authorization.authorize()) return 0;
      if (!_canSend) return 0;
      do {
        _rerunRequested = false;
        final scope = _actorScope();
        if (scope.userId <= 0) break;
        final items = await _repository.getDuePending(
          organizationId: scope.organizationId,
          userId: scope.userId,
          ignoreSchedule: ignoreSchedule,
        );
        if (items.isNotEmpty) {
          logDebug('🔄 [OutboxSync] Processing ${items.length} outbox items');
          _emitActivity(
            OutboxSyncActivity(isSyncing: true, lastSyncedCount: syncedCount),
          );
        }

        // Не менять порядок зависимых записей. Новая команда может
        // разбудить цикл даже во время длинной проверки файла.
        final previews = <OfflineOutboxDb>[];
        final writes = <OfflineOutboxDb>[];
        for (final item in items) {
          (_xlsPreview(item) ? previews : writes).add(item);
        }
        for (final listed in writes.followedBy(previews)) {
          if (!_canSend || stopped) break;
          final preview = _xlsPreview(listed);
          if (preview) {
            await waitForPreview();
            if (_rerunRequested || !_canSend || stopped) break;
          }
          final item = await _repository.getById(listed.id);
          if (!_canSend || stopped) break;
          if (item == null || item.status != OutboxStatus.pending) continue;
          if (await _repository.isBlocked(item)) continue;
          if (!_current(item) || stopped) break;
          if (preview && _xlsPreview(item)) {
            checking = send(item, preview: true).whenComplete(() {
              checking = null;
              _wakePreviewWait();
            });
          } else {
            await send(item, preview: false);
            if (claimPaused) break;
          }
        }
        if (_canSend && !stopped) await waitForPreview();
        // Пока читаем строки, прогрев может заново запросить профиль.
        // До первой отправки один раз перечитываем FIFO. Если доступ ещё
        // закрыт, при восстановлении связи его ждёт сам syncAfterReconnect.
        if (canRecheck && !stopped && items.isNotEmpty && !_disposed &&
            authorization != null && (claimPaused || !_canSend)) {
          canRecheck = false;
          claimPaused = false;
          _rerunRequested = _canSend ||
              (!bypassOfflineCheck && await authorization.waitForRecheck());
        }
      } while (_canSend && !stopped && _rerunRequested);
    } catch (e) {
      logDebug('❌ [OutboxSync] Loop error: $e');
    } finally {
      if (checking != null) await checking;
      _isSyncing = false;
      _idle?.complete();
      _idle = null;
      _emitActivity(
        OutboxSyncActivity(
          isSyncing: false,
          lastSyncedCount: syncedCount,
          lastCompletedAt: DateTime.now(),
        ),
      );
    }

    return syncedCount;
  }

  bool _current(OfflineOutboxDb item) {
    if (!_canSend) return false;
    final current = _actorScope();
    return current.userId == item.userId && current.organizationId == item.organizationId;
  }

  Future<_OutboxOutcome> _sendOne(
    OfflineOutboxDb item, {
    required Zone accessZone,
    required bool bypassOffline,
  }) async {
    String? provisionalAttempt;
    try {
      final payload = OfflineOutboxRepository.decodePayload(item);
      if (item.operationType == OutboxOperationType.incidentChatMessage &&
          _chatAllowed(item, payload) == null) {
        return _OutboxOutcome.deferred;
      }
      final mutation = OutboxOperationType.isMutation(item.operationType);
      final fileImport = item.operationType == OutboxOperationType.fileImport;
      final templates = item.operationType == OutboxOperationType.templateUpload;
      final upload = fileImport || templates;
      final billing = item.operationType == OfflineBilling.operation;
      if ((mutation || upload || billing) && _allowMutation != null) {
        final permitted = _allowMutation(payload);
        if (permitted == null) return _OutboxOutcome.deferred;
        if (!permitted) {
          await _repository.markFailedNeedsReview(item.id, retryCount: item.retryCount,
            lastErrorRu: 'Изменились права доступа. Проверьте операцию перед повтором.');
          return _OutboxOutcome.failedNeedsReview;
        }
      }
      final cashier = OutboxOperationType.isCashierOperation(item.operationType);
      if (billing) {
        final revision = payload['billing_revision'];
        final outstanding = await _repository.getUnsyncedForOrganization(
            item.organizationId, userId: item.userId);
        if (revision is! String || revision.isEmpty ||
            !const {OfflineBilling.charge, OfflineBilling.close}.contains(item.endpoint) ||
            outstanding.any((row) => row.id != item.id && OfflineBilling.blocksBilling(row.operationType))) {
          await _repository.markFailedNeedsReview(item.id, retryCount: item.retryCount,
            lastErrorRu: 'Перед расчётом проверьте данные и отправьте остальные изменения.');
          return _OutboxOutcome.failedNeedsReview;
        }
      }
      final requestBody = mutation || upload || billing
          ? payload['multipart'] == null ? payload['body']
              : await _repository.staging.restore(payload['multipart'] as Map<String, dynamic>)
          : cashier
              ? (Map<String, dynamic>.of(payload)
                  ..remove('_cashier_version')
                  ..remove('_cashier_base')
                  ..remove('_server_conflict'))
              : payload;
      // Start the TTL when actually sending, even if the device has been
      // offline for weeks. This metadata never enters the HTTP request body.
      final guarded = (mutation || upload || billing) && item.method == 'POST';
      final first = DateTime.tryParse(payload['_first_attempt_at'] as String? ?? '') ??
          (item.retryCount > 0 ? item.clientCreatedAt : null);
      // Проверяем доступ в момент захвата, но в зоне отправителя. Чтение
      // Riverpod может запустить профиль, который продолжится после commit.
      final claimed = await _repository.transaction<bool?>(() async {
        // К выходу из транзакции доступ может уже восстановиться.
        // Отличаем эту паузу от захвата записи другим отправителем.
        if (!accessZone.run(() => _current(item))) return null;
        if (OutboxOperationType.isChatOperation(item.operationType)) {
          return _repository.claimChat(item);
        }
        if (!await _repository.claim(item.id)) return false;
        if (guarded && first == null) {
          final stamp = DateTime.now().toUtc().toIso8601String();
          if (isBillingCreationMutation(item.operationType, item.method)) {
            provisionalAttempt = stamp;
          }
          payload['_first_attempt_at'] = stamp;
          await _repository.writePayload(item.id, payload);
        }
        return true;
      });
      if (claimed == null) return _OutboxOutcome.accessChanged;
      if (!claimed) return _OutboxOutcome.deferred;
      if (guarded && first != null &&
          DateTime.now().toUtc().difference(first.toUtc()) >= automaticReplayWindow) {
        payload['_server_conflict'] = {'code': 'receipt_expired', 'detail': expiredReplayMessage};
        await _repository.transaction(() async {
          await _repository.writePayload(item.id, payload);
          await _repository.markFailedNeedsReview(item.id,
              retryCount: item.retryCount, lastErrorRu: expiredReplayMessage);
        });
        return _OutboxOutcome.failedNeedsReview;
      }
      if (!_current(item)) {
        await _releaseClaim(item, provisionalAttempt);
        return _OutboxOutcome.accessChanged;
      }

      if (item.operationType == OutboxOperationType.foreground) {
        return await _checkForeground(item, payload);
      }
      if (item.operationType == OutboxOperationType.incidentChatMessage) {
        return await _sendChatMessage(item, payload, bypassOffline: bypassOffline);
      }

      final response = await _dio.request<dynamic>(
        item.endpoint,
        data: requestBody,
        queryParameters: mutation || upload ? payload['query'] as Map<String, dynamic>? : null,
        options: Options(
          method: item.method,
          receiveTimeout: billing || upload || item.operationType == 'server_backup'
              ? const Duration(minutes: 10) : null,
          sendTimeout: upload ? const Duration(minutes: 5) : null,
          headers: {
            'Idempotency-Key': item.idempotencyKey,
            'X-Offline-Write': '1',
            if (billing) 'X-Offline-Billing-Revision': payload['billing_revision'],
            if (cashier && payload['_cashier_version'] != null)
              'If-Unmodified-Since': payload['_cashier_version'],
            if (mutation && payload['version'] != null) 'If-Unmodified-Since': payload['version'],
          },
          extra: {
            offlineReplayExtraKey: true,
            retrySkipExtraKey: true,
            if (bypassOffline) offlineBypassExtraKey: true,
          },
        ),
      );

      if (templates) {
        final result = response.data;
        final saved = result is Map ? result['saved'] : null;
        final total = result is Map ? result['total'] : null;
        if (saved is! int || total is! int || saved <= 0 || saved != total) {
          await _repository.markFailedNeedsReview(
            item.id,
            retryCount: item.retryCount,
            lastErrorRu: 'Шаблонов принято: ${saved ?? "?"} из ${total ?? "?"}. Проверьте файлы и привязку к домам в ГИС.',
          );
          return _OutboxOutcome.failedNeedsReview;
        }
      }
      if (mutation) {
        await OfflineDocumentFiles.cacheUpload(_repository, item, payload, response);
        await _repository.acceptMutation(item, response.data);
      } else {
        await _repository.transaction(() async {
          if (cashier && payload['_cashier_version'] != null && response.data is Map) {
            final version = response.data['updated_at']?.toString();
            if (version != null && DateTime.tryParse(version) != null) {
              await _repository.rebaseCashier(item, payload['_cashier_version'], version);
            }
          }
          if (templates) await _repository.staging.discard(payload);
          if (fileImport) {
            // A successful preflight does not apply the uploaded changes.
            // Keep the source until the operator reviews or removes the draft.
            final result = response.data;
            if (result is! Map) throw const FormatException('Нет результата проверки файла');
            payload['preview'] = {
              for (final field in ['created','updated','skipped','warnings','errors','statistics'])
                if (result[field] != null) field: result[field],
            };
            await _repository.writePayload(item.id, payload);
          }
          await _repository.markSynced(item.id);
        });
      }
      logDebug(
        '✅ [OutboxSync] Synced #${item.id} (${item.operationType}) key=${item.idempotencyKey}',
      );
      return _OutboxOutcome.synced;
    } catch (e) {
      if (deliveryPaused(e) && item.operationType == OutboxOperationType.incidentChatMessage) {
        return _holdChat(item, _chatAllowed(item, OfflineOutboxRepository.decodePayload(item)));
      }
      if (deliveryPaused(e) ||
          (e is DioException && e.type == DioExceptionType.cancel && !_canSend)) {
        final beforeSend = deliveryPaused(e) && e is DioException &&
            e.requestOptions.extra[wsCommandSentKey] != true;
        return _releaseClaim(item, beforeSend ? provisionalAttempt : null);
      }
      return _handleFailure(item, e);
    }
  }

  Future<_OutboxOutcome> _releaseClaim(OfflineOutboxDb item, String? provisionalAttempt) async {
    Future<void> release() => _repository.markPendingRetry(
      item.id,
      retryCount: item.retryCount,
      lastErrorRu: item.lastErrorRu,
      nextRetryAt: item.nextRetryAt,
    );

    if (provisionalAttempt == null) {
      await release();
    } else {
      // Снимаем только собственную предварительную метку при доказанной
      // отмене до передачи. Время любой предыдущей попытки неприкосновенно.
      await _repository.transaction(() async {
        final row = await _repository.getById(item.id);
        if (row == null || row.status != OutboxStatus.syncing ||
            row.idempotencyKey != item.idempotencyKey) {
          return;
        }
        final saved = OfflineOutboxRepository.decodePayload(row);
        if (saved['_first_attempt_at'] == provisionalAttempt) {
          saved.remove('_first_attempt_at');
          await _repository.writePayload(item.id, saved);
        }
        await release();
      });
    }
    return _OutboxOutcome.deferred;
  }

  /// Сначала сверяем исход операции. Проверка не выполняет её повторно.
  Future<_OutboxOutcome> _checkForeground(
    OfflineOutboxDb item, Map<String, dynamic> payload,
  ) async {
    final receipt = await _dio.get('/sync/write-receipt', options: Options(
      headers: {'X-Command-Key': item.idempotencyKey, 'X-Command-Endpoint': payload['endpoint']},
      extra: const {offlineNoStoreExtraKey: true, retrySkipExtraKey: true},
    ));
    final state = receipt.data is Map ? receipt.data['state'] : null;
    if (state == 'confirmed') {
      await _repository.finishForeground(item);
      return _OutboxOutcome.synced;
    }
    final age = DateTime.now().toUtc().difference(item.clientCreatedAt.toUtc());
    if (state == 'processing' && item.retryCount < 8) {
      final pause = retryPause(item.retryCount + 2);
      await _repository.markPendingRetry(item.id, retryCount: item.retryCount + 1,
          lastErrorRu: 'Сервер обрабатывает запрос', nextRetryAt: DateTime.now().toUtc().add(pause));
      if (_timer != null) _wake.schedule(pause, syncPending);
      return _OutboxOutcome.deferred;
    }
    if ((state == 'unknown' || state == 'processing') && payload['replay'] == true &&
        age < automaticReplayWindow && _current(item) && (canReplay?.call() ?? true)) {
      final deletion = recordDeleteCollection(item.method, item.endpoint);
      final mapPermission = item.method == 'DELETE'
          ? switch (item.endpoint.split('/').where((part) => part.isNotEmpty).toList()) {
              ['boiler-houses', _] => PermissionKey.boilerHouseDelete,
              ['incidents', _] => PermissionKey.incidentDelete,
              ['locations', _] => PermissionKey.savedLocationDelete,
              _ => null,
            }
          : null;
      final versioned = deletion != null || mapPermission != null;
      final version = versioned ? deletionVersion(payload['version']) : payload['version'];
      if (versioned && (deletion == 'payment-documents' || version == null)) {
        await _repository.markFailedNeedsReview(item.id, retryCount: item.retryCount,
            lastErrorRu: 'Проверьте запись на сервере и подтвердите удаление заново.');
        return _OutboxOutcome.failedNeedsReview;
      }
      final permission = deletion == 'accounts'
          ? PermissionKey.accountDelete
          : mapPermission ?? houseWritePermission(item.method, item.endpoint);
      bool allowed() => _current(item) && (canReplay?.call() ?? true) &&
          (permission == null || _allowMutation == null || _allowMutation({'permission': permission}) == true);
      if (!allowed()) {
        await _repository.markFailedNeedsReview(item.id, retryCount: item.retryCount,
            lastErrorRu: deletion == 'accounts'
                ? 'Нет права на удаление лицевого счёта. Повторный запрос не отправлен.'
                : 'Права изменились. Сверьте состояние записи, запрос повторно не отправлен.');
        return _OutboxOutcome.failedNeedsReview;
      }
      await guardDelivery(_dio, null, () => _dio.request(item.endpoint, data: payload['body'], options: Options(
        method: item.method,
        headers: {
          'Idempotency-Key': item.idempotencyKey, 'X-Offline-Write': '1',
          'If-Unmodified-Since': ?version,
        },
        extra: const {offlineReplayExtraKey: true, retrySkipExtraKey: true},
      )), permission: permission == null ? null : allowed);
      await _repository.finishForeground(item);
      return _OutboxOutcome.synced;
    }
    await _repository.markFailedNeedsReview(item.id, retryCount: item.retryCount,
      lastErrorRu: state == 'rejected' ? 'Сервер отклонил изменение.' :
        'Подтверждение не получено. Сверьте результат на сервере перед повтором.');
    return _OutboxOutcome.failedNeedsReview;
  }

  bool? _chatAllowed(OfflineOutboxDb item, Map<String, dynamic> payload) {
    if (!_current(item)) return null;
    final allowed = commentAccess?.call(item.userId, item.organizationId);
    if (allowed != true) return allowed;
    return (payload['user_id'] == null || payload['user_id'] == item.userId) &&
        (payload['organization_id'] == null || payload['organization_id'] == item.organizationId);
  }

  Future<_OutboxOutcome> _holdChat(OfflineOutboxDb item, bool? allowed) async {
    if (allowed == false) {
      await _repository.markFailedNeedsReview(item.id, retryCount: item.retryCount,
          lastErrorRu: commentReviewMessage);
      return _OutboxOutcome.failedNeedsReview;
    }
    await _repository.markPendingRetry(item.id, retryCount: item.retryCount,
        lastErrorRu: item.lastErrorRu, nextRetryAt: item.nextRetryAt);
    return _OutboxOutcome.deferred;
  }

  Future<_OutboxOutcome> _sendChatMessage(
    OfflineOutboxDb item,
    Map<String, dynamic> payload, {
    required bool bypassOffline,
  }) async {
    final allowed = _chatAllowed(item, payload);
    if (allowed != true) return _holdChat(item, allowed);
    final localPath = payload['local_file_path'] as String?;
    final text = (payload['text'] as String?) ?? '';
    final clientMsgId =
        (payload['client_message_id'] as String?) ?? item.idempotencyKey;
    final attachmentName = payload['attachment_name'] as String?;

    final fields = {'text': text, 'client_message_id': clientMsgId};
    Object body = fields;
    final blobKey = payload['attachment_blob'] as String?;
    if (blobKey != null || localPath != null && localPath.isNotEmpty) {
      final blob = blobKey == null ? null : await _repository.blobs.get(blobKey);
      if (blob == null && (localPath == null || !await File(localPath).exists())) {
        await _repository.markFailedNeedsReview(
          item.id,
          retryCount: item.retryCount + 1,
          lastErrorRu: 'Локальный файл вложения не найден на устройстве',
        );
        return _OutboxOutcome.failedNeedsReview;
      }
      final fileName = attachmentName ?? blob?.name ??
          localPath!.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).last;
      body = FormData.fromMap({
        'file': blob != null
            ? MultipartFile.fromBytes(blob.bytes, filename: fileName)
            : await MultipartFile.fromFile(localPath!, filename: fileName),
        ...fields,
      });
      // Reading a large attachment can span logout and a different tenant.
      final stillAllowed = _chatAllowed(item, payload);
      if (stillAllowed != true) return _holdChat(item, stillAllowed);
    }
    final resp = await _dio.post<dynamic>(
      item.endpoint,
      data: body,
      options: Options(
        headers: {
          'Idempotency-Key': item.idempotencyKey,
          'X-Offline-Write': '1',
        },
        extra: {
          offlineReplayExtraKey: true,
          retrySkipExtraKey: true,
          if (bypassOffline) offlineBypassExtraKey: true,
        },
      ),
    );

    final afterSend = _chatAllowed(item, payload);
    if (afterSend != true) return _holdChat(item, afterSend);
    final sync = _syncRepository;
    if (sync == null || resp.data is! Map) {
      throw const FormatException('Нет подтверждения отправки сообщения');
    }
    // Если ответ не вернул ключ, сохраняем отправленный, чтобы чтение
    // очереди до подтверждения и истории после него не показало дубль.
    final response = Map<String, dynamic>.from(resp.data as Map);
    response['client_message_id'] ??= clientMsgId;
    final real = IncidentComment.fromJson(response);
    if (real.id <= 0 ||
        real.incidentId != (item.docId ?? payload['incident_id']) ||
        real.clientMessageId != clientMsgId) {
      throw const FormatException('Получено подтверждение другого сообщения');
    }

    await cacheUploadedMedia(_repository.blobs, resp);
    // Убираем локальную копию из очереди только вместе с записью ответа.
    // При сбое сохраняем и вложение, и исходный ключ идемпотентности.
    try {
      await _repository.transaction(() async {
        await sync.saveConfirmedComment(real);
        if (blobKey != null) await _repository.staging.discard(payload);
        await _repository.markSynced(item.id);
      });
    } catch (_) {
      // Текст ошибки SQLite может содержать сообщение и данные автора.
      throw StateError('Не удалось сохранить подтверждение отправки на устройстве');
    }

    if (localPath != null && localPath.isNotEmpty) {
      try {
        final file = File(localPath);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }

    logDebug(
      '✅ [OutboxSync] Synced chat #${item.id} key=${item.idempotencyKey}',
    );
    return _OutboxOutcome.synced;
  }

  Future<_OutboxOutcome> _handleFailure(OfflineOutboxDb item, Object error) async {
    final status = error is DioException ? error.response?.statusCode : null;
    final messageRu = ErrorMessageMapper.map(error);
    if (alreadyCommitted(error)) {
      if (item.operationType == OutboxOperationType.foreground) {
        await _repository.finishForeground(item);
        return _OutboxOutcome.synced;
      }
      if (OutboxOperationType.isCashierOperation(item.operationType) ||
          item.operationType == OfflineBilling.operation) {
        await _repository.markSynced(item.id);
        return _OutboxOutcome.synced;
      }
      // Reconciliation may need a new server ID or import preview. Keep the
      // local files and block both manual and bulk retries until reviewed.
      final payload = OfflineOutboxRepository.decodePayload(item)
        ..['_server_conflict'] = {'code': 'already_committed', 'detail': messageRu};
      await _repository.transaction(() async {
        await _repository.writePayload(item.id, payload);
        await _repository.markFailedNeedsReview(
          item.id, retryCount: item.retryCount, lastErrorRu: messageRu,
        );
      });
      return _OutboxOutcome.failedNeedsReview;
    }
    logDebug('⚠️ [OutboxSync] Item #${item.id} failed (HTTP $status): $messageRu');

    // 1. Нет сети / таймаут / 502-504 / 408 → оставляем в pending без перевода в ошибку.
    final networkError = isNetworkError(error) || status == 408;
    final busy = retryAfter(error);
    if (busy != null || status == 429 ||
        (networkError && await serverStillReachable(_probeServer))) {
      final count = min(item.retryCount + 1, maxServer500Retries);
      final pause = busy ?? retryPause(count);
      const message = 'Ожидает подтверждения сервера';
      if (busy != null && OutboxOperationType.isChatOperation(item.operationType)) {
        await _repository.deferChatForServer(
          item, pause: pause, retryCount: count, message: message,
        );
      } else {
        await _repository.markPendingRetry(
          item.id, retryCount: count, lastErrorRu: message,
          nextRetryAt: DateTime.now().toUtc().add(pause),
        );
      }
      if (_timer != null) _wake.schedule(pause, syncPending);
      return _OutboxOutcome.deferred;
    }
    if (networkError) {
      _interrupted = true;
      await _repository.markPendingRetry(
        item.id,
        retryCount: item.retryCount,
        lastErrorRu: messageRu,
      );
      return _OutboxOutcome.networkDown;
    }

    // 2. 401 — сессия требует обновления, когда сеть стабильна; запись не теряем.
    if (status == 401) {
      await _repository.markPendingRetry(
        item.id,
        retryCount: item.retryCount,
        lastErrorRu: messageRu,
      );
      return _OutboxOutcome.networkDown;
    }

    if ((status == 409 || status == 412) && error is DioException &&
        (OutboxOperationType.isMutation(item.operationType) ||
         OutboxOperationType.isCashierOperation(item.operationType) &&
           error.response?.data is Map && error.response?.data['code'] == 'conflict')) {
      final payload = OfflineOutboxRepository.decodePayload(item);
      final server = error.response?.data;
      payload['_server_conflict'] = server is Map ? server : {'detail': messageRu};
      await _repository.writePayload(item.id, payload);
    }
    final nextRetryCount = item.retryCount + 1;

    // 4. Poison Pill: бизнес-ошибка сервера (400 / 403 / 404 / 422 / 409 без Retry-After)
    // → переводим в failed_needs_review и НЕ блокируем остальные записи очереди!
    if (status == 400 ||
        status == 403 ||
        status == 404 ||
        status == 409 ||
        status == 412 ||
        status == 422 ||
        error is FormatException) {
      await _repository.markFailedNeedsReview(
        item.id,
        retryCount: nextRetryCount,
        lastErrorRu: messageRu,
      );
      return _OutboxOutcome.failedNeedsReview;
    }

    // 5. Временная ошибка 500 — отложенный повтор с экспоненциальной паузой.
    if (nextRetryCount >= maxServer500Retries) {
      await _repository.markFailedNeedsReview(
        item.id,
        retryCount: nextRetryCount,
        lastErrorRu: messageRu,
      );
      return _OutboxOutcome.failedNeedsReview;
    }

    final backoffSeconds = retryPause(nextRetryCount).inSeconds;
    if (_timer != null) _wake.schedule(Duration(seconds: backoffSeconds), syncPending);
    await _repository.markPendingRetry(
      item.id,
      retryCount: nextRetryCount,
      lastErrorRu: messageRu,
      nextRetryAt: DateTime.now().toUtc().add(Duration(seconds: backoffSeconds)),
    );
    return _OutboxOutcome.deferred;
  }
}

enum _OutboxOutcome { synced, networkDown, accessChanged, deferred, failedNeedsReview }
