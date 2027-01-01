part of 'cash.dart';

class _Desk extends StatefulWidget {
  const _Desk(this.scope, {super.key});
  final AdvanceScope scope;
  @override
  State<_Desk> createState() => _DeskState();
}

class _DeskState extends State<_Desk>
    with
        WidgetsBindingObserver,
        FinanceLiveState<_Desk>,
        CashReadRecovery<_Desk>,
        AdvanceDeskUpdates<_Desk> {
  AdvanceScope get scope => widget.scope;
  _Row? data, book;
  String? warning;
  bool busy = false, again = false;
  Object? activeRead;
  int? selected;
  String? date;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_Desk oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(scope.contextData, oldWidget.scope.contextData)) {
      if (scope.contextData['user_id'] !=
              oldWidget.scope.contextData['user_id'] ||
          scope.contextData['organization_id'] !=
              oldWidget.scope.contextData['organization_id']) {
        data = book = null;
        selected = null;
      }
      _load();
    }
  }

  @override
  Future<void> readDesk(bool recovered) => _load(recovered: recovered);

  Future<void> _load({bool recovered = false}) async {
    if (busy && (activeRead == null || !recovered)) {
      again = true;
      return;
    }
    final request = activeRead = Object();
    again = false;
    setState(() {
      busy = true;
      warning = null;
    });
    try {
      final result = await scope.api.get('/cash/desk') as _Row;
      if (!mounted || request != activeRead) return;
      final accounts = _rows(result['accounts']);
      if (!accounts.any((a) => a['account_id'] == selected)) {
        selected = accounts.firstOrNull?['account_id'];
        date = null;
      }
      date ??= result['today'];
      final id = selected;
      final current = accounts.where((a) => a['account_id'] == id).firstOrNull;
      final report = id == null || current?['can_view_book'] == false
          ? null
          : await scope.api.get(
                  '/cash/book',
                  query: {'account_id': id, 'day': date},
                )
                as _Row;
      if (!mounted || request != activeRead) return;
      if (!again) {
        setState(() {
          data = result;
          book = report;
        });
      }
    } catch (e) {
      if (mounted && request == activeRead) {
        setState(() {
          data = book = null;
          date = null;
          warning = _error(e);
        });
      }
    } finally {
      if (mounted && request == activeRead) {
        activeRead = null;
        setState(() => busy = false);
        if (again) {
          again = false;
          await _load();
        }
      }
    }
  }

  Future<void> _edit(String verb, _Row item) async {
    if (await _form(context, scope, verb, row: item) && mounted) await _load();
  }

  Future<void> _day() async {
    final end = DateTime.parse(data!['today']);
    final current = _rows(
      data!['accounts'],
    ).firstWhere((a) => a['account_id'] == selected);
    final earliest =
        DateTime.tryParse(current['opening_date'] ?? '') ?? DateTime(1900);
    final chosen = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(date!),
      firstDate: earliest,
      lastDate: end,
    );
    if (chosen == null || !mounted) return;
    date = chosen.toIso8601String().split('T').first;
    await _load();
  }

  Future<void> _expire() async {
    if (busy) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Освободить просроченные резервы?'),
        content: const Text(
          'Снимутся только неиспользованные суммы с истёкшим сроком выдачи. Подготовленные ордера остаются на проверке.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Освободить'),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true || busy) return;
    setState(() => busy = true);
    try {
      await scope.command('cash.expire', {});
    } catch (e) {
      if (mounted) setState(() => warning = _error(e));
      return;
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted) await _load();
  }

  Future<void> _open(int id) async {
    try {
      await scope.open(id);
      if (mounted) await _load();
    } catch (e) {
      if (mounted) setState(() => warning = _error(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    watchDesk(scope.api.deskUpdates);
    final accounts = _rows(data?['accounts']);
    final account = accounts
        .where((a) => a['account_id'] == selected)
        .firstOrNull;
    final queue = _rows(data?['queue']);
    final config = scope.can('advance.manage') || scope.can('advance.account');
    final report = book;
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        const ReceiptLabel('Подотчёт в кассе', tone: ReceiptTone.cash),
        if (busy) const LinearProgressIndicator(),
        if (warning != null) ReceiptHint(warning!, tone: ReceiptTone.review),
        _Button(Icons.refresh, 'Обновить кассу', busy ? null : _load),
        if (scope.can('advance.cash') || config)
          _Button(
            Icons.point_of_sale,
            'Кассы, счета и смены',
            () => Navigator.pushNamed(
              context,
              '/finance/advances',
              arguments: {'section': 'access'},
            ),
          ),
        if (scope.can('advance.account') && (data?['expired_cents'] ?? 0) > 0)
          _Button(
            Icons.event_busy,
            'Освободить просроченные резервы · ${_money(data!['expired_cents'])}',
            busy ? null : _expire,
          ),
        if (scope.can('advance.cash') && data != null) ...[
          Text('К выдаче и возврату', style: theme.titleLarge),
          if (queue.isEmpty)
            const ReceiptHint('По назначенным кассам нет заявок к расчёту.'),
          for (final row in queue)
            _Button(
              Icons.receipt_long_outlined,
              '№ ${row['number'] ?? row['id']} · ${row['buyer_name'] ?? 'Сотрудник'}\n${row['kind'] == 'issue' && row['ready'] != true ? 'Ожидает подписи' : _kinds[row['kind']]} · ${_money(row['amount_cents'])}',
              busy ? null : () => _open(row['id']),
            ),
        ],
        if (accounts.isEmpty && data != null)
          const ReceiptHint(
            'Нужна назначенная касса с подтверждённым начальным остатком.',
          ),
        if (accounts.length > 1)
          for (final row in accounts)
            ReceiptChoice(
              text: row['name'],
              selected: row['account_id'] == selected,
              onTap: () {
                if (!busy && selected != row['account_id']) {
                  selected = row['account_id'];
                  date = data!['today'];
                  book = null;
                  _load();
                }
              },
            ),
        if (account != null) ...[
          _Block(
            children: [
              Text(account['name'], style: theme.titleLarge),
              Text(switch (account['shift_status']) {
                'mine' => 'Ваша смена № ${account['shift_id']}',
                'busy' => 'Смена другого кассира',
                _ => 'Смена закрыта',
              }),
              _Line('Физический остаток', _money(account['physical_cents'])),
              _Line(
                'Свободно без резервов',
                _money(account['available_cents']),
              ),
              const Text('В заявке собственный резерв учитывается отдельно.'),
              const Divider(),
              for (final key in _sources.keys)
                _Line(_sources[key]!, _money(account['sources']?[key])),
              if (account['balanced'] == false)
                const ReceiptHint(
                  'История кассы не сходится с остатком. Нужна проверка.',
                  tone: ReceiptTone.review,
                ),
              const ReceiptHint(
                'На выдачу идут подтверждённая выручка и снятые со счёта деньги. Возвраты сдайте в банк, агентские средства — на специальный счёт.',
              ),
              if (config) ...[
                _Button(
                  Icons.tune,
                  'Правила кассы',
                  busy ? null : () => _edit('configure', account),
                ),
                if (_rows(account['unassigned']).isNotEmpty)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Подтвердить источники'),
                    children: [
                      for (final line in _rows(account['unassigned']))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _Button(
                            Icons.fact_check_outlined,
                            '${line['entry_id'] == 0 ? 'Начальный остаток' : 'Приход № ${line['entry_id']}'} · ${_date(line['date'])}\n${_money(line['amount_cents'])}',
                            busy
                                ? null
                                : () => _edit('source', {...account, ...line}),
                          ),
                        ),
                    ],
                  ),
              ],
            ],
          ),
          if (report != null)
            _Block(
              children: [
                Text(report['title'], style: theme.titleLarge),
                _Button(
                  Icons.calendar_today_outlined,
                  _date(report['day']),
                  busy ? null : _day,
                ),
                _Line('На начало дня', _money(report['opening_cents'])),
                _Line('Принято', _money(report['income_cents'])),
                _Line('Выдано', _money(report['expense_cents'])),
                _Line('На конец дня', _money(report['closing_cents'])),
                if (report['limit_cents'] != null)
                  _Line('Лимит на конец дня', _money(report['limit_cents'])),
                if ((report['excess_cents'] ?? 0) > 0)
                  _Line('Сверх лимита', _money(report['excess_cents'])),
                if (report['complete'] != true)
                  const ReceiptHint(
                    'Это выписка по подотчёту. Для КО-4 нужна сверка всех кассовых операций за день.',
                    tone: ReceiptTone.review,
                  ),
                for (final text
                    in (report['discrepancies'] as List? ?? const []))
                  Text(text),
                for (final shift in _rows(report['shifts']))
                  Text(
                    'Смена № ${shift['id']} · ${shift['cashier_name']} · ${shift['status'] == 'closed' ? 'разница ${_money(shift['difference_cents'])}' : 'открыта'}',
                  ),
                Text('Журнал ордеров', style: theme.titleMedium),
                for (final order in _rows(report['orders']))
                  _Line(
                    '${order['series']} № ${order['number']} · ${switch (order['status']) {
                      'executed' => 'Исполнен',
                      'cancelled' => 'Аннулирован',
                      _ => 'Подготовлен',
                    }}',
                    _money(order['amount_cents']),
                  ),
                for (final id in _rows(
                  report['orders'],
                ).map((order) => order['purchase_id']).whereType<int>().toSet())
                  _Button(
                    Icons.description_outlined,
                    'Открыть заявку № $id и документы',
                    busy ? null : () => _open(id),
                  ),
                if (scope.can('advance.account'))
                  for (final item in _rows(report['entries']))
                    if (item['order_number'] == null &&
                        item['source'] != 'purchase')
                      _Button(
                        Icons.post_add,
                        'Зарегистрировать ордер к движению № ${item['id']} · ${_money(item['delta_cents'])}',
                        busy
                            ? null
                            : () => _edit('record', {
                                ...account,
                                'entry_id': item['id'],
                                'entry_source': item['source'],
                                'entry_day': report['day'],
                                'entry_series': (item['delta_cents'] as int) > 0
                                    ? 'ПКО'
                                    : 'РКО',
                                'amount_cents': (item['delta_cents'] as int)
                                    .abs(),
                              }),
                      ),
              ],
            ),
        ],
      ],
    );
  }
}
