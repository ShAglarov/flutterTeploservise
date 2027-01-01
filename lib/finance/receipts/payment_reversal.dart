import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/connectivity_provider.dart';
import '../../services/permission_service.dart';
import '../finance_api.dart';
import '../finance_sync.dart';
import 'payment_sources.dart';
import 'receipt_ui.dart';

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
  if (financeIsOffline(api) || financeSyncFor(api)?.denied == true) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Проверьте связь и доступ к оплате.')),
    );
    return null;
  }
  final Map receipt;
  try {
    receipt = await api.getFresh('/receipts/operation/$operationId') as Map;
  } on DioException catch (error) {
    if (error.response?.statusCode == 404) {
      if (!context.mounted ||
          ref.read(financeApiProvider) != api ||
          financeSyncFor(api)?.denied == true ||
          financeIsOffline(api)) {
        return null;
      }
      return const {};
    }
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
    builder: (dialog) {
      final sync = financeSyncFor(api);
      final form = _ConfirmReversal(
        key: ObjectKey(api),
        api: api,
        receipt: receipt,
        operationId: operationId,
        undo: undo,
        reason: reason,
      );
      if (sync == null) return form;
      return ListenableBuilder(
        listenable: sync,
        child: form,
        builder: (_, child) => sync.denied
            ? AlertDialog(
                scrollable: true,
                content: const Text(
                  'Изменились права. Откройте оплату заново.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('Назад'),
                  ),
                ],
              )
            : child!,
      );
    },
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

class _ConfirmReversalState extends ConsumerState<_ConfirmReversal>
    with FinanceLiveState<_ConfirmReversal> {
  bool _checking = false;
  bool _stale = false;
  bool _balanceChanged = false;
  String? _error;
  late int? _balance = widget.receipt['balance_cents'] as int?;

  Future<void> _refresh() async {
    if (_checking || _stale) return;
    final api = widget.api;
    if (financeIsOffline(api) ||
        ref.read(isOfflineProvider) ||
        financeSyncFor(api)?.denied == true) {
      setState(() => _error = 'Не удалось проверить актуальность оплаты.');
      return;
    }
    setState(() => _checking = true);
    try {
      final result =
          await api.getFresh('/receipts/operation/${widget.operationId}')
              as Map;
      if (!mounted || ref.read(financeApiProvider) != api) return;
      if (financeIsOffline(api) || financeSyncFor(api)?.denied == true) {
        _error = 'Не удалось проверить актуальность оплаты.';
        return;
      }
      _error = null;
      // Версию, основание и сумму не подменяем без согласия кассира.
      _stale = const [
        'payment_id',
        'cashier_name',
        'account_name',
        'cash_register',
        'version',
        'entry_id',
        'method',
        'status',
        'amount_cents',
        'channel',
      ].any((key) => widget.receipt[key] != result[key]);
      if (!_stale && _balance != result['balance_cents']) {
        _balance = result['balance_cents'] as int?;
        _balanceChanged = true;
      }
    } catch (error) {
      if (mounted) _error = financeError(error);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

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
    watchFinance(widget.api, _refresh);
    final row = widget.receipt;
    final amount = row['amount_cents'] as int;
    final balance = _balance;
    final refunded = row['status'] == 'refunded';
    final bank = row['method'] == 'bank' || row['status'] == 'bank';
    final canRefund = ref.watch(cashierFinanceEnabledProvider);
    final refund = _action == 'refund';
    final mandatory = refund || _action == 'technical';
    final offline =
        ref.watch(isOfflineProvider) || financeIsOffline(widget.api);
    final denied = financeSyncFor(widget.api)?.denied == true;
    final valid =
        !offline &&
        !denied &&
        !_stale &&
        !_checking &&
        !_balanceChanged &&
        _error == null &&
        (!refund || canRefund) &&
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
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      actionsOverflowButtonSpacing: 8,
      title: Text('Оплата №${row['payment_id']} · ${formatMoney(amount)}'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          ReceiptLabel(
            bank ? 'Безналичная оплата' : 'Наличные',
            tone: bank ? ReceiptTone.bank : ReceiptTone.cash,
          ),
          if (!bank && row['cashier_name'] != null)
            Text('Кассир · ${row['cashier_name']}'),
          if (!bank && row['account_name'] != null)
            Text('Касса · ${row['account_name']}'),
          if (!bank && row['cash_register'] != null)
            Text('Аппарат · ${row['cash_register']}'),
          if (offline) const Text('Для подтверждения нужна связь с сервером.'),
          if (denied)
            const Text('Изменились права. Откройте оплату заново.')
          else if (_stale)
            const Text(
              'Оплата изменилась. Действие заблокировано. Откройте оплату заново и проверьте историю.',
            )
          else if (_checking)
            const Text('Проверяем оплату…')
          else if (_error != null && !offline) ...[
            Text(_error!),
            TextButton(
              onPressed: _refresh,
              child: const Text('Проверить оплату'),
            ),
          ],
          if (widget.undo && row['status'] == 'posted') ...[
            ReceiptChoice(
              text: 'Ошибка ввода',
              hint:
                  'Убрать ошибочное поступление из кассы без выдачи наличных.',
              selected: _action == 'cancel',
              onTap: () => setState(() => _action = 'cancel'),
            ),
            ReceiptChoice(
              text: 'Без движения денег',
              hint:
                  'Исправить распределение на лицевом счёте. Деньги останутся в кассе, потребуется сверка.',
              selected: _action == 'technical',
              onTap: () => setState(() => _action = 'technical'),
            ),
            if (canRefund)
              ReceiptChoice(
                text: 'Возврат жильцу',
                hint:
                    'Выдать всю сумму из кассы платежа. Укажите получателя и основание.',
                selected: refund,
                onTap: () => setState(() => _action = 'refund'),
              ),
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
          if (_balanceChanged && !_stale && !denied) ...[
            const Text(
              'Остаток кассы изменился. Проверьте сумму перед подтверждением.',
            ),
            TextButton(
              key: const Key('cashier_confirm_new_balance'),
              onPressed: offline || _checking || _error != null
                  ? null
                  : () => setState(() => _balanceChanged = false),
              child: const Text('Остаток проверен'),
            ),
          ],
          if (refund)
            TextFormField(
              key: const Key('cashier_refund_recipient'),
              initialValue: _recipient,
              maxLength: 160,
              decoration: const InputDecoration(
                labelText: 'Получатель',
                hintText: 'Кому выдали деньги?',
                helperText: 'Не менее 2 символов',
                helperMaxLines: 3,
              ),
              onChanged: (value) => setState(() => _recipient = value),
            ),
          TextFormField(
            key: const Key('cashier_reversal_basis'),
            initialValue: _reason,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: 'Основание',
              helperText: mandatory ? 'Не менее 3 символов' : 'По желанию',
              helperMaxLines: 3,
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
              ? () {
                  if (_checking ||
                      _stale ||
                      _balanceChanged ||
                      _error != null ||
                      financeIsOffline(widget.api) ||
                      ref.read(isOfflineProvider) ||
                      financeSyncFor(widget.api)?.denied == true ||
                      ref.read(financeApiProvider) != widget.api) {
                    return;
                  }
                  Navigator.of(context).pop({
                    'finance_action': _action,
                    'expected_operation_id': widget.operationId,
                    'receipt_version': row['version'] as int,
                    if (refund) 'recipient': _recipient.trim(),
                    if (_reason.trim().isNotEmpty) 'reason': _reason.trim(),
                  });
                }
              : null,
          child: const Text('Подтвердить', textAlign: TextAlign.center),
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
      label: const Text('Карточка оплаты'),
    );
  }
}
