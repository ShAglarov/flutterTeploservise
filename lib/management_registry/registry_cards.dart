part of 'management_registry_screen.dart';

String _terminationDetails(RegistryData row) {
  final act = _map(row['termination']);
  return [
    _doc(act),
    _text(act['issuer']),
    _text(act['document_url']),
  ].where((s) => s.isNotEmpty).join(' · ');
}

String _cardLine(Iterable<String> parts) =>
    parts.where((s) => s.isNotEmpty).join(' · ');

Widget _rowMeta(BuildContext context, String text, {IconData? icon}) {
  if (text.isEmpty) return const SizedBox.shrink();
  final style = _muted(context);
  final label = Text(text, style: style);
  return Padding(
    padding: const EdgeInsets.only(top: 3),
    child: icon == null
        ? label
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 5),
                child: Icon(icon, size: 14, color: style.color),
              ),
              Expanded(child: label),
            ],
          ),
  );
}

Widget _houseBadges(
  BuildContext context,
  RegistryData h, {
  bool onMap = false,
}) {
  final caution = AppTheme.orange(context);
  final status = h['status'];
  return Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      if (status == 'confirmed') ...[
        if (_bases.containsKey(h['basis']))
          _badge(_basis(h), _color(context, h)),
        _badge('Подтверждено', Colors.teal),
      ] else if (status == 'basis_review')
        _badge('Основание уточняется', caution)
      else if (status == 'conflict')
        _badge('На проверке', caution)
      else
        _badge(
          'Нет подтверждения',
          Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      if (h['in_registry'] == true && h['basis'] != 'license_registry')
        _badge('Есть в реестре', Colors.teal),
      if (h['prolonged'] == true) _badge('Пролонгировано', Colors.teal),
      if (h['missing'] == true) _badge('Нет повторного подтверждения', caution),
      if (h['future'] == true)
        _badge('Есть будущее назначение', AppTheme.accent(context)),
      if (onMap) _badge('На карте', AppTheme.accent(context)),
    ],
  );
}

Widget _companyBadges(
  BuildContext context,
  RegistryData r,
  bool canSeeLocal, {
  String territory = '',
}) {
  final counts = _map(r['counts']);
  final accent = AppTheme.accent(context);
  final licenseCount =
      _integer(r['license_count']) ??
      (r['licenses'] is List ? _items(r['licenses']).length : null);
  return Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      if (r['archived'] == true)
        _badge('Архив УО', Theme.of(context).colorScheme.onSurfaceVariant),
      if (territory.isNotEmpty && _integer(counts['territory']) != null)
        _badge('$territory · ${counts['territory']}', accent),
      if (_integer(counts['total']) != null)
        _badge(
          territory.isNotEmpty
              ? 'Домов по республике · ${counts['total']}'
              : 'Домов · ${counts['total']}',
          territory.isNotEmpty
              ? Theme.of(context).colorScheme.onSurfaceVariant
              : accent,
        ),
      if (licenseCount != null) _badge('Лицензий · $licenseCount', accent),
      if (canSeeLocal && _integer(counts['mine']) != null)
        _badge(
          territory.isNotEmpty
              ? 'Всего на карте · ${counts['mine']}'
              : 'На карте · ${counts['mine']}',
          Colors.teal,
        ),
      if ((_integer(counts['basis_review']) ?? 0) > 0)
        _badge(
          'Основание уточняется · ${counts['basis_review']}',
          AppTheme.orange(context),
        ),
    ],
  );
}

Widget _importHeading(BuildContext context, RegistryData row) {
  final status = row['status'];
  final blocked =
      row['source'] == 'admin' &&
      (status == 'review' || status == 'addresses') &&
      _map(row['admin_validation'])['blocked'] == true;
  final color = switch (status) {
    _ when blocked => AppTheme.red(context),
    'failed' => AppTheme.red(context),
    'stale' => AppTheme.orange(context),
    'published' => Colors.teal,
    'reverted' ||
    'cancelled' ||
    'unchanged' ||
    'duplicate' => Theme.of(context).colorScheme.onSurfaceVariant,
    _ => AppTheme.accent(context),
  };
  final progress = _integer(_map(row['stats'])['progress']);
  final label = switch (status) {
    _ when blocked => 'Исправьте файл ОМС',
    'reverted' => 'Выпуск отменён',
    'processing' when progress != null =>
      'Обработка · ${progress.clamp(0, 100)} %',
    _ => _stages[status] ?? _text(status, 'Статус уточняется'),
  };
  return Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 4,
    children: [
      Text(
        'Загрузка № ${row['id']}',
        style: _muted(context).copyWith(fontWeight: FontWeight.w600),
      ),
      _badge(label, color),
    ],
  );
}

class _RegistryRow extends StatelessWidget {
  const _RegistryRow({
    required this.section,
    required this.row,
    required this.selected,
    required this.canSeeLocal,
    required this.onTap,
    this.territory,
  });
  final _Section section;
  final RegistryData row;
  final bool selected;
  final bool canSeeLocal;
  final VoidCallback onTap;
  final String? territory;

  List<Widget> _house(BuildContext context) {
    final h = row;
    final period = _map(h['selected_period']);
    final houseTerritory = _text(h['territory']);
    final description = switch (h['status']) {
      'conflict' => 'В источниках указаны разные УК',
      'unknown' => 'На эту дату нет действующего назначения',
      _ => _name(h),
    };
    return [
      Text(
        description,
        style: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 14,
          height: 1.3,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: 6),
      _houseBadges(
        context,
        h,
        onMap: canSeeLocal && (h['location_ids'] as List?)?.isNotEmpty == true,
      ),
      _rowMeta(
        context,
        _cardLine([
          if (!_text(h['address']).contains(houseTerritory)) houseTerritory,
          _doc(h),
          if (h['auto_renew'] == true && h['start'] != null)
            'с ${_date(h['start'])}'
          else
            _period(h),
          if (h['confirmed_as_of'] != null)
            'Сведения на ${_date(h['confirmed_as_of'])}',
        ]),
      ),
      // A filtered record can be expired, disputed, or not effective yet.
      // It must never supply the current company or its basis.
      if (period.isNotEmpty && h['status'] != 'conflict')
        _rowMeta(
          context,
          _cardLine([
            'Период по фильтру',
            _text(period['company_name']),
            _basis(period),
            _period(period),
          ]),
          icon: Icons.event_outlined,
        ),
    ];
  }

  List<Widget> _company(BuildContext context) {
    final counts = _map(row['counts']);
    final byBasis = [
      for (final basis in _bases.entries)
        if ((_integer(counts[basis.key]) ?? 0) > 0)
          '${basis.value} · ${counts[basis.key]}',
    ];
    return [
      _companyBadges(context, row, canSeeLocal, territory: _text(territory)),
      if (byBasis.isNotEmpty)
        _rowMeta(
          context,
          _cardLine([
            if (_text(territory).isNotEmpty) 'По республике',
            ...byBasis,
          ]),
        ),
      _rowMeta(
        context,
        _cardLine([
          _text(row['legal_form']),
          if (row['inn'] != null) 'ИНН ${row['inn']}',
          if (row['ogrn'] != null) 'ОГРН ${row['ogrn']}',
          _text(row['license_status']),
          if (row['as_of'] != null) 'Сведения на ${_date(row['as_of'])}',
        ]),
      ),
    ];
  }

  List<Widget> _import(BuildContext context) {
    final dateStyle = _muted(context).copyWith(fontSize: 12, height: 1.35);
    return [
      _rowMeta(
        context,
        _cardLine([
          _source(row['source']),
          if (row['history_only'] == true) 'Только история',
          _text(row['territory']),
          _text(row['author']),
        ]),
        icon: row['source'] == 'docx'
            ? Icons.description_outlined
            : Icons.table_chart_outlined,
      ),
      Wrap(
        spacing: 10,
        children: [
          if (_text(row['as_of']).isNotEmpty)
            Text('Сведения на ${_date(row['as_of'])}', style: dateStyle),
          if (_text(row['created_at']).isNotEmpty)
            Text(
              'Загружено ${_publicationTime(row['created_at'])}',
              style: dateStyle,
            ),
        ],
      ),
    ];
  }

  List<Widget> _issue(BuildContext context) => [
    _rowMeta(
      context,
      _cardLine([
        _text(row['category']),
        _text(row['message']),
        if (row['age_days'] != null) 'В очереди, дней · ${row['age_days']}',
      ]),
    ),
    const SizedBox(height: 6),
    Wrap(
      spacing: 6,
      runSpacing: 5,
      children: [
        if (row['assigned'] == true)
          _badge(
            row['mine'] == true ? 'У меня в работе' : 'У куратора',
            Colors.teal,
          ),
        if (row['status'] != null && row['status'] != 'open')
          _badge(
            row['status'] == 'resolved' ? 'Закрыт' : 'Нужны документы',
            AppTheme.accent(context),
          ),
        _badge(
          _cardLine([
            _source(row['source']),
            if (row['row'] != null) 'Строка ${row['row']}',
          ]),
          AppTheme.orange(context),
        ),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final (title, hint) = switch (section) {
      _Section.houses => (
        _text(row['address'], 'Адрес уточняется'),
        'Открыть карточку дома',
      ),
      _Section.organizations => (
        _text(row['name'], 'Организация № ${row['id']}'),
        'Открыть карточку организации',
      ),
      _Section.imports => (
        _text(row['filename'], 'Файл без названия'),
        'Открыть загрузку',
      ),
      _Section.issues => (
        _text(row['address'], 'Вопрос № ${row['id']}'),
        'Открыть вопрос',
      ),
    };
    final accent = AppTheme.accent(context);
    return Semantics(
      button: true,
      selected: selected,
      hint: hint,
      child: Material(
        color: selected ? accent.withAlpha(19) : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(13, 10, 9, 10),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  width: 3,
                  color: selected ? accent : Colors.transparent,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (section == _Section.imports) ...[
                  _importHeading(context, row),
                  const SizedBox(height: 5),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: _strong.copyWith(
                          color: selected ? _accentText(context) : null,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Tooltip(
                      message: hint,
                      excludeFromSemantics: true,
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 21,
                        color: selected
                            ? accent
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ...switch (section) {
                  _Section.houses => _house(context),
                  _Section.organizations => _company(context),
                  _Section.imports => _import(context),
                  _Section.issues => _issue(context),
                },
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Detail extends ConsumerStatefulWidget {
  const _Detail({
    super.key,
    required this.section,
    required this.id,
    required this.rights,
    this.asOf,
    this.knownAt,
    this.territory,
    this.editInitially = false,
    this.reviewRequest,
    this.issueId,
  });
  final _Section section;
  final _ReviewRequest? reviewRequest;
  final int id;
  final RegistryAccess rights;
  final String? asOf, knownAt, territory;
  final bool editInitially;
  final int? issueId;
  @override
  ConsumerState<_Detail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<_Detail> {
  bool opened = false;
  @override
  Widget build(BuildContext context) {
    final granted = ref.watch(permissionStateProvider);
    final canSeeLocal =
        granted.hasPermission(PermissionKey.savedLocationRead) &&
        granted.hasPermission(PermissionKey.managementCompanyRead);
    final route =
        '${widget.section.route}/${widget.id}${widget.section == _Section.imports ? '/preview' : ''}';
    return _Load(
      request: registryRequest(route, {
        'as_of': ?widget.asOf,
        'known_at': ?widget.knownAt,
      }),
      builder: (data) {
        if (widget.section == _Section.organizations) {
          return _CompanyCard(
            canSeeLocal: canSeeLocal,
            row: data,
            rights: widget.rights,
            asOf: widget.asOf,
            knownAt: widget.knownAt,
            territory: widget.territory,
          );
        }
        if (widget.section == _Section.imports) {
          return _ImportCard(
            row: data,
            rights: widget.rights,
            reviewRequest: widget.reviewRequest,
          );
        }
        final issues = _items(data['issues']);
        final chosenIssue = issues
            .where((e) => e['id'] == widget.issueId)
            .firstOrNull;
        final conflict = data['status'] == 'conflict';
        final assigned = _integer(data['company_id']);
        final local = (data['location_ids'] as List? ?? const [])
            .map(_integer)
            .whereType<int>()
            .toList();
        final history = _items(data['history']);
        final present = widget.asOf == null && widget.knownAt == null;
        final allowed = present && _canDecide(widget.rights, data);
        if (widget.editInitially && !opened) {
          opened = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (allowed) {
              _editHouse(context, widget.rights, data, issue: chosenIssue);
            } else {
              _toast(context, 'Изменение управления для этого дома недоступно');
            }
          });
        }
        return _page(context, [
          _panel(_text(data['address'], 'Дом № ${widget.id}'), [
            Text(
              [
                _text(data['territory']),
                widget.asOf == null ? 'На сегодня' : 'На ${_date(widget.asOf)}',
                if (widget.knownAt != null)
                  'Было известно на ${_date(widget.knownAt)}',
                if (data['revision'] != null) 'Версия ${data['revision']}',
              ].where((s) => s.isNotEmpty).join(' · '),
              style: _muted(context),
            ),
            _gap,
            _houseBadges(context, data),
            if (!conflict && assigned != null)
              Tooltip(
                message: 'Открыть карточку организации',
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: _accentText(context),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    alignment: Alignment.centerLeft,
                  ),
                  onPressed: () => _open(
                    context,
                    companyId: assigned,
                    asOf: widget.asOf,
                    knownAt: widget.knownAt,
                    territory: widget.territory,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.business_outlined, size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_name(data), style: _strong)),
                      const Icon(Icons.chevron_right_rounded, size: 20),
                    ],
                  ),
                ),
              )
            else if (!conflict && data['status'] != 'unknown') ...[
              _gap,
              Text(_name(data), style: _strong),
            ],
            if (conflict)
              _info(
                context,
                'В документах указаны разные УК на один период. Сравните их в истории управления.',
                warning: true,
              )
            else if (data['status'] == 'basis_review')
              _info(
                context,
                'Документы указывают одну УК и разные основания управления. Сравните записи в истории.',
                warning: true,
              )
            else if (data['status'] == 'unknown')
              _info(
                context,
                data['future'] == true
                    ? 'На эту дату нет действующего назначения. Начало будущего управления указано в истории.'
                    : 'На эту дату в реестре нет действующего назначения. У дома может быть УК, сведения о которой ещё не поступили.',
              ),
            if (allowed)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: FilledButton.icon(
                  onPressed: () => _editHouse(
                    context,
                    widget.rights,
                    data,
                    issue: chosenIssue,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(
                    conflict ? 'Разобрать расхождение' : 'Изменить управление',
                  ),
                ),
              ),
            _gap,
            _values(context, {
              'Период': _period(data),
              'Документ': _doc(data),
              'Орган': data['issuer'],
              'Условие прекращения': data['end_condition'],
              'Контроль': _date(data['control_date']),
              'Ссылка на документ': data['document_url'],
              'Источник': _source(data['source']),
              'Лицензия': data['license_number'],
              if (data['license_as_of'] != null &&
                  data['license_as_of'] != data['confirmed_as_of'])
                'В реестре на': _date(data['license_as_of']),
              'Сведения на': _date(data['confirmed_as_of']),
            }),
            if (data['source_area'] != null || data['source_year'] != null)
              _info(
                context,
                [
                  'По источнику',
                  if (data['source_area'] != null)
                    'площадь ${data['source_area']} м²',
                  if (data['source_year'] != null)
                    'год постройки ${data['source_year']}',
                  'Характеристики на вашей карте сохраняются отдельно.',
                ].join(' · '),
              ),
            if (!conflict &&
                (_text(data['note']).isNotEmpty ||
                    data['in_registry'] == true)) ...[
              const Text('Примечание к дому', style: _strong),
              _info(
                context,
                _text(
                  data['note'],
                  'Дом находится в реестре лицензий Республики Дагестан',
                ),
                icon: Icons.fact_check_outlined,
              ),
            ],
            if (present && data['revision'] != null)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: () => _sendFeedback(context, data),
                    icon: const Icon(Icons.outlined_flag, size: 18),
                    label: const Text('Сообщить об ошибке'),
                  ),
                  TextButton.icon(
                    onPressed: () => _dialog<void>(
                      context,
                      _SubscriptionSettings(house: data),
                    ),
                    icon: const Icon(
                      Icons.notifications_none_rounded,
                      size: 18,
                    ),
                    label: const Text('Подписка на сроки'),
                  ),
                ],
              ),
          ]),
          if (issues.isNotEmpty && widget.rights.allows('curate'))
            _panel('На проверке', [
              for (final issue in issues)
                _info(
                  context,
                  '№ ${issue['id']} · ${_text(issue['message'])}',
                  warning: true,
                ),
            ]),
          if (present && canSeeLocal)
            for (final gis in _items(data['gis']))
              _panel('Сверка с ГИС ЖКХ', [
                if (const {'missing', 'mismatch'}.contains(gis['status']))
                  _badge('не размещен в ГИС ЖКХ', AppTheme.red(context))
                else if (gis['status'] == 'match')
                  _badge('УО совпадает с ГИС ЖКХ', Colors.teal)
                else
                  _badge(
                    'Сверка не выполнена',
                    Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                _gap,
                if (gis['status'] != 'match') ...[
                  Text(
                    _text(gis['reason'], switch (gis['status']) {
                      'missing' =>
                        'В ГИС ЖКХ не указана управляющая организация.',
                      'mismatch' =>
                        'В ГИС ЖКХ указана другая управляющая организация.',
                      _ => 'Недостаточно данных для сверки.',
                    }),
                  ),
                  _gap,
                ],
                Text(
                  _text(gis['gis_date']).isEmpty
                      ? 'Сверка по загруженным данным. Дата сведений ГИС ЖКХ не указана.'
                      : 'Сверка с выгрузкой ГИС ЖКХ на ${_date(gis['gis_date'])}.',
                  style: _muted(context),
                ),
                _gap,
                _values(context, {
                  'Мой объект': gis['address'],
                  'УО по документам':
                      gis['company_name'] ?? data['company_name'],
                  'ИНН по документам': gis['expected_inn'],
                  'УО в ГИС ЖКХ': _text(
                    gis['gis_company_name'],
                    'Нет сведений',
                  ),
                  'ИНН в ГИС ЖКХ': gis['gis_inn'],
                  'Загружено': _date(gis['gis_imported_on']),
                  'Источник ГИС': switch (gis['gis_source']) {
                    'legacy' ||
                    'legacy_snapshot' => 'Архивная выгрузка вашей организации',
                    'direct' || 'snapshot' => 'Выгрузка вашей организации',
                    _ => null,
                  },
                }),
              ]),
          if (canSeeLocal)
            _panel('Моя карта', [
              if (local.isEmpty)
                Text(
                  'В вашей организации дом не сопоставлен или недоступен.',
                  style: _muted(context),
                ),
              for (final id in local)
                OutlinedButton.icon(
                  onPressed: () => openRegistryLocation(context, ref, id),
                  icon: const Icon(Icons.map_outlined),
                  label: Text(
                    local.length == 1
                        ? 'Открыть на моей карте'
                        : 'Открыть мой объект № $id',
                  ),
                ),
            ]),
          _panel('История управления', [
            if (history.isEmpty)
              Text('Предыдущих решений нет.', style: _muted(context)),
            for (final entry in history) ...[
              Text(
                _text(entry['company_name'], 'Управление завершено'),
                style: _strong,
              ),
              _gap,
              _values(context, {
                'Версия': entry['revision'],
                'Основание': _bases[entry['basis']],
                'Период': entry['void'] == true ? 'Отменено' : _period(entry),
                if (entry['auto_renew'] != true &&
                    entry['contract_end'] != entry['end'])
                  'Срок по постановлению': _date(
                    entry['contract_end'],
                    end: true,
                  ),
                'Документ': _doc(entry),
                'Орган': entry['issuer'],
                'Ссылка на документ': entry['document_url'],
                'Акт о прекращении': _terminationDetails(entry),
                'Условие прекращения': entry['end_condition'],
                'Контроль': _date(entry['control_date']),
                'Источник': _source(entry['source']),
                'Сведения на': _date(entry['as_of']),
                'Опубликовано': _publicationTime(
                  entry['published_at'] ?? entry['created_at'],
                ),
                'Автор': entry['author'],
                'Ведомство': entry['organization'],
                'Решение': entry['reason'],
              }),
              if (entry != history.last) const Divider(),
            ],
          ]),
        ]);
      },
    );
  }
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
  final _housesHeading = GlobalKey();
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
  }

  void _showHouses() {
    final heading = _housesHeading.currentContext;
    if (heading != null) {
      Scrollable.ensureVisible(
        heading,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _houseSubtitle(BuildContext context, RegistryData h) {
    final selected = _map(h['selected_period']);
    final period = selected.isNotEmpty ? selected : h;
    final label = switch (state) {
      'future' => 'Будущее назначение',
      'excluded' => 'Завершённое управление',
      'conflict' => 'Спорное назначение',
      _ => '',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 5),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            if (selected.isNotEmpty && label.isNotEmpty)
              _badge(
                label,
                state == 'conflict'
                    ? AppTheme.orange(context)
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            _badge(_basis(period), _color(context, period)),
          ],
        ),
        _rowMeta(context, _cardLine([_doc(period), _period(period)])),
        if (selected.isNotEmpty &&
            (state.isNotEmpty || h['basis'] != period['basis']))
          _rowMeta(
            context,
            _cardLine([
              'На дату просмотра — ${_name(h)}',
              if (h['basis'] != null || h['status'] == 'basis_review')
                _basis(h),
            ]),
            icon: Icons.event_outlined,
          ),
      ],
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

  @override
  Widget build(BuildContext context) {
    final r = widget.row;
    final licenses = _items(r['licenses']),
        summaries = _items(r['summaries']),
        counts = _map(r['counts']);
    final numbers = licenses
        .map((l) => _text(l['number']))
        .where((v) => v.isNotEmpty)
        .toSet();
    final selectedNumber = numbers.contains(license) ? license : '';
    // The company and its totals are regional. Only its house list is filtered.
    final city = _text(widget.territory);
    final filtered =
        city.isNotEmpty ||
        selectedNumber.isNotEmpty ||
        state.isNotEmpty ||
        basis.isNotEmpty;
    final history = _items(r['history']);
    final overview = [
      _panel(
        _text(r['name'], 'Организация № ${r['id']}'),
        [
          _companyBadges(context, r, widget.canSeeLocal, territory: city),
          TextButton.icon(
            icon: const Icon(Icons.apartment_rounded, size: 18),
            onPressed: _showHouses,
            label: Text(
              city.isEmpty ? 'К списку домов' : 'К списку домов · $city',
            ),
          ),
          if (r['full_name'] != null && r['full_name'] != r['name']) ...[
            SelectableText(_text(r['full_name']), style: _muted(context)),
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
            for (final e in _map(r['dates']).entries)
              _source(e.key): _date(e.value),
          }),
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
          Wrap(
            spacing: 8,
            children: [
              if (widget.rights.allows('originals') &&
                  widget.rights.territories.isEmpty &&
                  widget.knownAt == null)
                TextButton.icon(
                  icon: const Icon(Icons.table_rows_outlined),
                  label: const Text('Исходные строки УО'),
                  onPressed: () => _dialog<void>(
                    context,
                    _OriginalRows(row: r, company: true),
                  ),
                ),
              if (writable && widget.rights.allows('curate'))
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
          ),
        ],
        action: writable
            ? IconButton(
                tooltip: 'Изменить реквизиты',
                onPressed: () =>
                    _editCompany(context, widget.rights, r, r['revision']),
                icon: const Icon(Icons.edit_outlined),
              )
            : null,
      ),
      _panel('Лицензии', [
        if (licenses.isEmpty)
          Text('Сведения о лицензиях не поступали.', style: _muted(context)),
        for (final entry in licenses) ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('№ ${_text(entry['number'], 'не указан')}', style: _strong),
              if (_text(entry['status']).isNotEmpty)
                _badge(
                  _text(entry['status']),
                  entry['status'] == 'Прекращена'
                      ? AppTheme.orange(context)
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
            ],
          ),
          _gap,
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
                setState(() {
                  license = _text(entry['number']);
                  basis = state = '';
                  offset = 0;
                });
                _showHouses();
              },
              label: Text(
                selectedNumber == _text(entry['number'])
                    ? 'Лицензия выбрана'
                    : 'Показать дома этой лицензии',
              ),
            ),
          if (entry != licenses.last) const Divider(),
        ],
      ]),
      KeyedSubtree(
        key: _housesHeading,
        child: _panel('Дома в управлении', [
          if (city.isNotEmpty) ...[
            const Text('По всей республике', style: _strong),
            _gap,
          ],
          _values(context, {
            'Всего на дату просмотра': counts['total'],
            if (widget.canSeeLocal) 'На моей карте': counts['mine'],
            for (final e in _bases.entries) e.value: counts[e.key],
            if ((_integer(counts['basis_review']) ?? 0) > 0)
              'Основание уточняется': counts['basis_review'],
          }),
          if (city.isNotEmpty) ...[
            const Divider(),
            _rowMeta(
              context,
              'Территория · $city',
              icon: Icons.location_on_outlined,
            ),
          ],
          _filters([
            if (numbers.isNotEmpty)
              _dropdown(
                'Лицензия',
                selectedNumber,
                {
                  '': 'Все лицензии',
                  for (final n in numbers) n: 'Лицензия № $n',
                },
                (v) => setState(() {
                  license = v;
                  offset = 0;
                }),
              ),
            _dropdown(
              'Управление',
              state,
              const {
                '': 'Действующие дома',
                'future': 'Будущие назначения',
                'excluded': 'Исключённые дома',
                'conflict': 'Спорные назначения',
              },
              (v) => setState(() {
                state = v;
                offset = 0;
              }),
            ),
            _dropdown(
              'Сортировка по домам',
              order,
              _sortNames,
              (v) => setState(() {
                order = v;
                offset = 0;
              }),
            ),
            _dropdown(
              'Основание',
              basis,
              {'': 'Все основания', ..._bases},
              (v) => setState(() {
                offset = 0;
                basis = v;
              }),
            ),
          ]),
          _gap,
          _Load(
            request: registryRequest('/houses', {
              'company_id': r['id'],
              if (city.isNotEmpty) ...{
                'territory': city,
                'territory_exact': true,
              },
              'limit': 12,
              'offset': offset,
              'as_of': ?widget.asOf,
              'known_at': ?widget.knownAt,
              if (selectedNumber.isNotEmpty) 'license_number': selectedNumber,
              if (state.isNotEmpty) 'status': state,
              'sort': order,
              if (basis != '') 'basis': basis,
            }),
            builder: (response) {
              final items = _items(response['items']);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (filtered && response['total'] != null)
                    Text(
                      city.isEmpty
                          ? 'По выбранным условиям · ${response['total']}'
                          : '$city · домов по фильтру · ${response['total']}',
                      style: _muted(
                        context,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  if (items.isEmpty)
                    Text(
                      'Нет домов по выбранным условиям.',
                      style: _muted(context),
                    ),
                  for (final h in items) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_text(h['address']), style: _strong),
                      subtitle: _houseSubtitle(context, h),
                      trailing: const Tooltip(
                        message: 'Открыть карточку дома',
                        child: Icon(Icons.chevron_right_rounded),
                      ),
                      onTap: () => _open(
                        context,
                        houseId: h['id'],
                        asOf: widget.asOf,
                        knownAt: widget.knownAt,
                        territory: widget.territory,
                      ),
                    ),
                    if (h != items.last) const Divider(height: 1),
                  ],
                  if ((response['total'] ?? 0) > 12)
                    _Pager(
                      offset: offset,
                      total: response['total'],
                      limit: 12,
                      onPage: (v) => setState(() => offset = v),
                    ),
                ],
              );
            },
          ),
        ]),
      ),
    ];
    return _page(context, [
      // Keep the jump target mounted even on a phone with several licences.
      Column(children: overview),
      _panel('История организации', [
        if (history.isEmpty)
          Text('Изменения не зарегистрированы.', style: _muted(context)),
        if (history.length > 10 || historyOffset != 0)
          _Pager(
            total: history.length,
            offset: historyOffset,
            limit: 10,
            onPage: (o) => setState(() => historyOffset = o),
          ),
        for (final e in history.skip(historyOffset).take(10)) ...[
          Text(
            _text(e['description'], 'Версия ${e['revision']}'),
            style: _strong,
          ),
          _values(context, {
            'Источник': _source(e['source']),
            'Основание': _bases[e['basis']],
            'Сведения на': _date(e['as_of']),
            'Документ': _doc(e),
            'Период': _period(e),
            'Опубликовано': _publicationTime(
              e['created_at'] ?? e['published_at'],
            ),
            'Основание изменения': e['reason'],
          }),
          if (e['house_id'] != null)
            TextButton(
              onPressed: () => _open(
                context,
                houseId: e['house_id'],
                asOf: widget.asOf,
                knownAt: widget.knownAt,
                territory: widget.territory,
              ),
              child: Text('Открыть дом № ${e['house_id']}'),
            ),
          if ((_integer(e['revision']) ?? 0) > 0)
            TextButton.icon(
              onPressed: () => _dialog<void>(
                context,
                _VersionDiff(
                  before: _integer(e['revision'])! - 1,
                  after: _integer(e['revision'])!,
                  query: _text(r['inn'], _text(r['name'])),
                ),
              ),
              icon: const Icon(Icons.difference_outlined, size: 18),
              label: Text('Сравнить версию ${e['revision']} с предыдущей'),
            ),
          if (e != history.last) const Divider(),
        ],
      ]),
      if (summaries.isNotEmpty)
        _panel('Сводка реестра организаций', [
          Text(
            'Заявленные показатели Word не назначают управляющую организацию конкретному дому.',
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
              'Всего': s['total'],
              'Площадь, м²': s['area'],
              'Подтверждено на дату документа': s['matched_total'],
              'Разница со сводкой': s['difference'],
            }),
            Text(
              s['difference'] == null
                  ? 'Нет сопоставимых данных на дату документа.'
                  : 'Разница равна числу подтверждённых адресов за вычетом итога Word. Она сама по себе не определяет спорные адреса.',
              style: _muted(context),
            ),
          ],
        ]),
    ]);
  }
}
