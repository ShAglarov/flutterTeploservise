import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../services/permission_service.dart';
import '../finance_api.dart';

part 'payment_draft.dart';
part 'payment_action.dart';
part 'payment_review.dart';

typedef _Json = Map<String, dynamic>;
typedef _Rows = List<_Json>;
typedef _Submit = void Function(String path, _Json body);

_Rows _rows(dynamic value) => (value as List).cast<_Json>();
String _date(String iso) => iso.split('-').reversed.join('.');
String _amountText(int cents) =>
    '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';
String _money(_Json row, String key) => formatMoney(row[key] as int);
String _timestamp(DateTime date) {
  final time = date.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(time.day)}.${two(time.month)}.${time.year} ${two(time.hour)}:${two(time.minute)}';
}

const _paymentsPath = '/payroll/payments';
const _accountsPath = '/payroll/payment-accounts';

/// С договором открывается подготовка, с номером выплаты — её карточка.
class PayrollPaymentsScreen extends ConsumerWidget {
  const PayrollPaymentsScreen({
    super.key,
    this.userId,
    this.contractId,
    this.paymentId,
    this.entryId,
    this.readOnly = false,
  });

  final int? userId;
  final int? contractId;
  final int? paymentId;
  final bool readOnly;

  /// Номер операции журнала. Общее списание может объединять несколько выдач.
  final int? entryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(financeApiProvider);
    final has = ref.watch(permissionStateProvider).hasPermission;
    final prepare = has('payroll.manage') || has('payroll.pay');
    if (!prepare && !has('payroll.read') && !has('finance.cashier')) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Доступ к выплатам закрыт')),
      );
    }
    return _Desk(
      key: ValueKey((
        api,
        userId,
        contractId,
        paymentId,
        entryId,
        readOnly,
        prepare,
        has('payroll.pay'),
        has('finance.cashier'),
      )),
      api: api,
      scope: this,
      canPrepare: prepare && !readOnly,
      journal: has('finance.read'),
      reconcile: has('finance.reconcile'),
    );
  }
}

class _Desk extends StatefulWidget {
  const _Desk({
    super.key,
    required this.api,
    required this.scope,
    required this.canPrepare,
    required this.journal,
    required this.reconcile,
  });
  final FinanceApi api;
  final PayrollPaymentsScreen scope;
  final bool canPrepare, journal, reconcile;

  @override
  State<_Desk> createState() => _DeskState();
}

class _DeskState extends State<_Desk> {
  late bool _draft =
      widget.canPrepare &&
      widget.scope.contractId != null &&
      widget.scope.paymentId == null &&
      widget.scope.entryId == null;
  bool _leaveDraft = true;
  _Json? _retry;
  _Json? _selected;
  String? _action;
  Set<int> _focus = {};
  int _revision = 0;
  bool _denied = false;

  // При неопределённом результате сохраняем один ключ и ровно то тело,
  // которое видел пользователь. Проверка не повторяет денежную операцию.
  ({String path, _Json body})? _pending;
  String? _unknown;
  bool _notFound = false;
  bool _reported = false;
  String? _error;
  String? _checkedAt;

  void _history([_Rows? changed]) {
    setState(() {
      _leaveDraft = _draft = false;
      _pending = null;
      _unknown = _error = _checkedAt = null;
      _notFound = _reported = false;
      _selected = _retry = null;
      _action = null;
      _focus = {for (final row in changed ?? const <_Json>[]) row['id'] as int};
      _revision++;
    });
  }

  void _compose([_Json? retry]) => setState(() {
    _leaveDraft = false;
    _retry = retry;
    _draft = true;
  });

  void _submit(String path, _Json body) {
    if (_pending != null) return;
    FocusScope.of(context).unfocus();
    _pending = (path: path, body: {'request_key': const Uuid().v4(), ...body});
    _send();
  }

  Future<void> _send({bool check = false, bool report = false}) async {
    if (_pending == null || ((check || report) && _unknown == null)) return;
    final command = _pending!;
    if (report && (!_notFound || command.body['action'] != 'paid')) return;
    setState(() {
      _unknown = _error = null;
      _notFound = false;
    });
    try {
      if (report) {
        final response =
            await widget.api.post('$_paymentsPath/${_selected!['id']}/review', {
                  'request_key': command.body['request_key'],
                  'version': command.body['version'],
                })
                as _Json;
        if (!mounted) return;
        setState(() {
          _checkedAt = _timestamp(DateTime.parse(response['checked_at']));
          _reported = true;
          _unknown = switch (response['state']) {
            'recorded' =>
              'Запись найдена по исходному номеру. Проверьте ведомость.',
            'open' =>
              'Задача передана ответственному бухгалтеру. До завершения сверки выдача заблокирована.',
            'closed' => 'Бухгалтер уже завершил сверку. Проверьте ведомость.',
            _ => throw const FormatException(),
          };
        });
        return;
      }
      final result = check
          ? await widget.api.get(
              _paymentsPath,
              query: {'request_key': command.body['request_key']},
            )
          : await widget.api.post(command.path, command.body);
      if (!mounted) return;
      final rows = result is List ? _rows(result) : [result as _Json];
      if (check &&
          command.body['action'] == 'paid' &&
          rows.isNotEmpty &&
          (rows.length != 1 ||
              rows.single['id'] != _selected!['id'] ||
              rows.single['entry_id'] == null)) {
        throw const FormatException();
      }
      if (check && rows.isEmpty) {
        setState(() {
          _checkedAt = _timestamp(DateTime.now());
          _unknown =
              'Запись пока не найдена. Сверьте документы и исходный номер запроса.';
          _notFound = true;
        });
      } else {
        _history(rows);
      }
    } catch (error) {
      if (!mounted) return;
      final status = error is DioException ? error.response?.statusCode : null;
      setState(() {
        if (status == 401 || status == 403) {
          _denied = true;
          _pending = null;
        } else if (!check &&
            !report &&
            [400, 404, 409, 422, 429].contains(status)) {
          _error = financeError(error);
          _pending = null;
        } else {
          _checkedAt = _timestamp(DateTime.now());
          _unknown = financeError(error);
        }
      });
    }
  }

  Widget _checking() {
    if (_unknown == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return _List(
      children: [
        const Icon(Icons.sync_problem, size: 40),
        Text(
          'Не передавайте деньги повторно',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(_unknown!),
        if (_selected != null) Text('Выплата № ${_selected!['id']}'),
        SelectableText('Код запроса ${_pending!.body['request_key']}'),
        Text('Последняя проверка · $_checkedAt по времени устройства'),
        if (!_reported)
          FilledButton(
            onPressed: () => _send(check: true),
            child: const Text('Проверить результат'),
          ),
        if (_notFound && _pending!.body['action'] == 'paid')
          OutlinedButton(
            onPressed: () => _send(report: true),
            child: const Text('Передать бухгалтеру на сверку'),
          ),
        TextButton(
          onPressed: _history,
          child: const Text('К списку для сверки'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_denied) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Доступ к выплатам закрыт')),
      );
    }
    final history = !_draft && _selected == null;
    final canPop = _pending == null && (history || (_draft && _leaveDraft));
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _pending == null && !canPop) _history();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: canPop,
          leading: !canPop && _pending == null
              ? BackButton(onPressed: _history)
              : null,
          title: Text(
            history
                ? 'Выплаты и ведомости'
                : _draft
                ? 'Подготовка ведомости'
                : 'Выплата № ${_selected!['id']}',
          ),
          actions: [
            if (history)
              IconButton(
                onPressed: _history,
                icon: const Icon(Icons.refresh),
                tooltip: 'Проверить результат',
              ),
          ],
        ),
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: _pending != null,
                child: Column(
                  children: [
                    if (history && _focus.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          _focus.length == 1
                              ? 'Выплата № ${_focus.single} сохранена'
                              : 'Сохранено строк · ${_focus.length}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    if (_error != null)
                      MaterialBanner(
                        content: Text(_error!),
                        actions: [
                          TextButton(
                            onPressed: () => setState(() => _error = null),
                            child: const Text('Исправить'),
                          ),
                          TextButton(
                            onPressed: _history,
                            child: const Text('Обновить'),
                          ),
                        ],
                      ),
                    Expanded(
                      child: history
                          ? _History(
                              key: ValueKey(_revision),
                              desk: widget,
                              focus: _focus,
                              onDraft: _compose,
                              onAction: (row, action) => setState(() {
                                _selected = row;
                                _action = action;
                              }),
                            )
                          : _draft
                          ? _Draft(
                              api: widget.api,
                              contractId:
                                  _retry?['contract_id'] ??
                                  widget.scope.contractId,
                              userId: widget.scope.userId,
                              retry: _retry,
                              submit: _submit,
                            )
                          : _Action(
                              desk: widget,
                              original: _selected!,
                              action: _action!,
                              submit: _submit,
                            ),
                    ),
                  ],
                ),
              ),
              if (_pending != null) _checking(),
            ],
          ),
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          itemCount: children.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) => children[i],
        ),
      ),
    );
  }
}

class _Load<T> extends StatefulWidget {
  const _Load({required this.load, required this.child});
  final Future<T> Function() load;
  final Widget Function(T data) child;

  @override
  State<_Load<T>> createState() => _LoadState<T>();
}

class _LoadState<T> extends State<_Load<T>> {
  late Future<T> _future = widget.load();
  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return _List(
          children: [
            Text(financeError(snapshot.error!)),
            OutlinedButton(
              onPressed: () => setState(() => _future = widget.load()),
              child: const Text('Повторить'),
            ),
          ],
        );
      }
      return widget.child(snapshot.requireData);
    },
  );
}

String _status(_Json row) => switch (row['status']) {
  'prepared' => 'Подготовлено',
  'paid' when (row['refunded_cents'] ?? 0) > 0 => 'Частично возвращено',
  'paid' => row['kind'] == 'cash' ? 'Выдано' : 'Исполнено банком',
  'transit' => 'В пути',
  'absent' => 'Не получено',
  'rejected' => 'Отклонено банком',
  'returned' => 'Возвращено',
  'cancelled' => 'Отменено',
  _ => 'Ожидает',
};

String _person(_Json row) =>
    '${row['name']} · сотрудник № ${row['user_id']}'
    '${row['number'] == null ? '' : '\nДоговор № ${row['number']}'}';

String _sourceName(_Json row) =>
    '${row['account_name']}'
    '${row['cashier_name'] == null ? '' : ' · кассир ${row['cashier_name']}'}';

class _History extends StatefulWidget {
  const _History({
    super.key,
    required this.desk,
    required this.focus,
    required this.onDraft,
    required this.onAction,
  });
  final _Desk desk;
  final Set<int> focus;
  final void Function([_Json?]) onDraft;
  final void Function(_Json row, String action) onAction;

  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  String _search = '';
  bool _openOnly = false;
  final _sheets = <int>{};

  Future<_Rows> _load() async {
    final scope = widget.desk.scope;
    return _rows(
      await widget.desk.api.get(
        _paymentsPath,
        query: {
          if (scope.entryId != null) 'entry_id': scope.entryId,
          if (scope.paymentId != null)
            'payment_id': widget.focus.length == 1
                ? widget.focus.single
                : scope.paymentId,
          if (scope.userId != null) 'user_id': scope.userId,
          if (scope.contractId != null) 'contract_id': scope.contractId,
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _Load<_Rows>(
    load: _load,
    child: (rows) {
      final journal = widget.desk.scope.entryId != null;
      final single =
          widget.desk.scope.paymentId != null || journal && rows.length <= 1;
      final sheets = {
        for (final row in rows) row['sheet_id'] as int: row['account_name'],
      };
      final visible = rows.where((row) {
        if (_sheets.isNotEmpty && !_sheets.contains(row['sheet_id'])) {
          return false;
        }
        if (_openOnly && !['prepared', 'transit'].contains(row['status'])) {
          return false;
        }
        return [
          row['name'],
          row['number'],
          row['sheet_id'],
          row['id'],
          row['entry_id'],
          row['document'],
          row['period'],
          row['account_name'],
          _status(row),
        ].whereType<Object>().any(
          (v) => v.toString().toLowerCase().contains(_search),
        );
      }).toList();
      final groups = <int, _Rows>{};
      for (final row in visible) {
        (groups[row['account_id'] as int] ??= []).add(row);
      }
      final focused = visible.where((row) => widget.focus.contains(row['id']));
      return _List(
        children: [
          if (widget.desk.canPrepare && !single && !journal)
            FilledButton.icon(
              onPressed: widget.onDraft,
              icon: const Icon(Icons.add),
              label: Text(
                widget.desk.scope.userId == null &&
                        widget.desk.scope.contractId == null
                    ? 'Новая ведомость'
                    : 'Выплатить',
              ),
            ),
          if (!single && rows.isNotEmpty) ...[
            TextFormField(
              initialValue: _search,
              decoration: const InputDecoration(
                labelText: 'Получатель, статус, счёт или номер',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (text) =>
                  setState(() => _search = text.toLowerCase().trim()),
            ),
            if (sheets.length > 1) ...[
              DropdownButton<int>(
                isExpanded: true,
                itemHeight: null,
                hint: Text(
                  _sheets.isEmpty ? 'Все ведомости' : 'Добавить ведомость',
                ),
                items: [
                  for (final entry in sheets.entries)
                    if (!_sheets.contains(entry.key))
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(
                          'Ведомость № ${entry.key} · ${entry.value}',
                        ),
                      ),
                ],
                onChanged: (v) => setState(() => _sheets.add(v!)),
              ),
              if (_sheets.isNotEmpty)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final id in _sheets)
                      InputChip(
                        label: Text('№ $id'),
                        onDeleted: () => setState(() => _sheets.remove(id)),
                      ),
                    TextButton(
                      onPressed: () => setState(_sheets.clear),
                      child: const Text('Все ведомости'),
                    ),
                  ],
                ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Только ожидающие и в пути'),
              value: _openOnly,
              onChanged: (v) => setState(() => _openOnly = v),
            ),
            if (visible.isNotEmpty) ...[
              Text(
                'По выбранным строкам · ${visible.length}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              _Totals(rows: visible),
              if (groups.length > 1)
                for (final group in groups.values)
                  _Totals(rows: group, account: group.first['account_name']),
            ],
          ],
          if (visible.isEmpty)
            Center(
              child: Text(single ? 'Выплата недоступна' : 'Выплат не найдено'),
            ),

          for (final row in [
            ...focused,
            ...visible.where((r) => !widget.focus.contains(r['id'])),
          ])
            _tile(
              row,
              single ||
                  (widget.focus.length == 1 &&
                      widget.focus.contains(row['id'])),
            ),
        ],
      );
    },
  );

  Widget _tile(_Json row, bool expand) {
    final actions = widget.desk.scope.readOnly
        ? const <String>[]
        : (row['actions'] as List).cast<String>();
    final retry =
        widget.desk.canPrepare &&
        widget.desk.scope.entryId == null &&
        row['contract_id'] != null &&
        ['rejected', 'absent'].contains(row['status']);
    return Card(
      key: ValueKey(row['id']),
      child: ExpansionTile(
        initiallyExpanded: expand,
        title: Text(_person(row)),
        subtitle: Text(
          '№ ${row['id']} · ${_status(row)} · ${_money(row, 'amount_cents')}\n'
          '${_sourceName(row)} · ведомость № ${row['sheet_id']}',
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (row['review'] == 'review')
            const Text(
              'Выдача на сверке у бухгалтера. Не передавайте деньги повторно.',
            ),
          if (row['review'] == 'document')
            const Text(
              'Деньги уже переданы. Оформите только запись по документу.',
            ),
          _Breakdown(row: row, links: widget.desk.journal),
          for (final action in actions)
            if (_titles.containsKey(action))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: action == 'paid'
                    ? FilledButton(
                        onPressed: () => widget.onAction(row, action),
                        child: Text(
                          row['review'] == 'document'
                              ? 'Оформить запись по документу'
                              : _titles[action]!,
                        ),
                      )
                    : OutlinedButton(
                        onPressed: () => widget.onAction(row, action),
                        child: Text(_titles[action]!),
                      ),
              ),
          if (retry)
            TextButton(
              onPressed: () => widget.onDraft(row),
              child: const Text('Проверить долг и подготовить повторно'),
            ),
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.rows, this.account});
  final _Rows rows;
  final String? account;

  @override
  Widget build(BuildContext context) {
    int sum(String key, Iterable<_Json> items) =>
        items.fold(0, (total, row) => total + (row[key] as int));
    final prepared = sum('amount_cents', rows);
    final paid = sum('paid_cents', rows);
    final transit = sum(
      'amount_cents',
      rows.where((r) => r['status'] == 'transit'),
    );
    return Text(
      [
        ?account,
        'Подготовлено ${formatMoney(prepared)}',
        'Выплачено ${formatMoney(paid)}',
        'Не исполнено ${formatMoney(prepared - paid)}',
        if (transit > 0) 'Из них в пути ${formatMoney(transit)}',
      ].join(' · '),
    );
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown({
    required this.row,
    this.links = false,
    this.project = false,
  });
  final _Json row;
  final bool links;
  final bool project;

  Widget _entry(BuildContext context, int id) => links
      ? TextButton(
          onPressed: () => Navigator.of(
            context,
            rootNavigator: true,
          ).pushNamed('/finance/entry', arguments: id),
          child: Text('Операция № $id'),
        )
      : Text('Операция № $id');

  @override
  Widget build(BuildContext context) {
    final amount = row['amount_cents'] as int;
    final debt = row['debt_cents'] as int?;
    final advance = row['advance'] == true;
    final balance = row['balance_cents'] as int?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (advance)
          Text(
            row['period'] == null
                ? 'Предоплата'
                : 'Предоплата за ${_date(row['period'])}',
          ),
        if ((row['basis'] ?? '').isNotEmpty)
          Text('Основание · ${row['basis']}'),
        if ((row['reason'] ?? '').isNotEmpty)
          Text('Причина · ${row['reason']}'),
        if (debt != null) Text('Долг ${formatMoney(debt)}'),
        if (project) ...[
          Text(
            'К выдаче ${formatMoney(amount)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (debt != null && !advance)
            Text('Останется ${formatMoney(debt - amount)}'),
          if (balance != null &&
              row['status'] != 'transit' &&
              row['status'] != 'preview')
            Text(
              'Остаток источника до и после строки\n${formatMoney(balance)} → ${formatMoney(balance - amount)}',
            ),
        ],
        for (final item in _rows(row['allocations'] ?? []))
          Text(
            '${_date(item['period'])} · срок ${_date(item['due_on'])} · ${_money(item, 'amount_cents')}'
            '${(item['refunded_cents'] ?? 0) > 0 ? ' · возврат ${_money(item, 'refunded_cents')}' : ''}',
          ),
        if (row['transit_entry_id'] != null) ...[
          Text(
            'Списание по ведомости ${_date(row['transit_on'])} · ${row['transit_document']}',
          ),
          _entry(context, row['transit_entry_id']),
        ],
        if (row['occurred_on'] != null)
          Text('Дата факта ${_date(row['occurred_on'])}'),
        if (row['document'] != null) Text('Документ · ${row['document']}'),
        if (row['entry_id'] != null) _entry(context, row['entry_id']),
        if ((row['refunded_cents'] ?? 0) > 0)
          Text(
            'Возвращено ${_money(row, 'refunded_cents')} · Чистая выдача ${_money(row, 'paid_cents')}',
          ),
        for (final refund in _rows(row['refunds'] ?? [])) ...[
          Text(
            'Возврат ${_date(refund['occurred_on'])} · ${_money(refund, 'amount_cents')} · ${refund['document']}',
          ),
          if (refund['entry_id'] != null) _entry(context, refund['entry_id']),
        ],
      ],
    );
  }
}
