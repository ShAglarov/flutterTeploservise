import 'package:flutter/material.dart';

import '../finance_api.dart';
import '../purchases/presentation.dart';
import 'api.dart';

AdvanceJson _fields(Object? value) => value is AdvanceJson ? value : const {};
List<AdvanceJson> _rows(Object? value) =>
    value is List ? value.whereType<AdvanceJson>().toList() : const [];

String _text(Object? value, [String fallback = '']) {
  final s = value?.toString().trim() ?? '';
  return s.isEmpty ? fallback : s;
}

String _date(Object? value) {
  final day = DateTime.tryParse('$value');
  if (day == null) return '—';
  return '${day.day.toString().padLeft(2, '0')}.${day.month.toString().padLeft(2, '0')}.${day.year}';
}

const _statuses = {
  'draft': 'Черновик',
  'submitted': 'На согласовании',
  'returned': 'На доработке',
  'rejected': 'Отказано',
  'approved': 'Согласовано',
  'revoked': 'Отозвано',
  'cancelled': 'Отменено',
  'purchased': 'Подотчёт закрыт',
  'reimbursement': 'К возмещению',
};

/// Financial figures come from the server ledger. Estimates, holds and
/// pending reports must never be treated as movements.
class AdvanceCaseView {
  AdvanceCaseView(this.purchase, this.contextData)
    : state = _fields(purchase['state']),
      data = _fields(purchase['data']);

  final AdvanceJson purchase;
  final AdvanceJson contextData;
  final AdvanceJson state;
  final AdvanceJson data;
  late final reports = _rows(state['reports']);
  late final order = _fields(state['order']);
  int get id => purchase['id'];
  int get balance => state['balance_cents'] ?? purchase['advance_cents'] ?? 0;
  int get issued => state['issued_cents'] ?? 0;
  int get reserved => state['reserved_cents'] ?? 0;
  int get estimate => data['total_cents'] ?? 0;
  String get method => _text(state['method'] ?? data['method']);
  String get title =>
      _text(data['purpose'], _text(data['title'], 'Заявка на закупку'));
  String get number => _text(state['number'], '$id');
  String get status => _statuses[purchase['status']] ?? 'Заявка';
  int get limit => purchase['limit_cents'] ?? 0;
  String get buyer {
    final name = _text(data['buyer_name']);
    if (name.isNotEmpty) return name;
    final person = _rows(
      contextData['people'],
    ).where((v) => v['id'] == purchase['buyer_id']).firstOrNull;
    return _text(person?['name']);
  }

  String get location => [
    _text(
      data['object_name'],
      _text(data['address'], _text(data['department'])),
    ),
    if (purchase['incident_id'] != null)
      'Инцидент № ${purchase['incident_id']}',
  ].where((s) => s.isNotEmpty).join(' · ');
  bool get own =>
      purchase['buyer_id'] == contextData['user_id'] ||
      purchase['author_id'] == contextData['user_id'];
  bool get closed =>
      state['money_closed'] == true ||
      const {
        'purchased',
        'rejected',
        'revoked',
        'cancelled',
      }.contains(purchase['status']);
  bool get signing =>
      purchase['status'] == 'approved' &&
      (order['status'] == 'pending' || state['waiting_batch'] == true);
  bool get issue =>
      purchase['status'] == 'approved' &&
      state['ready'] == true &&
      reserved > 0 &&
      state['final_report'] != true;
  bool get checking => reports.any(
    (r) => const {'submitted', 'received', 'disputed'}.contains(r['status']),
  );
  bool get approving => reports.any((r) => r['status'] == 'checked');
  bool get reportReturned => reports.any((r) => r['status'] == 'returned');
  bool get approval =>
      purchase['status'] == 'submitted' || signing || approving;
  bool get overdue {
    if (closed) return false;
    final today = DateTime.tryParse('${contextData['today']}');
    bool late(dynamic v) =>
        today != null && DateTime.tryParse('$v')?.isBefore(today) == true;
    return (issue && late(state['issue_due'])) ||
        (balance > 0 && late(state['return_due'])) ||
        (state['final_report'] != true &&
            (issued > 0 || method == 'personal') &&
            !reports.any(
              (r) => r['final'] == true && r['status'] != 'returned',
            ) &&
            late(state['report_due'])) ||
        reports.any(
          (r) => switch (r['status']) {
            'submitted' || 'received' || 'disputed' => late(r['check_due']),
            'checked' => late(r['approval_due']),
            'approved' => balance < 0 && late(r['settlement_due']),
            _ => false,
          },
        );
  }

  String get nextSection {
    if (checking || approving || reportReturned) return 'expense';
    if (state['awaiting_confirmation'] == true || signing) return 'purchases';
    if (closed) {
      final materials = _fields(_fields(purchase['panels'])['activity']);
      return materials['open'] == true ? 'activity' : 'forms';
    }
    if (issue ||
        balance < 0 ||
        (balance > 0 && state['final_report'] == true)) {
      final rights = contextData['rights'] as List? ?? const [];
      return method == 'bank' ||
              method == 'personal' &&
                  rights.contains('advance.bank') &&
                  !rights.contains('advance.cash')
          ? 'bank'
          : 'cash';
    }
    if (issued > 0 ||
        method == 'personal' && purchase['status'] == 'approved') {
      return 'expense';
    }
    return 'purchases';
  }

  String get step {
    if (closed) {
      return nextSection == 'activity'
          ? 'Деньги закрыты. Ответственному нужно оформить материалы.'
          : status;
    }
    if (purchase['status'] == 'draft') {
      return 'Автору нужно заполнить и направить заявку.';
    }
    if (purchase['status'] == 'returned') {
      return 'Автору нужно исправить заявку по замечаниям.';
    }
    if (purchase['status'] == 'submitted') {
      return 'Руководитель проверяет смету и бюджет.';
    }
    if (state['awaiting_confirmation'] == true) {
      return 'Получателю нужно подтвердить изменённую смету.';
    }
    if (state['waiting_batch'] == true) {
      return 'Руководителю нужно включить заявку в сводный приказ.';
    }
    if (signing) {
      return order['kind'] == 'statement'
          ? 'Нужны заявление получателя и разрешение руководителя.'
          : 'Ожидается подпись руководителя на приказе. Выдача пока закрыта.';
    }
    if (reportReturned) return 'Получателю нужно исправить авансовый отчёт.';
    if (checking) {
      return 'Бухгалтер проверяет отчёт и подтверждающие документы.';
    }
    if (approving) return 'Руководителю нужно утвердить авансовый отчёт.';
    if (state['bank_pending'] == true ||
        state['pending_reconciliation'] == true) {
      return 'Бухгалтеру нужно сверить платёж с банковской выпиской.';
    }
    if (balance < 0) {
      return 'Организации нужно возместить ${formatMoney(-balance)}.';
    }
    if (state['final_report'] == true && balance > 0) {
      return 'Получателю осталось вернуть ${formatMoney(balance)}.';
    }
    if (state['final_report'] == true) {
      return 'Бухгалтеру нужно завершить сверку документов и платежей.';
    }
    if (issue) {
      return method == 'bank'
          ? 'Зарезервировано ${formatMoney(reserved)}. Перевод оформит бухгалтер.'
          : 'Зарезервировано ${formatMoney(reserved)}. Следующую выдачу оформит кассир.';
    }
    if (issued > 0 || method == 'personal') {
      return 'Получателю нужно представить авансовый отчёт.';
    }
    return 'Уточните основание и сроки выдачи у руководителя.';
  }

  bool matches(String query) =>
      query.isEmpty ||
      [
        id,
        number,
        title,
        buyer,
        status,
        location,
        order['number'],
        ..._rows(data['items']).map((item) => item['name']),
      ].whereType<Object>().join(' ').toLowerCase().contains(query);
}

Map<String, String> advanceQueues(AdvanceScope scope) {
  final settlement =
      scope.can('advance.account') ||
      scope.can('advance.cash') ||
      scope.can('advance.bank');
  return {
    'all': 'Все',
    if (scope.can('advance.create') || scope.can('advance.buy'))
      'mine': 'Мои заявки',
    if (scope.can('advance.approve')) 'approval': 'На согласовании',
    if (scope.can('advance.cash') || scope.can('advance.bank'))
      'issue': 'К выдаче',
    if (scope.can('advance.account')) 'check': 'Проверить',
    if (settlement)
      'return': scope.can('advance.cash') ? 'Принять остаток' : 'Возврат',
    if (settlement) 'reimburse': 'Возмещение',
    'overdue': 'Просрочено',
  };
}

class AdvanceQueue extends StatefulWidget {
  const AdvanceQueue({
    super.key,
    required this.scope,
    required this.purchases,
    required this.header,
    this.create,
    this.initial,
  });
  final AdvanceScope scope;
  final List<AdvanceJson> purchases;
  final Widget header;
  final Widget? create;
  final String? initial;

  @override
  State<AdvanceQueue> createState() => _AdvanceQueueState();
}

class _AdvanceQueueState extends State<AdvanceQueue> {
  late String _filter = widget.initial ?? 'all';
  final _search = TextEditingController();
  late final _entries = <AdvanceCaseView>[];
  static const _approval = {
    'requests': 'Заявки',
    'orders': 'Приказы',
    'reports': 'Авансовые отчёты',
  };
  String? _tab;

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(AdvanceQueue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scope != oldWidget.scope ||
        widget.purchases != oldWidget.purchases) {
      _update();
    }
  }

  void _update() {
    _entries
      ..clear()
      ..addAll(
        widget.purchases.map(
          (p) => AdvanceCaseView(p, widget.scope.contextData),
        ),
      );
    if (!advanceQueues(widget.scope).containsKey(_filter)) {
      _filter = 'all';
      _tab = null;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _include(AdvanceCaseView item, String filter) {
    final routed =
        item.method == 'personal' && widget.scope.can('advance.bank') ||
        widget.scope.can('advance.account') ||
        widget.scope.can(
          item.method == 'bank' ? 'advance.bank' : 'advance.cash',
        );
    return switch (filter) {
      'mine' => item.own,
      'approval' => item.approval,
      'requests' => item.purchase['status'] == 'submitted',
      'orders' => item.signing,
      'reports' => item.approving,
      'issue' => item.issue && routed,
      'return' => item.balance > 0 && routed,
      'reimburse' => item.balance < 0 && routed,
      'check' => item.checking,
      'overdue' => item.overdue,
      _ => true,
    };
  }

  Widget _filters(
    Map<String, String> labels,
    String? selected, {
    bool tabs = false,
  }) {
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final e in labels.entries)
          ChoiceChip(
            label: Text(
              '${e.value} · ${_entries.where((r) => _include(r, e.key)).length}',
            ),
            selected: selected == e.key,
            showCheckmark: false,
            onSelected: (active) => setState(() {
              if (tabs) {
                _tab = active ? e.key : null;
              } else {
                _filter = active ? e.key : 'all';
                _tab = null;
              }
            }),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final list = _entries
        .where((e) => _include(e, _tab ?? _filter) && e.matches(query))
        .toList();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: list.isEmpty ? 2 : list.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (widget.create != null &&
                  (_filter == 'all' || _filter == 'mine'))
                widget.create!,
              widget.header,
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Номер, цель, дом, сотрудник',
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Очистить поиск',
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(_search.clear),
                        ),
                  border: const OutlineInputBorder(),
                ),
              ),
              _filters(advanceQueues(widget.scope), _filter),
              if (_filter == 'approval') _filters(_approval, _tab, tabs: true),
              const SizedBox(height: 1),
            ],
          );
        }
        if (list.isEmpty) {
          return PurchaseEmpty(
            _entries.isEmpty ? 'Заявок пока нет' : 'Заявки не найдены',
            _entries.isEmpty
                ? 'Здесь появятся доступные вам закупки.'
                : 'Попробуйте другие условия поиска.',
            action: _entries.isEmpty
                ? null
                : TextButton(
                    onPressed: () => setState(() {
                      _filter = 'all';
                      _tab = null;
                      _search.clear();
                    }),
                    child: const Text('Сбросить фильтры'),
                  ),
          );
        }
        final row = list[index - 1];
        return Card(
          clipBehavior: Clip.antiAlias,
          margin: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            onTap: () => widget.scope.open(row.id),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: AdvanceCaseSummary(view: row, compact: true),
            ),
          ),
        );
      },
    );
  }
}

class AdvanceCaseSummary extends StatelessWidget {
  const AdvanceCaseSummary({
    super.key,
    required this.view,
    this.compact = false,
  });
  final AdvanceCaseView view;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = view.state;
    final lines = <String>[
      if (view.buyer.isNotEmpty) view.buyer,
      if (view.location.isNotEmpty) view.location,
      if (!compact)
        switch (view.method) {
          'cash' => 'Наличные',
          'bank' => 'Банковский перевод',
          'personal' => 'Личные средства',
          _ => '',
        },
    ];
    final amounts = {
      if (view.estimate > 0) 'Смета': view.estimate,
      if (view.limit > 0 && (!compact || view.limit != view.estimate))
        'Согласовано': view.limit,
      if (view.issued > 0) 'Выдано': view.issued,
      if (state['accepted_cents'] != null)
        'Принято': state['accepted_cents'] as int,
      if ((state['returned_cents'] ?? 0) > 0)
        'Возвращено': state['returned_cents'] as int,
      if ((state['reimbursed_cents'] ?? 0) > 0)
        'Возмещено': state['reimbursed_cents'] as int,
      if (view.balance > 0) 'Под отчётом': view.balance,
      if (view.balance < 0) 'Долг организации': -view.balance,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        PurchaseHeading(
          '№ ${view.number} · ${view.status}',
          trailing: compact ? const Icon(Icons.chevron_right) : null,
        ),
        Text(
          view.title,
          maxLines: compact ? 2 : null,
          overflow: compact ? TextOverflow.ellipsis : null,
          style: theme.textTheme.titleMedium,
        ),
        if (lines.any((s) => s.isNotEmpty))
          Text(lines.where((s) => s.isNotEmpty).join(' · ')),
        if (amounts.isNotEmpty)
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              for (final e in amounts.entries)
                Text(
                  '${e.key} ${formatMoney(e.value)}',
                  style: theme.textTheme.labelLarge,
                ),
            ],
          ),
        PurchaseNote(
          view.overdue ? 'Просрочено. ${view.step}' : view.step,
          warning: view.overdue,
        ),
        if (!compact)
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final e in {
                'Выдать до': state['issue_due'],
                'Использовать до': view.purchase['deadline'],
                'Отчёт до': state['report_due'],
                'Вернуть до': state['return_due'],
              }.entries)
                if (e.value != null)
                  Text(
                    '${e.key} ${_date(e.value)}',
                    style: theme.textTheme.bodySmall,
                  ),
            ],
          ),
      ],
    );
  }
}

class AdvanceArchive extends StatefulWidget {
  const AdvanceArchive({super.key, required this.scope});
  final AdvanceScope scope;

  @override
  State<AdvanceArchive> createState() => _AdvanceArchiveState();
}

class _AdvanceArchiveState extends State<AdvanceArchive> {
  AdvanceScope get scope => widget.scope;
  late Future<dynamic> _data = _load();
  bool _busy = false;

  Future<dynamic> _load() => scope.api.get(
    scope.purchase == null
        ? '/transition'
        : "/history/${scope.purchase!['id']}",
  );

  @override
  void didUpdateWidget(AdvanceArchive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (scope != oldWidget.scope) _data = _load();
  }

  Future<void> _review(AdvanceJson row) async {
    if (_busy || !scope.can('advance.account')) return;
    final key = GlobalKey<FormState>();
    String text = '';
    final reason = await showDialog<String>(
      useRootNavigator: false,
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Проверка прежней закупки'),
        content: Form(
          key: key,
          child: TextFormField(
            maxLines: 4,
            maxLength: 400,
            decoration: const InputDecoration(labelText: 'Результат сверки'),
            onChanged: (value) => text = value.trim(),
            validator: (_) => text.isEmpty ? 'Укажите основание отметки' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) Navigator.pop(context, text);
            },
            child: const Text('Проверено бухгалтером'),
          ),
        ],
      ),
    );
    if (!mounted || reason == null) return;
    setState(() => _busy = true);
    try {
      await scope.command('transition.review', {
        'legacy_id': row['id'],
        'legacy_version': row['version'],
        'reason': reason,
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_message(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _message(Object? error) => error is AdvanceException
      ? error.message
      : 'Не удалось получить подтверждение. Обновите раздел.';

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _data,
    builder: (context, response) {
      if (response.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      if (response.hasError || response.data is! AdvanceJson) {
        return PurchaseEmpty(
          'Данные недоступны',
          _message(response.error),
          action: TextButton(
            onPressed: () => setState(() => _data = _load()),
            child: const Text('Повторить'),
          ),
        );
      }
      final data = response.data as AdvanceJson;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: scope.purchase == null ? _transition(data) : _events(data),
      );
    },
  );

  List<Widget> _transition(AdvanceJson data) => [
    const PurchaseNote(
      'Ведомость прежних закупок. Отметка о проверке сохраняет исходные документы и суммы без изменений.',
    ),
    Text(
      'Под отчётом ${formatMoney(data['total_cents'] ?? 0)}',
      style: Theme.of(context).textTheme.titleMedium,
    ),
    for (final row in _rows(data['purchases']))
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              PurchaseHeading(
                '№ ${row['id']} · ${_text(row['title'], 'Закупка')}',
              ),
              Text(
                [
                  _text(row['buyer_name']),
                  _statuses[row['status']],
                  formatMoney(row['advance_cents'] ?? 0),
                ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
              ),
              if (row['reviewed'] == true)
                Text('Проверено бухгалтером. ${_text(row['review_reason'])}')
              else if (scope.can('advance.account'))
                OutlinedButton(
                  onPressed: _busy ? null : () => _review(row),
                  child: const Text('Результат проверки'),
                ),
            ],
          ),
        ),
      ),
    if (_rows(data['purchases']).isEmpty) const Text('Незакрытых закупок нет.'),
  ];

  List<Widget> _events(AdvanceJson data) => [
    for (final e in _rows(data['events']))
      Card(
        child: ExpansionTile(
          title: Text('Версия ${e['version']} · ${_date(e['occurred_on'])}'),
          subtitle: Text(
            '${_text(e['actor_name'], 'Сотрудник')} · ${_eventTitle(e['action'])}',
          ),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          childrenPadding: const EdgeInsets.all(14),
          children: [
            if (e['purchase'] is AdvanceJson) ...[
              AdvanceCaseSummary(
                view: AdvanceCaseView(e['purchase'], {
                  ...scope.contextData,
                  'today': e['occurred_on'],
                }),
              ),
              if (_text(_fields(e['purchase']['state'])['reason']).isNotEmpty)
                Text(_text(_fields(e['purchase']['state'])['reason'])),
              for (final item in _rows(_fields(e['purchase']['data'])['items']))
                Text(
                  "${item['name']} · ${item['qty']} ${item['unit']} · ${formatMoney(item['amount_cents'] ?? 0)}",
                ),
              if (_text(
                _fields(e['purchase']['decision'])['reason'],
              ).isNotEmpty)
                Text(_text(_fields(e['purchase']['decision'])['reason'])),
            ],
          ],
        ),
      ),
    if (_rows(data['events']).isEmpty)
      const Text('Пока нет доступных событий.'),
  ];

  String _eventTitle(Object? action) => switch (action) {
    'purchases.create' => 'Заявка создана',
    'purchases.edit' || 'purchases.correct' => 'Смета изменена',
    'purchases.submit' => 'Передано на согласование',
    'purchases.approve' => 'Согласование',
    'purchases.confirm' => 'Изменения подтверждены',
    'purchases.return' || 'expense.return' => 'Возврат на доработку',
    'purchases.sign' => 'Подпись зафиксирована',
    'purchases.batch' => 'Сводный приказ',
    'purchases.reject' => 'Отказ',
    'purchases.revoke' => 'Отзыв',
    'cash.prepare' => 'Ордер подготовлен',
    'cash.execute' => 'Ордер исполнен',
    'expense.submit' => 'Представлен отчёт',
    'expense.review' => 'Проверка отчёта',
    'expense.approve' => 'Отчёт утверждён',
    'expense.refund' => 'Возврат товара',
    _ => switch (_text(action).split('.').first) {
      'bank' => 'Банковская операция',
      'activity' => 'Движение материалов',
      'records' => 'Акт или письмо',
      'cash' => 'Кассовый документ',
      'forms' => 'Печатная форма',
      'expense' => 'Авансовый отчёт',
      _ => 'Изменение заявки',
    },
  };
}
