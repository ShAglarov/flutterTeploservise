import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/cashier_detail_models.dart';
import 'package:teploservice_flutter/services/print_service.dart';
import 'package:teploservice_flutter/services/receipt_pdf_generator.dart';

import 'cohesion_receipt_pdf_text.dart';

ReceiptDataModel sampleReceipt({
  bool dense = false,
  bool debt = false,
  bool separateBalance = false,
}) {
  final charge = debt ? 4780.46 : (dense ? 130.0 : 0.0);
  final balance = charge - 4480.45;
  final debtAmount = debt ? (separateBalance ? 300.02 : 300.01) : 0.0;
  return ReceiptDataModel(
    docId: 901,
    receiptScope: 'document',
    receiptNumber: 'Ч-000901',
    paymentDate: '2027-01-02',
    accountNumber: '000901',
    fio: 'Учебный абонент',
    address: 'ул. Примерная, д. 5, кв. 12',
    periodLabel: 'Январь 2027',
    cashierName: dense ? 'Учебный кассир' : null,
    services: [
      ReceiptServiceLine(
        key: 'maintenance',
        label: 'Техобслуживание',
        charged: charge,
        paid: 4480.45,
        debtEnd: balance,
      ),
      if (dense)
        const ReceiptServiceLine(
          key: 'water',
          label: 'Водоснабжение',
          charged: 129.44,
          recalc: -129.44,
          paid: 0,
          debtEnd: 0,
        ),
    ],
    totalPaid: 4480.45,
    totalCharged: charge + (dense ? 129.44 : 0),
    totalRecalc: dense ? -129.44 : 0,
    totalDebt: debtAmount,
    overpayment: debt ? 0 : -balance,
    paidMonthsBreakdown: const [],
    paymentPeriodDisplay: debt
        ? null
        : PaymentPeriodDisplay(
            header: dense ? 'Январь 2026 — январь 2027' : '',
            items: [
              if (dense)
                for (var i = 1; i <= 13; i++)
                  PaymentPeriodDisplayItem(
                    periodLabel: 'Месяц $i',
                    displayLabel: 'Месяц $i',
                    shortLabel: '$i',
                    amount: 10,
                    status: 'paid',
                  ),
            ],
            overpaymentAmount: -balance,
            overpaymentText:
                'Аванс на счёте: 4 ${dense ? '350' : '480'},45 ₽ (в счёт Февраля 2027)',
          ),
    paymentPeriodLines: const [],
    recalcLines: const [],
    debtPeriodLabel: '',
    qrAmount: debtAmount,
    qrString: debt ? 'https://example.org/demo' : null,
    infoQrs: [
      const ReceiptInfoQr(
        key: 'resident',
        title: 'Кабинет жильца',
        url: 'https://example.org/demo',
      ),
      if (dense) ...const [
        ReceiptInfoQr(
          key: 'channel',
          title: 'Канал УК',
          url: 'https://example.org/news',
        ),
        ReceiptInfoQr(
          key: 'info',
          title: 'Реквизиты УК',
          url: 'https://example.org/info',
        ),
      ],
    ],
    org: const {'name': 'УК «Пример»'},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Обе копии с одной услугой содержат крупные суммы, статус, аванс и подпись QR',
    () async {
      final bytes = await ReceiptPdfGenerator.generate(
        data: sampleReceipt(),
        layout: ReceiptPrintLayout.a4TwoCopiesHalf,
      );
      final text = readReceiptPdfText(bytes);
      for (final phrase in ['ЭКЗЕМПЛЯРАБОНЕНТА', 'ЭКЗЕМПЛЯРКАССИРА']) {
        expect(phrase.allMatches(text), hasLength(1));
      }
      for (final phrase in [
        'Техобслуживание',
        'Долгнаначало0,00₽',
        'Начислено0,00₽',
        'Оплачено4480,45₽',
        'Итого(аванс)−4480,45₽',
        'ИТОГООПЛАЧЕНО:4480,45₽',
        'ДОЛГАНЕТ',
        'Февраля2027',
        'Кабинетжильца',
      ]) {
        expect(phrase.allMatches(text), hasLength(2), reason: text);
      }
      // Кегль из потока PDF. Масштаб предпросмотра на него не влияет.
      final large = readReceiptPdfText(bytes, minFontSize: 13);
      for (final phrase in [
        'Л/С:000901',
        'Долгнаначало',
        'Оплачено4480,45₽',
        'ДОЛГАНЕТ',
        'Аванснасчёте',
      ]) {
        expect(phrase.allMatches(large), hasLength(2), reason: large);
      }
      final headline = readReceiptPdfText(bytes, minFontSize: 17);
      expect('ИТОГООПЛАЧЕНО:4480,45₽'.allMatches(headline), hasLength(2));
    },
  );

  test(
    'Нижний сектор сохраняет обе услуги, перерасчёт, 13 месяцев и три QR на копию',
    () async {
      final bytes = await ReceiptPdfGenerator.generate(
        data: sampleReceipt(dense: true),
        layout: ReceiptPrintLayout.a4TwoCopiesHalf,
        sector: 2,
      );
      final text = readReceiptPdfText(bytes);
      for (final phrase in [
        'Техобслуживание',
        'Водоснабжение',
        'Перерасчёт',
        'Кабинетжильца',
        'КаналУК',
        'РеквизитыУК',
        for (var i = 1; i <= 13; i++) 'Месяц${i}10,00₽',
      ]) {
        expect(phrase.allMatches(text), hasLength(2), reason: text);
      }
      expect('−129,44'.allMatches(text), hasLength(4));
    },
  );

  test(
    'При расхождении на копейку видны и остаток услуги, и общий долг',
    () async {
      final bytes = await ReceiptPdfGenerator.generate(
        data: sampleReceipt(debt: true, separateBalance: true),
        layout: ReceiptPrintLayout.a4TwoCopiesHalf,
      );
      final text = readReceiptPdfText(bytes);
      expect('300,01'.allMatches(text), hasLength(2), reason: text);
      expect('300,02'.allMatches(text), hasLength(4), reason: text);
      expect('Остаток:300,02₽'.allMatches(text), hasLength(2), reason: text);
    },
  );

  test(
    'Все листовые форматы сохраняют отметку офлайн-копии и верную сумму',
    () async {
      final data = sampleReceipt(dense: true, debt: true).cachedReceipt;
      for (final layout in ReceiptPrintLayout.values.where(
        (l) => !l.isThermal,
      )) {
        final bytes = await ReceiptPdfGenerator.generate(
          data: data,
          layout: layout,
        );
        final text = readReceiptPdfText(bytes);
        final copies =
            layout == ReceiptPrintLayout.a4TwoCopiesFull ||
                layout == ReceiptPrintLayout.a4TwoCopiesHalf
            ? 2
            : 1;
        expect(
          'ОФЛАЙН-КОПИЯ'.allMatches(text),
          hasLength(copies),
          reason: text,
        );
        expect(
          'ИТОГООПЛАЧЕНО:4480,45₽'.allMatches(text),
          hasLength(copies),
          reason: text,
        );
        expect('РеквизитыУК'.allMatches(text), hasLength(copies), reason: text);
        expect(text, isNot(contains('ДОЛГАНЕТ')));
      }
    },
  );
  test('Полный А4 даёт особо крупные цифры без второй копии', () async {
    final bytes = await ReceiptPdfGenerator.generate(
      data: sampleReceipt(),
      layout: ReceiptPrintLayout.a4Full,
    );
    final text = readReceiptPdfText(bytes, minFontSize: 20);
    expect('Оплачено4480,45₽'.allMatches(text), hasLength(1));
    expect(text, contains('Л/С:000901'));
    expect(
      readReceiptPdfText(bytes, minFontSize: 25),
      contains('ИТОГООПЛАЧЕНО:4480,45₽'),
    );
  });
}
