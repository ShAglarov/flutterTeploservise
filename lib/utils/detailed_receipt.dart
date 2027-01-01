import '../models/cashier_detail_models.dart';

/// Одни и те же строки для предпросмотра и печати подробного чека на А4.
class DetailedReceipt {
  DetailedReceipt(this.data) : services = data.visibleServices;

  final ReceiptDataModel data;
  final List<ReceiptServiceLine> services;
  late final bool hasRecalc =
      data.totalRecalc.abs() >= 0.005 ||
      services.any((line) => line.recalc.abs() >= 0.005);
  late final double balance = data.overpayment >= 0.005
      ? -data.overpayment
      : data.totalDebt;

  // При оплате одной услуги долг всего документа может быть другим.
  // В этом случае нужны обе суммы, даже если они отличаются лишь на копейку.
  late final bool single =
      services.length == 1 &&
      (services.single.debtEnd * 100).round() == (balance * 100).round();

  late final String cashier = (data.cashierName ?? '').trim();
  late final String bankLine = receiptBankLine(data.org);
  late final String period = [
    if (data.periodLabel.isNotEmpty) data.periodLabel,
    if ((data.area ?? 0) > 0) '${data.area!.toStringAsFixed(1)} м²',
    if (cashier.isNotEmpty) 'Кассир: $cashier',
  ].join(' · ');
  late final PaymentPeriodDisplay? months = data.effectivePaymentPeriodDisplay;

  static const fullPageFont = 20.0;
  static const sectorFont = 14.0;
  static const serviceColumnWeight = 1.95;

  double tableFont(double fs, {required bool compact}) =>
      compact ? fs.clamp(5.5, hasRecalc ? 8.0 : 9.0) : fs - 1;
}

String receiptBankLine(Map<String, String> org) {
  final parts = <String>[];
  final bank = (org['bank_name'] ?? org['bank'] ?? '').trim();
  final bik = (org['bik'] ?? '').trim();
  final acc = (org['account_number'] ?? org['account'] ?? '').trim();
  final corr = (org['corr_account'] ?? '').trim();
  if (bank.isNotEmpty) parts.add('Банк: $bank');
  if (bik.isNotEmpty) parts.add('БИК $bik');
  if (acc.isNotEmpty) parts.add('Р/с $acc');
  if (corr.isNotEmpty) parts.add('К/с $corr');
  return parts.join(' · ');
}
