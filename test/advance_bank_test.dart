import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/bank.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

typedef _Map = Map<String, dynamic>;
const _today = '2026-12-30';
const _order = <String, dynamic>{
  'id': 5,
  'number': '08',
  'date': _today,
  'account_id': 10,
  'kind': 'issue',
  'buyer_id': 20,
  'buyer_name': 'Тестов Иван',
  'purpose': 'Под отчёт. Лампы. Основание № 37 от 30.12.2026',
  'amount_cents': 120000,
  'pending_cents': 120000,
  'executed_cents': 0,
  'status': 'pending',
  'profile': <String, dynamic>{'mask': '•••• 1234', 'version': 2},
  'history': <dynamic>[],
  'executions': <dynamic>[],
};

class _Desk {
  final writes = <_Map>[];
  final reads = <RequestOptions>[];
  bool fail = false;
  Future<void> start(
    WidgetTester tester, {
    _Map? order,
    bool narrow = false,
    bool self = false,
    bool readOnly = false,
    bool returnOnly = false,
    bool queue = false,
  }) async {
    tester.view.physicalSize = narrow
        ? const Size(320, 700)
        : const Size(440, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (narrow) {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          reads.add(request);
          final side = request.queryParameters['side'];
          final fee = side == 'fee';
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: <String, dynamic>{
                'rows': [
                  if (queue)
                    <String, dynamic>{
                      'id': 12,
                      'number': 'П-5',
                      'buyer_name': 'Тестов Иван',
                      'review': true,
                    }
                  else
                    <String, dynamic>{
                      'id': fee ? 30 : 29,
                      'date': _today,
                      'amount_cents': fee
                          ? -350
                          : side == 'in'
                          ? 120000
                          : -120000,
                      'reference': fee ? 'F-98' : 'A-97',
                      'entry_id': fee ? null : 39,
                    },
                ],
              },
            ),
          );
        },
      ),
    );
    final api = AdvanceApi(dio);
    addTearDown(api.close);
    addTearDown(dio.close);
    final scope = AdvanceScope(
      api: api,
      contextData: {
        'rights': [readOnly ? 'advance.read' : 'advance.bank'],
        'user_id': self ? 20 : 7,
        'today': _today,
        'organization_id': 1,
      },
      purchase: queue
          ? null
          : <String, dynamic>{
              'id': 12,
              'version': 9,
              'buyer_id': 20,
              'author_id': 20,
              'account_id': 10,
              'status': 'approved',
              'panels': <String, dynamic>{
                'bank': <String, dynamic>{
                  'accounts': [
                    <String, dynamic>{'id': 10, 'name': 'Расчётный'},
                  ],
                  'buyer_name': 'Тестов Иван',
                  'basis_number': '37',
                },
              },
              'state': <String, dynamic>{
                'method': 'bank',
                'ready': true,
                'issue_due': _today,
                'reserved_cents': returnOnly ? 0 : 120000,
                'balance_cents': returnOnly ? 120000 : 0,
                'bank_orders': [?order],
                'bank_pending_cents': order?['pending_cents'] ?? 0,
              },
            },
      refresh: () async {},
      open: (id) async {},
      upload: (kind) async => 27,
      command: (action, body, {requestId, purchaseId, version}) async {
        writes.add({
          'action': action,
          ...body,
          'purchase_id': purchaseId,
          'version': version,
        });
        if (fail) {
          throw const AdvanceException('Связь прервана. Обновите заявку.');
        }
        return {'result': <String, dynamic>{}};
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: narrow ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(child: BankSection(scope: scope)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _field(WidgetTester tester, String label, String text) async {
  final target = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(target);
  await tester.enterText(target, text);
  await tester.pumpAndSettle();
}

Future<void> _line(WidgetTester tester, {bool fee = false}) async {
  await _tap(
    tester,
    fee ? 'Добавить комиссию из выписки' : 'Выбрать строку выписки',
  );
  final target = find.textContaining(fee ? '№ F-98' : '№ A-97').last;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('№96 Проект без списания, узкий экран и крупный шрифт', (
    tester,
  ) async {
    final e = _Desk();
    await e.start(tester, narrow: true);
    await _tap(tester, 'Подготовить поручение');
    expect(find.textContaining('Списания пока не будет'), findsOneWidget);
    expect(e.writes, isEmpty);
    await _field(tester, 'Сумма', '1199,99');
    await _tap(tester, 'Создать проект');
    expect(e.writes.single, {
      'action': 'bank.prepare',
      'amount_cents': 119999,
      'account_id': 10,
      'kind': 'issue',
      'purchase_id': 12,
      'version': 9,
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '№96 Отказ требует основания, собственная выдача и чтение защищены',
    (tester) async {
      final e = _Desk();
      await e.start(tester, order: _order, self: true);
      expect(find.text('Сверить со списанием'), findsNothing);
      await e.start(tester, order: _order, readOnly: true);
      expect(find.text('Отметить отказ банка'), findsNothing);
      await e.start(tester, order: _order);
      await _tap(tester, 'Отметить отказ банка');
      await _tap(tester, 'Подтвердить отказ');
      expect(e.writes, isEmpty);
      await _field(tester, 'Основание', 'Отказ по поручению');
      await _tap(tester, 'Подтвердить отказ');
      expect(e.writes.single['action'], 'bank.reject');
    },
  );

  testWidgets(
    '№97 Выписка с готовым списанием и отдельной комиссией, без фонового повтора',
    (tester) async {
      final e = _Desk()..fail = true;
      await e.start(tester, order: _order);
      await _tap(tester, 'Сверить со списанием');
      await _line(tester);
      expect(find.textContaining('Движение № 39'), findsOneWidget);
      await _line(tester, fee: true);
      await _tap(tester, 'Подтвердить исполнение');
      expect(e.writes, isEmpty);
      await _tap(tester, 'Данные сверены с банком');
      await _tap(tester, 'Подтвердить исполнение');
      await tester.pump(const Duration(seconds: 3));
      expect(e.reads.map((r) => r.queryParameters['side']), ['out', 'fee']);
      expect(e.writes.single, {
        'action': 'bank.execute',
        'order_id': 5,
        'amount_cents': 120000,
        'checked': true,
        'candidate_id': 29,
        'fee_candidate_id': 30,
        'purchase_id': 12,
        'version': 9,
      });
      expect(find.textContaining('Связь прервана'), findsOneWidget);
      expect(find.textContaining('№ F-98'), findsOneWidget);
    },
  );

  testWidgets('№98 Очередь и приостановка поручения при расхождении', (
    tester,
  ) async {
    final e = _Desk();
    await e.start(tester, queue: true);
    expect(find.text('Разобрать расхождение'), findsOneWidget);
    await e.start(
      tester,
      order: {
        ..._order,
        'status': 'review',
        'review_reason': 'Проверьте получателя.',
      },
    );
    expect(find.text('Проверить заново'), findsOneWidget);
    expect(find.text('Сверить со списанием'), findsNothing);
    expect(e.writes, isEmpty);
  });

  testWidgets('№98 Возврат банком привязан к исходному списанию', (
    tester,
  ) async {
    final e = _Desk();
    await e.start(
      tester,
      returnOnly: true,
      order: {
        ..._order,
        'pending_cents': 0,
        'status': 'executed',
        'executions': [
          <String, dynamic>{
            'entry_id': 25,
            'amount_cents': 120000,
            'date': _today,
            'reference': 'PAY-21',
            'candidate_id': 55,
            'fee_cents': 251,
            'fee_entry_id': 26,
            'verified': true,
          },
        ],
      },
    );
    expect(find.textContaining(formatMoney(251)), findsOneWidget);
    await _tap(tester, 'Банк вернул перевод');
    expect(find.text('Банк № PAY-21 · журнал № 25'), findsOneWidget);
    expect(
      find.text(
        'Возврат банка должен содержать номер исходной операции PAY-21.',
      ),
      findsOneWidget,
    );
    await _line(tester);
    await _field(tester, 'Основание', 'Возврат банком');
    await _tap(tester, 'Данные сверены с банком');
    await _tap(tester, 'Подтвердить возврат');
    expect(e.writes.single['original_entry_id'], 25);
    expect(e.writes.single['action'], 'bank.return');
  });

  testWidgets(
    '№107 Возврат неиспользованных денег отделён от товарного возврата',
    (tester) async {
      final e = _Desk();
      await e.start(tester, returnOnly: true);
      await _tap(tester, 'Принять остаток от сотрудника');
      expect(find.textContaining('нулевой отчёт'), findsOneWidget);
      await _line(tester);
      await _field(tester, 'Основание', 'Закупка отменена');
      await _tap(tester, 'Данные сверены с банком');
      await _tap(tester, 'Подтвердить возврат');
      expect(e.writes.single.containsKey('original_entry_id'), isFalse);
      expect(e.writes.single['amount_cents'], 120000);
    },
  );

  testWidgets(
    '№97 Подтверждение другим сотрудником и сверка без повторного списания',
    (tester) async {
      final e = _Desk();
      const document = <String, dynamic>{
        'reference': 'A-97',
        'file_id': 27,
        'date': _today,
        'amount_cents': 120000,
        'actor_id': 7,
      };
      await e.start(tester, order: {..._order, 'document': document});
      expect(find.text('Подтвердить по документу'), findsNothing);
      await e.start(
        tester,
        order: {
          ..._order,
          'document': {...document, 'actor_id': 9},
        },
      );
      await _tap(tester, 'Подтвердить по документу');
      await _tap(tester, 'Данные сверены с банком');
      await _tap(tester, 'Подтвердить проверку');
      expect(e.writes.single['action'], 'bank.execute');
      expect(e.writes.single.containsKey('candidate_id'), isFalse);
      await e.start(
        tester,
        order: {
          ..._order,
          'pending_cents': 0,
          'status': 'executed',
          'executions': [
            <String, dynamic>{
              'entry_id': 39,
              'amount_cents': 120000,
              'date': _today,
              'reference': 'A-97',
              'verified': false,
              'file_id': 27,
            },
          ],
        },
      );
      await _tap(tester, 'Сверить подтверждение');
      await _line(tester);
      await _tap(tester, 'Данные сверены с банком');
      await _tap(tester, 'Связать без списания');
      expect(e.writes.last, {
        'action': 'bank.verify',
        'order_id': 5,
        'checked': true,
        'candidate_id': 29,
        'entry_id': 39,
        'purchase_id': 12,
        'version': 9,
      });
    },
  );

  testWidgets('№97 Для ручной строки нужна выписка и явная проверка', (
    tester,
  ) async {
    final e = _Desk();
    await e.start(tester, order: _order);
    await _tap(tester, 'Добавить строку выписки');
    await _field(tester, 'Идентификатор банка', 'AB-54');
    await _field(tester, 'Контрагент', _order['buyer_name']);
    await _field(tester, 'Назначение платежа', _order['purpose']);
    await _field(tester, 'Сумма', '1200');
    await _tap(tester, 'Данные сверены с банком');
    await _tap(tester, 'Сохранить строку');
    expect(e.writes, isEmpty);
    await _tap(tester, 'Прикрепить документ');
    await _tap(tester, 'Сохранить строку');
    expect(e.writes, isEmpty);
    await _tap(tester, 'Данные сверены с банком');
    await _tap(tester, 'Сохранить строку');
    expect(e.writes.single['action'], 'bank.statement');
    expect(e.writes.single['file_id'], 27);
    expect(e.writes.single['amount_cents'], 120000);
    expect(e.writes.single['side'], 'out');
  });
}
