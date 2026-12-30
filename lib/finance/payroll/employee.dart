part of 'screens.dart';

class _Employee extends StatelessWidget {
  const _Employee({
    super.key,
    required this.data,
    required this.userId,
    required this.standalone,
    required this.onVisit,
    required this.onRefresh,
  });
  final _Data data;
  final int userId;
  final bool standalone;
  final void Function(Widget) onVisit;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final cards = data.contractsFor(userId);
    final person =
        cards.firstOrNull ??
        data.unconfigured.where((row) => row['id'] == userId).firstOrNull;
    if (person == null ||
        data.scope.report &&
            cards.any((card) => _rows(card['terms']).isEmpty)) {
      return ListView(
        children: [
          if (standalone)
            FinanceSyncBar(api: data.scope.api, keys: [data.readKey]),
          const Center(child: Text('Карточка недоступна')),
        ],
      );
    }
    final scope = data.scope;
    // Остатки по закупкам относятся к человеку и повторяются в его договорах.
    final purchases = scope.report
        ? cards.map((c) => c['purchases']).whereType<_Row>().firstOrNull
        : null;
    final days = cards.map((c) => c['next_due_on']).whereType<String>().toList()
      ..sort();
    return ListView(
      key: PageStorageKey('employee-$userId'),
      padding: const EdgeInsets.all(14),
      children: [
        if (standalone) FinanceSyncBar(api: scope.api, keys: [data.readKey]),
        _Panel(
          [
            PayrollHeading(
              Icons.person_outline_rounded,
              _person(person),
              large: true,
              hint: person['position'],
            ),
            if (purchases != null)
              Text(
                'Штат и ГПХ',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            if (cards.isEmpty) ...[
              const Text('Без настроенных условий'),
              if (scope.manage)
                const PayrollNote(
                  'Выберите штат или ГПХ. До сохранения можно проверить даты и суммы первого расчёта.',
                ),
            ] else
              _Totals({
                'Осталось выплатить': _sum(cards, 'debt_cents'),
                'Просрочено': _sum(cards, 'overdue_cents'),
                'Подготовлено': _sum(cards, 'reserved_cents'),
                'Доступно к выдаче': _sum(cards, 'available_cents'),
                if (scope.report) ...{
                  'Начальный долг': _sum(cards, 'opening_cents'),
                  'Выплачено': _sum(cards, 'paid_cents'),
                },
                if (days.isNotEmpty)
                  'Ближайший срок ${_day(days.first)}': _sum(
                    cards.where((c) => c['next_due_on'] == days.first),
                    'next_due_cents',
                  ),
              }),
            if (purchases != null) ...[
              const Divider(height: 1),
              Text('Закупки', style: Theme.of(context).textTheme.titleMedium),
              _Totals({
                'Подотчёт': purchases['advance_cents'],
                'К возмещению за покупки': purchases['reimbursement_cents'],
              }),
              const Text(
                'Эти суммы учитываются отдельно от долга по штату и ГПХ.',
              ),
            ],
            if (scope.manage)
              FilledButton.tonalIcon(
                onPressed: () => onVisit(_NewContract(data, person)),
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  cards.isEmpty ? 'Настроить оплату' : 'Новый договор',
                ),
              ),
            if (cards.isNotEmpty)
              LayoutBuilder(
                builder: (context, constraints) {
                  final payments = PayrollAction(
                    Icons.receipt_long_outlined,
                    'Выплаты сотрудника',
                    () => onVisit(PayrollPaymentsScreen(userId: userId)),
                    hint: 'Статусы, документы и возвраты',
                  );
                  if (!scope.report) return payments;
                  final report = PayrollAction(
                    Icons.bar_chart_rounded,
                    'Персональный отчёт',
                    () => onVisit(_Report(data: data, userId: userId)),
                    hint: 'Сверка за выбранные даты',
                  );
                  return constraints.maxWidth >=
                          MediaQuery.textScalerOf(context).scale(14) * 40
                      ? Row(
                          spacing: 12,
                          children: [
                            Expanded(child: payments),
                            Expanded(child: report),
                          ],
                        )
                      : Column(spacing: 12, children: [payments, report]);
                },
              ),
          ],
          highlight: true,
          spacing: 9,
        ),
        for (final c in cards) _contract(context, c),
      ],
    );
  }

  Widget _contract(BuildContext context, _Row c) {
    final scope = data.scope;
    final terms = _rows(c['terms']);
    final periods = _rows(c['periods']);
    final forecast = _rows(c['forecast']);
    final grossPending = c['expected_gross_cents'] as int? ?? 0;
    final accruals = _rows(c['accruals']);
    final ended =
        c['ends_on'] != null && data.today.compareTo(c['ends_on']) > 0;
    final months =
        {
            ...periods,
            ...accruals,
          }.map((r) => r['month'] as String).toSet().toList()
          ..sort((a, b) => b.compareTo(a));
    return _Panel([
      PayrollHeading(
        Icons.description_outlined,
        _contractLabel(c),
        large: true,
      ),
      if (scope.report) ...[
        Text(
          '${ended ? 'Завершён · ' : ''}${_day(c['starts_on'])} – ${c['ends_on'] == null ? 'бессрочно' : _day(c['ends_on'])}',
        ),
        if (c['end_reason'] != null) Text(c['end_reason']),
        if (c['subject']?.isNotEmpty == true) Text(c['subject']),
        Text(
          '${_directions[c['direction']]} · ${c['workplace']} · бухгалтер № ${c['accountant_id']}',
        ),
        Text(
          'Учёт с ${_day(c['tracking_from'])}${c['account_id'] == null ? '' : ' · источник № ${c['account_id']}'}',
        ),
        if (c['allow_advance'] == true)
          const Text('Предоплата разрешена договором'),
      ],
      _Totals({
        'Осталось выплатить': c['debt_cents'],
        'Подготовлено': c['reserved_cents'],
        'Доступно': c['available_cents'],
        if (scope.report) ...{
          if (grossPending > 0) 'Ждёт расчёта до удержаний': grossPending,
          if (c['expected_cents'] > grossPending)
            'Ждёт подтверждения к выплате': c['expected_cents'] - grossPending,
          if (c['advance_cents'] > 0) 'Предоплата к зачёту': c['advance_cents'],
          'Выплачено': c['paid_cents'],
          'Просрочено': c['overdue_cents'],
          if (c['overpaid_cents'] > 0)
            'Переплата на проверку': c['overpaid_cents'],
          if (c['next_due_on'] != null)
            'К ${_day(c['next_due_on'])}': c['next_due_cents'],
        },
      }),
      if (scope.report) ...[
        PayrollAction(
          Icons.account_balance_outlined,
          'Удержания и взносы',
          () => onVisit(_Register(scope, c)),
          hint: 'Потребность по ведомости, сроки и платежи организации',
        ),
        _Settlement(data, c, onVisit: onVisit),
      ],
      if (scope.prepare &&
          (c['available_cents'] > 0 || c['allow_advance'] == true)) ...[
        FilledButton.icon(
          onPressed: () => onVisit(
            PayrollPaymentsScreen(userId: userId, contractId: c['id']),
          ),
          icon: const Icon(Icons.payments_outlined),
          label: Text(scope.pay ? 'Выплатить' : 'Подготовить выплату'),
        ),
        Text(
          scope.pay
              ? 'Сначала проверьте распределение. Факт выдачи подтверждается отдельно.'
              : 'Вы подготовите ведомость. Исполнение подтвердит сотрудник с правом выдачи.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ] else if (scope.prepare && c['reserved_cents'] > 0)
        const PayrollNote(
          'Вся доступная сумма уже в ведомости. Проверьте её в выплатах сотрудника.',
        ),
      if (scope.manage)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final change in [
              if (!ended) _Change.terms,
              if (!ended) _Change.exceptions,
              if (c['starts_on']
                          .substring(0, 7)
                          .compareTo(c['tracking_from'].substring(0, 7)) <
                      0 &&
                  data.today.compareTo(c['tracking_from']) >= 0)
                _Change.opening,
              if (!ended && c['ends_on'] != data.today) _Change.end,
            ])
              Tooltip(
                message: change.hint,
                child: OutlinedButton.icon(
                  onPressed: () => onVisit(
                    change == _Change.end
                        ? _ReviewPage(data, c)
                        : _changeForm(data, c, change),
                  ),
                  icon: Icon(change.icon, size: 18),
                  label: Text(change.title),
                ),
              ),
          ],
        ),
      if (scope.report) ...[
        ExpansionTile(
          key: PageStorageKey('terms-${c['id']}'),
          tilePadding: EdgeInsets.zero,
          leading: const Icon(Icons.history_rounded),
          title: const Text('История условий'),
          children: [
            for (final term in terms.reversed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'С ${_day(term['effective_on'])} · ${term['source']}',
                ),
                subtitle: Text(
                  [
                    '${c['kind'] == 'staff' ? 'Оклад' : 'Вознаграждение'} ${formatMoney(term['gross_cents'])}',
                    if (term['net_cents'] == null)
                      'К выплате по подтверждённому расчёту'
                    else
                      'К выплате ${formatMoney(term['net_cents'])}',
                    if (c['kind'] == 'staff') ...[
                      if (term['first_cents'] != null)
                        'Первая часть ${formatMoney(term['first_cents'])}',
                      'Первая часть по ${term['first_end_day']}-е число. Выплаты ${term['first_pay_day']}-го и ${term['final_pay_day']}-го следующего месяца',
                      for (final field in ['holidays', 'workdays'])
                        if ((term[field] as List?)?.isNotEmpty == true)
                          '${field == 'holidays' ? 'Выходные' : 'Рабочие'} · ${(term[field] as List).cast<String>().map(_day).join(', ')}',
                    ] else
                      '${term['mode'] == 'act' ? 'По акту' : 'Начисление ${term['accrual_day']}-го числа'} · дней до оплаты ${term['due_days']}',
                  ].join('\n'),
                ),
              ),
            for (final exception in _rows(c['exceptions']))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${exception['kind'] == 'pause' ? 'Пауза' : 'Проверка'} · ${exception['reason']}',
                ),
                subtitle: Text(
                  '${_day(exception['starts_on'])} – ${_day(exception['ends_on'])}',
                ),
              ),
          ],
        ),
        if (months.isNotEmpty)
          PayrollHeading(
            Icons.calendar_month_outlined,
            'Начисления по месяцам',
            hint: scope.manage
                ? 'Откройте месяц для проверки сумм и оснований.'
                : 'В каждом месяце видны расчёт и остаток.',
          ),
        for (final month in months)
          _periodMonth(
            c,
            month,
            periods.where((p) => p['month'] == month).toList(),
            accruals.where((a) => a['month'] == month).toList(),
          ),
        if (forecast.isNotEmpty) ...[
          const PayrollHeading(
            Icons.schedule_rounded,
            'Прогноз · в долг не включён',
          ),
          for (final item in forecast)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${_parts[item['part']]} · ${_day(item['starts_on'])} – ${_day(item['ends_on'])}',
              ),
              subtitle: Text(
                [
                  if (item['gross_only'] == true && item['expected_cents'] == 0)
                    'Сумма к выдаче ещё не определена'
                  else
                    '${item['gross_only'] == true ? 'До удержаний' : 'Ожидается к выплате'} ${formatMoney(item['expected_cents'])}',
                  'Начисление ${_day(item['accrued_on'])} · срок ${item['due_on'] == null ? 'после приёмки' : _day(item['due_on'])}',
                  item['reason'],
                ].join('\n'),
              ),
            ),
        ] else if (months.isEmpty)
          const Text('Начислений пока нет'),
      ],
    ]);
  }

  Widget _periodMonth(
    _Row c,
    String month,
    List<_Row> periods,
    List<_Row> accruals,
  ) {
    final waiting = periods
        .where(
          (p) => const {'partial', 'waiting', 'closed'}.contains(p['status']),
        )
        .toList();
    final confirmed = accruals.where((a) => a['part'] != 'advance');
    return ExpansionTile(
      key: PageStorageKey('payroll-${c['id']}-$month'),
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      initiallyExpanded: waiting.isNotEmpty,
      title: Text(
        '${_month(month)} · ${formatMoney(_sum(confirmed, 'net_cents'))} к выплате',
      ),
      subtitle: Text(
        [
          if (waiting.isNotEmpty) 'Нужна проверка · ${waiting.length}',
          for (final a in confirmed)
            '${_parts[a['part']]} до ${_day(a['due_on'])}',
          if (confirmed.isEmpty) 'Нет подтверждённых начислений',
        ].join('\n'),
      ),
      children: [
        for (final period in periods) ...[
          _period(
            data,
            c,
            period,
            accruals,
            onVisit: onVisit,
            onRefresh: onRefresh,
          ),
          const Divider(),
        ],
        for (final a in accruals) ...[_accrual(c, a), const Divider()],
      ],
    );
  }

  Widget _accrual(_Row c, _Row a) {
    final advance = a['part'] == 'advance';
    final net = a['net_cents'] as int;
    final paid = a['paid_cents'] as int;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(
          '${_parts[a['part']]}${a['stage']?.isNotEmpty == true ? ' · этап ${a['stage']}' : ''}',
        ),
        Text('Основание ${_day(a['accrued_on'])} · ${a['basis']}'),
        if (a['part'] == 'act') ...[
          Text('Стороны · ${a['parties']}'),
          Text('Результат · ${a['result']}'),
          if (a['signed'] == true) const Text('Подписи проверены'),
        ],
        if (a['part'] == 'final' && a['gross_cents'] != null)
          const Text(
            'Начислено до удержаний и удержания указаны за весь месяц. К выплате за вторую часть учтён остаток.',
          ),
        if (!advance) Text('Срок выплаты ${_day(a['due_on'])}'),
        _Totals({
          if (a['gross_cents'] != null) 'До удержаний': a['gross_cents'],
          for (final deduction in (a['deductions'] as Map? ?? {}).entries)
            'Удержано · ${deduction.key}': deduction.value,
          if (!advance) 'К выплате за период': net,
          'Выплачено': paid,
          if (!advance && net >= paid) 'Осталось': net - paid,
          if (!advance && net < paid) 'Переплата': paid - net,
          if (a['reserved_cents'] > 0) 'Подготовлено': a['reserved_cents'],
        }),
        for (final change in _rows(a['adjustments']))
          Text(
            'Поправка ${_day(change['occurred_on'])} · ${formatMoney(change['delta_cents'])} · ${change['basis']}',
          ),
        if (data.scope.manage && !advance)
          OutlinedButton.icon(
            onPressed: () =>
                onVisit(_changeForm(data, c, _Change.adjustments, accrual: a)),
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text('Внести корректировку'),
          ),
      ],
    );
  }
}

Widget _period(
  _Data data,
  _Row c,
  _Row p,
  List<_Row> accruals, {
  required void Function(Widget) onVisit,
  required VoidCallback onRefresh,
}) {
  final act = p['part'] == 'act';
  final pending = const {'waiting', 'partial', 'closed'}.contains(p['status']);
  final used = accruals.map((a) => a['document_id']).toSet();
  final documents = _rows(p['documents']);
  final free = documents.where((d) => !used.contains(d['id'])).toList();
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Text(
        '${_parts[p['part']]} · ${_statuses[p['status']]}${p['automatic'] == true ? ' автоматически' : ''}',
      ),
      Text(
        '${c['kind'] == 'gph' ? 'Период услуг' : 'Период'} ${_day(p['starts_on'])} – ${_day(p['ends_on'])}',
      ),
      if (p['status'] == 'declined' || p['status'] == 'paused')
        Text(p['reason']),
      if (pending) ...[
        if (p['gross_only'] == true) const Text('Прогноз до удержаний'),
        if (p['amount_unknown'] == true)
          const Text('Нужен месячный расчёт с учётом первой части')
        else
          Text('Ожидается ${formatMoney(p['remaining_cents'])}'),
        Text(
          'Дата основания ${_day(p['accrued_on'])} · срок оплаты ${_day(p['due_on'])}',
        ),
        Text(p['reason']),
        for (final segment in _rows(p['segments']))
          Text(
            '${_day(segment['starts_on'])} – ${_day(segment['ends_on'])} · ставка ${formatMoney(segment['gross_cents'])}',
          ),
      ],
      for (final d in documents)
        TextButton.icon(
          onPressed: () => onVisit(_Document(data.scope.api, d)),
          icon: const Icon(Icons.description_outlined),
          label: Text(d['filename']),
        ),
      if (pending && data.scope.manage) ...[
        if (act && free.isEmpty)
          const PayrollNote(
            'Приложите подписанный акт. После загрузки можно принять этап и начислить вознаграждение.',
            icon: Icons.attach_file_rounded,
          ),
        if (act) _Upload(data.scope.api, p['id'], onRefresh),
        if (!act || free.isNotEmpty)
          FilledButton.tonalIcon(
            onPressed: () => onVisit(_confirmation(data, c, p, accruals, free)),
            icon: Icon(
              act ? Icons.fact_check_outlined : Icons.calculate_outlined,
            ),
            label: Text(act ? 'Принять этап' : 'Подтвердить расчёт'),
          ),
        if (act)
          OutlinedButton.icon(
            onPressed: () => onVisit(_decline(data, c, p)),
            icon: const Icon(Icons.block_outlined, size: 18),
            label: const Text('Отказаться от приёмки остатка'),
          ),
      ],
    ],
  );
}
