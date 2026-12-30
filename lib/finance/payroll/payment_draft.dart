part of 'payments.dart';

class _Draft extends StatefulWidget {
  const _Draft({
    required this.api,
    this.contractId,
    this.userId,
    this.retry,
    required this.submit,
  });
  final FinanceApi api;
  final int? contractId, userId;
  final _Json? retry;
  final _Submit submit;

  @override
  State<_Draft> createState() => _DraftState();
}

class _Line {
  _Line(this.contract, String today) {
    for (final a in _rows(contract['accruals'])) {
      if (a['part'] == 'advance' ||
          (a['accrued_on'] as String).compareTo(today) > 0) {
        continue;
      }
      final available =
          (a['net_cents'] as int) -
          (a['paid_cents'] as int) -
          (a['reserved_cents'] as int);
      if (available <= 0) continue;
      final period = (a['month'] as String).substring(0, 7);
      periods[period] = (periods[period] ?? 0) + available;
    }
  }

  final _Json contract;
  final periods = <String, int>{};
  bool selected = false;
  bool advance = false;
  bool partial = false;
  String amount = '';
  String month = '';
  int limit(String period) =>
      period.isEmpty ? contract['available_cents'] : periods[period] ?? 0;
  bool get canAdvance =>
      contract['kind'] == 'gph' && contract['allow_advance'] == true;
  int cents(String period) =>
      (partial || advance) ? parseMoney(amount) ?? 0 : limit(period);
  bool valid(String period) =>
      cents(period) > 0 &&
      (advance
          ? RegExp(r'^[1-9]\d{3}-(0[1-9]|1[0-2])$').hasMatch(month)
          : cents(period) <= limit(period));

  _Json serialize(String period, String reason) => {
    'contract_id': contract['id'],
    'version': contract['version'],
    'amount_cents': cents(period),
    if (advance || period.isNotEmpty) ...{
      'period': advance ? month : period,
      'reason': reason.trim(),
    },
    'advance': advance,
  };
}

class _DraftState extends State<_Draft> {
  List<_Line> _lines = [];
  _Rows _accounts = [];
  _Json? _source;
  int? _cashier;
  String _basis = '', _reason = '', _period = '', _query = '';
  bool _busy = false;
  String? _error;
  _Rows? _preview;
  _Json? _confirmed;
  bool _denied = false;
  String? _retryConflict;
  String? _totals;
  String? _stamp;
  bool _changed = false;

  Iterable<String> get _readKeys => [
    financeReadKey('/payroll/cards', query: {'user_id': ?widget.userId}),
    _accountsPath,
  ];

  Future<bool> _load() async {
    final results = await Future.wait([
      widget.api.get(
        '/payroll/cards',
        query: {if (widget.userId != null) 'user_id': widget.userId},
      ),
      widget.api.get(_accountsPath),
    ]);
    if (!mounted) return false;
    final cards = results.first as _Json;
    final accounts = _rows(
      results.last,
    ).where((row) => row['kind'] != 'transit').toList();
    final contracts = _rows(cards['contracts']);
    // Ignore unrelated run statistics and timestamps from the cards response.
    final stamp = jsonEncode([
      cards['today'],
      accounts,
      for (final c in contracts)
        if (widget.contractId == null || c['id'] == widget.contractId)
          [
            c['id'],
            c['version'],
            c['number'],
            c['name'],
            c['allow_advance'],
            c['available_cents'],
            c['reserved_cents'],
            c['debt_cents'],
            c['account_id'],
            c['accruals'],
          ],
    ]);
    if (_stamp == stamp) return true;
    final refreshing = _stamp != null;
    _stamp = stamp;
    final edited = {for (final line in _lines) line.contract['id']: line};
    _accounts = accounts;
    if (widget.userId != null && contracts.isNotEmpty) {
      String sum(String field) =>
          formatMoney(contracts.fold<int>(0, (n, c) => n + (c[field] as int)));
      _totals =
          'По всем договорам сотрудника · долг ${sum('debt_cents')} · подготовлено ${sum('reserved_cents')} · доступно ${sum('available_cents')}';
    }
    _lines = contracts
        .where((c) => widget.contractId == null || c['id'] == widget.contractId)
        .map((c) => _Line(c, cards['today']))
        .toList();
    if (refreshing) {
      _changed = true;
      for (final line in _lines) {
        final old = edited[line.contract['id']];
        if (old == null) continue;
        line.selected = old.selected;
        line.advance = old.advance;
        line.partial = old.partial;
        line.amount = old.amount;
        line.month = old.month;
      }
      _source = _accounts.where((a) => a['id'] == _source?['id']).firstOrNull;
      if (!_rows(_source?['cashiers'] ?? []).any((c) => c['id'] == _cashier)) {
        _cashier = null;
      }
      return true;
    }
    if (_lines.length == 1) {
      final line = _lines.single;
      final retry = widget.retry;
      _source = _accounts
          .where(
            (a) =>
                a['id'] ==
                (retry?['account_id'] ?? line.contract['account_id']),
          )
          .firstOrNull;
      if (retry != null) {
        if ((retry['advance'] == true && !line.canAdvance) ||
            (retry['advance'] != true &&
                retry['period'] != null &&
                !line.periods.containsKey(retry['period']))) {
          _retryConflict =
              'Прежний период или предоплата больше недоступны. Подготовьте новую ведомость после проверки договора.';
          return false;
        }
        line.advance = retry['advance'] == true;
        if (line.advance) {
          line.month = retry['period'];
        } else if (line.periods.containsKey(retry['period'])) {
          _period = retry['period'];
        }
        line.partial = true;
        line.amount = _amountText(retry['amount_cents']);
        _reason = retry['reason'] ?? '';
      }
      line.selected =
          line.limit(_period) > 0 || line.advance || line.canAdvance;
    }
    return true;
  }

  Future<void> _review(List<_Line> lines) async {
    if (_busy || !_online(widget.api, _readKeys)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final request = <String, dynamic>{
      'request_key': const Uuid().v4(),
      'account_id': _source!['id'],
      if (_cashier != null) 'cashier_id': _cashier,
      'basis': _basis.trim(),
      'rows': lines.map((line) => line.serialize(_period, _reason)).toList(),
    };
    try {
      final rows = _rows(
        await widget.api.post('$_paymentsPath/preview', request),
      );
      if (!mounted) return;
      if (!_online(widget.api, _readKeys)) {
        setState(() => _error = _networkRequired);
        return;
      }
      final token = rows.first['preview_token'] as String;
      setState(() {
        _changed = false;
        _preview = rows;
        _confirmed = {...request, 'preview_token': token};
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _denied =
            error is DioException &&
            [401, 403].contains(error.response?.statusCode);
        _error = financeError(error);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _confirmation(_Rows rows) {
    final total = rows.fold<int>(
      0,
      (value, row) => value + (row['amount_cents'] as int),
    );
    final balance = rows.first['balance_cents'] as int?;
    return _List(
      key: const ValueKey('preview'),
      readKeys: _readKeys,
      api: widget.api,
      children: [
        if (_changed)
          const Text(
            'Данные ведомости изменились. Вернитесь к составу и проверьте распределение заново.',
          ),
        const PayrollHeading(
          Icons.fact_check_outlined,
          'Проверьте распределение',
          large: true,
          hint: 'Сверьте получателей, периоды и остаток источника.',
        ),
        Text(_sourceName(rows.first)),
        Text('Итого ${formatMoney(total)} · строк ${rows.length}'),
        if (balance != null)
          Text(
            'После всех выплат ${formatMoney(balance)} → ${formatMoney(balance - total)}',
          ),
        for (final row in rows)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _person(row),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  _Breakdown(row: row, project: true),
                ],
              ),
            ),
          ),
        const PayrollNote(
          'Подготовка закрепит суммы за ведомостью. Каждую фактическую выдачу нужно подтвердить отдельно.',
        ),
        FilledButton(
          onPressed: _online(widget.api, _readKeys) && !_changed
              ? () => widget.submit(_paymentsPath, _confirmed!)
              : null,
          child: const PayrollButtonLabel(
            Icons.receipt_long_outlined,
            'Подготовить ведомость',
          ),
        ),
        OutlinedButton(
          onPressed: () => setState(() => _preview = null),
          child: const PayrollButtonLabel(
            Icons.edit_outlined,
            'Изменить состав',
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => _Load<bool>(
    api: widget.api,
    paused: _busy,
    load: _load,
    child: (_) {
      if (_denied) return const Center(child: Text('Доступ к выплатам закрыт'));
      if (_retryConflict != null) {
        return _List(
          api: widget.api,
          readKeys: _readKeys,
          children: [Text(_retryConflict!)],
        );
      }
      if (_preview != null) return _confirmation(_preview!);
      if (_lines.isEmpty) {
        return _List(
          api: widget.api,
          readKeys: _readKeys,
          children: const [Text('Нет доступных договоров')],
        );
      }
      if (_accounts.isEmpty) {
        return _List(
          api: widget.api,
          readKeys: _readKeys,
          children: const [
            Text('Нет кассы или счёта с подтверждённым остатком'),
          ],
        );
      }
      final selected = _lines.where((line) => line.selected).toList();
      final months = {
        if (_period.isNotEmpty) _period,
        ..._lines.expand((line) => line.periods.keys),
      }.toList()..sort();
      final visible = _lines
          .where(
            (line) => _person(line.contract).toLowerCase().contains(_query),
          )
          .toList();
      final needsReason =
          _period.isNotEmpty || selected.any((line) => line.advance);
      final cash = _source?['kind'] == 'cash';
      String? missingStep() {
        if (!_online(widget.api, _readKeys)) {
          return 'Для проверки нужна связь с сервером.';
        }
        if (_source == null) return 'Выберите источник выплаты.';
        if (cash && _cashier == null) return 'Выберите кассира для выдачи.';
        if (_basis.trim().isEmpty) return 'Укажите основание ведомости.';
        if (needsReason && _reason.trim().isEmpty) {
          return 'Заполните причину выбора месяца или разрешение на предоплату.';
        }
        if (selected.isEmpty) return 'Выберите договор для выплаты.';
        if (selected.length > 500) return 'В ведомости может быть до 500 строк';
        if (selected.any(
          (l) => l.advance && !l.canAdvance || !l.valid(_period),
        )) {
          return 'Проверьте суммы и периоды в выбранных строках.';
        }
        return null;
      }

      final step = missingStep();
      final total = selected.fold<int>(0, (v, line) => v + line.cents(_period));
      return AbsorbPointer(
        absorbing: _busy,
        child: LayoutBuilder(
          builder: (context, size) => Column(
            children: [
              Expanded(
                child: _List(
                  key: const ValueKey('draft'),
                  readKeys: _readKeys,
                  api: widget.api,
                  children: [
                    if (_changed)
                      const PayrollNote(
                        warning: true,
                        'Данные ведомости изменились. Ввод сохранён. Проверьте состав и доступные остатки.',
                      ),
                    if (_totals != null) Text(_totals!),
                    if (widget.retry != null)
                      Text(
                        'Повтор выплаты № ${widget.retry!['id']}. Проверьте статус, период и текущий остаток.',
                      ),
                    const PayrollHeading(
                      Icons.account_balance_wallet_outlined,
                      'Откуда выплатить',
                      hint:
                          'Выберите счёт или кассу. Для наличных назначьте кассира.',
                    ),
                    _Choice(
                      label: 'Источник',
                      rows: _accounts,
                      value: _source?['id'],
                      onChange: (id) => setState(() {
                        _source = _accounts.singleWhere((a) => a['id'] == id);
                        _cashier = null;
                      }),
                    ),
                    if (cash) ...[
                      if ((_source!['cashiers'] as List).isEmpty)
                        const Text(
                          'К этой кассе не назначен кассир с правом выдачи',
                        )
                      else
                        _Choice(
                          label: 'Кассир',
                          rows: _rows(_source!['cashiers']),
                          value: _cashier,
                          onChange: (id) => setState(() => _cashier = id),
                        ),
                    ],
                    _input(
                      'Основание ведомости',
                      _basis,
                      (v) => setState(() => _basis = v),
                      hint:
                          'Укажите документ или основание, например «Табель № 12».',
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: _period,
                      isExpanded: true,
                      itemHeight: null,
                      decoration: payrollField(
                        'Погашение',
                        hint:
                            'По умолчанию сначала погашаются ранние долги. Для выплаты за один месяц выберите его в списке.',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Сначала старые обязательства'),
                        ),
                        for (final month in months)
                          DropdownMenuItem(
                            value: month,
                            child: Text('Только ${_date(month)}'),
                          ),
                      ],
                      onChanged: (v) => setState(() => _period = v!),
                    ),
                    if (needsReason)
                      _input(
                        'Причина выбора месяца или разрешение на предоплату',
                        _reason,
                        (v) => setState(() => _reason = v),
                        hint:
                            'Укажите причину выбора месяца или разрешение на предоплату.',
                      ),
                    const PayrollHeading(
                      Icons.people_outline_rounded,
                      'Кому и сколько',
                      hint:
                          'Отметьте договор и выберите весь остаток или часть суммы.',
                    ),
                    if (_lines.length > 1) ...[
                      TextFormField(
                        initialValue: _query,
                        decoration: payrollField(
                          'Найти по имени или договору',
                          icon: Icons.search,
                        ),
                        onChanged: (v) =>
                            setState(() => _query = v.trim().toLowerCase()),
                      ),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          OutlinedButton(
                            onPressed: () => setState(() {
                              for (final line in visible) {
                                if (line.limit(_period) > 0) {
                                  line.selected = true;
                                }
                              }
                            }),
                            child: const PayrollButtonLabel(
                              Icons.done_all_rounded,
                              'Выбрать с долгом',
                            ),
                          ),
                          OutlinedButton(
                            onPressed: () => setState(() {
                              for (final line in _lines) {
                                line.selected = false;
                              }
                            }),
                            child: const PayrollButtonLabel(
                              Icons.deselect_rounded,
                              'Снять выбор',
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (visible.isEmpty)
                      const PayrollNote(
                        'Нет подходящих договоров. Проверьте имя и номер договора.',
                      ),
                    for (final line in visible) _contractCard(line),
                  ],
                ),
              ),
              if (_busy) const LinearProgressIndicator(),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: size.maxHeight * 0.45),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 5,
                    children: [
                      if (_error != null)
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      if (step != null && _error == null)
                        Text(
                          step,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      Text(
                        'Выбрано ${selected.length} · ${formatMoney(total)}',
                      ),
                      FilledButton(
                        onPressed: step == null && !_busy
                            ? () => _review(selected)
                            : null,
                        child: const PayrollButtonLabel(
                          Icons.fact_check_outlined,
                          'Проверить распределение',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _contractCard(_Line line) {
    final c = line.contract;
    final limit = line.limit(_period);
    final invalid = line.selected && !line.valid(_period);
    return Card(
      key: ValueKey(c['id']),
      margin: EdgeInsets.zero,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_person(c)),
              value: line.selected,
              subtitle: Text(
                'Долг ${_money(c, 'debt_cents')} · подготовлено ${_money(c, 'reserved_cents')}\n'
                'Доступно ${formatMoney(limit)}',
              ),
              onChanged: line.selected || limit > 0 || line.canAdvance
                  ? (v) => setState(() => line.selected = v!)
                  : null,
            ),
            if ((c['overdue_cents'] ?? 0) > 0)
              Text('Просрочено ${_money(c, 'overdue_cents')}'),
            if (line.selected) ...[
              for (final entry in line.periods.entries)
                Text(
                  '${_date(entry.key)} · доступно ${formatMoney(entry.value)}',
                ),
              if (line.canAdvance || line.advance)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Согласованная предоплата ГПХ'),
                  value: line.advance,
                  onChanged: (v) => setState(() {
                    line.advance = v;
                    line.amount = '';
                  }),
                ),
              if (line.advance)
                _input(
                  'Месяц предоплаты ГГГГ-ММ',
                  line.month,
                  (v) => setState(() => line.month = v.trim()),
                  hint: 'Год и месяц по договору, например 2026-04.',
                )
              else
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ChoiceChip(
                      label: const Text('Весь остаток'),
                      selected: !line.partial,
                      onSelected: (_) => setState(() => line.partial = false),
                    ),
                    ChoiceChip(
                      label: const Text('Часть суммы'),
                      selected: line.partial,
                      onSelected: (_) => setState(() => line.partial = true),
                    ),
                  ],
                ),
              if (line.advance || line.partial)
                _input(
                  'Сумма, ₽',
                  line.amount,
                  (v) => setState(() => line.amount = v),
                  number: true,
                ),
              if (invalid)
                Text(
                  line.advance
                      ? 'Укажите месяц и сумму предоплаты'
                      : 'Введите сумму в пределах доступного остатка',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

Widget _input(
  String label,
  String value,
  ValueChanged<String> changed, {
  bool number = false,
  String? hint,
}) => TextFormField(
  key: ValueKey(label),
  initialValue: value,
  onChanged: changed,
  keyboardType: number
      ? const TextInputType.numberWithOptions(decimal: true)
      : TextInputType.text,
  maxLength: number ? 22 : 500,
  decoration: payrollField(label, hint: hint),
);

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.rows,
    required this.value,
    required this.onChange,
  });
  final String label;
  final _Rows rows;
  final int? value;
  final ValueChanged<int> onChange;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<int>(
    key: ValueKey((label, value)),
    initialValue: value,
    isExpanded: true,
    itemHeight: null,
    decoration: payrollField(label),
    items: [
      for (final r in rows)
        DropdownMenuItem<int>(
          value: r['id'],
          child: Text('${r['name']} · № ${r['id']}'),
        ),
    ],
    onChanged: (id) => onChange(id!),
  );
}
