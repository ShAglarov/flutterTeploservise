import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/purchases.dart';
import 'package:teploservice_flutter/finance/finance_api.dart' show formatMoney;
import 'package:teploservice_flutter/utils/app_theme.dart';

typedef _Map = Map<String, dynamic>;
const _today = '2026-03-19';
const _day = '2026-03-20';
const _homes = [
  {'id': 3, 'name': 'Мира, 7'},
];
const _people = [
  {'id': 7, 'name': 'Мастер'},
  {'id': 9, 'name': 'Директор'},
];

class _Api extends AdvanceApi {
  _Api() : super(Dio());
  @override
  Future<dynamic> get(String path, {_Map? query}) async => switch (path) {
    '/purchases/options' => <String, dynamic>{
      'function': 'both',
      'houses': _homes,
      'title': 'Освещение',
      'people': _people,
      'objects': [],
      'catalog': [],
    },
    '/purchases/batch' => [
      {
        'number': 'ЗП-2',
        'method': 'cash',
        'buyer_name': 'Техник',
        'amount_cents': 60000,
        'purchase_id': 12,
        'version': 4,
        'issue_due': _day,
      },
    ],
    _ => throw StateError(path),
  };
}

class _Desk {
  int who = 7;
  bool manager = false;
  int? incident;
  int? opened;
  int? uploaded = 63;
  final api = _Api();
  final calls = <(String, _Map, int?, int?)>[];
  Completer<void>? wait;
  String? refusal;
  _Map? p = {
    'id': 11,
    'version': 3,
    'revision': 1,
    'author_id': 7,
    'buyer_id': 7,
    'status': 'submitted',
    'deadline': _day,
    'data': <String, dynamic>{
      'purpose': 'Заменить лампы',
      'buyer_name': 'Мастер',
      'object_name': 'Подъезд 2',
      'needed_on': _day,
      'article': 'Освещение',
      'address': 'Мира, 7',
      'department': 'Эксплуатация',
      'total_cents': 120000,
      'method': 'cash',
      'buyer_id': 7,
      'house_id': 3,
      'items': [
        {
          'name': 'Лампа',
          'unit': 'шт.',
          'qty': 4,
          'price_cents': 30000,
          'amount_cents': 120000,
        },
      ],
    },
    'panels': <String, dynamic>{
      'purchases': <String, dynamic>{
        'can_approve': true,
        'recommended_cents': 112000,
        'reserved_cents': 14000,
      },
    },
    'state': <String, dynamic>{
      'number': 'ЗП-1',
      'method': 'cash',
      'issue_due': _day,
      'report_due': _day,
      'return_due': _day,
    },
    'decision': <String, dynamic>{},
  };
  String get approve => 'Согласовать ${formatMoney(120000)}';
  void approved() {
    p!.addAll({
      'status': 'approved',
      'limit_cents': 120000,
      'decision': <String, dynamic>{
        'actor_id': 9,
        'actor_name': 'Директор',
        'reason': 'План',
      },
      'statement': <String, dynamic>{
        'total_cents': 120000,
        'method': 'cash',
        'buyer_name': 'Мастер',
      },
    });
    p!['state']['order'] = <String, dynamic>{
      'status': 'pending',
      'number': 'ПД-1',
      'date': _today,
      'kind': 'individual',
      'signer_id': 9,
    };
  }

  AdvanceScope get scope => AdvanceScope(
    api: api,
    contextData: {
      'user_id': who,
      'organization_id': 1,
      'today': _today,
      'accounts': [
        {'id': 2, 'name': 'Касса участка', 'kind': 'cash'},
      ],
      'rights': manager
          ? ['advance.manage']
          : ['advance.create', 'advance.buy', 'advance.approve'],
      'people': _people,
      'houses': _homes,
      if (incident != null) 'incident_id': incident,
    },
    purchase: p,
    refresh: () async {},
    open: (id) async {
      opened = id;
    },
    upload: (kind) async {
      expect(kind, 'order');
      return uploaded;
    },
    command: (action, body, {requestId, purchaseId, version}) async {
      calls.add((action, body, purchaseId, version));
      if (wait != null) await wait!.future;
      if (refusal != null) throw AdvanceException(refusal!);
      return {
        'purchase': <String, dynamic>{'id': purchaseId ?? 17},
        'result': <String, dynamic>{
          if (action == 'purchases.numbering')
            'last_number': body['last_number'],
        },
      };
    },
  );

  Future<void> show(
    WidgetTester t, {
    double scale = 1.5,
    bool dark = false,
  }) async {
    t.view.physicalSize = const Size(320, 680);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(api.close);
    await t.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        onGenerateRoute: (settings) {
          expect(settings.name, '/finance/advances/11');
          expect(settings.arguments, {'section': 'forms'});
          return MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Печатные формы')),
          );
        },
        home: Scaffold(
          body: SingleChildScrollView(child: PurchasesSection(scope: scope)),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }
}

Future<void> _tap(WidgetTester t, String label) async {
  final primary = find.widgetWithText(FilledButton, label);
  final target = primary.evaluate().isNotEmpty
      ? primary.last
      : find.text(label).last;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _type(WidgetTester t, String label, String value) async {
  final finder = find
      .byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      )
      .last;
  await t.ensureVisible(finder);
  await t.enterText(finder, value);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('№77 Четыре лампы из инцидента и переход в карточку', (t) async {
    final d = _Desk()
      ..p = null
      ..incident = 81;
    await d.show(t, scale: 1.8);
    await _tap(t, 'Запросить деньги');
    expect(find.textContaining('Инцидент № 81'), findsOneWidget);
    await _type(t, 'Цель покупки', 'Заменить лампы');
    await _type(t, 'Объект или подъезд', 'Подъезд 2');
    await _type(t, 'Что купить', 'Лампа');
    await _type(t, 'Количество', '4');
    await _type(t, 'Цена, ₽', '300,00');
    expect(find.text('Итого · ${formatMoney(120000)}'), findsOneWidget);
    await _tap(t, 'Сохранить смету');
    final c = d.calls.single;
    expect(c.$1, 'purchases.create');
    expect(c.$2['incident_id'], 81);
    expect(c.$2['house_id'], 3);
    expect(c.$2['items'].single['price_cents'], 30000);
    expect(d.opened, 17);
  });
  testWidgets(
    '№78 Для хознужд нужны отдел и статья, без фиктивного инцидента',
    (t) async {
      final d = _Desk()..p = null;
      await d.show(t, dark: true);
      await _tap(t, 'Новая заявка');
      await _type(t, 'Цель покупки', 'Ремонт');
      await _tap(t, 'Сохранить смету');
      expect(find.textContaining('Для хознужд заполните'), findsOneWidget);
      expect(d.calls, isEmpty);
      await _type(t, 'Подразделение', 'Служба');
      await _type(t, 'Статья расходов', 'Содержание');
      await _type(t, 'Что купить', 'Деталь');
      await _type(t, 'Цена, ₽', '240,09');
      await _tap(t, 'Сохранить смету');
      expect(d.calls.single.$2['incident_id'], isNull);
      expect(d.calls.single.$2['items'].single['price_cents'], 24009);
    },
  );
  testWidgets('№79 Печать черновика не изменяет заявку', (t) async {
    final d = _Desk();
    d.p!['status'] = 'draft';
    await d.show(t);
    await _tap(t, 'Документы и печать');
    expect(find.text('Печатные формы'), findsOneWidget);
    expect(d.calls, isEmpty);
  });
  testWidgets('№80 Двойное нажатие отправляет одну версию', (t) async {
    final d = _Desk()..wait = Completer<void>();
    d.p!['status'] = 'draft';
    await d.show(t);
    await _tap(t, 'Направить руководителю');
    await _tap(t, 'Отправить заявление');
    await _tap(t, 'Отправляем…');
    expect(d.calls.single, ('purchases.submit', d.calls.single.$2, 11, 3));
    d.wait!.complete();
    await t.pumpAndSettle();
  });
  testWidgets('№81 Директор меняет строки с обязательной причиной', (t) async {
    final d = _Desk()..who = 9;
    await d.show(t, scale: 1.3);
    await _tap(t, d.approve);
    await _tap(t, 'Источник выдачи');
    await _tap(t, 'Касса участка');
    await _tap(t, 'Уточнить позиции');
    await _type(t, 'Количество', '3');
    final changed = 'Согласовать ${formatMoney(90000)}';
    await _tap(t, changed);
    expect(d.calls, isEmpty);
    await _type(t, 'Причина или резолюция', 'Одна лампа в запасе');
    await _tap(t, changed);
    expect(d.calls.single.$2['items'].single['qty'], 3);
    expect(d.calls.single.$2['limit_cents'], 90000);
    expect(d.calls.single.$2['account_id'], 2);
  });
  testWidgets('№82 Доработка требует причины и сохраняет текст при отказе', (
    t,
  ) async {
    final d = _Desk()
      ..who = 9
      ..refusal = 'Версия изменилась';
    await d.show(t);
    await _tap(t, 'Вернуть на доработку');
    await _tap(t, 'Вернуть на доработку');
    expect(d.calls, isEmpty);
    await _type(t, 'Причина решения', 'Уточните марку');
    await _tap(t, 'Вернуть на доработку');
    expect(find.text('Версия изменилась'), findsOneWidget);
    expect(find.text('Уточните марку'), findsOneWidget);
    expect(d.calls.single.$1, 'purchases.return');
  });
  testWidgets('№83 Автор и получатель не видят кнопки согласования', (t) async {
    final d = _Desk();
    await d.show(t);
    expect(find.text(d.approve), findsNothing);
    expect(find.textContaining('другой согласующий'), findsOneWidget);
  });
  testWidgets('№83 Полномочие замещения просрочено', (t) async {
    final d = _Desk()..who = 9;
    d.p!['panels']['purchases']['can_approve'] = false;
    await d.show(t);
    expect(find.text(d.approve), findsNothing);
    expect(find.textContaining('Проверьте срок'), findsOneWidget);
  });
  testWidgets('№84 Остаток бюджета и запрет исключения при строгой политике', (
    t,
  ) async {
    final d = _Desk()..who = 9;
    d.p!['panels']['purchases'].addAll({
      'can_exceed': true,
      'budget_rule': 'block',
      'budgets': [
        {
          'id': 1,
          'version': 2,
          'house_id': 3,
          'house_name': 'Мира, 7',
          'article': 'Свет',
          'available_cents': 100000,
        },
      ],
    });
    await d.show(t, dark: true, scale: 1.8);
    await _tap(t, d.approve);
    expect(find.textContaining('Превышение недоступно'), findsOneWidget);
    expect(find.textContaining(formatMoney(100000)), findsOneWidget);
    expect(find.text('Решение о превышении'), findsNothing);
  });
  testWidgets('№85 Отказ из-за версии не повторяет команду', (t) async {
    final d = _Desk()
      ..who = 9
      ..refusal = 'Обновите заявку';
    await d.show(t);
    await _tap(t, 'Отказать');
    await _type(t, 'Причина решения', 'Есть на складе');
    await _tap(t, 'Отказать');
    expect(find.text('Обновите заявку'), findsOneWidget);
    expect(d.calls.single.$4, 3);
  });
  testWidgets('№86 Регистрация требует подпись и закрытый скан', (t) async {
    final d = _Desk()
      ..who = 9
      ..approved();
    await d.show(t);
    await _tap(t, 'Зарегистрировать подпись');
    await _tap(t, 'Зарегистрировать скан');
    expect(d.calls, isEmpty);
    await _type(t, 'Место хранения', 'Том 1');
    await _tap(t, 'Приложить подписанный скан');
    await _tap(t, 'Подтверждаю подпись и соответствие оригиналу');
    await _tap(t, 'Зарегистрировать скан');
    expect(d.calls.single.$1, 'purchases.sign');
    expect(d.calls.single.$2['file_id'], 63);
  });
  testWidgets('№86 Управление серией отдельно от создания заявок', (t) async {
    final d = _Desk()
      ..manager = true
      ..p = null;
    await d.show(t);
    expect(find.text('Новая заявка'), findsNothing);
    await _tap(t, 'Продолжить нумерацию');
    await _tap(t, 'Подтвердить серию');
    expect(d.calls, isEmpty);
    await _type(t, 'Последний номер', '122');
    await _type(t, 'Основание', 'Журнал');
    await _tap(t, 'Подтвердить серию');
    expect(d.calls.single.$1, 'purchases.numbering');
    expect(d.calls.single.$2, {
      'series': 'ПД',
      'last_number': 122,
      'reason': 'Журнал',
    });
  });
  testWidgets('№87 Свод включает только выбранные версии', (t) async {
    final d = _Desk()
      ..who = 9
      ..approved();
    d.p!['state'].remove('order');
    d.p!['state']['waiting_batch'] = true;
    await d.show(t);
    await _tap(t, 'Собрать сводный приказ');
    await _tap(t, 'ЗП-2 · Техник');
    await _tap(t, 'Выпустить один приказ');
    expect(d.calls.single.$1, 'purchases.batch');
    expect(d.calls.single.$2['others'], [
      {'purchase_id': 12, 'version': 4},
    ]);
  });
  testWidgets('№88 Получатель прикладывает личное заявление без приказа', (
    t,
  ) async {
    final d = _Desk()..approved();
    d.p!['state']['order']['kind'] = 'statement';
    await d.show(t, dark: true);
    expect(find.text('Зарегистрировать подпись'), findsNothing);
    await _tap(t, 'Приложить своё заявление');
    await _type(t, 'Место хранения', 'Том 2');
    await _tap(t, 'Приложить подписанный скан');
    await _tap(t, 'Подтверждаю подпись и соответствие оригиналу');
    await _tap(t, 'Передать на проверку');
    expect(d.calls.single.$1, 'purchases.acknowledge');
    expect(d.calls.single.$2['storage'], 'Том 2');
  });
}
