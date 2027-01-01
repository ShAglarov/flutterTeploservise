import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../cash_read_recovery.dart';
import '../finance_api.dart' show formatMoney, parseMoney;
import '../receipts/receipt_ui.dart';
import '../finance_sync.dart';
import 'api.dart';
import 'desk_updates.dart';
import 'form_status.dart';
import 'forms.dart' show openAdvanceForms;

part 'cash_actions.dart';
part 'cash_desk.dart';

typedef _Row = Map<String, dynamic>;
List<_Row> _rows(dynamic value) => (value as List? ?? const []).cast<_Row>();
String _money(dynamic cents) => formatMoney((cents as int?) ?? 0);
String _date(dynamic date) {
  final parsed = DateTime.tryParse('$date');
  if (parsed == null) return '—';
  return '${parsed.day.toString().padLeft(2, '0')}.${parsed.month.toString().padLeft(2, '0')}.${parsed.year}';
}

String _error(Object e) => e is AdvanceException
    ? e.message
    : 'Не удалось получить ответ сервера. Проверьте подключение и обновите данные.';

const _kinds = {
  'issue': 'Выдать аванс',
  'return': 'Принять остаток',
  'reimburse': 'Возместить расходы',
};
const _sources = {
  'bank': 'Снято со счёта',
  'revenue': 'Собственная выручка',
  'agent': 'Агентские средства',
  'returned': 'Возврат подотчёта',
  'unknown': 'Источник не подтверждён',
};

class CashSection extends StatelessWidget {
  const CashSection({super.key, required this.scope});
  final AdvanceScope scope;

  @override
  Widget build(BuildContext context) {
    if (![
      'advance.cash',
      'advance.read',
      'advance.manage',
      'advance.account',
    ].any(scope.can)) {
      return const SizedBox.shrink();
    }
    final p = scope.purchase;
    if (p == null) return _Desk(scope, key: ObjectKey(scope.api));
    final state = scope.state;
    final panel = p['panels']?['cash'] as _Row? ?? {};
    final accounts = _rows(panel['accounts']);
    final orders = _rows(state['cash_orders']);
    final pending = orders.where((o) => o['status'] == 'prepared').firstOrNull;
    final mine =
        p['buyer_id'] == scope.contextData['user_id'] ||
        p['author_id'] == scope.contextData['user_id'];
    final cashier = scope.can('advance.cash') && !mine;
    final isCash = state['method'] == 'cash';
    final selected = accounts
        .where((a) => a['account_id'] == p['account_id'])
        .firstOrNull;
    final issue = panel['issue_cents'] as int? ?? 0;
    final tranche = panel['next_tranche'] as _Row?;
    final buyer =
        p['decision']?['buyer_name'] ??
        p['data']?['buyer_name'] ??
        'Сотрудник № ${p['buyer_id']}';
    final order = state['order'];
    final active = ['approved', 'reimbursement'].contains(p['status']);
    final hasShift = accounts.any((a) => a['shift_status'] == 'mine');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Block(
          children: [
            const ReceiptLabel('Подотчёт · наличные', tone: ReceiptTone.cash),
            Text('$buyer', style: Theme.of(context).textTheme.titleLarge),
            if (order != null)
              Text(
                '${order['kind'] == 'statement' ? 'Заявление' : 'Приказ'} № ${order['number']} · ${_date(order['date'])}',
              ),
            if (isCash && p['limit_cents'] != null) ...[
              _Line('Согласовано', _money(p['limit_cents'])),
              _Line('Выдано', _money(state['issued_cents'])),
              if (cashier) _Line('Можно выбрать по заявке', _money(issue)),
              if (cashier && tranche != null) ...[
                _Line(
                  'Выдача ${tranche['index']} из ${tranche['total']}',
                  _money(tranche['amount_cents']),
                ),
                Text('По строке приказа до ${_date(tranche['issue_due'])}'),
              ] else if (state['issue_due'] != null)
                Text('Выдать до ${_date(state['issue_due'])}'),
            ],
            _Line(
              (state['balance_cents'] ?? 0) < 0
                  ? 'К возмещению'
                  : 'За сотрудником',
              _money(((state['balance_cents'] as int?) ?? 0).abs()),
            ),
            if (state['final_report'] != true &&
                (state['issued_cents'] ?? 0) > 0)
              const Text('Предварительный расчёт до утверждения отчёта.'),
            if (selected != null && cashier) ...[
              const Divider(),
              Text(
                selected['name'],
                style: Theme.of(context).textTheme.titleMedium,
              ),
              _Line(
                'Разрешено с учётом резерва',
                _money(selected['available_cents']),
              ),
            ],
            if (panel['blocked'] != null || mine)
              ReceiptHint(
                panel['blocked'] ?? 'Свою заявку передайте другому кассиру.',
              ),
            if (!active && orders.isEmpty)
              const ReceiptHint('Действия появятся после согласования заявки.'),
          ],
        ),
        if (cashier && active && pending == null)
          _Block(
            children: [
              if (panel['issue_blocked'] != null)
                ReceiptHint(panel['issue_blocked'], tone: ReceiptTone.review),
              if (!hasShift && accounts.isNotEmpty)
                _Button(
                  Icons.point_of_sale,
                  'К кассам и сменам',
                  () => Navigator.pushNamed(
                    context,
                    '/finance/advances',
                    arguments: {'section': 'access'},
                  ),
                ),
              if (accounts.isEmpty)
                const ReceiptHint(
                  'Нет назначенной кассы с начальным остатком. Проверьте назначение у руководителя.',
                ),
              for (final kind in _kinds.keys)
                if ((panel['${kind}_cents'] ?? 0) > 0)
                  _Button(
                    kind == 'return'
                        ? Icons.savings_outlined
                        : Icons.payments_outlined,
                    'Подготовить ${kind == 'return' ? 'ПКО' : 'РКО'} · ${_kinds[kind]}',
                    !hasShift ||
                            (kind == 'issue' &&
                                panel['issue_blocked'] != null) ||
                            (kind != 'return' &&
                                state['cash_missing_scan'] == true)
                        ? null
                        : () => _form(
                            context,
                            scope,
                            'prepare',
                            row: {
                              'kind': kind,
                              if (kind == 'issue' && tranche != null) ...{
                                'fixed': true,
                                'amount_cents': tranche['amount_cents'],
                              } else
                                'amount_cents': panel['${kind}_cents'],
                            },
                            accounts: kind == 'issue'
                                ? [?selected]
                                : accounts
                                      .where((a) => a['shift_status'] == 'mine')
                                      .toList(),
                          ),
                    primary: true,
                  ),
              if (issue > 0 && selected != null)
                _Button(
                  Icons.lock_open_outlined,
                  'Освободить невыданный остаток',
                  () => _form(
                    context,
                    scope,
                    'release',
                    row: {'amount_cents': state['reserved_cents']},
                  ),
                ),
              if (!hasShift &&
                  panel['issue_blocked'] == null &&
                  accounts.isNotEmpty)
                const ReceiptHint('Сначала откройте свою смену.'),
              if (hasShift &&
                  !isCash &&
                  (panel['return_cents'] ?? 0) == 0 &&
                  (panel['reimburse_cents'] ?? 0) == 0)
                const ReceiptHint(
                  'После утверждения отчёта здесь можно принять сдачу или возместить расходы.',
                ),
            ],
          ),
        for (final row in orders.reversed)
          _Order(
            scope,
            row,
            canWork:
                cashier &&
                accounts.any((a) => a['account_id'] == row['account_id']),
          ),
      ],
    );
  }
}

class _Order extends StatelessWidget {
  const _Order(this.scope, this.row, {required this.canWork});
  final AdvanceScope scope;
  final _Row row;
  final bool canWork;

  Future<void> _print(BuildContext context, {bool book = false}) async {
    try {
      await openAdvanceForms(
        context,
        scope,
        kind: book
            ? 'ko4'
            : row['series'] == 'ПКО'
            ? 'pko'
            : 'rko',
        ref: book
            ? "${row['account_id']}:${row['date']}"
            : row['id'].toString(),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_error(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final prepared = row['status'] == 'prepared';
    final executed = row['status'] == 'executed';
    final incoming = row['series'] == 'ПКО';
    final canConfirm =
        canWork &&
        row['cashier_id'] == scope.contextData['user_id'] &&
        row['date'] == scope.contextData['today'] &&
        _rows(scope.purchase?['panels']?['cash']?['accounts']).any(
          (a) =>
              a['account_id'] == row['account_id'] &&
              a['shift_id'] == row['shift_id'],
        );
    return _Block(
      children: [
        ReceiptLabel(
          '${row['series']} № ${row['number']} · ${_date(row['date'])}',
          tone: executed ? ReceiptTone.cash : ReceiptTone.review,
        ),
        _Line(_kinds[row['kind']] ?? 'Ордер', _money(row['amount_cents'])),
        Text('${row['cashier_name']} · Смена № ${row['shift_id']}'),
        if (row['external'] == true)
          Text('Внешний документ · ${row['external_ref']}'),
        if (prepared)
          const ReceiptHint(
            'Бланк подготовлен. Печать не меняет остаток кассы.',
          ),
        if (executed)
          Text(
            'Исполнен · ${row['file_id'] == null ? 'нужна копия' : 'копия приложена'}',
          ),
        if (!prepared && !executed)
          Text('Аннулирован · ${row['cancel_reason']}'),
        if ((prepared || executed) && row['external'] != true)
          _Button(
            Icons.print_outlined,
            incoming ? 'Печать ПКО и квитанции' : 'Печать РКО',
            () => _print(context),
          ),
        if (executed &&
            (canWork ||
                scope.can('advance.read') ||
                scope.can('advance.account')))
          _Button(
            Icons.menu_book_outlined,
            'Книга или выписка за день',
            () => _print(context, book: true),
          ),
        if (prepared && canWork) ...[
          if (!canConfirm)
            const ReceiptHint(
              'Бланк привязан к другой смене или дате. Проверьте факт передачи до аннулирования.',
            ),
          _Button(
            Icons.task_alt_outlined,
            incoming ? 'Подтвердить приём' : 'Подтвердить выдачу',
            canConfirm
                ? () => _form(context, scope, 'execute', row: row)
                : null,
            primary: true,
          ),
          _Button(
            Icons.cancel_outlined,
            'Аннулировать бланк',
            () => _form(context, scope, 'cancel', row: row),
          ),
        ],
        if (executed && row['file_id'] == null && canWork) ...[
          const ReceiptHint(
            'Деньги уже учтены. Прикрепите подписанный экземпляр для сверки.',
            tone: ReceiptTone.review,
          ),
          _Button(
            Icons.attach_file,
            'Приложить скан ордера',
            () => _form(context, scope, 'attach', row: row),
          ),
        ],
      ],
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        spacing: 10,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.title, this.value);
  final String title, value;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    spacing: 10,
    runSpacing: 2,
    children: [
      Text(title),
      Text(value, style: Theme.of(context).textTheme.titleMedium),
    ],
  );
}

class _Button extends StatelessWidget {
  const _Button(this.icon, this.label, this.onTap, {this.primary = false});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 8),
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
    return primary
        ? FilledButton(onPressed: onTap, child: child)
        : OutlinedButton(onPressed: onTap, child: child);
  }
}
