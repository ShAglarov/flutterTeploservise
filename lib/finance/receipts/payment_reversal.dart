import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/connectivity_provider.dart';
import '../../services/permission_service.dart';
import '../finance_api.dart';
import 'payment_sources.dart';

/// null — пользователь передумал. Пустая карта — исходная операция не
/// связана с журналом, оставляем прежнюю серверную проверку и формат запроса.
Future<Map<String, dynamic>?> confirmPaymentReversal(
  BuildContext context,
  WidgetRef ref, {
  required int operationId,
  required bool undo,
  required String reason,
}) async {
  final api = ref.read(financeApiProvider);
  final Map receipt;
  try {
    receipt = await api.get('/receipts/operation/$operationId') as Map;
  } on DioException catch (error) {
    if (error.response?.statusCode == 404) return const {};
    rethrow;
  }
  if (!context.mounted || ref.read(financeApiProvider) != api) return null;
  final canCorrect = ref
      .read(permissionStateProvider)
      .hasPermission('finance.correct');
  final historical =
      const {'legacy', 'reconcile'}.contains(receipt['channel']) &&
      receipt['entry_id'] == null;
  if (!canCorrect && !historical) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Для исправления оплаты нужны права на корректировку финансов.',
        ),
      ),
    );
    return null;
  }
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (_) => _ConfirmReversal(
      key: ObjectKey(api),
      api: api,
      receipt: receipt,
      operationId: operationId,
      undo: undo,
      reason: reason,
    ),
  );
}

class _ConfirmReversal extends ConsumerStatefulWidget {
  const _ConfirmReversal({
    super.key,
    required this.api,
    required this.receipt,
    required this.operationId,
    required this.undo,
    required this.reason,
  });

  final FinanceApi api;
  final Map receipt;
  final int operationId;
  final bool undo;
  final String reason;

  @override
  ConsumerState<_ConfirmReversal> createState() => _ConfirmReversalState();
}

class _ConfirmReversalState extends ConsumerState<_ConfirmReversal> {
  late String _reason = widget.reason;
  String _recipient = '';
  late String _action = widget.receipt['status'] == 'refunded'
      ? 'technical'
      : widget.undo
      ? 'cancel'
      : 'restore';

  @override
  Widget build(BuildContext context) {
    if (ref.watch(financeApiProvider) != widget.api) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      });
      return const SizedBox.shrink();
    }
    final row = widget.receipt;
    final amount = row['amount_cents'] as int;
    final balance = row['balance_cents'] as int?;
    final refunded = row['status'] == 'refunded';
    final bank = row['method'] == 'bank' || row['status'] == 'bank';
    final canRefund = ref.watch(cashierFinanceEnabledProvider);
    final refund = _action == 'refund';
    final mandatory = refund || _action == 'technical';
    final offline = ref.watch(isOfflineProvider);
    final valid =
        !offline &&
        (!mandatory || _reason.trim().length >= 3) &&
        (!refund || _recipient.trim().length >= 2);
    final affectsCash =
        !bank &&
        _action != 'technical' &&
        (widget.undo
            ? row['status'] == 'posted'
            : row['status'] == 'cancelled' && row['entry_id'] != null);
    final after = balance == null
        ? null
        : balance + (affectsCash ? (widget.undo ? -amount : amount) : 0);

    return AlertDialog(
      scrollable: true,
      title: Text('Оплата №${row['payment_id']} · ${formatMoney(amount)}'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (offline) const Text('Для подтверждения нужна связь с сервером.'),
          if (widget.undo && row['status'] == 'posted') ...[
            Wrap(
              spacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('Ошибка ввода'),
                  selected: _action == 'cancel',
                  onSelected: (_) => setState(() => _action = 'cancel'),
                ),
                ChoiceChip(
                  label: const Text('Без движения денег'),
                  selected: _action == 'technical',
                  onSelected: (_) => setState(() => _action = 'technical'),
                ),
                if (canRefund)
                  ChoiceChip(
                    label: const Text('Возврат жильцу'),
                    selected: refund,
                    onSelected: (_) => setState(() => _action = 'refund'),
                  ),
              ],
            ),
            Text(switch (_action) {
              'refund' =>
                'Подтвердите фактическую выдачу всей суммы из кассы платежа.',
              'technical' =>
                'Исправим распределение на лицевом счёте. Поступление останется в кассе, потребуется сверка.',
              _ => 'Сторнируем ошибочную запись без выдачи наличных.',
            }),
          ] else if (bank)
            const Text(
              'Данные о платеже уйдут на сверку. Подтверждённое движение банка не изменится.',
            )
          else if (refunded)
            const Text(
              'Деньги уже возвращены. Восстановится только запись в лицевом счёте, без нового прихода.',
            )
          else if (affectsCash)
            const Text('Восстановим ранее отменённое поступление в кассу.')
          else
            const Text(
              'Изменится запись в лицевом счёте. Проверьте результат сверки в журнале.',
            ),
          if (balance != null && after != null && !bank)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Остаток кассы  ${formatMoney(balance)} → ${formatMoney(after)}',
              ),
            ),
          if (refund)
            TextFormField(
              key: const Key('cashier_refund_recipient'),
              initialValue: _recipient,
              maxLength: 160,
              decoration: const InputDecoration(
                labelText: 'Получатель возврата',
              ),
              onChanged: (value) => setState(() => _recipient = value),
            ),
          TextFormField(
            key: const Key('cashier_reversal_basis'),
            initialValue: _reason,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: mandatory ? 'Основание (от 3 символов)' : 'Основание',
            ),
            onChanged: (value) => setState(() => _reason = value),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Назад'),
        ),
        FilledButton(
          key: const Key('cashier_reversal_confirm'),
          onPressed: valid
              ? () => Navigator.of(context).pop({
                  'finance_action': _action,
                  'expected_operation_id': widget.operationId,
                  'receipt_version': row['version'] as int,
                  if (refund) 'recipient': _recipient.trim(),
                  if (_reason.trim().isNotEmpty) 'reason': _reason.trim(),
                })
              : null,
          child: const Text('Подтвердить'),
        ),
      ],
    );
  }
}

class CashPaymentLink extends ConsumerWidget {
  const CashPaymentLink({super.key, required this.paymentId});

  final int paymentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canInspectReceiptProvider)) return const SizedBox.shrink();
    return TextButton.icon(
      key: Key('finance_payment_$paymentId'),
      onPressed: () => Navigator.of(
        context,
      ).pushNamed('/finance/payment', arguments: paymentId),
      icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
      label: const Text('Движение в журнале'),
    );
  }
}
