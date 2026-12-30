import '../database/database.dart';
import '../repositories/offline_outbox_repository.dart';
import '../utils/api_json.dart';

/// Payments still travelling to the server and rows retained for review
/// belong in the same queue, but only the former change the balance.
class CashierOutbox {
  const CashierOutbox({
    this.pending = const [],
    this.review = const [],
    this.checking = const [],
    this.waitingForBalance = false,
  });

  final List<OfflineOutboxDb> pending;
  final List<OfflineOutboxDb> review;
  final List<OfflineOutboxDb> checking;
  final bool waitingForBalance;
  bool get needsCheck => waitingForBalance || checking.isNotEmpty;

  List<OfflineOutboxDb> get visible =>
      [...pending, ...checking, ...review]
        ..sort((a, b) => a.clientCreatedAt.compareTo(b.clientCreatedAt));

  static bool isPayment(OfflineOutboxDb item) =>
      item.operationType == OutboxOperationType.cashierPayment ||
      item.operationType == OutboxOperationType.cashierPayAuto;

  static bool canProjectWithoutJournal(
    OfflineOutboxDb op,
    Map<String, dynamic> payload, {
    required Object? paid,
    required Object? debt,
    required String? version,
    required bool offline,
  }) {
    if (paid == null) return false;
    if (paid == 0 ||
        version != null && version == payload['_cashier_version']) {
      return true;
    }
    final base = payload['_cashier_base'];
    return offline &&
        op.status == OutboxStatus.pending &&
        op.retryCount == 0 &&
        op.lastErrorRu == null &&
        op.nextRetryAt == null &&
        base is Map &&
        base['paid'] == paid &&
        base['debt_end'] == debt;
  }

  static int _cents(dynamic value) {
    final amount = asDoubleOrNull(value);
    return amount != null && amount.isFinite ? (amount * 100).round() : 0;
  }

  static Map<String, int> manualLines(Map<String, dynamic> payload) {
    final result = <String, int>{};
    for (final entry in payload.entries) {
      if (!entry.key.startsWith('paid_')) continue;
      final cents = _cents(entry.value);
      if (cents > 0) result[entry.key.substring(5)] = cents;
    }
    return result;
  }

  static int paymentCents(OfflineOutboxDb item, [Map<String, dynamic>? data]) {
    if (!isPayment(item)) return 0;
    final payload = data ?? OfflineOutboxRepository.decodePayload(item);
    if (item.operationType == OutboxOperationType.cashierPayment) {
      final lines = manualLines(payload);
      if (lines.isNotEmpty) return lines.values.fold<int>(0, (a, b) => a + b);
    }
    final accepted = payload['offline_accepted_cents'];
    if (accepted is int) return accepted > 0 ? accepted : 0;
    // Older entries may have only amount or total_amount. The stored amount
    // represents accepted funds; the tendered total can include change.
    final cents = _cents(
      item.amount ?? payload['amount'] ?? payload['total_amount'],
    );
    return cents > 0 ? cents : 0;
  }

  double get paid =>
      pending.fold<int>(0, (a, item) => a + paymentCents(item)) / 100;
  double get charged => _adjustment(OutboxOperationType.cashierCharge);
  double get recalc => _adjustment(OutboxOperationType.cashierRecalc);

  double _adjustment(String type) =>
      pending
          .where((op) => op.operationType == type)
          .fold<int>(
            0,
            (a, item) =>
                a +
                _cents(
                  OfflineOutboxRepository.decodePayload(item)['amount'] ??
                      item.amount,
                ),
          ) /
      100;

  /// Do not treat a synthetic entry from the offline journal as a server echo.
  static Set<String> confirmedKeys(Map snapshot, int docId) {
    final keys = <String>{};
    void read(Map row) {
      final target = row['payment_document_id'] ?? row['doc_id'];
      if (target != null && target.toString() != '$docId') return;
      if (row['_local_pending'] == true ||
          row['source'] == 'offline_outbox' ||
          (row['id'] is num && row['id'] < 0)) {
        return;
      }
      final key = row['client_tx_id'];
      if (key is String && key.trim().isNotEmpty) keys.add(key);
    }

    read(snapshot);
    for (final field in ['ledger', 'operations']) {
      if (snapshot[field] case final List rows) {
        for (final row in rows.whereType<Map>()) {
          read(row);
        }
      }
    }
    return keys;
  }

  static CashierOutbox forDocument(
    Iterable<OfflineOutboxDb> rows, {
    required int docId,
    OutboxActorScope? actor,
    Set<String> confirmed = const {},
    Set<String> checkingKeys = const {},
  }) {
    final pending = <OfflineOutboxDb>[];
    final review = <OfflineOutboxDb>[];
    final checking = <OfflineOutboxDb>[];
    final seen = <String>{};
    for (final op in rows) {
      if (op.docId != docId ||
          !OutboxOperationType.isCashierOperation(op.operationType) ||
          actor != null &&
              (op.userId != actor.userId ||
                  op.organizationId != actor.organizationId ||
                  actor.userId <= 0 ||
                  actor.organizationId <= 0)) {
        continue;
      }
      if (op.status == OutboxStatus.failedNeedsReview) {
        review.add(op);
        continue;
      }
      if (op.status != OutboxStatus.pending &&
          op.status != OutboxStatus.syncing) {
        continue;
      }
      if (confirmed.contains(op.idempotencyKey) ||
          !seen.add(op.idempotencyKey)) {
        continue;
      }
      (checkingKeys.contains(op.idempotencyKey) ? checking : pending).add(op);
    }
    return CashierOutbox(pending: pending, review: review, checking: checking);
  }
}
