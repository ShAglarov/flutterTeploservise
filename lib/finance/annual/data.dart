part of 'screens.dart';

List<_Json> _rows(dynamic list) => (list as List).cast<_Json>();

String _modeLabel(String mode) => mode == 'simple' ? 'Упрощённая' : 'Полная';

String _versionLabel(_Json entry) =>
    '${entry['status'] == 'prepared' ? 'Подготовлено' : 'Черновик'} · версия ${entry['version']}';

String _date(String iso) => iso.split('T').first.split('-').reversed.join('.');

const _amountLimit = 999999999999;

bool _inRange(int n) => n >= -_amountLimit && n <= _amountLimit;

/// Целые тысячи рублей по ОКЕИ 384, для 2900 и 2910 — копейки. Не округляем дроби и не принимаем
/// экспоненты или формулы из электронных таблиц.
int? _parseAmount(String value) {
  var text = value.trim().replaceAll('−', '-');
  if (text.startsWith('(') && text.endsWith(')')) {
    text = '-${text.substring(1, text.length - 1).trim()}';
  }
  if (!RegExp(
    r'^-?(?:[0-9]+|[0-9]{1,3}(?:[ \u00A0\u202F][0-9]{3})+)$',
  ).hasMatch(text)) {
    return null;
  }
  final number = int.tryParse(text.replaceAll(RegExp(r'[ \u00A0\u202F]'), ''));
  return number != null && _inRange(number) ? number : null;
}

class _Report {
  _Report(this.template, {_Json? saved}) {
    final source = saved?['report'] as _Json?;
    if (source != null &&
        (source['organization_id'] != organizationId ||
            source['year'] != year ||
            source['mode'] != mode ||
            source['capital'] != template['capital'] ||
            source['cashflow'] != template['cashflow'])) {
      throw const FormatException();
    }
    final values =
        (source == null ? template['defaults'] : source['fields']) as Map;
    for (final field in fields) {
      final key = field['key'] as String;
      text[key] = values[key] as String? ?? '';
    }
    for (final section in sections) {
      final count = (section['columns'] as List).length;
      for (final row in _rows(section['rows'])) {
        final key = row['key'] as String;
        final rowAmounts = source?['amounts'][key] as List?;
        amounts[key] = List.generate(
          count,
          (i) => rowAmounts?[i]?.toString() ?? '',
        );
        codes[key] = source?['codes'][key] as String? ?? '';
        refs[key] = source?['refs'][key] as String? ?? '';
      }
    }
    base = raw();
    issues = (saved?['issues'] as List?)?.cast<String>();
  }

  final _Json template;
  late _Json base;
  final text = <String, String>{};
  final amounts = <String, List<String>>{};
  final codes = <String, String>{};
  final refs = <String, String>{};
  List<String>? issues;
  // Навигация к остальным замечаниям после первой правки, только в памяти.
  List<String> previousIssues = const [];
  Map<String, List<String>> suggested = {};
  bool dirty = false;

  int get organizationId => template['organization_id'];
  int get year => template['year'];
  String get mode => template['mode'];
  String get period {
    final start = text['first_start']?.trim() ?? '';
    if (start.isEmpty) return '1 января — 31 декабря $year';
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(start)) {
      return 'Отчёт за $year год';
    }
    return '${_date(start)} — 31 декабря $year';
  }

  int? get latest => template['latest_id'];
  List<_Json> get history => _rows(template['history']);
  List<_Json> get fields => _rows(template['fields']);
  List<_Json> get sections => _rows(template['sections']);

  // Черновик мог быть сохранён позже последнего подготовленного комплекта.
  // При смене режима в подготовленной версии не берём более старую форму.
  _Json? previousPrepared(List<_Json> versions) {
    if (year <= 2025 || (text['first_start']?.trim().isNotEmpty ?? false)) {
      return null;
    }
    _Json? latestPrepared;
    for (final item in versions) {
      if (item['year'] != year - 1 || item['status'] != 'prepared') continue;
      if (latestPrepared == null ||
          item['version'] > latestPrepared['version']) {
        latestPrepared = item;
      }
    }
    return latestPrepared?['mode'] == mode ? latestPrepared : null;
  }

  ({Map<String, List<String>> rows, int inserted, int skipped}) comparisons(
    _Json entry,
    _Json snapshot,
  ) {
    final source = snapshot['report'] as _Json;
    if (snapshot['id'] != entry['id'] ||
        snapshot['version'] != entry['version'] ||
        source['organization_id'] != organizationId ||
        source['mode'] != mode ||
        source['year'] != year - 1 ||
        source['status'] != 'prepared' ||
        previousPrepared(history)?['id'] != entry['id']) {
      throw const FormatException();
    }

    final oneYear =
        (text['prior_start']?.trim().isNotEmpty ?? false) ||
        (source['fields']['first_start'] as String?)?.isNotEmpty == true;
    final rows = <String, List<String>>{};
    var inserted = 0;
    var skipped = 0;
    for (final section in sections) {
      final form = section['key'];
      if (!const {'balance', 'results', 'cashflow'}.contains(form)) continue;
      if (form == 'cashflow' &&
          (source['cashflow'] != true || template['cashflow'] != true)) {
        continue;
      }
      for (final row in _rows(section['rows'])) {
        final key = row['key'] as String;
        final previous = source['amounts'][key] as List?;
        if (previous == null) continue;
        final values = [...amounts[key]!];
        if (previous.length != values.length) throw const FormatException();
        for (var i = 1; i < values.length && (!oneYear || i == 1); i++) {
          final value = previous[i - 1];
          if (value == null) continue;
          if (value is! int || !_inRange(value)) throw const FormatException();
          if (values[i].trim().isNotEmpty) {
            skipped++;
            continue;
          }
          values[i] = value.toString();
          rows[key] = values;
          inserted++;
        }
      }
    }
    return (rows: rows, inserted: inserted, skipped: skipped);
  }

  void changed([String? key]) {
    if (key != 'complete' && text.containsKey('complete')) {
      text['complete'] = '';
    }
    dirty = true;
    if (issues != null) previousIssues = issues!;
    issues = null;
    suggested.clear();
  }

  // Данные общих полей остаются при смене формы. Даже при совпадении
  // кодов состав укрупнённых и детальных строк может различаться.
  void takeShared(_Report previous) {
    for (final key in text.keys) {
      if (previous.text.containsKey(key)) text[key] = previous.text[key]!;
    }
    if (previous.mode != mode) {
      for (final key in ['eligible', 'compliance']) {
        if (text.containsKey(key)) text[key] = '';
      }
    }
    for (final section in sections) {
      if (previous.mode != mode &&
          const {'balance', 'results'}.contains(section['key'])) {
        continue;
      }
      for (final row in _rows(section['rows'])) {
        final key = row['key'] as String;
        if (!previous.amounts.containsKey(key)) continue;
        amounts[key] = previous.amounts[key]!;
        codes[key] = previous.codes[key]!;
        refs[key] = previous.refs[key]!;
      }
    }
    changed();
  }

  _Json payload(String status) {
    final numbers = <String, List<int?>>{};
    for (final row in amounts.entries) {
      numbers[row.key] = [
        for (final amount in row.value)
          if (amount.trim().isEmpty)
            null
          else
            _parseAmount(amount) ??
                (throw FormatException(
                  'Строка ${row.key}. Введите целое число до 12 цифр.',
                )),
      ];
    }
    Map<String, String> filled(Map<String, String> data) => {
      for (final item in data.entries)
        if (item.value.trim().isNotEmpty) item.key: item.value.trim(),
    };
    return {
      'organization_id': organizationId,
      'year': year,
      'mode': mode,
      'capital': template['capital'],
      'cashflow': template['cashflow'],
      'base_id': latest,
      'status': status,
      'fields': filled(text),
      'amounts': {
        for (final row in numbers.entries)
          if (row.value.any((value) => value != null)) row.key: row.value,
      },
      'codes': filled(codes),
      'refs': filled(refs),
    };
  }

  void check(_Json result) {
    previousIssues = const [];
    issues = (result['issues'] as List).cast<String>();
    suggested.clear();
    for (final row in (result['suggested'] as Map? ?? {}).entries) {
      final current = amounts[row.key];
      final totals = (row.value as List).cast<int?>();
      if (current == null || current.length != totals.length) continue;
      final proposal = [...current];
      for (var i = 0; i < totals.length; i++) {
        final total = totals[i];
        if (current[i].trim().isEmpty && total != null && _inRange(total)) {
          proposal[i] = total.toString();
          suggested[row.key] = proposal;
        }
      }
    }
  }
}

/// Вставка в одну форму. Пустая ячейка очищает показатель, отсутствующие
/// справа столбцы остаются нетронутыми. Ошибка в любой строке отменяет пакет.
Map<String, List<String>> _parseSheet(
  String source,
  _Json section,
  _Report report,
) {
  if (source.length > 65536) {
    throw const FormatException(
      'Слишком много данных. Вставьте диапазон меньшего размера.',
    );
  }
  final incoming = <String, List<String>>{};
  final keys = {for (final row in _rows(section['rows'])) row['key']};
  final lines = source
      .replaceFirst(RegExp(r'^\uFEFF'), '')
      .split(RegExp(r'\r\n|\n|\r'));
  final header = lines.firstWhere((s) => s.trim().isNotEmpty, orElse: () => '');
  final separator = header.contains('\t')
      ? '\t'
      : header.contains(';')
      ? ';'
      : ',';
  for (final (i, line) in lines.indexed) {
    if (line.isEmpty) continue;
    Never error(String message) =>
        throw FormatException('Строка ${i + 1}. $message');
    final cells = line.split(separator).map((cell) {
      final value = cell.trim();
      return value.length >= 2 && value.startsWith('"') && value.endsWith('"')
          ? value.substring(1, value.length - 1).trim()
          : value;
    }).toList();
    final key = cells.first;
    if (!keys.contains(key)) error('Укажите ключ строки из выбранной формы.');
    if (incoming.containsKey(key)) error('Ключ $key указан повторно.');
    final values = [...report.amounts[key]!];
    if (cells.length < 2 || cells.length > values.length + 1) {
      error('Ожидается ключ и от 1 до ${values.length} значений.');
    }
    for (var j = 1; j < cells.length; j++) {
      final cell = cells[j];
      final value = _parseAmount(cell);
      if (cell.isNotEmpty && value == null) {
        error('Столбец ${j + 1}. Нужно целое число до 12 цифр.');
      }
      values[j - 1] = value?.toString() ?? '';
    }
    incoming[key] = values;
  }
  if (incoming.isEmpty) throw const FormatException('Вставьте строки таблицы.');
  return incoming;
}
