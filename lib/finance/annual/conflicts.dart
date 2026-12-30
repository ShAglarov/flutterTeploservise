part of 'screens.dart';

/// Колонка нужна только для сумм. Код и ссылка принадлежат всей строке.
typedef AnnualCell = ({String block, String key, int? column});
typedef _Change = ({
  AnnualCell cell,
  String before,
  String mine,
  String theirs,
});

bool _conflict(_Change edit) =>
    edit.mine != edit.before &&
    edit.theirs != edit.before &&
    edit.mine != edit.theirs;

const _blocks = ['fields', 'codes', 'refs', 'amounts'];

List<_Change>? _differences(_Json base, _Json local, _Json remote) {
  for (final flag in ['mode', 'capital', 'cashflow']) {
    if (base[flag] != local[flag] || base[flag] != remote[flag]) return null;
  }

  final edits = <_Change>[];
  for (final block in _blocks) {
    final original = base[block] as Map;
    final mine = local[block] as Map;
    final theirs = remote[block] as Map;
    if (mine.length != original.length || theirs.length != original.length) {
      return null;
    }
    for (final key in original.keys.cast<String>()) {
      if (!mine.containsKey(key) || !theirs.containsKey(key)) return null;
      void consider(int? index, String before, String left, String right) {
        if (before == left && before == right) return;
        edits.add((
          cell: (block: block, key: key, column: index),
          before: before,
          mine: left,
          theirs: right,
        ));
      }

      if (block == 'amounts') {
        final row = original[key] as List;
        final left = mine[key] as List;
        final right = theirs[key] as List;
        if (left.length != row.length || right.length != row.length) {
          return null;
        }
        for (var i = 0; i < row.length; i++) {
          consider(i, row[i], left[i], right[i]);
        }
      } else {
        consider(null, original[key], mine[key], theirs[key]);
      }
    }
  }
  return edits;
}

/// Сверяет три полных снимка одного года и УК. При разном составе форм
/// или незавершённом выборе не возвращает частично объединённый документ.
/// Для каждой спорной ячейки true выбирает местное значение, false — сервер.
Map<String, dynamic>? mergeAnnualReports({
  required Map<String, dynamic> base,
  required Map<String, dynamic> local,
  required Map<String, dynamic> remote,
  Map<AnnualCell, bool> chooseLocal = const {},
}) {
  final edits = _differences(base, local, remote);
  if (edits == null) return null;
  final result = <String, dynamic>{
    ...remote,
    for (final block in ['fields', 'codes', 'refs'])
      block: Map<String, String>.from(remote[block] as Map),
    'amounts': <String, List<String>>{
      for (final entry in (remote['amounts'] as Map).entries)
        entry.key: List<String>.from(entry.value as List),
    },
  };
  for (final edit in edits) {
    final cell = edit.cell;
    if (_conflict(edit)) {
      final useMine = chooseLocal[cell];
      if (useMine == null) return null;
      if (!useMine) continue;
    }
    if (edit.mine == edit.before) continue;
    if (cell.column == null) {
      result[cell.block][cell.key] = edit.mine;
    } else {
      result[cell.block][cell.key][cell.column] = edit.mine;
    }
  }
  return result;
}

class _ConflictDialog extends StatefulWidget {
  const _ConflictDialog({
    required this.base,
    required this.local,
    required this.remote,
    required this.report,
  });

  final _Json base;
  final _Json local;
  final _Json remote;
  final _Report report;

  @override
  State<_ConflictDialog> createState() => _ConflictDialogState();
}

class _ConflictDialogState extends State<_ConflictDialog> {
  late final _edits = _differences(widget.base, widget.local, widget.remote);
  late final _conflicts = _edits!.where(_conflict).toList();
  late final _automatic = _edits!.where((e) => !_conflict(e)).toList();
  final _choices = <AnnualCell, bool>{};

  String _label(AnnualCell cell) {
    final key = cell.key;
    if (cell.block == 'fields') {
      for (final field in widget.report.fields) {
        if (field['key'] == key) return field['label'];
      }
    }
    for (final section in widget.report.sections) {
      for (final row in _rows(section['rows'])) {
        if (row['key'] != key) continue;
        final column = switch (cell.block) {
          'refs' => '№ пояснения',
          'codes' => 'Преобладающий код',
          _ => '${section['columns'][cell.column]} · ${_unit(key)}',
        };
        return '$key · ${row['label']}\n$column';
      }
    }
    return key;
  }

  String _form(_Json data) => [
    _modeLabel(data['mode']),
    if (data['capital'] == true) 'капитал',
    if (data['cashflow'] == true) 'ДДС',
  ].join(' · ');

  Widget _value(String text) => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: 140),
    child: SingleChildScrollView(
      primary: false,
      child: text.isEmpty
          ? const Text('Пусто', style: TextStyle(fontStyle: FontStyle.italic))
          : Text(text),
    ),
  );

  Widget _preview(_Change edit) {
    final cell = edit.cell;
    final style = Theme.of(context).textTheme;
    final same = edit.mine == edit.theirs;
    final mine = edit.mine != edit.before;
    return _Panel(
      tinted: _conflict(edit),
      children: [
        Text(_label(cell), style: style.titleSmall),
        const SizedBox(height: 8),
        Text('Было', style: style.labelMedium),
        _value(edit.before),
        const Divider(),
        if (_conflict(edit))
          RadioGroup<bool>(
            groupValue: _choices[cell],
            onChanged: (choice) {
              if (choice != null) setState(() => _choices[cell] = choice);
            },
            child: Column(
              children: [
                for (final local in [true, false]) ...[
                  if (!local) const SizedBox(height: 10),
                  Material(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(
                      AppTheme.fieldCornerRadius,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: RadioListTile<bool>(
                      contentPadding: const EdgeInsets.only(right: 10),
                      value: local,
                      selected: _choices[cell] == local,
                      title: Text(local ? 'Моя правка' : 'На сервере'),
                      subtitle: _value(local ? edit.mine : edit.theirs),
                    ),
                  ),
                ],
              ],
            ),
          )
        else ...[
          Text(
            same
                ? 'Одинаковая правка'
                : mine
                ? 'Моя правка'
                : 'На сервере',
            style: style.labelMedium,
          ),
          _value(mine ? edit.mine : edit.theirs),
        ],
      ],
    );
  }

  void _apply() {
    final result = mergeAnnualReports(
      base: widget.base,
      local: widget.local,
      remote: widget.remote,
      chooseLocal: _choices,
    );
    if (result != null) Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final cancel = TextButton(
      onPressed: () => Navigator.pop(context),
      child: const Text('Отмена'),
    );
    if (_edits == null) {
      return AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(16),
        icon: const Icon(CupertinoIcons.arrow_right_arrow_left),
        actionsOverflowButtonSpacing: 10,
        title: const Text('Состав форм изменился'),
        content: Text(
          'Исходная форма — ${_form(widget.base)}.\n'
          'Моя форма — ${_form(widget.local)}.\n'
          'На сервере — ${_form(widget.remote)}.\n\n'
          'Объединить такие версии нельзя. Если открыть серверную версию, '
          'локальный черновик останется на устройстве.',
        ),
        actions: [
          cancel,
          FilledButton(
            onPressed: () => Navigator.pop(context, widget.remote),
            child: const Text('Открыть серверную версию'),
          ),
        ],
      );
    }

    final left = _conflicts.length - _choices.length;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 740),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.all(12),
                itemCount: _edits.length + 1,
                itemBuilder: (_, i) {
                  if (i == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Heading(
                          CupertinoIcons.arrow_right_arrow_left,
                          'Сверка правок за ${widget.report.year} год',
                          subtitle:
                              'Автоматически объединим изменения без конфликта — ${_automatic.length}.',
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _conflicts.isEmpty
                              ? 'После объединения проверьте и сохраните комплект.'
                              : 'Выберите значение для каждой спорной ячейки. Затем проверьте и сохраните комплект.',
                        ),
                        const SizedBox(height: 12),
                      ],
                    );
                  }
                  final index = i - 1;
                  if (index < _conflicts.length) {
                    return _preview(_conflicts[index]);
                  }
                  final automatic = _automatic[index - _conflicts.length];
                  if (index != _conflicts.length || index == 0) {
                    return _preview(automatic);
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Изменения без конфликта'),
                      _preview(automatic),
                    ],
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (left > 0) Text('Осталось выбрать — $left'),
                  cancel,
                  FilledButton.icon(
                    onPressed: left == 0 ? _apply : null,
                    icon: const Icon(CupertinoIcons.check_mark, size: 19),
                    label: const Text('Объединить'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
