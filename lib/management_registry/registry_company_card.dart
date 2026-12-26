part of 'management_registry_screen.dart';

enum _CompanyTab {
  houses('Дома', Icons.apartment_rounded),
  licenses('Лицензии', Icons.description_outlined),
  profile('Реквизиты', Icons.badge_outlined),
  history('История', Icons.history_rounded);

  const _CompanyTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

String _houseCount(int count) {
  final plural = switch (count % 100) {
    >= 11 && <= 14 => 'домов',
    _ => switch (count % 10) {
      1 => 'дом',
      2 || 3 || 4 => 'дома',
      _ => 'домов',
    },
  };
  return '$count $plural';
}

class _CompanyCard extends StatefulWidget {
  const _CompanyCard({
    required this.row,
    required this.rights,
    required this.canSeeLocal,
    this.asOf,
    this.knownAt,
    this.territory,
  });
  final RegistryData row;
  final RegistryAccess rights;
  final bool canSeeLocal;
  final String? asOf, knownAt, territory;
  @override
  State<_CompanyCard> createState() => _CompanyCardState();
}

class _CompanyCardState extends State<_CompanyCard> {
  final _scroll = ScrollController(keepScrollOffset: false);
  final _search = TextEditingController();
  Timer? _debounce;
  _CompanyTab tab = _CompanyTab.houses;
  bool showFilters = false, expanded = false, mine = false;
  String query = '';
  String get city => _text(widget.territory);
  Set<String> get numbers => _items(
    widget.row['licenses'],
  ).map((l) => _text(l['number'])).where((v) => v.isNotEmpty).toSet();

  int offset = 0, historyOffset = 0;
  String basis = '', license = '', state = '', order = 'address';
  bool get writable =>
      widget.row['archived'] != true &&
      widget.asOf == null &&
      widget.knownAt == null &&
      widget.rights.canEditCompanies &&
      widget.row['revision'] != null;

  @override
  void didUpdateWidget(covariant _CompanyCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.territory != oldWidget.territory) offset = 0;
    if ((mine && !widget.canSeeLocal) ||
        (license.isNotEmpty && !numbers.contains(license))) {
      if (!widget.canSeeLocal) mine = false;
      if (!numbers.contains(license)) license = '';
      offset = 0;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _goTo(_CompanyTab page) {
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      tab = page;
      expanded = false;
    });
  }

  void _resetHouses({String number = ''}) {
    _debounce?.cancel();
    _search.clear();
    setState(() {
      query = basis = state = '';
      mine = showFilters = false;
      license = number;
      order = 'address';
      offset = 0;
    });
  }

  void _find(String value, {bool now = false}) {
    _debounce?.cancel();
    void apply() => setState(() {
      query = value.trim();
      offset = 0;
    });
    if (now || value.isEmpty) {
      apply();
    } else {
      _debounce = Timer(const Duration(milliseconds: 350), apply);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final pad = box.maxWidth < 440 ? 13.0 : 20.0;
      final nav = _tabs(context);
      // A sliver keeps navigation close at hand for a long list, but a
      // keyboard or an enlarged font must still leave room for the content.
      final pin =
          box.maxHeight > 280 * MediaQuery.textScalerOf(context).scale(1);
      return IosGlassCard(
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          child: CustomScrollView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 16, pad, 6),
                  child: _identity(context, compact: box.maxWidth < 440),
                ),
              ),
              if (pin)
                PinnedHeaderSliver(child: nav)
              else
                SliverToBoxAdapter(child: nav),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 16, pad, 20),
                  child: switch (tab) {
                    _CompanyTab.houses => _houses(context),
                    _CompanyTab.licenses => _licenses(context),
                    _CompanyTab.profile => _profile(context),
                    _CompanyTab.history => _history(context),
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _identity(BuildContext context, {required bool compact}) {
    final r = widget.row;
    final accent = _accentText(context);
    final counts = _map(r['counts']);
    final total = _integer(counts['total']);
    final linked = widget.canSeeLocal ? _integer(counts['mine']) : null;
    final title = Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: accent.withAlpha(25),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Icon(Icons.business_rounded, color: accent, size: 25),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  _text(r['name'], 'Организация № ${r['id']}'),
                  style: _strong.copyWith(
                    fontSize: compact ? 17 : 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_text(r['inn']).isNotEmpty)
                Text(
                  'ИНН ${r['inn']}',
                  style: _muted(context).copyWith(fontSize: 13),
                ),
            ],
          ),
        ),
      ],
    );
    // The company endpoint always reports region-wide totals. City and
    // filter counts come exclusively from the paged house response.
    final summary = Semantics(
      expanded: expanded,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => expanded = !expanded),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: Theme.of(context).colorScheme.onSurface.withAlpha(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('По всей республике', style: _muted(context)),
                    Text(
                      _cardLine([
                        if (total != null) _houseCount(total),
                        if (linked != null) '$linked на моей карте',
                      ]),
                      style: _strong.copyWith(fontSize: 14),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                expanded ? Icons.expand_less : Icons.expand_more,
                size: 20,
                color: accent,
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            if (total == null) return title;
            final scale = MediaQuery.textScalerOf(context).scale(1);
            if (box.maxWidth < 540 * scale) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [title, _gap, summary],
              );
            }
            return Row(
              children: [
                Expanded(child: title),
                const SizedBox(width: 14),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .47),
                  child: summary,
                ),
              ],
            );
          },
        ),
        if (expanded) ...[
          _gap,
          _values(context, {
            for (final e in _bases.entries) e.value: counts[e.key],
            if ((_integer(counts['basis_review']) ?? 0) > 0)
              'Основание уточняется': counts['basis_review'],
          }),
          if (linked != null)
            Text(
              '«На моей карте» означает, что адрес связан с карточкой дома вашей организации. Сверка с ГИС ЖКХ проводится отдельно.',
              style: _muted(context),
            ),
        ],
        if (widget.asOf != null)
          _info(context, 'Дома на ${_date(widget.asOf)}'),
        if (widget.knownAt != null)
          _info(
            context,
            'Было известно на ${_date(widget.knownAt)}. Изменения отключены.',
          ),
        if (r['archived'] == true)
          _info(
            context,
            'Архивная карточка. Назначение новых домов недоступно.',
          ),
        if (r['merged_into'] != null)
          OutlinedButton(
            onPressed: () => _open(
              context,
              companyId: r['merged_into'],
              asOf: widget.asOf,
              knownAt: widget.knownAt,
              territory: widget.territory,
            ),
            child: const Text('Открыть объединённую карточку'),
          ),
      ],
    );
  }

  Widget _tabs(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = _accentText(context);
    return Material(
      color: colors.surface,
      child: LayoutBuilder(
        builder: (context, box) {
          final width =
              box.maxWidth / MediaQuery.textScalerOf(context).scale(1);
          final columns = width < 333 ? 2 : 4;
          final icons = width >= 500;
          return Column(
            children: [
              for (var start = 0; start < 4; start += columns)
                Row(
                  children: [
                    for (final item
                        in _CompanyTab.values.skip(start).take(columns))
                      Expanded(
                        flex: columns == 2
                            ? 10
                            : switch (item) {
                                _CompanyTab.houses => 8,
                                _CompanyTab.profile => 12,
                                _ => 10,
                              },
                        child: Semantics(
                          selected: item == tab,
                          button: true,
                          child: InkWell(
                            onTap: () => _goTo(item),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 48),
                              padding: const EdgeInsets.symmetric(
                                vertical: 9,
                                horizontal: 3,
                              ),
                              decoration: BoxDecoration(
                                color: item == tab
                                    ? accent.withAlpha(16)
                                    : null,
                                border: Border(
                                  bottom: BorderSide(
                                    color: item == tab
                                        ? accent
                                        : colors.onSurface.withAlpha(28),
                                    width: item == tab ? 2.5 : 1,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (icons) ...[
                                    Icon(
                                      item.icon,
                                      size: 18,
                                      color: item == tab
                                          ? accent
                                          : colors.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Flexible(
                                    child: Text(
                                      item.label,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 1.25,
                                        fontWeight: item == tab
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: item == tab
                                            ? accent
                                            : colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _heading(String label) => Semantics(
    header: true,
    child: Text(
      label,
      style: _strong.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
    ),
  );

  Widget _profile(BuildContext context) {
    final r = widget.row;
    final dates = _map(r['dates']);
    final summaries = _items(r['summaries']);
    final originals =
        widget.rights.allows('originals') &&
        widget.rights.territories.isEmpty &&
        widget.knownAt == null;
    final curate = writable && widget.rights.allows('curate');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading('Сведения об организации'),
        _gap,
        if (r['full_name'] != null && r['full_name'] != r['name']) ...[
          SelectableText(
            _text(r['full_name']),
            style: _strong.copyWith(fontSize: 14),
          ),
          _gap,
        ],
        _values(context, {
          if (r['aliases'] is List)
            'Прежние названия': (r['aliases'] as List).join(', '),
          'ИНН': r['inn'],
          'Правовая форма': r['legal_form'],
          'ОГРН / ОГРНИП': r['ogrn'],
          'Адрес': r['address'],
          'Телефон': r['phone'],
          'Эл. почта': r['email'],
        }),
        if (writable)
          OutlinedButton.icon(
            onPressed: () =>
                _editCompany(context, widget.rights, r, r['revision']),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Изменить реквизиты'),
          ),
        if (dates.isNotEmpty || originals) ...[
          const Divider(height: 32),
          _heading('Источники сведений'),
          _gap,
          _values(context, {
            for (final e in dates.entries) _source(e.key): _date(e.value),
          }),
          if (originals)
            TextButton.icon(
              icon: const Icon(Icons.table_rows_outlined),
              label: const Text('Строки из загруженных файлов'),
              onPressed: () =>
                  _dialog<void>(context, _OriginalRows(row: r, company: true)),
            ),
        ],
        if (summaries.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            title: const Text('Сводка реестра организаций', style: _strong),
            children: [
              Text(
                'Здесь указаны итоги из файла ГЖИ на дату документа. Список конкретных адресов смотрите во вкладке «Дома».',
                style: _muted(context),
              ),
              _gap,
              for (final s in summaries) ...[
                Text(
                  [
                    _text(s['territory']),
                    _date(s['as_of']),
                  ].where((v) => v.isNotEmpty).join(' · '),
                  style: _strong,
                ),
                _gap,
                _values(context, {
                  'По лицензии': s['licensed'],
                  'Временно': s['temporary'],
                  'Всего по сводке': s['total'],
                  'Площадь, м²': s['area'],
                  'Подтверждено на дату документа': s['matched_total'],
                  'Разница со сводкой': s['difference'],
                }),
                Text(
                  s['difference'] == null
                      ? 'Нет сопоставимых данных на дату документа.'
                      : 'Разница показывает, на сколько подтверждённых адресов больше или меньше, чем в сводке ГЖИ.',
                  style: _muted(context),
                ),
              ],
            ],
          ),
        if (curate) ...[
          const Divider(height: 32),
          PopupMenuButton<String>(
            tooltip: 'Архив и дубликаты',
            onSelected: (mode) =>
                _companyAction(context, widget.rights, r, mode),
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'archive',
                child: Text('Перенести в архив'),
              ),
              if (_text(r['inn']).isNotEmpty)
                const PopupMenuItem(
                  value: 'merge',
                  child: Text('Объединить дубликаты'),
                ),
            ],
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Архив и дубликаты'),
                  Icon(Icons.arrow_drop_down_rounded, size: 20),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _licenses(BuildContext context) {
    final licenses = _items(widget.row['licenses']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading('Лицензии организации · ${licenses.length}'),
        _gap,
        if (licenses.isEmpty)
          Text('Сведения о лицензиях не поступали.', style: _muted(context)),

        for (final entry in licenses)
          _license(context, entry, single: licenses.length == 1),
      ],
    );
  }

  Widget _license(
    BuildContext context,
    RegistryData entry, {
    required bool single,
  }) {
    final title = Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('№ ${_text(entry['number'], 'не указан')}', style: _strong),
        if (_text(entry['status']).isNotEmpty)
          _badge(
            entry['status'] == 'Без отметки о прекращении'
                ? 'В реестре нет сведений о прекращении'
                : _text(entry['status']),
            entry['status'] == 'Прекращена'
                ? AppTheme.orange(context)
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
      ],
    );
    final details = <Widget>[
      _values(context, {
        'Выдана': _date(entry['issued_on']),
        'Кем выдана': entry['authority'],
        'Номер приказа': entry['order_number'],
        'Дата приказа': _date(entry['order_date']),
        'Сведения на': _date(entry['as_of']),
        'Прекращена': _date(entry['terminated_on']),
        'Продлена до': _date(entry['renewed_until']),
        'Переоформлена': _date(entry['reissued_on']),
        'Решение': entry['decision'],
      }),
      for (final event in _items(entry['events']))
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: SelectableText(
            [
              _date(event['date']),
              switch (event['type']) {
                'reissue' => 'Переоформление',
                'duplicate' => 'Выдан дубликат',
                'court' => 'Решение суда',
                'termination' => 'Прекращение',
                'renewal' => 'Продление',
                _ => _text(event['type']),
              },
              if (_text(event['number']).isNotEmpty) '№ ${event['number']}',
              _text(event['description']),
            ].where((s) => s.isNotEmpty).join(' · '),
          ),
        ),
      if (_text(entry['number']).isNotEmpty)
        TextButton.icon(
          icon: const Icon(Icons.apartment_rounded, size: 18),
          onPressed: () {
            _resetHouses(number: _text(entry['number']));
            _goTo(_CompanyTab.houses);
          },
          label: const Text('Показать дома этой лицензии'),
        ),
    ];
    if (single) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [title, _gap, ...details],
      );
    }
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: title,
      children: details,
    );
  }

  Widget _history(BuildContext context) {
    final history = _items(widget.row['history']);
    // Page releases, not rows. Hundreds of assignments in one file
    // should not obscure the next change of company details.
    final grouped = <int?, List<RegistryData>>{};
    for (final e in history) {
      (grouped[_integer(e['revision'])] ??= []).add(e);
    }
    final start = historyOffset >= grouped.length ? 0 : historyOffset;
    final page = grouped.values.skip(start).take(10).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading('История изменений'),
        _gap,
        if (history.isEmpty)
          Text('Изменения не зарегистрированы.', style: _muted(context)),
        if (grouped.length > 10)
          _Pager(
            total: grouped.length,
            offset: start,
            limit: 10,
            onPage: (o) => setState(() => historyOffset = o),
          ),
        for (final entries in page) ...[
          if (entries != page.first) const Divider(height: 32),
          _release(context, entries),
        ],
      ],
    );
  }

  Widget _release(BuildContext context, List<RegistryData> entries) {
    final r = widget.row;
    final head = entries.first;
    final changes = <String, List<RegistryData>>{};
    for (final e in entries) {
      final kind = e['house_id'] != null
          ? 'Записи об управлении домами'
          : switch (e['description']) {
              'Лицензия' => 'Изменения лицензий',
              'Сводка' => 'Сводки по территориям',
              _ => _text(e['description'], 'Изменения'),
            };
      (changes[kind] ??= []).add(e);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _cardLine([
            _publicationTime(head['created_at'] ?? head['published_at']),
            _source(head['source']),
          ]),
          style: _strong.copyWith(color: _accentText(context)),
        ),
        for (final group in changes.entries)
          if (group.value.length == 1)
            _event(context, group.value.single)
          else
            _ChangeGroup(
              key: ValueKey((head['revision'], group.key)),
              title: group.key,
              rows: group.value,
              buildRow: _event,
            ),
        if ((_integer(head['revision']) ?? 0) > 0)
          TextButton.icon(
            onPressed: () => _dialog<void>(
              context,
              _VersionDiff(
                before: _integer(head['revision'])! - 1,
                after: _integer(head['revision'])!,
                query: _text(r['inn'], _text(r['name'])),
              ),
            ),
            icon: const Icon(Icons.difference_outlined, size: 18),
            label: Text('Сравнить версию ${head['revision']} с предыдущей'),
          ),
      ],
    );
  }

  Widget _event(BuildContext context, RegistryData e) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 12),
      Text(switch (e['description']) {
        'Реквизиты УО' => 'Реквизиты организации',
        _ => _text(e['description'], 'Версия ${e['revision']}'),
      }, style: _strong),
      _rowMeta(
        context,
        _cardLine([
          _text(_bases[e['basis']]),
          _doc(e),
          _period(e),
          if (_text(e['as_of']).isNotEmpty) 'Сведения на ${_date(e['as_of'])}',
          _text(e['reason']),
        ]),
      ),
      if (e['house_id'] != null)
        TextButton(
          onPressed: () => _open(
            context,
            houseId: e['house_id'],
            asOf: widget.asOf,
            knownAt: widget.knownAt,
            territory: widget.territory,
          ),
          child: Text('Карточка дома № ${e['house_id']}'),
        ),
    ],
  );

  static const _statuses = {
    '': 'Действующие дома',
    'future': 'Будущие назначения',
    'excluded': 'Исключённые дома',
    'conflict': 'Спорные назначения',
  };

  Widget _houseToolbar(BuildContext context, bool active) {
    final accent = _accentText(context);
    return LayoutBuilder(
      builder: (context, box) {
        final full =
            box.maxWidth >= 405 * MediaQuery.textScalerOf(context).scale(1);
        void toggle() {
          FocusScope.of(context).unfocus();
          setState(() => showFilters = !showFilters);
        }

        return Row(
          children: [
            Expanded(
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _search,
                builder: (context, value, _) => TextField(
                  key: const ValueKey('company-house-search'),
                  controller: _search,
                  onChanged: _find,
                  onSubmitted: (v) => _find(v, now: true),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded, size: 21),
                    hintText: full
                        ? 'Адрес дома или номер документа'
                        : 'Найти адрес',
                    hintMaxLines: 1,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    suffixIcon: value.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            tooltip: 'Очистить поиск по домам',
                            onPressed: () {
                              _search.clear();
                              _find('');
                            },
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Фильтры домов',
              child: Semantics(
                expanded: showFilters,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    minimumSize: const Size(46, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    side: BorderSide(
                      color: accent.withAlpha(active || showFilters ? 145 : 65),
                    ),
                    backgroundColor: accent.withAlpha(
                      active || showFilters ? 30 : 10,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: toggle,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.tune_rounded, size: 20),
                      if (full) ...[
                        const SizedBox(width: 6),
                        Text(showFilters ? 'Скрыть' : 'Фильтры'),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _filters(List<Widget> fields) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final twoColumns =
          width >= 460 * MediaQuery.textScalerOf(context).scale(16) / 16;
      return Wrap(
        spacing: 12,
        children: [
          for (final field in fields)
            SizedBox(
              width: twoColumns ? (width - 12) / 2 : width,
              child: field,
            ),
        ],
      );
    },
  );

  Widget _houses(BuildContext context) {
    final choices = numbers;
    final options = [
      if (license.isNotEmpty) 'Лицензия № $license',
      if (basis.isNotEmpty) _bases[basis]!,
      if (state.isNotEmpty) _statuses[state]!,
      if (mine) 'На моей карте',
      if (order != 'address') _sortNames[order]!,
    ];
    final hasCriteria = query.isNotEmpty || options.isNotEmpty;
    final heading = switch (state) {
      'future' => 'Предстоящие назначения',
      'excluded' => 'Дома, которыми УК управляла раньше',
      'conflict' => 'Спорные назначения',
      _ => 'Дома в управлении',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(heading),
        _gap,
        _houseToolbar(context, options.isNotEmpty),
        if (showFilters) ...[
          _filters([
            _dropdown(
              'Управление',
              state,
              _statuses,
              (v) => setState(() {
                state = v;
                offset = 0;
              }),
              multiline: true,
            ),
            _dropdown(
              'Основание',
              basis,
              {'': 'Все основания', ..._bases},
              (v) => setState(() {
                basis = v;
                if (basis.isNotEmpty && basis != 'license_registry') {
                  license = '';
                }
                offset = 0;
              }),
              multiline: true,
            ),
            if (choices.isNotEmpty)
              _dropdown(
                'Лицензия',
                license,
                {
                  '': 'Все лицензии',
                  for (final n in choices) n: 'Лицензия № $n',
                },
                (v) => setState(() {
                  license = v;
                  if (license.isNotEmpty) basis = '';
                  offset = 0;
                }),
                multiline: true,
              ),
            _dropdown(
              'Сортировка по домам',
              order,
              _sortNames,
              (v) => setState(() {
                order = v;
                offset = 0;
              }),
              multiline: true,
            ),
          ]),
          if (widget.canSeeLocal)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: mine,
              onChanged: (v) => setState(() {
                mine = v == true;
                offset = 0;
              }),
              title: const Text('Только дома на моей карте'),
            ),
        ],
        if (hasCriteria)
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!showFilters && options.isNotEmpty)
                Text(_cardLine(options), style: _strong.copyWith(fontSize: 13)),
              TextButton.icon(
                onPressed: _resetHouses,
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('Сбросить условия'),
              ),
            ],
          ),
        _gap,
        _Load(
          request: registryRequest('/houses', {
            'company_id': widget.row['id'],
            if (city.isNotEmpty) ...{
              'territory': city,
              'territory_exact': true,
            },
            'limit': 12,
            'offset': offset,
            'as_of': ?widget.asOf,
            'known_at': ?widget.knownAt,
            if (license.isNotEmpty) 'license_number': license,
            if (state.isNotEmpty) 'status': state,
            if (basis.isNotEmpty) 'basis': basis,
            if (query.isNotEmpty) 'q': query,
            if (mine && widget.canSeeLocal) 'mine': true,
            'sort': order,
          }),
          builder: (response) {
            final items = _items(response['items']);
            final total = _integer(response['total']) ?? items.length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: _accentText(context),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        _cardLine([
                          city.isNotEmpty ? city : 'Все города',
                          _houseCount(total),
                        ]),
                        style: _strong.copyWith(color: _accentText(context)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                if (items.isEmpty) ...[
                  Text(
                    offset > 0
                        ? 'Список изменился. Вернитесь на первую страницу.'
                        : hasCriteria
                        ? 'По вашим условиям ничего не найдено. Измените запрос или сбросьте условия.'
                        : city.isEmpty
                        ? 'В реестре пока нет домов под управлением этой организации.'
                        : 'Здесь у организации нет домов в управлении. Выберите другой город в списке организаций.',
                    style: _muted(context).copyWith(fontSize: 14),
                  ),
                  if (offset > 0)
                    TextButton(
                      onPressed: () => setState(() => offset = 0),
                      child: const Text('К началу'),
                    ),
                ] else ...[
                  Text(
                    'Выберите адрес, чтобы увидеть документы и историю управления.',
                    style: _muted(context),
                  ),
                  const SizedBox(height: 10),
                  for (final h in items) ...[
                    const Divider(height: 1),
                    _houseRow(context, h),
                  ],
                ],
                if (total > 12)
                  _Pager(
                    offset: offset,
                    total: total,
                    limit: 12,
                    onPage: (v) {
                      setState(() => offset = v);
                      _goTo(_CompanyTab.houses);
                    },
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _houseRow(BuildContext context, RegistryData h) {
    final selected = _map(h['selected_period']);
    final period = selected.isNotEmpty ? selected : h;
    final label = switch (state) {
      'future' => 'Будущее назначение',
      'excluded' => 'Завершённое управление',
      'conflict' => 'Спорное назначение',
      _ => '',
    };

    final linked = (h['location_ids'] as List?)?.isNotEmpty == true;
    final document = _doc(period);
    final type = switch (period['basis']) {
      'license_registry' => 'Лицензия',
      'temporary_order' => 'Постановление',
      _ => 'Документ',
    };
    final details = _cardLine([
      if (document.isNotEmpty) '$type $document',
      _period(period),
    ]);
    return Semantics(
      button: true,
      hint: 'Открыть карточку дома',
      child: InkWell(
        onTap: () => _open(
          context,
          houseId: h['id'],
          asOf: widget.asOf,
          knownAt: widget.knownAt,
          territory: widget.territory,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _text(h['address'], 'Адрес уточняется'),
                      style: _strong.copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (selected.isNotEmpty && label.isNotEmpty)
                          _badge(
                            label,
                            state == 'conflict'
                                ? AppTheme.orange(context)
                                : Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                          ),
                        _badge(_basis(period), _color(context, period)),
                        if (widget.canSeeLocal)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                linked
                                    ? Icons.map_outlined
                                    : Icons.link_off_rounded,
                                size: 15,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  linked
                                      ? 'На моей карте'
                                      : 'Не связан с картой',
                                  style: _muted(context),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    if (details.isNotEmpty) _rowMeta(context, details),
                    if (selected.isNotEmpty &&
                        (state.isNotEmpty || h['basis'] != period['basis']))
                      _rowMeta(
                        context,
                        _cardLine([
                          'На дату просмотра — ${_name(h)}',
                          if (h['basis'] != null ||
                              h['status'] == 'basis_review')
                            _basis(h),
                        ]),
                        icon: Icons.event_outlined,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Tooltip(
                message: 'Открыть карточку дома',
                child: Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChangeGroup extends StatefulWidget {
  const _ChangeGroup({
    super.key,
    required this.title,
    required this.rows,
    required this.buildRow,
  });
  final String title;
  final List<RegistryData> rows;
  final Widget Function(BuildContext, RegistryData) buildRow;

  @override
  State<_ChangeGroup> createState() => _ChangeGroupState();
}

class _ChangeGroupState extends State<_ChangeGroup> {
  int offset = 0;
  static const limit = 10;

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final start = offset >= rows.length ? 0 : offset;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text('${widget.title} · ${rows.length}', style: _strong),
      children: [
        if (rows.length > limit)
          _Pager(
            offset: start,
            limit: limit,
            total: rows.length,
            label: 'Записи',
            onPage: (value) => setState(() => offset = value),
          ),
        for (final row in rows.skip(start).take(limit))
          widget.buildRow(context, row),
      ],
    );
  }
}
