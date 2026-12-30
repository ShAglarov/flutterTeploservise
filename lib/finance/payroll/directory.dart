part of 'screens.dart';

class _Data {
  _Data(this.scope, _Row result, {int? userId})
    : readKey = financeReadKey('/payroll/cards', query: {'user_id': ?userId}),
      cards = _rows(result['contracts']),
      unconfigured = scope.manage ? _rows(result['unconfigured']) : const [],
      myActs = _rows(result['my_acts']),
      today = result['today'],
      lastRun = result['last_run'] ?? const {};

  final _Workspace scope;
  final List<_Row> cards, unconfigured, myActs;
  final String today, readKey;
  final _Row lastRun;

  List<_Row> contractsFor(int id) =>
      cards.where((c) => c['user_id'] == id).toList();
}

class _Directory extends StatefulWidget {
  const _Directory({required this.scope, this.userId, this.onExit});
  final _Workspace scope;
  final int? userId;
  final VoidCallback? onExit;

  @override
  State<_Directory> createState() => _DirectoryState();
}

enum _Filter {
  all('Все'),
  due('Сегодня и завтра'),
  late('Просрочено'),
  act('Нужен акт'),
  review('Нужен расчёт'),
  closed('Закрытый период'),
  ended('Завершены с долгом'),
  empty('Без настроенных условий');

  const _Filter(this.label);
  final String label;

  bool matches(_Row c, String today) {
    final due = c['next_due_on'] as String?;
    final end = c['ends_on'] as String?;
    final periods = _rows(c['periods']);
    return switch (this) {
      all => true,
      _Filter.due =>
        due != null &&
            due.compareTo(today) >= 0 &&
            DateTime.parse(
                  '${due}T00:00Z',
                ).difference(DateTime.parse('${today}T00:00Z')).inDays <=
                1,
      late => c['overdue_cents'] > 0,
      act || review => periods.any(
        (p) =>
            (p['status'] == 'waiting' || p['status'] == 'partial') &&
            (p['part'] == 'act') == (this == act),
      ),
      closed => periods.any((p) => p['status'] == 'closed'),
      ended => end != null && end.compareTo(today) < 0 && c['debt_cents'] > 0,
      empty => false,
    };
  }
}

class _DirectoryState extends State<_Directory>
    with FinanceLiveState<_Directory>, _PayrollRead<_Directory, _Data> {
  final _search = TextEditingController();
  String? _runField;
  bool _running = false;
  bool _covered = false;
  bool _deferred = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  _Filter _filter = _Filter.all;
  int? _selected;

  _Workspace get _scope => widget.scope;

  @override
  Future<_Data> _load() async {
    final json = await _scope.api.get(
      '/payroll/cards',
      query: {if (widget.userId != null) 'user_id': widget.userId},
    );
    if (!mounted) throw StateError('Закрыт раздел расчётов');
    return _Data(_scope, json, userId: widget.userId);
  }

  Future<void> _run() async {
    if (_running || _loading || _unavailable(_scope.api, [?_result?.readKey])) {
      return;
    }
    setState(() => _running = true);
    try {
      await _scope.api.post('/payroll/run', {});
    } catch (error) {
      if (mounted) _message(context, financeError(error));
    } finally {
      if (mounted) {
        setState(() => _running = false);
        await _refresh();
      }
    }
  }

  Future<void> _visit(Widget page) async {
    _covered = true;
    try {
      await _open<void>(context, page);
    } finally {
      _covered = false;
      _deferred = false;
      if (mounted) await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = ModalRoute.isCurrentOf(context) != false;
    if (visible && _deferred && !_covered && !_running) {
      _deferred = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_covered && !_running && !_loading) _refresh();
      });
    }
    watchFinance(_scope.api, () async {
      // Both paths perform a fresh read as soon as they complete.
      if (_covered || _running) return;
      _deferred = !visible;
      if (visible) await _refresh();
    });
    final data = _result;
    return Scaffold(
      appBar: AppBar(
        leading: widget.onExit == null
            ? null
            : BackButton(onPressed: widget.onExit),
        title: Text(
          widget.userId == null ? 'Расчёты с сотрудниками' : 'Условия оплаты',
        ),
        actions: [
          IconButton(
            tooltip: 'Обновить данные без начисления',
            onPressed: _loading || _running ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: data == null
            ? _readState(_scope.api)
            : widget.userId != null
            ? _employee(data, widget.userId!)
            : LayoutBuilder(
                builder: (context, constraints) =>
                    _directory(data, constraints.maxWidth >= 940),
              ),
      ),
    );
  }

  Widget _employee(_Data data, int id) => _Employee(
    key: ValueKey(id),
    data: data,
    userId: id,
    standalone: widget.userId != null,
    onVisit: _visit,
    onRefresh: _refresh,
  );

  Widget _directory(_Data data, bool split) {
    final matches = <int, _Row>{};
    final grouped = <int, List<_Row>>{};
    final query = _search.text.toLowerCase().trim();
    final runIds = (data.lastRun['${_runField}_ids'] as List? ?? const [])
        .toSet();
    bool contains(_Row row) =>
        [
          row['name'],
          row['position'],
          row['id'],
          row['user_id'],
          row['number'],
          if (_scope.report) row['workplace'],
        ].whereType<Object>().any(
          (v) => v.toString().toLowerCase().contains(query),
        );
    for (final c in data.cards) {
      final id = c['user_id'] as int;
      (grouped[id] ??= []).add(c);
      if ((_runField == null || runIds.contains(c['id'])) &&
          _filter.matches(c, data.today) &&
          contains(c)) {
        matches[id] = c;
      }
    }
    if (_runField == null &&
        (_filter == _Filter.empty || _filter == _Filter.all)) {
      for (final person in data.unconfigured.where(contains)) {
        matches[person['id']] = person;
      }
    }
    final ids = matches.keys.toList()
      ..sort((a, b) {
        final comparison = (matches[a]!['name'] as String).compareTo(
          matches[b]!['name'],
        );
        return comparison == 0 ? a.compareTo(b) : comparison;
      });
    final selected = ids.contains(_selected) ? _selected : ids.firstOrNull;
    final list = ListView.builder(
      key: const PageStorageKey('payroll-directory'),
      padding: const EdgeInsets.all(14),
      itemCount: ids.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _header(data, ids.length, split);
        final id = ids[index - 1];
        final row = matches[id]!;
        final contracts = grouped[id] ?? const <_Row>[];
        final overdue = _sum(contracts, 'overdue_cents');
        final debt = _sum(contracts, 'debt_cents');
        return Card(
          margin: const EdgeInsets.only(bottom: 9),
          elevation: 0,
          color: split && id == selected
              ? Color.alphaBlend(
                  AppTheme.accent(context).withAlpha(30),
                  Theme.of(context).colorScheme.surface,
                )
              : Theme.of(context).colorScheme.surface,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 6,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
            ),
            leading: MediaQuery.textScalerOf(context).scale(16) > 22
                ? null
                : CircleAvatar(
                    radius: 19,
                    backgroundColor: AppTheme.subtleFill(context),
                    child: Icon(
                      contracts.isEmpty
                          ? Icons.person_add_alt_1_outlined
                          : Icons.person_outline_rounded,
                      color: AppTheme.accent(context),
                    ),
                  ),
            title: Text(_person(row)),
            subtitle: Text(
              [
                if (row['position']?.isNotEmpty == true) row['position'],
                if (_scope.report)
                  ...contracts
                      .map((c) => c['workplace'])
                      .whereType<String>()
                      .where((s) => s.isNotEmpty)
                      .toSet(),
                if (contracts.isEmpty)
                  'Без настроенных условий'
                else
                  'Осталось ${formatMoney(debt)}',
                if (overdue > 0) 'Просрочено ${formatMoney(overdue)}',
              ].join(' · '),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              if (split) {
                setState(() => _selected = id);
              } else {
                _visit(_Directory(scope: _scope, userId: id));
              }
            },
          ),
        );
      },
    );
    if (!split) return list;
    return Row(
      children: [
        Expanded(flex: 4, child: list),
        const VerticalDivider(width: 1),
        Expanded(
          flex: 6,
          child: selected == null
              ? const Center(child: Text('Нет подходящих сотрудников'))
              : _employee(data, selected),
        ),
      ],
    );
  }

  Widget _header(_Data data, int count, bool split) {
    final run = data.lastRun;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FinanceSyncBar(api: _scope.api, keys: [data.readKey]),
        if (_scope.source case final source?)
          _Panel([
            PayrollHeading(
              Icons.event_outlined,
              '${source.kind.title} №${source.sourceId}',
            ),
            const Text(
              'Основание из календаря. Для сверки выберите договор и месяц.',
            ),
          ]),
        FinanceGuide(
          topic: 'payroll',
          title: 'Штат и ГПХ',
          hint: _scope.manage
              ? 'Начните с сотрудника и его договора.'
              : 'Найдите сотрудника по имени или номеру.',
          steps: _scope.manage
              ? const [
                  'Для нового сотрудника выберите «Без настроенных условий» и откройте «Настроить оплату».',
                  'Откройте месяц договора. Сверьте расчёт и удержания или приложите подписанный акт ГПХ.',
                  'В договоре откройте «Удержания и взносы». Подтвердите получателей и сроки по ведомости.',
                  'Подготовьте выплату сотруднику. Факт выдачи подтвердите отдельно в разделе «Ведомости и выплаты».',
                ]
              : [
                  'В поиске укажите имя сотрудника или номер договора.',
                  if (_scope.report)
                    'Откройте месяц в карточке, чтобы сверить начисления и удержания.',
                  if (_scope.prepare)
                    'Выберите доступную сумму и проверьте распределение по месяцам перед подготовкой ведомости.',
                  'В разделе «Ведомости и выплаты» откройте строку для проверки статуса и документа.',
                ],
        ),
        _Panel([
          PayrollHeading(
            Icons.account_balance_wallet_outlined,
            'По доступным договорам на ${_day(data.today)}',
          ),
          _Totals({
            'Осталось выплатить': _sum(data.cards, 'debt_cents'),
            'Просрочено': _sum(data.cards, 'overdue_cents'),
            'Начальный долг': _sum(data.cards, 'opening_cents'),
            'Подготовлено': _sum(data.cards, 'reserved_cents'),
          }),
          PayrollAction(
            Icons.receipt_long_outlined,
            'Ведомости и выплаты',
            () => _visit(const PayrollPaymentsScreen()),
          ),
          if (_scope.report)
            PayrollAction(
              Icons.assessment_outlined,
              'Сверка за период',
              () => _visit(_Report(data: data)),
            ),
          if (_scope.manage)
            PayrollAction(
              Icons.manage_accounts_outlined,
              'Передача договоров',
              () => _visit(_Reassign(data)),
            ),
        ], highlight: true),
        for (final act in data.myActs)
          _Panel([
            Text(
              'Требуется акт · ГПХ № ${act['number']} · ${_month(act['month'])}',
            ),
            Text(act['subject']),
            _Upload(_scope.api, act['id'], _refresh),
          ]),
        if (_scope.manage)
          _Panel([
            PayrollHeading(
              Icons.event_available_rounded,
              'Последний расчёт · ${_day(run['date'])}',
              hint: run['checked'] == null
                  ? 'Проверьте пропуски после настройки договоров.'
                  : 'Выберите статус, чтобы найти сотрудников.',
            ),
            if (run['error'] != null)
              Text(
                run['error'],
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (run['checked'] != null)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final item in {
                    'checked': 'Проверено',
                    'automatic': 'Автоматически',
                    if (run['waiting_act'] != null &&
                        run['waiting_calculation'] != null) ...{
                      'waiting_act': 'Ждут акта',
                      'waiting_calculation': 'Требуют расчёта',
                    } else
                      'waiting': 'Ожидают',
                    'closed': 'Проверить закрытый период',
                  }.entries)
                    FilterChip(
                      label: Text('${item.value} ${run[item.key]}'),
                      selected: _runField == item.key,
                      onSelected: (on) => setState(() {
                        _filter = _Filter.all;
                        _runField = on ? item.key : null;
                      }),
                    ),
                ],
              ),
            _withSync(
              _scope.api,
              (_) => Tooltip(
                message:
                    'Проверить все доступные договоры и начислить пропущенные суммы по действующим условиям.',
                child: OutlinedButton.icon(
                  onPressed:
                      !_unavailable(_scope.api, [?_result?.readKey]) &&
                          !_running &&
                          !_loading
                      ? _run
                      : null,
                  icon: const Icon(Icons.event_repeat),
                  label: const Text('Проверить пропущенные периоды'),
                ),
              ),
            ),
          ]),
        TextField(
          controller: _search,
          decoration:
              payrollField(
                'Найти сотрудника',
                icon: Icons.search_rounded,
              ).copyWith(
                hintText: 'Имя, номер или договор',
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Очистить поиск',
                        icon: const Icon(Icons.cancel_rounded),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final filter in _Filter.values)
              if ((_scope.manage || filter != _Filter.empty) &&
                  (_scope.report ||
                      !const {
                        _Filter.act,
                        _Filter.review,
                        _Filter.closed,
                      }.contains(filter)))
                ChoiceChip(
                  label: Text(filter.label),
                  selected: _filter == filter,
                  onSelected: (_) => setState(() {
                    _filter = filter;
                    _runField = null;
                  }),
                ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Сотрудников найдено $count'),
            TextButton(
              onPressed: () => setState(() {
                _search.clear();
                _filter = _Filter.all;
                _runField = null;
              }),
              child: const Text('Сбросить'),
            ),
          ],
        ),
        if (count == 0 && !split)
          PayrollNote(
            _search.text.isNotEmpty ||
                    _filter != _Filter.all ||
                    _runField != null
                ? 'Совпадений нет. Сбросьте фильтры или введите номер сотрудника.'
                : _scope.manage
                ? 'Добавьте сотрудника в разделе «Управление пользователями» и вернитесь к настройке оплаты.'
                : 'Нет доступных договоров. Проверьте назначение ответственного бухгалтера.',
            icon: Icons.person_search_outlined,
          ),
      ],
    );
  }
}

class _Reassign extends StatefulWidget {
  const _Reassign(this.data);
  final _Data data;

  @override
  State<_Reassign> createState() => _ReassignState();
}

class _ReassignState extends State<_Reassign>
    with FinanceLiveState<_Reassign>, _PayrollRead<_Reassign, _Row> {
  FinanceApi get _api => widget.data.scope.api;
  final _draft = <String, dynamic>{};

  @override
  Future<_Row> _load() async => await _api.get('/payroll/accountants');

  Map<int, Object> _snapshot(_Row data, String field) => {
    for (final row in _rows(data[field]))
      row['id']: (row['token'], row['name'], row['count'], row['disabled']),
  };

  Future<bool> _checkFresh(_Row original) async {
    final current = await _load();
    return ['sources', 'eligible'].every(
      (field) =>
          mapEquals(_snapshot(original, field), _snapshot(current, field)),
    );
  }

  @override
  Widget build(BuildContext context) {
    // With the form open its editor compares the same snapshot used
    // by the confirmation dialog, without replacing the input or token.
    watchFinance(_api, () async {
      if (_rows(_result?['sources']).isEmpty) await _refresh();
    });
    final result = _result;
    final sources = _rows(result?['sources']);
    final eligible = _rows(result?['eligible']);
    if (result == null || sources.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Передача договоров')),
        body: result == null
            ? _readState(_api)
            : ListView(
                children: [
                  FinanceSyncBar(
                    api: _api,
                    keys: const ['/payroll/accountants'],
                  ),
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Договоров для передачи нет. Здесь можно передать свои договоры или назначить преемника выбывшего бухгалтера.',
                    ),
                  ),
                ],
              ),
      );
    }
    final fromId = sources.any((s) => s['id'] == _draft['from_id'])
        ? _draft['from_id']
        : sources.length == 1
        ? sources.single['id']
        : null;
    final targetId = _draft['to_$fromId'];
    return KeyedSubtree(
      key: ObjectKey(result),
      child: _Editor(
        api: _api,
        readKeys: const ['/payroll/accountants'],
        checkFresh: () => _checkFresh(result),
        onlineOnly: true,
        title: 'Передача договоров',
        action: 'Проверить передачу',
        today: widget.data.today,
        initial: {
          'from_id': ?fromId,
          if (fromId != null &&
              targetId != fromId &&
              eligible.any((s) => s['id'] == targetId))
            'to_$fromId': targetId,
          'reason': _draft['reason'] ?? '',
        },
        fields: (e) {
          final from = e.values['from_id'];
          final source = sources.where((s) => s['id'] == from).firstOrNull;
          final successors = {
            for (final row in eligible)
              if (row['id'] != from) row['id'] as int: _person(row),
          };
          return [
            const PayrollHeading(
              Icons.manage_accounts_outlined,
              'Смена бухгалтера',
              hint:
                  'Выберите прежнего бухгалтера и преемника. Перейдут все договоры с историей расчётов.',
            ),
            e.choice<int>('from_id', 'Чьи договоры передать', {
              for (final row in sources) row['id']: _person(row),
            }),
            if (source != null) ...[
              Text(
                '${source['disabled'] == true ? 'Выбывший бухгалтер' : 'Ваши договоры'} · всего ${source['count']}',
              ),
              if (successors.isEmpty)
                const Text(
                  'Нет других действующих бухгалтеров с правом ведения расчётов.',
                )
              else
                e.choice<int>('to_$from', 'Преемник', successors),
            ],
            e.input(
              'reason',
              'Основание передачи',
              hint: 'Укажите причину или реквизиты распоряжения',
            ),
            TextButton.icon(
              onPressed: () {
                _draft.addAll(e.values);
                _refresh(clear: true);
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Обновить список бухгалтеров'),
            ),
          ];
        },
        submit: (e) async {
          final from = e.values['from_id'];
          final to = e.values['to_$from'];
          final source = sources.where((s) => s['id'] == from).firstOrNull;
          final target = eligible.where((s) => s['id'] == to).firstOrNull;
          if (source == null || target == null || from == to) {
            throw const _InputError('Выберите бухгалтера и преемника');
          }
          final accepted = await _ask(
            e.context,
            'Передать все договоры?',
            [
              Text('От кого · ${_person(source)}'),
              Text('Кому · ${_person(target)}'),
              Text(
                'Будут переданы все договоры, включая завершённые. Всего ${source['count']}.',
              ),
              const Text(
                'Прежний бухгалтер потеряет доступ к этим карточкам. Основание и участники передачи сохранятся в журнале.',
              ),
              Text(e.value('reason')),
            ],
            'Передать все договоры',
            onlineApi: _api,
          );
          if (!e.mounted || !accepted || !await e.ensureFresh()) return false;
          final response = await widget.data.scope.api
              .post('/payroll/reassign', {
                'from_id': from,
                'to_id': to,
                'token': source['token'],
                'reason': e.value('reason'),
              });
          if (e.mounted) {
            _message(e.context, 'Передано договоров · ${response['count']}');
          }
          return true;
        },
      ),
    );
  }
}
