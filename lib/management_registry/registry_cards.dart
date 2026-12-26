part of 'management_registry_screen.dart';

String _terminationDetails(RegistryData row) {
  final act = _map(row['termination']);
  return [
    _doc(act),
    _text(act['issuer']),
    _text(act['document_url']),
  ].where((s) => s.isNotEmpty).join(' · ');
}

Widget _importHeading(BuildContext context, RegistryData row) {
  final status = row['status'];
  final blocked =
      row['source'] == 'admin' &&
      (status == 'review' || status == 'addresses') &&
      _map(row['admin_validation'])['blocked'] == true;
  final color = switch (status) {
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
      _badge(label, blocked ? AppTheme.red(context) : color),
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
  });
  final _Section section;
  final RegistryData row;
  final bool selected;
  final bool canSeeLocal;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final h = row;
    final counts = _map(row['counts']);
    final title = switch (section) {
      _Section.houses => _text(h['address'], 'Адрес уточняется'),
      _Section.organizations => _text(h['name'], 'Организация № ${h['id']}'),
      _Section.imports => _text(h['filename'], 'Файл без названия'),
      _Section.issues => _text(h['address'], 'Вопрос № ${h['id']}'),
    };
    final info = switch (section) {
      _Section.houses => [
        if (!_text(h['address']).contains(_text(h['territory'])))
          _text(h['territory']),
        _name(h),
        _doc(h),
        _period(h),
        if (h['confirmed_as_of'] != null)
          'Сведения на ${_date(h['confirmed_as_of'])}',
      ],
      _Section.organizations => [
        if (h['legal_form'] != null) _text(h['legal_form']),
        if (h['inn'] != null) 'ИНН ${h['inn']}',
        if (h['ogrn'] != null) 'ОГРН ${h['ogrn']}',
        if (h['license_status'] != null) _text(h['license_status']),
        if (h['as_of'] != null) 'Сведения на ${_date(h['as_of'])}',
        for (final basis in _bases.entries)
          if (counts[basis.key] != null)
            '${basis.value} · ${counts[basis.key]}',
      ],
      _Section.imports => [
        _source(h['source']),
        if (h['history_only'] == true) 'Только история',
        _text(h['territory']),
        _text(h['author']),
      ],
      _Section.issues => [
        _text(h['category']),
        _text(h['message']),
        if (h['age_days'] != null) 'В очереди, дней · ${h['age_days']}',
      ],
    };
    final accent = AppTheme.accent(context);
    return Material(
      color: selected ? accent.withAlpha(19) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 13, 9, 13),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                width: 3,
                color: selected ? accent : Colors.transparent,
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (section == _Section.imports) ...[
                      _importHeading(context, h),
                      const SizedBox(height: 5),
                    ],
                    Text(
                      title,
                      style: _strong.copyWith(
                        color: selected ? _accentText(context) : null,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      info.where((s) => s.isNotEmpty).join(' · '),
                      style: _muted(context),
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        if (section == _Section.houses) ...[
                          _badge(_basis(h), _color(context, h)),
                          if (h['status'] == 'confirmed')
                            _badge('Подтверждено', Colors.teal),
                          if (h['in_registry'] == true &&
                              h['basis'] != 'license_registry')
                            _badge('Есть в реестре', Colors.teal),
                          if (canSeeLocal &&
                              (h['location_ids'] as List?)?.isNotEmpty == true)
                            _badge('На карте', accent),
                        ],
                        if (section == _Section.organizations) ...[
                          _badge('Домов · ${counts['total'] ?? 0}', accent),
                          if (h['license_count'] != null)
                            _badge('Лицензий · ${h['license_count']}', accent),
                          if (canSeeLocal && _integer(counts['mine']) != null)
                            _badge('На карте · ${counts['mine']}', Colors.teal),
                        ],
                        if (section == _Section.imports) ...[
                          if (_text(h['as_of']).isNotEmpty)
                            Text(
                              'Сведения на ${_date(h['as_of'])}',
                              style: _muted(context),
                            ),
                          if (_text(h['created_at']).isNotEmpty)
                            Text(
                              'Загружено ${_publicationTime(h['created_at'])}',
                              style: _muted(context),
                            ),
                        ],
                        if (section == _Section.issues && h['assigned'] == true)
                          _badge(
                            h['mine'] == true
                                ? 'У меня в работе'
                                : 'У куратора',
                            Colors.teal,
                          ),
                        if (section == _Section.issues &&
                            h['status'] != null &&
                            h['status'] != 'open')
                          _badge(
                            h['status'] == 'resolved'
                                ? 'Закрыт'
                                : 'Нужны документы',
                            accent,
                          ),
                        if (section == _Section.issues)
                          _badge(
                            [
                              _source(h['source']),
                              if (h['row'] != null) 'Строка ${h['row']}',
                            ].join(' · '),
                            AppTheme.orange(context),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: Theme.of(context).colorScheme.outline,
              ),
            ],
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
    this.editInitially = false,
    this.reviewRequest,
    this.issueId,
  });
  final _Section section;
  final _ReviewRequest? reviewRequest;
  final int id;
  final RegistryAccess rights;
  final String? asOf, knownAt;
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
          );
        }
        if (widget.section == _Section.imports) {
          return _ImportCard(row: data, rights: widget.rights,
            reviewRequest: widget.reviewRequest);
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
            if (!conflict && assigned != null)
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  alignment: Alignment.centerLeft,
                ),
                onPressed: () => _open(
                  context,
                  companyId: assigned,
                  asOf: widget.asOf,
                  knownAt: widget.knownAt,
                ),
                icon: const Icon(Icons.business_outlined),
                label: Text(_name(data), style: _strong),
              )
            else
              Text(_name(data), style: _strong),
            _gap,
            _badge(_basis(data), _color(context, data)),
            if (data['prolonged'] == true) ...[
              _gap,
              _badge('Пролонгировано', Colors.teal),
            ],
            _gap,
            _values(context, {
              'Документ': _doc(data),
              'Орган': data['issuer'],
              'Период': _period(data),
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
            if (conflict)
              _info(
                context,
                'Источники расходятся. Решение требует проверки.',
                warning: true,
              )
            else if (_text(data['note']).isNotEmpty ||
                data['in_registry'] == true) ...[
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
            if (allowed)
              Padding(
                padding: const EdgeInsets.only(top: 10),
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
  });
  final RegistryData row;
  final RegistryAccess rights;
  final bool canSeeLocal;
  final String? asOf, knownAt;
  @override
  State<_CompanyCard> createState() => _CompanyCardState();
}

class _CompanyCardState extends State<_CompanyCard> {
  int offset = 0, historyOffset = 0;
  String basis = '', license = '', state = '', order = 'address';
  bool get writable =>
      widget.row['archived'] != true &&
      widget.asOf == null &&
      widget.knownAt == null &&
      widget.rights.canEditCompanies &&
      widget.row['revision'] != null;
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
    final history = _items(r['history']);
    return _page(context, [
      _panel(
        _text(r['name']),
        [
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
          Text('№ ${_text(entry['number'], 'не указан')}', style: _strong),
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
            'Статус': entry['status'],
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
              onPressed: () => setState(() {
                license = _text(entry['number']);
                basis = state = '';
                offset = 0;
              }),
              label: Text(
                selectedNumber == _text(entry['number'])
                    ? 'Лицензия выбрана'
                    : 'Показать дома этой лицензии',
              ),
            ),
        ],
      ]),
      _panel('Дома в управлении', [
        _values(context, {
          'Всего': counts['total'],
          if (widget.canSeeLocal) 'На моей карте': counts['mine'],
          for (final e in _bases.entries) e.value: counts[e.key],
          if ((_integer(counts['basis_review']) ?? 0) > 0)
            'Основание уточняется': counts['basis_review'],
        }),
        if (numbers.isNotEmpty)
          _dropdown(
            'Лицензия',
            selectedNumber,
            {'': 'Все лицензии', for (final n in numbers) n: 'Лицензия № $n'},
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
        _gap,
        _Load(
          request: registryRequest('/houses', {
            'company_id': r['id'],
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
                if (items.isEmpty)
                  Text(
                    'Нет домов по выбранным условиям.',
                    style: _muted(context),
                  ),
                for (final h in items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_text(h['address']), style: _strong),
                    subtitle: Text(
                      [
                        if (_map(h['selected_period']).isNotEmpty) ...[
                          _basis(_map(h['selected_period'])),
                          _doc(_map(h['selected_period'])),
                          _period(_map(h['selected_period'])),
                          if (state.isNotEmpty)
                            'На дату просмотра — ${_name(h)}',
                        ] else ...[
                          _basis(h),
                          _period(h),
                        ],
                      ].where((s) => s.isNotEmpty).join(' · '),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(
                      context,
                      houseId: h['id'],
                      asOf: widget.asOf,
                      knownAt: widget.knownAt,
                    ),
                  ),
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
