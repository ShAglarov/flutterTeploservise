part of 'screens.dart';

class _PurchaseReport extends ConsumerStatefulWidget {
  const _PurchaseReport({
    required this.api,
    required this.query,
    required this.report,
  });

  final FinanceApi api;
  final _Report report;
  final _Json query;

  static const _grants = [
    'purchase.read',
    'purchase.create',
    'purchase.approve',
    'purchase.buy',
  ];

  static bool canRead(PermissionSnapshot rights) =>
      rights.hasPermission('finance.read') && _grants.any(rights.hasPermission);

  @override
  ConsumerState<_PurchaseReport> createState() => _PurchaseReportState();
}

class _PurchasePage {
  _PurchasePage(_Json json)
    : organisation = json['organization_id'],
      snapshot = json['snapshot'],
      offset = json['offset'],
      today = DateTime.parse(json['today']),
      start = json['from_date'],
      end = json['to_date'],
      stamp = _stamp(json['generated_at']),
      count = json['totals']['count'],
      actualCount = json['totals']['actual_count'],
      totals = json['totals'],
      rows = _items(json['rows']).toList(),
      options = {
        for (final name in ['status', 'comparison'])
          name: {
            for (final option in _items(json['options'][name]))
              option['key'] as String: option['label'] as String,
          },
      };

  final int organisation, snapshot, offset, count, actualCount;
  final DateTime today;
  final String start, end, stamp;
  final _Json totals;
  final List<_Json> rows;
  final Map<String, Map<Object, String>> options;

  _Json get dates => {'from_date': start, 'to_date': end};
}

class _PurchaseReportState extends ConsumerState<_PurchaseReport> {
  final _scroll = ScrollController(keepScrollOffset: false);
  // Search terms and status codes in the ledger refer to different entities.
  static const _sharedFilters = {
    'incident_id': 'Инцидент',
    'supplier': 'Поставщик',
    'direction': 'Направление',
    'account_id': 'Счёт',
    'house_id': 'Дом',
    'min_cents': 'Сумма от',
    'max_cents': 'Сумма до',
  };
  late _Json _query = {
    for (final key in ['from_date', 'to_date', ..._sharedFilters.keys])
      if (widget.query[key] != null) key: widget.query[key],
  };
  late final _grants = _access(ref.read(permissionStateProvider));
  _PurchasePage? _page;
  String? _error;
  bool _busy = false;

  String _access(PermissionSnapshot rights) =>
      _PurchaseReport._grants.where(rights.hasPermission).join(',');

  bool _allowed() {
    if (!mounted || !identical(ref.read(financeApiProvider), widget.api)) {
      return false;
    }
    final rights = ref.read(permissionStateProvider);
    return _PurchaseReport.canRead(rights) && _grants == _access(rights);
  }

  @override
  void initState() {
    super.initState();
    _load(_query);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _load(
    _Json query, {
    bool append = false,
    bool returning = false,
  }) async {
    if (_busy || !_allowed()) return;
    final old = _page;
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      final result = await widget.api.get(
        '/reports/purchases',
        query: {
          ...query,
          if (append) 'offset': old!.rows.length,
          if (append) 'snapshot': old!.snapshot,
        },
      );
      if (!_allowed()) return;
      final page = _PurchasePage(result);
      if (page.organisation != widget.report.organisationId) {
        setState(() {
          _page = null;
          _error = 'Организация изменилась. Откройте отчёты заново.';
        });
        return;
      }
      final unchanged =
          old != null &&
          page.snapshot == old.snapshot &&
          page.count == old.count;
      if (append) {
        if (!unchanged || page.offset != old.rows.length || page.rows.isEmpty) {
          setState(() {
            _page = null;
            _error = 'Заявки изменились. Обновите отчёт.';
          });
          _top();
          return;
        }
        page.rows.insertAll(0, old.rows);
      } else if (returning && unchanged) {
        // Preserve the position after viewing a decision, but only if access
        // and assignments still give exactly the same server selection.
        page.rows
          ..clear()
          ..addAll(old.rows);
      } else {
        _query = {...query, ...page.dates};
        _top();
      }
      setState(() => _page = page);
    } catch (error) {
      if (!_allowed()) return;
      final code = error is DioException ? error.response?.statusCode : null;
      setState(() {
        if (const {401, 403, 404, 409}.contains(code)) _page = null;
        _error = code == 409
            ? 'Заявки изменились. Обновите отчёт.'
            : financeError(error);
      });
      _top();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(int id) async {
    if (!_allowed() || _busy) return;
    await Navigator.of(context).pushNamed('/finance/purchase', arguments: id);
    if (_allowed()) _load(_query, returning: true);
  }

  Future<void> _calendar(_PurchasePage page) async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: page.today,
      currentDate: page.today,
      initialDateRange: DateTimeRange(
        start: DateTime.parse(page.start),
        end: DateTime.parse(page.end),
      ),
      builder: (_, child) => _Scoped(widget.api, child!),
    );
    if (range != null && _allowed()) {
      _load({
        ..._query,
        'from_date': _iso(range.start),
        'to_date': _iso(range.end),
      });
    }
  }

  Widget _activeFilters(_PurchasePage page) {
    const names = {
      ..._sharedFilters,
      'q': 'Поиск',
      'status': 'Статус',
      'comparison': 'Сравнение',
    };
    String label(String key) {
      final value = _query[key];
      final text = switch (key) {
        'min_cents' || 'max_cents' => formatMoney(value),
        'house_id' when value == 0 => 'Без дома',
        'house_id' || 'account_id' =>
          widget.report.options[key]?[value] ??
              widget.report.filters[names[key]] ??
              '№ $value',
        'direction' => _fixed[key]?[value] ?? value,
        'incident_id' => '№ $value',
        _ => page.options[key]?[value] ?? value,
      };
      return '${names[key]} · $text';
    }

    return Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final item in names.entries)
          if (_query.containsKey(item.key))
            InputChip(
              label: Text(label(item.key)),
              deleteButtonTooltipMessage: 'Снять фильтр «${item.value}»',
              onDeleted: _busy
                  ? null
                  : () => _load({..._query}..remove(item.key)),
            ),
        TextButton(
          onPressed: _busy ? null : () => _load(page.dates),
          child: const Text('Сбросить фильтры'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final rights = ref.watch(permissionStateProvider);
    if (!_PurchaseReport.canRead(rights) || _grants != _access(rights)) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('Права на закупки изменились. Откройте отчёт заново.'),
        ),
      );
    }
    final page = _page;
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Смета и факт'),
        ),
        actions: [
          IconButton(
            tooltip: 'Обновить закупки',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _busy ? null : () => _load(_query),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1050),
            child: Column(
              children: [
                if (_busy) const LinearProgressIndicator(),
                Expanded(
                  child: CustomScrollView(
                    controller: _scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      if (_error != null)
                        SliverToBoxAdapter(
                          child: _Panel(
                            children: [
                              Text(
                                _error!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                              if (page != null)
                                Text(
                                  'Показан предыдущий отчёт от ${page.stamp}.',
                                ),
                              TextButton(
                                onPressed: _busy ? null : () => _load(_query),
                                child: const Text('Обновить'),
                              ),
                              if (page == null && _query.length > 2)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _load({
                                          'from_date': _query['from_date'],
                                          'to_date': _query['to_date'],
                                        }),
                                  child: const Text('Сбросить фильтры'),
                                ),
                            ],
                          ),
                        ),
                      if (page != null) ...[
                        SliverToBoxAdapter(
                          child: _Panel(
                            children: [
                              Text('Обновлено ${page.stamp}'),
                              Wrap(
                                spacing: 8,
                                children: [
                                  TextButton.icon(
                                    icon: const Icon(Icons.date_range_outlined),
                                    onPressed: _busy
                                        ? null
                                        : () => _calendar(page),
                                    label: Text(_period(page.start, page.end)),
                                  ),
                                  TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _load({
                                            ..._query,
                                            'from_date': _iso(
                                              DateTime(
                                                page.today.year,
                                                page.today.month,
                                              ),
                                            ),
                                            'to_date': _iso(page.today),
                                          }),
                                    child: const Text('Текущий месяц'),
                                  ),
                                ],
                              ),
                              const Text(
                                'По дате покупки. До покупки используется дата создания заявки.',
                              ),
                              if (_query.containsKey('house_id'))
                                const Text(
                                  'По дому учитывается вся закупка, включая доли других домов.',
                                ),
                              if (_query.containsKey('min_cents') ||
                                  _query.containsKey('max_cents'))
                                const Text(
                                  'Для отбора по сумме берём полную стоимость покупки, до покупки используем смету.',
                                ),
                              if (_query.length > page.dates.length)
                                _activeFilters(page),
                              _PurchaseFilters(
                                key: ObjectKey(_query),
                                page: page,
                                query: _query,
                                apply: _busy ? null : _load,
                              ),
                            ],
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: _Panel(
                            title: 'Доступные заявки · ${page.count}',
                            children: [
                              if (page.count == 0)
                                const Text(
                                  'Нет заявок за выбранный период с этими фильтрами.',
                                )
                              else ...[
                                Text('Совершено покупок · ${page.actualCount}'),
                                _PurchaseAmounts(page.totals, total: true),
                              ],
                            ],
                          ),
                        ),
                        SliverList.builder(
                          itemCount: page.rows.length,
                          itemBuilder: (_, index) {
                            final row = page.rows[index];
                            return _PurchaseDetails(
                              row,
                              open: _busy ? null : () => _open(row['id']),
                            );
                          },
                        ),
                        if (page.rows.length < page.count)
                          SliverToBoxAdapter(
                            child: TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _load(_query, append: true),
                              child: Text(
                                'Показать ещё · ${page.rows.length} из ${page.count}',
                              ),
                            ),
                          ),
                      ],
                      const SliverToBoxAdapter(child: SizedBox(height: 32)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PurchaseFilters extends StatefulWidget {
  const _PurchaseFilters({
    super.key,
    required this.page,
    required this.query,
    required this.apply,
  });
  final _PurchasePage page;
  final _Json query;
  final ValueChanged<_Json>? apply;

  @override
  State<_PurchaseFilters> createState() => _PurchaseFiltersState();
}

class _PurchaseFiltersState extends State<_PurchaseFilters> {
  late final _draft = {...widget.query};
  final _form = GlobalKey<FormState>();

  void _set(String key, Object? value) {
    if (value == null || value == '') {
      _draft.remove(key);
    } else {
      _draft[key] = value;
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.page.options;
    return ExpansionTile(
      title: const Text('Фильтры закупок'),
      tilePadding: EdgeInsets.zero,
      children: [
        Form(
          key: _form,
          child: Column(
            spacing: 8,
            children: [
              TextFormField(
                key: const ValueKey('purchase-search'),
                initialValue: _draft['q'],
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Поиск по заявкам',
                  helperText: 'Номер, название, адрес или поставщик',
                  helperMaxLines: 3,
                  counterText: '',
                ),
                onChanged: (value) => _set('q', value.trim()),
              ),
              TextFormField(
                key: const ValueKey('purchase-incident'),
                initialValue: _draft['incident_id']?.toString(),
                decoration: const InputDecoration(
                  labelText: '№ инцидента',
                  errorMaxLines: 2,
                ),
                keyboardType: TextInputType.number,
                onChanged: (value) =>
                    _set('incident_id', int.tryParse(value.trim())),
                validator: (value) {
                  final text = value!.trim();
                  final id = int.tryParse(text) ?? 0;
                  if (text.isNotEmpty &&
                      (id <= 0 ||
                          id > 2147483647 ||
                          !RegExp(r'^\d+$').hasMatch(text))) {
                    return 'Введите номер инцидента.';
                  }
                  return null;
                },
              ),
              for (final field in const {
                'status': 'Статус заявки',
                'comparison': 'Сравнение',
              }.entries)
                _Pick(
                  field.value,
                  options: options[field.key]!,
                  selected: _draft[field.key],
                  change: (key) => setState(() => _set(field.key, key)),
                ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: widget.apply == null
                        ? null
                        : () => widget.apply!(widget.page.dates),
                    child: const Text('Сбросить'),
                  ),
                  FilledButton(
                    onPressed: widget.apply == null
                        ? null
                        : () {
                            if (_form.currentState!.validate()) {
                              widget.apply!({..._draft});
                            }
                          },
                    child: const Text('Применить'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PurchaseAmounts extends StatelessWidget {
  const _PurchaseAmounts(this.values, {this.total = false});
  final _Json values;
  final bool total;

  @override
  Widget build(BuildContext context) {
    final int? actual = values['actual_cents'];
    final int? variance = values['variance_cents'];
    final int estimate = values['estimate_cents'];
    final int? limit = values['limit_cents'];
    final bool purchased = total ? values['actual_count'] > 0 : actual != null;
    final comparable = purchased ? actual! - variance! : 0;
    final scale = purchased ? max(comparable, actual!) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Amount(
          total ? 'Смета всех заявок' : 'Смета',
          estimate,
          scale: total ? null : scale,
        ),
        if (limit != null) _Amount('Согласованный лимит', limit),
        if (!total && limit != null && limit != estimate)
          _Amount('Разница лимита и сметы', limit - estimate, signed: true),
        if (purchased) ...[
          if (total)
            _Amount('Смета совершённых покупок', comparable, scale: scale),
          _Amount(
            'Факт до возвратов',
            actual,
            scale: scale,
            colour: Theme.of(context).colorScheme.tertiary,
          ),
          _Amount(
            variance! < 0
                ? 'Экономия'
                : variance > 0
                ? 'Перерасход'
                : 'В пределах сметы',
            variance.abs(),
          ),
          if (total || values['refunded_cents'] > 0)
            _Amount('Получено возвратов', values['refunded_cents']),
          if (values['pending_refund_cents'] > 0)
            _Amount('Ожидаем возврат', values['pending_refund_cents']),
          _Amount('Чистый расход', values['net_cents'], strong: true),
        ] else
          Text(total ? 'Покупок за период нет.' : 'Покупка не проведена.'),
      ],
    );
  }
}

class _PurchaseDetails extends StatelessWidget {
  const _PurchaseDetails(this.row, {required this.open});
  final _Json row;
  final VoidCallback? open;

  @override
  Widget build(BuildContext context) {
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(
          '№ ${row['id']} · ${row['title']}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text('${_date(row['date'])} · ${row['status_label']}'),
        Text('Инцидент № ${row['incident_id']} · Версия ${row['revision']}'),
        if (row['address'].isNotEmpty) Text(row['address']),
        if (row['supplier'].isNotEmpty) Text(row['supplier']),
        TextButton(onPressed: open, child: const Text('Решение и версии цен')),
      ],
    );
    final amounts = _PurchaseAmounts(row);
    final wide =
        MediaQuery.sizeOf(context).width >=
        MediaQuery.textScalerOf(context).scale(900);
    return _Panel(
      children: [
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: info),
              const SizedBox(width: 20),
              Expanded(child: amounts),
            ],
          )
        else ...[
          info,
          amounts,
        ],
      ],
    );
  }
}
