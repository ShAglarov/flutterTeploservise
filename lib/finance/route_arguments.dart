/// Календарное основание не является номером сотрудника или выплаты.
enum PayrollSourceKind {
  payroll('Начисление'),
  withholding('Удержание'),
  contribution('Взнос');

  const PayrollSourceKind(this.title);
  final String title;
}

typedef PayrollSource = ({PayrollSourceKind kind, int sourceId});

/// Один и тот же номер встречается у чека, выплаты и движения журнала.
/// Прежние целые аргументы распознаются только в контексте своего маршрута.
sealed class FinanceRecord {
  const FinanceRecord(this.id);
  final int id;

  static FinanceRecord? parse(String path, Object? argument) {
    final id = switch (argument) {
      int value => value,
      FinanceRecord record => record.id,
      _ => 0,
    };
    if (id <= 0) return null;
    return switch ((path, argument)) {
      ('/finance/payment' || '/finance/receipt', int() || ReceiptTarget()) =>
        ReceiptTarget(id),
      ('/finance/payout', int() || PayoutTarget()) => PayoutTarget(id),
      ('/finance/payout-entry', int() || PayoutEntryTarget()) =>
        PayoutEntryTarget(id),
      _ => null,
    };
  }
}

final class ReceiptTarget extends FinanceRecord {
  const ReceiptTarget(super.id);
}

final class PayoutTarget extends FinanceRecord {
  const PayoutTarget(super.id);
}

final class PayoutEntryTarget extends FinanceRecord {
  const PayoutEntryTarget(super.id);
}

/// При отсутствии периода начальную дату определяет сервер организации.
final class FinancePeriod {
  FinancePeriod.year(int value)
    : year = value,
      start = '$value-01-01',
      end = '$value-12-31';

  FinancePeriod.range(DateTime from, DateTime to)
    : year = null,
      start = _day(from),
      end = _day(to);

  final int? year;
  final String start, end;

  static String _day(DateTime date) => date.toIso8601String().substring(0, 10);

  bool get valid =>
      (year == null || year! >= 1900 && year! <= 9999) &&
      start.compareTo(end) <= 0;

  Map<String, dynamic> get filters => {'from_date': start, 'to_date': end};
}
