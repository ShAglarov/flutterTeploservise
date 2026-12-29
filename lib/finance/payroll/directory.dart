part of 'screens.dart';

class _Data {
  _Data(this.scope, _Row result)
    : cards = _rows(result['contracts']),
      unconfigured = scope.manage ? _rows(result['unconfigured']) : const [],
      myActs = _rows(result['my_acts']),
      today = result['today'],
      lastRun = result['last_run'] ?? const {};

  final _Workspace scope;
  final List<_Row> cards, unconfigured, myActs;
  final String today;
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

class _DirectoryState extends State<_Directory> {
  late Future<_Data> _request = _load();
  final _search = TextEditingController();
  String? _runField;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  _Filter _filter = _Filter.all;
  int? _selected;

  _Workspace get _scope => widget.scope;

  Future<_Data> _load({bool run = false}) async {
    if (run) {
      await _scope.api.post('/payroll/run', {});
      if (!mounted) throw StateError('Закрыт раздел расчётов');
    }
    final json = await _scope.api.get(
      '/payroll/cards',
      query: {if (widget.userId != null) 'user_id': widget.userId},
    );
    if (!mounted) throw StateError('Закрыт раздел расчётов');
    return _Data(_scope, json);
  }

  void _refresh({bool run = false}) {
    setState(() {
      _request = _load(run: run);
    });
  }

  Future<void> _visit(Widget page) async {
    await _open<void>(context, page);
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_Data>(
    future: _request,
    builder: (context, snapshot) {
      final ready = snapshot.connectionState == ConnectionState.done;
      final data = ready ? snapshot.data : null;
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
              tooltip: 'Обновить',
              onPressed: ready ? _refresh : null,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: !ready
              ? const Center(child: CircularProgressIndicator())
              : data == null
              ? _Retry(snapshot.error!, _refresh)
              : widget.userId != null
              ? _employee(data, widget.userId!)
              : LayoutBuilder(
                  builder: (context, constraints) =>
                      _directory(data, constraints.maxWidth >= 940),
                ),
        ),
      );
    },
  );

  Widget _employee(_Data data, int id) => _Employee(
    key: ValueKey(id),
    data: data,
    userId: id,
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
        if (index == 0) return _header(data, ids.length);
        final id = ids[index - 1];
        final row = matches[id]!;
        final contracts = grouped[id] ?? const <_Row>[];
        final overdue = _sum(contracts, 'overdue_cents');
        final debt = _sum(contracts, 'debt_cents');
        return Card(
          color: split && id == selected
              ? Theme.of(context).colorScheme.primaryContainer
              : null,
          child: ListTile(
            title: Text(_person(row)),
            subtitle: Text(
              [
                if (row['position'] != null) row['position'],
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

  Widget _header(_Data data, int count) {
    final run = data.lastRun;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Panel([
          Text('По доступным договорам на ${_day(data.today)}'),
          _Totals({
            'Осталось выплатить': _sum(data.cards, 'debt_cents'),
            'Просрочено': _sum(data.cards, 'overdue_cents'),
            'Начальный долг': _sum(data.cards, 'opening_cents'),
            'Подготовлено': _sum(data.cards, 'reserved_cents'),
          }),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => _visit(const PayrollPaymentsScreen()),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Ведомости и выплаты'),
              ),
              if (_scope.report)
                OutlinedButton.icon(
                  onPressed: () => _visit(_Report(data: data)),
                  icon: const Icon(Icons.assessment_outlined),
                  label: const Text('Сверка за период'),
                ),
              if (_scope.manage)
                OutlinedButton.icon(
                  onPressed: () => _visit(_Reassign(data)),
                  icon: const Icon(Icons.manage_accounts_outlined),
                  label: const Text('Передача договоров'),
                ),
            ],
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
            Text(
              'Последний расчёт · ${_day(run['date'])}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (run['error'] != null)
              Text(
                run['error'],
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (run['checked'] != null)
              Wrap(
                spacing: 6,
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
            OutlinedButton.icon(
              onPressed: () => _refresh(run: true),
              icon: const Icon(Icons.event_repeat),
              label: const Text('Проверить пропущенные периоды'),
            ),
          ]),
        TextField(
          controller: _search,
          decoration: const InputDecoration(
            labelText: 'Имя, №, должность, договор или место работы',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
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

class _ReassignState extends State<_Reassign> {
  late Future<dynamic> _request = _load();

  Future<dynamic> _load() => widget.data.scope.api.get('/payroll/accountants');

  void _refresh() {
    setState(() {
      _request = _load();
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: _request,
    builder: (context, snapshot) {
      final ready = snapshot.connectionState == ConnectionState.done;
      final _Row? result = ready ? snapshot.data : null;
      final sources = _rows(result?['sources']);
      final eligible = _rows(result?['eligible']);
      if (result == null || sources.isEmpty) {
        return Scaffold(
          appBar: AppBar(title: const Text('Передача договоров')),
          body: !ready
              ? const Center(child: CircularProgressIndicator())
              : snapshot.hasError
              ? _Retry(snapshot.error!, _refresh)
              : const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Договоров для передачи нет. Здесь можно передать свои договоры или назначить преемника выбывшего бухгалтера.',
                    ),
                  ),
                ),
        );
      }
      return _Editor(
        title: 'Передача договоров',
        action: 'Проверить передачу',
        today: widget.data.today,
        initial: {if (sources.length == 1) 'from_id': sources.single['id']},
        fields: (e) {
          final from = e.values['from_id'];
          final source = sources.where((s) => s['id'] == from).firstOrNull;
          final successors = {
            for (final row in eligible)
              if (row['id'] != from) row['id'] as int: _person(row),
          };
          return [
            const Text(
              'Вы можете передать свои договоры или назначить преемника выбывшего бухгалтера. История расчётов сохранится.',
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
              onPressed: _refresh,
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
          final accepted = await _ask(e.context, 'Передать все договоры?', [
            Text('От кого · ${_person(source)}'),
            Text('Кому · ${_person(target)}'),
            Text(
              'Будут переданы все договоры, включая завершённые. Всего ${source['count']}.',
            ),
            const Text(
              'Прежний бухгалтер потеряет доступ к этим карточкам. Основание и участники передачи сохранятся в журнале.',
            ),
            Text(e.value('reason')),
          ], 'Передать все договоры');
          if (!e.mounted || !accepted) return false;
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
      );
    },
  );
}
