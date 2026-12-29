part of 'screens.dart';

/// Held by one set of finance tabs. Keep view settings only, never cached balances.
class JournalPosition {
  Map<String, dynamic> filters = {};
  int page = 0;
  double pixels = 0;
}

const _payrollCategory = 'Оплата труда';

bool _canViewPayouts(bool Function(String) can) =>
    const ['payroll.read', 'payroll.manage', 'payroll.pay'].any(can);

String _balance(_Data row, String key) {
  if (row['balance_private'] == true) return 'Скрыто';
  return row[key] == null ? 'Остаток не задан' : formatMoney(row[key]);
}

Widget _periodNotice(_Data response) {
  final start = response['from_date'];
  final end = response['to_date'];
  final interval = [
    start == null ? 'с начала учёта' : 'с ${_day(start)}',
    if (end != null) 'по ${_day(end)}',
  ].join(' ');
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      'Для конфиденциальности оплата труда и итоги объединены за полные месяцы. Текущий месяц учитывается по сегодняшний день. Период $interval.',
    ),
  );
}

class JournalScreen extends ConsumerStatefulWidget {
  const JournalScreen({
    super.key,
    this.accountId,
    this.entryId,
    this.filters = const {},
    this.position,
  });
  final JournalPosition? position;
  final int? accountId;
  final int? entryId;
  final Map<String, dynamic> filters;

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  late final FinanceApi owner = ref.read(financeApiProvider);
  late final bool payoutsAllowed = _canViewPayouts(
    ref.read(permissionStateProvider).hasPermission,
  );

  @override
  Widget build(BuildContext context) {
    final rights = ref.watch(permissionStateProvider);
    if (!rights.hasPermission('finance.read')) {
      return const _Unavailable('Нет доступа к финансовому журналу.');
    }
    if (owner != ref.watch(financeApiProvider) ||
        payoutsAllowed != _canViewPayouts(rights.hasPermission)) {
      return const _Unavailable();
    }
    final entry = widget.entryId;
    if (entry != null) return _EntryPage(entry, key: ValueKey(entry));
    return _Operations({
      ...widget.filters,
      if (widget.accountId != null) 'account_id': widget.accountId,
    }, widget.position);
  }
}

class _Operations extends ConsumerStatefulWidget {
  const _Operations(this.initial, this.position);
  final JournalPosition? position;
  final _Data initial;
  @override
  ConsumerState<_Operations> createState() => _OperationsState();
}

class _OperationsState extends _ReadState<_Operations> {
  static const _limit = 50;
  late _Data query = {...?widget.position?.filters, ...widget.initial}
    ..remove('snapshot');
  late int offset = widget.position?.page ?? 0;
  int? _pageSnapshot;
  int? selected;
  late final _scroll = ScrollController(
    keepScrollOffset: false,
    initialScrollOffset: widget.position?.pixels ?? 0,
  )..addListener(_rememberScroll);

  void _rememberScroll() {
    if (_scroll.hasClients) widget.position?.pixels = _scroll.offset;
  }

  @override
  Future<void> refreshLive() {
    // При восстановлении связи нужна новая выборка на той же странице.
    _pageSnapshot = null;
    return refresh();
  }

  @override
  Future<_Data> fetch() async {
    final request = _request;
    try {
      final result =
          await ref
                  .read(financeApiProvider)
                  .get(
                    '/journal/entries',
                    query: {
                      ...query,
                      'limit': _limit,
                      'offset': offset,
                      'snapshot': ?_pageSnapshot,
                    },
                  )
              as _Data;
      if (mounted && request == _request) _pageSnapshot = null;
      return result;
    } on DioException catch (error) {
      // После изменения состава журнала явное обновление начинает новую
      // выборку. При обрыве связи повторяем ту же страницу прежнего снимка.
      if (mounted && request == _request && error.response?.statusCode == 409) {
        _pageSnapshot = null;
        offset = 0;
        widget.position?.page = 0;
        widget.position?.pixels = 0;
      }
      rethrow;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void apply(_Data values, [int position = 0]) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _pageSnapshot = identical(query, values) ? (data?['snapshot']) : null;
    offset = position;
    query = values;
    widget.position?.filters = {...values};
    widget.position?.page = position;
    widget.position?.pixels = 0;
    selected = null;
    refresh(reset: true);
  }

  Future<void> filter() async {
    final values = await _open<_Data>(
      context,
      _Filters(
        ref.read(financeApiProvider),
        query,
        _rows(data!['accounts']),
        data!['today'],
      ),
    );
    if (!mounted || values == null) return;
    apply(values);
  }

  void remove(String key) {
    final values = {...query}..remove(key);
    if (key == 'from_date' || key == 'to_date') {
      values.remove('from_date');
      values.remove('to_date');
    }
    apply(values);
  }

  @override
  Widget buildScreen(BuildContext context) {
    final rights = ref.watch(permissionStateProvider);
    // В старой выборке итог и число строк могли включать отдельные выплаты.
    // Если права уже изменились, такую выборку не показываем даже при сбое сети.
    if (!_canViewPayouts(rights.hasPermission) &&
        _rows(data?['items']).any((item) => item['source'] == 'payroll')) {
      return const _Unavailable();
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Журнал операций'),
        actions: [
          ?createButton(query['account_id']),
          refreshButton(),
          if (rights.hasPermission('finance.reconcile'))
            IconButton(
              tooltip: 'Сверка с банком',
              onPressed: () => source('bank'),
              icon: const Icon(Icons.fact_check_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: data == null
            ? Column(
                children: [
                  Expanded(child: progress),
                  if (error != null && (query.isNotEmpty || offset != 0))
                    TextButton(
                      onPressed: () => apply({}),
                      child: const Text('Сбросить фильтры'),
                    ),
                ],
              )
            : LayoutBuilder(
                builder: (_, size) {
                  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                  final desktop = size.maxWidth >= 940 * scale;
                  final split = size.maxWidth >= 1340 * scale;
                  final list = operations(data!, desktop, split);
                  if (!split || selected == null) return list;
                  return Row(
                    children: [
                      Expanded(child: list),
                      const VerticalDivider(width: 1),
                      SizedBox(
                        width: 390,
                        child: _EntryPage(
                          selected!,
                          key: ValueKey(selected),
                          close: () => setState(() => selected = null),
                          changed: refresh,
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget operations(_Data page, bool desktop, bool split) {
    final items = _rows(page['items']);
    final total = page['total'] as int;
    final excluded = page['payroll_excluded'] == true;
    final summaryOnly = !excluded && page['totals']['payroll_cents'] is int;
    final adjusted = page['period_adjusted'] == true;
    final accounts = _rows(page['accounts']);
    return RefreshIndicator(
      onRefresh: refresh,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FinanceSyncBar(api: api),
                  if (loading) const LinearProgressIndicator(),
                  if (error != null) _Failure(error!, refresh),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: filter,
                        icon: const Icon(Icons.tune),
                        label: const Text('Фильтры и поиск'),
                      ),
                      Text(
                        summaryOnly
                            ? 'Доступно строк · $total'
                            : 'Найдено · $total',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (query.isNotEmpty)
                        TextButton(
                          onPressed: () => apply({}),
                          child: const Text('Сбросить'),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (query['from_date'] != null ||
                          query['to_date'] != null)
                        InputChip(
                          label: Text(
                            _periodLabel(
                              adjusted ? page : query,
                              page['today'],
                            ),
                          ),
                          onDeleted: () => remove('from_date'),
                        ),
                      for (final item in query.entries.where(
                        (e) => _filterLabels.containsKey(e.key),
                      ))
                        InputChip(
                          label: Text(
                            _caption(item.key, item.value, accounts),
                            overflow: TextOverflow.ellipsis,
                          ),
                          onDeleted: () => remove(item.key),
                        ),
                    ],
                  ),
                  if (adjusted) _periodNotice(page),
                  if (excluded) const Text('Отбор и итоги без оплаты труда'),
                  if (summaryOnly)
                    const Text(
                      'Оплата труда включена в общий итог. Отдельные выплаты скрыты.',
                    ),
                  if (desktop && items.isNotEmpty)
                    const Text(
                      'Остаток после регистрации учитывает все движения счёта, включая скрытые фильтрами.',
                    ),
                ],
              ),
            ),
          ),
          if (desktop && items.isNotEmpty)
            PinnedHeaderSliver(
              child: Material(
                color: Theme.of(context).colorScheme.surfaceContainer,
                child: const _Columns(),
              ),
            ),
          if (items.isEmpty && !summaryOnly)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('Операций по этим условиям нет')),
              ),
            ),
          SliverList.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final row = items[i];
              void select() {
                if (split) {
                  setState(() => selected = row['id']);
                } else {
                  navigate(JournalScreen(entryId: row['id']));
                }
              }

              final amount = _amount(row);
              return Semantics(
                button: true,
                excludeSemantics: true,
                onTap: select,
                label: [
                  amount < 0 ? 'Выбытие' : 'Поступление',
                  formatMoney(amount.abs()),
                  _category(row),
                  row['account_name'],
                  _stamp(row),
                  _status(row),
                ].join(', '),
                child: desktop
                    ? Material(
                        color: selected == row['id']
                            ? Theme.of(context).colorScheme.secondaryContainer
                            : null,
                        child: InkWell(
                          onTap: select,
                          child: _Columns(row: row),
                        ),
                      )
                    : _CompactEntry(row, select),
              );
            },
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  if (total > _limit || offset > 0)
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        IconButton(
                          tooltip: 'Предыдущая страница',
                          onPressed: offset > 0
                              ? () => apply(query, offset - _limit)
                              : null,
                          icon: const Icon(Icons.chevron_left),
                        ),
                        if (items.isNotEmpty)
                          Text(
                            '${offset + 1}–${offset + items.length} из $total',
                          ),
                        IconButton(
                          tooltip: 'Следующая страница',
                          onPressed: offset + items.length < total
                              ? () => apply(query, offset + _limit)
                              : null,
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                  _Totals(page['totals'], total, summaryOnly),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals(this.values, this.count, this.summaryOnly);
  final _Data values;
  final int count;
  final bool summaryOnly;
  @override
  Widget build(
    BuildContext context,
  ) => _Section(summaryOnly ? 'Общий итог' : 'Вся выборка · $count', [
    if (summaryOnly)
      _Field(
        _payrollCategory,
        formatMoney(values['payroll_cents']),
        emphasize: true,
      ),
    _Field('Вход с переводами', formatMoney(values['in_cents'])),
    _Field('Выход с переводами', formatMoney(values['out_cents'])),
    if (values['transfer_in_cents'] case final int amount)
      _Field('Входящие переводы', formatMoney(amount)),
    if (values['transfer_out_cents'] case final int amount)
      _Field('Исходящие переводы', formatMoney(amount)),
    const Divider(),
    if (values['gross_income_cents'] case final int amount)
      _Field('Поступило до возвратов', formatMoney(amount)),
    if (values['gross_expense_cents'] case final int amount)
      _Field('Потрачено до возвратов', formatMoney(amount)),
    _Field('Доходы за вычетом возвратов', formatMoney(values['income_cents'])),
    _Field(
      'Расходы за вычетом возвратов',
      formatMoney(values['expense_cents']),
    ),
    _Field('Возврат поступлений', formatMoney(values['refund_income_cents'])),
    _Field('Возврат расходов', formatMoney(values['refund_expense_cents'])),
    _Field('Изменение', formatMoney(values['change_cents']), emphasize: true),
  ]);
}

String _category(_Data row) =>
    row['source'] == 'payroll' ? _payrollCategory : row['category'];
String _source(_Data row) {
  if (row['source'] == 'transfer' &&
      row['kind'] == 'transfer' &&
      row['reversal_of_id'] == null &&
      row['delta_cents'] > 0) {
    final origin = row['details']?['transfer_from_kind'];
    if (origin == 'bank' && row['account_kind'] == 'cash') {
      return 'С расчётного счёта';
    }
    if (origin == 'cash' && row['account_kind'] == 'bank') return 'Из кассы';
  }
  return _sources[row['source']] ?? 'Прочее';
}

String _status(_Data row) => _statuses[row['status']] ?? 'Состояние не указано';
String _stamp(_Data value) =>
    "${_day(value['occurred_on'])} · ${value['occurred_time'] ?? 'Время не указано'}";
int _amount(_Data row) => row['filtered_cents'] ?? row['delta_cents'];
String _signed(int value) => '${value > 0 ? '+' : ''}${formatMoney(value)}';

String _basis(_Data row) => [
  if (row['kind'] == 'refund_income' || row['kind'] == 'refund_expense')
    row['source'] != 'payroll' && row['details']?['action'] == 'reverse'
        ? 'Сторно'
        : 'Возврат',
  if (_amount(row) != row['delta_cents']) 'Часть суммы',

  '${_source(row)} · № ${row['id']}',
  if (row['source'] != 'payroll') ...[
    if (row['incident_id'] != null) "Инцидент № ${row['incident_id']}",
    if ((row['description'] ?? '').isNotEmpty) row['description'],
  ],
].join(' · ');

class _Columns extends StatelessWidget {
  const _Columns({this.row});
  final _Data? row;
  @override
  Widget build(BuildContext context) {
    final r = row;
    final amounts = r == null ? 0 : _amount(r);
    final cells = r == null
        ? const [
            'Дата и время',
            'Статья и основание',
            'Счёт',
            'Вход',
            'Выход',
            'После на счёте',
            'Состояние',
          ]
        : <String>[
            _stamp(r),
            '${_category(r)}\n${_basis(r)}',
            r['account_name'],
            amounts > 0 ? formatMoney(amounts) : '—',
            amounts < 0 ? formatMoney(-amounts) : '—',
            _balance(r, 'balance_after_cents'),
            _status(r),
          ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(
              flex: i == 1 ? 4 : 2,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Text(
                  cells[i],
                  textAlign: i >= 3 && i <= 5
                      ? TextAlign.right
                      : TextAlign.left,
                  style: TextStyle(
                    fontWeight: r == null ? FontWeight.bold : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompactEntry extends StatelessWidget {
  const _CompactEntry(this.row, this.select);
  final _Data row;
  final VoidCallback select;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: select,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 10,
              children: [
                Text(_category(row), style: theme.textTheme.titleSmall),
                Text(_signed(_amount(row)), style: theme.textTheme.titleMedium),
              ],
            ),
            Text('${_stamp(row)} · ${row['account_name']} · ${_status(row)}'),
            Text(
              _basis(row),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
