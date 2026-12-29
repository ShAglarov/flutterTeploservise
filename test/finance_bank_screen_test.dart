import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/bank/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

class _Permissions extends PermissionStateNotifier {
  _Permissions(this.granted);
  final Set<String> granted;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      for (final permission in granted) 'finance.$permission': true,
    },
  );

  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

const today = '2026-05-12';
const account = {
  'id': 1,
  'name': 'Счёт УК',
  'active': true,
  'balance_cents': 500000,
  'opening_date': '2026-04-01',
  'reconciled_on': null,
};
Map<String, dynamic> _row(int id, int amount, {String source = 'statement'}) =>
    {
      'id': id,
      'source': source,
      'account_id': 1,
      'occurred_on': today,
      'status': 'pending',
      'amount_cents': amount,
      'remaining_cents': amount,
      'revision': 'r$id',
      'details': <String, dynamic>{
        'reference': '№$id',
        'payer': 'Плательщик $id',
        'purpose': 'Услуги ЖКХ',
      },
    };

class _Fixture {
  final requests = <RequestOptions>[];
  Iterable<RequestOptions> get writes =>
      requests.where((r) => r.method == 'POST');
  final row = _row(7, 985000);
  final suggestions = <Map<String, dynamic>>[];
  final entries = <Map<String, dynamic>>[];
  final links = <Map<String, dynamic>>[];
  final grant = {'read', 'reconcile', 'export', 'correct', 'post'};
  late final permissions = _Permissions(grant);
  Completer<void>? postWait;

  Future<void> start(
    WidgetTester tester, {
    double width = 390,
    double height = 1280,
    ThemeData? theme,
    int? candidateId,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          requests.add(options);
          if (options.method == 'POST' && postWait != null) {
            await postWait!.future;
          }
          final data = switch (options.path) {
            '/finance/bank' => {
              'today': today,
              'accounts': [account],
              'rows': [row],
              'total': 1,
              'versions': [
                {
                  'id': 9,
                  'period': '2026-05-01',
                  'filename': 'май.xlsx',
                  'version': 2,
                  'previous_id': 8,
                  'account_id': 1,
                  'row_count': 2,
                  'total_cents': 1000000,
                  'created_at': today,
                  'details': <String, dynamic>{
                    'added': 1,
                    'unchanged': 1,
                    'removed': 1,
                  },
                },
              ],
              'issues': [
                {
                  'id': 17,
                  'candidate_id': 7,
                  'status': 'open',
                  'account_id': 1,
                  'description': 'Строка исчезла',
                  'created_at': today,
                  'version_id': 9,
                  'previous_id': 8,
                },
              ],
            },
            '/finance/bank/7' => {
              ...row,
              'links': links,
              'entries': entries,
              'candidates': suggestions,
            },
            '/finance/bank/day' => {
              'opening_cents': 500000,
              'closing_cents': 500000,
              'pending_count': 1,
              'statement_cents': 985000,
              'candidate_ids': [7],
            },
            '/finance/bank/export.xlsx' => Uint8List.fromList([80, 75, 3, 4]),
            '/finance/bank/import' || '/finance/bank/statement' => {
              'created': 1,
              'matched': 0,
              'duplicates': 0,
            },
            _ => row,
          };
          handler.resolve(
            Response(requestOptions: options, statusCode: 200, data: data),
          );
        },
      ),
    );
    final api = FinanceApi(dio);
    addTearDown(api.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          financeApiProvider.overrideWithValue(api),
          permissionStateProvider.overrideWith(() => permissions),
        ],
        child: MaterialApp(
          theme: theme,
          home: BankScreen(candidateId: candidateId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String label, String value) async {
  final field = find.widgetWithText(TextField, label).last;
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pump();
}

void main() {
  testWidgets(
    'Переход по задаче банка загружает конкретную операцию без проведения',
    (tester) async {
      final f = _Fixture();
      await f.start(tester, candidateId: 7);
      expect(find.text('Операция № 7'), findsOneWidget);
      expect(f.requests.map((r) => r.path), contains('/finance/bank/7'));
      expect(f.writes, isEmpty);
    },
  );
  testWidgets('Нет прав — нет обращения к банку', (tester) async {
    final bank = _Fixture()..grant.clear();
    await bank.start(tester);
    expect(bank.requests, isEmpty);
    expect(find.textContaining('Нет доступа'), findsOneWidget);
  });

  testWidgets('Узкий экран и режим чтения. Отзыв доступа закрывает карточку', (
    tester,
  ) async {
    final bank = _Fixture()..grant.removeWhere((key) => key != 'read');
    await bank.start(tester, width: 320, height: 780);
    expect(find.byTooltip('Добавить выписку'), findsNothing);
    expect(
      find.byTooltip('Выгрузить отобранные операции в Excel'),
      findsNothing,
    );
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Новое движение'), findsNothing);
    expect(find.text('Основание'), findsOneWidget);
    bank.permissions.revoke();
    await tester.pumpAndSettle();
    expect(find.textContaining('Нет доступа'), findsOneWidget);
    expect(find.text('Плательщик 7'), findsNothing);
    expect(bank.writes, isEmpty);
  });

  testWidgets('Ручное списание хранит знак, копейки и ведущие нули номера', (
    tester,
  ) async {
    final bank = _Fixture();
    await bank.start(tester);
    await tester.tap(find.byTooltip('Добавить выписку'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Ввести строку вручную');
    await _tap(tester, 'Поступление');
    await _tap(tester, 'Списание');
    await _type(tester, 'Номер операции банка', '0017');
    await _type(tester, 'Контрагент', 'Банк');
    await _type(tester, 'Назначение платежа', 'Комиссия');
    await _type(tester, 'Сумма по выписке', '44,501');
    await _tap(tester, 'Добавить для сверки');
    expect(bank.writes, isEmpty);
    await _type(tester, 'Сумма по выписке', '44,50');
    await _tap(tester, 'Добавить для сверки');
    expect(bank.writes.single.data, {
      'account_id': 1,
      'occurred_on': today,
      'amount_cents': -4450,
      'reference': '0017',
      'payer': 'Банк',
      'purpose': 'Комиссия',
    });
    expect(bank.requests.last.queryParameters['source'], 'statement');
  });

  testWidgets('Сводная сумма и комиссия. Защита от второго нажатия', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.suggestions.addAll([
      _row(8, 600000, source: 'xls'),
      _row(9, 400000, source: 'xls'),
    ]);
    await bank.start(tester, height: 2000);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Включить строку № 8');
    await _tap(tester, 'Включить строку № 9');
    await _tap(tester, 'Новое движение');
    await _type(tester, 'Статья поступления', 'Оплата услуг');
    await _type(
      tester,
      'Основание подтверждения',
      'Реестр и подтверждение банка',
    );
    await _tap(tester, 'Подтвердить проведение');
    expect(find.textContaining('превышает сумму движения'), findsOneWidget);
    expect(bank.writes, isEmpty);
    await _type(tester, 'Удержанная комиссия', '150');
    expect(find.text(formatMoney(1485000)), findsOneWidget);
    bank.postWait = Completer<void>();
    await tester.tap(find.text('Подтвердить проведение'));
    await tester.pump();
    await tester.tap(find.text('Подтвердить проведение'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(bank.writes.single.path, '/finance/bank/7/confirm');
    final body = bank.writes.single.data;
    expect(body['fee_cents'], 15000);
    expect(body['amount_cents'], 985000);
    expect(body['revision'], 'r7');
    expect(body['allocations'], [
      {'candidate_id': 8, 'revision': 'r8', 'amount_cents': 600000},
      {'candidate_id': 9, 'revision': 'r9', 'amount_cents': 400000},
    ]);
    bank.postWait!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('На широком экране частичная связь списания не создаёт расход', (
    tester,
  ) async {
    final bank = _Fixture()..grant.remove('post');
    bank.row.addAll(_row(7, -10000));
    bank.entries.add({
      'id': 34,
      'account_id': 1,
      'account_kind': 'bank',
      'source': 'purchase',
      'category': 'Материалы',
      'delta_cents': -10000,
      'available_cents': -2500,
      'occurred_on': today,
      'reasons': ['Сумма'],
    });
    await bank.start(tester, width: 1300);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Новое движение'), findsNothing);
    await _tap(tester, 'Связать с движением');
    expect(find.text(formatMoney(-7500)), findsOneWidget);
    await _type(tester, 'Основание подтверждения', 'Частичная выписка');
    await _tap(tester, 'Подтвердить связь');
    final body = bank.writes.single.data;
    expect(body['entry_id'], 34);
    expect(body['amount_cents'], -2500);
    expect(body['fee_cents'], 0);
  });

  testWidgets('Утраченная строка открывает предыдущую версию без проведения', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row['details']['missing_version_id'] = 9;
    await bank.start(tester);
    await _tap(tester, 'Расхождения');
    await _tap(tester, 'Было · № 8');
    expect(bank.requests.last.queryParameters['version_id'], 8);
    await _tap(tester, 'Плательщик 7');
    expect(find.textContaining('отсутствует в версии'), findsOneWidget);
    expect(find.text('Новое движение'), findsNothing);
  });

  testWidgets(
    'Снятая пара связывается с исходной комиссией без нового расхода',
    (tester) async {
      final bank = _Fixture();
      bank.entries.add({
        'id': 50,
        'account_id': 1,
        'account_kind': 'bank',
        'source': 'bank',
        'category': 'Оплата ЖКХ',
        'delta_cents': 1000000,
        'available_cents': 1000000,
        'occurred_on': today,
        'fee_entry_id': 51,
        'fee_cents': 15000,
      });
      await bank.start(tester);
      await _tap(tester, 'Плательщик 7');
      await _tap(tester, 'Связать с движением');
      expect(find.textContaining('без повторного списания'), findsOneWidget);
      expect(find.text('Удержанная комиссия'), findsNothing);
      expect(find.text(formatMoney(500000)), findsOneWidget);
      await _type(tester, 'Основание подтверждения', 'Восстановление связи');
      await _tap(tester, 'Подтвердить связь');
      final body = bank.writes.single.data;
      expect(body['fee_cents'], 15000);
      expect(body['amount_cents'], 985000);
      expect(body['entry_id'], 50);
    },
  );

  testWidgets('Комментарий кассира не подставляется вместо номера банка', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll(_row(7, 15000, source: 'cashier'));
    bank.row['details']['reference'] = 'Зачислено со слов жильца';
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Комментарий кассира'), findsOneWidget);
    await _tap(tester, 'Новое движение');
    await _type(tester, 'Основание подтверждения', 'Квитанция и выписка');
    await _type(tester, 'Статья поступления', 'Вода');
    await _tap(tester, 'Подтвердить проведение');
    expect(bank.writes, isEmpty);
    await _type(tester, 'Номер операции банка', '003');
    await _tap(tester, 'Подтвердить проведение');
    expect(bank.writes.single.data['reference'], '003');
  });

  testWidgets('Ручные остатки и открытие несверенных строк дня', (
    tester,
  ) async {
    final bank = _Fixture();
    await bank.start(tester, width: 1000);
    await _tap(tester, 'Все счета');
    await _tap(tester, 'Счёт УК');
    await _tap(tester, 'Сверка дня');
    await _tap(tester, 'Проверить расхождения');
    await _tap(tester, 'Выписка № 7');
    expect(find.text('Операция № 7'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, 'Сверить по выписке');
    await _type(tester, 'По выписке на начало', '5000');
    await _type(tester, 'По выписке на конец', '14850,01');
    await _type(
      tester,
      'Основание и пояснение разницы',
      'Ожидает подтверждения',
    );
    expect(find.text(formatMoney(1)), findsOneWidget);
    await _tap(tester, 'Сохранить сверку');
    expect(bank.writes.single.path, '/finance/bank/day');
    expect(bank.writes.single.data['closing_cents'], 1485001);
  });

  testWidgets('Снятие связи не вызывает исправление движения', (tester) async {
    final bank = _Fixture();
    bank.row.addAll({
      'status': 'matched',
      'entry_id': 39,
      'remaining_cents': 0,
    });
    bank.links.add({
      'entry_id': 39,
      'id': 15,
      'entry_source': 'purchase',
      'reason': 'Счёт на оплату',
      'role': 'principal',
      'amount_cents': 985000,
      'active': true,
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Исправить движение'), findsNothing);
    await _tap(tester, 'Разделить пару');
    await _type(tester, 'Основание', 'Ошибочная связь');
    await _tap(tester, 'Подтвердить решение');
    expect(bank.writes.single.path, '/finance/bank/7/unlink');
    expect(bank.writes.single.data['link_id'], 15);
  });

  testWidgets('Возврат части суммы требует выбора исходного движения', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll(_row(7, -1550));
    bank.entries.add({
      'id': 76,
      'account_id': 1,
      'account_kind': 'bank',
      'source': 'bank',
      'category': 'Оплата ЖКХ',
      'delta_cents': 100000,
      'available_cents': 0,
      'occurred_on': today,
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Оформить возврат');
    await _type(tester, 'Основание подтверждения', 'Переплата');
    await _tap(tester, 'Подтвердить возврат');
    expect(bank.writes.single.data['reversal_of_id'], 76);
    expect(bank.writes.single.data['amount_cents'], -1550);
  });

  testWidgets('Дата и поиск передаются на сервер с сохранением фильтров', (
    tester,
  ) async {
    final bank = _Fixture();
    await bank.start(tester);
    await _type(tester, 'Номер, контрагент, ЛС', '012');
    await tester.tap(find.byTooltip('Найти'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Фильтры'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Вчера');
    await _tap(tester, 'Применить');
    final query = bank.requests.last.queryParameters;
    expect(query['q'], '012');
    expect(query['date_from'], '2026-05-11');
    expect(query['date_to'], '2026-05-11');
    await _tap(tester, 'Сбросить');
    expect(bank.requests.last.queryParameters, {'offset': 0, 'limit': 50});
  });

  testWidgets('Импорт CSV и Excel без постраничного лимита', (tester) async {
    const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'save') return null;
      final data = Uint8List.fromList(
        '12.05.2026;123;55,00;AA;BB;100'.codeUnits,
      );
      return [
        {
          'name': 'bank.csv',
          'size': data.length,
          'bytes': data,
          'path': 'bank.csv',
        },
      ];
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final bank = _Fixture();
    await bank.start(tester);
    await tester.tap(find.byTooltip('Добавить выписку'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Загрузить выписку CSV');
    await _tap(tester, 'Выбрать CSV');
    expect(find.text('bank.csv'), findsOneWidget);
    await _tap(tester, 'Загрузить для сверки');
    expect(bank.writes.single.path, '/finance/bank/import');
    final body = bank.writes.single.data as FormData;
    expect(body.fields.single.value, '1');
    expect(body.files.single.value.filename, 'bank.csv');
    await tester.tap(find.byTooltip('Выгрузить отобранные операции в Excel'));
    await tester.pumpAndSettle();
    expect(bank.requests.last.path, '/finance/bank/export.xlsx');
    expect(bank.requests.last.queryParameters, {
      'account_id': 1,
      'source': 'statement',
    });
    expect(calls.last.method, 'save');
    expect(calls.last.arguments['bytes'], [80, 75, 3, 4]);
  });

  testWidgets('Вложенная форма закрывается после отзыва прав', (tester) async {
    final bank = _Fixture();
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Новое движение');
    await _type(tester, 'Статья поступления', 'Вода');
    bank.permissions.revoke();
    await tester.pumpAndSettle();
    expect(find.textContaining('Нет доступа'), findsOneWidget);
    expect(find.text('Вода'), findsNothing);
    expect(bank.writes, isEmpty);
  });

  testWidgets('Изменение чека позволяет оставить подтверждённое зачисление', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll({
      'source': 'cashier',
      'status': 'conflict',
      'entry_id': 97,
      'remaining_cents': 0,
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Оставить зачисление по выписке');
    await _type(tester, 'Основание', 'Сверено по записи банка');
    await _tap(tester, 'Подтвердить решение');
    expect(bank.writes.single.path, '/finance/bank/7/verify');
    expect(bank.writes.single.data, {
      'revision': 'r7',
      'reason': 'Сверено по записи банка',
    });
  });

  testWidgets('Для выплаты доступна только связь с проведённым расходом', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll(_row(7, -20000));
    bank.row['details']['purpose'] = 'Расчёты с сотрудниками';
    bank.entries.add({
      'id': 55,
      'account_id': 1,
      'account_kind': 'bank',
      'source': 'payroll',
      'category': 'Расчёты с сотрудниками',
      'delta_cents': -20000,
      'available_cents': -20000,
      'occurred_on': today,
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Новое движение'), findsNothing);
    expect(find.text('Связать с движением'), findsOneWidget);
  });

  testWidgets('Исправление банковского движения передаёт положительную часть', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll({
      'status': 'matched',
      'entry_id': 21,
      'remaining_cents': 0,
    });
    bank.links.add({
      'id': 74,
      'entry_id': 21,
      'entry_source': 'bank',
      'amount_cents': 985000,
      'delta_cents': 985000,
      'active': true,
      'reason': 'Подтверждено',
      'role': 'principal',
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Исправить движение');
    await _type(tester, 'Сумма исправления', '56,78');
    await _type(tester, 'Основание исправления', 'Частичный возврат');
    expect(find.text(formatMoney(494322)), findsOneWidget);
    await _tap(tester, 'Провести исправление');
    expect(bank.writes.single.path, '/finance/bank/7/reverse');
    expect(bank.writes.single.data['amount_cents'], 5678);
  });

  testWidgets('Тёмная тема, крупный шрифт и длинное название на телефоне', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final bank = _Fixture();
    const name =
        'Общество с ограниченной ответственностью «Водоснабжение и водоотведение»';
    bank.row['details']['payer'] = name;
    await bank.start(
      tester,
      width: 360,
      height: 814,
      theme: AppTheme.darkTheme,
    );
    await _tap(tester, name);
    expect(find.text('Основание'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Проводку с закупкой нельзя исправить или вернуть через банк', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll({'entry_id': 21, 'remaining_cents': 5000});
    bank.links.add({
      'id': 74,
      'entry_id': 21,
      'entry_source': 'bank',
      'amount_cents': 980000,
      'delta_cents': 980000,
      'active': true,
      'reason': 'Подтверждено',
      'role': 'principal',
      'can_reverse': false,
    });
    bank.entries.add({
      'id': 22,
      'account_id': 1,
      'account_kind': 'bank',
      'source': 'bank',
      'category': 'Материалы',
      'delta_cents': -20000,
      'available_cents': 0,
      'occurred_on': today,
      'can_reverse': false,
    });
    await bank.start(tester, height: 1900);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Исправить движение'), findsNothing);
    expect(find.text('Оформить возврат'), findsNothing);
    expect(find.textContaining('в разделе закупок.'), findsNWidgets(2));
    expect(find.text('Разделить пару'), findsOneWidget);
  });

  testWidgets('Одна комиссия при смене связи на другое поступление', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.links.add({
      'id': 15,
      'entry_id': 81,
      'entry_source': 'bank',
      'amount_cents': -15000,
      'active': false,
      'role': 'fee',
      'reason': 'Снято',
    });
    bank.entries.add({
      'id': 99,
      'account_id': 1,
      'account_kind': 'bank',
      'source': 'bank',
      'category': 'Услуги',
      'delta_cents': 1000000,
      'available_cents': 1000000,
      'occurred_on': today,
    });
    await bank.start(tester, height: 1900);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Связать с движением');
    await tester.tap(find.textContaining('Связать с комиссией № 81'));
    await tester.pumpAndSettle();
    expect(find.text(formatMoney(500000)), findsOneWidget);
    await _type(
      tester,
      'Основание подтверждения',
      'Связь с верным зачислением',
    );
    await _tap(tester, 'Подтвердить связь');
    expect(bank.writes.single.data['entry_id'], 99);
    expect(bank.writes.single.data['fee_cents'], 15000);
  });
}
