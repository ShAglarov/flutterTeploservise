part of 'screens.dart';

String _rubles(dynamic cents) {
  if (cents == null) return '—';
  final value = BigInt.parse(cents.toString());
  final digits = value.abs().toString().padLeft(3, '0');
  return '${value.isNegative ? '−' : ''}${digits.substring(0, digits.length - 2)},${digits.substring(digits.length - 2)} ₽';
}

String _who(_Json source) {
  final date = DateTime.parse(
    source['created_at'],
  ).toLocal().toString().split(' ');
  return '${_date(date.first)} ${date.last.substring(0, 5)} · автор № ${source['actor_id']}';
}

String _release(_Json version) =>
    'Версия ${version['version']} · ${version['status'] == 'released' ? 'Выпущен' : 'Черновик'}';

String _freshLabel(_Json data) {
  final affected = [
    if (data['accounting'] == true) 'бухгалтерская форма',
    if (data['activity'] == true) 'расчёт ФХД',
    if (data['advances'] == true) 'подотчёт',
    if (data['periods'] == true) 'закрытые периоды',
    if (data['roster'] == true) 'перечень домов',
    if (data['function'] == true) 'тип организации',
    for (final id in data['house_ids'] as List) 'дом № $id',
  ];
  return affected.isEmpty
      ? 'Изменений источников не найдено.'
      : 'Требуют сверки — ${affected.join(', ')}.';
}

class _Options extends StatelessWidget {
  const _Options(this.selected, this.labels, this.choose);
  final int selected;
  final Map<int, String> labels;
  final ValueChanged<int>? choose;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: _input(context),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<int>(
        value: labels.containsKey(selected) ? selected : null,
        isExpanded: true,
        itemHeight: null,
        menuMaxHeight: 420,
        hint: const Text('Выберите версию'),
        items: [
          for (final item in labels.entries)
            DropdownMenuItem(
              value: item.key,
              child: Text(
                item.value,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: choose == null
            ? null
            : (v) {
                if (v != null) choose!(v);
              },
      ),
    ),
  );
}

extension _BundleViews on _BundleState {
  Widget _text(
    String key,
    String label,
    String initial,
    ValueChanged<String> change, {
    String? hint,
    int limit = 500,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 6),
        TextFormField(
          key: ValueKey((input, key)),
          initialValue: initial,
          maxLength: limit,
          maxLines: limit == 10 ? 1 : 3,
          minLines: 1,
          autocorrect: false,
          enableSuggestions: false,
          readOnly: !editable,
          decoration: _input(context, hint: hint),
          onChanged: (v) => _change(() => change(v)),
        ),
      ],
    ),
  );

  Widget _historyPanel(_Json data) {
    final year = data['year'] as int;
    final history = _rows(data['history']);
    return _Panel(
      children: [
        _Heading(
          CupertinoIcons.calendar,
          'Отчётный год',
          subtitle: data['function'] == 'both' ? 'УК + РСО' : 'УК',
        ),
        const SizedBox(height: 10),
        _Options(
          year,
          {
            for (int y = DateTime.parse(data['today']).year; y >= 2025; y--)
              y: '$y год',
          },
          (y) async {
            if (y == year) return;
            if (await _leave() && _active) {
              await _run(() => _load(y));
            } else if (_active) {
              _update(() {});
            }
          },
        ),
        const SizedBox(height: 12),
        if (history.isEmpty)
          const _Caption('Комплектов за этот год пока нет.')
        else ...[
          if (!offline && data['freshness'] != null)
            _Caption(_freshLabel(data['freshness'])),
          const SizedBox(height: 10),
          _Tile(
            _release(history.first),
            hint: '${_who(history.first)}\n${history.first['reason']}',
            icon: CupertinoIcons.folder_open,
            onTap: () => _open(history.first['id']),
          ),
          if (history.length > 1)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Другие версии · ${history.length - 1}'),
              children: [
                for (final row in history.skip(1))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _Tile(
                      _release(row),
                      hint: '${_who(row)}\n${row['reason']}',
                      onTap: () => _open(row['id']),
                    ),
                  ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _periods(_Json data) {
    final periods = _rows(data['periods']);
    final closed =
        periods.isNotEmpty &&
        (periods.last['through'] as String).compareTo(
              '${data['year']}-12-31',
            ) >=
            0;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(closed ? 'Декабрь закрыт' : 'Декабрь не закрыт'),
      subtitle: _Caption('Закрытий за период — ${periods.length}'),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in periods)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('№ ${p['id']} до ${_date(p['through'])} · ${_who(p)}'),
          ),
      ],
    );
  }

  List<Widget> _editor(_Json data) {
    final form = input!;
    final accounts = _rows(data['accounts']), acts = _rows(data['activities']);
    final houses = _rows(data['houses']);
    final managed = houses.where((h) => h['managed'] == true);
    final selected = managed
        .where((h) => form.houses.containsKey(h['house_id']))
        .length;
    final year = data['year'] as int;
    final visible = houses.where(
      (h) => '${h['address']} ${h['house_id']}'.toLowerCase().contains(search),
    );
    return [
      _historyPanel(data),
      if (data['unavailable'] != null)
        _Notice(data['unavailable'], error: true),
      if (recovered != null && data['token'] != null)
        _Panel(
          tinted: true,
          children: [
            _Heading(
              CupertinoIcons.device_phone_portrait,
              'Черновик на устройстве за $year год',
            ),
            const SizedBox(height: 10),
            FilledButton.tonal(
              onPressed: () => _update(() {
                input = _Composition(recovered!['base'], recovered!['local']);
                recovered = null;
                dirty = localSaved = true;
              }),
              child: const Text('Восстановить состав'),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () async {
                if (await _confirm(
                  'Удалить локальный черновик?',
                  'Версии на сервере сохранятся.',
                  'Удалить',
                )) {
                  await _run(_remove);
                }
              },
              child: const Text('Удалить с устройства'),
            ),
          ],
        ),
      if (!session.manage)
        const _Notice(
          'Доступен просмотр сохранённых комплектов. Создание версии требует права управления финансами.',
        ),
      if (editable) ...[
        if (stale)
          _Panel(
            tinted: true,
            children: [
              const _Heading(
                CupertinoIcons.exclamationmark_circle,
                'Источники изменились',
                subtitle:
                    'Ваш выбор сохранён. Проверьте версии форм, закрытия и новый расчёт ФХД.',
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: offline
                    ? null
                    : () async {
                        if (await _confirm(
                          'Принять обновлённые источники?',
                          'Версии выбранных форм и ваши правки сохранятся. Расчёт ФХД и периоды будут проверены повторно.',
                          'Принять после сверки',
                        )) {
                          _change(() => form.base = _base(data));
                        }
                      },
                child: const Text('Сверить и продолжить'),
              ),
            ],
          ),
        _Panel(
          children: [
            const _Heading(
              CupertinoIcons.doc_text,
              'Бухгалтерская отчётность',
              subtitle:
                  'Суммы берутся из сохранённой формы по регистрам бухучёта.',
            ),
            const SizedBox(height: 10),
            _Options(
              form.account ?? 0,
              {
                0: 'Без формы · только черновик',
                for (final item in accounts)
                  item['id'] as int:
                      '${_versionLabel(item)} · ${_modeLabel(item['mode'])}',
              },
              (id) => _change(() {
                form.account = id == 0 ? null : id;
                form.register = '';
              }),
            ),
            KeyedSubtree(
              key: ValueKey(form.account),
              child: _text(
                'register',
                'Источник строк',
                form.register,
                (v) => form.register = v,
                hint: 'Регистры, номер и дата',
              ),
            ),
            TextButton.icon(
              onPressed: () => _source('/finance/annual'),
              icon: const Icon(CupertinoIcons.arrow_up_right_square),
              label: const Text('Открыть бухгалтерскую форму'),
            ),
          ],
        ),
        _Panel(
          children: [
            const _Heading(
              CupertinoIcons.chart_bar,
              'ФХД и закрытые периоды',
              subtitle:
                  'Проверьте расчёт по журналу, начислениям и распределениям за год.',
            ),
            const SizedBox(height: 12),
            _Options(
              form.activity ?? 0,
              {
                0: 'Зафиксировать текущий расчёт',
                for (final a in acts)
                  a['id'] as int:
                      'Версия ${a['version']} · ${_date(a['created_at'])}',
              },
              (id) => _change(() => form.activity = id == 0 ? null : id),
            ),
            const SizedBox(height: 12),
            _Caption(
              'Текущий расчёт · поступило ${_rubles(data['activity_totals']['income_cents'])} · расходы ${_rubles(data['activity_totals']['expense_cents'])}',
            ),
            _Caption(
              'Без привязки к дому · ${_rubles(data['distribution']['unallocated_cents'])}',
            ),
            if (data['advance_attachment'] case final Map appendix) ...[
              _Caption(
                'Приложение по подотчёту на ${_date(appendix['as_of'])} сохранится с этой версией.',
              ),
              TextButton.icon(
                onPressed: () async {
                  await Navigator.of(context).pushNamed(
                    '/finance/advances',
                    arguments: const {'section': 'annual'},
                  );
                  if (_active) await _refresh();
                },
                icon: const Icon(CupertinoIcons.doc_text_search),
                label: const Text('Проверить подотчёт'),
              ),
            ],
            _periods(data),
            _warnings(data['warnings']),
            TextButton.icon(
              onPressed: () => _source('/finance/activity'),
              icon: const Icon(CupertinoIcons.arrow_up_right_square),
              label: const Text('Проверить ФХД'),
            ),
          ],
        ),
        _Panel(
          children: [
            _Heading(
              CupertinoIcons.house,
              'Дома под управлением · $selected из ${managed.length}',
              subtitle:
                  'Выберите сохранённые версии и укажите фактические даты управления. Выбывшие дома доступны из архива.',
            ),
            if (houses.isNotEmpty) ...[
              const SizedBox(height: 12),
              TextFormField(
                key: ValueKey(('find', year)),
                initialValue: search,
                decoration: _input(context, hint: 'Адрес или номер дома'),
                onChanged: (v) =>
                    _update(() => search = v.trim().toLowerCase()),
              ),
            ],
            TextButton.icon(
              onPressed: () => _source('/finance/building-year'),
              icon: const Icon(CupertinoIcons.arrow_up_right_square),
              label: const Text('Подготовить отчёт по дому'),
            ),
            if (visible.isEmpty) const _Caption('Дома не найдены.'),
          ],
        ),
        for (final h in visible) _houseChoice(h, form, year),
        _Panel(
          children: [
            const _Heading(
              CupertinoIcons.checkmark_shield,
              'Сохранение версии',
              subtitle:
                  'При пропусках сохраните черновик. Для выпуска заполните формы и закройте декабрь.',
            ),
            _text(
              'questions',
              'Открытые вопросы',
              form.questions,
              (v) => form.questions = v,
              hint: 'Пусто, если всё решено',
            ),
            _text(
              'reason',
              'Причина создания версии *',
              form.reason,
              (v) => form.reason = v,
              hint: 'Например, исправление акта декабря',
            ),
            const SizedBox(height: 12),
            if (dirty && localSaved)
              const _Caption('Черновик состава сохранён на устройстве.'),
            if (offline || stale)
              const _Caption(
                'Выпуск доступен после подключения и сверки источников.',
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (_slot != null && (offline || draftError != null))
                  OutlinedButton(
                    onPressed: _persist,
                    child: const Text('Сохранить на устройстве'),
                  ),
                if (!offline && !stale) ...[
                  OutlinedButton.icon(
                    onPressed: () => _save('draft'),
                    icon: const Icon(CupertinoIcons.cloud_upload),
                    label: const Text('Сохранить черновик комплекта'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _save('released'),
                    icon: const Icon(CupertinoIcons.checkmark_seal),
                    label: const Text('Выпустить комплект'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ],
    ];
  }

  Future<void> _source(String path) async {
    await Navigator.of(context).pushNamed(path);
    if (_active) await _refresh();
  }

  Widget _warnings(List issues) => issues.isEmpty
      ? const SizedBox.shrink()
      : ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('Проверить · ${issues.length}'),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final issue in issues)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(issue),
              ),
          ],
        );

  Widget _houseChoice(_Json item, _Composition form, int year) {
    final id = item['house_id'] as int;
    final versions = _rows(item['versions']);
    final selected = form.houses[id];
    final current = versions
        .where((v) => v['version'] == selected?['version'])
        .firstOrNull;
    return KeyedSubtree(
      key: ValueKey((form, id)),
      child: _Panel(
        children: [
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: selected != null,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(item['address'] ?? 'Дом № $id'),
            subtitle: _Caption(
              '${item['managed'] == true ? 'В управлении' : 'Архив'} · ${versions.isEmpty ? 'нет версии' : 'версий — ${versions.length}'}',
            ),
            onChanged: versions.isEmpty && selected == null
                ? null
                : (on) => _change(() {
                    if (on == true) {
                      form.houses[id] = {
                        'house_id': id,
                        'version': versions.first['version'],
                        'document': '',
                      };
                    } else {
                      form.houses.remove(id);
                    }
                  }),
          ),
          if (selected != null) ...[
            _Options(selected['version'], {
              for (final v in versions)
                v['version'] as int:
                    'Версия ${v['version']} · ${_date(v['created_at'])}',
            }, (n) => _change(() => selected['version'] = n)),
            const SizedBox(height: 8),
            if (current != null)
              _Caption(
                'Пропуски в форме — ${current['missing']} · замечания — ${current['warnings']}',
              ),
            KeyedSubtree(
              key: ObjectKey(selected),
              child: _Tiles([
                for (final key in ['from_date', 'to_date'])
                  _text(
                    '$id-$key',
                    key == 'from_date'
                        ? 'Начало управления'
                        : 'Окончание в этом году',
                    selected[key] ?? '',
                    (v) => selected[key] = v.isEmpty ? null : v,
                    hint: 'ГГГГ-ММ-ДД',
                    limit: 10,
                  ),
              ]),
            ),
            TextButton(
              onPressed: () => _change(
                () => form.houses[id] = {
                  ...selected,
                  'from_date': '$year-01-01',
                  'to_date': '$year-12-31',
                },
              ),
              child: const Text('Управляли весь год'),
            ),
            _text(
              '$id-doc',
              'Подтверждающий документ',
              selected['document'] ?? '',
              (v) => form.houses[id]!['document'] = v,
              hint: 'Договор или решение, номер и дата',
            ),
          ],
        ],
      ),
    );
  }

  Widget _downloadRow(String source, {int? house}) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final ext in [
          'pdf',
          if (source == 'account' || source == 'advances') 'xlsx',
          if (source == 'advances') 'docx',
        ])
          OutlinedButton.icon(
            onPressed: () => _download(source, ext, house: house),
            icon: Icon(
              ext == 'pdf'
                  ? CupertinoIcons.arrow_down_to_line
                  : CupertinoIcons.table,
              size: 18,
            ),
            label: Text(
              ext == 'xlsx'
                  ? 'Скачать Excel'
                  : ext == 'docx'
                  ? 'Скачать Word'
                  : switch (source) {
                      'advances' => 'PDF подотчёта',
                      'account' => 'PDF бухгалтерии',
                      'activity' => 'PDF ФХД',
                      _ => 'PDF дома № $house',
                    },
            ),
          ),
      ],
    ),
  );

  List<Widget> _archive(_Json row) {
    final account = row['account'] as _Json?;
    final act = row['activity'] as _Json;
    final history = _rows(
      info!['history'],
    ).where((v) => (v['version'] as int) < row['version']).toList();
    final events = _rows(row['events']);
    final signed = events.any((e) => e['event'] == 'signed');
    final delivered = events.any((e) => e['event'] == 'transmitted');
    final export = session.export && !offline;
    final changes = _rows(comparison?['changes'] ?? row['changes']);
    return [
      _Panel(
        children: [
          _Heading(CupertinoIcons.folder, _release(row), subtitle: _who(row)),
          const SizedBox(height: 10),
          Text(row['reason']),
          _Caption(
            'Подготовлено домов под управлением — ${row['ready']} из ${row['managed']}.',
          ),
          if (!offline)
            _Caption(
              fresh != null
                  ? _freshLabel(fresh!)
                  : 'Актуальность пока не проверена.',
            ),
          if ((row['questions'] as String).isNotEmpty)
            Text('Вопросы · ${row['questions']}'),
          _warnings(row['gaps']),
          for (final omitted in _rows(row['omitted']))
            _Caption('Вне комплекта · ${omitted['address']}'),
          _periods(row),
          if (!export)
            _Caption(
              offline
                  ? 'Скачивание доступно при подключении к серверу.'
                  : 'Для скачивания нужно право выгрузки.',
            ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              TextButton.icon(
                onPressed: _back,
                icon: const Icon(CupertinoIcons.arrow_left),
                label: const Text('Все версии'),
              ),
              if (editable)
                OutlinedButton(
                  onPressed: () async {
                    if (await _confirm(
                      'Вернуться к составу версии ${row['version']}?',
                      'Текущий ввод будет заменён выбранными формами и данными домов. Периоды и расчёт ФХД сверим при сохранении. Архив не изменится.',
                      'Взять за основу',
                    )) {
                      _change(() {
                        input = _Composition(_base(info!), {
                          ...row['selection'] as _Json,
                          'questions': row['questions'],
                        });
                        detail = comparison = fresh = null;
                        search = '';
                      });
                    }
                  },
                  child: const Text('Использовать состав версии'),
                ),
            ],
          ),
        ],
      ),
      if (row['previous_id'] != null)
        _Panel(
          children: [
            _Heading(
              CupertinoIcons.arrow_right_arrow_left,
              'Что изменилось · ${changes.length}',
              subtitle:
                  'По сравнению с версией ${comparison?['before']?['version'] ?? (row['version'] as int) - 1}',
            ),
            if (history.length > 1) ...[
              const SizedBox(height: 10),
              _Options(
                comparison?['before']?['id'] ?? row['previous_id'],
                {for (final item in history) item['id'] as int: _release(item)},
                (id) => _run(() async {
                  final diff =
                      await api.get(
                            '$_bundlePath/$id/compare',
                            query: {'other_id': row['id']},
                          )
                          as _Json;
                  if (_active &&
                      diff['before']['id'] == id &&
                      diff['after']['id'] == row['id']) {
                    _update(() => comparison = diff);
                  }
                }),
              ),
            ],
            if (changes.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Показать строки'),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final line in changes) _difference(line)],
              ),
          ],
        ),
      if (account != null)
        _Panel(
          children: [
            _Heading(
              CupertinoIcons.doc_text,
              'Бухгалтерская форма · версия ${account['version']}',
              subtitle:
                  '${_modeLabel(account['mode'])} · ${account['revision']}\n${account['period']}\n${_who(account)}',
            ),
            const SizedBox(height: 8),
            Text('Источник строк · ${account['register_source']}'),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Строки по регистрам'),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final line in _rows(account['rows'])) ...[
                  Text(
                    '${line['code']} · ${line['label']}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  for (final (i, value)
                      in (line['amounts_cents'] as List).indexed)
                    _Caption('${line['columns'][i]} · ${_rubles(value)}'),
                  const Divider(),
                ],
              ],
            ),
            const _Caption(
              'PDF и редактируемая копия Excel используют одну бухгалтерскую версию.',
            ),
            if (export) _downloadRow('account'),
          ],
        ),
      if (row['advance_attachment'] case final Map appendix)
        _Panel(
          children: [
            _Heading(
              CupertinoIcons.doc_text,
              'Подотчёт на ${_date(appendix['as_of'])}',
              subtitle:
                  'Остатки, движения и опись документов по сохранённой версии.',
            ),
            if (export && appendix['can_export'] == true)
              _downloadRow('advances')
            else
              const _Caption(
                'Для скачивания нужны подключение и права выгрузки подотчёта и финансов.',
              ),
          ],
        ),
      _Panel(
        children: [
          _Heading(
            CupertinoIcons.chart_bar,
            'ФХД · ${act['id'] == null ? 'снимок комплекта' : 'архивная версия'} № ${act['version']}',
            subtitle:
                '${_date(act['from_date'])} — ${_date(act['to_date'])}\n${_who(act)}',
          ),
          const SizedBox(height: 10),
          Text('Поступило · ${_rubles(act['totals']['income_cents'])}'),
          Text('Расходы · ${_rubles(act['totals']['expense_cents'])}'),
          Text(
            'Начисления по платёжным документам · ${_rubles(act['accrued_cents'])}',
          ),
          Text(
            'Расходы без привязки к дому · ${_rubles(row['distribution']['unallocated_cents'])}',
          ),
          _warnings(
            {...act['warnings'] as List, ...act['exceptions'] as List}.toList(),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Источники по месяцам'),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Caption(
                'Движения журнала по источникам. Выплаты сотрудникам показаны общим итогом месяца.',
              ),
              for (final source in _rows(row['distribution']['sources'])) ...[
                Text(
                  '${source['month']} · ${source['source']} · ${source['kind']} · ${_rubles(source['delta_cents'])}',
                ),
                if (source['entry_ids'] case final List ids when ids.isNotEmpty)
                  _Caption('Проводки № ${ids.join(', ')}'),
              ],
              for (final m in _rows(act['months']))
                if (m['payroll_cents'] != 0)
                  Text(
                    '${m['label']} · выплаты · ${_rubles(m['payroll_cents'])}',
                  ),
            ],
          ),
          if (_rows(row['distribution']['rules'] ?? []).isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Распределение расходов'),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final rule in _rows(row['distribution']['rules'])) ...[
                  Text(
                    'Проводка № ${rule["entry_id"]} · ${_date(rule["occurred_on"])}',
                  ),
                  _Caption(
                    '${switch (rule["method"]) {
                      "equal" => "Поровну",
                      "remaining" => "По остаткам",
                      "document" => "По документу",
                      _ => "По журналу",
                    }} · версия правила ${rule["rule_version"] ?? "—"}',
                  ),
                  for (final share in _rows(rule["shares"]))
                    Text(
                      'Дом № ${share["house_id"]} · ${_rubles(share["amount_cents"])}',
                    ),
                  if (rule["unallocated_cents"] != 0)
                    Text('Без дома · ${_rubles(rule["unallocated_cents"])}'),
                  const Divider(),
                ],
              ],
            ),
          if (export) _downloadRow('activity'),
        ],
      ),
      for (final h in _rows(row['houses']))
        _Panel(
          children: [
            _Heading(
              CupertinoIcons.house,
              h['address'],
              subtitle:
                  'Версия ${h['version']} · ${h['ready'] == true ? 'Готов' : 'Есть пропуски'}\n${_who(h)}',
            ),
            const SizedBox(height: 10),
            Text(
              'Управление · ${h['from_date'] ?? '—'} — ${h['to_date'] ?? '—'}',
            ),
            Text('Основание · ${h['document']}'),
            Text('Расходы по журналу за год · ${_rubles(h['expense_cents'])}'),
            Text('Из них доля общих расходов · ${_rubles(h['common_cents'])}'),
            _Caption('Ремонт по форме · ${_rubles(h['repair_cents'])}'),
            _warnings([...h['gaps'] as List, ...h['notices'] as List]),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Работы · ${(h['works'] as List).length}'),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final w in _rows(h['works'])) ...[
                  Text('${w['name']} · ${_rubles(w['cost_cents'])}'),
                  if (w['basis'] != null)
                    _Caption('${w['basis']} · ${w['act']}'),
                  const Divider(),
                ],
              ],
            ),
            if (export) _downloadRow('house', house: h['house_id']),
          ],
        ),
      _Panel(
        children: [
          const _Heading(
            CupertinoIcons.clock,
            'История действий',
            subtitle:
                'Скачивание, подпись и передача учитываются отдельно. Pulse не отправляет документы.',
          ),
          const SizedBox(height: 10),
          _Caption(
            'Подпись · ${signed ? 'отмечена' : 'нет отметки'}\nПередача · ${delivered ? 'отмечена' : 'нет отметки'}',
          ),
          if (session.manage &&
              !offline &&
              row['status'] == 'released' &&
              !delivered)
            OutlinedButton(
              onPressed: () => _mark(signed ? 'transmitted' : 'signed'),
              child: Text(signed ? 'Отметить передачу' : 'Отметить подписание'),
            ),
          for (final event in events) ...[
            const Divider(),
            Text(switch (event['event']) {
              'signed' => 'Подписание · ${event['reference']}',
              'transmitted' => 'Передача · ${event['reference']}',
              _ =>
                'Выгрузка ${event['format'].toString().toUpperCase()} · ${_sourceName(event['source'], event['house_id'])} · версия ${event['version']}',
            }),
            _Caption(_who(event)),
          ],
        ],
      ),
    ];
  }

  String _sourceName(String name, [int? house]) => switch (name) {
    'account' => 'Бухгалтерия',
    'activity' => 'ФХД',
    'advances' => 'Подотчёт',
    'bundle' => 'Комплект',
    'periods' => 'Закрытия',
    _ => 'Дом № ${house ?? name.split('.').last}',
  };

  Widget _difference(_Json row) {
    String value(dynamic v) =>
        row['unit'] == 'cents' ? _rubles(v) : v?.toString() ?? '—';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${_sourceName(row['source'])} · ${row['label']}'),
          _Caption('${value(row['before'])} → ${value(row['after'])}'),
        ],
      ),
    );
  }
}
