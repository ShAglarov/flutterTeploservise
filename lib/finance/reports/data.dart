part of 'screens.dart';

typedef _Json = Map<String, dynamic>;

String _iso(DateTime day) => day.toIso8601String().substring(0, 10);

String _date(String iso) => iso.substring(0, 10).split('-').reversed.join('.');

String _period(String from, String to) =>
    from == to ? _date(from) : '${_date(from)} – ${_date(to)}';

// Server timestamps already carry the organisation's local time and offset.
// DateTime.parse() would instead convert them to the UTC day.
String _stamp(String iso) => '${_date(iso)} в ${iso.substring(11, 16)}';

String _signed(int cents) =>
    cents > 0 ? '+${formatMoney(cents)}' : formatMoney(cents);

List<_Json> _items(dynamic value) => (value as List).cast<_Json>();

class _Totals {
  _Totals(_Json json)
    : count = json['count'],
      income = json['income_cents'],
      expense = json['expense_cents'],
      grossIncome = json['gross_income_cents'],
      grossExpense = json['gross_expense_cents'],
      refundIncome = json['refund_income_cents'],
      refundExpense = json['refund_expense_cents'],
      incoming = json['transfer_in_cents'],
      outgoing = json['transfer_out_cents'],
      change = json['change_cents'];

  final int count, income, expense, grossIncome, grossExpense;
  final int refundIncome, refundExpense, incoming, outgoing, change;

  int get largest =>
      [income.abs(), expense.abs(), incoming, outgoing].reduce(max);
}

class _Group extends _Totals {
  _Group(super.json) : key = json['key'], label = json['label'];
  final Object? key;
  final String label;
}

class _Balance {
  _Balance(_Json json)
    : opening = json['opening_cents'],
      added = json['added_cents'],
      change = json['change_cents'],
      closing = json['closing_cents'],
      current = json['current_cents'],
      difference = json['difference_cents'],
      restricted = json['restricted_cents'],
      reserved = json['reserved_cents'];

  final int? opening, closing, current, difference, change;
  final int added, restricted, reserved;
}

class _Account extends _Balance {
  _Account(super.json)
    : id = json['id'],
      name = json['name'],
      kind = json['kind'],
      openingDate = json['opening_date'],
      reconciled = json['reconciled_on'];

  final int id;
  final String name, kind;
  final String? openingDate, reconciled;
}

class _Check extends _Balance {
  _Check(super.json)
    : filtered = json['filtered'],
      pending = json['pending_count'],
      pendingAmount = json['pending_cents'],
      conflicts = json['conflict_count'],
      conflictAmount = json['conflict_cents'],
      undated = json['undated_count'],
      undatedAmount = json['undated_cents'],
      accounts = _items(json['accounts']).map(_Account.new).toList();

  final bool filtered;
  final int pending,
      pendingAmount,
      conflicts,
      conflictAmount,
      undated,
      undatedAmount;
  final List<_Account> accounts;
}

sealed class _Entry {
  const _Entry(this.id, this.amount);

  factory _Entry.fromJson(_Json json) =>
      json['aggregate'] == true || json['id'] == 0
      ? _PayrollSummary(json['delta_cents'])
      : _Movement(json);

  final int id, amount;
}

// A payroll total is not an operation. It carries no recoverable metadata,
// date, balance or document link, even if a response includes extra fields.
final class _PayrollSummary extends _Entry {
  const _PayrollSummary(int amount) : super(0, amount);
}

final class _Movement extends _Entry {
  _Movement(_Json json)
    : source = json['source'],
      date = _date(json['occurred_on']),
      registered = _stamp(json['created_at']),
      kind = json['kind_label'],
      account = json['account_name'],
      channel = json['source_label'],
      method = json['method_label'],
      status = json['status_label'],
      category = json['source'] == 'payroll'
          ? 'Выплаты сотрудникам'
          : json['category'],
      description = json['source'] == 'payroll' ? '' : json['description'],
      house = json['source'] == 'payroll' ? '' : json['house'],
      incident = json['source'] == 'payroll' ? null : json['incident_id'],
      direction = json['direction_label'],
      fullAmount = json['full_delta_cents'] ?? json['delta_cents'],
      after = json['balance_after_cents'],
      super(json['id'], json['delta_cents']);

  final int fullAmount;
  final int? after, incident;

  bool get isShare => fullAmount != amount;

  final String source, date, registered, kind, account, channel, method;
  final String status, category, description, house, direction;
}

class _Report {
  _Report(_Json json, _Json selected)
    : organisation = json['organization_name'],
      organisationId = json['organization_id'],
      updated = _stamp(json['generated_at']),
      today = DateTime.parse(json['today']),
      start = json['from_date'],
      end = json['to_date'],
      snapshot = json['snapshot'],
      privacyNote = json['privacy_note'],
      filters = Map<String, String>.from(json['filters']),
      options = {
        for (final item in (json['options'] as _Json).entries)
          item.key: {
            for (final option in _items(item.value))
              option['key'] as Object: option['label'] as String,
          },
      },
      totals = _Totals(json['totals']),
      check = _Check(json['reconciliation']),
      groups = {
        for (final item in (json['groups'] as _Json).entries)
          item.key: _items(item.value).map(_Group.new).toList(),
      },
      rows = _items(json['rows']).map(_Entry.fromJson).toList(),
      query = {
        ...selected,
        'from_date': json['from_date'],
        'to_date': json['to_date'],
      };

  final int organisationId, snapshot;
  final String organisation, updated, start, end;
  final String? privacyNote;
  final DateTime today;
  final _Json query;
  final Map<String, String> filters;
  final Map<String, Map<Object, String>> options;
  final _Totals totals;
  final _Check check;
  final Map<String, List<_Group>> groups;
  final List<_Entry> rows;

  _Json get frozen => {...query, 'snapshot': snapshot};
  _Json get dates => {'from_date': start, 'to_date': end};
  String get period => _period(start, end);
}
