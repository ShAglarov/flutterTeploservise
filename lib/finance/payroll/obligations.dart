part of 'screens.dart';

const _kinds = {
  'withholding': 'Удержание',
  'contribution': 'Взнос организации',
};

/// A separate private register. Payment-only and cashier sessions cannot open it.
class _Register extends StatefulWidget {
  const _Register(this.scope, this.contract);
  final _Workspace scope;
  final _Row contract;
  @override
  State<_Register> createState() => _RegisterState();
}

class _RegisterState extends State<_Register>
    with FinanceLiveState<_Register>, _PayrollRead<_Register, _Row> {
  String? _monthKey;
  FinanceApi get _api => widget.scope.api;
  String get _path => '/payroll/contracts/${widget.contract['id']}/obligations';

  @override
  Future<_Row> _load() async => await _api.get(_path);

  Future<bool> _fresh(_Row original) async {
    final current = await _api.getFresh(_path);
    return current['contract_version'] == original['contract_version'] &&
        current['today'] == original['today'] &&
        current['reconcile'] == original['reconcile'] &&
        mapEquals(_accounts(original), _accounts(current));
  }

  Map<int, String> _accounts(_Row snapshot) => {
    for (final a in _rows(snapshot['accounts']))
      a['id'] as int: '${a['name']} · № ${a['id']}',
  };

  Future<void> _visit(Widget page) async {
    try {
      await _open<void>(context, page);
    } finally {
      if (mounted) await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(_api, () async {
      if (ModalRoute.isCurrentOf(context) != false) await _refresh();
    });
    final snapshot = _result;
    final months = _rows(snapshot?['months']);
    final current =
        months.where((row) => row['month'] == _monthKey).firstOrNull ??
        months.firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Удержания и взносы'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _refresh,
            tooltip: 'Обновить реестр',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: snapshot == null
            ? _readState(_api)
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      FinanceSyncBar(api: _api),
                      _Panel([
                        PayrollHeading(
                          Icons.receipt_long_outlined,
                          _contractLabel(widget.contract),
                          hint: _person(widget.contract),
                        ),
                        if (months.isEmpty)
                          const PayrollNote(
                            'Сначала подтвердите начисление или примите акт ГПХ. Прогноз не создаёт обязательств.',
                          ),
                        if (current != null)
                          DropdownButtonFormField<String>(
                            key: ValueKey(current['month']),
                            initialValue: current['month'],
                            itemHeight: null,
                            isExpanded: true,
                            decoration: payrollField('Месяц начисления'),
                            items: [
                              for (final m in months)
                                DropdownMenuItem(
                                  value: m['month'],
                                  child: Text(
                                    '${_month(m['month'])} · ${m['revision'] == 0 ? 'Без реестра' : 'Версия ${m['revision']}'}',
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(() => _monthKey = v),
                          ),
                      ]),
                      if (current != null) ..._summary(snapshot, current),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  List<Widget> _summary(_Row snapshot, _Row m) {
    final confirmed = m['revision'] != 0;
    final lines = _rows(m['rows']);
    final withheld = _deductions(m);
    final stale = m['needs_review'] == true;
    return [
      _Panel([
        PayrollHeading(
          Icons.calculate_outlined,
          confirmed
              ? 'Ведомость · версия ${m['revision']}'
              : 'Подтверждённые начисления',
          hint: confirmed
              ? m['basis']
              : 'Укажите сроки и получателей по расчётному документу.',
        ),
        if (stale)
          const PayrollNote(
            'Начисления изменились. Проверьте прежние обязательства и подтвердите новую версию.',
            warning: true,
          ),
        _Totals({
          'К выдаче за месяц': m['net_cents'],
          'Удержания': confirmed ? m['withholding_cents'] : withheld,
          if (confirmed) 'Взносы организации': m['contribution_cents'],
          if (confirmed) 'Потребность всего': m['required_cents'],
        }),
        if (!confirmed && withheld > 0)
          const PayrollNote(
            'Суммы удержаны. Для календаря подтвердите получателей и сроки.',
          ),
        ExpansionTile(
          key: PageStorageKey('sources-${m['month']}'),
          tilePadding: EdgeInsets.zero,
          title: const Text('Откуда взялись суммы'),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final a in _rows(m['accruals']))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${_parts[a['part']]} · ${formatMoney(a['net_cents'])}',
                ),
                subtitle: Text('${_day(a['accrued_on'])} · ${a['basis']}'),
              ),
            for (final d in (m['deductions'] as Map).entries)
              Text('${d.key} · ${formatMoney(d.value)}'),
            const PayrollNote(
              'Итог включает выдачу сотруднику, удержания и взносы. Первую часть учитываем один раз. Ставки берутся из внешнего расчёта.',
            ),
          ],
        ),
        if (widget.scope.manage)
          OutlinedButton.icon(
            onPressed: () => _visit(_edit(snapshot, m)),
            icon: const Icon(Icons.edit_note_rounded),
            label: Text(
              confirmed ? 'Новая версия реестра' : 'Заполнить реестр',
            ),
          ),
        if (confirmed) _history(m),
      ]),
      if (confirmed)
        _Panel([
          const PayrollHeading(
            Icons.event_available_outlined,
            'Осталось перечислить',
          ),
          _Totals({
            'Сотруднику': m['employee_remaining_cents'],
            'Другим получателям': m['other_remaining_cents'],
            'Всего осталось': m['remaining_cents'],
          }),
          const PayrollNote(
            'Деньги сотруднику оформляются отдельно в выплатах. Ниже только платежи другим получателям.',
          ),
        ], highlight: true),
      for (final line in lines) _line(snapshot, m, line),
    ];
  }

  Widget _history(_Row m) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    key: PageStorageKey('history-${m['month']}'),
    title: const Text('Версии и основания'),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final v in _rows(m['history'])) ...[
        Text(
          'Версия ${v['revision']} · ${_day(v['confirmed_on'])} · ${v['statement']['basis']}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(
          'До удержаний ${formatMoney(v['statement']['gross_cents'])} · сотруднику ${formatMoney(v['sources']['net_cents'])}',
        ),
        for (final l in _rows(v['statement']['rows']))
          Text(
            '${l['label']} · ${l['recipient']} · ${formatMoney(l['amount_cents'])} · до ${_day(l['due_on'])}${l['rate'] == null ? '' : ' · ${l['rate']}'}',
          ),
        const Divider(),
      ],
    ],
  );

  Widget _line(_Row snapshot, _Row month, _Row line) {
    final overdue =
        line['remaining_cents'] > 0 &&
        (snapshot['today'] as String).compareTo(line['due_on']) > 0;
    return _Panel([
      PayrollHeading(
        Icons.account_balance_outlined,
        '${_kinds[line['kind']]} · ${line['label']}',
        hint: line['recipient'],
      ),
      Text('Срок ${_day(line['due_on'])}${overdue ? ' · просрочено' : ''}'),
      if (line['rate'] != null) Text('Ставка по документу · ${line['rate']}'),
      _Totals({
        'Сумма': line['amount_cents'],
        'Оплачено за вычетом возвратов': line['paid_cents'],
        'Остаток': line['remaining_cents'],
      }),
      if (widget.scope.pay &&
          line['remaining_cents'] > 0 &&
          month['needs_review'] != true)
        if (_accounts(snapshot).isEmpty)
          const PayrollNote('Для оплаты нужен активный банковский счёт.')
        else
          FilledButton.icon(
            onPressed: () => _visit(_transfer(snapshot, line)),
            icon: const Icon(Icons.receipt_outlined),
            label: const Text('Записать оплату'),
          ),
      for (final f in _rows(line['facts'])) ...[
        const Divider(),
        Text(
          '${f['refund_of_id'] == null ? 'Оплата' : 'Возврат к оплате № ${f['refund_of_id']}'} № ${f['id']} · ${formatMoney(f['amount_cents'])}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          '${_day(f['occurred_on'])} · ${f['account']} · документ ${f['document']} · версия ${f['revision']}',
        ),
        if (f['candidate_ids'] case final List links)
          Text(
            links.isEmpty
                ? 'Строка выписки не связана'
                : 'Выписка · строки ${links.join(', ')}',
          ),
        if (snapshot['journal'] == true)
          OutlinedButton.icon(
            onPressed: () => Navigator.of(
              context,
              rootNavigator: true,
            ).pushNamed('/finance/entry', arguments: f['entry_id']),
            icon: const Icon(Icons.open_in_new),
            label: Text('Операция № ${f['entry_id']}'),
          ),
        if (widget.scope.pay && f['refundable_cents'] > 0)
          OutlinedButton.icon(
            onPressed: () => _visit(_transfer(snapshot, line, f)),
            icon: const Icon(Icons.undo_rounded),
            label: const Text('Записать возврат'),
          ),
      ],
    ]);
  }

  int _deductions(_Row month) =>
      (month['deductions'] as Map).values.cast<int>().fold(0, (a, b) => a + b);

  Widget _edit(_Row snapshot, _Row m) {
    final existing = _rows(m['rows']);
    final seeds = existing.isNotEmpty
        ? existing
        : <_Row>[
            for (final item in (m['deductions'] as Map).entries)
              {
                'label': item.key,
                'kind': 'withholding',
                'amount_cents': item.value,
              },
          ];
    final ids = List.generate(seeds.length, (i) => i);
    final net = m['net_cents'] as int;
    final gross =
        net +
        (existing.isNotEmpty && m['exact'] != true
            ? m['withholding_cents'] as int
            : _deductions(m));
    final revision = m['revision'] + 1;
    return _Editor(
      api: _api,
      onlineOnly: true,
      checkFresh: () => _fresh(snapshot),
      title: 'Реестр · ${_month(m['month'])}',
      action: 'Проверить реестр',
      today: snapshot['today'],
      initial: {
        'basis': m['basis'],
        'register_lines': ids,
        'gross_cents': _rubles(gross),
        'next': seeds.length,
        for (final i in ids) ...{
          'kind_$i': seeds[i]['kind'],
          'label_$i': seeds[i]['label'],
          'recipient_$i': seeds[i]['recipient'],
          'due_$i': seeds[i]['due_on'],
          'amount_$i': _rubles(seeds[i]['amount_cents']),
          'rate_$i': seeds[i]['rate'],
        },
      },
      fields: (e) {
        final lines = e.values['register_lines'] as List<int>;
        int sum(String kind) => lines
            .where((i) => e.value('kind_$i') == kind)
            .fold(0, (a, i) => a + (e.money('amount_$i') ?? 0));
        void add(String kind) {
          final index = e.number('next');
          e.values['next'] = index + 1;
          e.values['kind_$index'] = kind;
          e.change('register_lines', [...lines, index]);
        }

        final withholding = sum('withholding');
        final contributions = sum('contribution');
        return [
          PayrollHeading(
            Icons.description_outlined,
            '${_contractLabel(widget.contract)} · версия $revision',
            hint:
                'Подтвердите всю ведомость за месяц. Новая версия заменит предыдущую с сохранением фактических платежей.',
          ),
          e.input(
            'basis',
            'Основание и источник',
            hint: 'Номер и дата расчётной ведомости или бухгалтерской справки',
          ),
          Text('Сотруднику за месяц ${formatMoney(net)}'),
          if (m['exact'] == true)
            Text('До удержаний по начислениям ${formatMoney(gross)}')
          else
            e.input(
              'gross_cents',
              'До удержаний за месяц',
              cash: true,
              zero: true,
              hint:
                  'Сумма из ведомости до вычета удержаний, без взносов организации',
            ),
          const PayrollNote(
            'Внесите готовые суммы из документа. Ставка нужна для пояснения и не пересчитывает сумму.',
          ),
          for (final i in lines)
            _Panel([
              PayrollHeading(
                Icons.account_balance_outlined,
                _kinds[e.value('kind_$i')]!,
              ),
              e.input(
                'label_$i',
                'Название строки',
                hint: 'Разные платежи обозначьте разными названиями',
              ),
              e.input('recipient_$i', 'Получатель'),
              e.input('amount_$i', 'Сумма по ведомости', cash: true),
              e.date('due_$i', 'Срок перечисления'),
              e.input(
                'rate_$i',
                'Ставка по документу',
                optional: true,
                hint: 'Необязательно. Укажите значение и единицу измерения.',
              ),
              if (i < seeds.length && (seeds[i]['paid_cents'] ?? 0) > 0)
                Text(
                  'Оплачено ${formatMoney(seeds[i]['paid_cents'])}. Сохраните название и получателя.',
                )
              else
                TextButton.icon(
                  onPressed: () => e.change(
                    'register_lines',
                    lines.where((j) => j != i).toList(),
                  ),
                  icon: const Icon(Icons.remove_circle_outline),
                  label: const Text('Убрать строку'),
                ),
            ]),
          if (lines.length < 150) ...[
            OutlinedButton.icon(
              onPressed: () => add('withholding'),
              icon: const Icon(Icons.remove_circle_outline),
              label: const Text('Добавить удержание'),
            ),
            OutlinedButton.icon(
              onPressed: () => add('contribution'),
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('Добавить взнос'),
            ),
          ],
          _Totals({
            'Сотруднику': net,
            'Удержания': withholding,
            'Взносы': contributions,
            'Потребность всего': net + withholding + contributions,
          }),
          if (e.money('gross_cents') != net + withholding)
            const PayrollNote(
              'Проверьте сумму до удержаний. В неё входят выдача сотруднику и удержания.',
              warning: true,
            ),
        ];
      },
      submit: (e) async {
        final lines = e.values['register_lines'] as List<int>;
        if (lines.isEmpty && existing.isEmpty) {
          throw const _InputError('Добавьте обязательство по ведомости');
        }
        final rows = <_Row>[];
        for (final i in lines) {
          if (e.value('due_$i').isEmpty) {
            throw _InputError(
              'Укажите срок перечисления для строки «${e.value('label_$i')}»',
            );
          }
          rows.add({
            'kind': e.value('kind_$i'),
            'label': e.value('label_$i'),
            'recipient': e.value('recipient_$i'),
            'amount_cents': e.money('amount_$i'),
            'due_on': e.value('due_$i'),
            if (e.value('rate_$i').isNotEmpty) 'rate': e.value('rate_$i'),
          });
        }
        final withheld = _sum(
          rows.where((l) => l['kind'] == 'withholding'),
          'amount_cents',
        );
        if (net + withheld != e.money('gross_cents')) {
          throw const _InputError(
            'Проверьте сумму до удержаний и все строки удержаний',
          );
        }
        final ok = await _ask(
          e.context,
          'Подтвердить версию $revision?',
          [
            Text('${_month(m['month'])} · ${e.value('basis')}'),
            Text('Сотруднику ${formatMoney(net)}'),
            for (final l in rows)
              Text(
                '${l['label']} · ${l['recipient']} · ${formatMoney(l['amount_cents'])} до ${_day(l['due_on'])}',
              ),
            Text(
              'Потребность всего ${formatMoney(net + _sum(rows, 'amount_cents'))}',
            ),
            const Text(
              'Документ обновит календарь. Списание денег оформляется отдельно.',
            ),
          ],
          'Подтвердить реестр',
          onlineApi: _api,
        );
        if (!ok || !e.mounted || !await e.ensureFresh()) return false;
        final result = await _api.post(_path, {
          'contract_version': snapshot['contract_version'],
          'revision': revision,
          'month': m['month'],
          'gross_cents': e.money('gross_cents'),
          'basis': e.value('basis'),
          'rows': rows,
        });
        if (result?['revision'] != revision) {
          throw const _InputError('Проверьте сохранённую версию в реестре');
        }
        return true;
      },
    );
  }

  Widget _transfer(_Row snapshot, _Row line, [_Row? paid]) {
    final refund = paid != null;
    final accounts = _accounts(snapshot);
    final key = const Uuid().v4();
    final maximum = refund ? paid['refundable_cents'] : line['remaining_cents'];
    return _Editor(
      api: _api,
      onlineOnly: true,
      checkFresh: () => _fresh(snapshot),
      title: refund ? 'Возврат по ведомости' : 'Оплата по ведомости',
      action: 'Сверить с выпиской',
      today: snapshot['today'],
      initial: {
        'occurred_on': snapshot['today'],
        'amount': _rubles(maximum),
        if (refund)
          'account': paid['account_id']
        else if (accounts.length == 1)
          'account': accounts.keys.single,
      },
      fields: (e) => [
        PayrollHeading(
          Icons.account_balance_outlined,
          line['label'],
          hint: line['recipient'],
        ),
        if (refund)
          Text(
            'Возврат на счёт ${paid['account']} к оплате № ${paid['id']} от ${_day(paid['occurred_on'])}',
          )
        else
          e.choice('account', 'Счёт списания', accounts),
        e.input(
          'amount',
          refund ? 'Вернулось на счёт' : 'Списано со счёта',
          cash: true,
          hint: 'Не больше ${formatMoney(maximum)}',
        ),
        e.date('occurred_on', 'Дата факта'),
        e.input(
          'reference',
          'Идентификатор банка',
          hint: 'Точно как в выписке, без ФИО и назначения платежа',
        ),
        if (snapshot['reconcile'] == true)
          e.input(
            'candidate',
            'Номер строки выписки',
            optional: true,
            min: 1,
            max: 2147483647,
            hint: 'Если строка уже загружена в раздел «Банк и сверка»',
          ),
        const PayrollNote(
          'Подтвердите только уже проведённую операцию банка. После потери связи сначала проверьте реестр и выписку.',
        ),
      ],
      submit: (e) async {
        if (e.values['account'] == null) {
          throw const _InputError('Выберите банковский счёт');
        }
        final amount = e.money('amount')!;
        if (amount > maximum) {
          throw const _InputError('Сумма больше доступного остатка');
        }
        final ok = await _ask(
          e.context,
          refund ? 'Записать возврат?' : 'Записать оплату?',
          [
            Text('${line['recipient']} · ${line['label']}'),
            Text(refund ? paid['account'] : accounts[e.number('account')]!),
            Text(
              '${_day(e.value('occurred_on'))} · ${e.value('reference')} · ${formatMoney(amount)}',
            ),
            Text(
              'Остаток обязательства ${formatMoney(line['remaining_cents'] + (refund ? amount : -amount))}',
            ),
          ],
          refund ? 'Возврат подтверждён' : 'Банк исполнил платёж',
          onlineApi: _api,
        );
        if (!ok || !e.mounted || !await e.ensureFresh()) return false;
        final result = await _api
            .post('/payroll/obligations/${line['id']}/payments', {
              'request_key': key,
              'version': line['version'],
              'account_id': e.number('account'),
              'document': e.value('reference'),
              'occurred_on': e.value('occurred_on'),
              'amount_cents': amount,
              if (refund) 'refund_of_id': paid['id'],
              if (e.value('candidate').isNotEmpty)
                'candidate_id': e.number('candidate'),
            });
        if (result?['entry_id'] is! int) {
          throw const _InputError(
            'Проверьте результат в журнале. Повторно деньги не перечисляйте.',
          );
        }
        return true;
      },
    );
  }
}
