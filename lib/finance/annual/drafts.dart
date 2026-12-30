part of 'screens.dart';

/// Не используем payload() для локального ввода. Промежуточный минус, пробелы,
/// незавершённые даты и пустые столбцы тоже должны пережить перезапуск.
extension _RawReport on _Report {
  _Json raw() => {
    'mode': mode,
    'capital': template['capital'],
    'cashflow': template['cashflow'],
    'fields': {...text},
    'amounts': {
      for (final e in amounts.entries) e.key: [...e.value],
    },
    'codes': {...codes},
    'refs': {...refs},
  };

  _Json draft() => {
    'schema': 1,
    'organization_id': organizationId,
    'year': year,
    'base_id': latest,
    'base': base,
    'local': raw(),
    // Переключённая форма может отсутствовать в снимке GET по умолчанию.
    'sections': sections,
    'fields': fields,
  };

  _Report restored(_Json data) {
    final local = data['local'] as _Json;
    final restored = _Report({
      ...template,
      'latest_id': data['base_id'],
      for (final k in ['mode', 'capital', 'cashflow']) k: local[k],
      'fields': data['fields'],
      'sections': data['sections'],
    });
    restored.base = data['base'] as _Json;
    restored.applyRaw(local);
    return restored;
  }

  void applyRaw(_Json local) {
    if (mode != local['mode'] ||
        template['capital'] != local['capital'] ||
        template['cashflow'] != local['cashflow']) {
      throw const FormatException();
    }
    void assign(Map<String, String> target, String key) {
      final values = local[key] as Map;
      if (target.length != values.length) throw const FormatException();
      for (final name in target.keys) {
        target[name] = values[name] as String;
      }
    }

    assign(text, 'fields');
    assign(codes, 'codes');
    assign(refs, 'refs');
    final numbers = local['amounts'] as Map;
    if (numbers.length != amounts.length) throw const FormatException();
    for (final key in amounts.keys) {
      final values = List<String>.from(numbers[key] as List);
      if (values.length != amounts[key]!.length) throw const FormatException();
      amounts[key] = values;
    }
    for (final field in fields) {
      final options = field['options'] as List;
      final value = text[field['key']]!;
      if (value.isNotEmpty && options.isNotEmpty && !options.contains(value)) {
        throw const FormatException();
      }
    }
    for (final s in sections) {
      for (final row in _rows(s['rows'])) {
        final selected = codes[row['key']]!;
        if (selected.isNotEmpty && !(row['codes'] as List).contains(selected)) {
          throw const FormatException();
        }
      }
    }
    dirty = true;
    suggested.clear();
    issues = null;
  }
}

/// Одна последовательность операций даже при быстром повторном открытии
/// экрана. Метка защищает черновик, изменённый в другом экземпляре формы.
class _DraftSlot {
  _DraftSlot(this.sync, _Report report)
    : org = report.organizationId,
      year = report.year,
      _bundle = false;
  _DraftSlot.bundle(this.sync, this.org, this.year) : _bundle = true;
  final bool _bundle;
  final FinanceSync sync;
  final int org;
  final int year;
  String get key =>
      _bundle ? 'ui/annual/bundle/$org/$year' : 'ui/annual/$org/$year';
  String? _stamp;
  int _revision = 0;
  static final _tails = Expando<Future<void>>();

  Future<T> _serial<T>(Future<T> Function() work) {
    final result = (_tails[sync] ?? Future<void>.value()).then((_) async {
      if (sync.denied) throw StateError('Доступ изменился.');
      return work();
    });
    // Ошибку получает вызывающий код. Следующая операция не зависит от её результата.
    _tails[sync] = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<_Json?> read() => _serial(() async {
    final value = await sync.readDraft(key);
    if (value != null &&
        (value['schema'] != 1 ||
            value['organization_id'] != org ||
            value['year'] != year ||
            value['stamp'] is! String ||
            value['base'] is! _Json ||
            value['local'] is! _Json ||
            !value.containsKey('base_id') ||
            (value['base_id'] != null && value['base_id'] is! int))) {
      throw const FormatException();
    }
    _stamp = value?['stamp'] as String?;
    return value;
  });

  Future<void> _ensureCurrent() async {
    final saved = await sync.readDraft(key);
    if (sync.denied ||
        (saved != null && _stamp == null) ||
        saved?['stamp'] != _stamp) {
      throw StateError('Локальный черновик изменился.');
    }
  }

  Future<void> write(_Report report) => writeSnapshot(report.draft());

  Future<void> writeSnapshot(_Json snapshot) {
    final revision = ++_revision;
    return _serial(() async {
      if (revision != _revision) return;
      await _ensureCurrent();
      if (revision != _revision) return;
      final stamp = const Uuid().v4();
      await sync.saveDraft(key, {...snapshot, 'stamp': stamp});
      _stamp = stamp;
    });
  }

  Future<void> remove() => _serial(() async {
    if (_stamp == null) return;
    await _ensureCurrent();
    await sync.deleteDraft(key);
    _stamp = null;
  });
}
