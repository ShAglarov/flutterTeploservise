import 'package:flutter/material.dart';

import '../finance_api.dart' show formatMoney, parseMoney;
import 'api.dart';
import 'form_status.dart';
import 'forms.dart' show openAdvanceForms;

part 'bank_editor.dart';

typedef _Map = Map<String, dynamic>;
List<_Map> _list(Object? data) =>
    data is List ? data.whereType<_Map>().toList() : [];
_Map _map(Object? data) => data is _Map ? data : const {};
String _date(Object? value) {
  final fields = value.toString().split('-');
  return fields.length == 3 ? fields.reversed.join('.') : '—';
}

String _error(Object e) => e is AdvanceException
    ? e.message
    : 'Не удалось получить подтверждение. Обновите заявку и проверьте историю.';

const _statuses = {
  'pending': 'Ожидает исполнения',
  'partial': 'Исполнено частично',
  'review': 'Нужна проверка',
  'rejected': 'Неисполненная часть отклонена',
  'executed': 'Исполнено',
  'returned': 'Возвращено банком',
};
const _kinds = {
  'issue': 'Выдача',
  'reimburse': 'Возмещение',
  'return': 'Возврат',
};

class BankSection extends StatelessWidget {
  const BankSection({super.key, required this.scope});
  final AdvanceScope scope;

  @override
  Widget build(BuildContext context) {
    final p = scope.purchase;
    final operator = scope.can('advance.bank');
    if (!operator &&
        !(scope.can('advance.account') || scope.can('advance.read'))) {
      return const SizedBox.shrink();
    }
    if (p == null) {
      return operator
          ? _Queue(scope)
          : const Text('Выберите заявку, чтобы открыть историю перечислений.');
    }
    final state = scope.state;
    final orders = _list(state['bank_orders']);
    final panel = _map(_map(p['panels'])['bank']);
    final accounts = _list(panel['accounts']);
    final isSelf = [
      p['buyer_id'],
      p['author_id'],
    ].contains(scope.contextData['user_id']);
    final canAct = operator && !isSelf && accounts.isNotEmpty;
    final reimbursement = p['status'] == 'reimbursement';
    final ready =
        p['status'] == 'approved' &&
        state['method'] == 'bank' &&
        state['ready'] == true &&
        state['final_report'] != true;
    final canPrepare =
        canAct &&
        (reimbursement ||
            ready && accounts.any((a) => a['id'] == p['account_id']));
    final available =
        (reimbursement
            ? -(state['balance_cents'] as int? ?? 0)
            : state['reserved_cents'] as int? ?? 0) -
        orders
            .where((o) => o['kind'] == (reimbursement ? 'reimburse' : 'issue'))
            .fold<int>(0, (n, o) => n + (o['pending_cents'] as int));
    final balance = state['balance_cents'] as int? ?? 0;
    final pending = state['bank_pending_cents'] as int? ?? 0;
    final due = state['issue_due']?.toString();
    final expired =
        !reimbursement &&
        due != null &&
        due.compareTo(scope.contextData['today'] ?? '') < 0;
    final unverified = state['bank_unverified'] as int? ?? 0;
    final employee = panel['buyer_name'] ?? _map(p['data'])['buyer_name'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        _Box(
          children: [
            Text(
              'Банковские переводы',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (employee != null) Text(employee),
            if (pending > 0)
              Text('Ожидает исполнения · ${formatMoney(pending)}'),
            if (unverified > 0)
              _Hint(
                'Подтверждено документом, нужна выписка · $unverified',
                alert: true,
              ),
            if (!operator)
              const Text('Доступна история переводов и сопоставлений.')
            else if (isSelf)
              const _Hint('Вашу заявку проверяет другой сотрудник банка.')
            else if (!canAct)
              const _Hint(
                'Попросите руководителя назначить вам расчётный счёт.',
              )
            else if (expired && ready)
              const _Hint(
                'Срок выдачи истёк. Запросите новое решение.',
                alert: true,
              )
            else if (canPrepare && available > 0) ...[
              Text(
                '${reimbursement ? "К возмещению" : "Можно подготовить"} · ${formatMoney(available)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const _Hint(
                'Поручение исполняют в банке. В Pulse сумма изменится после проверки списания.',
              ),
              _Action(
                reimbursement
                    ? 'Подготовить возмещение'
                    : 'Подготовить поручение',
                Icons.post_add_outlined,
                () => _edit(context, scope, 'prepare', amount: available),
                primary: true,
              ),
            ] else if (orders.isEmpty && !ready && !reimbursement)
              _Hint(
                state['method'] == 'bank'
                    ? 'Сначала получите подписанное основание и подтверждение мастера.'
                    : 'Здесь можно вернуть остаток на счёт или возместить утверждённый перерасход.',
              ),
            if (canAct && (balance > 0 || orders.isNotEmpty)) ...[
              if (balance > 0)
                _Action(
                  'Принять остаток от сотрудника',
                  Icons.savings_outlined,
                  () => _edit(context, scope, 'return', amount: balance),
                ),
              _Action(
                'Добавить строку выписки',
                Icons.playlist_add_outlined,
                () => _edit(context, scope, 'statement'),
              ),
            ],
          ],
        ),
        for (final order in orders.reversed)
          _Order(
            scope,
            order,
            canAct && accounts.any((a) => a['id'] == order['account_id']),
          ),
      ],
    );
  }
}

class _Order extends StatelessWidget {
  const _Order(this.scope, this.order, this.operator);
  final AdvanceScope scope;
  final _Map order;
  final bool operator;
  @override
  Widget build(BuildContext context) {
    final amount = order['amount_cents'] as int;
    final remaining = order['pending_cents'] as int;
    final doc = _map(order['document']);
    final pending = remaining > 0 && operator;
    final review = order['status'] == 'review';
    final incoming = order['kind'] == 'return';
    final mask = _map(order['profile'])['mask'];
    final different = doc['actor_id'] != scope.contextData['user_id'];
    void edit(String action) =>
        _edit(context, scope, action, order: order, amount: remaining);
    return _Box(
      children: [
        Text(
          '${_kinds[order['kind']]} № ${order['number']} · ${_date(order['date'])}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          formatMoney(amount),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        _Hint(_statuses[order['status']] ?? 'Проверьте статус', alert: review),
        if (remaining > 0 && remaining < amount)
          Text('Осталось · ${formatMoney(remaining)}'),
        if (mask != null) Text('Счёт получателя $mask'),
        SelectableText(order['purpose']),
        if (order['reason'] != null) Text(order['reason']),
        if (review)
          Text(
            order['review_reason'] ??
                'Проверьте получателя, реквизиты и сумму.',
          ),
        if (doc.isNotEmpty) ...[
          Text(
            'Подтверждение № ${doc['reference']} · ${formatMoney(doc['amount_cents'])}',
          ),
          _Hint(
            different
                ? 'Скачайте документ и самостоятельно проверьте исполнение в банке.'
                : 'Передайте документ другому сотруднику для независимой проверки.',
          ),
          _Action(
            'Скачать подтверждение',
            Icons.file_download_outlined,
            () async {
              try {
                await scope.api.save(
                  '/files/${doc['file_id']}',
                  'Подтверждение.${doc['extension'] ?? 'pdf'}',
                );
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(_error(e))));
                }
              }
            },
          ),
        ],
        if (pending && !review) ...[
          _Action(
            'Сверить со списанием',
            Icons.receipt_long_outlined,
            () => edit('execute'),
            primary: true,
          ),
          if (doc.isEmpty)
            _Action(
              'Приложить подтверждение банка',
              Icons.attach_file,
              () => edit('document'),
            )
          else if (different)
            _Action(
              'Подтвердить по документу',
              Icons.fact_check_outlined,
              () => _edit(
                context,
                scope,
                'confirm',
                order: order,
                amount: doc['amount_cents'],
              ),
            ),
        ],
        if (pending && review)
          _Action(
            'Проверить заново',
            Icons.manage_search,
            () => edit('recheck'),
          ),
        if (pending)
          _Action(
            'Отметить отказ банка',
            Icons.block_outlined,
            () => edit('reject'),
          ),
        if (!incoming)
          _Action(
            'Документы и печать',
            Icons.print_outlined,
            () => openAdvanceForms(
              context,
              scope,
              kind: 'payment',
              ref: order['id'].toString(),
            ),
          ),
        for (final item in _list(order['executions'])) ...[
          const Divider(),
          Text(
            '${_date(item['date'])} · ${formatMoney(item['amount_cents'])}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text('Банк № ${item['reference']} · журнал № ${item['entry_id']}'),
          if (item['verified'] == true)
            Text('По выписке · строка № ${item['candidate_id']}')
          else if (operator)
            _Action(
              'Сверить подтверждение',
              Icons.compare_arrows_rounded,
              () => _edit(
                context,
                scope,
                'verify',
                order: order,
                fact: item,
                amount: item['amount_cents'],
              ),
            ),
          if ((item['fee_cents'] ?? 0) > 0)
            Text(
              'Комиссия · ${formatMoney(item['fee_cents'])} · журнал № ${item['fee_entry_id']}',
            ),
          if (item['returned_cents'] != null)
            Text('Банк вернул ${formatMoney(item['returned_cents'])}'),
          if (operator &&
              !incoming &&
              (item['returned_cents'] ?? 0) < item['amount_cents'])
            _Action(
              'Банк вернул перевод',
              Icons.undo_rounded,
              () => _edit(
                context,
                scope,
                'return',
                order: order,
                fact: item,
                amount: item['amount_cents'] - (item['returned_cents'] ?? 0),
              ),
            ),
        ],
        if (order['original_entry_id'] != null)
          Text('Исходное движение № ${order['original_entry_id']}'),
        if (_list(order['history']).isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('История проверки'),
            children: [
              for (final event in _list(order['history']).reversed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    const {
                          'prepared': 'Подготовлено',
                          'review': 'На проверке',
                          'rechecked': 'Проверено повторно',
                          'document': 'Документ приложен',
                          'rejected': 'Отклонено',
                          'executed': 'Исполнено',
                          'verified': 'Сверено',
                          'returned': 'Возврат',
                        }[event['action']] ??
                        'Изменение',
                  ),
                  subtitle: Text(
                    [
                      '${_date(event['date'])} · сотрудник № ${event['actor_id']}',
                      if (event['reason'] != null) event['reason'],
                    ].join('\n'),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _Queue extends StatefulWidget {
  const _Queue(this.scope);
  final AdvanceScope scope;
  @override
  State<_Queue> createState() => _QueueState();
}

class _QueueState extends State<_Queue> {
  late Future<dynamic> rows = widget.scope.api.get('/bank/queue');
  @override
  void didUpdateWidget(_Queue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scope.api != widget.scope.api ||
        oldWidget.scope.contextData != widget.scope.contextData) {
      rows = widget.scope.api.get('/bank/queue');
    }
  }

  @override
  Widget build(BuildContext context) => _Box(
    children: [
      Text(
        'Поручения и выписка',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const Text(
        'Откройте заявку, чтобы подготовить перевод или разобрать расхождение.',
      ),
      FutureBuilder<dynamic>(
        future: rows,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError) {
            return _Hint(_error(snapshot.error!), alert: true);
          }
          final items = _list(_map(snapshot.data)['rows']);
          if (items.isEmpty) {
            return const _Hint(
              'На назначенных счетах нет поручений к исполнению.',
            );
          }
          return Column(
            children: [
              for (final item in items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    item['review'] == true
                        ? Icons.error_outline
                        : Icons.account_balance_outlined,
                  ),
                  title: Text(
                    '№ ${item['number'] ?? item['id']} · ${item['buyer_name']}',
                  ),
                  subtitle: Text(
                    item['review'] == true
                        ? 'Разобрать расхождение'
                        : item['unverified'] == true
                        ? 'Нужна выписка'
                        : item['pending_cents'] > 0
                        ? 'Ожидает ${formatMoney(item['pending_cents'])}'
                        : item['status'] == 'reimbursement'
                        ? 'К возмещению'
                        : 'К выдаче или возврату',
                  ),
                  onTap: () async {
                    try {
                      await widget.scope.open(item['id']);
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(_error(e))));
                      }
                    }
                    if (mounted) {
                      setState(
                        () => rows = widget.scope.api.get('/bank/queue'),
                      );
                    }
                  },
                ),
            ],
          );
        },
      ),
      _Action(
        'Обновить список',
        Icons.refresh,
        () => setState(() => rows = widget.scope.api.get('/bank/queue')),
      ),
    ],
  );
}

class _Box extends StatelessWidget {
  const _Box({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    elevation: 0,
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: children,
      ),
    ),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.message, {this.alert = false});
  final String message;
  final bool alert;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(
        alert ? Icons.warning_amber_outlined : Icons.info_outline,
        size: 20,
        color: alert
            ? Theme.of(context).colorScheme.error
            : Theme.of(context).colorScheme.primary,
      ),
      const SizedBox(width: 8),
      Expanded(child: Text(message)),
    ],
  );
}

class _Action extends StatelessWidget {
  const _Action(this.label, this.icon, this.onPressed, {this.primary = false});
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;
  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(label)),
        ],
      ),
    );
    return primary
        ? FilledButton(onPressed: onPressed, child: body)
        : OutlinedButton(onPressed: onPressed, child: body);
  }
}
