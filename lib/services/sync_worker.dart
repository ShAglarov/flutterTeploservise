import 'dart:async';
import 'dart:convert';
import 'package:universal_io/universal_io.dart';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';
import '../repositories/sync_repository.dart';
import '../repositories/offline_accounts.dart';
import 'retry_interceptor.dart';
import '../utils/global_snack.dart' show scaffoldMessengerKey;
import '../models/boiler_house_models.dart';
import '../models/heating_network_models.dart';
import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../models/management_company_models.dart';
import 'base_api_service.dart';
import 'queue_authorization.dart';
import 'permission_service.dart';
import 'boiler_house_service.dart';
import 'comment_service.dart';
import 'comment_replay_access.dart';
import 'equipment_service.dart';
import 'heating_network_service.dart';
import 'incident_service.dart';
import 'location_service.dart';
import 'management_company_service.dart';
import 'offline_cache_interceptor.dart';
import 'offline_cache_store.dart';
import '../providers/connectivity_provider.dart';
import 'server_reachability_service.dart';
import '../models/incident_models.dart';
import '../utils/app_logger.dart';
import '../utils/network_errors.dart';
import '../utils/delivery_retry.dart';
import '../utils/offline_write.dart';

final syncWorkerProvider = Provider<SyncWorker>((ref) {
  final worker = SyncWorker(
    repository: ref.watch(syncRepositoryProvider),
    incidentService: ref.watch(incidentServiceProvider),
    boilerHouseService: ref.watch(boilerHouseServiceProvider),
    locationService: ref.watch(locationServiceProvider),
    mcService: ref.watch(managementCompanyServiceProvider),
    commentService: ref.watch(commentServiceProvider),
    commentAccess: commentReplayAccess(ref),
    heatingNetworkService: ref.watch(heatingNetworkServiceProvider),
    equipmentService: ref.watch(equipmentServiceProvider),
    cacheStore: ref.watch(offlineCacheStoreProvider),
    dio: ref.watch(dioProvider),
    authorization: ref.watch(queueAuthorizationProvider),
    canReadHouse: () => ref.mounted &&
        ref.read(permissionStateProvider).hasPermission(PermissionKey.savedLocationRead),
    isServerUnreachable: () => ref.read(isOfflineProvider),
    probeServer: () => ref.read(serverReachabilityProvider.notifier).probeNow(),
  );
  // Провайдер пересоздаётся при смене организации (новая БД) — старый
  // экземпляр не должен продолжать работать по таймеру и должен закрыть StreamController.
  ref.onDispose(worker.dispose);
  return worker;
});

/// Состояние отправки очереди — для баннера «Синхронизация…».
class SyncActivity {
  final bool isSyncing;

  /// Сколько изменений ушло за последний проход.
  final int lastSentCount;

  const SyncActivity({this.isSyncing = false, this.lastSentCount = 0});
}

/// Изменение нельзя отправить, пока не отправлено то, от чего оно зависит
/// (комментарий к инциденту, который сам ещё создан только локально).
class _DependencyNotReady implements Exception {
  const _DependencyNotReady();
}

class _CommentNotSent implements Exception {
  const _CommentNotSent({required this.denied});
  final bool denied;
}

/// Background worker that processes the PendingChanges queue.
///
/// OFFLINE (фаза 4):
/// - сетевые сбои повторяются без ограничения — раньше после 5 попыток
///   изменение навсегда становилось 'failed', хотя дело было лишь в связи;
/// - окончательный отказ сервера (400/403/422) → 'failed' с причиной,
///   повторить или удалить можно в «Очереди синхронизации»;
/// - 404 — объект удалён на сервере, 409 — изменён другим пользователем:
///   побеждает сервер, пользователь получает уведомление (фаза 5);
/// - пока сервер недоступен, очередь не перебирается вхолостую.
class SyncWorker {
  final SyncRepository _repository;
  final IncidentService _incidentService;
  final BoilerHouseService _boilerHouseService;
  final LocationService _locationService;
  final ManagementCompanyService _mcService;
  final CommentService _commentService;
  final CommentReplayAccess? commentAccess;
  final HeatingNetworkService? _heatingNetworkService;
  final EquipmentService? _equipmentService;
  final OfflineCacheStore _cacheStore;
  final Dio _dio;
  final bool Function() _isServerUnreachable;
  final QueueAuthorization? _authorization;
  final bool Function()? _canReadHouse;
  bool get _canSend => !_disposed && (_authorization?.canSend ?? true);
  final Future<bool> Function()? _probeServer;
  StreamSubscription<void>? _inserts;
  final _wake = DeliveryWakeup();
  final DateTime Function() _now;

  /// Не сетевая ошибка (500, сбой разбора), повторяющаяся раз за разом, —
  /// после стольких попыток изменение уходит в 'failed', а не крутится
  /// вечно.
  static const maxServerErrorRetries = 20;

  /// Idempotency-Key и If-Unmodified-Since текущего изменения
  /// (обработка изменений строго последовательная).
  String? _idemKey;
  String? _baseVersion;

  bool _isSyncing = false;
  Completer<void>? _idle;
  Future<void>? _startup;
  bool _interrupted = false;

  /// При возврате сети предыдущий запрос ещё может завершаться с ошибкой.
  Future<void> get whenIdle => _idle?.future ?? Future<void>.value();
  bool get interruptedByNetwork => _interrupted;
  bool _rerunRequested = false;
  bool _disposed = false;
  Timer? _timer;
  final _activityController = StreamController<SyncActivity>.broadcast();

  SyncWorker({
    required SyncRepository repository,
    required IncidentService incidentService,
    required BoilerHouseService boilerHouseService,
    required LocationService locationService,
    required ManagementCompanyService mcService,
    required CommentService commentService,
    this.commentAccess,
    HeatingNetworkService? heatingNetworkService,
    EquipmentService? equipmentService,
    required OfflineCacheStore cacheStore,
    required Dio dio,
    required bool Function() isServerUnreachable,
    QueueAuthorization? authorization,
    bool Function()? canReadHouse,
    Future<bool> Function()? probeServer,
    DateTime Function() now = DateTime.now,
  })  : _repository = repository,
        _incidentService = incidentService,
        _boilerHouseService = boilerHouseService,
        _locationService = locationService,
        _mcService = mcService,
        _commentService = commentService,
        _heatingNetworkService = heatingNetworkService,
        _equipmentService = equipmentService,
        _cacheStore = cacheStore,
        _dio = dio,
        _probeServer = probeServer,
        _authorization = authorization,
        _canReadHouse = canReadHouse,
        _isServerUnreachable = isServerUnreachable,
        _now = now;

  Stream<SyncActivity> get activity => _activityController.stream;

  void start({bool syncImmediately = true}) {
    if (_disposed) return;
    logDebug('🚀 [SyncWorker] Starting...');

    // Приложение могли убить посреди отправки — такие изменения остались
    // бы в 'syncing' навсегда.
    _startup ??= _repository.resetStuckSyncing().catchError((Object e) {
      logDebug('⚠️ [SyncWorker] reset stuck failed: $e');
    });

    // События смены сети централизованно обрабатывает ConnectivityService
    // (/api/v1/health/ping) и main.dart (_onServerBack) — здесь не дублируем
    // подписку на Connectivity(), чтобы SyncWorker и OutboxSyncService не гонялись.
    _timer?.cancel();
    // Drift emits inserts after commit, never while a form is still writing
    // related records. Keep the periodic sweep for crash recovery.
    _inserts ??= _repository.inserts.listen((_) {
      if (!_disposed && !_isServerUnreachable()) _wake.schedule(Duration.zero, syncPending);
    });
    _timer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!_isServerUnreachable()) syncPending();
    });

    // Initial sync on start (если сервер доступен).
    if (syncImmediately && !_isServerUnreachable()) {
      syncPending();
    }
  }

  void stop() {
    logDebug('🛑 [SyncWorker] Stopping...');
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

  void _emitActivity(SyncActivity event) {
    if (_disposed || _activityController.isClosed) return;
    _activityController.add(event);
  }

  /// Немедленная отправка (кнопка «Отправить все сейчас» или возврат связи).
  Future<int> syncNow() => syncPending(ignoreSchedule: true, bypassOfflineCheck: true);

  Future<int> syncPending({
    bool ignoreSchedule = false,
    bool bypassOfflineCheck = false,
  }) async {
    if (_disposed) return 0;
    if (_isSyncing) {
      // Запрос пришёл во время прохода (например, только что сохранили
      // изменение) — повторим сразу после, а не через минуту.
      _rerunRequested = true;
      return 0;
    }
    if (!bypassOfflineCheck && _isServerUnreachable()) {
      return 0;
    }
    _isSyncing = true;
    _idle = Completer<void>();
    _interrupted = false;
    var sent = 0;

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
        final now = _now();
        // Preserve FIFO within one entity, even when its first edit is
        // backing off. An unrelated house or incident can still be sent.
        final due = await _repository.getPendingChanges();
        final blocked = <(String, int)>{};
        if (due.isEmpty) break;
        final pendingChanges = sortByDependencyOrder(due);

        logDebug('🔄 [SyncWorker] Processing ${pendingChanges.length} pending changes');
        _emitActivity(SyncActivity(isSyncing: true, lastSentCount: sent));

        for (final listed in pendingChanges) {
          if (!_canSend) break;
          // Перечитываем: отправка предыдущего изменения могла заменить
          // временный id в этом (комментарий к только что созданному
          // инциденту), и старый снимок отправился бы с ним.
          final change = await _repository.getPendingChangeById(listed.id);
          if (!_canSend) break;
          if (change == null || change.syncStatus != 'pending') continue;
          final lane = (change.entityType, change.entityId ?? -change.id);
          if (blocked.contains(lane)) continue;
          if (!ignoreSchedule && !_isDue(change, now)) {
            blocked.add(lane);
            continue;
          }
          final outcome = await guardDelivery(
            _dio, _authorization, () => asOfflineReplay(() => _processChange(change)),
          );
          if (outcome == _Outcome.sent) {
            sent++;
          } else {
            blocked.add(lane);
          }
          // Сервер не отвечает — остальные изменения ждут связи.
          if (outcome == _Outcome.serverUnreachable) {
            _interrupted = true;
            _rerunRequested = false;
            break;
          }
        }
        if (!_disposed) await _repository.purgeSyncedChanges();
      } while (_canSend && _rerunRequested);
    } catch (e) {
      logDebug('❌ [SyncWorker] Sync loop failed: $e');
    } finally {
      _isSyncing = false;
      _idle?.complete();
      _idle = null;
      _emitActivity(SyncActivity(isSyncing: false, lastSentCount: sent));
    }
    return sent;
  }

  /// Порядок зависимостей (паритет с iOS Pulse `sortByDependencyOrder`):
  /// для create/update родители уходят на сервер раньше детей:
  ///   management_company → boiler_house → saved_location → account → incident → incident_comment → incident_photo.
  /// Для delete — обратный порядок (дети удаляются раньше родителей).
  static int dependencyRank(String entityType) {
    switch (entityType) {
      case 'management_company':
        return 0;
      case 'boiler_house':
        return 1;
      case 'saved_location':
        return 2;
      case 'heating_network_batch':
      case 'equipment_batch':
        return 3;
      case 'account':
        return 3;
      case 'incident':
        return 4;
      case 'incident_comment':
        return 5;
      case 'incident_photo':
        return 6;
      default:
        return 7;
    }
  }

  static int _sortWeight(PendingChangeDb c) {
    final rank = dependencyRank(c.entityType);
    if (c.actionType == 'delete') {
      // Удаления идут после create/update и в обратном порядке зависимостей.
      return 20 + (7 - rank);
    }
    return rank;
  }

  static List<PendingChangeDb> sortByDependencyOrder(List<PendingChangeDb> changes) {
    final sorted = List<PendingChangeDb>.from(changes);
    sorted.sort((a, b) {
      final wCmp = _sortWeight(a).compareTo(_sortWeight(b));
      if (wCmp != 0) return wCmp;
      final tCmp = a.createdAt.compareTo(b.createdAt);
      if (tCmp != 0) return tCmp;
      return a.id.compareTo(b.id);
    });
    return sorted;
  }

  /// Backoff для повторов после ошибки сервера: 1, 2, 4 … 600 с.
  static Duration backoffFor(int retryCount) {
    if (retryCount <= 0) return Duration.zero;
    return Duration(seconds: min(pow(2, retryCount - 1).toInt(), 600));
  }

  static bool _isDue(PendingChangeDb c, DateTime now) {
    final last = c.lastAttemptAt;
    if (last == null) return true;
    return !now.isBefore(last.add(backoffFor(c.retryCount ?? 0)));
  }

  Future<_Outcome> _processChange(PendingChangeDb change) async {
    final attemptAt = _now();
    final original = change;
    final comment = change.entityType == 'incident_comment' ||
        change.entityType == 'incident' && change.actionType == 'comment';
    try {
      if (comment) {
        // Без POST не начинаем отсчёт срока повтора, в том числе при
        // подтверждённом запрете и ожидании постоянного ID инцидента.
        final body = SyncRepository.decodePayload(change);
        final author = await _commentAuthor(body);
        final allowed = _commentAllowed(author, body);
        if (allowed == false) throw const _CommentNotSent(denied: true);
        final parent = change.entityId ?? (body['incident_id'] as int?);
        if (allowed == null || parent == null || parent <= 0) return _Outcome.deferred;
      }
      if (change.entityType == 'account' && await _cacheStore.accountScope() == null) {
        return _Outcome.deferred;
      }
      PendingNetworkGraph? network;
      if (change.entityType == 'heating_network_batch') {
        final batch = await _repository.claimNetworkBatch(change.id, attemptAt);
        if (batch == null) return _Outcome.deferred;
        network = batch.graph;
        change = batch.change;
      } else {
        final locked = await _repository.claimPending(change.id, attemptAt);
        if (locked == null) return _Outcome.deferred;
        change = locked;
      }
      if (!_canSend) {
        if (comment) throw const _CommentNotSent(denied: false);
        await _repository.updatePendingStatus(change.id, 'pending');
        return _Outcome.deferred;
      }

      final payload = SyncRepository.decodePayload(change);
      final first = DateTime.tryParse(payload.remove(SyncRepository.firstAttemptField) as String? ?? '');
      if (first != null && change.actionType == 'create' &&
          attemptAt.difference(first) >= automaticReplayWindow) {
        await _repository.updatePendingStatus(change.id, 'conflict',
            lastError: expiredReplayMessage);
        return _Outcome.rejected;
      }
      // Служебные поля очереди — в заголовки, не в тело запроса.
      _idemKey = (payload.remove(SyncRepository.idempotencyField) as String?) ??
          'pc-${change.id}-${change.createdAt.millisecondsSinceEpoch}';
      final base = payload.remove(SyncRepository.baseVersionField);
      final mapDelete = change.actionType == 'delete' &&
          const {'incident', 'boiler_house', 'saved_location'}.contains(change.entityType);
      _baseVersion = mapDelete || change.entityType == 'account' && change.actionType == 'delete'
          ? deletionVersion(base)
          : base as String?;
      if (mapDelete && (change.entityId ?? 0) > 0 && _baseVersion == null) {
        // У старой очереди нет снимка, удаление которого подтвердили.
        // Можно перечитать текущую запись, но нельзя удалять её по новой версии.
        await _repository.updatePendingStatus(change.id, 'conflict',
            lastError: 'Неизвестна версия записи. Снимите удаление в очереди и проверьте карточку заново.');
        await _refreshFromServer(change);
        return _Outcome.rejected;
      }

      switch (change.entityType) {
        case 'incident':
          await _processIncidentChange(change, payload);
          break;
        case 'incident_comment':
          await _processCommentChange(change, payload);
          break;
        case 'incident_photo':
          await _processPhotoChange(change, payload);
          break;
        case 'boiler_house':
          await _processBoilerHouseChange(change, payload);
          break;
        case 'saved_location':
          await _processSavedLocationChange(change, payload);
          break;
        case 'management_company':
          await _processManagementCompanyChange(change, payload);
          return _Outcome.sent;
        case 'account':
          return await _processAccountChange(change, payload);
        case 'heating_network_batch':
          await _processHeatingNetworkBatch(network);
          break;
        case 'equipment_batch':
          await _processEquipmentBatch();
          break;
        default:
          throw UnsupportedError('Unsupported entity type: ${change.entityType}');
      }

      await _repository.updatePendingStatus(change.id, 'synced', clearError: true);
      logDebug('✅ [SyncWorker] Synced ${change.entityType} ${change.actionType} (ID: ${change.id})');
      return _Outcome.sent;
    } on _CommentNotSent catch (blocked) {
      await _repository.holdUnsentComment(
        original, change, reason: blocked.denied ? commentReviewMessage : null,
      );
      return blocked.denied ? _Outcome.rejected : _Outcome.deferred;
    } on _DependencyNotReady {
      await _repository.updatePendingStatus(change.id, 'pending');
      return _Outcome.deferred;
    } catch (e) {
      if (e is NetworkQueueSessionChanged || deliveryPaused(e) ||
          (e is DioException && e.type == DioExceptionType.cancel && !_canSend)) {
        await _repository.updatePendingStatus(change.id, 'pending');
        return _Outcome.deferred;
      }
      return _handleFailure(change, e, attemptAt);
    }
  }

  Future<_Outcome> _handleFailure(PendingChangeDb change, Object e, DateTime attemptAt) async {
    final newRetryCount = (change.retryCount ?? 0) + 1;
    final label = _label(change);
    final status = e is DioException ? e.response?.statusCode : null;
    if (alreadyCommitted(e)) {
      // A create without its server ID cannot be remapped safely. Retain the
      // local record for review. A conflict on a create cannot be retried.
      if (change.actionType == 'create') {
        await _repository.updatePendingStatus(change.id, 'conflict',
            lastError: humanizeError(e), attemptedAt: attemptAt);
        return _Outcome.rejected;
      }
      await _repository.updatePendingStatus(change.id, 'synced', clearError: true);
      if (change.actionType == 'update') await _refreshFromServer(change);
      return _Outcome.sent;
    }
    logDebug('⚠️ [SyncWorker] Failed $label (ID: ${change.id}): $e');

    // Нет связи — не ошибка изменения. Счётчик не растёт: иначе долгая
    // работа без сети превращала бы правки в «ошибочные».
    final networkError = isNetworkError(e) || status == 408;
    final busy = retryAfter(e);
    if (busy != null || status == 429 ||
        (networkError && await serverStillReachable(_probeServer))) {
      // A single gateway timeout does not imply a disconnected device.
      final pause = busy ?? retryPause(newRetryCount);
      final count = min(newRetryCount, maxServerErrorRetries);
      await _repository.updatePendingStatus(change.id, 'pending',
          retryCount: count, lastError: 'Ожидает подтверждения сервера',
          attemptedAt: _now().add(pause).subtract(backoffFor(count)));
      if (_timer != null) _wake.schedule(pause, syncPending);
      return _Outcome.deferred;
    }
    if (networkError || status == 401) {
      await _repository.updatePendingStatus(change.id, 'pending',
          lastError: 'Нет связи с сервером', attemptedAt: attemptAt);
      return _Outcome.serverUnreachable;
    }

    // 404 — объекта на сервере больше нет. Для удаления это и есть
    // результат; для правки — применять не к чему (сервер побеждает).
    if (status == 404) {
      if (change.actionType == 'delete') {
        await _repository.updatePendingStatus(change.id, 'synced', clearError: true);
        return _Outcome.sent;
      }
      await _dropLocalEntity(change);
      await _repository.updatePendingStatus(change.id, 'resolved',
          lastError: 'Объект удалён на сервере', attemptedAt: attemptAt);
      _showToast('$label: объект был удалён на сервере, изменение не применено.');
      return _Outcome.rejected;
    }

    // 409 — объект изменил кто-то другой. Данные ЖКХ финансовые: потерять
    // чужое серверное изменение опаснее, чем свою правку без сети.
    if (status == 409 || status == 412) {
      // Остальные правки того же объекта сделаны поверх той же устаревшей
      // версии — они конфликтуют так же, и серверная версия не должна
      // блокироваться ими.
      if ((change.entityId ?? 0) > 0) {
        await _repository.markPendingConflict(change.entityType, change.entityId!,
            'Изменено другим пользователем: ${humanizeError(e)}');
      }
      await _repository.updatePendingStatus(change.id, 'conflict',
          retryCount: newRetryCount,
          lastError: 'Изменено другим пользователем: ${humanizeError(e)}',
          attemptedAt: attemptAt);
      await _refreshFromServer(change);
      _showToast('$label был изменён другим пользователем. Ваши изменения не применены.');
      return _Outcome.rejected;
    }

    if (status == 422 && change.entityType == 'incident_comment' &&
        change.actionType == 'create') {
      await _repository.rejectCommentText(change,
          attemptedAt: attemptAt, error: humanizeError(e));
      _showToast('Ошибка синхронизации ($label): ${humanizeError(e)}');
      return _Outcome.rejected;
    }
    if (isPermanentError(e) || e is UnsupportedError || e is FormatException ||
        newRetryCount >= maxServerErrorRetries) {
      // Правка дома уже видна на карте. После окончательного отказа
      // возвращаем серверную карточку, сохраняя отклонённую правку в очереди.
      final rejectedHouse = change.entityType == 'saved_location' &&
          change.actionType == 'update' && const {400, 403, 422}.contains(status);
      if (rejectedHouse && (change.entityId ?? 0) > 0) {
        await _repository.rejectHouseEdit(change,
            retryCount: newRetryCount, error: humanizeError(e), at: attemptAt);
      } else {
        await _repository.updatePendingStatus(change.id, 'failed',
            retryCount: newRetryCount, lastError: humanizeError(e), attemptedAt: attemptAt);
      }
      if (rejectedHouse || change.entityType == 'incident' ||
          change.entityType == 'account' && change.actionType == 'delete' ||
          SyncRepository.decodePayload(change).containsKey('_building_nodes')) {
        await _refreshFromServer(change);
      }
      _showToast('Ошибка синхронизации ($label): ${humanizeError(e)}');
      return _Outcome.rejected;
    }

    // 500 и прочие временные сбои — повтор с нарастающей паузой.
    await _repository.updatePendingStatus(change.id, 'pending',
        retryCount: newRetryCount, lastError: humanizeError(e), attemptedAt: attemptAt);
    if (_timer != null) _wake.schedule(backoffFor(newRetryCount), syncPending);
    logDebug('⏳ [SyncWorker] Retry #$newRetryCount in ${backoffFor(newRetryCount).inSeconds}s');
    return _Outcome.deferred;
  }

  static String _label(PendingChangeDb c) {
    const names = {
      'incident': 'Инцидент',
      'incident_comment': 'Комментарий',
      'incident_photo': 'Фото',
      'boiler_house': 'Котельная',
      'saved_location': 'Дом',
      'management_company': 'УК',
      'account': 'Лицевой счёт',
      'heating_network_batch': 'Тепловая сеть',
      'equipment_batch': 'Оборудование котельных',
    };
    final name = names[c.entityType] ?? c.entityType;
    final id = c.entityId;
    return (id != null && id > 0 && c.entityType == 'incident') ? '$name №$id' : name;
  }

  /// Сервер прислал 404 на правку: убираем локальную копию.
  Future<void> _dropLocalEntity(PendingChangeDb change) async {
    final id = change.entityId;
    if (id == null || id == 0) return;
    try {
      switch (change.entityType) {
        case 'incident':
        case 'incident_comment':
        case 'incident_photo':
          // У комментария и фото entityId — инцидент: 404 значит, что
          // удалён сам инцидент.
          final payload = SyncRepository.decodePayload(change);
          final tempComment = payload['temp_comment_id'] as int?;
          final tempPhoto = payload['temp_photo_id'] as int?;
          if (tempComment != null) await _repository.deleteComment(tempComment);
          if (tempPhoto != null) await _repository.discardOfflinePhoto(tempPhoto, rejectedByServer: true);
          await _repository.deleteIncident(id);
          break;
        case 'boiler_house':
          await _repository.deleteBoilerHouseCascade(id);
          break;
        case 'saved_location':
          await _repository.deleteSavedLocation(id);
          break;
        case 'account':
          await _cacheStore.deleteRecord(OfflineCollections.account, '$id');
          break;
      }
    } catch (e) {
      logDebug('⚠️ [SyncWorker] local cleanup after 404 failed: $e');
    }
  }

  /// Конфликт: подтягиваем серверную версию поверх локальной правки.
  Future<void> _refreshFromServer(PendingChangeDb change) async {
    final id = change.entityId;
    if (id == null || id <= 0) return;
    try {
      switch (change.entityType) {
        case 'incident':
          await _incidentService.getIncident(id);
          break;
        case 'boiler_house':
          await _boilerHouseService.getBoilerHouse(id, requireServer: true);
          break;
        case 'saved_location':
          // Ответ 403 мог запустить проверку прав. Дожидаемся только
          // начатой проверки в том же сеансе. readMapPoint повторно
          // проверяет допуск и защищает более свежую правку в Drift.
          if (!_canSend) {
            final access = _authorization;
            if (_disposed || access == null || !await access.waitForRecheck()) return;
          }
          bool current() => _canSend && (_canReadHouse?.call() ?? true);
          if (!current()) return;
          await _locationService.getSavedLocation(id, requireServer: true, isCurrent: current);
          break;
        case 'account':
          // Конфликт не снимается загрузкой. База для отмены и поля,
          // показанные локально, публикуются вместе.
          final response = await _dio.get('/accounts/$id', options: Options(extra: const {
            offlineBypassExtraKey: true,
            offlineNoStoreExtraKey: true,
            offlineSkipFallbackExtraKey: true,
          }));
          final data = response.data;
          if (!_canSend || response.extra[offlineCacheExtraKey] == true ||
              data is! Map<String, dynamic> || data['id'] != id) {
            return;
          }
          await _repository.transaction(() async {
            final current = await _repository.getPendingChangeById(change.id);
            if (!_canSend || current?.entityId != id ||
                !(const {'conflict', 'synced'}.contains(current?.syncStatus) ||
                  change.actionType == 'delete' && current?.syncStatus == 'failed')) {
              return;
            }
            final local = await _cacheStore.getRecord('account', '$id');
            if (change.actionType == 'delete') {
              await _repository.projectAccount(id, data);
              await _cacheStore.invalidateHttpByPathPrefix('/accounts');
            } else if (local != null) {
              await _repository.projectAccount(id, {...SyncRepository.accountBase(local), ...data});
            }
          });
          break;
      }
      if (SyncRepository.decodePayload(change).containsKey('_building_nodes')) {
        await _heatingNetworkService?.fetchFullNetwork(forceRefresh: true);
      }
    } catch (e) {
      logDebug('⚠️ [SyncWorker] refresh after conflict failed: $e');
    }
  }

  void _showToast(String message) {
    if (scaffoldMessengerKey.currentState != null) {
      scaffoldMessengerKey.currentState!.showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red.withValues(alpha: 0.9),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  /// Резолвит `pipe_segment_local_uuid` / `network_node_local_uuid` из Drift
  /// прямо перед отправкой офлайн-инцидента, чтобы не улетело `pipe_segment_id: null`.
  Future<void> _resolveIncidentNetworkRefsFromDrift(Map<String, dynamic> payload) async {
    final segUuid = payload['pipe_segment_local_uuid']?.toString();
    if (payload['pipe_segment_id'] == null && segUuid != null && segUuid.isNotEmpty) {
      final resolved = await _repository.getPipeSegmentBackendIdByUuid(segUuid);
      if (resolved != null && resolved > 0) {
        payload['pipe_segment_id'] = resolved;
      } else if (await _repository.hasPendingHeatingNetworkBatch()) {
        throw const _DependencyNotReady();
      }
    }
    final nodeUuid = payload['network_node_local_uuid']?.toString();
    if (payload['network_node_id'] == null && nodeUuid != null && nodeUuid.isNotEmpty) {
      final resolved = await _repository.getNetworkNodeBackendIdByUuid(nodeUuid);
      if (resolved != null && resolved > 0) {
        payload['network_node_id'] = resolved;
      } else if (await _repository.hasPendingHeatingNetworkBatch()) {
        throw const _DependencyNotReady();
      }
    }
    await resolveIncidentEquipmentRefs(
      payload,
      resolveUnitId: _repository.getEquipmentUnitBackendIdByUuid,
      resolveComponentId: _repository.getEquipmentComponentBackendIdByUuid,
      hasPendingEquipmentBatch: _repository.hasPendingEquipmentBatch,
    );
  }

  /// Резолвит `equipment_unit_local_uuid` и `component_local_uuid` из Drift
  /// КАК в корне инцидента, ТАК И внутри каждого элемента массива `equipment_defects`
  /// (в т.ч. декодируя `equipmentDefectsJson` при необходимости) до отправки POST/PUT `/incidents/`.
  static Future<void> resolveIncidentEquipmentRefs(
    Map<String, dynamic> payload, {
    required Future<int?> Function(String localUuid) resolveUnitId,
    required Future<int?> Function(String localUuid) resolveComponentId,
    required Future<bool> Function() hasPendingEquipmentBatch,
  }) async {
    final rootUnitUuid = payload['equipment_unit_local_uuid']?.toString();
    if (payload['equipment_unit_id'] == null &&
        rootUnitUuid != null &&
        rootUnitUuid.isNotEmpty) {
      final resolved = await resolveUnitId(rootUnitUuid);
      if (resolved != null && resolved > 0) {
        payload['equipment_unit_id'] = resolved;
      } else if (await hasPendingEquipmentBatch()) {
        throw const _DependencyNotReady();
      }
    }

    // Резолвим equipment_unit_local_uuid -> equipment_unit_id внутри equipment_unit_impacts
    dynamic rawImpacts = payload['equipment_unit_impacts'];
    bool impactsFromJsonField = false;
    if (rawImpacts == null && payload['equipmentUnitImpactsJson'] is String) {
      rawImpacts = payload['equipmentUnitImpactsJson'];
      impactsFromJsonField = true;
    }
    List<dynamic>? impactsList;
    if (rawImpacts is List) {
      impactsList = rawImpacts;
    } else if (rawImpacts is String && rawImpacts.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawImpacts);
        if (decoded is List) impactsList = decoded;
      } catch (_) {}
    }
    if (impactsList != null) {
      final resolvedImpacts = <dynamic>[];
      for (final item in impactsList) {
        if (item is! Map) {
          resolvedImpacts.add(item);
          continue;
        }
        final m = Map<String, dynamic>.from(item);
        final iu = m['equipment_unit_local_uuid']?.toString();
        if (m['equipment_unit_id'] == null && iu != null && iu.isNotEmpty) {
          final resolved = await resolveUnitId(iu);
          if (resolved != null && resolved > 0) {
            m['equipment_unit_id'] = resolved;
          } else if (await hasPendingEquipmentBatch()) {
            throw const _DependencyNotReady();
          }
        }
        resolvedImpacts.add(m);
      }
      payload['equipment_unit_impacts'] = resolvedImpacts;
      if (impactsFromJsonField) {
        payload['equipmentUnitImpactsJson'] = jsonEncode(resolvedImpacts);
      }
    }

    // Поддержка и List в `equipment_defects`, и JSON-строки в `equipment_defects` / `equipmentDefectsJson`
    dynamic rawDefects = payload['equipment_defects'];
    bool fromJsonField = false;
    if (rawDefects == null && payload['equipmentDefectsJson'] is String) {
      rawDefects = payload['equipmentDefectsJson'];
      fromJsonField = true;
    }
    List<dynamic>? defectsList;
    if (rawDefects is List) {
      defectsList = rawDefects;
    } else if (rawDefects is String && rawDefects.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawDefects);
        if (decoded is List) defectsList = decoded;
      } catch (_) {}
    }

    if (defectsList != null) {
      final resolvedDefects = <dynamic>[];
      for (final item in defectsList) {
        if (item is! Map) {
          resolvedDefects.add(item);
          continue;
        }
        final m = Map<String, dynamic>.from(item);
        final du = m['equipment_unit_local_uuid']?.toString();
        if (m['equipment_unit_id'] == null && du != null && du.isNotEmpty) {
          final resolved = await resolveUnitId(du);
          if (resolved != null && resolved > 0) {
            m['equipment_unit_id'] = resolved;
          } else if (await hasPendingEquipmentBatch()) {
            throw const _DependencyNotReady();
          }
        }
        final dc = m['component_local_uuid']?.toString();
        if (m['component_id'] == null && dc != null && dc.isNotEmpty) {
          final resolved = await resolveComponentId(dc);
          if (resolved != null && resolved > 0) {
            m['component_id'] = resolved;
          } else if (await hasPendingEquipmentBatch()) {
            throw const _DependencyNotReady();
          }
        }
        resolvedDefects.add(m);
      }
      payload['equipment_defects'] = resolvedDefects;
      if (fromJsonField) {
        payload['equipmentDefectsJson'] = jsonEncode(resolvedDefects);
      }
    }
  }

  Future<void> _processIncidentChange(PendingChangeDb change, Map<String, dynamic> payload) async {
    switch (change.actionType) {
      case 'create':
        await _resolveIncidentNetworkRefsFromDrift(payload);
        final incidentCreate = IncidentCreate.fromJson(payload);
        final result = await _incidentService.createIncident(incidentCreate, idempotencyKey: _idemKey);
        await _repository.acknowledgeIncident(change, result);
        break;
      case 'resolve_temporary_repair':
        final id = change.entityId;
        if (id == null || id <= 0) throw const _DependencyNotReady();
        final service = _heatingNetworkService;
        if (service == null) throw const _DependencyNotReady();
        final result = await service.resolveTemporaryRepair(id, idempotencyKey: _idemKey);
        await _repository.acknowledgeIncident(change, result);
        break;
      case 'update':
        final id = change.entityId;
        if (id == null || id == 0) break;
        if (id < 0) throw const _DependencyNotReady();
        if (payload.containsKey('id')) payload['id'] = id;
        await _resolveIncidentNetworkRefsFromDrift(payload);
        // Возобновление закрытого инцидента: обычное обновление не может
        // стереть finishedAt (поля null не сериализуются).
        var base = _baseVersion;
        if (payload['_resume'] == true) {
          final resumed = await _incidentService.resumeIncident(
            id,
            ifUnmodifiedSince: base,
            idempotencyKey: '$_idemKey-resume',
            // Same request body on every retry, even after a process restart.
            startedAt: change.createdAt.toUtc().toIso8601String(),
          );
          // Возобновление само сменило версию — остаток правки идёт поверх неё.
          base = resumed.updatedAt;
          payload.remove('_resume');
          payload.remove('status');
          if (payload.keys.every((k) => k == 'id')) {
            await _repository.acknowledgeIncident(change, resumed);
            break;
          }
        }
        final patch = IncidentUpdate.fromJson(payload);
        final updated = await _incidentService.updateIncident(
          id,
          patch,
          ifUnmodifiedSince: base,
          idempotencyKey: _idemKey,
        );
        if (patch.gisAnswerText case final String text) {
          if ((updated.gisAnswerText ?? '').trim() != text.trim() ||
              (patch.gisAnswerMarkDone != null && updated.gisAnswerMarkDone != patch.gisAnswerMarkDone) ||
              (patch.gisAnswerAutoSend != null && updated.gisAnswerAutoSend != patch.gisAnswerAutoSend)) {
            throw const FormatException('Сервер не подтвердил текст или параметры ответа ГИС ЖКХ');
          }
        }
        await _repository.acknowledgeIncident(change, updated);
        break;
      case 'delete':
        final id = change.entityId;
        if (id == null || id == 0) break;
        if (id < 0) break; // создание так и не ушло — удалять на сервере нечего
        await _incidentService.deleteIncident(id,
            idempotencyKey: _idemKey, ifUnmodifiedSince: _baseVersion);
        break;
      case 'comment':
        // Старый формат очереди (до incident_comment).
        await _processCommentChange(change, payload);
        break;
    }
  }

  Future<int?> _commentAuthor(Map<String, dynamic> payload) async {
    final tempId = payload['temp_comment_id'] as int?;
    return payload['user_id'] as int? ??
        (tempId == null ? null : await _repository.localCommentAuthor(tempId));
  }

  bool? _commentAllowed(int? author, Map<String, dynamic> payload) {
    if (_disposed) return null;
    return commentAccess?.call(author, payload['organization_id'] as int?);
  }

  Future<void> _processCommentChange(PendingChangeDb change, Map<String, dynamic> payload) async {
    final incidentId = change.entityId ?? (payload['incident_id'] as int?);
    final text = payload['text'] as String? ?? '';
    if (text.trim().isEmpty) return;
    final tempId = payload['temp_comment_id'] as int?;
    final author = await _commentAuthor(payload);
    final allowed = _commentAllowed(author, payload);
    if (allowed != true || incidentId == null || incidentId <= 0) {
      throw _CommentNotSent(denied: allowed == false);
    }
    // У старых записей автор может быть только в локальной реплике.
    // До самого HTTP используем проверенного автора и организацию записи.
    final real = await guardDelivery(
      _dio,
      null,
      () => _commentService.postComment(
        incidentId,
        text,
        idempotencyKey: _idemKey,
        clientMessageId: _idemKey,
      ),
      permission: () => _commentAllowed(author, payload),
    ).onError((Object error, StackTrace stack) {
      if (!deliveryPaused(error)) Error.throwWithStackTrace(error, stack);
      throw _CommentNotSent(denied: _canSend && _commentAllowed(author, payload) == false);
    });
    if (_commentAllowed(author, payload) != true) throw const _DependencyNotReady();
    if (real.id <= 0 || real.incidentId != incidentId ||
        real.clientMessageId != _idemKey) {
      // A 2xx for another message must not consume this text or its key.
      throw const FormatException('Получено подтверждение другого сообщения');
    }
    if (tempId != null) {
      await _repository.replaceOfflineComment(tempId, real);
    } else {
      await _repository.saveConfirmedComment(real);
    }
  }

  Future<void> _processPhotoChange(PendingChangeDb change, Map<String, dynamic> payload) async {
    final incidentId = change.entityId ?? (payload['incident_id'] as int?);
    if (incidentId == null || incidentId == 0) return;
    if (incidentId < 0) throw const _DependencyNotReady();
    if (change.actionType == 'delete') {
      final photoId = payload['photo_id'];
      if (photoId is! int || photoId <= 0) {
        throw const FormatException('Не указан номер фото');
      }
      await _incidentService.deleteIncidentPhoto(incidentId, photoId, idempotencyKey: _idemKey);
      return;
    }
    final localPath = payload['local_path'] as String?;
    final tempId = payload['temp_photo_id'] as int?;
    if (payload['blob_key'] case final String key) {
      final file = await _repository.getPhotoBytes(key);
      if (file == null || tempId == null) {
        throw const FormatException('Локальная копия фотографии не найдена');
      }
      await _incidentService.uploadIncidentPhotoBytes(incidentId, file.bytes,
          filename: file.name ?? 'photo.jpg', idempotencyKey: _idemKey);
      await _repository.acknowledgePhotoBytes(change.id, tempId, key);
      return;
    }
    if (localPath == null || !await File(localPath).exists()) {
      throw const FormatException('Локальная копия фотографии не найдена');
    }
    await _incidentService.uploadIncidentPhoto(incidentId, localPath, idempotencyKey: _idemKey);
    if (tempId != null) await _repository.deleteIncidentPhoto(tempId);
    try {
      await File(localPath).delete();
    } catch (_) {}
  }

  Future<void> _processBoilerHouseChange(PendingChangeDb change, Map<String, dynamic> payload) async {
    switch (change.actionType) {
      case 'create':
        final create = BoilerHouseCreate(
          address: payload['name'] as String? ?? '',
          latitude: (payload['latitude'] as num?)?.toDouble() ?? 0.0,
          longitude: (payload['longitude'] as num?)?.toDouble() ?? 0.0,
          siteNumber: payload['site_number'] as String?,
          siteManager: payload['site_manager'] as String?,
          siteManagerId: payload['site_manager_id'] as int?,
          totalBoilersCount: (payload['total_boilers_count'] as num?)?.toInt(),
          additionalData: payload['additional_data'] is Map
              ? Map<String, dynamic>.from(payload['additional_data'] as Map)
              : null,
        );
        final result = await _boilerHouseService.createBoilerHouse(create, idempotencyKey: _idemKey);
        logDebug('🔗 [SyncWorker] Created boiler house: ${result.id}');
        break;
      case 'update':
        if (change.entityId != null) {
          final update = BoilerHouseUpdate(
            address: (payload['address'] ?? payload['name']) as String?,
            managementCompanyId: payload['management_company_id']?.toString(),
            latitude: (payload['latitude'] as num?)?.toDouble(),
            longitude: (payload['longitude'] as num?)?.toDouble(),
            siteNumber: payload['site_number'] as String?,
            siteManager: payload['site_manager'] as String?,
            siteManagerId: payload['site_manager_id'] as int?,
            totalBoilersCount: (payload['total_boilers_count'] as num?)?.toInt(),
            additionalData: payload['additional_data'] is Map
                ? Map<String, dynamic>.from(payload['additional_data'] as Map)
                : null,
          );
          final updated = await _boilerHouseService.updateBoilerHouse(
            change.entityId!,
            update,
            ifUnmodifiedSince: _baseVersion,
            idempotencyKey: _idemKey,
          );
          await _repository.rebasePending('boiler_house', change.entityId!, updated.updatedAt);
        }
        break;
      case 'delete':
        if (change.entityId != null) {
          await _boilerHouseService.deleteBoilerHouse(
            change.entityId!,
            idempotencyKey: _idemKey,
            ifUnmodifiedSince: _baseVersion,
          );
        }
        break;
    }
  }

  Future<void> _processSavedLocationChange(PendingChangeDb change, Map<String, dynamic> payload) async {
    switch (change.actionType) {
      case 'update':
        if (change.entityId != null) {
          final updated = await _locationService.updateSavedLocation(
            change.entityId!,
            SavedLocationUpdate.forReplay(payload),
            ifUnmodifiedSince: _baseVersion,
            idempotencyKey: _idemKey,
          );
          await _repository.rebasePending('saved_location', change.entityId!, updated.updatedAt);
        }
        break;
      case 'delete':
        if (change.entityId != null) {
          await _locationService.deleteSavedLocation(
            change.entityId!,
            idempotencyKey: _idemKey,
            ifUnmodifiedSince: _baseVersion,
          );
        }
        break;
    }
  }

  Future<void> _processManagementCompanyChange(PendingChangeDb change, Map<String, dynamic> payload) async {
    final targetId = payload['company_id']?.toString() ??
        payload['id']?.toString() ??
        (change.entityId != null && change.entityId! > 0 ? change.entityId.toString() : null);
    if (targetId != null && isLocalCompany(targetId)) {
      throw const _DependencyNotReady();
    }
    ManagementCompanyResponse? result;
    final body = Map<String, dynamic>.from(payload)
      ..remove('company_id')
      ..remove('id');
    switch (change.actionType) {
      case 'create':
        final create = ManagementCompanyCreate.fromJson(body);
        result = await _mcService.createManagementCompany(create, idempotencyKey: _idemKey);
        break;
      case 'update':
        if (targetId == null || targetId.isEmpty) {
          throw StateError('ManagementCompany update missing UUID company_id');
        }
        final update = ManagementCompanyUpdate.fromJson(body);
        result = await _mcService.updateManagementCompany(
          targetId,
          update,
          idempotencyKey: _idemKey,
          ifUnmodifiedSince: _baseVersion,
        );
        break;
      case 'delete':
        if (targetId == null || targetId.isEmpty) {
          throw StateError('ManagementCompany delete missing UUID company_id');
        }
        await _mcService.deleteManagementCompany(
          targetId,
          idempotencyKey: _idemKey,
        );
        break;
      default:
        throw UnsupportedError('Unknown company action ${change.actionType}');
    }
    await _repository.acceptCompany(change, result, _cacheStore);
  }

  Future<_Outcome> _processAccountChange(PendingChangeDb change, Map<String, dynamic> payload) async {
    final id = change.entityId;
    if (id == null || id == 0) throw const FormatException('Не указан лицевой счёт');
    final accounts = OfflineAccounts(_repository, _cacheStore);
    switch (change.actionType) {
      case 'create':
        if (id > 0) throw const FormatException('Лицевой счёт уже имеет серверный ID');
        final response = await _dio.post('/accounts/',
            data: AccountCreate.fromJson(payload).toJson(),
            options: offlineWriteOptions(idempotencyKey: _idemKey));
        final created = response.data;
        if (created is! Map<String, dynamic> || created['id'] is! int || created['id'] <= 0) {
          await _repository.updatePendingStatus(change.id, 'conflict',
              lastError: 'Не получен номер созданного ЛС. Проверьте его на сервере.');
          return _Outcome.rejected;
        }
        await accounts.accept(change, created);
      case 'update':
        if (id < 0) throw const _DependencyNotReady();
        // fromJson не восстанавливает явные очистки (clearedFields).
        final body = AccountUpdate.fromJson(payload).toJson();
        for (final entry in payload.entries) {
          if (entry.value == null && !entry.key.startsWith('_')) body[entry.key] = null;
        }
        final response = await _dio.put(
          '/accounts/$id',
          data: body,
          options: offlineWriteOptions(
            idempotencyKey: _idemKey,
            ifUnmodifiedSince: _baseVersion,
          ),
        );
        await accounts.accept(change, response.data is Map<String, dynamic> ? response.data : {});
      case 'delete':
        if (id < 0) throw const _DependencyNotReady();
        final version = _baseVersion;
        if (version == null) {
          // Старая очередь не запоминала показанный снимок. Новый GET
          // нужен для проверки пользователем, а не для повтора DELETE.
          await _repository.updatePendingStatus(change.id, 'conflict',
              lastError: 'Версия ЛС неизвестна. Снимите удаление в очереди и проверьте лицевой счёт заново.');
          await _refreshFromServer(change);
          return _Outcome.rejected;
        }
        await _locationService.deleteAccount(
          id, idempotencyKey: _idemKey, ifUnmodifiedSince: version,
        );
        await _repository.transaction(() async {
          await _cacheStore.deleteRecord(OfflineCollections.account, '$id');
          await _repository.updatePendingStatus(change.id, 'synced', clearError: true);
          await _cacheStore.invalidateHttpByPathPrefix('/accounts');
        });
      default:
        throw const FormatException('Неизвестная операция с лицевым счётом');
    }
    return _Outcome.sent;
  }

  /// Атомарная пакетная выгрузка всех pending узлов, участков и удалений теплосети
  /// (Nodes -> Segments -> Soft-delete), затем догрузка ожидающих фото шурфов/ТК.
  Future<void> _processHeatingNetworkBatch(PendingNetworkGraph? pending) async {
    final service = _heatingNetworkService;
    if (service == null) throw const _DependencyNotReady();

    if (pending != null) {
      await service.batchSync(
        nodes: pending.pendingNodes,
        segments: pending.pendingSegments,
        deletedNodeUuids: pending.deletedNodeUuids,
        deletedSegmentUuids: pending.deletedSegmentUuids,
        idempotencyKey: _idemKey,
      );
    }

    // Догружаем фото, для которых уже получен серверный targetBackendId
    final pendingPhotos = await _repository.getPendingNetworkPhotos();
    for (final p in pendingPhotos) {
      final targetId = p.targetBackendId;
      final bytes = p.localBytes;
      if (targetId == null || targetId <= 0 || bytes == null || bytes.isEmpty) continue;
      final uploaded = p.targetType == 'network_node'
          ? await service.uploadNodePhotoBytes(
              nodeId: targetId,
              bytes: bytes,
              filename: p.fileName ?? 'node_${p.id}.jpg',
              caption: p.caption,
              documentType: NetworkDocumentType.fromWire(p.documentType),
            )
          : await service.uploadSegmentPhotoBytes(
              segmentId: targetId,
              bytes: bytes,
              filename: p.fileName ?? 'segment_${p.id}.jpg',
              caption: p.caption,
            );
      await _repository.markNetworkPhotoSynced(p.id, uploaded);
    }

    // Догружаем офлайн-опрессовки/шурфовки (PipeInspection), для которых уже есть серверный segmentId
    final pendingInspections = await _repository.getPendingPipeInspections();
    for (final insp in pendingInspections) {
      int? targetSegId = insp.pipeSegmentId;
      if ((targetSegId == null || targetSegId <= 0) &&
          insp.pipeSegmentLocalUuid.isNotEmpty) {
        targetSegId = await _repository.getPipeSegmentBackendIdByUuid(
          insp.pipeSegmentLocalUuid,
        );
      }
      if (targetSegId == null || targetSegId <= 0) continue;
      final created = await service.createSegmentInspection(
        targetSegId,
        insp,
        segmentLocalUuid: insp.pipeSegmentLocalUuid,
      );
      await _repository.markPipeInspectionSynced(insp.localUuid, created);
    }
  }

  /// Атомарная пакетная выгрузка всех pending агрегатов и запчастей котельных.
  Future<void> _processEquipmentBatch() async {
    final service = _equipmentService;
    if (service == null) return;

    final pending = await _repository.getPendingEquipmentChanges();
    final hasChanges = pending.pendingUnits.isNotEmpty ||
        pending.pendingComponents.isNotEmpty ||
        pending.deletedUnitUuids.isNotEmpty ||
        pending.deletedComponentUuids.isNotEmpty;
    if (!hasChanges) return;

    await service.batchSync(
      units: pending.pendingUnits,
      components: pending.pendingComponents,
      deletedUnitUuids: pending.deletedUnitUuids,
      deletedComponentUuids: pending.deletedComponentUuids,
      idempotencyKey: _idemKey,
    );
  }
}

enum _Outcome { sent, deferred, rejected, serverUnreachable }
