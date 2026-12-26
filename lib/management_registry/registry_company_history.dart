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
    final journal = _CompanyUpdates(row: card.row, openHouse: widget.openHouse);
    if (facts.isEmpty) return journal;
    final city = _text(card.territory);
    final scoped =
        city.isNotEmpty && facts.any((e) => e.containsKey('territory_label'));
    final date = _date(card.row['history_as_of'] ?? card.asOf);
    final groups = <int, List<RegistryData>>{};
    for (final event in facts) {
      if (scoped && !_regional && event['territory_label'] != city) continue;
      (groups[_integer(event['house_id'])!] ??= []).add(event);
    }
    final counts = <String, int>{};
    for (final group in groups.values) {
      group.sort(_compareEvents);
      counts.update(_periodState(group.first), (v) => v + 1, ifAbsent: () => 1);
    }
    final status = counts.containsKey(_status) ? _status : '';
    final terms = _normalize(_search.text).split(' ');
    final result =
        groups.values.where((group) {
          if (status.isNotEmpty && _periodState(group.first) != status) {
            return false;
          }
          final haystack = _normalize(_historyAddress(group.first));
          // A search for house 3 should not also return 13 and 30.
          return terms.every(
            (term) => int.tryParse(term) != null
                ? haystack.split(' ').contains(term)
                : haystack.contains(term),
          );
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
            hintText: 'Улица или номер дома',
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
                : 'Адрес не найден. Попробуйте другую улицу или смените фильтр.',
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
            _house(context, rows),
          ],
        ],
      ],
    );
  }

  Widget _house(BuildContext context, List<RegistryData> rows) {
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
            buildRow: (ctx, e) => _factDetail(ctx, e),
          ),
      ],
    );
  }
}

Widget _factDetail(BuildContext context, RegistryData event) {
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
        if (date.isNotEmpty) _rowMeta(context, 'Опубликовано $date'),
        if (_text(event['as_of']).isNotEmpty)
          _rowMeta(context, 'Сведения на ${_date(event['as_of'])}'),
      ],
    ),
  );
}

class _CompanyUpdates extends StatefulWidget {
  const _CompanyUpdates({required this.row, required this.openHouse});
  final RegistryData row;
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
          _factDetail(context, e),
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
