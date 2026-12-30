import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/cashier_detail_models.dart';
import '../models/cashier_outbox.dart';
import '../models/permission_key.dart';
import '../repositories/offline_outbox_repository.dart';
import '../services/cashier_service.dart';
import '../services/offline_cache_store.dart';
import '../services/permission_service.dart';
import '../services/tenant_service.dart';
import 'connectivity_provider.dart';

typedef _Source = ({Map<String, dynamic> snapshot, bool details});
typedef _Verification = ({Set<String> keys, bool complete});

final _journalKeys = StreamProvider.autoDispose.family<Set<String>, int>((
  ref,
  doc,
) {
  final actor = ref.watch(outboxActorScopeProvider);
  final cache = ref.watch(offlineCacheStoreProvider);
  if (cache.organizationId != actor.organizationId) {
    return Stream.value(const <String>{});
  }
  return cache.watchCashierKeys(doc, actor.userId);
});

/// One check per snapshot and set of payment keys. Reading the local cache
/// again or repainting the same document must not start another HTTP request.
final _verify = FutureProvider.autoDispose
    .family<_Verification, (_Source, String)>((ref, query) async {
      final (source, encoded) = query;
      final session = ref.watch(tenantSessionProvider);
      final actor = ref.watch(outboxActorScopeProvider);
      final doc = source.snapshot['id'] as int;
      final wanted = (jsonDecode(encoded) as List).cast<String>().toSet();
      final keys = <String>{};
      final incomplete = (keys: keys, complete: false);
      if (ref.watch(isOfflineProvider) ||
          !ref
              .watch(permissionStateProvider)
              .hasPermission(PermissionKey.accountRead)) {
        return incomplete;
      }
      final service = ref.watch(cashierServiceProvider);
      bool current() =>
          ref.mounted &&
          session == ref.read(tenantSessionProvider) &&
          identical(actor, ref.read(outboxActorScopeProvider)) &&
          ref
              .read(permissionStateProvider)
              .hasPermission(PermissionKey.accountRead);
      try {
        if (!source.details) {
          final result = await service.getDetails(doc);
          if (!current() ||
              result.servedFromCache ||
              result.details.id != doc) {
            return incomplete;
          }
          keys.addAll(CashierOutbox.confirmedKeys(result.details.raw, doc));
        }
        // A ledger may contain only a subset of client_tx_id values. Missing
        // keys can be ruled out only by a complete, fresh, consistent journal.
        final seen = <int>{};
        int? total;
        var offset = 0;
        while (!keys.containsAll(wanted)) {
          final page = await service.getOperations(
            doc,
            offset: offset,
            fresh: true,
          );
          if (!current() ||
              page.docId != doc ||
              page.offset != offset ||
              page.count != page.operations.length ||
              page.total < offset + page.count ||
              (total != null && page.total != total)) {
            return incomplete;
          }
          total = page.total;
          for (final op in page.operations) {
            if (op.isPendingLocal || op.id <= 0 || !seen.add(op.id)) {
              return incomplete;
            }
            if (op.clientTxId != null) keys.add(op.clientTxId!);
          }
          offset += page.count;
          if (offset == total && !page.truncated) break;
          if (page.count == 0 || offset >= total) return incomplete;
        }
        return (keys: keys, complete: true);
      } catch (_) {
        // A failed read does not prove that the pending payment was rejected.
        return incomplete;
      }
    });

final cashierOutboxProvider = Provider.autoDispose
    .family<CashierOutbox, _Source>((ref, source) {
      final raw = source.snapshot;
      final id = raw['id'];
      if (id is! int) return const CashierOutbox();
      final queue = source.details
          ? ref.watch(outboxDocItemsProvider(id))
          : ref.watch(outboxActiveItemsProvider);
      final items = queue.asData?.value;
      if (items == null || items.isEmpty) return const CashierOutbox();
      final actor = ref.watch(outboxActorScopeProvider);
      final confirmed = CashierOutbox.confirmedKeys(raw, id);
      CashierOutbox project({Set<String> checking = const {}}) =>
          CashierOutbox.forDocument(
            items,
            docId: id,
            actor: actor,
            confirmed: confirmed,
            checkingKeys: checking,
          );
      final initial = project();
      if (initial.pending.isEmpty) return initial;

      final local = ref.watch(_journalKeys(id));
      confirmed.addAll(local.asData?.value ?? const <String>{});
      final remaining = project();
      final payments = remaining.pending.where(CashierOutbox.isPayment);
      if (payments.isEmpty) return remaining;
      if (local.isLoading) {
        return project(
          checking: {for (final op in payments) op.idempotencyKey},
        );
      }
      // Equal amounts do not identify duplicate payments. A matching original
      // document revision is safe even if the device has lost its connection.
      final paid = raw['totals'] is Map
          ? raw['totals']['paid']
          : raw['total_paid'];
      if ((paid ?? 0) == 0) return remaining;
      final version = raw['updated_at']?.toString();
      final wanted = <String>{};
      for (final op in payments) {
        final payload = OfflineOutboxRepository.decodePayload(op);
        if (version != null && payload['_cashier_version'] == version) continue;
        if (ref.watch(isOfflineProvider) &&
            op.status == OutboxStatus.pending &&
            op.retryCount == 0 &&
            op.lastErrorRu == null &&
            op.nextRetryAt == null) {
          continue;
        }
        wanted.add(op.idempotencyKey);
      }
      if (wanted.isEmpty) return remaining;
      final checked = ref
          .watch(_verify((source, jsonEncode(wanted.toList()..sort()))))
          .asData
          ?.value;
      if (checked != null) confirmed.addAll(checked.keys);
      return project(checking: checked?.complete == true ? const {} : wanted);
    });

CashierOutbox projectCashierDetails(
  WidgetRef ref,
  CashierDocumentDetails details, {
  bool watch = true,
}) {
  final provider = cashierOutboxProvider((
    snapshot: details.raw,
    details: true,
  ));
  return watch ? ref.watch(provider) : ref.read(provider);
}
