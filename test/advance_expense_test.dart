import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/expense.dart';

typedef Json = Map<String, dynamic>;

const _item = <String, dynamic>{
  'name': 'Лампа',
  'unit': 'шт.',
  'qty': 4,
  'price_cents': 30000,
  'kind': 'item',
};

Json _report(String status, {String original = 'electronic'}) => {
  'id': 1,
  'number': 'АО-7',
  'date': '2026-03-10',
  'status': status,
  'revision': 1,
  'amount_cents': 112000,
  'accepted_cents': 112000,
  'rejected_cents': 0,
  'disputed_cents': 0,
  'final': true,
  'reason': '',
  'deviations': <String>[],
  'rows': <Json>[
    {
      ..._item,
      'price_cents': 28000,
      'amount_cents': 112000,
      'seller': 'Свет',
      'number': '007',
      'receipt_cents': 112000,
      'date': '2026-03-10',
      'file_id': 19,
      'file_type': 'png',
      'original': original,
      'material': true,
      'kind': 'receipt',
      'accepted_cents': 112000,
    },
  ],
};

class _Desk {
  final calls = <(String, Json)>[];
  final files = <String>[];
  final api = AdvanceApi(Dio());
  bool reject = false;
  Future<void> show(
    WidgetTester tester, {
    int user = 7,
    String role = 'buy',
    Json? report,
    double scale = 1,
    int balance = 120000,
    bool personal = false,
  }) async {
    final scope = AdvanceScope(
      api: api,
      contextData: {
        'organization_id': 8,
        'user_id': user,
        'today': '2026-03-10',
        'rights': ['advance.$role'],
      },
      purchase: {
        'id': 12,
        'version': 9,
        'status': 'approved',
        'buyer_id': 7,
        'author_id': 7,
        'director_id': 8,
        'limit_cents': 120000,
        'data': {
          'purpose': 'Освещение',
          'items': [_item],
        },
        'state': <String, dynamic>{
          'method': personal ? 'personal' : 'cash',
          'issued_cents': personal ? 0 : 120000,
          'balance_cents': balance,
          'reports': [?report],
          'number': 'ЗП-7',
          'report_due': '2026-03-15',
          'return_due': '2026-03-15',
        },
      },
      refresh: () async {},
      open: (_) async {},
      upload: (kind) async {
        files.add(kind);
        return 20;
      },
      command: (action, body, {requestId, purchaseId, version}) async {
        expect(purchaseId, 12);
        expect(version, 9);
        calls.add((action, body));
        if (reject) throw const AdvanceException('Заявка уже изменена.');
        return {'result': {}, 'replayed': false};
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(child: ExpenseSection(scope: scope)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester t, String label) async {
  final finder = find.text(label);
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

Future<void> _enter(WidgetTester t, String label, String value) async {
  final field = find.widgetWithText(TextFormField, label);
  await t.ensureVisible(field);
  await t.pumpAndSettle();
  await t.enterText(field, value);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('№99 Мастер сверяет смету и прикладывает чек на 1120 рублей', (
    t,
  ) async {
    final d = _Desk();
    await d.show(t);
    await _tap(t, 'Отчитаться');
    await _enter(t, 'Цена за единицу, ₽', '280,00');
    expect(find.textContaining('Осталось вернуть 80'), findsOneWidget);
    await _enter(t, 'Продавец', 'Свет');
    await _enter(t, 'Номер документа', '007');
    await _tap(t, 'Прикрепить документ');
    expect(d.files, ['receipt']);
    expect(find.text('Прочитать QR на фото'), findsOneWidget);
    await _tap(t, 'Отправить на проверку');
    final (action, data) = d.calls.single;
    expect(action, 'expense.submit');
    expect(data['rows'][0], containsPair('file_id', 20));
    expect(data['rows'][0]['amount_cents'], 112000);
    expect(data['rows'][0]['original'], 'photo');
    expect(data['rows'][0].containsKey('accepted_cents'), isFalse);
  });
  testWidgets(
    '№101 Перерасход виден до решения. При конфликте форма остаётся открытой',
    (t) async {
      final d = _Desk()..reject = true;
      final report = _report('checked')
        ..addAll({
          'accepted_cents': 126000,
          'amount_cents': 126000,
          'deviations': ['Перерасход аванса'],
        });
      await d.show(t, user: 8, role: 'approve', report: report);
      await _tap(t, 'Утвердить 1 260 ₽');
      expect(find.textContaining('К возмещению 60'), findsOneWidget);
      await _enter(t, 'Основание решения', 'Согласовано повышение цены');
      await _tap(t, 'Утвердить отчёт');
      expect(d.calls.single, isA<(String, Json)>());
      expect(d.calls.single.$1, 'expense.approve');
      expect(d.calls.single.$2, {
        'report_id': 1,
        'reason': 'Согласовано повышение цены',
      });
      expect(find.text('Заявка уже изменена.'), findsOneWidget);
      expect(find.text('Решение руководителя'), findsOneWidget);
    },
  );
  testWidgets('№102 Личные деньги и спор. Бухгалтер разделяет суммы', (
    t,
  ) async {
    final d = _Desk();
    await d.show(
      t,
      user: 9,
      role: 'account',
      report: _report('received'),
      personal: true,
      balance: 0,
    );
    expect(find.textContaining('за свои деньги'), findsOneWidget);
    expect(find.text('Отчитаться'), findsNothing);
    await _tap(t, 'Проверить строки');
    await _enter(t, 'Принять, ₽', '1100');
    await _enter(t, 'Оставить на рассмотрении, ₽', '12,34');
    expect(find.text('Отклонить 7,66 ₽'), findsOneWidget);
    await _enter(t, 'Причина отказа или спора', 'Нужна накладная');
    await _tap(t, 'Документ и сумма проверены');
    await _tap(t, 'Сохранить проверку');
    expect(d.calls.single.$1, 'expense.review');
    final line = d.calls.single.$2['rows'][0];
    expect(line['accepted_cents'], 110000);
    expect(line['disputed_cents'], 1234);
    expect(line['verified'], true);
  });
  testWidgets(
    '№103 Личные товары не входят в сумму позиции и нельзя превысить итог',
    (t) async {
      final d = _Desk();
      await d.show(t);
      await _tap(t, 'Отчитаться');
      await _tap(t, 'Прикрепить документ');
      await _enter(t, 'Продавец', 'Свет');
      await _enter(t, 'Номер документа', 'Ч-7');
      await _enter(t, 'Полная сумма чека, ₽', '1250');
      await _enter(t, 'Из них личные покупки, ₽', '50,01');
      await _tap(t, 'Отправить на проверку');
      expect(find.textContaining('превышают итог'), findsOneWidget);
      expect(d.calls, isEmpty);
      await _enter(t, 'Из них личные покупки, ₽', '50');
      await _tap(t, 'Чек распределён по нескольким отчётам');
      await _tap(t, 'Отправить на проверку');
      final row = d.calls.single.$2['rows'][0];
      expect(row['personal_cents'], 5000);
      expect(row['receipt_cents'], 125000);
      expect(row['split'], isTrue);
    },
  );
  testWidgets(
    '№104 Фото без оригинала. Бухгалтер возвращает отдельную строку',
    (t) async {
      final d = _Desk();
      await d.show(
        t,
        user: 9,
        role: 'account',
        report: _report('received', original: 'photo'),
      );
      expect(find.textContaining('Только фото'), findsOneWidget);
      await _tap(t, 'Вернуть на доработку');
      await _tap(t, '1. Лампа · 1 120 ₽');
      await _enter(t, 'Что исправить', 'Запросите дубликат');
      await _tap(t, 'Вернуть мастеру');
      expect(d.calls.single.$1, 'expense.return');
      expect(d.calls.single.$2['row_indexes'], [0]);
    },
  );
  testWidgets(
    '№105 Сроки и отклонения читаются на узком экране крупным шрифтом',
    (t) async {
      t.view.physicalSize = const Size(340, 720);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final d = _Desk();
      final report = _report('received')
        ..addAll({
          'deviations': ['Покупка вне срока поручения'],
          'check_due': '2026-03-11',
        });
      await d.show(t, report: report, scale: 1.55);
      expect(find.text('Покупка вне срока поручения'), findsOneWidget);
      expect(find.text('Проверить до 11.03.2026'), findsOneWidget);
      expect(find.text('Проверить строки'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('№106 Исправление сохраняет номер и ссылку на отчёт', (t) async {
    final d = _Desk();
    final report = _report('returned')
      ..addAll({
        'return_reason': 'Проверьте цену',
        'row_indexes': [0],
      });
    await d.show(t, report: report);
    await _tap(t, 'Исправить отчёт');
    expect(find.text('Проверьте цену'), findsOneWidget);
    await _enter(t, 'Цена за единицу, ₽', '270');
    await _tap(t, 'Отправить на проверку');
    expect(d.calls.single.$2['report_id'], 1);
    expect(d.calls.single.$2['rows'][0]['amount_cents'], 108000);
    expect(report['rows'][0]['amount_cents'], 112000);
  });
  testWidgets('№107 Нулевой отчёт требует причину и не подменяет ПКО', (
    t,
  ) async {
    final d = _Desk();
    await d.show(t);
    await _tap(t, 'Покупка не состоялась');
    await _tap(t, 'Сдать нулевой отчёт');
    expect(d.calls, isEmpty);
    await _enter(t, 'Причина', 'Нет товара');
    await _tap(t, 'Сдать нулевой отчёт');
    expect(d.calls.single.$1, 'expense.submit');
    expect(d.calls.single.$2, {
      'rows': [],
      'reason': 'Нет товара',
      'final': true,
    });
  });
}
