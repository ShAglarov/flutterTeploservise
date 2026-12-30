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

class _SelectionChanged implements Exception {
  const _SelectionChanged();
}

class _PurchasePage {
  final keys = <String>[];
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

class _PurchaseReportState extends ConsumerState<_PurchaseReport>
    with FinanceLiveState<_PurchaseReport> {
  static const _draftKey = 'ui/reports/purchases';
  static const _own = ['q', 'status', 'comparison', 'incident_id'];
  late final _sync = financeSyncFor(widget.api);
  bool _denied = false;
  bool _queued = false;
  bool _visible = true;
  String? _draftError;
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
    if (!mounted ||
        _denied ||
        _sync?.denied == true ||
        !identical(ref.read(financeApiProvider), widget.api)) {
      return false;
    }
    final rights = ref.read(permissionStateProvider);
    return _PurchaseReport.canRead(rights) && _grants == _access(rights);
  }

  @override
  void initState() {
    super.initState();
    _sync?.addListener(_checkAccess);
    _restore();
  }

  void _checkAccess() {
    if (mounted && !_denied && _sync?.denied == true) {
      setState(() {
        _denied = true;
        _page = null;
        _query = {};
        _queued = false;
      });
    }
  }

  Future<void> _restore() async {
    if (!_allowed()) return;
    if (_sync != null) {
      _busy = true;
      try {
        final saved = await _sync.readDraft(_draftKey);
        if (!_allowed()) return;
        _query = {
          if (saved != null)
            for (final key in _own)
              if (saved[key] != null) key: saved[key],
          ..._query,
        };
      } catch (_) {
        _draftError = 'Не удалось прочитать сохранённые фильтры закупок.';
      } finally {
        _busy = false;
      }
    }
    if (_allowed()) await _load(_query);
  }

  Future<void> _persist() async {
    if (_sync == null || !_allowed()) return;
    final own = {
      for (final key in _own)
        if (_query[key] != null &&
            (key != 'incident_id' || _query[key] != widget.query[key]))
          key: _query[key],
    };
    try {
      if (own.isEmpty) {
        await _sync.deleteDraft(_draftKey);
      } else {
        await _sync.saveDraft(_draftKey, own);
      }
      if (_allowed()) setState(() => _draftError = null);
    } catch (_) {
      if (_allowed()) {
        setState(
          () => _draftError = own.isEmpty
              ? 'Не удалось удалить сохранённые фильтры закупок.'
              : 'Не удалось сохранить фильтры закупок.',
        );
      }
    }
  }

  Future<void> _refresh() async {
    _checkAccess();
    if (!_allowed()) return;
    if (_busy || !_visible) {
      _queued = true;
      return;
    }
    await _load(_query, refresh: true);
  }

  @override
  void dispose() {
    _sync?.removeListener(_checkAccess);
    _scroll.dispose();
    super.dispose();
  }

  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<_PurchasePage> _fetch(_Json query, [_PurchasePage? previous]) async {
    final params = {
      ...query,
      if (previous != null) 'offset': previous.rows.length,
      if (previous != null) 'snapshot': previous.snapshot,
    };
    final data = await widget.api.get('/reports/purchases', query: params);
    final page = _PurchasePage(data);
    page.keys.add(financeReadKey('/reports/purchases', query: params));
    if (page.organisation != widget.report.organisationId ||
        page.offset != (previous?.rows.length ?? 0) ||
        page.offset + page.rows.length > page.count ||
        (previous != null &&
            (page.snapshot != previous.snapshot ||
                page.count != previous.count ||
                page.rows.isEmpty))) {
      throw const _SelectionChanged();
    }
    return page;
  }

  Future<void> _load(
    _Json query, {
    bool append = false,
    bool refresh = false,
  }) async {
    if (_busy || !_allowed()) return;
    final old = _page;
    final persist = !append && !refresh && !identical(_query, query);
    setState(() {
      _error = null;
      _busy = true;
      _queued = false;
    });
    try {
      final page = await _fetch(query, append ? old : null);
      if (!_allowed()) return;
      if (append) {
        page.keys.insertAll(0, old!.keys);
        page.rows.insertAll(0, old.rows);
      } else if (refresh && old != null) {
        // Keep the list and form mounted. Never mix pages of different snapshots.
        if (page.snapshot == old.snapshot && page.count == old.count) {
          page.keys.addAll(old.keys.skip(1));
          page.rows.addAll(old.rows.skip(page.rows.length));
        } else {
          final target = min(old.rows.length, page.count);
          while (page.rows.length < target) {
            final next = await _fetch(query, page);
            if (!_allowed()) return;
            page.keys.addAll(next.keys);
            page.rows.addAll(next.rows);
          }
        }
      } else {
        _query = {...query, ...page.dates};
        _top();
      }
      setState(() => _page = page);
      if (persist) await _persist();
    } catch (error) {
      if (!_allowed()) return;
      final code = error is DioException ? error.response?.statusCode : null;
      final stale = code == 409 || error is _SelectionChanged;
      setState(() {
        if (stale || const {401, 403, 404}.contains(code)) _page = null;
        _error = stale
            ? 'Заявки изменились. Обновите отчёт.'
            : financeError(error);
      });
      if (!refresh || _page == null) _top();
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_queued && _visible) await _refresh();
      }
    }
  }

  Future<void> _open(int id) async {
    if (!_allowed() || _busy) return;
    await Navigator.of(context).pushNamed('/finance/purchase', arguments: id);
    if (_allowed()) await _refresh();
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
    watchFinance(widget.api, _refresh);
    _visible = ModalRoute.isCurrentOf(context) ?? true;
    if (_queued && _visible && !_busy) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _queued && _visible && !_busy) _refresh();
      });
    }
    final rights = ref.watch(permissionStateProvider);
    if (_denied ||
        _sync?.denied == true ||
        !_PurchaseReport.canRead(rights) ||
        _grants != _access(rights)) {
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
            onPressed: _busy ? null : _refresh,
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
                      SliverToBoxAdapter(
                        child: FinanceSyncBar(
                          api: widget.api,
                          keys: _page?.keys ?? const [],
                        ),
                      ),
                      if (_draftError != null)
                        SliverToBoxAdapter(
                          child: _Panel(children: [Text(_draftError!)]),
                        ),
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
                                onPressed: _busy ? null : _refresh,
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
                          key: const ValueKey('purchase-controls'),
                          child: _Panel(
                            children: [
                              _SectionTitle(
                                widget.report.organisation,
                                Icons.shopping_bag_outlined,
                              ),
                              Text(
                                'Обновлено ${page.stamp}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _Action(
                                    _period(page.start, page.end),
                                    _busy ? null : () => _calendar(page),
                                    icon: Icons.date_range_outlined,
                                    hint: 'Задать период закупок',
                                  ),
                                  _Action(
                                    'Текущий месяц',
                                    _busy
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
                                    icon: Icons.today_rounded,
                                  ),
                                ],
                              ),
                              const _Hint(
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
                            icon: Icons.analytics_outlined,
                            children: [
                              if (page.count == 0)
                                const Text(
                                  'Нет заявок за выбранный период с этими фильтрами. Увеличьте период или снимите фильтры.',
                                )
                              else ...[
                                Text('Совершено покупок · ${page.actualCount}'),
                                if (page.actualCount > 0)
                                  const _Hint(
                                    'Для расчёта отклонения сравниваем факт до возвратов со сметой совершённых покупок.',
                                  ),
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
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              child: _Action(
                                'Показать ещё · ${page.rows.length} из ${page.count}',
                                _busy
                                    ? null
                                    : () => _load(_query, append: true),
                                icon: Icons.expand_more_rounded,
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
  bool _edited = false;
  bool _updated = false;

  @override
  void didUpdateWidget(_PurchaseFilters oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_edited && oldWidget.page.snapshot != widget.page.snapshot) {
      _updated = true;
    }
  }

  void _set(String key, Object? value) {
    _edited = true;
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
      leading: Icon(Icons.tune_rounded, color: _accent(context)),
      subtitle: _updated
          ? const Text(
              'Данные закупок обновились. Введённые фильтры сохранены.',
            )
          : null,
      maintainState: true,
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
                  prefixIcon: Icon(Icons.search_rounded),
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
                  helperText: 'Только цифры из карточки инцидента',
                  helperMaxLines: 3,
                  prefixIcon: Icon(Icons.tag_rounded),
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
                  hint: field.key == 'comparison'
                      ? 'Выберите экономию, перерасход или заявки без покупки.'
                      : 'Показывает заявки на выбранном этапе согласования и покупки.',
                  options: options[field.key]!,
                  selected: _draft[field.key],
                  change: (key) => setState(() => _set(field.key, key)),
                ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  _Action(
                    'Сбросить',
                    widget.apply == null
                        ? null
                        : () => widget.apply!(widget.page.dates),
                    icon: Icons.restart_alt_rounded,
                  ),
                  _Action(
                    'Применить',
                    widget.apply == null
                        ? null
                        : () {
                            if (_form.currentState!.validate()) {
                              widget.apply!({..._draft});
                            }
                          },
                    icon: Icons.check_rounded,
                    primary: true,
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
        if (!total && (values['reserved_cents'] ?? 0) > 0) ...[
          _Amount('Денежный резерв', values['reserved_cents']),
          _Amount('Высвобождено из резерва', values['released_reserve_cents']),
        ],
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
            strong: true,
            colour: variance == 0
                ? _accent(context)
                : _flowColour(context, variance < 0),
            icon: variance == 0
                ? Icons.check_rounded
                : variance < 0
                ? Icons.savings_outlined
                : Icons.trending_up_rounded,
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
        _Action(
          'Решение и версии цен',
          open,
          icon: Icons.open_in_new_rounded,
          hint: 'Открыть карточку закупки и решения по смете',
        ),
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
          const Divider(height: 20),
          amounts,
        ],
      ],
    );
  }
}
