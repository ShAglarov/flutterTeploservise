part of 'screens.dart';

class OverviewScreen extends ConsumerWidget {
  const OverviewScreen({super.key, this.initial = const {}});
  final Map<String, dynamic> initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(permissionStateProvider);
    if (!rights.hasPermission('finance.read')) {
      return const _Unavailable('Нет доступа к обзору денег.');
    }
    return _Overview(
      initial,
      key: ValueKey((
        ref.watch(financeApiProvider),
        _canViewPayouts(rights.hasPermission),
      )),
    );
  }
}

class _Overview extends ConsumerStatefulWidget {
  const _Overview(this.initial, {required super.key});
  final _Data initial;
  @override
  ConsumerState<_Overview> createState() => _OverviewState();
}

class _OverviewState extends _ReadState<_Overview> {
  late _Data dates = widget.initial;

  @override
  Iterable<String> get readKeys => [
    financeReadKey('/journal/overview', query: dates),
  ];

  @override
  Future<_Data> fetch() async =>
      await ref.read(financeApiProvider).get('/journal/overview', query: dates)
          as _Data;

  Future<void> calendar() async {
    final selected = await _calendar(context, data!['today'], dates);
    if (!mounted || selected == null) return;
    dates = selected;
    await refresh(reset: true);
  }

  void journal([_Data filters = const {}, bool forPeriod = true]) {
    navigate(
      JournalScreen(
        filters: {
          if (forPeriod) ...{
            'from_date': ?data!['from_date'],
            'to_date': ?data!['to_date'],
          },
          ...filters,
        },
      ),
    );
  }

  @override
  Widget buildScreen(BuildContext context) {
    final rights = ref.watch(permissionStateProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Доходы и расходы'),
        // Добавление строки перед уже прокрученными элементами меняет
        // их индексы. Держим индикатор вне списка даже во время ожидания.
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: SizedBox(
            height: 4,
            child: loading && data != null
                ? const LinearProgressIndicator()
                : null,
          ),
        ),
        actions: [
          ?createButton(),
          refreshButton(),
          PopupMenuButton<Widget>(
            tooltip: 'Настройки учёта',
            icon: const Icon(Icons.settings_outlined),
            onSelected: navigate,
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: AccountsScreen(),
                child: JournalLabel(
                  Icons.account_balance_wallet_outlined,
                  'Кассы и счета',
                ),
              ),
              const PopupMenuItem(
                value: PeriodsScreen(),
                child: JournalLabel(Icons.event_available_rounded, 'Периоды'),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: data == null
            ? progress
            : RefreshIndicator(
                onRefresh: refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(14),
                  children: content(data!, rights),
                ),
              ),
      ),
    );
  }

  List<Widget> content(_Data response, PermissionSnapshot rights) {
    final can = rights.hasPermission;
    final current = response['current'] as _Data;
    final period = response['period'] as _Data;
    final accounts = _rows(response['accounts']);
    final recent = _rows(
      response['recent'],
    ).where((row) => row['source'] != 'payroll' || _canViewPayouts(can));
    final summaryOnly =
        !_canViewPayouts(can) &&
        _rows(
          period['expenses'],
        ).any((item) => item['category'] == _payrollCategory);
    final attention = response['attention'] as _Data;
    final updated = DateTime.parse(response['updated_at']).toUtc();
    final zone = response['timezone'];
    final city =
        gisTimezones.where((z) => z.id == zone).firstOrNull?.city ?? zone;
    final past = response['to_date'] != response['today'];
    final theme = Theme.of(context);
    final balances = <String, int>{};
    final hiddenBalances = accounts.any((a) => a['balance_private'] == true);
    for (final account in accounts.where(
      (a) => a['active'] == true && !hiddenBalances,
    )) {
      final kind = account['kind'] as String;
      balances[kind] =
          (balances[kind] ?? 0) + (account['balance_cents'] as int);
    }
    final incomplete = current['unconfirmed_count'] != 0;
    final now = _Section(
      'Сейчас',
      [
        _Field(
          'Свободно',
          formatMoney(current['available_cents']),
          emphasize: true,
        ),
        _Field('Ограничено', formatMoney(current['restricted_cents'])),
        _Field('Зарезервировано', formatMoney(current['reserved_cents'])),
        if ((current['advance_cents'] ?? 0) > 0)
          _Field(
            'Под отчётом',
            formatMoney(current['advance_cents']),
            tap: () => journal({'account_kind': 'advance'}, false),
          ),
        _Field(
          'В пути',
          formatMoney(current['transit_cents']),
          tap: () =>
              journal({'movement': 'transfer', 'status': 'pending'}, false),
        ),
        const Divider(),
        for (final account in accounts.where((a) => a['active'] == true))
          _Field(
            [
              account['name'],
              if (account['kind'] == 'bank')
                account['reconciled_on'] == null
                    ? 'Нет сверки'
                    : 'Сверка ${_day(account['reconciled_on'])}',
            ].join(' · '),
            account['balance_private'] == true
                ? 'Скрыто'
                : account['opening_date'] == null
                ? 'Остаток не задан'
                : formatMoney(account['balance_cents']),
            tap: () => journal({'account_id': account['id']}, false),
          ),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).pushNamed('/finance/calendar'),
          icon: const Icon(Icons.event_note_rounded),
          label: const Text('Платёжный календарь'),
        ),
        TextButton.icon(
          onPressed: () => navigate(const AccountsScreen()),
          icon: const Icon(Icons.account_balance_wallet_outlined),
          label: const Text('Кассы и счета'),
        ),
      ],
      icon: Icons.account_balance_wallet_outlined,
      help:
          'Свободно — сумма, доступная сейчас. Ограничения и резервы уменьшают её. Нажмите на счёт, чтобы открыть его операции за всё время.',
    );
    final movements = _Section(
      'За выбранный период',
      [
        _Field('На начало', formatMoney(period['opening_cents'])),
        if (period['started_cents'] != 0)
          _Field(
            'Начало учёта на новых счетах',
            formatMoney(period['started_cents']),
          ),
        _Field(
          'Поступило',
          formatMoney(period['income_cents']),
          emphasize: true,
          tap: () => journal({'movement': 'income'}),
        ),
        _Field(
          'Расходы',
          formatMoney(period['expense_cents']),
          emphasize: true,
          tap: () => journal({'movement': 'expense'}),
        ),
        _Field('Изменение', formatMoney(period['change_cents'])),
        _Field(
          'На конец',
          formatMoney(period['closing_cents']),
          emphasize: true,
        ),
        const Divider(),
        _Field(
          'Свои переводы',
          formatMoney(period['transfer_cents']),
          tap: () => journal({'movement': 'transfer'}),
        ),
        const Text(
          'Переводы между своими счетами исключены из доходов и расходов.',
        ),
      ],
      icon: Icons.insights_rounded,
      help:
          'Начальный остаток и суммы на новых счетах учитываются отдельно. Нажмите на поступления или расходы, чтобы проверить операции за выбранные даты.',
    );
    final breakdown = _Section('Поступления по каналам', [
      if (_rows(period['incomes']).isEmpty)
        const Text('Поступлений за период нет'),
      for (final item in _rows(period['incomes']))
        _Field(
          _accountKinds[item['account_kind']] ?? 'Прочее',
          formatMoney(item['amount_cents']),
          tap: () => journal({
            'movement': 'income',
            'account_kind': item['account_kind'],
          }),
        ),
    ], icon: Icons.south_west_rounded);
    final expenses = _Section('На что потрачено', [
      if (_rows(period['expenses']).isEmpty)
        const Text('Расходов за период нет'),
      for (final item in _rows(period['expenses']))
        _Field(
          item['category'],
          formatMoney(item['amount_cents']),
          tap: () =>
              journal({'movement': 'expense', 'category': item['category']}),
        ),
    ], icon: Icons.north_east_rounded);
    final tasks = <Widget>[
      if (incomplete)
        _Field(
          'Не задан начальный остаток',
          '${current['unconfirmed_count']}',
          tap: () => navigate(const AccountsScreen()),
        ),
      if (attention['transit_count'] != 0)
        _Field(
          'Ожидают зачисления',
          '${attention['transit_count']}',
          tap: () =>
              journal({'movement': 'transfer', 'status': 'pending'}, false),
        ),
      if (can('finance.reconcile') && attention['bank_count'] != 0)
        _Field(
          'К сверке с банком',
          '${attention['bank_count']}',
          tap: () => source('bank'),
        ),
      if (attention['shift_count'] case final int count when count > 0)
        _Field('Смены на сверке', '$count', tap: () => source('shifts')),
      if (can('purchase.read'))
        for (final (key, title) in const [
          ('purchase_count', 'Ожидают решения'),
          ('act_count', 'Закупки без акта'),
          ('due_count', 'Истекает срок закупки'),
        ])
          if (attention[key] case final int count when count > 0)
            _Field(title, '$count', tap: () => source('purchases')),
      if (attention['unallocated_count'] != 0)
        _Field(
          'Требуют распределения',
          '${attention['unallocated_count']}',
          tap: () => journal({'direction': 'unallocated'}, false),
        ),
    ];
    return [
      FinanceSyncBar(api: api, keys: readKeys),
      if (error != null) _Failure(error!, refresh),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                response['organization_name'],
                style: theme.textTheme.titleMedium,
              ),
              Text(
                'Обновлено ${_day(_iso(updated))} в ${_time(updated)} UTC'
                '\nЧасовой пояс учёта · $city',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: calendar,
                icon: const Icon(Icons.date_range_outlined),
                label: Text(_periodLabel(response, response['today'])),
              ),
              FilledButton.tonalIcon(
                onPressed: journal,
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Операции'),
              ),
              if (dates.isNotEmpty)
                TextButton(
                  onPressed: () {
                    dates = {};
                    refresh(reset: true);
                  },
                  child: const Text('Сегодня'),
                ),
            ],
          ),
        ],
      ),
      if (response['period_adjusted'] == true) _periodNotice(response),
      const SizedBox(height: 12),
      Card(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                theme.colorScheme.primary.withValues(alpha: .13),
                theme.colorScheme.surface,
              ],
            ),
          ),
          child: InkWell(
            onTap: () => navigate(const AccountsScreen()),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const JournalIcon(Icons.account_balance_wallet_rounded),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          past ? 'На конец выбранного периода' : 'Всего сейчас',
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    formatMoney(
                      past ? period['closing_cents'] : current['balance_cents'],
                    ),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (past)
                    Text('Сейчас · ${formatMoney(current['balance_cents'])}'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 16,
                    runSpacing: 4,
                    children: [
                      for (final entry in balances.entries)
                        Text(
                          '${_accountKinds[entry.key]} · ${formatMoney(entry.value)}',
                        ),
                    ],
                  ),
                  if (hiddenBalances)
                    const Text(
                      'Остатки отдельных счетов скрыты для защиты данных об оплате труда.',
                    ),
                  if (incomplete)
                    const Text(
                      'Часть начальных остатков не подтверждена. Итог неполный.',
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      FinanceGuide(
        topic: 'overview',
        from: DateTime.tryParse(response['from_date'] ?? ''),
        to: DateTime.tryParse(response['to_date'] ?? ''),
        title: 'Как изменился остаток',
        hint: 'Выберите даты и нажмите на сумму для детализации.',
        steps: const [
          'Календарь задаёт период. Отдельно показан остаток на сегодня.',
          'Откройте поступления или расходы, чтобы увидеть операции, из которых сложилась сумма.',
          'Нажмите на общий остаток для перехода к кассам и счетам.',
        ],
      ),
      _columns(movements, now),
      _columns(expenses, breakdown),
      if (tasks.isNotEmpty)
        _Section(
          'Требует внимания',
          tasks,
          icon: Icons.pending_actions_rounded,
        ),
      _Section('Последние операции', [
        if (recent.isEmpty)
          Text(
            summaryOnly
                ? 'Оплата труда включена в общий итог. Отдельные выплаты скрыты.'
                : 'За этот период операций нет',
          ),
        for (final row in recent)
          _CompactEntry(row, () => navigate(JournalScreen(entryId: row['id']))),
        FilledButton.tonal(
          onPressed: journal,
          child: const JournalLabel(Icons.receipt_long_rounded, 'Все операции'),
        ),
      ]),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          OutlinedButton(
            onPressed: () => source('bank'),
            child: const JournalLabel(
              Icons.fact_check_outlined,
              'Сверка с банком',
            ),
          ),
          OutlinedButton(
            onPressed: () => source('shifts'),
            child: const JournalLabel(
              Icons.point_of_sale_rounded,
              'Смены кассиров',
            ),
          ),
          if (MoneyPage.purchases.allowed(rights))
            OutlinedButton(
              onPressed: () => source('purchases'),
              child: const JournalLabel(Icons.shopping_bag_outlined, 'Закупки'),
            ),
          if (_canViewPayouts(can))
            OutlinedButton(
              onPressed: () => source('payroll'),
              child: const JournalLabel(
                Icons.people_outline_rounded,
                'Сотрудники',
              ),
            ),
          OutlinedButton(
            onPressed: () => source('reports'),
            child: const JournalLabel(Icons.bar_chart_rounded, 'Отчёты'),
          ),
        ],
      ),
    ];
  }

  Widget _columns(Widget left, Widget right) => LayoutBuilder(
    builder: (context, size) =>
        size.maxWidth >= 760 * MediaQuery.textScalerOf(context).scale(14) / 14
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: left),
              const SizedBox(width: 12),
              Expanded(child: right),
            ],
          )
        : Column(children: [left, right]),
  );
}
