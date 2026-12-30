typedef TurnoverRow = Map<String, dynamic>;

const turnoverServices = {
  'heating': 'Отопление',
  'hot_water': 'Горячая вода',
  'maintenance': 'Содержание',
  'waste': 'ТБО',
  'odn_electricity': 'ОДН электричество',
  'odn_water': 'ОДН вода',
  'extra': 'Дополнительные услуги',
};

int reportCents(Object? value) =>
    (((value is num ? value : num.tryParse('$value')) ?? 0) * 100).round();

int sumReportCents(Iterable<TurnoverRow> rows, String field) =>
    rows.fold(0, (sum, row) => sum + reportCents(row[field]));

int _compareReportDocuments(TurnoverRow a, TurnoverRow b) {
  String period(TurnoverRow row) =>
      (row['period_date'] ?? row['period'] ?? '').toString();
  int id(TurnoverRow row) {
    final value = row['id'];
    return value is num ? value.toInt() : int.tryParse('$value') ?? 0;
  }

  final order = period(a).compareTo(period(b));
  return order != 0 ? order : id(a).compareTo(id(b));
}

int compareTurnoverDebt(TurnoverRow a, TurnoverRow b) => reportCents(
  b['total_debt_end'],
).compareTo(reportCents(a['total_debt_end']));

/// Сначала упорядочиваем ПД по периоду и id, потом группируем по ЛС.
/// Уже упорядоченный офлайн-снимок не нужно копировать или пересортировывать.
List<TurnoverRow> _chronological(List<TurnoverRow> docs) {
  for (var i = 1; i < docs.length; i++) {
    if (_compareReportDocuments(docs[i - 1], docs[i]) > 0) {
      return docs.toList()..sort(_compareReportDocuments);
    }
  }
  return docs;
}

/// Баланс и каждый оборот считаются в копейках. Услуги расшифровывают
/// итог документа и не прибавляются к нему второй раз.
List<TurnoverRow> accountTurnover(
  List<TurnoverRow> docs, {
  bool includeServices = false,
  bool keepDocumentFields = true,
}) {
  final groups = <(String, String), List<TurnoverRow>>{};
  for (final doc in _chronological(docs)) {
    final field = doc['account_id'] != null
        ? 'account_id'
        : doc['account_number'] != null
        ? 'account_number'
        : 'id';
    (groups[(field, '${doc[field]}')] ??= []).add(doc);
  }

  final rows = <TurnoverRow>[];
  for (final history in groups.values) {
    final first = history.first, last = history.last;
    final start = reportCents(first['total_debt_start']);
    final end = reportCents(last['total_debt_end']);
    final charged = sumReportCents(history, 'total_charged');
    final paid = sumReportCents(history, 'total_paid');
    final recalc = sumReportCents(history, 'total_recalc');
    final row = <String, dynamic>{
      if (keepDocumentFields)
        ...last
      else ...{
        'id': last['id'],
        'account_id': last['account_id'] ?? first['account_id'],
        for (final field in [
          'account_number',
          'fio',
          'address',
          'location_name',
        ])
          field: last[field] ?? first[field] ?? '',
        'period_date': last['period_date'] ?? last['period'],
      },
      'months_count': history.length,
      'total_debt_start': start / 100,
      'total_debt_end': end / 100,
      'total_charged': charged / 100,
      'total_paid': paid / 100,
      'total_recalc': recalc / 100,
      'balance_adjustment': (end - start - charged - recalc + paid) / 100,
      if (includeServices)
        for (final service in turnoverServices.keys) ...{
          'debt_${service}_start':
              reportCents(first['debt_${service}_start']) / 100,
          'debt_${service}_end': reportCents(last['debt_${service}_end']) / 100,
          for (final field in [
            'charged_$service',
            'paid_$service',
            'recalc_$service',
          ])
            field: sumReportCents(history, field) / 100,
        },
    };
    if (includeServices) {
      final extra = _extraCharges(history);
      if (extra.isNotEmpty) row['extra_charges'] = extra;
    }
    rows.add(row);
  }
  return rows;
}

/// Код отличает одноимённые услуги. Для старых ПД без кода ключом служит
/// название. Сальдо отсутствующей на границе услуги равно нулю.
List<TurnoverRow> _extraCharges(List<TurnoverRow> history) {
  final extras = <(bool, String), _ExtraCharge>{};
  for (final (index, doc) in history.indexed) {
    final charges = doc['extra_charges'];
    if (charges is! List) continue;
    for (final entry in charges.whereType<Map>()) {
      final name = (entry['name'] ?? entry['service_name'] ?? 'Доп. услуга')
          .toString();
      final code = entry['code']?.toString();
      final hasCode = code != null && code.isNotEmpty;
      final key = (hasCode, hasCode ? code : name);
      final total = extras.putIfAbsent(key, () => _ExtraCharge(name, code));
      if (index == 0) total.start += reportCents(entry['debt_start']);
      if (index == history.length - 1) {
        total.end += reportCents(entry['debt_end']);
      }
      total.charged += reportCents(entry['charged']);
      total.paid += reportCents(entry['paid']);
      total.recalc += reportCents(entry['recalc']);
    }
  }
  return [for (final item in extras.values) item.toRow()];
}

class _ExtraCharge {
  _ExtraCharge(this.name, this.code);
  final String name;
  final String? code;
  int start = 0, end = 0, charged = 0, paid = 0, recalc = 0;

  TurnoverRow toRow() => {
    'name': name,
    'code': ?code,
    'debt_start': start / 100,
    'charged': charged / 100,
    'recalc': recalc / 100,
    'paid': paid / 100,
    'debt_end': end / 100,
  };
}
