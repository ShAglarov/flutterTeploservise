import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../models/cashier_outbox.dart';
import '../repositories/offline_outbox_repository.dart';
import '../services/tenant_service.dart';
import '../utils/app_theme.dart';
import '../utils/money_format.dart';

const _changed = 'Состояние операции изменилось. Запись не удалена.';

bool _owns(OutboxActorScope actor, OfflineOutboxDb item) =>
    actor.organizationId > 0 &&
    actor.userId > 0 &&
    item.organizationId == actor.organizationId &&
    item.userId == actor.userId;

/// Confirming a local cancellation never reverses a server payment.
Future<bool> confirmCashierDiscard(
  BuildContext context,
  WidgetRef ref,
  OfflineOutboxDb item, {
  Key confirmKey = const Key('confirm_delete_outbox_item_btn'),
}) async {
  final repo = ref.read(offlineOutboxRepositoryProvider);
  final session = ref.read(tenantSessionProvider);
  if (!OutboxOperationType.isCashierOperation(item.operationType) ||
      !_owns(ref.read(outboxActorScopeProvider), item) ||
      item.status == OutboxStatus.syncing ||
      item.status == OutboxStatus.synced) {
    return false;
  }
  var checked = false;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => Consumer(
      builder: (ctx, dialogRef, _) {
        final owner = dialogRef.watch(outboxActorScopeProvider);
        final current = dialogRef.watch(outboxActiveItemsProvider);
        if (!_owns(owner, item) ||
            dialogRef.watch(tenantSessionProvider) != session ||
            !identical(
              repo,
              dialogRef.watch(offlineOutboxRepositoryProvider),
            ) ||
            current.hasError ||
            current.hasValue && !current.value!.contains(item)) {
          return AlertDialog(
            content: const Text(_changed),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Закрыть'),
              ),
            ],
          );
        }
        return StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            scrollable: true,
            title: const Text('Отменить операцию в очереди?'),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.title.isEmpty ? item.operationType : item.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (CashierOutbox.isPayment(item))
                  Text(
                    'Сумма: ${formatRub(CashierOutbox.paymentCents(item) / 100)}',
                  )
                else if (item.amount != null)
                  Text('Сумма: ${formatRub(item.amount!)}'),
                if (item.accountNumber?.isNotEmpty == true)
                  Text('ЛС: ${item.accountNumber}'),
                const SizedBox(height: 12),
                const Text(
                  'Операция больше не будет отправлена. Если деньги уже приняты, '
                  'удаление может создать расхождение в кассе.',
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: checked,
                  title: const Text(
                    'Операция сверена с кассой и не должна отправляться',
                  ),
                  onChanged: (v) => update(() => checked = v == true),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                key: confirmKey,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.red(ctx),
                ),
                onPressed: checked && current.asData != null
                    ? () => Navigator.pop(ctx, true)
                    : null,
                child: const Text('Удалить'),
              ),
            ],
          ),
        );
      },
    ),
  );
  if (!context.mounted || confirmed != true || !checked) return false;
  return discardConfirmedOutboxItem(context, ref, repo, item, session: session);
}

Future<bool> discardConfirmedOutboxItem(
  BuildContext context,
  WidgetRef ref,
  OfflineOutboxRepository repo,
  OfflineOutboxDb item, {
  int? session,
}) async {
  bool stillCurrent() =>
      context.mounted &&
      identical(repo, ref.read(offlineOutboxRepositoryProvider)) &&
      (session == null || ref.read(tenantSessionProvider) == session) &&
      _owns(ref.read(outboxActorScopeProvider), item);
  var message = _changed;
  try {
    final cashier = OutboxOperationType.isCashierOperation(item.operationType);
    if (stillCurrent() &&
        (!cashier || session != null) &&
        ref.read(outboxActiveItemsProvider).asData?.value.contains(item) ==
            true &&
        item.status != OutboxStatus.syncing &&
        item.status != OutboxStatus.synced &&
        await repo.deleteItem(
              item.id,
              expected: item,
              stillCurrent: stillCurrent,
            ) ==
            1) {
      return stillCurrent();
    }
  } on StateError catch (error) {
    message = error.message;
  } catch (_) {
    message =
        'Не удалось удалить запись. Проверьте очередь и повторите попытку.';
  }
  if (context.mounted) {
    ref.invalidate(outboxActiveItemsProvider);
    if (item.docId case final int docId
        when OutboxOperationType.isCashierOperation(item.operationType)) {
      ref.invalidate(outboxDocItemsProvider(docId));
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
  return false;
}
