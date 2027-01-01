import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/models/cashier_detail_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/cashier_detail/cashier_receipt_dialog.dart';
import 'package:teploservice_flutter/services/print_service.dart';
import 'package:teploservice_flutter/utils/money_format.dart';
import 'package:teploservice_flutter/widgets/bank_qr_image.dart';

const _layout = ReceiptPrintLayout.a4TwoCopiesHalf;
const _heat = {
  'label': 'Отопление',
  'debt_start': 15.05,
  'charged': 1234.99,
  'recalc': -5.04,
  'paid': 1245,
  'debt_end': 0,
};
final _cards = find.byKey(const Key('preview_style_detailed'));
final _totals = find.byKey(const Key('preview_a4_total'));

Future<void> _open(
  WidgetTester tester, {
  ReceiptPrintLayout layout = _layout,
  int sector = 1,
  Map<String, Object> fields = const {},
  Size size = const Size(1200, 860),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'print_receipt_layout_v1': layout.code,
    'print_receipt_sector_v1': sector,
  });
  final data = ReceiptDataModel.fromJson({
    'doc_id': 42,
    'receipt_number': 'Ч-42-901',
    'account_number': '123456789',
    'org': {'name': 'Учебная организация'},
    'address': 'Учебная улица, дом 1',
    'payment_date': '2026-11-20',
    'period_label': 'Ноябрь 2026',
    'services': [_heat],
    'total_debt_start': 15.05,
    'total_charged': 1234.99,
    'total_paid': 1245,
    'total_recalc': -5.04,
    ...fields,
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [isOfflineProvider.overrideWithValue(false)],
      child: MaterialApp(
        theme: ThemeData(fontFamily: 'Roboto'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(body: CashierReceiptDialog(docId: 42, preloadedData: data)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void _checkFits(WidgetTester tester, Finder card) {
  final area = tester.getRect(card).inflate(0.1);
  final labels = find.descendant(of: card, matching: find.byType(RichText));
  for (final paragraph in tester.renderObjectList<RenderParagraph>(labels)) {
    final title = paragraph.text.toPlainText();
    expect(paragraph.didExceedMaxLines, isFalse, reason: title);
    expect(area.contains(paragraph.localToGlobal(Offset.zero)), isTrue, reason: title);
    expect(
      area.contains(paragraph.localToGlobal(paragraph.size.bottomRight(Offset.zero))),
      isTrue,
      reason: title,
    );
  }
  expect(find.descendant(of: card, matching: find.byType(Scrollable)), findsNothing);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
    await font.load();
  });

  testWidgets('Две копии внизу листа содержат крупный итог и все суммы услуги', (t) async {
    await _open(t, sector: 2);
    expect(_cards, findsNWidgets(2));
    expect(find.textContaining('«2 копии (А4)»'), findsOneWidget);
    expect(find.textContaining('«Полный А4»'), findsOneWidget);
    expect(find.textContaining('масштаб 100 %'), findsOneWidget);
    expect(t.getRect(_cards.first).right, lessThan(t.getRect(_cards.last).left));
    expect(t.getRect(_cards.first).top, greaterThan(t.getRect(find.text('Чистая зона (сектор 1)')).bottom));
    for (final i in [0, 1]) {
      final card = _cards.at(i);
      Finder text(String label) => find.descendant(of: card, matching: find.text(label));
      expect(text(i == 0 ? 'ЭКЗЕМПЛЯР АБОНЕНТА' : 'ЭКЗЕМПЛЯР КАССИРА'), findsOneWidget);
      expect(t.widget<Text>(text('Отопление')).style!.fontWeight, FontWeight.w800);
      for (final (label, amount) in [
        ('Долг на начало', 15.05),
        ('Начислено', 1234.99),
        ('Перерасчёт', -5.04),
        ('Оплачено', 1245.0),
        ('Итого', 0.0),
      ]) {
        final value = text(formatRubForUi(amount));
        expect(t.getRect(value).left, greaterThan(t.getRect(text(label)).right));
        expect(t.getCenter(value).dy, closeTo(t.getCenter(text(label)).dy, 0.01));
        expect(t.widget<Text>(value).style!.fontSize, 15);
      }
      final total = _totals.at(i);
      expect(t.widget<Text>(total).data, 'ИТОГО ОПЛАЧЕНО: ${formatRubForUi(1245)}');
      expect(t.widget<Text>(total).style!.fontSize, 19);
      expect(
        t.getRect(text('ОПЛАЧЕНО · ДОЛГА НЕТ')).top,
        greaterThanOrEqualTo(t.getRect(total).bottom - 0.01),
      );
      _checkFits(t, card);
    }
  });

  for (final layout in ReceiptPrintLayout.values.where((l) => !l.isThermal)) {
    testWidgets('Долг и QR умещаются в копию ${layout.label}', (t) async {
      await _open(
        t,
        layout: layout,
        fields: {
          'services': [
            {..._heat, 'debt_end': 16.66, 'paid': 1228.34},
          ],
          'total_paid': 1228.34,
          'total_debt': 16.66,
          'qr_string': 'ST00012|Name=Test',
          'qr_amount': 16.66,
        },
      );
      final two = layout == _layout || layout == ReceiptPrintLayout.a4TwoCopiesFull;
      final pts = layout == ReceiptPrintLayout.a4Full ? 25 : 19;
      expect(_cards, findsNWidgets(two ? 2 : 1));
      for (var i = 0; i < (two ? 2 : 1); i++) {
        final card = _cards.at(i);
        final qr = find.descendant(of: card, matching: find.byType(BankQrImage));
        expect(t.widget<BankQrImage>(qr).size, greaterThanOrEqualTo(70));
        expect(t.getRect(card).contains(t.getRect(qr).bottomRight), isTrue);
        expect(t.widget<Text>(_totals.at(i)).style!.fontSize, pts);
        _checkFits(t, card);
      }
    });
  }

  testWidgets('Отличающийся на копейку остаток документа сохраняет обе суммы', (t) async {
    await _open(t, layout: ReceiptPrintLayout.a4Quarter, fields: {'total_debt': 0.01});
    final table = find.byKey(const Key('preview_services_table'));
    expect(t.widget(table), isA<Table>());
    expect(find.descendant(of: table, matching: find.text('0,01')), findsOneWidget);
    expect(find.descendant(of: table, matching: find.text('0,00')), findsOneWidget);
    _checkFits(t, _cards);
  });

  testWidgets('Аванс выделен под итогом, отрицательная сумма сохранена в строке услуги', (t) async {
    const advance = 'Аванс на счёте в счёт января 2027';
    await _open(
      t,
      fields: {
        'services': [
          {..._heat, 'debt_end': -5.05, 'paid': 1250.05},
        ],
        'total_paid': 1250.05,
        'overpayment': 5.05,
        'payment_period_display': {'overpayment_amount': 5.05, 'overpayment_text': advance},
      },
    );
    for (final card in [_cards.first, _cards.last]) {
      Finder text(String label) => find.descendant(of: card, matching: find.text(label));
      expect(text('Итого (аванс)'), findsOneWidget);
      expect(text(formatRubForUi(-5.05)), findsOneWidget);
      expect(t.getRect(text(advance)).top, greaterThan(t.getRect(text('ОПЛАЧЕНО · ДОЛГА НЕТ')).bottom));
      _checkFits(t, card);
    }
  });

  testWidgets('Две длинные копии со всеми месяцами и услугами без обрезки', (t) async {
    await _open(
      t,
      size: const Size(880, 710),
      scale: 1.4,
      fields: {
        'services': [
          _heat,
          {'label': 'Содержание и текущий ремонт общего имущества', 'paid': 0.01},
        ],
        'total_paid': 1245.01,
        'payment_period_display': {
          'header': 'Ноябрь 2026 – декабрь 2027',
          'items': [
            for (var i = 0; i < 14; i++)
              {'display_label': 'Период №$i', 'amount': 88.93, 'is_advance': i == 13},
          ],
        },
      },
    );
    expect(_cards, findsNWidgets(2));
    for (final i in [0, 1]) {
      final card = _cards.at(i);
      expect(find.descendant(of: card, matching: find.byType(Table)), findsOneWidget);
      expect(find.descendant(of: card, matching: find.textContaining('Период №')), findsNWidgets(14));
      expect(find.descendant(of: card, matching: find.text('Период №13 (авансом)')), findsOneWidget);
      _checkFits(t, card);
    }
  });
}
