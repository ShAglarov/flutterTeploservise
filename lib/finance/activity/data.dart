part of 'screens.dart';

typedef _Json = Map<String, dynamic>;
List<_Json> _rows(dynamic value) => (value as List? ?? const []).cast<_Json>();

String _date(String iso) => iso.substring(0, 10).split('-').reversed.join('.');

class _Flow {
  _Flow(_Json json)
    : grossIncome = json['gross_income_cents'],
      grossExpense = json['gross_expense_cents'],
      income = json['income_cents'],
      expense = json['expense_cents'],
      refundIncome = json['refund_income_cents'],
      refundExpense = json['refund_expense_cents'],
      incoming = json['transfer_in_cents'],
      outgoing = json['transfer_out_cents'],
      change = json['change_cents'];

  final int grossIncome,
      grossExpense,
      income,
      expense,
      refundIncome,
      refundExpense;
  final int incoming, outgoing, change;
}

class _Group extends _Flow {
  _Group(super.json) : label = json['label'];

  final String label;
}

class _Month extends _Group {
  _Month(super.json) : payroll = json['payroll_cents'];

  final int payroll;
}

List<_Group> _groups(List items) =>
    items.cast<_Json>().map(_Group.new).toList();

class _Accrual {
  _Accrual(_Json json)
    : label = switch (json['direction']) {
        'uk' => 'УК',
        'rso' => 'РСО',
        _ => 'Без направления',
      },
      months = json['months'],
      amounts = {
        'Управление МКД': json['management_cents'],
        'Содержание и ТО': json['maintenance_cents'],
        'Текущий ремонт': json['repair_cents'],
        'Общедомовые нужды': json['odn_cents'],
        'Отопление, ГВС и отходы': json['utilities_cents'],
        'Другие допуслуги': json['extra_cents'],
        'Перерасчёты': json['recalc_cents'],
      },
      total = json['total_cents'];

  final String label;
  final int months;
  final Map<String, int> amounts;
  final int total;
}

class _House {
  _House(_Json json)
    : id = json['house_id'],
      label = json['label'],
      totals = _Flow(json['totals']),
      directions = _groups(json['directions']),
      services = _groups(json['services']),
      accruals = (json['accruals'] as List)
          .cast<_Json>()
          .map(_Accrual.new)
          .toList(),
      maintenance = _Flow(json['receipt_maintenance']),
      accrued = json['accrued_cents'];

  final int? id;
  final String label;
  final _Flow totals;
  final List<_Group> directions, services;
  final List<_Accrual> accruals;
  final _Flow maintenance;
  final int? accrued;
}

class _Report {
  _Report(_Json json)
    : org = json['organization_id'],
      name = json['organization_name'],
      year = json['year'],
      lastYear = DateTime.parse(json['today']).year,
      snapshot = json['snapshot'],
      latestVersion = json['latest_version'],
      distributions = _rows(json['distributions']),
      origins = _rows(json['origins']),
      periods = _rows(json['periods']),
      unallocated = json['unallocated'] == null
          ? null
          : _Flow(json['unallocated']),
      period = '${_date(json['from_date'])} – ${_date(json['to_date'])}',
      updated =
          '${_date(json['generated_at'])} в ${(json['generated_at'] as String).substring(11, 16)}',
      requisites = [
        for (final (field, label) in const [
          ('inn', 'ИНН'),
          ('kpp', 'КПП'),
          ('ogrn', 'ОГРН'),
          ('address', ''),
        ])
          if ((json[field] as String?)?.isNotEmpty ?? false)
            '$label ${json[field]}'.trim(),
      ].join(' · '),
      totals = _Flow(json['totals']),
      hasMovements = json['has_movements'],
      complete = json['complete'],
      warnings = List<String>.from(json['warnings']),
      accrued = json['accrued_cents'],
      accrualNote = json['accrual_note'],
      opening = json['reconciliation']['opening_cents'],
      added = json['reconciliation']['added_cents'],
      closing = json['reconciliation']['closing_cents'],
      difference = json['reconciliation']['difference_cents'],
      mismatches = json['reconciliation']['mismatches'],
      directions = _groups(json['directions']),
      months = (json['months'] as List).cast<_Json>().map(_Month.new).toList(),
      categories = _groups(json['categories']),
      houses = (json['houses'] as List).cast<_Json>().map(_House.new).toList() {
    if (year < 1900 || year > lastYear || snapshot.isEmpty) {
      throw const FormatException();
    }
  }

  final int org, year, lastYear;
  final int? latestVersion;
  final List<_Json> distributions, origins, periods;
  final _Flow? unallocated;
  final String name, snapshot, period, updated, requisites, accrualNote;
  final _Flow totals;
  final int? accrued, opening, added, closing, difference, mismatches;
  bool get hasMismatch =>
      (mismatches ?? 0) > 0 || (difference != null && difference != 0);
  final bool complete, hasMovements;
  final List<String> warnings;
  final List<_Group> directions, categories;
  final List<_Month> months;
  final List<_House> houses;
}
