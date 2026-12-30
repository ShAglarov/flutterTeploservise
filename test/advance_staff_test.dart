import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/staff.dart';
import 'package:teploservice_flutter/finance/finance_api.dart' show formatMoney;

class _Api extends AdvanceApi {
  _Api() : super(Dio());
  AdvanceJson desk = {
    'today': '2026-03-20',
    'staff': [
      {'id': 4, 'name': 'Анна Петрова', 'buy': true, 'personal': true},
      {'id': 5, 'name': 'Руководитель', 'approve': true, 'personal': false},
      {'id': 6, 'name': 'Заместитель', 'approve': true, 'personal': false},
    ],
    'policy': {
      'version': 2,
      'director_id': 5,
      'deputy_id': 6,
      'delegated': true,
      'basis': 'Приказ № 77',
      'limit_cents': 120001,
      'starts_on': '2026-03-01',
      'ends_on': '2026-03-31',
      'mode': 'order',
      'accounting': 'commercial',
      'bank_enabled': true,
      'budget_rule': 'exception',
      'open_rule': 'warn',
      'overdue_rule': 'block',
      'report_days': 3,
      'return_days': 3,
      'check_days': 2,
      'approval_days': 1,
      'settlement_days': 2,
      'reminder_days': 1,
      'escalation_days': 2,
    },
    'accounts': [],
    'contracts': [
      {
        'id': 13,
        'user_id': 4,
        'kind': 'gph',
        'starts_on': '2026-03-01',
        'ends_on': '2026-03-31',
      },
    ],
  };
  final actions = <String>[];
  final bodies = <AdvanceJson>[];
  final opens = <int>[];
  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '/staff/desk') return desk;
    if (path != '/staff/person/4') {
      throw const AdvanceException('Нет доступа', statusCode: 403);
    }
    return <String, dynamic>{
      'id': 4,
      'name': 'Анна Петрова',
      'advance_cents': 12345,
      'reimbursement_cents': 800,
      'disputed_cents': 330,
      'payroll_cents': 8999,
      'purchases': [
        {
          'id': 9,
          'number': 'ЗП-9',
          'advance_cents': 12345,
          'reimbursement_cents': 0,
        },
      ],
    };
  }

  AdvanceScope scope(
    List<String> rights, {
    AdvanceJson? purchase,
    int uid = 4,
    int org = 1,
  }) => AdvanceScope(
    api: this,
    contextData: {'organization_id': org, 'user_id': uid, 'rights': rights},
    purchase: purchase,
    command: (action, body, {requestId, purchaseId, version}) async {
      actions.add(action);
      bodies.add(body);
      return {'result': {}};
    },
    refresh: () async {},
    open: (id) async {
      opens.add(id);
    },
    upload: (kind) async => kind == 'order' ? 77 : null,
  );
}

Future<void> _show(WidgetTester t, AdvanceScope s, {bool dark = false}) async {
  await t.pumpWidget(
    MaterialApp(
      theme: dark ? ThemeData.dark() : ThemeData.light(),
      home: Scaffold(
        body: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.45)),
          child: SingleChildScrollView(
            child: SizedBox(width: 320, child: StaffSection(scope: s)),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, String label) async {
  final target = find.text(label);
  await t.ensureVisible(target.last);
  await t.pumpAndSettle();
  await t.tap(target.last);
  await t.pumpAndSettle();
}

Future<void> _fill(WidgetTester t, String key, String text) async {
  final input = find.byKey(ValueKey(key));
  await t.ensureVisible(input);
  await t.enterText(input, text);
  await t.pumpAndSettle();
}

AdvanceJson _card({bool allowed = false, int version = 3}) => {
  'id': 8,
  'version': version,
  'author_id': 4,
  'buyer_id': 7,
  'panels': {
    'staff': {
      'can_approve': allowed,
      'can_except': true,
      'rule': 'exception',
      'approval_hint':
          'Проверьте назначение, подразделение, срок и сумму полномочий',
      'debts': {'open_cents': 100, 'overdue_cents': 97, 'count': 2},
    },
  },
};

void main() {
  late _Api api;
  setUp(() {
    api = _Api();
  });
  tearDown(() {
    api.close();
  });
  testWidgets('№83 Автор и заместитель вне лимита не могут разрешить выдачу', (
    t,
  ) async {
    await _show(
      t,
      api.scope(['advance.approve'], purchase: _card(allowed: true)),
    );
    expect(find.textContaining('Автор и получатель'), findsOneWidget);
    expect(find.text('Обосновать исключение'), findsNothing);
    await _show(t, api.scope(['advance.approve'], purchase: _card(), uid: 6));
    expect(find.textContaining('срок и сумму'), findsOneWidget);
    expect(find.text('Обосновать исключение'), findsNothing);
    expect(api.actions, isEmpty);
  });
  testWidgets(
    '№83 Политика сохраняет копейки, основание и сроки на узком экране',
    (t) async {
      await _show(t, api.scope(['advance.manage'], uid: 5));
      await _tap(t, 'Настроить правила');
      await _fill(t, 'amount', '1 200,02');
      await _fill(t, 'holidays', '2026-05-01, 2026-05-09');
      await _tap(t, 'Сохранить');
      expect(api.actions, ['staff.policy']);
      final body = api.bodies.single;
      expect(body['limit_cents'], 120002);
      expect(body['director_id'], 5);
      expect(body['deputy_id'], 6);
      expect(body['version'], 2);
      expect(body['basis'], 'Приказ № 77');
      expect(body['holidays'], ['2026-05-01', '2026-05-09']);
      expect(body['overdue_rule'], 'block');
      expect(body['report_days'], 3);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('№83 Только управляющий назначает полномочия по договору ГПХ', (
    t,
  ) async {
    await _show(t, api.scope(['advance.read'], uid: 5));
    expect(find.text('Настроить правила'), findsNothing);
    expect(find.text('Назначить полномочия'), findsNothing);
    await _show(t, api.scope(['advance.manage'], uid: 5));
    await _tap(t, 'Назначить полномочия');
    await _tap(t, 'Сотрудник');
    await _tap(t, 'Анна Петрова');
    await _fill(t, 'starts_on', '2026-03-20');
    await _fill(t, 'ends_on', '2026-03-30');
    await _fill(t, 'basis', 'Приказ № 45');
    await _fill(t, 'amount', '7000,03');
    await _tap(t, 'Сохранить');
    expect(api.actions, isEmpty);
    await _tap(t, 'Договор');
    await _tap(t, 'ГПХ № 13 · с 01.03.2026 до 31.03.2026');
    await _tap(t, 'Сохранить');
    expect(api.actions, ['staff.authority']);
    expect(api.bodies.single['contract_id'], 13);
    expect(api.bodies.single['limit_cents'], 700003);
  });
  testWidgets('№84 Для исключения нужны причина и актуальная версия заявки', (
    t,
  ) async {
    AdvanceScope scope(int v) => api.scope(
      ['advance.approve'],
      purchase: _card(allowed: true, version: v),
      uid: 5,
    );
    await _show(t, scope(1));
    await _tap(t, 'Обосновать исключение');
    await _tap(t, 'Разрешить исключение');
    expect(api.actions, isEmpty);
    await _fill(t, 'reason', 'Авария');
    await _show(t, scope(2));
    expect(find.textContaining('Данные изменились'), findsOneWidget);
    expect(find.text('Авария'), findsOneWidget);
    await _tap(t, 'Разрешить исключение');
    expect(api.actions, isEmpty);
    await _tap(t, 'Отмена');
    await _tap(t, 'Обосновать исключение');
    await _fill(t, 'reason', 'Срочное поручение');
    await _tap(t, 'Разрешить исключение');
    expect(api.actions, ['staff.exception']);
    expect(api.bodies.single, {'reason': 'Срочное поручение'});
  });
  testWidgets('№102 Раздельные остатки, спорная сумма и переход в заявку', (
    t,
  ) async {
    await _show(t, api.scope(['advance.account'], uid: 8), dark: true);
    await _tap(t, 'Анна Петрова');
    expect(
      find.text('Осталось под отчётом · ${formatMoney(12345)}'),
      findsOneWidget,
    );
    expect(find.text('К возмещению · ${formatMoney(800)}'), findsOneWidget);
    expect(find.text('На рассмотрении · ${formatMoney(330)}'), findsOneWidget);
    expect(
      find.text('Начисления к выплате · ${formatMoney(8999)}'),
      findsOneWidget,
    );
    await _tap(t, 'Заявка ЗП-9');
    expect(api.opens, [9]);
    await _show(t, api.scope(['advance.cash'], uid: 8));
    expect(find.textContaining('Анна'), findsNothing);
    expect(api.actions, isEmpty);
  });
  testWidgets('№102 Счёт выбирает сотрудник, смена доступа очищает ввод', (
    t,
  ) async {
    const number = '40817000000000002213';
    await _show(t, api.scope(['advance.buy']));
    await _tap(t, 'Выбрать счёт');
    await _fill(t, 'bank', 'Банк');
    await _fill(t, 'account', number);
    await _fill(t, 'bic', '040000008');
    await _tap(t, 'Подтвердить выбор');
    expect(api.actions, isEmpty);
    await _tap(t, 'Выбираю этот счёт для переводов');
    await _tap(t, 'Подтвердить выбор');
    expect(api.actions, ['staff.account']);
    expect(api.bodies.single['account'], number);
    expect(find.text(number), findsNothing);
    await _tap(t, 'Выбрать счёт');
    await _fill(t, 'account', number);
    await _show(t, api.scope(['advance.bank'], org: 2, uid: 7));
    expect(find.text(number), findsNothing);
    expect(find.text('Подтвердить выбор'), findsNothing);
  });
  testWidgets('№102 Бухгалтер сверяет по документу без автозаполнения счёта', (
    t,
  ) async {
    api.desk['accounts'] = [
      {
        'user_id': 4,
        'version': 3,
        'mask': '•••• 2213',
        'status': 'pending',
        'can_verify': true,
      },
    ];
    await _show(t, api.scope(['advance.account'], uid: 6));
    expect(find.textContaining('•••• 2213'), findsOneWidget);
    await _tap(t, 'Сверить по документу');
    await _fill(t, 'account', '40817000000000002213');
    await _fill(t, 'bic', '04');
    await _tap(t, 'Проверены документ и получатель');
    await _tap(t, 'Подтвердить сверку');
    expect(api.actions, isEmpty);
    await _fill(t, 'bic', '040000008');
    await _tap(t, 'Подтвердить сверку');
    expect(api.actions, ['staff.verify']);
    expect(api.bodies.single['user_id'], 4);
    expect(api.bodies.single['version'], 3);
    expect(api.bodies.single.containsKey('bank'), isFalse);
  });

  testWidgets('№83 Решение по выдаче руководителю требует документа и сверки', (
    t,
  ) async {
    final p = <String, dynamic>{
      'id': 55,
      'author_id': 4,
      'buyer_id': 5,
      'version': 4,
      'panels': {
        'staff': {
          'nominees': [
            {'id': 6, 'name': 'Уполномоченный'},
          ],
        },
      },
    };
    await _show(t, api.scope(['advance.account'], purchase: p, uid: 8));
    await _tap(t, 'Проверить решение');
    await _tap(t, 'Согласующий');
    await _tap(t, 'Уполномоченный');
    await _fill(t, 'basis', 'Протокол № 23');
    await _fill(t, 'ends_on', '2026-03-31');
    await _tap(t, 'Подтвердить решение');
    expect(api.actions, isEmpty);
    await _tap(t, 'Прикрепить решение');
    await _tap(t, 'Подтвердить решение');
    expect(api.actions, isEmpty);
    await _tap(t, 'Проверены подпись, получатель и сумма');
    await _tap(t, 'Подтвердить решение');
    expect(api.actions, ['staff.resolution']);
    expect(api.bodies.single['file_id'], 77);
    expect(api.bodies.single['user_id'], 6);
  });
}
