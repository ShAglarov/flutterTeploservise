import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/finance_api.dart';
import '../../finance/finance_sync.dart';
import '../../finance/receipts/receipt_ui.dart';
import '../../models/permission_key.dart';
import '../../providers/connectivity_provider.dart';
import '../../services/permission_service.dart';
import '../../services/qr_payments_service.dart';
import '../../services/tenant_service.dart';
import '../../utils/money_format.dart' show formatDateRu;

const _choices = {
  'partial': 'Частичный зачёт',
  'advance': 'Зачислить аванс',
  'refund': 'Передать на возврат',
  'clarify': 'Передать на уточнение',
};
const _directions = {
  'uk': 'Управление домами',
  'rso': 'Ресурсоснабжение',
  'common': 'Общие',
};

class QrDecisionScreen extends ConsumerStatefulWidget {
  const QrDecisionScreen({super.key, required this.api, required this.row});
  final QrPaymentsService api;
  final QrBankTransfer row;

  @override
  ConsumerState<QrDecisionScreen> createState() => _QrDecisionScreenState();
}

class _QrDecisionScreenState extends ConsumerState<QrDecisionScreen>
    with FinanceLiveState<QrDecisionScreen> {
  final _reason = TextEditingController();
  QrResolution? _data;
  String? _action, _direction, _warning;
  bool _sending = false, _again = false, _checked = false;
  Object? _optionsRequest;
  bool get _loading => _optionsRequest != null;
  bool _uncertain = false;
  String? _result;
  int? _payment;

  bool get _allocate => _action == 'partial' || _action == 'advance';
  bool get _valid =>
      mounted &&
      ref.read(qrPaymentsProvider) == widget.api &&
      widget.api.canReview &&
      ref.read(currentOrganizationFunctionProvider).hasUk &&
      ref
          .read(permissionStateProvider)
          .hasPermission(PermissionKey.financeReconcile) &&
      !ref.read(isOfflineProvider);
  bool get _ready =>
      _valid &&
      !_uncertain &&
      !_loading &&
      !_sending &&
      _warning == null &&
      _checked &&
      _action != null &&
      (!_allocate || _direction != null) &&
      _reason.text.trim().length >= 8 &&
      _reason.text.trim().length <= 200;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!_valid || _result != null || _sending || _uncertain) return;
    if (_loading) {
      _again = true;
      return;
    }
    final request = Object();
    setState(() => _optionsRequest = request);
    try {
      final next = await widget.api.options(widget.row);
      if (_optionsRequest != request || !_valid) return;
      setState(() {
        final changed = _data != null && _data!.revision != next.revision;
        if (changed) {
          _checked = false;
          _action = _direction = null;
        }
        _warning = null;
        _data = next;
        if (changed) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Сверка изменилась. Выберите решение заново. Основание сохранено.',
              ),
            ),
          );
        }
      });
    } catch (e) {
      if (_optionsRequest == request && _valid) {
        setState(() {
          _warning = qrFailure(e);
          _checked = false;
        });
      }
    } finally {
      if (mounted && _optionsRequest == request) {
        setState(() => _optionsRequest = null);
        if (_again) {
          _again = false;
          await _refresh();
        }
      }
    }
  }

  Future<void> _submit() async {
    if (!_ready) return;
    setState(() => _sending = true);
    try {
      final payment = await widget.api.resolve(
        _data!,
        _action!,
        _direction,
        _reason.text,
      );
      if (!_valid) {
        if (mounted) setState(() => _uncertain = true);
        return;
      }
      setState(() {
        _payment = payment;
        _result = _choices[_action]!;
      });
    } catch (error) {
      // The bank can commit before a connection is lost. Never re-send this form.
      if (mounted) {
        setState(() {
          _warning = qrFailure(error);
          _uncertain = true;
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _open(String route, int? id) async {
    if (!_valid || _sending) return;
    await Navigator.of(context).pushNamed(route, arguments: id);
    if (_valid) await _refresh();
  }

  String _hint(String code, QrResolution data) => switch (code) {
    'partial' =>
      'После зачёта останется долг ${formatMoney(data.requested - widget.row.amount)}.',
    'advance' =>
      'Счёт уже оплачен. Этот перевод станет авансом на том же лицевом счёте.',
    'refund' =>
      'Зафиксируем решение. Возврат оформляется отдельно в банке. До списания сумма остаётся в резерве.',
    _ => 'Сумма останется «До выяснения» в банке. Долг не изменится.',
  };

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(qrPaymentsProvider);
    final can = ref.watch(permissionStateProvider).hasPermission;
    final offline = ref.watch(isOfflineProvider);
    final allowed =
        session == widget.api &&
        session.canReview &&
        ref.watch(currentOrganizationFunctionProvider).hasUk &&
        can(PermissionKey.financeReconcile);
    if (allowed) {
      final api = ref.watch(financeApiProvider);
      api.startFinanceSync();
      watchFinance(api, () async {
        // _open already reloads the options when the finance card closes.
        if (ModalRoute.isCurrentOf(context) != false) await _refresh();
      });
    }
    ref.listen(isOfflineProvider, (_, nowOffline) {
      if (nowOffline) {
        setState(() {
          // Forget the old GET, but leave a pending decision untouched.
          _optionsRequest = null;
          _again = false;
          _checked = false;
        });
      } else {
        _refresh();
      }
    });
    final data = _data;
    final theme = Theme.of(context).textTheme;
    final row = widget.row;
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Спорный перевод'),
        ),
        actions: [
          if (_result == null && !_uncertain)
            IconButton(
              tooltip: 'Обновить сверку',
              icon: const Icon(Icons.refresh),
              onPressed: !allowed || offline || _loading || _sending
                  ? null
                  : _refresh,
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (!allowed)
                  const ReceiptHint(
                    'Сеанс изменился или нет права сверять переводы.',
                  )
                else if (offline)
                  const ReceiptHint(
                    'Подключитесь к серверу. Решение не ставится в очередь.',
                    icon: Icons.cloud_off,
                  )
                else ...[
                  if (_loading || _sending) const LinearProgressIndicator(),
                  const ReceiptLabel('Банк · QR', tone: ReceiptTone.bank),
                  const SizedBox(height: 10),
                  Text(formatMoney(row.amount), style: theme.headlineMedium),
                  Text(
                    'Поступление от ${formatDateRu(row.bookedOn)} · ${row.reference}',
                  ),
                  if (data != null) ...[
                    SelectableText('Номер банка ${data.bankId}'),
                    const Divider(height: 26),
                    Text(
                      'Лицевой счёт ${data.account}',
                      style: theme.titleMedium,
                    ),
                    Text('Счёт на ${formatMoney(data.requested)}'),
                    if (data.debt != null && _result == null)
                      Text('Текущий долг ${formatMoney(data.debt!)}'),
                  ],
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      TextButton.icon(
                        onPressed: () =>
                            _open('/finance/bank', data?.statement),
                        icon: const Icon(Icons.account_balance_outlined),
                        label: const Text('Выписка'),
                      ),
                      if (data != null && can(PermissionKey.financeRead))
                        TextButton.icon(
                          onPressed: () => _open('/finance/entry', data.entry),
                          icon: const Icon(Icons.menu_book_outlined),
                          label: Text('Движение № ${data.entry}'),
                        ),
                      if (data != null && can(PermissionKey.accountRead))
                        TextButton.icon(
                          onPressed: () =>
                              _open('/finance/document', data.document),
                          icon: const Icon(Icons.receipt_long_outlined),
                          label: Text('Документ № ${data.document}'),
                        ),
                    ],
                  ),
                  if (_warning != null)
                    ReceiptHint(
                      _warning!,
                      tone: ReceiptTone.review,
                      icon: Icons.error_outline,
                    ),
                  if (_uncertain) ...[
                    const ReceiptHint(
                      'Проверьте решение в списке переводов перед дальнейшими действиями.',
                    ),
                    OutlinedButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Вернуться к сверке'),
                    ),
                  ] else if (_result != null) ...[
                    ReceiptHint(
                      'Решение сохранено · $_result',
                      icon: Icons.task_alt,
                    ),
                    Text(_reason.text.trim()),
                    if (_payment != null)
                      TextButton(
                        onPressed: () => _open('/finance/payment', _payment),
                        child: Text('Оплата № $_payment'),
                      ),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('К списку переводов'),
                    ),
                  ] else if (data != null)
                    AbsorbPointer(
                      absorbing: _sending,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const ReceiptHint(
                            'Приход уже в журнале. Повторного зачисления в банк и движения наличных не будет.',
                            icon: Icons.verified_outlined,
                          ),
                          Text(
                            'Что делать с переводом',
                            style: theme.titleMedium,
                          ),
                          for (final code in data.actions)
                            if ((code != 'advance' && code != 'partial') ||
                                can(PermissionKey.financePost))
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: ReceiptChoice(
                                  text: _choices[code]!,
                                  hint: _hint(code, data),
                                  selected: _action == code,
                                  onTap: () => setState(() {
                                    _action = code;
                                    _direction = null;
                                    _checked = false;
                                  }),
                                ),
                              ),
                          if (_allocate) ...[
                            const SizedBox(height: 20),
                            Text(
                              'Направление зачёта',
                              style: theme.titleMedium,
                            ),
                            for (final code in data.directions)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: ReceiptChoice(
                                  text: _directions[code]!,
                                  selected: _direction == code,
                                  onTap: () => setState(() {
                                    _direction = code;
                                    _checked = false;
                                  }),
                                ),
                              ),
                          ],
                          const SizedBox(height: 20),
                          TextField(
                            key: const Key('qr-decision-reason'),
                            enabled: !_sending,
                            controller: _reason,
                            minLines: 2,
                            maxLines: 4,
                            maxLength: 200,
                            onChanged: (_) => setState(() => _checked = false),
                            decoration: const InputDecoration(
                              labelText: 'Основание',
                              helperText:
                                  'Укажите, что проверили. От 8 символов.',
                              helperMaxLines: 3,
                              border: OutlineInputBorder(),
                            ),
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: _checked,
                            onChanged: (v) =>
                                setState(() => _checked = v == true),
                            title: Text(
                              'Сверены получатель, номер банка и сумма ${formatMoney(row.amount)}',
                            ),
                          ),
                          FilledButton(
                            onPressed: _ready ? _submit : null,
                            child: Text(
                              _action == null
                                  ? 'Сохранить решение'
                                  : 'Подтвердить · ${_choices[_action]}',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class QrDecisionCard extends ConsumerWidget {
  const QrDecisionCard(this.item, {super.key});
  final QrDecision item;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final can = ref.watch(permissionStateProvider).hasPermission;
    final nav = Navigator.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(
              '${_choices[item.action]} · ${formatMoney(item.amount)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text('${formatDateRu(item.date.split('T').first)} · ${item.actor}'),
            SelectableText('${item.reference} · Номер банка ${item.bankId}'),
            Text(item.reason),
            if (item.action == 'refund')
              const ReceiptHint(
                'Решение о возврате. Списание проверяйте в выписке.',
              ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton(
                  onPressed: () =>
                      nav.pushNamed('/finance/bank', arguments: item.statement),
                  child: const Text('Выписка'),
                ),
                if (can(PermissionKey.financeRead))
                  TextButton(
                    onPressed: () =>
                        nav.pushNamed('/finance/entry', arguments: item.entry),
                    child: Text('Движение № ${item.entry}'),
                  ),
                if (item.payment != null)
                  TextButton(
                    onPressed: () => nav.pushNamed(
                      '/finance/payment',
                      arguments: item.payment,
                    ),
                    child: Text('Оплата № ${item.payment}'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
