import 'dart:convert';
import 'package:universal_io/universal_io.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../database/database.dart';
import '../models/announcement_status.dart';
import '../models/cashier_outbox.dart';
import 'building_photo_projection.dart';
import '../services/offline_blob_store.dart';
import '../services/offline_cache_store.dart';
import '../services/offline_file_staging_service.dart';
import '../services/tenant_service.dart';
import '../services/user_service.dart';

part 'outbox_projection.dart';

/// Статусы записи в транзакционной офлайн-очереди кассы (`offline_outbox`).
class OutboxStatus {
  OutboxStatus._();

  static const pending = 'pending';
  static const syncing = 'syncing';
  static const synced = 'synced';
  static const failedNeedsReview = 'failed_needs_review';
}

/// Типы операций в `offline_outbox` (касса + чаты инцидентов).
class OutboxOperationType {
  OutboxOperationType._();

  static const cashierPayment = 'cashier_payment';
  static const cashierPayAuto = 'cashier_pay_auto';
  static const cashierRefund = 'cashier_refund';
  static const cashierRecalc = 'cashier_recalc';
  static const cashierCharge = 'cashier_charge';
  static const cashierCorrection = 'cashier_correction';
  static const cashierRedo = 'cashier_redo';
  static const cashierCreateDocument = 'cashier_create_document';
  static const incidentChatMessage = 'incident_chat_message';

  static const foreground = 'foreground_write';
  static const fileImport = 'file_import';
  static const templateUpload = 'template_upload';
  static bool isMutation(String type) => type.startsWith('mutation:');
  static bool isCashierOperation(String type) => type.startsWith('cashier_');
  static bool isChatOperation(String type) => type == incidentChatMessage;
}

/// Сводка по текущему состоянию `offline_outbox` для пользователя/организации.
class OutboxSummary {
  final int pending;
  final int syncing;
  final int failedNeedsReview;
  final double pendingAmount;
  /// Первые попытки отправки уже показаны в самих сообщениях чата.
  final bool onlyNewChatMessages;

  const OutboxSummary({
    this.pending = 0,
    this.syncing = 0,
    this.failedNeedsReview = 0,
    this.pendingAmount = 0.0,
    this.onlyNewChatMessages = false,
  });

  int get unsynced => pending + syncing + failedNeedsReview;
  bool get hasProblems => failedNeedsReview > 0;
  bool get isEmpty => unsynced == 0;
}

/// Текущий контекст изоляции очереди `(organizationId, userId)`.
class OutboxActorScope {
  final int organizationId;
  final int userId;

  const OutboxActorScope({
    required this.organizationId,
    required this.userId,
  });
}

final outboxActorScopeProvider = Provider<OutboxActorScope>((ref) {
  final orgId = ref.watch(currentOrganizationProvider) ?? 0;
  final userId = ref.watch(currentUserProvider).value?.id ?? 0;
  return OutboxActorScope(organizationId: orgId, userId: userId);
});

final offlineOutboxRepositoryProvider = Provider<OfflineOutboxRepository>((ref) {
  return OfflineOutboxRepository(ref.watch(databaseProvider));
});

/// Все несинхронизированные записи текущего кассира (FIFO).
final outboxActiveItemsProvider = StreamProvider<List<OfflineOutboxDb>>((ref) {
  final repo = ref.watch(offlineOutboxRepositoryProvider);
  final scope = ref.watch(outboxActorScopeProvider);
  return repo.watchActiveItems(
    organizationId: scope.organizationId,
    userId: scope.userId,
  );
});

/// Сводные счётчики и сумма по `offline_outbox` (для баннера, чипов и итога смены).
final outboxSummaryProvider = StreamProvider<OutboxSummary>((ref) {
  final repo = ref.watch(offlineOutboxRepositoryProvider);
  final scope = ref.watch(outboxActorScopeProvider);
  return repo.watchSummary(
    organizationId: scope.organizationId,
    userId: scope.userId,
  );
});

/// Ожидающие кассовые операции по конкретному платёжному документу (Optimistic UI).
final outboxDocItemsProvider =
    StreamProvider.autoDispose.family<List<OfflineOutboxDb>, int>((ref, docId) {
  final repo = ref.watch(offlineOutboxRepositoryProvider);
  final scope = ref.watch(outboxActorScopeProvider);
  return repo.watchActiveItemsForDoc(
    organizationId: scope.organizationId,
    userId: scope.userId,
    docId: docId,
  );
});

/// Репозиторий персистентной офлайн-очереди кассы (`offline_outbox`).
///
/// Все операции строго изолированы по `(organization_id, user_id)`.
/// Записи НИКОГДА не удаляются молча — только явное подтверждение кассира
/// в «Центре синхронизации» или успешное подтверждение сервером (`synced`).
class OfflineOutboxRepository {
  final AppDatabase _db;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  OfflineOutboxRepository(this._db, {DateTime Function() clock = DateTime.now})
      : _clock = clock;

  OfflineBlobStore get blobs => OfflineBlobStore(_db);
  OfflineFileStagingService get staging => OfflineFileStagingService(blobs);
  Future<T> transaction<T>(Future<T> Function() body) => _db.transaction(body);

  static String _receiptTitle(String path) {
    final parts = path.split('/').where((part) => part.isNotEmpty).toList();
    final section = switch (parts.firstOrNull) {
      'payment-documents' => 'Платёжный документ',
      'locations' => 'Дом',
      'boiler-houses' => 'Котельная',
      'incidents' => 'Инцидент',
      'accounts' => 'Лицевой счёт',
      'equipment' => 'Оборудование',
      'meters' => 'Прибор учёта',
      'gis' => 'ГИС ЖКХ',
      'house-documents' => 'Документ дома',
      'residents' || 'resident-dossiers' => 'Досье',
      'management-companies' => 'Управляющая компания',
      'legal-cases' => 'Судебное дело',
      'tariffs' => 'Тариф',
      'maintenance' => 'Обслуживание',
      'announcements' => 'Объявление',
      'benefits' => 'Льгота',
      'subsidies' => 'Субсидия',
      'debt-notices' => 'Уведомление о долге',
      'extra-services' => 'Дополнительная услуга',
      'work-plans' || 'work-reports' || 'house-works' => 'Работы по дому',
      'heating-network' => 'Теплосеть',
      _ => 'Операция',
    };
    final number = parts.length > 1 ? int.tryParse(parts[1]) : null;
    return 'Проверка сохранения · $section${number == null ? '' : ' №$number'}';
  }

  Future<OfflineOutboxDb> reserveForeground({
    required OutboxActorScope scope, required String key, required String path,
    required String method, required Map<String,dynamic> payload,
  }) => transaction(() async {
    final row = await enqueue(
      organizationId: scope.organizationId, userId: scope.userId,
      idempotencyKey: key, operationType: OutboxOperationType.foreground,
      title: _receiptTitle(path), endpoint: path, method: method, payload: payload,
    );
    if (row.operationType != OutboxOperationType.foreground || row.endpoint != path ||
        row.method != method || row.payloadJson != jsonEncode(payload) || !await claim(row.id)) {
      throw StateError('Операция уже обрабатывается');
    }
    return row;
  });

  Future<int> discardRefused(OfflineOutboxDb row) =>
      (_db.delete(_db.offlineOutbox)..where((t) =>
          t.id.equals(row.id) & t.status.equals(OutboxStatus.syncing) &
          t.organizationId.equals(row.organizationId) & t.userId.equals(row.userId) &
          t.idempotencyKey.equals(row.idempotencyKey))).go();

  Future<int> finishForeground(OfflineOutboxDb row) =>
      (_db.delete(_db.offlineOutbox)..where((t) =>
          t.id.equals(row.id) & t.organizationId.equals(row.organizationId) &
          t.userId.equals(row.userId) & t.idempotencyKey.equals(row.idempotencyKey) &
          t.operationType.equals(OutboxOperationType.foreground))).go();

  /// Атомарно добавляет операцию в `offline_outbox` со статусом `pending`.
  Future<OfflineOutboxDb> enqueue({
    required int organizationId,
    required int userId,
    String? idempotencyKey,
    required String operationType,
    required String title,
    required String endpoint,
    String method = 'POST',
    required Map<String, dynamic> payload,
    DateTime? clientCreatedAt,
    int? docId,
    double? amount,
    String? accountNumber,
  }) async {
    final key = (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
        ? idempotencyKey.trim()
        : _uuid.v4();
    final createdUtc = (clientCreatedAt ?? DateTime.now()).toUtc();
    final nowUtc = DateTime.now().toUtc();

    final normalizedPayload = Map<String, dynamic>.from(payload);
    if (OutboxOperationType.isCashierOperation(operationType)) {
      normalizedPayload.putIfAbsent('client_tx_id', () => key);
      normalizedPayload.putIfAbsent('client_created_at', () => createdUtc.toIso8601String());
    }

    await _db.into(_db.offlineOutbox).insert(
          OfflineOutboxCompanion.insert(
            organizationId: Value(organizationId),
            userId: Value(userId),
            idempotencyKey: key,
            operationType: operationType,
            title: title,
            endpoint: endpoint,
            method: Value(method.toUpperCase()),
            payloadJson: jsonEncode(normalizedPayload),
            status: const Value(OutboxStatus.pending),
            retryCount: const Value(0),
            clientCreatedAt: createdUtc,
            updatedAt: nowUtc,
            docId: Value(docId),
            amount: Value(amount),
            accountNumber: Value(accountNumber),
          ),
          mode: InsertMode.insertOrIgnore,
        );

    final row = await (_db.select(_db.offlineOutbox)
          ..where((t) =>
              t.idempotencyKey.equals(key) &
              t.organizationId.equals(organizationId) & t.userId.equals(userId)))
        .getSingle();
    return row;
  }

  Stream<void> get inserts => _db.tableUpdates(
    TableUpdateQuery.onTable(_db.offlineOutbox, limitUpdateKind: UpdateKind.insert),
  ).map((_) {});

  Stream<List<OfflineOutboxDb>> watchImportChecks(OutboxActorScope scope) =>
      (_db.select(_db.offlineOutbox)
          ..where((t) => t.organizationId.equals(scope.organizationId) &
              t.userId.equals(scope.userId) &
              t.operationType.equals(OutboxOperationType.fileImport) &
              t.status.equals(OutboxStatus.synced))
          ..orderBy([(t) => OrderingTerm.desc(t.id)])).watch();

  /// Активные (ещё не синхронизированные) записи кассира строго FIFO.
  Stream<List<OfflineOutboxDb>> watchActiveItems({
    required int organizationId,
    required int userId,
  }) {
    final q = _db.select(_db.offlineOutbox)
      ..where((t) =>
          t.organizationId.equals(organizationId) &
          t.userId.equals(userId) &
          t.status.isNotValue(OutboxStatus.synced))
      ..orderBy([(t) => OrderingTerm.asc(t.clientCreatedAt)]);
    return q.watch();
  }

  /// Активные кассовые записи по конкретному платёжному документу (Optimistic UI).
  Stream<List<OfflineOutboxDb>> watchActiveItemsForDoc({
    required int organizationId,
    required int userId,
    required int docId,
  }) {
    final q = _db.select(_db.offlineOutbox)
      ..where((t) =>
          t.organizationId.equals(organizationId) &
          t.userId.equals(userId) &
          t.docId.equals(docId) &
          t.operationType.like('cashier_%') &
          t.status.isNotValue(OutboxStatus.synced))
      ..orderBy([(t) => OrderingTerm.asc(t.clientCreatedAt)]);
    return q.watch();
  }

  /// Активные сообщения чата по конкретному инциденту (Optimistic UI).
  Stream<List<OfflineOutboxDb>> watchActiveChatItemsForIncident({
    required int organizationId,
    required int userId,
    required int incidentId,
  }) => activeChatItems(
    organizationId: organizationId, userId: userId, incidentId: incidentId,
  ).watch();

  Selectable<OfflineOutboxDb> activeChatItems({
    required int organizationId,
    required int userId,
    required int incidentId,
  }) {
    final q = _db.select(_db.offlineOutbox)
      ..where((t) =>
          t.organizationId.equals(organizationId) &
          t.userId.equals(userId) &
          t.docId.equals(incidentId) &
          t.operationType.equals(OutboxOperationType.incidentChatMessage) &
          t.status.isNotValue(OutboxStatus.synced))
      ..orderBy([(t) => OrderingTerm.asc(t.clientCreatedAt), (t) => OrderingTerm.asc(t.id)]);
    return q;
  }

  /// Реактивная сводка по очереди (количества и сумма принятых офлайн-платежей).
  Stream<OutboxSummary> watchSummary({
    required int organizationId,
    required int userId,
  }) {
    final cache = OfflineCacheStore(_db, organizationId: organizationId);
    final rows = Stream<List<OfflineOutboxDb>>.multi((events) {
      var current = const <OfflineOutboxDb>[];
      // Пока asyncMap сверяет оплату с журналом, прогрев может прислать
      // сотни обновлений кэша. При возобновлении нужна одна свежая сводка
      // без старых снимков команд, уже подтверждённых в offline_outbox.
      var dirty = false;
      void publish() {
        if (!events.hasListener || events.isClosed) return;
        if (events.isPaused) {
          dirty = true;
          return;
        }
        dirty = false;
        events.addSync(current);
      }

      events.onResume = () {
        if (dirty) publish();
      };
      final commands = watchActiveItems(organizationId: organizationId, userId: userId)
          .listen((items) {
        current = items;
        publish();
      }, onError: events.addError, onDone: events.close);
      final keys = _db.tableUpdates(TableUpdateQuery.onAllTables([
        _db.cachedRecords, _db.httpCacheEntries, _db.syncMetadata,
      ])).listen((_) {
        if (current.any(CashierOutbox.isPayment)) publish();
      }, onError: events.addError);
      events.onCancel = () async {
        await commands.cancel();
        await keys.cancel();
      };
    });
    return rows.asyncMap(
      (items) async {
        final confirmed = await cache.confirmedCashierKeys(items.where(CashierOutbox.isPayment), userId);
        var pending = 0;
        var syncing = 0;
        var failed = 0;
        var totalCents = 0;
        var onlyNewChatMessages = items.isNotEmpty;
        for (final item in items) {
          if (!OutboxOperationType.isChatOperation(item.operationType) ||
              item.retryCount != 0 ||
              item.lastErrorRu != null ||
              item.nextRetryAt != null ||
              item.status == OutboxStatus.failedNeedsReview) {
            onlyNewChatMessages = false;
          }
          switch (item.status) {
            case OutboxStatus.syncing:
              syncing++;
              break;
            case OutboxStatus.failedNeedsReview:
              failed++;
              break;
            default:
              pending++;
              break;
          }
          if ((item.status == OutboxStatus.pending || item.status == OutboxStatus.syncing) &&
              confirmed[item.docId]?.contains(item.idempotencyKey) != true) {
            totalCents += CashierOutbox.paymentCents(item);
          }
        }
        return OutboxSummary(
          pending: pending,
          syncing: syncing,
          failedNeedsReview: failed,
          pendingAmount: totalCents / 100,
          onlyNewChatMessages: onlyNewChatMessages,
        );
      },
    );
  }

  /// Записи, готовые к отправке прямо сейчас (строго FIFO по `client_created_at`).
  Future<List<OfflineOutboxDb>> getDuePending({
    required int organizationId,
    required int userId,
    DateTime? now,
    bool ignoreSchedule = false,
  }) async {
    final current = (now ?? _clock()).toUtc();
    final q = _db.select(_db.offlineOutbox)
      ..where((t) =>
          t.organizationId.equals(organizationId) &
          t.userId.equals(userId) &
          t.status.equals(OutboxStatus.pending))
      ..orderBy([
        (t) => OrderingTerm.asc(t.clientCreatedAt),
        (t) => OrderingTerm.asc(t.id),
      ]);
    final rows = await q.get();
    rows.sort((a, b) {
      final byRank = dependencyRank(a).compareTo(dependencyRank(b));
      if (byRank != 0) return byRank;
      final byTime = a.clientCreatedAt.compareTo(b.clientCreatedAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return rows.where((row) {
      if (!ignoreSchedule && row.nextRetryAt?.isAfter(current) == true) return false;
      return !OutboxOperationType.isChatOperation(row.operationType) ||
          !_chatPaused(decodePayload(row), current);
    }).toList();
  }

  // Drift stores nextRetryAt in whole seconds. Keep the precise server
  // deadline in the command so even a manual send cannot round it down.
  static const _chatNotBefore = '_chat_server_retry_until';

  static bool _chatPaused(Map<String, dynamic> payload, DateTime now) {
    final until = payload[_chatNotBefore];
    return until is int && now.microsecondsSinceEpoch < until;
  }

  Future<void> deferChatForServer(
    OfflineOutboxDb item, {
    required Duration pause,
    required int retryCount,
    required String message,
  }) {
    final now = _clock().toUtc();
    final deadline = now.add(pause);
    final payload = decodePayload(item)
      ..[_chatNotBefore] = deadline.microsecondsSinceEpoch;
    return (_db.update(_db.offlineOutbox)
          ..where((t) =>
              t.id.equals(item.id) &
              t.status.isIn([OutboxStatus.syncing, OutboxStatus.pending]) &
              t.retryCount.equals(item.retryCount)))
        .write(OfflineOutboxCompanion(
          status: const Value(OutboxStatus.pending),
          retryCount: Value(retryCount),
          lastErrorRu: Value(message),
          nextRetryAt: Value(deadline),
          payloadJson: Value(jsonEncode(payload)),
          updatedAt: Value(now),
        ));
  }

  /// Called inside the claim transaction. Another sender can have deferred
  /// the head since getDuePending(), including earlier in this same sweep.
  Future<bool> claimChat(OfflineOutboxDb item) async {
    final row = await getById(item.id);
    if (row == null || row.status != OutboxStatus.pending ||
        row.payloadJson != item.payloadJson) {
      return false;
    }
    final payload = decodePayload(row);
    if (_chatPaused(payload, _clock())) return false;
    final incident = row.docId ?? payload['incident_id'];
    if (incident is int) {
      final earlier = await (_db.select(_db.offlineOutbox)
        ..where((t) =>
            t.organizationId.equals(row.organizationId) &
            t.userId.equals(row.userId) &
            t.operationType.equals(OutboxOperationType.incidentChatMessage) &
            (t.docId.equals(incident) | t.docId.isNull()) &
            t.status.isIn([OutboxStatus.pending, OutboxStatus.syncing]) &
            (t.clientCreatedAt.isSmallerThanValue(row.clientCreatedAt) |
                (t.clientCreatedAt.equals(row.clientCreatedAt) &
                    t.id.isSmallerThanValue(row.id)))))
        .get();
      if (earlier.any((other) =>
          (other.docId ?? decodePayload(other)['incident_id']) == incident)) {
        return false;
      }
    }
    if (!await claim(item.id)) return false;
    if (payload.remove(_chatNotBefore) != null) {
      await writePayload(item.id, payload);
    }
    return true;
  }

  // Keep existing cashier/chat FIFO. Temporary parents and their updates
  // precede child operations, even when a clock jumps between writes.
  static int dependencyRank(OfflineOutboxDb row) => switch (row.operationType) {
    'mutation:account' => 0,
    'mutation:meter' || 'mutation:gis_entrance' || 'mutation:extra_service' => 1,
    'mutation:meter_value' => 2,
    _ => 3,
  };

  /// Все несинхронизированные записи организации (для финансового предохранителя
  /// закрытия смены/периода и проверки при выходе/смене организации).
  Future<List<OfflineOutboxDb>> getUnsyncedForOrganization(
    int organizationId, {
    int? userId,
    bool cashierOnly = false,
  }) {
    final q = _db.select(_db.offlineOutbox)
      ..where((t) =>
          t.organizationId.equals(organizationId) &
          (userId != null
              ? t.userId.equals(userId)
              : const Constant(true)) &
          (cashierOnly
              ? t.operationType.like('cashier_%')
              : const Constant(true)) &
          t.status.isNotValue(OutboxStatus.synced))
      ..orderBy([(t) => OrderingTerm.asc(t.clientCreatedAt)]);
    return q.get();
  }

  Future<bool> hasUnsyncedForOrganization(
    int organizationId, {
    int? userId,
    bool cashierOnly = false,
  }) async {
    final rows = await getUnsyncedForOrganization(
      organizationId,
      userId: userId,
      cashierOnly: cashierOnly,
    );
    return rows.isNotEmpty;
  }

  Future<OfflineOutboxDb?> getById(int id) {
    return (_db.select(_db.offlineOutbox)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  /// Сбрасывает «застрявшие» в `syncing` записи после аварийного закрытия приложения.
  Future<int> resetStuckSyncing() => _db.transaction(() async {
    // POST мог завершиться на сервере до закрытия приложения.
    await (_db.update(_db.offlineOutbox)
          ..where((t) => t.status.equals(OutboxStatus.syncing) &
              t.operationType.isIn(const [
                OutboxOperationType.cashierPayment, OutboxOperationType.cashierPayAuto,
              ])))
        .write(const OfflineOutboxCompanion(
      lastErrorRu: Value('Отправка прервана. Требуется сверка с сервером.'),
    ));
    return (_db.update(_db.offlineOutbox)
          ..where((t) => t.status.equals(OutboxStatus.syncing)))
        .write(OfflineOutboxCompanion(
      status: const Value(OutboxStatus.pending),
      updatedAt: Value(DateTime.now().toUtc()),
    ));
  });

  /// Atomic claim prevents a stale list read from undoing a cancellation.
  Future<bool> claim(int id) async {
    final changed = await (_db.update(_db.offlineOutbox)
          ..where((t) => t.id.equals(id) & t.status.equals(OutboxStatus.pending)))
        .write(OfflineOutboxCompanion(status: const Value(OutboxStatus.syncing),
          updatedAt: Value(DateTime.now().toUtc())));
    return changed == 1;
  }

  Future<void> markSyncing(int id) {
    return (_db.update(_db.offlineOutbox)..where((t) => t.id.equals(id))).write(
      OfflineOutboxCompanion(
        status: const Value(OutboxStatus.syncing),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> markSynced(int id) {
    return (_db.update(_db.offlineOutbox)..where((t) => t.id.equals(id))).write(
      OfflineOutboxCompanion(
        status: const Value(OutboxStatus.synced),
        lastErrorRu: const Value(null),
        nextRetryAt: const Value(null),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> markPendingRetry(
    int id, {
    required int retryCount,
    String? lastErrorRu,
    DateTime? nextRetryAt,
  }) {
    return (_db.update(_db.offlineOutbox)..where((t) => t.id.equals(id))).write(
      OfflineOutboxCompanion(
        status: const Value(OutboxStatus.pending),
        retryCount: Value(retryCount),
        lastErrorRu: Value(lastErrorRu),
        nextRetryAt: Value(nextRetryAt?.toUtc()),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> markFailedNeedsReview(
    int id, {
    required int retryCount,
    required String lastErrorRu,
  }) {
    return (_db.update(_db.offlineOutbox)..where((t) => t.id.equals(id))).write(
      OfflineOutboxCompanion(
        status: const Value(OutboxStatus.failedNeedsReview),
        retryCount: Value(retryCount),
        lastErrorRu: Value(lastErrorRu),
        nextRetryAt: const Value(null),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// Возвращает ошибочную запись обратно в `pending` для ручного повтора.
  Future<bool> retryItem(int id, {String? reviewedVersion}) => transaction(() async {
    final row = await getById(id);
    if (row == null || row.status != OutboxStatus.failedNeedsReview) return false;
    final payload = decodePayload(row);
    final conflict = payload['_server_conflict'];
    if (conflict != null) {
      if (conflict is! Map || conflict['current_entity'] is! Map ||
          !OutboxOperationType.isMutation(row.operationType) ||
          payload['create'] == true || payload['delete'] == true ||
          reviewedVersion == null || DateTime.tryParse(reviewedVersion) == null ||
          conflict['updated_at'] != reviewedVersion) {
        return false;
      }
      payload..remove('_server_conflict')..['version'] = reviewedVersion;
    }
    final changed = await (_db.update(_db.offlineOutbox)
          ..where((t) => t.id.equals(id) & t.status.equals(OutboxStatus.failedNeedsReview)))
        .write(OfflineOutboxCompanion(
          status: const Value(OutboxStatus.pending),
          nextRetryAt: const Value(null),
          payloadJson: Value(jsonEncode(payload)),
          updatedAt: Value(DateTime.now().toUtc()),
        ));
    return changed == 1;
  });

  Future<({int retried, int skippedConflicts})> retryAllFailed({
    required int organizationId,
    required int userId,
  }) async {
    final conflicts = await (_db.select(_db.offlineOutbox)
          ..where((t) =>
              t.organizationId.equals(organizationId) &
              t.userId.equals(userId) &
              t.status.equals(OutboxStatus.failedNeedsReview) &
              t.payloadJson.like('%"_server_conflict":%')))
        .get();
    final retried = await (_db.update(_db.offlineOutbox)
          ..where((t) =>
              t.organizationId.equals(organizationId) &
              t.userId.equals(userId) &
              t.status.equals(OutboxStatus.failedNeedsReview) &
              t.payloadJson.like('%"_server_conflict":%').not()))
        .write(
      OfflineOutboxCompanion(
        status: const Value(OutboxStatus.pending),
        nextRetryAt: const Value(null),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    return (retried: retried, skippedConflicts: conflicts.length);
  }

  /// Явное удаление записи (для кассы — только после двойного подтверждения;
  /// для сообщений чата также удаляет локальную постоянную копию вложения).
  Future<int> deleteItem(
    int id, {
    OfflineOutboxDb? expected,
    bool Function()? stillCurrent,
  }) async {
    String? localFile;
    final removed = await transaction(() async {
      final current = await getById(id);
      if (current == null ||
          current.status == OutboxStatus.syncing ||
          current.status == OutboxStatus.synced &&
              current.operationType != OutboxOperationType.fileImport) {
        return 0;
      }
      // Compare the entire row inside the claim transaction. A retry can
      // return to pending with the same id but a different attempt or payload.
      if ((expected != null && current != expected) ||
          (OutboxOperationType.isCashierOperation(current.operationType) &&
              (expected == null || stillCurrent == null ||
                  current.status != OutboxStatus.pending &&
                      current.status != OutboxStatus.failedNeedsReview)) ||
          stillCurrent?.call() == false) {
        return 0;
      }
      if (OutboxOperationType.isCashierOperation(current.operationType)) {
        return (_db.delete(_db.offlineOutbox)..where((t) =>
            t.id.equals(current.id) & t.organizationId.equals(current.organizationId) &
            t.userId.equals(current.userId) & t.idempotencyKey.equals(current.idempotencyKey) &
            t.status.equals(current.status))).go();
      }
      if (OutboxOperationType.isMutation(current.operationType)) {
        await undoProjection(current);
      }
      final payload = decodePayload(current);
      if (current.operationType == OutboxOperationType.incidentChatMessage) {
        localFile = payload['local_file_path'] as String?;
      }
      await staging.discard(payload);
      return (_db.delete(_db.offlineOutbox)..where((t) => t.id.equals(id))).go();
    });
    if (removed > 0 && localFile?.isNotEmpty == true) {
      try {
        final file = File(localFile!);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    return removed;
  }

  /// Пути локальных вложений чата, которые всё ещё ждут отправки (для уборки осиротевших).
  Future<Set<String>> pendingChatAttachmentPaths() async {
    final rows = await (_db.select(_db.offlineOutbox)
          ..where((t) =>
              t.operationType.equals(OutboxOperationType.incidentChatMessage) &
              t.status.isNotValue(OutboxStatus.synced)))
        .get();
    return {
      for (final r in rows)
        if (decodePayload(r)['local_file_path'] case final String p
            when p.isNotEmpty)
          p,
    };
  }

  /// Декодирует сохранённый JSON тела операции.
  static Map<String, dynamic> decodePayload(OfflineOutboxDb item) {
    try {
      final decoded = jsonDecode(item.payloadJson);
      return decoded is Map<String, dynamic>
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }
}
