part of 'screens.dart';

_Row _copy(_Row value) => jsonDecode(jsonEncode(value)) as _Row;

// Неизменившаяся форма может прийти с другим порядком ключей. У отчёта
// без сохранённых версий также могут обновиться исходные реквизиты.
String _fingerprint(_Row form) {
  Object? sorted(Object? value) {
    if (value is List) return value.map(sorted).toList();
    if (value is _Row) {
      return {for (final k in value.keys.toList()..sort()) k: sorted(value[k])};
    }
    return value;
  }

  return sha256.convert(utf8.encode(jsonEncode(sorted(form)))).toString();
}

// Очередь принадлежит только сеансу. Медленная предыдущая запись не должна
// воскресить черновик после удаления или завершённого PUT.
class _DraftStore {
  _DraftStore(this.sync);
  final FinanceSync sync;
  static final _stores = Expando<_DraftStore>();

  static _DraftStore? forApi(FinanceApi api) {
    final sync = financeSyncFor(api);
    return sync == null ? null : _stores[sync] ??= _DraftStore(sync);
  }

  Future<void> _tail = Future.value();

  Future<T> _run<T>(Future<T> Function() task) {
    final op = _tail.then((_) {
      if (sync.denied) throw StateError('Доступ изменился.');
      return task();
    });
    // Результат и ошибка возвращаются вызвавшему экрану. Очередь живёт
    // дальше в том числе для ручного повтора после ошибки хранилища.
    _tail = op.then<void>((_) {}, onError: (Object _) {});
    return op;
  }

  Future<_Row?> read(String key) => _run(() => sync.readDraft(key));
  Future<void> save(String key, _Row data) =>
      _run(() => sync.saveDraft(key, data));
  Future<void> remove(String key) => _run(() => sync.deleteDraft(key));
}

bool _validForm(Object? value) {
  if (value is! _Row) return false;
  bool fields(Object? row) =>
      row is _Row && row.values.every((v) => v == null || v is String);
  for (final k in ['owners', 'tenants']) {
    if (!fields(value[k])) return false;
  }
  for (final k in ['maintenance', 'repairs']) {
    final rows = value[k];
    if (rows is! List || rows.length > 300 || !rows.every(fields)) return false;
  }
  return value.entries.every(
    (e) =>
        const ['owners', 'tenants', 'maintenance', 'repairs'].contains(e.key) ||
        (e.key.startsWith('no_')
            ? e.value is bool
            : e.value == null || e.value is String),
  );
}

String _draftText(_Row form) {
  final lines = <String>[];
  void describe(_Row values, String prefix) {
    for (final entry in values.entries) {
      final label = _labels[entry.key] ?? entry.key;
      final v = entry.value;
      if (v is _Row) {
        describe(
          v,
          entry.key == 'owners' ? 'Собственники · ' : 'Наниматели · ',
        );
      } else if (v is List) {
        for (var i = 0; i < v.length; ++i) {
          describe(
            v[i],
            '${entry.key == 'repairs' ? 'Ремонт' : 'Содержание'} № ${i + 1} · ',
          );
        }
      } else if (v == true) {
        lines.add(
          entry.key == 'no_repairs'
              ? 'Ремонт отсутствует'
              : 'Работы по содержанию отсутствуют',
        );
      } else if (v is String && v.isNotEmpty) {
        lines.add('$prefix$label — $v');
      }
    }
  }

  describe(form, '');
  return lines.isEmpty ? 'Заполненных полей нет.' : lines.join('\n');
}
