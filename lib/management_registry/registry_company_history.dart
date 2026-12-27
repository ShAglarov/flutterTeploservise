part of 'management_registry_screen.dart';

// A publication can contain many rows for one house. Keep each event available,
// but count a registry house once and lead with its most relevant assignment.
const _periodLabels = {
  'current': 'Управляет',
  'conflict': 'Есть спор',
  'basis_review': 'Основание уточняется',
  'future': 'Запланировано',
  'ended': 'Завершено',
  'parallel': 'Дополнительная запись',
  'voided': 'Отменено',
  'superseded': 'Заменено',
  'unknown': 'Статус не указан',
};

String _periodState(RegistryData row) {
  if (row['void'] == true) return 'voided';
  final value = _text(row['period_status']);
  return _periodLabels.containsKey(value) ? value : 'unknown';
}

String _historyDocument(RegistryData e) {
  final name = switch (e['basis']) {
    'license_registry' => 'Лицензия',
    'competition' => 'Конкурс · протокол',
    'association' => 'Решение собственников · протокол',
    'temporary_order' => 'Временное управление · постановление',
    _ => 'Документ',
  };
  return [name, _doc(e)].where((s) => s.isNotEmpty).join(' ');
}

String _historyDates(RegistryData e) {
  final start = _date(e['start']);
  // End is exclusive. A nominal end under a continuing municipal order
  // is a document date, not the day on which management ceased.
  final until = e.containsKey('effective_end')
      ? e['effective_end']
      : _effectiveEnd(e);
  final end = _date(until, end: true);
  final period = [
    if (start.isNotEmpty) 'с $start',
    if (end.isNotEmpty) 'по $end',
  ].join(' ');
  final label = switch (_periodState(e)) {
    'current' => 'Управляет',
    'ended' => 'Управляла',
    'future' => 'Назначение',
    _ => 'По документу',
  };
  return [
    if (period.isNotEmpty) '$label $period',
    if (e['prolonged'] == true && _periodState(e) == 'current')
      'Временное управление продлено',
  ].join(' · ');
}

String _historyAddress(RegistryData row) {
  final address = _text(row['address']);
  if (address.isEmpty) return 'Адрес не указан в реестре';
  final city = _text(row['territory_label']);
  return city.isNotEmpty && !address.toLowerCase().contains(city.toLowerCase())
      ? '$city, $address'
      : address;
}

bool _hasNextCompany(RegistryData row) =>
    _periodState(row) == 'ended' &&
    const {'transfer', 'gap'}.contains(_map(row['successor'])['status']);

// One chronological line per effective interval. Never extend a document
// through a gap, and never describe a disputed day as a handover.
Widget _managementSteps(
  BuildContext context,
  List<RegistryData> chain,
  _CompanyCard company,
) {
  final day = _date(company.row['history_as_of'] ?? company.asOf);
  final today = company.asOf == null && company.knownAt == null;
  final accent = _accentText(context);
  final muted = _muted(context);
  final ownId = _integer(company.row['id']);

  Widget step(int index) {
    final item = chain[index];
    final previous = index == 0 ? null : chain[index - 1];
    final last = index == chain.length - 1;
    final id = _integer(item['company_id']);
    final known = id != null;
    final other = known && id != ownId;
    final conflict = item['status'] == 'conflict';
    final warning = conflict || item['missing'] == true;
    final active = last && known;
    final start = _date(item['start']);
    final end = _date(item['end'], end: true);
    final name = _text(item['company_name'], 'Название УК не указано');
    final priorId = _integer(previous?['company_id']);
    final label = switch (item['status']) {
      'conflict' => 'Указаны разные УК',
      'unknown' =>
        last
            ? 'Следующая УК в реестре не указана'
            : 'В реестре нет данных об УК',
      _ when index == 0 => '',
      _ when priorId == id => 'Продолжила управление',
      _ when priorId == null => 'Далее в реестре —',
      _ => 'Управление перешло к',
    };
    final evidence = [
      if (item['status'] == 'basis_review') 'Основание уточняется',
      if (item['basis'] != null) _historyDocument(item),
      if (item['prolonged'] == true) 'Временное управление продлено',
      if (item['missing'] == true) 'Нет подтверждения в последней выгрузке',
      if (conflict)
        _items(item['companies']).map((c) => _text(c['name'])).join(' / '),
    ];
    final color = warning
        ? AppTheme.orange(context)
        : active
        ? Theme.of(context).brightness == Brightness.dark
              ? Colors.tealAccent
              : Colors.teal.shade800
        : other
        ? accent
        : muted.color;
    final body = Padding(
      padding: EdgeInsets.only(top: 6, bottom: last ? 1 : 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            warning
                ? Icons.warning_amber_rounded
                : active
                ? Icons.check_circle_rounded
                : index == 0
                ? Icons.apartment_rounded
                : Icons.arrow_downward_rounded,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 5,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (label.isNotEmpty)
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          color: known ? null : color,
                        ),
                      ),
                    if (known)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              name,
                              style: _strong.copyWith(
                                fontSize: 14,
                                color: other ? accent : null,
                              ),
                            ),
                          ),
                          if (other) ...[
                            const SizedBox(width: 4),
                            Icon(
                              Icons.open_in_new_rounded,
                              size: 14,
                              color: accent,
                            ),
                          ],
                        ],
                      ),
                    if (active)
                      _badge(
                        today ? 'Управляет сегодня' : 'Управляет на $day',
                        Colors.teal,
                      ),
                  ],
                ),
                _rowMeta(
                  context,
                  _cardLine([
                    [
                      if (start.isNotEmpty)
                        known && !last ? 'Управляла с $start' : 'С $start',
                      if (end.isNotEmpty) 'по $end',
                    ].join(' '),
                    ...evidence,
                  ]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (!other) return body;
    return Semantics(
      button: true,
      container: true,
      child: Tooltip(
        message: 'Открыть организацию «$name»',
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _open(
            context,
            companyId: id,
            asOf: company.asOf,
            knownAt: company.knownAt,
            territory: company.territory,
          ),
          child: body,
        ),
      ),
    );
  }

  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [for (var i = 0; i < chain.length; i++) step(i)],
  );
}

// Only a confirmed registry house can establish a succession. A second
// address card is a link for comparison, never a link to a presumed successor.
Widget _succession(
  BuildContext context,
  RegistryData event,
  _CompanyCard card,
) {
  final next = _map(event['successor']);
  if (_periodState(event) != 'ended' || next.isEmpty) {
    return const SizedBox.shrink();
  }
  final status = next['status'];
  final hint = status == 'unknown'
      ? _map(event['address_hint'])
      : <String, dynamic>{};
  final candidate = hint.isNotEmpty;
  final target = candidate ? hint : next;
  final start = _date(target['start']);
  final name = _text(target['company_name']);
  final id = _integer(target[candidate ? 'house_id' : 'company_id']);
  if (status == 'conflict') {
    return _rowMeta(
      context,
      'На $start указаны разные УК. Нужна проверка.',
      icon: Icons.warning_amber_rounded,
    );
  }
  if (status == 'same') {
    final boundary = _text(event['effective_end'] ?? event['end']);
    return _rowMeta(
      context,
      _text(next['start']).compareTo(boundary) > 0
          ? 'С $start снова указана эта же организация'
          : 'Эта же организация продолжила управление',
      icon: Icons.subdirectory_arrow_right_rounded,
    );
  }
  if (name.isEmpty || start.isEmpty || id == null) {
    return _rowMeta(
      context,
      'Следующая УК в реестре не указана',
      icon: Icons.subdirectory_arrow_right_rounded,
    );
  }
  final label = switch (status) {
    'transfer' => 'С $start управление перешло к',
    'gap' => 'Следующая запись с $start —',
    'overlap' => 'С $start также указана',
    _ => 'В другой карточке с $start —',
  };
  final note = _cardLine([
    if (status == 'gap') 'Между записями есть перерыв в данных.',
    if (candidate) 'Адрес совпадает. Переход не подтверждён.',
    if (status == 'overlap')
      'Периоды пересекаются. Дата перехода требует проверки.',
    if (next['basis_review'] == true) 'Основание уточняется',
    if (next['missing'] == true) 'Нет подтверждения в последней выгрузке',
  ]);
  final accent = _accentText(context);
  final warning = candidate || status == 'overlap';
  return Semantics(
    container: true,
    button: true,
    child: Tooltip(
      message: candidate
          ? 'Сверить адрес в другой карточке дома'
          : 'Открыть организацию «$name»',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _open(
          context,
          houseId: candidate ? id : null,
          companyId: candidate ? null : id,
          asOf: card.asOf,
          knownAt: card.knownAt,
          territory: card.territory,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                warning
                    ? Icons.warning_amber_rounded
                    : Icons.subdirectory_arrow_right_rounded,
                size: 18,
                color: warning ? AppTheme.orange(context) : accent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 5,
                      runSpacing: 2,
                      children: [
                        Text(
                          label,
                          style: const TextStyle(fontSize: 14, height: 1.35),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                style: _strong.copyWith(
                                  fontSize: 14,
                                  color: accent,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.open_in_new_rounded,
                              size: 14,
                              color: accent,
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (note.isNotEmpty) _rowMeta(context, note),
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

int _compareEvents(RegistryData a, RegistryData b) {
  final priority = _periodLabels.keys.toList();
  final order = priority
      .indexOf(_periodState(a))
      .compareTo(priority.indexOf(_periodState(b)));
  if (order != 0) return order;
  if (_periodState(a) == 'future') {
    return _text(a['start']).compareTo(_text(b['start']));
  }
  if (_periodState(a) == 'ended') {
    final last = _text(
      b['effective_end'] ?? b['end'],
    ).compareTo(_text(a['effective_end'] ?? a['end']));
    if (last != 0) return last;
  }
  return _text(b['start']).compareTo(_text(a['start']));
}

class _CompanyHistory extends StatefulWidget {
  const _CompanyHistory({required this.company, required this.openHouse});
  final _CompanyCard company;
  final ValueChanged<int> openHouse;

  @override
  State<_CompanyHistory> createState() => _CompanyHistoryState();
}

class _CompanyHistoryState extends State<_CompanyHistory> {
  final _search = TextEditingController();
  String _status = '';
  int _offset = 0;
  static const _limit = 10;
  bool _regional = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _update(VoidCallback update) => setState(() {
    update();
    _offset = 0;
  });

  String _normalize(String value) => value
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'[^а-яa-z0-9]+'), ' ')
      .trim();

  @override
  Widget build(BuildContext context) {
    final card = widget.company;
    final history = _items(card.row['history']);
    final facts = history
        .where((r) => _integer(r['house_id']) != null)
        .toList();
    final journal = _CompanyUpdates(company: card, openHouse: widget.openHouse);
    if (facts.isEmpty) return journal;
    final city = _text(card.territory);
    final scoped =
        city.isNotEmpty && facts.any((e) => e.containsKey('territory_label'));
    final date = _date(card.row['history_as_of'] ?? card.asOf);
    final groups = <int, List<RegistryData>>{};
    final chains = <int, List<RegistryData>>{};
    for (final event in facts) {
      if (scoped && !_regional && event['territory_label'] != city) continue;
      final id = _integer(event['house_id'])!;
      (groups[id] ??= []).add(event);
      if (event['management_chain'] != null) {
        chains[id] = _items(event['management_chain']);
      }
    }
    List<RegistryData> chainFor(List<RegistryData> rows) =>
        chains[_integer(rows.first['house_id'])] ?? const [];
    bool hasNext(List<RegistryData> rows) =>
        _hasNextCompany(rows.first) ||
        chainFor(rows).any(
          (s) => s['company_id'] != null && s['company_id'] != card.row['id'],
        );
    final counts = <String, int>{};
    for (final group in groups.values) {
      group.sort(_compareEvents);
      counts.update(_periodState(group.first), (v) => v + 1, ifAbsent: () => 1);
      if (hasNext(group)) {
        counts.update('next', (v) => v + 1, ifAbsent: () => 1);
      }
    }
    final status = counts.containsKey(_status) ? _status : '';
    final terms = _normalize(_search.text).split(' ');
    final result =
        groups.values.where((group) {
          if (status == 'next'
              ? !hasNext(group)
              : status.isNotEmpty && _periodState(group.first) != status) {
            return false;
          }
          final haystack = _normalize(_historyAddress(group.first));
          // A search for house 3 should not also return 13 and 30.
          bool matches(String text) => terms.every(
            (term) => int.tryParse(term) != null
                ? text.split(' ').contains(term)
                : text.contains(term),
          );
          return matches(haystack) ||
              (terms.any((term) => int.tryParse(term) == null) &&
                  [_map(group.first['successor']), ...chainFor(group)].any(
                    (s) =>
                        s['company_id'] != card.row['id'] &&
                        matches(_normalize(_text(s['company_name']))),
                  ));
        }).toList()..sort((a, b) {
          final x = _periodState(a.first), y = _periodState(b.first);
          if (x != y) return _compareEvents(a.first, b.first);
          return _historyAddress(a.first).compareTo(_historyAddress(b.first));
        });
    final offset = _offset >= result.length ? 0 : _offset;
    final filters = {
      '': 'Все · ${groups.length}',
      for (final label in _periodLabels.entries)
        if (counts.containsKey(label.key))
          label.key: '${label.value} · ${counts[label.key]}',
      if (counts.containsKey('next'))
        'next': 'Известна следующая УК · ${counts['next']}',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          children: [
            Semantics(
              header: true,
              child: Text(
                'История по домам',
                style: _strong.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => _dialog<void>(
                context,
                _tableDialog(context, 'Обновления реестра', [
                  Expanded(child: SingleChildScrollView(child: journal)),
                ]),
              ),
              icon: const Icon(Icons.history_rounded, size: 18),
              label: const Text('Обновления реестра'),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              _cardLine([
                scoped && !_regional ? city : 'По всей республике',
                if (date.isNotEmpty) 'Статус на $date',
              ]),
              style: _muted(context).copyWith(fontSize: 13),
            ),
            if (scoped && facts.any((e) => e['territory_label'] != city))
              TextButton(
                onPressed: () => _update(() {
                  _regional = !_regional;
                  _status = '';
                }),
                child: Text(_regional ? 'Только $city' : 'Все города'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 7,
          runSpacing: 4,
          children: [
            for (final filter in filters.entries)
              ChoiceChip(
                label: Text(filter.value),
                selected: filter.key == status,
                onSelected: (selected) =>
                    _update(() => _status = selected ? filter.key : ''),
              ),
          ],
        ),
        _gap,
        TextField(
          key: const ValueKey('company-history-search'),
          controller: _search,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() => _offset = 0),
          decoration: InputDecoration(
            hintText: 'Адрес или название УК',
            hintMaxLines: 1,
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 21),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Очистить поиск по истории',
                    onPressed: () => _update(_search.clear),
                    icon: const Icon(Icons.close, size: 18),
                  ),
          ),
        ),
        if (result.isEmpty) ...[
          _gap,
          Text(
            groups.isEmpty
                ? 'В этом городе нет записей. Выберите «Все города».'
                : 'Ничего не найдено. Проверьте адрес, название УК или смените фильтр.',
            style: _muted(context),
          ),
        ] else ...[
          _Pager(
            offset: offset,
            total: result.length,
            limit: _limit,
            label: 'Домов',
            onPage: (value) => setState(() => _offset = value),
          ),
          for (final rows in result.skip(offset).take(_limit)) ...[
            const Divider(height: 1),
            _house(context, rows, chainFor(rows)),
          ],
        ],
      ],
    );
  }

  Widget _house(
    BuildContext context,
    List<RegistryData> rows,
    List<RegistryData> chain,
  ) {
    final event = rows.first;
    final id = _integer(event['house_id'])!;
    final state = _periodState(event);
    final colors = Theme.of(context).colorScheme;
    final canOpen =
        !event.containsKey('address') || _text(event['address']).isNotEmpty;
    final dates = _historyDates(event);
    final badge = _badge(_periodLabels[state]!, switch (state) {
      'current' => Colors.teal,
      'conflict' || 'basis_review' => AppTheme.orange(context),
      'future' => _accentText(context),
      _ => colors.onSurfaceVariant,
    });
    final address = Text(
      _historyAddress(event),
      style: _strong.copyWith(fontSize: 16),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: canOpen,
          hint: canOpen ? 'Открыть дом и историю управления' : null,
          child: InkWell(
            onTap: canOpen ? () => widget.openHouse(id) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LayoutBuilder(
                          builder: (context, box) {
                            // The chronology already identifies the current manager.
                            // An additional "ended" badge here could refer to the house.
                            if (chain.length > 1 && state != 'future') {
                              return address;
                            }
                            if (box.maxWidth <
                                430 *
                                    MediaQuery.textScalerOf(context).scale(1)) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  address,
                                  const SizedBox(height: 5),
                                  badge,
                                ],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(child: address),
                                const SizedBox(width: 8),
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: box.maxWidth * .43,
                                  ),
                                  child: badge,
                                ),
                              ],
                            );
                          },
                        ),
                        if (chain.length > 1) ...[
                          _managementSteps(context, chain, widget.company),
                          if (state == 'future')
                            _rowMeta(
                              context,
                              _cardLine([dates, _historyDocument(event)]),
                            ),
                          for (final row in rows)
                            if (row['address_hint'] != null &&
                                row['effective_end'] == chain.last['start'])
                              _succession(context, row, widget.company),
                        ] else ...[
                          if (dates.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                dates,
                                style: const TextStyle(
                                  fontSize: 14,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          _rowMeta(context, _historyDocument(event)),
                          _succession(context, event, widget.company),
                        ],
                      ],
                    ),
                  ),
                  if (canOpen) ...[
                    const SizedBox(width: 8),
                    const Tooltip(
                      message: 'Открыть дом и историю управления',
                      child: Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (rows.length > 1)
          _ChangeGroup(
            key: ValueKey(id),
            title: 'Все записи по этому дому',
            rows: rows,
            buildRow: (ctx, e) => _factDetail(ctx, e, widget.company),
          ),
      ],
    );
  }
}

Widget _factDetail(
  BuildContext context,
  RegistryData event,
  _CompanyCard company,
) {
  final date = _publicationTime(event['created_at'] ?? event['published_at']);
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _cardLine([
            _periodLabels[_periodState(event)]!,
            _historyDates(event),
          ]),
          style: _strong,
        ),
        _rowMeta(context, _historyDocument(event)),
        _succession(context, event, company),
        if (date.isNotEmpty) _rowMeta(context, 'Опубликовано $date'),
        if (_text(event['as_of']).isNotEmpty)
          _rowMeta(context, 'Сведения на ${_date(event['as_of'])}'),
      ],
    ),
  );
}

class _CompanyUpdates extends StatefulWidget {
  const _CompanyUpdates({required this.company, required this.openHouse});
  final _CompanyCard company;
  RegistryData get row => company.row;
  final ValueChanged<int> openHouse;
  @override
  State<_CompanyUpdates> createState() => _CompanyUpdatesState();
}

class _CompanyUpdatesState extends State<_CompanyUpdates> {
  int historyOffset = 0;
  @override
  Widget build(BuildContext context) {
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
        Text(_text(widget.row['name'], 'История изменений'), style: _strong),
        _rowMeta(
          context,
          'Публикации по всей республике. Дата публикации может отличаться от начала управления домом.',
        ),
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
          ? 'Изменения по домам'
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
            label: const Text('Что изменилось в реестре'),
          ),
      ],
    );
  }

  Widget _event(BuildContext context, RegistryData e) {
    final date = _date(e['as_of']);
    final edited = e['action'] == 'updated';
    final label = switch (e['kind']) {
      _ when e['action'] == 'reverted' => 'Восстановлены прежние сведения',
      'company' =>
        edited ? 'Обновлены реквизиты' : 'Добавлены сведения об организации',
      'summary' => 'Сводка ГЖИ по территории',
      'license' => _cardLine([
        edited
            ? 'Изменены сведения о лицензии'
            : 'Добавлены сведения о лицензии',
        _doc(e),
      ]),
      _ => _text(e['description'], 'Изменение реестра'),
    };
    final id = _integer(e['house_id']);
    if (id != null) {
      final present =
          !e.containsKey('address') || _text(e['address']).isNotEmpty;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (present)
            TextButton.icon(
              onPressed: () => widget.openHouse(id),
              icon: const Icon(Icons.apartment_rounded, size: 18),
              label: Text(_historyAddress(e)),
            )
          else
            Text(_historyAddress(e), style: _strong),
          _factDetail(context, e, widget.company),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _strong),
          if (_text(e['name']).isNotEmpty) _rowMeta(context, _text(e['name'])),
          if (e['kind'] == 'summary') ...[
            _rowMeta(context, _text(e['territory'])),
            _rowMeta(
              context,
              _cardLine([
                if (e['total'] != null) 'Всего по сводке — ${e['total']}',
                if (e['licensed'] != null) 'По лицензии — ${e['licensed']}',
                if (e['temporary'] != null)
                  'Временное управление — ${e['temporary']}',
              ]),
            ),
            _rowMeta(
              context,
              'В сводке нет адресов. Эти данные не добавляют дома в список УК.',
            ),
          ],
          if (_text(e['issued_on']).isNotEmpty)
            _rowMeta(context, 'Выдана ${_date(e['issued_on'])}'),
          if (_text(e['terminated_on']).isNotEmpty)
            _rowMeta(context, 'Прекращение ${_date(e['terminated_on'])}'),
          if (date.isNotEmpty)
            _rowMeta(context, 'Сведения на $date')
          else if (e['kind'] == 'summary')
            _rowMeta(context, 'Дата сведений не указана.'),
          if (e['kind'] == null)
            _rowMeta(context, _cardLine([_doc(e), _period(e)])),
          if (_text(e['reason']).isNotEmpty)
            _rowMeta(context, _text(e['reason'])),
        ],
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
