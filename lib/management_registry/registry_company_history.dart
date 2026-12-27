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

Widget _historyMeta(BuildContext context, String text, {IconData? icon}) {
  if (text.isEmpty) return const SizedBox.shrink();
  final cs = Theme.of(context).colorScheme;
  final color = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22);
  final style = TextStyle(color: color, fontSize: 13, height: 1.4);
  return Padding(
    padding: const EdgeInsets.only(top: 4),
    child: icon == null
        ? Text(text, style: style)
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 15, color: color),
              ),
              const SizedBox(width: 6),
              Expanded(child: Text(text, style: style)),
            ],
          ),
  );
}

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
  final cs = Theme.of(context).colorScheme;
  final neutralInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22);
  final ownId = _integer(company.row['id']);
  final compact = MediaQuery.sizeOf(context).width < 440;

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
        : neutralInk;
    final stepIcon = Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Icon(
        warning
            ? Icons.warning_amber_rounded
            : active
            ? Icons.check_circle_rounded
            : index == 0
            ? Icons.apartment_rounded
            : Icons.arrow_downward_rounded,
        color: color,
        size: compact ? 17 : 18,
      ),
    );
    final heading = Wrap(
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
    );
    final periodMeta = _historyMeta(
      context,
      _cardLine([
        [
          if (start.isNotEmpty)
            known && !last ? 'Управляла с $start' : 'С $start',
          if (end.isNotEmpty) 'по $end',
        ].join(' '),
        ...evidence,
      ]),
    );
    final body = Padding(
      padding: EdgeInsets.only(top: 8, bottom: last ? 2 : 6),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    stepIcon,
                    const SizedBox(width: 6),
                    Expanded(child: heading),
                  ],
                ),
                periodMeta,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                stepIcon,
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [heading, periodMeta],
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
    return _historyMeta(
      context,
      'На $start указаны разные УК. Нужна проверка.',
      icon: Icons.warning_amber_rounded,
    );
  }
  if (status == 'same') {
    final boundary = _text(event['effective_end'] ?? event['end']);
    return _historyMeta(
      context,
      _text(next['start']).compareTo(boundary) > 0
          ? 'С $start снова указана эта же организация'
          : 'Эта же организация продолжила управление',
      icon: Icons.subdirectory_arrow_right_rounded,
    );
  }
  if (name.isEmpty || start.isEmpty || id == null) {
    return _historyMeta(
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
                    if (note.isNotEmpty) _historyMeta(context, note),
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
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = _accentText(context);
    final subColor = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.25);
    final fieldBorder = isDark
        ? Colors.white.withAlpha(72)
        : Colors.black.withAlpha(65);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 2,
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
              style: TextButton.styleFrom(
                foregroundColor: accent,
                padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 6),
                minimumSize: const Size(0, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => _dialog<void>(
                context,
                _tableDialog(context, 'Обновления реестра', [
                  Expanded(
                    child: SingleChildScrollView(
                      child: _CompanyUpdates(
                        company: card,
                        openHouse: widget.openHouse,
                        inDialog: true,
                      ),
                    ),
                  ),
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
              style: TextStyle(color: subColor, fontSize: 13, height: 1.3),
            ),
            if (scoped && facts.any((e) => e['territory_label'] != city))
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  minimumSize: const Size(0, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => _update(() {
                  _regional = !_regional;
                  _status = '';
                }),
                child: Text(_regional ? 'Только $city' : 'Все города'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 5,
          children: [
            for (final filter in filters.entries)
              ChoiceChip(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                labelPadding: const EdgeInsets.symmetric(
                  horizontal: 2,
                  vertical: 2,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 7.5,
                ),
                label: Text(filter.value),
                selected: filter.key == status,
                onSelected: (selected) =>
                    _update(() => _status = selected ? filter.key : ''),
              ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey('company-history-search'),
          controller: _search,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() => _offset = 0),
          decoration: InputDecoration(
            filled: true,
            fillColor: cs.onSurface.withAlpha(isDark ? 16 : 8),
            hintText: 'Адрес или название УК',
            hintStyle: TextStyle(color: subColor),
            hintMaxLines: 1,
            isDense: true,
            prefixIcon: Icon(
              Icons.search_rounded,
              size: 21,
              color: subColor,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: fieldBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: accent, width: 1.5),
            ),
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
              child: LayoutBuilder(
                builder: (context, box) {
                  final compact = box.maxWidth < 360;
                  final address = Text(
                    _historyAddress(event),
                    style: _strong.copyWith(
                      fontSize: compact ? 15 : 16,
                      height: 1.28,
                    ),
                  );
                  final chevron = canOpen
                      ? Padding(
                          padding: EdgeInsets.only(
                            left: compact ? 4 : 8,
                            top: 1,
                          ),
                          child: Tooltip(
                            message: 'Открыть дом и историю управления',
                            child: Icon(
                              Icons.chevron_right_rounded,
                              size: compact ? 20 : 24,
                            ),
                          ),
                        )
                      : null;
                  final header = () {
                    // The chronology already identifies the current manager.
                    // An additional "ended" badge here could refer to the house.
                    if (chain.length > 1 && state != 'future') {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Expanded(child: address), ?chevron],
                      );
                    }
                    if (box.maxWidth <
                        430 * MediaQuery.textScalerOf(context).scale(1)) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [Expanded(child: address), ?chevron],
                          ),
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
                        ?chevron,
                      ],
                    );
                  }();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      header,
                      if (chain.length > 1) ...[
                        _managementSteps(context, chain, widget.company),
                        if (state == 'future')
                          _historyMeta(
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
                        _historyMeta(context, _historyDocument(event)),
                        _succession(context, event, widget.company),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        if (rows.length > 1)
          _HouseRecordsGroup(
            key: ValueKey(id),
            rows: rows,
            company: widget.company,
          ),
      ],
    );
  }
}

class _HouseRecordsGroup extends StatefulWidget {
  const _HouseRecordsGroup({
    super.key,
    required this.rows,
    required this.company,
  });
  final List<RegistryData> rows;
  final _CompanyCard company;

  @override
  State<_HouseRecordsGroup> createState() => _HouseRecordsGroupState();
}

class _HouseRecordsGroupState extends State<_HouseRecordsGroup> {
  int offset = 0;
  static const limit = 10;

  Widget _recordCard(BuildContext context, RegistryData event, bool compact) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = _accentText(context);
    final state = _periodState(event);
    final statusLabel = _periodLabels[state]!;
    final rawDates = _historyDates(event);
    String periodText = rawDates;
    if (state == 'current' && periodText.startsWith('Управляет ')) {
      final rest = periodText.substring('Управляет '.length);
      if (rest.isNotEmpty) {
        periodText = rest[0].toUpperCase() + rest.substring(1);
      }
    }
    final doc = _historyDocument(event);
    final published = _publicationTime(
      event['created_at'] ?? event['published_at'],
    );
    final asOf = _text(event['as_of']).isNotEmpty ? _date(event['as_of']) : '';

    final (Color badgeAccent, Color badgeInk) = switch (state) {
      'current' => (
        Colors.teal,
        isDark ? const Color(0xFF5EEAD4) : const Color(0xFF0F766E),
      ),
      'conflict' || 'basis_review' => (
        AppTheme.orange(context),
        isDark ? const Color(0xFFFFBC52) : const Color(0xFF9A3412),
      ),
      'future' => (AppTheme.accent(context), accent),
      'voided' => (
        AppTheme.red(context),
        isDark ? const Color(0xFFFF7B72) : const Color(0xFFB91C1C),
      ),
      _ => (
        cs.onSurfaceVariant,
        Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.18)!,
      ),
    };

    final basisInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.12)!;
    final metaInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.24)!;
    final cardBorder = isDark
        ? Colors.white.withAlpha(38)
        : Colors.black.withAlpha(24);
    final cardBg = cs.onSurface.withAlpha(isDark ? 12 : 5);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeAccent.withAlpha(isDark ? 34 : 22),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: badgeAccent.withAlpha(isDark ? 88 : 76),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: badgeInk,
                  ),
                ),
              ),
              if (periodText.isNotEmpty)
                Text(
                  periodText,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: cs.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          if (doc.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                doc,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.35,
                  color: basisInk,
                ),
              ),
            ),
          _succession(context, event, widget.company),
          if (published.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Опубликовано $published',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: metaInk,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          if (asOf.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                'Сведения на $asOf',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: metaInk,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final start = offset >= rows.length ? 0 : offset;
    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < 360;
        return ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(top: 4, bottom: 10),
          expandedAlignment: Alignment.centerLeft,
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          shape: const Border(),
          collapsedShape: const Border(),
          iconColor: _accentText(context),
          title: Text('Все записи по этому дому · ${rows.length}', style: _strong),
          children: [
            if (rows.length > limit) ...[
              _Pager(
                offset: start,
                limit: limit,
                total: rows.length,
                label: 'Записи',
                onPage: (value) => setState(() => offset = value),
              ),
              const SizedBox(height: 6),
            ],
            for (final (i, row) in rows.skip(start).take(limit).indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              _recordCard(context, row, compact),
            ],
          ],
        );
      },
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
  const _CompanyUpdates({
    required this.company,
    required this.openHouse,
    this.inDialog = false,
  });
  final _CompanyCard company;
  final bool inDialog;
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
    if (widget.inDialog) {
      return _buildDialogBody(context, history, grouped, start, page);
    }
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

  Widget _buildDialogBody(
    BuildContext context,
    List<RegistryData> history,
    Map<int?, List<RegistryData>> grouped,
    int start,
    List<List<RegistryData>> page,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = _accentText(context);
    final metaInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.2)!;
    final contextBorder = isDark
        ? Colors.white.withAlpha(36)
        : Colors.black.withAlpha(24);
    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < 360;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 8 : 12,
                vertical: compact ? 7 : 9,
              ),
              decoration: BoxDecoration(
                color: cs.onSurface.withAlpha(isDark ? 12 : 6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: contextBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!compact) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.business_rounded,
                            size: 16,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 7),
                      ],
                      Expanded(
                        child: Text(
                          _text(widget.row['name'], 'История изменений'),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.26,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Публикации по всей республике. Дата публикации может отличаться от начала управления домом.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.3,
                      color: metaInk,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: compact ? 8 : 12),
            if (history.isEmpty)
              Text('Изменения не зарегистрированы.', style: _muted(context)),
            if (grouped.length > 10)
              _Pager(
                total: grouped.length,
                offset: start,
                limit: 10,
                onPage: (o) => setState(() => historyOffset = o),
              ),
            for (var i = 0; i < page.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              _dialogRelease(context, page[i], compact: compact),
            ],
          ],
        );
      },
    );
  }

  Widget _dialogRelease(
    BuildContext context,
    List<RegistryData> entries, {
    required bool compact,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = _accentText(context);
    final releaseBorder = isDark
        ? Colors.white.withAlpha(46)
        : Colors.black.withAlpha(32);
    final groupBorder = isDark
        ? Colors.white.withAlpha(38)
        : Colors.black.withAlpha(24);
    final groupBg = cs.onSurface.withAlpha(isDark ? 14 : 6);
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
    final items = changes.entries.toList();
    final hasDiff = (_integer(head['revision']) ?? 0) > 0;

    Widget buildGroup(MapEntry<String, List<RegistryData>> group) {
      final isHouses = group.key == 'Изменения по домам';
      final body = group.value.length == 1
          ? Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 10 : 12,
                vertical: compact ? 7 : 10,
              ),
              child: _event(context, group.value.single, flush: true),
            )
          : _ChangeGroup(
              key: ValueKey((head['revision'], group.key)),
              title: group.key,
              rows: group.value,
              buildRow: isHouses
                  ? (ctx, row) => _dialogHouseRow(ctx, row, compact: compact)
                  : _event,
              inDialog: true,
              compact: compact,
              houseRows: isHouses,
            );
      if (compact) {
        return ColoredBox(
          color: group.value.length > 1 ? groupBg : Colors.transparent,
          child: body,
        );
      }
      return Container(
        decoration: BoxDecoration(
          color: groupBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: groupBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: body,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: cs.onSurface.withAlpha(isDark ? 9 : 4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: releaseBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 12,
              vertical: compact ? 6 : 8,
            ),
            decoration: BoxDecoration(
              color: accent.withAlpha(isDark ? 24 : 14),
              border: Border(bottom: BorderSide(color: releaseBorder)),
            ),
            child: Text(
              _cardLine([
                _publicationTime(head['created_at'] ?? head['published_at']),
                _source(head['source']),
              ]),
              style: _strong.copyWith(
                fontSize: 13.5,
                height: 1.28,
                color: accent,
              ),
            ),
          ),
          if (compact)
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Container(height: 1, color: groupBorder),
              buildGroup(items[i]),
            ]
          else
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    buildGroup(items[i]),
                  ],
                ],
              ),
            ),
          if (hasDiff) ...[
            Container(height: 1, color: releaseBorder),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 6 : 8,
                vertical: compact ? 2 : 4,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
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
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _dialogHouseRow(
    BuildContext context,
    RegistryData e, {
    required bool compact,
  }) {
    final id = _integer(e['house_id']);
    if (id == null) return _event(context, e);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = _accentText(context);
    final present =
        !e.containsKey('address') || _text(e['address']).isNotEmpty;
    final address = _historyAddress(e);
    final state = _periodState(e);
    final statusLabel = _periodLabels[state]!;
    final rawDates = _historyDates(e);
    String periodText = rawDates;
    if (state == 'current' && periodText.startsWith('Управляет ')) {
      final rest = periodText.substring('Управляет '.length);
      if (rest.isNotEmpty) {
        periodText = rest[0].toUpperCase() + rest.substring(1);
      }
    }
    final doc = _historyDocument(e);
    final published = _publicationTime(e['created_at'] ?? e['published_at']);
    final asOf = _text(e['as_of']).isNotEmpty ? _date(e['as_of']) : '';

    final (Color badgeAccent, Color badgeInk) = switch (state) {
      'current' => (
        Colors.teal,
        isDark ? const Color(0xFF5EEAD4) : const Color(0xFF0F766E),
      ),
      'conflict' || 'basis_review' => (
        AppTheme.orange(context),
        isDark ? const Color(0xFFFFBC52) : const Color(0xFF9A3412),
      ),
      'future' => (AppTheme.accent(context), accent),
      'voided' => (
        AppTheme.red(context),
        isDark ? const Color(0xFFFF7B72) : const Color(0xFFB91C1C),
      ),
      _ => (
        cs.onSurfaceVariant,
        Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.18)!,
      ),
    };

    final basisInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.12)!;
    final metaInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.24)!;
    final cardBorder = isDark
        ? Colors.white.withAlpha(40)
        : Colors.black.withAlpha(26);
    final cardBg = isDark
        ? Color.alphaBlend(cs.onSurface.withAlpha(6), cs.surface)
        : cs.surface;

    final addressWidget = present
        ? Semantics(
            button: true,
            hint: 'Открыть дом и историю управления',
            child: InkWell(
              onTap: () => widget.openHouse(id),
              borderRadius: BorderRadius.circular(8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.apartment_rounded,
                          size: 16,
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          address,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            height: 1.28,
                            color: accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        : Text(
            address,
            style: _strong.copyWith(fontSize: 14.5, height: 1.28),
          );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        addressWidget,
        const SizedBox(height: 5),
        Wrap(
          spacing: 8,
          runSpacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: badgeAccent.withAlpha(isDark ? 34 : 22),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: badgeAccent.withAlpha(isDark ? 88 : 76),
                  width: 0.8,
                ),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                  color: badgeInk,
                ),
              ),
            ),
            if (periodText.isNotEmpty)
              Text(
                periodText,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                  color: cs.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
        if (doc.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              doc,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.35,
                color: basisInk,
              ),
            ),
          ),
        _succession(context, e, widget.company),
        if (published.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Опубликовано $published',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: metaInk,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        if (asOf.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              'Сведения на $asOf',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: metaInk,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
      ],
    );

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: content,
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cardBorder),
      ),
      child: content,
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

  Widget _event(BuildContext context, RegistryData e, {bool flush = false}) {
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
      padding: EdgeInsets.only(top: flush ? 0 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: flush
                ? _strong.copyWith(fontSize: 14.5, height: 1.28)
                : _strong,
          ),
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
    this.inDialog = false,
    this.compact = false,
    this.houseRows = false,
  });
  final String title;
  final List<RegistryData> rows;
  final Widget Function(BuildContext, RegistryData) buildRow;
  final bool inDialog, compact, houseRows;

  @override
  State<_ChangeGroup> createState() => _ChangeGroupState();
}

class _ChangeGroupState extends State<_ChangeGroup> {
  int offset = 0;
  static const limit = 10;

  Widget _dialogTitle(BuildContext context, int count) {
    final text = '${widget.title} · $count';
    final style = DefaultTextStyle.of(context).style.merge(
      TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        height: 1.28,
        letterSpacing: -0.15,
        color: Theme.of(context).colorScheme.onSurface,
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final maxW = box.maxWidth;
        if (!maxW.isFinite || maxW <= 0) {
          return Text(text, style: style);
        }
        final scaler = MediaQuery.textScalerOf(context);
        final dir = Directionality.of(context);
        TextPainter createPainter(String value) => TextPainter(
          text: TextSpan(text: value, style: style),
          textScaler: scaler,
          textDirection: dir,
        );

        final initial = createPainter(text);
        double targetW = maxW;
        try {
          initial.layout(maxWidth: maxW);
          final lines = initial.computeLineMetrics();
          if (lines.length > 1) {
            final lastRange = initial.getLineBoundary(
              TextPosition(offset: text.length - 1),
            );
            final lastText = text
                .substring(lastRange.start, lastRange.end)
                .trim();
            final countStr = '$count';
            if (lastText == countStr || lastText == '· $countStr') {
              final before = text.substring(0, lastRange.start).trimRight();
              final cleanBefore = before.endsWith('·')
                  ? before.substring(0, before.length - 1).trimRight()
                  : before;
              final prevSpace = cleanBefore.lastIndexOf(' ');
              if (prevSpace > 0) {
                final prefixRange = initial.getLineBoundary(
                  TextPosition(offset: prevSpace),
                );
                final lineWithWord = text
                    .substring(prefixRange.start, cleanBefore.length)
                    .trimRight();
                if (lineWithWord.isNotEmpty) {
                  final double candidate;
                  final measured = createPainter(lineWithWord);
                  try {
                    measured.layout();
                    candidate = (measured.width - 2).clamp(maxW * 0.5, maxW);
                  } finally {
                    measured.dispose();
                  }
                  final retry = createPainter(text);
                  try {
                    retry.layout(maxWidth: candidate);
                    final retryLast = retry.getLineBoundary(
                      TextPosition(offset: text.length - 1),
                    );
                    final retryText = text
                        .substring(retryLast.start, retryLast.end)
                        .trim();
                    if (retryText != countStr &&
                        retryText != '· $countStr' &&
                        retry.computeLineMetrics().length <= lines.length) {
                      targetW = candidate;
                    }
                  } finally {
                    retry.dispose();
                  }
                }
              }
            }
          }
        } finally {
          initial.dispose();
        }
        return Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: targetW),
            child: Text(text, style: style),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final start = offset >= rows.length ? 0 : offset;
    if (widget.inDialog) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final divider = isDark
          ? Colors.white.withAlpha(32)
          : Colors.black.withAlpha(22);
      final hPad = widget.compact ? 10.0 : 12.0;
      return ListTileTheme.merge(
        horizontalTitleGap: widget.compact ? 4 : 8,
        child: ExpansionTile(
          tilePadding: EdgeInsets.fromLTRB(
            hPad,
            widget.compact ? 0 : 2,
            widget.compact ? 6 : 10,
            widget.compact ? 0 : 2,
          ),
          childrenPadding: EdgeInsets.fromLTRB(hPad, 0, hPad, 10),
          shape: const Border(),
          collapsedShape: const Border(),
          iconColor: _accentText(context),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          title: _dialogTitle(context, rows.length),
          children: [
            Container(height: 1, color: divider),
            const SizedBox(height: 6),
            if (rows.length > limit) ...[
              _Pager(
                offset: start,
                limit: limit,
                total: rows.length,
                label: 'Записи',
                onPage: (value) => setState(() => offset = value),
              ),
              if (widget.houseRows)
                widget.compact
                    ? Container(height: 1, color: divider)
                    : const SizedBox(height: 6),
            ] else if (widget.houseRows && !widget.compact)
              const SizedBox(height: 2),
            for (final (i, row) in rows.skip(start).take(limit).indexed) ...[
              if (i > 0 && widget.houseRows)
                widget.compact
                    ? Container(height: 1, color: divider)
                    : const SizedBox(height: 8),
              widget.buildRow(context, row),
            ],
          ],
        ),
      );
    }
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
