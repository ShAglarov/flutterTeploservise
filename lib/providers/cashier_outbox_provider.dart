import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/cashier_detail_models.dart';
import '../models/cashier_outbox.dart';
import '../models/permission_key.dart';
import '../repositories/offline_outbox_repository.dart';
import '../services/cashier_service.dart';
import '../services/offline_cache_interceptor.dart';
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

/// One check per stable snapshot and set of payment keys. Reading the cache
/// again or repainting the same document must not start another HTTP request.
final _verify = FutureProvider.autoDispose
    .family<_Verification, (_Source, String)>((ref, query) async {
      final (source, encoded) = query;
      final session = ref.watch(tenantSessionProvider);
      final actor = ref.watch(outboxActorScopeProvider);
      final doc = source.snapshot['id'] as int;
      final wanted = (jsonDecode(encoded) as List).cast<String>().toSet();
      const unavailable = (keys: <String>{}, complete: false);
      if (ref.watch(isOfflineProvider) ||
          !ref
              .watch(permissionStateProvider)
              .hasPermission(PermissionKey.accountRead)) {
        return unavailable;
      }
      final service = ref.watch(cashierServiceProvider);
      final cache = ref.watch(offlineCacheStoreProvider);
      final path = '/payment-documents/$doc/operations';
      bool allowed() =>
          ref.mounted &&
          !ref.read(isOfflineProvider) &&
          session == ref.read(tenantSessionProvider) &&
          identical(actor, ref.read(outboxActorScopeProvider)) &&
          ref
              .read(permissionStateProvider)
              .hasPermission(PermissionKey.accountRead);
      Future<_Verification> readJournal(Object token) async {
        final keys = <String>{};
        final incomplete = (keys: keys, complete: false);
        bool current() => allowed() && cache.version(path) == token;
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
            final raw = await service.getOperationsSnapshot(
              doc,
              offset: offset,
              fresh: true,
            );
            final page = CashierOperationsPage.fromJson(raw);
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
            }
            // Store only validated pages so a wrong-doc response cannot be
            // associated with this document by the normal HTTP interceptor.
            final valid = await cache.saveIfCurrent(path, token, () async {
              if (cache.organizationId == actor.organizationId &&
                  await cache.ownsCashierData(actor.userId) &&
                  current()) {
                await OfflineResolver.absorb(cache, path, const {}, raw);
              }
            });
            if (!valid || !current()) return incomplete;
            keys.addAll(
              page.operations.map((op) => op.clientTxId).whereType<String>(),
            );
            offset += page.count;
            if (offset == total && !page.truncated) break;
            if (page.count == 0 || offset >= total) return incomplete;
          }
          return (keys: keys, complete: true);
        } catch (_) {
          // A failed read does not prove that the pending payment was rejected.
          return incomplete;
        }
      }

      // An update to any payment document fences the entire collection.
      // Discard all pages from a superseded read. Without a fresh check the
      // provider would cache an inconclusive result until this doc changes.
      for (var attempt = 0; attempt < 2; attempt++) {
        final token = cache.version(path);
        final result = await readJournal(token);
        if (!allowed()) return unavailable;
        if (cache.version(path) == token) return result;
        if (!identical(cache, ref.read(offlineCacheStoreProvider)) ||
            cache.organizationId != actor.organizationId ||
            !cache.acceptsCashier(actor.userId)) {
          return unavailable;
        }
      }
      return unavailable;
    });

// A command can disappear before its new document reaches this screen.
// Remember the projected balance only while this actor is viewing this doc.
typedef _Balance = ({Object? paid, Object? debt});
final _observed = Provider.autoDispose
    .family<Map<String, ({int id, _Balance balance})>, (int, bool)>((ref, _) {
      ref.watch(tenantSessionProvider);
      ref.watch(outboxActorScopeProvider);
      ref.watch(offlineOutboxRepositoryProvider);
      ref.watch(offlineCacheStoreProvider);
      return {};
    });

final _synced = FutureProvider.autoDispose.family<bool, (int, String)>((
  ref,
  query,
) async {
  final actor = ref.watch(outboxActorScopeProvider);
  final item = await ref
      .watch(offlineOutboxRepositoryProvider)
      .getById(query.$1);
  return item != null &&
      item.status == OutboxStatus.synced &&
      item.idempotencyKey == query.$2 &&
      item.organizationId == actor.organizationId &&
      item.userId == actor.userId;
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
      if (items == null) return const CashierOutbox();
      final actor = ref.watch(outboxActorScopeProvider);
      final cache = ref.watch(offlineCacheStoreProvider);
      if (cache.identity != null &&
          (cache.organizationId != actor.organizationId ||
              !cache.acceptsCashier(actor.userId))) {
        return const CashierOutbox();
      }
      final observed = ref.watch(_observed((id, source.details)));
      if (items.isEmpty && observed.isEmpty) return const CashierOutbox();
      final rawKeys = CashierOutbox.confirmedKeys(raw, id);
      final confirmed = {...rawKeys};
      final totals = raw['totals'];
      final balance = (
        paid: totals is Map ? totals['paid'] : raw['total_paid'],
        debt: totals is Map ? totals['debt_end'] : raw['total_debt_end'],
      );
      final initial = CashierOutbox.forDocument(
        items,
        docId: id,
        actor: actor,
        confirmed: confirmed,
      );
      final payments = initial.pending.where(CashierOutbox.isPayment).toList();
      final active = {for (final item in payments) item.idempotencyKey};
      final rejected = {for (final item in initial.review) item.idempotencyKey};
      var waiting = false;
      for (final key in observed.keys.toList()) {
        final previous = observed[key]!;
        if (rawKeys.contains(key) ||
            rejected.contains(key) ||
            balance != previous.balance &&
                balance.paid != null &&
                balance.paid != 0) {
          observed.remove(key);
        } else if (!active.contains(key)) {
          // A local cancellation is a deletion, not a confirmed payment.
          final synced = ref.watch(_synced((previous.id, key))).asData?.value;
          if (synced == false) {
            observed.remove(key);
          } else {
            waiting = true;
          }
        }
      }
      final checking = <String>{};
      if (payments.isNotEmpty) {
        final local = ref.watch(_journalKeys(id));
        confirmed.addAll(local.asData?.value ?? const <String>{});
        final version = raw['updated_at']?.toString();
        final wanted = <String>{};
        final uncertainBalance = <String>{};
        for (final op in payments) {
          final key = op.idempotencyKey;
          final payload = OfflineOutboxRepository.decodePayload(op);
          final base = payload['_cashier_base'];
          final sameRevision =
              version != null && payload['_cashier_version'] == version;
          final original =
              base is Map &&
              base['paid'] == balance.paid &&
              base['debt_end'] == balance.debt;
          if (balance.paid == null ||
              balance.paid == 0 ||
              original ||
              sameRevision) {
            uncertainBalance.add(key);
          }
          if (confirmed.contains(key)) continue;
          if (local.isLoading || local.hasError) {
            checking.add(key);
            continue;
          }
          // Missing paid is not a zero. After a crash the command may be
          // pending again even when its first POST succeeded.
          if (CashierOutbox.canProjectWithoutJournal(
            op,
            payload,
            paid: balance.paid,
            debt: balance.debt,
            version: version,
            offline: ref.watch(isOfflineProvider),
          )) {
            continue;
          }
          wanted.add(key);
        }
        if (wanted.isNotEmpty) {
          final checked = ref
              .watch(_verify((source, jsonEncode(wanted.toList()..sort()))))
              .asData
              ?.value;
          if (checked != null) confirmed.addAll(checked.keys);
          if (checked?.complete != true) checking.addAll(wanted);
        }
        for (final op in payments) {
          final key = op.idempotencyKey;
          if (!confirmed.contains(key)) {
            if (!checking.contains(key) || uncertainBalance.contains(key)) {
              observed[key] = (id: op.id, balance: balance);
            }
          } else if (uncertainBalance.contains(key) ||
              observed.containsKey(key)) {
            observed[key] = (id: op.id, balance: balance);
            waiting = true;
          }
        }
      }
      final projection = CashierOutbox.forDocument(
        items,
        docId: id,
        actor: actor,
        confirmed: confirmed,
        checkingKeys: checking,
      );
      return CashierOutbox(
        pending: projection.pending,
        review: projection.review,
        checking: projection.checking,
        waitingForBalance: waiting,
      );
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
