part of 'screens.dart';

String _display(List<String> cells) =>
    cells.map((value) => value.isEmpty ? '—' : value).join('   /   ');

String _unit(String key) =>
    const {'2900', '2910'}.contains(key) ? 'коп. на акцию' : 'тыс. руб.';

String _measure(_Json section) =>
    section['key'] == 'results' &&
        _rows(section['rows']).any((row) => row['key'] == '2900')
    ? 'Тысячи рублей. Строки 2900 и 2910 вводите в копейках на акцию.'
    : 'Тысячи рублей.';

const _fieldHints = <String, String>{
  'name': 'Полное наименование из ЕГРЮЛ.',
  'okpo': 'Код организации из уведомления Росстата.',
  'okopf': 'Код организационно-правовой формы по Росстату.',
  'okfs': 'Код формы собственности по Росстату.',
  'first_start':
      'Укажите начало первого отчётного периода, если он приходится на этот отчёт. В остальных случаях оставьте пустым.',
  'prior_start': 'Заполните, если предыдущий период был первым для УК.',
  'audit': 'Уточните у бухгалтера, обязателен ли аудит для УК за этот год.',
  'auditor':
      'При обязательном аудите возьмите сведения из аудиторского заключения.',
  'authority': 'Укажите орган, утверждающий отчётность по уставу.',
  'signed_on': 'Укажите дату подписания отчётности.',
  'eligible': 'Подтвердите право на упрощённую форму за выбранный год.',
  'compliance': 'Сверьте с бухгалтером соблюдение требований к отчётности.',
  'activity': 'Кратко опишите основные направления работы УК за год.',
  'policy': 'Укажите существенные способы учёта и изменения за год.',
  'assets': 'Поясните существенные изменения стоимости и состава активов.',
  'equity': 'Раскройте причины изменений капитала за период.',
  'expenses': 'Приведите состав и причины существенных расходов.',
  'other': 'Добавьте существенные сведения, не раскрытые в других разделах.',
};

class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.field,
    required this.anchor,
    required this.report,
    required this.editable,
    required this.onChanged,
  });
  final _Json field;
  final GlobalKey? anchor;
  final _Report report;
  final bool editable;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final key = field['key'] as String;
    final options = (field['options'] as List).cast<String>();
    final limit = field['limit'] as int;
    final long = limit > 500;
    final date = const {
      'first_start',
      'prior_start',
      'signed_on',
    }.contains(key);
    final digits = const {
      'inn',
      'kpp',
      'ogrn',
      'okpo',
      'okopf',
      'okfs',
      'auditor_inn',
      'auditor_ogrn',
    }.contains(key);
    final hint = _fieldHints[key];
    void change(String? value) {
      report.text[key] = value ?? '';
      onChanged();
    }

    return Container(
      key: anchor,
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${field['label']}${field['required'] == true ? ' *' : ''}',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: anchor != null ? AppTheme.accent(context) : null,
            ),
          ),
          if (hint != null) ...[const SizedBox(height: 4), _Caption(hint)],
          const SizedBox(height: 6),
          if (options.isNotEmpty)
            _Select(
              key: ValueKey((key, report.text[key])),
              value: report.text[key]!,
              options: options,
              onChanged: editable ? change : null,
            )
          else
            TextFormField(
              key: ValueKey(key),
              initialValue: report.text[key],
              readOnly: !editable,
              onChanged: change,
              maxLength: limit,
              keyboardType: long
                  ? TextInputType.multiline
                  : digits
                  ? TextInputType.number
                  : date
                  ? TextInputType.datetime
                  : TextInputType.text,
              minLines: long ? 4 : 1,
              maxLines: long ? null : 1,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: long
                  ? TextInputAction.newline
                  : TextInputAction.next,
              decoration: _input(
                context,
                hint: date ? 'ГГГГ-ММ-ДД' : null,
                counter: long,
              ),
            ),
        ],
      ),
    );
  }
}

class _Select extends StatelessWidget {
  const _Select({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });
  final String value;
  final List<String> options;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: _input(context),
      onChanged: onChanged,
      items: [
        for (final option in {'', ...options})
          DropdownMenuItem(
            value: option,
            child: Text(
              option.isEmpty ? 'Не указано' : option,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
  }
}

class _Sheet extends StatefulWidget {
  const _Sheet({
    required this.section,
    required this.report,
    required this.editable,
    required this.onChanged,
    required this.onImport,
    required this.initialRow,
    required this.onCheck,
  });
  final _Json section;
  final _Report report;
  final bool editable;
  final VoidCallback onChanged;
  final VoidCallback onImport;
  final VoidCallback onCheck;
  final String? initialRow;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  late final _search = TextEditingController(text: widget.initialRow);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final section = widget.section;
    final query = _search.text.trim().toLowerCase();
    final rows = _rows(section['rows'])
        .where(
          (row) =>
              (row['key'] as String).contains(query) ||
              (row['codes'] as List).cast<String>().any(
                (code) => code.contains(query),
              ) ||
              (row['label'] as String).toLowerCase().contains(query),
        )
        .toList();
    final columns = (section['columns'] as List).cast<String>();
    final style = Theme.of(context).textTheme;
    return ListView.builder(
      padding: _insets(context),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: rows.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return _Panel(
            children: [
              _Heading(
                _formIcon(section['key']),
                '${section['number']} · ${section['title']}',
                subtitle:
                    '${_measure(section)} Расходы укажите со знаком минус.',
              ),
              const SizedBox(height: 10),
              const _Caption(
                'Нет показателя — оставьте пустым. Нулевое значение укажите цифрой 0.',
              ),
              const SizedBox(height: 6),
              const _Caption('№ пояснения — ссылка на заполненный раздел 1–7.'),
              if (widget.report.mode == 'simple' &&
                  _rows(
                    section['rows'],
                  ).any((row) => (row['codes'] as List).length > 1)) ...[
                const SizedBox(height: 8),
                const _Caption(
                  'Выберите код показателя с наибольшим удельным весом в укрупнённой строке.',
                ),
              ],
              if (widget.editable ||
                  widget.report.issues != null ||
                  widget.report.previousIssues.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (widget.editable)
                      FilledButton.tonalIcon(
                        onPressed: widget.onImport,
                        icon: const Icon(
                          CupertinoIcons.doc_on_clipboard,
                          size: 19,
                        ),
                        label: const Text('Вставить таблицу'),
                      ),
                    if (widget.report.issues != null ||
                        widget.report.previousIssues.isNotEmpty)
                      TextButton.icon(
                        onPressed: widget.onCheck,
                        icon: const Icon(
                          CupertinoIcons.checkmark_shield,
                          size: 19,
                        ),
                        label: const Text('К результатам проверки'),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: _input(context, hint: 'Код или название').copyWith(
                  prefixIcon: const Icon(CupertinoIcons.search, size: 20),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () => setState(_search.clear),
                          tooltip: 'Показать все строки',
                          icon: const Icon(
                            CupertinoIcons.xmark_circle_fill,
                            size: 19,
                          ),
                        ),
                ),
              ),
              if (query.isNotEmpty) ...[
                const SizedBox(height: 10),
                _Caption(
                  rows.isEmpty
                      ? 'Строки не найдены. Проверьте код или сбросьте поиск.'
                      : 'Найдено строк — ${rows.length}',
                ),
              ],
            ],
          );
        }
        final row = rows[i - 1];
        final key = row['key'] as String;
        final values = widget.report.amounts[key]!;
        final codes = (row['codes'] as List).cast<String>();
        final total = row['total'] == true;
        return Column(
          key: ValueKey((widget.report, key)),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (i == 1 || row['group'] != rows[i - 2]['group'])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(row['group'], style: style.titleMedium),
              ),
            _Panel(
              tinted: total,
              children: [
                Text(
                  '${codes.length > 1 ? 'Ключ ' : ''}$key · ${row['label']}',
                  style: total ? style.titleMedium : style.bodyLarge,
                ),
                Text(
                  '${_unit(key)}${row['negative'] == true ? ' · не больше нуля' : ''}',
                  style: style.bodySmall,
                ),
                const SizedBox(height: 12),
                if (codes.length > 1) ...[
                  const Text('Преобладающий код'),
                  _Select(
                    key: ValueKey('code-$key'),
                    value: widget.report.codes[key]!,
                    options: codes,
                    onChanged: !widget.editable
                        ? null
                        : (code) {
                            widget.report.codes[key] = code ?? '';
                            widget.onChanged();
                          },
                  ),
                  const SizedBox(height: 12),
                ],
                LayoutBuilder(
                  builder: (context, box) {
                    final min = MediaQuery.textScalerOf(context).scale(168);
                    final count = (box.maxWidth / min).floor().clamp(
                      1,
                      columns.length + 1,
                    );
                    final width = (box.maxWidth - 10 * (count - 1)) / count;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 12,
                      children: [
                        for (final (j, label) in columns.indexed)
                          SizedBox(
                            width: width,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(label, style: style.bodySmall),
                                const SizedBox(height: 6),
                                TextFormField(
                                  key: ValueKey('amount-$key-$j'),
                                  initialValue: values[j],
                                  readOnly: !widget.editable,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        signed: true,
                                      ),
                                  textInputAction: TextInputAction.next,
                                  textAlign: TextAlign.end,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  autovalidateMode:
                                      AutovalidateMode.onUserInteraction,
                                  validator: (value) =>
                                      value != null &&
                                          value.trim().isNotEmpty &&
                                          _parseAmount(value) == null
                                      ? 'Целое до 12 цифр'
                                      : null,
                                  onChanged: (value) {
                                    values[j] = value;
                                    widget.onChanged();
                                  },
                                  decoration: _input(context, hint: '—'),
                                ),
                              ],
                            ),
                          ),
                        SizedBox(
                          width: width,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('№ пояснения', style: style.bodySmall),
                              const SizedBox(height: 6),
                              TextFormField(
                                key: ValueKey('ref-$key'),
                                initialValue: widget.report.refs[key],
                                readOnly: !widget.editable,
                                maxLength: 24,
                                textInputAction: TextInputAction.next,
                                onChanged: (value) {
                                  widget.report.refs[key] = value;
                                  widget.onChanged();
                                },
                                decoration: _input(
                                  context,
                                  hint: 'Например, 2, 4.1',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _Paste extends StatefulWidget {
  const _Paste({
    required this.api,
    required this.section,
    required this.report,
  });
  final FinanceApi api;
  final _Json section;
  final _Report report;
  @override
  State<_Paste> createState() => _PasteState();
}

class _PasteState extends State<_Paste> {
  String _source = '';
  String? _error;
  Map<String, List<String>>? _preview;

  void _parse() {
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final rows = _parseSheet(_source, widget.section, widget.report);
      setState(() => _preview = rows);
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final section = widget.section;
    final columns = (section['columns'] as List).cast<String>();
    final preview = _preview;
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Вставить таблицу'),
        ),
        actions: [
          if (MediaQuery.viewInsetsOf(context).bottom > 0)
            IconButton(
              tooltip: 'Скрыть клавиатуру',
              onPressed: () => FocusManager.instance.primaryFocus?.unfocus(),
              icon: const Icon(Icons.keyboard_hide_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: ListView(
              padding: _insets(context),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                FinanceSyncBar(api: widget.api),
                _Panel(
                  children: [
                    _Heading(
                      _formIcon(section['key']),
                      '${section['number']} · ${section['title']}',
                      subtitle:
                          'Скопируйте строки из Excel или CSV без шапки. ${_measure(section)}',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Ключ строки   /   ${columns.join('   /   ')}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    const _Caption(
                      'Только целые числа. Разделитель — табуляция, точка с запятой или запятая.',
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('csv'),
                      autocorrect: false,
                      enableSuggestions: false,
                      minLines: 4,
                      maxLines: 10,
                      decoration: _input(
                        context,
                        hint: '${_rows(section['rows']).first['key']};100;90',
                      ).copyWith(errorText: _error, errorMaxLines: 8),
                      onChanged: (value) => setState(() {
                        _source = value;
                        _preview = null;
                        _error = null;
                      }),
                    ),
                    const SizedBox(height: 12),
                    const _Caption(
                      'Пустая ячейка очистит значение. Пропущенные справа столбцы сохранятся. Коды и ссылки на пояснения внесите в форме.',
                    ),
                    if (preview == null) ...[
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _parse,
                        icon: const Icon(CupertinoIcons.eye, size: 19),
                        label: const Text('Показать изменения'),
                      ),
                    ],
                  ],
                ),
                if (preview != null) ...[
                  _Panel(
                    tinted: true,
                    children: [
                      _Heading(
                        CupertinoIcons.arrow_right_arrow_left,
                        'Сверьте значения',
                        subtitle:
                            'Строк — ${preview.length}. Для исправления измените текст выше. Прочерк означает пустую ячейку.',
                      ),
                      for (final row in preview.entries) ...[
                        const Divider(height: 24),
                        Text(
                          '${row.key} · ${_rows(section['rows']).firstWhere((r) => r['key'] == row.key)['label']}',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        _Caption(
                          'Было   ${_display(widget.report.amounts[row.key]!)}',
                        ),
                        Text('Станет   ${_display(row.value)}'),
                      ],
                    ],
                  ),
                  FilledButton.icon(
                    onPressed: () => Navigator.pop(context, preview),
                    icon: const Icon(CupertinoIcons.check_mark, size: 19),
                    label: const Text('Применить изменения'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
