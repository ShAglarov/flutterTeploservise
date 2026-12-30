part of 'screens.dart';

Tab _tab(IconData icon, String title) => Tab(
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [Icon(icon, size: 18), const SizedBox(width: 7), Text(title)],
  ),
);

extension _Pages on _ArchiveState {
  String _yearHint(_Report report, int year) {
    final count = report.history.where((entry) => entry['year'] == year).length;
    if (count > 0) return 'Версий на сервере — $count';
    return DateTime.parse(report.template['today']).year == year
        ? 'Год ещё идёт'
        : 'Нет версий на сервере';
  }

  Widget _page(_Report report, int index) {
    final last = _tabs!.length - 1;
    if (index == last) return _history(report);
    if (index == last - 1) return _checks(report);
    if (index == 0 || index == last - 2) {
      return _details(report, notes: index != 0);
    }
    final section = report.sections[index - 1];
    return _Sheet(
      section: section,
      report: report,
      initialRow: _rowTarget,
      editable: _editable,
      onChanged: _changed,
      onImport: () => _import(section),
      onCheck: () => _go(last - 1),
    );
  }

  Widget _details(_Report report, {required bool notes}) {
    final last = _tabs!.length - 1;
    final groups = <String, List<_Json>>{};
    for (final field in report.fields) {
      if ((field['group'] == 'Пояснения') != notes) continue;
      final group = field['key'] == 'complete'
          ? 'Готовность комплекта'
          : field['group'] as String;
      (groups[group] ??= []).add(field);
    }
    final complete = groups.remove('Готовность комплекта');
    if (complete != null) groups['Готовность комплекта'] = complete;
    final latest = report.history
        .where((e) => e['id'] == report.latest)
        .firstOrNull;
    final hasChanges = report.dirty;
    final currentYear =
        DateTime.parse(report.template['today']).year == report.year;
    final details = groups.values.expand((items) => items);
    final firstMissing = details
        .where(
          (f) =>
              f['required'] == true &&
              f['key'] != 'complete' &&
              report.text[f['key']]!.trim().isEmpty,
        )
        .firstOrNull;

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: _insets(context),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!notes) ...[
              _Panel(
                children: [
                  _Heading(
                    CupertinoIcons.calendar,
                    report.period,
                    subtitle: hasChanges
                        ? 'Есть изменения вне серверной версии'
                        : latest == null
                        ? 'Новый комплект'
                        : _versionLabel(latest),
                  ),
                  if (currentYear) ...[
                    const SizedBox(height: 8),
                    const _Caption('Год ещё не завершён. Начните с черновика.'),
                  ],
                  if (!session.manage) ...[
                    const SizedBox(height: 8),
                    const _Caption(
                      'Только просмотр. Для правок нужен доступ к управлению финансами.',
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (_editable && firstMissing != null)
                        FilledButton.tonalIcon(
                          onPressed: () => _go(0, field: firstMissing['key']),
                          icon: const Icon(CupertinoIcons.pencil, size: 19),
                          label: const Text('К незаполненному полю'),
                        ),
                      TextButton.icon(
                        onPressed: () => _go(last),
                        icon: const Icon(CupertinoIcons.clock, size: 18),
                        label: Text(
                          session.export ? 'История и выгрузка' : 'Все версии',
                        ),
                      ),
                    ],
                  ),
                  if (session.export &&
                      !_offline &&
                      _recovery == null &&
                      !_stale) ...[
                    if (!hasChanges &&
                        latest != null &&
                        latest['year'] == report.year) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: _downloads(latest),
                      ),
                    ] else if (_editable) ...[
                      const SizedBox(height: 6),
                      const _Caption(
                        'Чтобы скачать Excel или PDF с этими данными, сохраните черновик или подготовленную версию.',
                      ),
                    ],
                  ],
                ],
              ),
              FinanceGuide(
                topic: 'annual',
                reportVersion: latest?['version'] as int?,
                year: report.year,
                title: 'Как собрать отчётность УК',
                hint: 'Выберите год вверху и проверьте реквизиты УК.',
                steps: const [
                  'Уточните у бухгалтера форму отчётности и состав приложений.',
                  'Возьмите суммы из регистров бухучёта. В каждой форме можно вставить таблицу. Движения кассы не определяют выручку, прибыль и баланс.',
                  'Добавьте пояснения и подтвердите полноту внизу «Комплекта». Исправьте замечания на вкладке «Проверка».',
                  'Сохраните версию. В «Истории» выберите Excel для редактирования копии или PDF для печати. Подписание и подача выполняются отдельно.',
                ],
              ),
              _composition(report),
            ] else
              const _Panel(
                children: [
                  _Heading(
                    CupertinoIcons.doc_text,
                    'Пояснения к формам',
                    subtitle:
                        'В строках форм укажите номера заполненных разделов 1–7, например «2, 4.1».',
                  ),
                  SizedBox(height: 8),
                  _Caption(
                    'Не указывайте персональные данные жильцов и работников.',
                  ),
                ],
              ),
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 10),
              child: _Caption('* Обязательные поля для подготовки комплекта'),
            ),
            for (final group in groups.entries)
              _Panel(
                children: [
                  _Heading(
                    switch (group.key) {
                      'Организация' => CupertinoIcons.building_2_fill,
                      'Подпись' => CupertinoIcons.signature,
                      'Готовность комплекта' => CupertinoIcons.checkmark_shield,
                      'Пояснения' => CupertinoIcons.text_alignleft,
                      _ => CupertinoIcons.doc_text,
                    },
                    group.key,
                    subtitle: switch (group.key) {
                      'Организация' =>
                        'Сверьте с выпиской ЕГРЮЛ и уведомлением Росстата.',
                      'Подпись' =>
                        'Заполните реквизиты подписанта. Подписать отчёт нужно отдельно.',
                      'Готовность комплекта' =>
                        'Подтвердите заполнение в конце работы. Любые правки сбросят эту отметку.',
                      _ => null,
                    },
                  ),
                  for (final field in group.value) ...[
                    const SizedBox(height: 16),
                    _Field(
                      key: ValueKey((report, field['key'])),
                      anchor: field['key'] == _fieldTarget ? _anchor : null,
                      field: field,
                      report: report,
                      editable: _editable,
                      onChanged: () => _changed(field['key']),
                    ),
                  ],
                ],
              ),
            if (notes && report.text.containsKey('complete') && _editable)
              _Tile(
                'Подтвердить полноту в комплекте',
                icon: CupertinoIcons.checkmark_circle,
                onTap: () => _go(0, field: 'complete'),
              ),
            if (report.issues != null || report.previousIssues.isNotEmpty) ...[
              const SizedBox(height: 10),
              _Tile(
                'К результатам проверки',
                icon: CupertinoIcons.checkmark_shield,
                onTap: () => _go(last - 1),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _composition(_Report report) {
    final simple = report.mode == 'simple';
    final last = _tabs!.length - 1;
    final notes = report.fields.where((f) => f['group'] == 'Пояснения');
    int entered(_Json section) => _rows(section['rows'])
        .where(
          (row) => report.amounts[row['key']]!.any((v) => v.trim().isNotEmpty),
        )
        .length;
    return _Panel(
      children: [
        const _Heading(
          CupertinoIcons.doc_on_doc,
          'Форма отчётности',
          subtitle: 'Состав форм определяет бухгалтер УК.',
        ),
        const SizedBox(height: 12),
        _Tiles([
          for (final mode in ['full', 'simple'])
            _Tile(
              _modeLabel(mode),
              selected: mode == report.mode,
              hint: mode == 'full'
                  ? 'Подробные строки и приложения'
                  : 'Укрупнённые строки при наличии права',
              onTap: !_editable || mode == report.mode
                  ? null
                  : () => _changeForm(mode: mode),
            ),
        ]),
        if (simple) ...[
          const SizedBox(height: 14),
          const _Caption(
            'Проверьте право УК на упрощённую отчётность. Выберите применимые приложения.',
          ),
          const SizedBox(height: 10),
          _Tiles([
            for (final entry in const {
              'capital': 'Изменения капитала',
              'cashflow': 'Движение денежных средств',
            }.entries)
              _Tile(
                entry.value,
                selected: report.template[entry.key] as bool,
                onTap: !_editable ? null : () => _changeForm(addon: entry.key),
              ),
          ]),
        ],
        const Divider(height: 28),
        const _Heading(
          CupertinoIcons.table,
          'Формы и пояснения',
          subtitle:
              'Откройте форму для ввода или вставки таблицы. Используйте данные бухучёта.',
        ),
        const SizedBox(height: 12),
        _Tiles([
          for (final (index, section) in report.sections.indexed)
            _Tile(
              section['title'],
              icon: _formIcon(section['key']),
              hint:
                  '${section['number']} · строк с данными — ${entered(section)}',
              onTap: () => _go(index + 1),
            ),
          _Tile(
            'Пояснения к отчётности',
            icon: CupertinoIcons.doc_text,
            hint:
                'Заполнено разделов — ${notes.where((field) => report.text[field['key']]!.trim().isNotEmpty).length}',
            onTap: () => _go(last - 2),
          ),
          _Tile(
            'Сверка данных',
            icon: CupertinoIcons.checkmark_shield,
            hint: _checkStatus(report),
            onTap: () => _go(last - 1),
          ),
        ]),
        if (_editable)
          if (report.previousPrepared(report.history)
              case final _Json entry) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _copyPrevious(report, entry),
              icon: const Icon(CupertinoIcons.doc_on_clipboard, size: 19),
              label: Text('Перенести сравнения из ${entry['year']} года'),
            ),
          ],
      ],
    );
  }

  String _checkStatus(_Report report) {
    if (_stale) return 'Сначала сверьте версии';
    final issues = report.issues;
    if (issues == null) {
      return report.previousIssues.isEmpty
          ? 'Нет результатов проверки'
          : 'Повторите проверку';
    }
    return issues.isEmpty ? 'Замечаний нет' : 'Замечаний — ${issues.length}';
  }

  // Сервер возвращает текст. Строим переход только к полю или коду,
  // присутствующему в этом комплекте, не принимаем суммы за коды.
  List<Widget> _issueLinks(_Report report, String issue) {
    final field = report.fields
        .where(
          (f) =>
              issue.contains('«${f['label']}»') ||
              (f['key'] == 'signed_on' && issue.startsWith('Дата для подписи')),
        )
        .firstOrNull;
    if (field != null) {
      final notes = field['group'] == 'Пояснения';
      return [
        TextButton.icon(
          onPressed: () =>
              _go(notes ? _tabs!.length - 3 : 0, field: field['key']),
          icon: const Icon(CupertinoIcons.arrow_right_circle, size: 19),
          label: Text(notes ? 'К пояснению' : 'К полю'),
        ),
      ];
    }
    final keys = <String>{};
    final pattern = RegExp(
      r'(?:строк[а-я]*\s+|проверьте\s+|актив\s*\(|пассиву?\s*\()(\d{4})\b(?:\s+и\s+(\d{4})\b)?',
      caseSensitive: false,
    );
    for (final match in pattern.allMatches(issue)) {
      keys.add(match[1]!);
      if (match[2] != null) keys.add(match[2]!);
    }
    return [
      for (final key in keys)
        for (final (i, section) in report.sections.indexed)
          if (_rows(section['rows']).any((r) => r['key'] == key))
            TextButton.icon(
              onPressed: () => _go(i + 1, row: key),
              icon: const Icon(CupertinoIcons.arrow_right_circle, size: 19),
              label: Text('К строке $key'),
            ),
    ];
  }

  Widget _totals(_Report report) {
    final changes = <String>[];
    for (final section in report.sections) {
      for (final row in _rows(section['rows'])) {
        final key = row['key'] as String;
        final proposed = report.suggested[key];
        if (proposed == null) continue;
        for (final (i, value) in proposed.indexed) {
          if (value.isNotEmpty && report.amounts[key]![i].trim().isEmpty) {
            changes.add(
              '$key · ${section['columns'][i]} → $value ${_unit(key)}',
            );
          }
        }
      }
    }
    return _Panel(
      tinted: true,
      children: [
        _Heading(
          CupertinoIcons.sum,
          'Рассчитанные итоги',
          subtitle:
              'Пустых ячеек для заполнения — ${changes.length}. Введённые суммы сохранятся.',
        ),
        const SizedBox(height: 8),
        for (final line in changes.take(3)) Text(line),
        if (changes.length > 3)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('Ещё ячеек — ${changes.length - 3}'),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final line in changes.skip(3)) Text(line)],
          ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _apply(report.suggested),
          icon: const Icon(CupertinoIcons.add_circled, size: 19),
          label: const Text('Заполнить пустые итоги'),
        ),
        const SizedBox(height: 8),
        const _Caption(
          'После вставки подтвердите полноту заново и повторите проверку.',
        ),
      ],
    );
  }

  Widget _checks(_Report report) {
    final issues = report.issues ?? report.previousIssues;
    final outdated = report.issues == null && issues.isNotEmpty;
    final ok = report.issues?.isEmpty == true && !_stale;
    final String help;
    if (_stale) {
      help = 'Новая версия на сервере. Сверьте её с правками перед проверкой.';
    } else if (!_editable) {
      help = 'Показаны данные открытой версии.';
    } else if (_offline) {
      help =
          'Проверка и сохранение на сервере доступны после подключения к сети.';
    } else if (outdated) {
      help =
          'Ниже прошлые замечания. Вы изменили данные. Нажмите «Проверить» ещё раз.';
    } else if (ok) {
      help =
          'Контрольные соотношения выполнены. Подтвердите полноту данных с бухгалтером.';
    } else if (issues.isNotEmpty) {
      help =
          'Исправьте замечания и повторите проверку. Можно сохранить черновик.';
    } else {
      help =
          'Нажмите «Проверить». Сверим обязательные поля, итоги и связи между формами без сохранения версии.';
    }
    return ListView.builder(
      key: _checksKey,
      padding: _insets(context),
      itemCount: issues.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Panel(
                children: [
                  _Heading(
                    ok
                        ? CupertinoIcons.check_mark_circled
                        : CupertinoIcons.checkmark_shield,
                    'Проверка за ${report.year} год',
                    subtitle: _checkStatus(report),
                    color: ok ? AppTheme.green(context) : null,
                  ),
                  const SizedBox(height: 10),
                  Text(help),
                  if (_editable &&
                      report.text.containsKey('complete') &&
                      report.text['complete'] != 'Да') ...[
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: () => _go(0, field: 'complete'),
                      icon: const Icon(
                        CupertinoIcons.checkmark_circle,
                        size: 18,
                      ),
                      label: const Text('К подтверждению полноты'),
                    ),
                  ],
                  if (_serverReady && ok) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _submit(status: 'prepared'),
                      icon: const Icon(CupertinoIcons.checkmark_seal, size: 19),
                      label: const Text('Сохранить подготовленную версию'),
                    ),
                    const SizedBox(height: 10),
                    const _Caption(_exportHelp),
                  ],
                ],
              ),
              if (_editable && !_stale && report.suggested.isNotEmpty)
                _totals(report),
            ],
          );
        }
        final issue = issues[i - 1];
        final links = _issueLinks(report, issue);
        return _Panel(
          children: [
            _Heading(
              CupertinoIcons.exclamationmark_circle,
              issue,
              color: outdated
                  ? Theme.of(context).colorScheme.onSurfaceVariant
                  : AppTheme.orange(context),
            ),
            if (links.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 10, runSpacing: 8, children: links),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _downloads(_Json entry) {
    final version = 'за ${entry['year']} год, версия ${entry['version']}';
    return [
      Tooltip(
        message: 'Скачать PDF для печати $version',
        child: OutlinedButton.icon(
          onPressed: () => _export(entry, 'pdf'),
          icon: const Icon(CupertinoIcons.arrow_down_to_line, size: 18),
          label: const Wrap(
            spacing: 5,
            children: [Text('Скачать'), Text('PDF')],
          ),
        ),
      ),
      Tooltip(
        message: 'Скачать редактируемую копию Excel $version',
        child: OutlinedButton.icon(
          onPressed: () => _export(entry, 'xlsx'),
          icon: const Icon(CupertinoIcons.table, size: 18),
          label: Wrap(
            spacing: 8,
            runSpacing: 3,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Скачать Excel'),
              Text('XLSX', style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _history(_Report report) {
    final entries = [...report.history]
      ..sort((a, b) {
        final byYear = (b['year'] as int).compareTo(a['year']);
        return byYear != 0
            ? byYear
            : (b['version'] as int).compareTo(a['version']);
      });
    return ListView.builder(
      padding: _insets(context),
      itemCount: entries.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return _Panel(
            children: [
              _Heading(
                CupertinoIcons.clock,
                'Сохранённые версии',
                subtitle: report.template['defaults']['name'] as String?,
              ),
              const SizedBox(height: 10),
              if (!session.export)
                const _Caption(
                  'Для скачивания нужен доступ к выгрузке финансовых отчётов.',
                )
              else if (_offline)
                const _Caption('Для выгрузки подключитесь к сети.')
              else ...[
                const Text(
                  'PDF для печати. Копию Excel можно редактировать. Правки в ней не меняют версию в Pulse.',
                ),
                const SizedBox(height: 6),
                const _Caption(_exportHelp),
              ],
              if (report.dirty) ...[
                const SizedBox(height: 10),
                const _Notice('Правки ещё не вошли в сохранённые версии.'),
              ],
              if (entries.isEmpty || report.dirty) ...[
                const SizedBox(height: 12),
                if (entries.isEmpty) const Text('Сохранённых версий пока нет.'),
                TextButton.icon(
                  onPressed: () => _go(0),
                  icon: const Icon(CupertinoIcons.folder, size: 19),
                  label: Text('К комплекту за ${report.year} год'),
                ),
              ],
            ],
          );
        }
        final entry = entries[i - 1];
        final prepared = entry['status'] == 'prepared';
        final opened = report.year == entry['year'];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (i == 1 || entry['year'] != entries[i - 2]['year'])
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(CupertinoIcons.calendar, size: 19),
                  label: Text(
                    opened
                        ? '${entry['year']} · открыт'
                        : 'Открыть ${entry['year']}',
                  ),
                  onPressed: () => opened ? _go(0) : _load(entry['year']),
                ),
              ),
            _Panel(
              children: [
                _Heading(
                  prepared
                      ? CupertinoIcons.check_mark_circled
                      : CupertinoIcons.pencil,
                  _versionLabel(entry),
                  color: prepared ? AppTheme.green(context) : null,
                  subtitle:
                      '${_modeLabel(entry['mode'])} · ${_date(entry['created_at'])} UTC',
                ),
                if (entry['issue_count'] != 0) ...[
                  const SizedBox(height: 8),
                  _Caption('Замечаний — ${entry['issue_count']}'),
                ],
                if (session.export && !_offline ||
                    entry['id'] == report.latest) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      if (session.export && !_offline) ..._downloads(entry),
                      if (entry['id'] == report.latest)
                        TextButton.icon(
                          onPressed: () => _go(0),
                          icon: const Icon(CupertinoIcons.folder, size: 18),
                          label: const Text('К комплекту'),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ],
        );
      },
    );
  }
}
