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

class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.field,
    required this.report,
    required this.editable,
    required this.onChanged,
  });
  final _Json field;
  final _Report report;
  final bool editable;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final key = field['key'] as String;
    final options = (field['options'] as List).cast<String>();
    final limit = field['limit'] as int;
    final long = limit > 500;
    void change(String? value) {
      report.text[key] = value ?? '';
      onChanged();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${field['label']}${field['required'] == true ? ' *' : ''}'),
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
              minLines: long ? 4 : 1,
              maxLines: long ? null : 1,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: long
                  ? TextInputAction.newline
                  : TextInputAction.next,
              decoration: InputDecoration(
                isDense: true,
                counterText: long ? null : '',
                border: const OutlineInputBorder(),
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
      decoration: const InputDecoration(
        isDense: true,
        border: OutlineInputBorder(),
      ),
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
  });
  final _Json section;
  final _Report report;
  final bool editable;
  final VoidCallback onChanged;
  final VoidCallback onImport;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final section = widget.section;
    final rows = _rows(section['rows'])
        .where(
          (row) =>
              (row['key'] as String).contains(_query) ||
              (row['label'] as String).toLowerCase().contains(_query),
        )
        .toList();
    final columns = (section['columns'] as List).cast<String>();
    final style = Theme.of(context).textTheme;
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: rows.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${section['number']} · ${section['title']}',
                style: style.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                '${_measure(section)} Расходы укажите со знаком минус. Оставьте ячейку пустой, если показателя нет. Для нулевого значения введите 0.',
              ),
              const Text(
                '№ пояснения — ссылка на заполненные разделы 1–7, например «2, 4.1».',
              ),
              if (widget.report.mode == 'simple' &&
                  _rows(
                    section['rows'],
                  ).any((row) => (row['codes'] as List).length > 1))
                const Text(
                  'Для укрупнённой строки выберите код показателя с наибольшим удельным весом.',
                ),
              if (widget.editable)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: widget.onImport,
                    icon: const Icon(Icons.content_paste),
                    label: const Text('Вставить таблицу'),
                  ),
                ),
              const SizedBox(height: 8),
              TextField(
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Код или название',
                  isDense: true,
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              if (rows.isEmpty) const Text('Строки не найдены.'),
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
            Card(
              color: total
                  ? Theme.of(context).colorScheme.surfaceContainerHighest
                  : null,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                                      decoration: const InputDecoration(
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                        hintText: '—',
                                        errorMaxLines: 3,
                                      ),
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
                                    decoration: const InputDecoration(
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                      counterText: '',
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
              ),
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
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FinanceSyncBar(api: widget.api),
                Text(
                  '${section['number']} · ${section['title']}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  '${_measure(section)} Вставьте диапазон из Excel или CSV без шапки. Разделитель — табуляция, точка с запятой или запятая. Только целые числа.',
                ),
                const SizedBox(height: 8),
                Text('Ключ строки   /   ${columns.join('   /   ')}'),
                const SizedBox(height: 8),
                const _Notice(
                  'Пустая ячейка очистит значение. Столбцы справа, которых нет во вставке, не изменятся. Коды и ссылки на пояснения заполняются отдельно.',
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('csv'),
                  autocorrect: false,
                  enableSuggestions: false,
                  minLines: 4,
                  maxLines: 10,

                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    hintText: '${_rows(section['rows']).first['key']};100;90',
                    errorText: _error,
                    errorMaxLines: 4,
                  ),
                  onChanged: (value) => setState(() {
                    _source = value;
                    _preview = null;
                    _error = null;
                  }),
                ),
                if (preview == null)
                  FilledButton(
                    onPressed: _parse,
                    child: const Text('Показать изменения'),
                  )
                else ...[
                  Text(
                    'Проверьте значения перед заменой. Строк — ${preview.length}.',
                  ),
                  for (final row in preview.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text('${row.key}   ${_display(row.value)}'),
                    ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, preview),
                    child: const Text('Применить изменения'),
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
