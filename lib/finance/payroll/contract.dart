part of 'screens.dart';

class _NewContract extends StatefulWidget {
  const _NewContract(this.data, this.person);
  final _Data data;
  final _Row person;

  @override
  State<_NewContract> createState() => _NewContractState();
}

class _NewContractState extends State<_NewContract>
    with
        FinanceLiveState<_NewContract>,
        _PayrollRead<_NewContract, List<dynamic>> {
  @override
  Future<List<dynamic>> _load() {
    final api = widget.data.scope.api;
    return Future.wait([
      api.get('/payroll/accountants'),
      api.get('/accounts'),
      api.get('/context'),
    ]);
  }

  Future<bool> _fresh(List<dynamic> previous, int id) async {
    final data = widget.data;
    final api = data.scope.api;
    final results = await Future.wait([
      _load(),
      api.get('/payroll/cards', query: {'user_id': id}),
    ]);
    final current = results[0] as List<dynamic>;
    final cards = _rows(results[1]['contracts']);
    Map<int, String> accountants(List<dynamic> options) => {
      for (final row in _rows(options[0]['eligible'])) row['id']: _person(row),
    };
    Map<int, Object> accounts(List<dynamic> options) => {
      for (final row in _rows(options[1]))
        if (row['active'] == true &&
            const {'cash', 'bank'}.contains(row['kind']))
          row['id']: (row['name'], row['kind']),
    };
    Map<int, Object> contracts(List<_Row> rows) => {
      for (final row in rows)
        row['id']: (row['number'], row['starts_on'], row['ends_on']),
    };
    return current[2]['organization_id'] == previous[2]['organization_id'] &&
        mapEquals(accountants(current), accountants(previous)) &&
        mapEquals(accounts(current), accounts(previous)) &&
        mapEquals(contracts(cards), contracts(data.contractsFor(id)));
  }

  @override
  Widget build(BuildContext context) {
    final api = widget.data.scope.api;
    final result = _result;
    watchFinance(api, () async {
      if (_result == null || _rows(_result![0]['eligible']).isEmpty) {
        await _refresh();
      }
    });
    if (result == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Новый договор')),
        body: _readState(api),
      );
    }
    final eligible = {
      for (final row in _rows(result[0]['eligible']))
        row['id'] as int: _person(row),
    };
    if (eligible.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Новый договор')),
        body: ListView(
          children: [
            FinanceSyncBar(
              api: api,
              keys: const ['/payroll/accountants', '/accounts', '/context'],
            ),
            const Text('Нет действующих бухгалтеров с правом ведения расчётов'),
          ],
        ),
      );
    }
    final person = widget.person;
    final data = widget.data;
    final month = '${data.today.substring(0, 7)}-01';
    final userId = person['user_id'] ?? person['id'];
    return _Editor(
      api: data.scope.api,
      readKeys: [data.readKey, '/payroll/accountants', '/accounts', '/context'],
      onlineOnly: true,
      checkFresh: () => _fresh(result, userId),
      title: 'Новый договор',
      action: 'Проверить расчёт',
      today: data.today,
      initial: {
        ..._termDefaults(null),
        'kind': 'staff',
        'direction': 'uk',
        if (eligible.length == 1) 'accountant_id': eligible.keys.single,
        'account_id': 0,
        'starts_on': month,
        'tracking_from': month,
      },
      fields: (e) {
        final staff = e.value('kind') == 'staff';
        return [
          PayrollHeading(
            Icons.person_outline_rounded,
            _person(person),
            large: true,
            hint:
                'Организация № ${result[2]['organization_id']} · ${result[2]['timezone']}',
          ),
          const PayrollHeading(
            Icons.description_outlined,
            'Договор и даты',
            hint:
                'Штат оплачивается по частям. Для ГПХ выберите календарь или приёмку по акту.',
          ),
          e.choice('kind', 'Вид договора', {'staff': 'Штат', 'gph': 'ГПХ'}),
          e.input(
            'number',
            'Номер договора',
            hint: 'Как в подписанном документе',
          ),
          e.date('starts_on', 'Начало договора'),
          e.date('ends_on', 'Окончание договора', optional: true),
          e.date('tracking_from', 'Начало учёта'),
          const PayrollNote(
            'С даты начала учёта программа считает выплаты. Старый долг внесите отдельно после сохранения.',
          ),
          const PayrollHeading(Icons.badge_outlined, 'Место работы и доступ'),
          e.choice('direction', 'Направление', _directions),
          e.input('workplace', 'Место работы или подразделение'),
          if (!staff) e.input('subject', 'Предмет договора'),
          e.choice<int>('accountant_id', 'Ответственный бухгалтер', eligible),
          const Text(
            'Выбранный бухгалтер получит доступ к договору и расчётам сотрудника.',
          ),
          e.choice<int>('account_id', 'Предпочтительный источник', {
            0: 'Выбрать при выплате',
            for (final row in _rows(result[1]))
              if (row['active'] == true &&
                  const {'cash', 'bank'}.contains(row['kind']))
                row['id']: row['name'],
          }),
          ..._termFields(e, staff, creating: true),
        ];
      },
      submit: (e) async {
        final staff = e.value('kind') == 'staff';
        if (!eligible.containsKey(e.values['accountant_id'])) {
          throw const _InputError('Выберите ответственного бухгалтера');
        }
        if (e.value('ends_on').isNotEmpty &&
            e.value('ends_on').compareTo(e.value('starts_on')) < 0) {
          throw const _InputError('Окончание договора раньше начала');
        }
        final body = <String, dynamic>{
          'user_id': userId,
          'kind': e.value('kind'),
          'number': e.value('number'),
          'direction': e.value('direction'),
          'workplace': e.value('workplace'),
          if (!staff) 'subject': e.value('subject'),
          'starts_on': e.value('starts_on'),
          'ends_on': e.values['ends_on'],
          'tracking_from': e.value('tracking_from'),
          'accountant_id': e.number('accountant_id'),
          if (e.number('account_id') != 0) 'account_id': e.number('account_id'),
          'allow_advance':
              !staff &&
              e.value('mode') == 'act' &&
              e.values['fixed'] == true &&
              e.values['allow_advance'] == true,
          'terms': _terms(e, staff),
        };
        final api = data.scope.api;
        final _Row preview = await api.post('/payroll/contracts/preview', body);
        if (!e.mounted) return false;
        final accepted = await _ask(
          e.context,
          'Проверка условий',
          [
            Text('${preview['name']} · № $userId'),
            Text(_contractLabel(body)),
            Text(
              'Ответственный бухгалтер · ${eligible[body['accountant_id']]}',
            ),
            Text(
              'Учёт с ${_day(body['tracking_from'])} · ${e.value('source')}',
            ),
            if (preview['overlap'] == true)
              const Text(
                'У сотрудника уже есть договор на эти даты. Новый договор будет учитываться отдельно.',
              ),
            if (_rows(preview['periods']).isEmpty)
              const Text(
                'В пределах договора нет периодов для автоматического расчёта.',
              ),
            for (final p in _rows(preview['periods']))
              Text(
                '${_parts[p['part']]} · ${_day(p['starts_on'])} – ${_day(p['ends_on'])}\n'
                'Ожидается ${formatMoney(p['expected_cents'])}\n'
                'Начисление ${_day(p['accrued_on'])} · срок ${_day(p['due_on'])}\n'
                '${p['reason']}',
              ),
          ],
          'Подтвердить условия',
          onlineApi: api,
        );
        if (!e.mounted || !accepted || !await e.ensureFresh()) return false;
        await api.post('/payroll/contracts', body);
        return true;
      },
    );
  }
}

_Row _termDefaults(_Row? version) => {
  'fixed': version?['net_cents'] != null,
  for (final field in ['gross_cents', 'net_cents', 'first_cents'])
    if (version?[field] != null) field: _rubles(version![field]),
  'first_end_day': version?['first_end_day'] ?? 15,
  'first_pay_day': version?['first_pay_day'] ?? 25,
  'final_pay_day': version?['final_pay_day'] ?? 10,
  'mode': version?['mode'] ?? 'calendar',
  'accrual_day': version?['accrual_day'] ?? 31,
  'due_days': version?['due_days'] ?? 5,
  for (final field in ['holidays', 'workdays'])
    field: List<String>.from(version?[field] ?? const []),
};

List<Widget> _termFields(
  _EditorState e,
  bool staff, {
  bool creating = false,
}) => [
  const PayrollHeading(
    Icons.account_balance_wallet_outlined,
    'Суммы за месяц',
    hint: 'Сверяйте значения с расчётным документом. Все суммы в рублях.',
  ),
  e.input(
    'gross_cents',
    staff ? 'Оклад за месяц' : 'Вознаграждение за месяц',
    cash: true,
    hint: 'До удержаний',
  ),
  e.toggle('fixed', 'Сумма к выдаче подтверждена внешним расчётом'),
  if (e.values['fixed'] == true) ...[
    e.input('net_cents', 'К выплате за полный месяц', cash: true),
    if (staff)
      e.input(
        'first_cents',
        'Первая часть к выдаче',
        cash: true,
        hint: 'Входит в сумму за полный месяц',
      ),
  ] else
    const Text('До подтверждения суммы бухгалтером это только прогноз.'),
  e.input(
    'source',
    'Основание или источник подтверждения',
    hint: staff
        ? 'Например, номер расчётной ведомости'
        : 'Например, пункт договора об оплате',
  ),
  if (staff) ...[
    const PayrollHeading(
      Icons.date_range_rounded,
      'График выплат',
      hint:
          'Укажите числа месяца. Отдельно задайте границу первой части и день её выплаты.',
    ),
    e.input('first_end_day', 'Последний день первой части', min: 1, max: 27),
    e.input('first_pay_day', 'День первой выплаты', min: 1, max: 31),
    e.input(
      'final_pay_day',
      'День выплаты в следующем месяце',
      min: 1,
      max: 15,
    ),
    const PayrollNote(
      'Суббота и воскресенье считаются выходными. Срок выплаты переносится на предыдущий рабочий день.',
    ),
    _calendarDays(e, 'holidays', 'Праздничные и нерабочие дни'),
    _calendarDays(e, 'workdays', 'Дополнительные рабочие дни'),
  ] else ...[
    const PayrollHeading(
      Icons.event_available_outlined,
      'Когда начислять',
      hint: 'По акту начисление появится после приёмки каждого этапа.',
    ),
    e.choice('mode', 'Основание выплаты', {
      'calendar': 'По календарю',
      'act': 'Подписанный акт',
    }),
    if (e.value('mode') == 'calendar')
      e.input(
        'accrual_day',
        'День начисления',
        min: 1,
        max: 31,
        hint: '31 означает последний день месяца',
      ),
    e.input(
      'due_days',
      'Дней до оплаты',
      min: 0,
      max: 366,
      hint: e.value('mode') == 'act' ? 'От даты приёмки' : 'От даты начисления',
    ),
    if (creating && e.value('mode') == 'act' && e.values['fixed'] == true)
      e.toggle('allow_advance', 'Договор разрешает предоплату'),
  ],
];

Widget _calendarDays(_EditorState e, String field, String label) {
  final days = e.values[field] as List<String>;
  return Wrap(
    spacing: 6,
    runSpacing: 8,
    children: [
      OutlinedButton.icon(
        icon: const Icon(Icons.add),
        label: Text(label),
        onPressed: () async {
          final day = await _pickDate(e.context, e.widget.today);
          if (!e.mounted || day == null || days.contains(day)) return;
          e.change(field, [...days, day]..sort());
        },
      ),
      for (final day in days)
        InputChip(
          label: Text(_day(day)),
          onDeleted: () => e.change(field, [...days]..remove(day)),
        ),
    ],
  );
}

_Row _terms(_EditorState e, bool staff) {
  final fixed = e.values['fixed'] == true;
  if (fixed && e.money('net_cents')! > e.money('gross_cents')!) {
    throw const _InputError('К выплате указано больше начисленного');
  }
  if (staff) {
    if (fixed && e.money('first_cents')! >= e.money('net_cents')!) {
      throw const _InputError('Первая часть должна быть меньше итога месяца');
    }
    final interval = e.number('first_pay_day') - e.number('first_end_day');
    if (interval < 0 || interval > 15) {
      throw const _InputError(
        'Первая выплата должна быть в пределах 15 дней после первой части',
      );
    }
    final holidays = e.values['holidays'] as List<String>;
    if (holidays.any((e.values['workdays'] as List<String>).contains)) {
      throw const _InputError('Рабочий день совпадает с выходным');
    }
  }
  return {
    'gross_cents': e.money('gross_cents'),
    'source': e.value('source'),
    if (fixed) 'net_cents': e.money('net_cents'),
    if (staff) ...{
      if (fixed) 'first_cents': e.money('first_cents'),
      'first_end_day': e.number('first_end_day'),
      'first_pay_day': e.number('first_pay_day'),
      'final_pay_day': e.number('final_pay_day'),
      'holidays': e.values['holidays'],
      'workdays': e.values['workdays'],
    } else ...{
      'mode': e.value('mode'),
      if (e.value('mode') == 'calendar') 'accrual_day': e.number('accrual_day'),
      'due_days': e.number('due_days'),
    },
  };
}

enum _Change {
  terms(
    'Изменить условия',
    Icons.edit_calendar_outlined,
    'Выберите дату начала новых условий. История расчётов сохранится.',
  ),
  exceptions(
    'Отклонение или пауза',
    Icons.pause_circle_outline_rounded,
    'Пауза останавливает расчёт за выбранные дни. Для ручной проверки выберите «Запросить расчёт».',
  ),
  opening(
    'Внести начальный долг',
    Icons.history_rounded,
    'Перенесите остаток за один месяц до начала учёта. Укажите исходный срок и документ.',
  ),
  end(
    'Завершить договор',
    Icons.event_busy_outlined,
    'Сверьте остаток и открытые выплаты. После последнего дня новые периоды не создаются.',
  ),
  adjustments(
    'Корректировка начисления',
    Icons.edit_note_rounded,
    'Выберите увеличение или уменьшение. Введите только разницу и укажите документ.',
  );

  const _Change(this.title, this.icon, this.hint);
  final String title, hint;
  final IconData icon;
}

Widget _changeForm(
  _Data data,
  _Row c,
  _Change command, {
  _Row? accrual,
  _Row? draft,
  void Function(Widget)? onVisit,
}) {
  final today = DateTime.parse(data.today);
  final tracking = DateTime.parse(c['tracking_from']);
  final previous = _rows(c['terms']).lastOrNull;
  final staff = c['kind'] == 'staff';
  final onlineOnly =
      command == _Change.opening || command == _Change.adjustments;
  return _Editor(
    api: data.scope.api,
    readKeys: [data.readKey],
    onlineOnly: onlineOnly,
    checkFresh: () => _currentContract(
      data,
      c,
      accrual: accrual,
      settlement: command == _Change.end,
    ),
    title: command.title,
    action: 'Проверить и сохранить',
    today: data.today,
    initial: {
      if (command == _Change.terms) ..._termDefaults(previous),
      'effective_on': _iso(DateTime(today.year, today.month + 1)),
      'kind': 'review',
      'starts_on': data.today,
      'ends_on': data.today,
      'month': _iso(DateTime(tracking.year, tracking.month - 1)),
      'due_on': _iso(DateTime(tracking.year, tracking.month, 0)),
      'sign': -1,
      ...?draft,
    },
    fields: (e) => [
      PayrollHeading(
        command.icon,
        '${_person(c)} · ${_contractLabel(c)}',
        hint: command.hint,
      ),
      if (command == _Change.terms) ...[
        e.date('effective_on', 'Действуют с'),
        const Text('Смена условий внутри месяца потребует проверки расчёта.'),
        ..._termFields(e, staff),
      ],
      if (command == _Change.exceptions) ...[
        e.choice('kind', 'Действие', {
          'review': 'Запросить расчёт',
          'pause': 'Приостановить',
        }),
        e.date('starts_on', 'Начало'),
      ],
      if (command == _Change.exceptions || command == _Change.end) ...[
        e.date('ends_on', 'Последний день'),
        e.input('reason', 'Причина'),
      ],
      if (command == _Change.end &&
          draft?['review_version'] != null &&
          draft?['review_version'] != c['version'])
        const Text(
          'Версия договора изменилась. Сверьте обновлённые суммы перед завершением.',
        ),
      if (command == _Change.end)
        _Settlement(
          data,
          c,
          closing: true,
          onVisit: (page) {
            draft!.addAll({
              'review_version': c['version'],
              'ends_on': e.value('ends_on'),
              'reason': e.value('reason'),
            });
            onVisit!(page);
          },
        ),
      if (command == _Change.opening) ...[
        Text(
          'Долг до начала учёта ${_day(c['tracking_from'])}. Расход при переносе не создаётся.',
        ),
        e.date('month', 'Месяц долга', month: true),
        e.date('due_on', 'Исходный срок выплаты'),
        e.input('net_cents', 'Остаток к выплате', cash: true),
        e.input('basis', 'Подтверждающий документ'),
      ],
      if (command == _Change.adjustments) ...[
        Text(
          '${_month(accrual!['month'])} · к выплате ${formatMoney(accrual['net_cents'])}',
        ),
        e.choice('sign', 'Изменение', {-1: 'Уменьшить', 1: 'Увеличить'}),
        e.input('delta_cents', 'Сумма изменения', cash: true),
        e.input('basis', 'Документ и обоснование'),
      ],
    ],
    submit: (e) async {
      final delta = (e.money('delta_cents') ?? 0) * e.number('sign');
      final body = {
        'version': c['version'],
        if (command == _Change.terms) ...{
          'effective_on': e.value('effective_on'),
          ..._terms(e, staff),
        },
        if (command == _Change.exceptions) ...{
          'starts_on': e.value('starts_on'),
          'kind': e.value('kind'),
        },
        if (command == _Change.exceptions || command == _Change.end) ...{
          'ends_on': e.value('ends_on'),
          'reason': e.value('reason'),
        },
        if (command == _Change.opening) ...{
          'month': e.value('month'),
          'due_on': e.value('due_on'),
          'net_cents': e.money('net_cents'),
          'basis': e.value('basis'),
        },
        if (command == _Change.adjustments) ...{
          'accrual_id': accrual!['id'],
          'accrual_version': accrual['version'],
          'delta_cents': delta,
          'basis': e.value('basis'),
        },
      };
      final ok = await _ask(
        e.context,
        command.title,
        [
          Text('${_person(c)} · ${_contractLabel(c)}'),
          Text(switch (command) {
            _Change.terms =>
              'С ${_day(body['effective_on'])} · ${formatMoney(body['gross_cents'])} за месяц',
            _Change.end =>
              'Последний день ${_day(body['ends_on'])} · ${body['reason']}. Долг по договору ${formatMoney(c['debt_cents'])}. Выплаты и приёмку можно завершить позднее.',
            _Change.exceptions =>
              '${_day(body['starts_on'])} – ${_day(body['ends_on'])} · ${body['reason']}',
            _Change.adjustments =>
              'Изменение ${formatMoney(delta)} · ${body['basis']}',
            _Change.opening =>
              '${_month(body['month'])} · ${formatMoney(body['net_cents'])} · ${body['basis']}',
          }),
        ],
        'Сохранить',
        onlineApi: onlineOnly ? data.scope.api : null,
      );
      if (!ok || !e.mounted || !await e.ensureFresh()) return false;
      await data.scope.api.post(
        '/payroll/contracts/${c['id']}/${command.name}',
        body,
      );
      return true;
    },
  );
}
