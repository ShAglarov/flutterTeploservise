import '../finance/finance_api.dart' show formatMoneyInput, parseMoney;

/// Фильтры API принимают рубли. Не подменяем введённые копейки округлённым
/// значением, если число слишком велико для представления в этом формате.
double? parseDebtRubles(String text) {
  final cents = parseMoney(text);
  if (cents == null) return null;
  final rubles = cents / 100;
  return parseMoney(rubles.toString()) == cents ? rubles : null;
}

String formatDebtRubles(double? value) {
  if (value == null) return '';
  final cents = parseMoney(value.toString());
  return cents == null
      ? value.toString()
      : formatMoneyInput(cents, trimZeroCents: true);
}

/// Пустое поле снимает ограничение, ошибочное блокирует применение фильтра.
class DebtRange {
  DebtRange(String from, String to)
    : min = parseDebtRubles(from),
      max = parseDebtRubles(to),
      _hasFrom = from.trim().isNotEmpty,
      _hasTo = to.trim().isNotEmpty;

  static const amountError = 'Введите сумму от 0 с точностью до копеек';
  final double? min, max;
  final bool _hasFrom, _hasTo;

  bool get reversed => min != null && max != null && min! > max!;
  String? get lowerError => _hasFrom && min == null ? amountError : null;
  String? get upperError {
    if (_hasTo && max == null) return amountError;
    return reversed ? 'Сумма «до» меньше «от»' : null;
  }

  bool get invalid => lowerError != null || upperError != null;
}
