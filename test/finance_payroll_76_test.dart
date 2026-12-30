import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/payroll/payments.dart';
import 'package:teploservice_flutter/finance/payroll/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

import 'finance_payroll_sync_fake.dart';

typedef _Map = Map<String, dynamic>;
const _path = '/payroll/contracts/8/obligations';

class _Access extends PermissionStateNotifier {
  _Access(this.roles);
  final Set<String> roles;
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {for (final p in roles) p: true},
  );
}

class _Api extends FinanceApi {
  _Api() : super(Dio());
  final sync = PayrollSyncFake();
  final calls = <(String, _Map)>[];
  final reads = <String>[];
  int contractVersion = 3;
  bool confirmed = true;
  int paid = 0;
  @override
  Future<dynamic> get(String path, {_Map? query}) async {
    reads.add(path);
    if (path == '/payroll/cards') {
      return {
        'today': '2024-07-01',
        'contracts': <_Map>[
          {
            'id': 8,
            'version': contractVersion,
            'number': 'Т-66',
            'name': 'Орлова',
            'user_id': 42,
            'kind': 'staff',
            'starts_on': '2024-06-01',
            'tracking_from': '2024-06-01',
            'direction': 'uk',
            'debt_cents': 4000000,
            'available_cents': 4000000,
            'reserved_cents': 0,
            'opening_cents': 0,
            'overdue_cents': 0,
            'paid_cents': 2000000,
            'overpaid_cents': 0,
            'advance_cents': 0,
            'expected_cents': 0,
            'terms': [
              {
                'effective_on': '2024-06-01',
                'gross_cents': 7000000,
                'source': 'Документ',
              },
            ],
          },
        ],
      };
    }
    if (path == '/payroll/payments') return <_Map>[];
    if (path == '/payroll/obligations/by-entry/45') {
      return <_Map>[
        {
          'kind': 'obligation',
          'number': 'Т-66',
          'month': '2024-06-01',
          'revision': 1,
          'basis': 'Табель № 66',
          'line': {
            'label': 'Удержание',
            'recipient': 'Закрытый фонд',
            'due_on': '2024-07-05',
            'amount_cents': 1000000,
          },
          'occurred_on': '2024-07-01',
          'document': 'Б-66',
          'amount_cents': 750001,
        },
      ];
    }
    if (path != _path) throw StateError(path);
    final rows = <_Map>[
      if (confirmed) ...[
        {
          'id': 6,
          'version': 5,
          'kind': 'withholding',
          'label': 'Удержание',
          'recipient': 'Получатель',
          'due_on': '2024-07-05',
          'amount_cents': 1000000,
          'paid_cents': paid,
          'remaining_cents': 1000000 - paid,
          'facts': <_Map>[
            if (paid > 0)
              {
                'id': 24,
                'occurred_on': '2024-07-01',
                'amount_cents': paid,
                'account_id': 9,
                'account': 'Расчётный',
                'entry_id': 45,
                'revision': 1,
                'document': 'Б-66',
                'refundable_cents': paid,
                'candidate_ids': [27],
              },
          ],
        },
        {
          'id': 7,
          'version': 1,
          'kind': 'contribution',
          'label': 'Взнос',
          'recipient': 'Фонд',
          'due_on': '2024-07-20',
          'amount_cents': 1500000,
          'paid_cents': 0,
          'remaining_cents': 1500000,
          'rate': 'По документу',
          'facts': <_Map>[],
        },
      ],
    ];
    return {
      'contract_version': contractVersion,
      'today': '2024-07-01',
      'reconcile': true,
      'journal': true,
      'accounts': <_Map>[
        {'id': 9, 'name': 'Расчётный'},
      ],
      'months': <_Map>[
        {
          'month': '2024-06-01',
          'revision': confirmed ? 1 : 0,
          'basis': confirmed ? 'Табель № 66' : '',
          'net_cents': 6000000,
          'exact': true,
          'deductions': {'Удержание': 1000000},
          'accruals': <_Map>[
            {
              'part': 'final',
              'basis': 'Табель',
              'accrued_on': '2024-06-30',
              'net_cents': 6000000,
            },
          ],
          'required_cents': 8500000,
          'remaining_cents': 6500000 - paid,
          'other_remaining_cents': 2500000 - paid,
          'employee_remaining_cents': 4000000,
          'contribution_cents': 1500000,
          'withholding_cents': 1000000,
          'rows': rows,
          'history': <_Map>[
            if (confirmed)
              {
                'revision': 1,
                'confirmed_on': '2024-07-01',
                'statement': {
                  'basis': 'Табель № 66',
                  'gross_cents': 7000000,
                  'rows': rows,
                },
                'sources': {'net_cents': 6000000},
              },
          ],
        },
      ],
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    final body = data! as _Map;
    calls.add((path, body));
    if (path == _path) {
      confirmed = true;
      return {'revision': 1};
    }
    if (path != '/payroll/obligations/6/payments') throw StateError(path);
    final amount = body['amount_cents'] as int;
    paid += body.containsKey('refund_of_id') ? -amount : amount;
    return {'entry_id': 45};
  }
}

Future<void> _tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

Future<void> _enter(WidgetTester t, String key, String text) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.enterText(f, text);
  await t.pumpAndSettle();
}

Future<_Api> _open(
  WidgetTester t, {
  bool confirmed = true,
  bool journal = false,
  bool narrow = false,
  Set<String> roles = const {'payroll.manage', 'payroll.pay'},
}) async {
  t.view.physicalSize = narrow ? const Size(340, 750) : const Size(820, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = _Api()..confirmed = confirmed;
  bindFinanceSync(api, api.sync);
  addTearDown(api.sync.dispose);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWith(() => _Access(roles)),
      ],
      child: MaterialApp(
        theme: narrow ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(narrow ? 1.65 : 1)),
          child: child!,
        ),
        home: journal
            ? const PayrollPaymentsScreen(entryId: 45, readOnly: true)
            : const PayrollScreen(userId: 42),
      ),
    ),
  );
  await t.pumpAndSettle();
  if (!journal &&
      (roles.contains('payroll.manage') || roles.contains('payroll.read'))) {
    final link = find.text('Удержания и взносы');
    if (narrow) {
      await t.dragUntilVisible(
        link,
        find.byType(ListView).first,
        const Offset(0, -340),
      );
    }
    await _tap(t, link);
  }
  return api;
}

void main() {
  testWidgets(
    '№66 · из журнала видны исходная версия и сумма платежа без повторной выдачи',
    (t) async {
      final api = await _open(
        t,
        roles: {'payroll.read', 'finance.read'},
        journal: true,
      );
      expect(api.reads, [
        '/payroll/payments',
        '/payroll/obligations/by-entry/45',
      ]);
      expect(find.text('Удержание · Закрытый фонд'), findsOneWidget);
      expect(find.textContaining('версия 1'), findsOneWidget);
      expect(find.textContaining(formatMoney(750001)), findsOneWidget);
      expect(find.text('Записать оплату'), findsNothing);
      expect(api.calls, isEmpty);
    },
  );
  testWidgets(
    '№66 · подтверждение готовых сумм и сроков без вычисления ставки',
    (t) async {
      final api = await _open(t, confirmed: false);
      await _tap(t, find.text('Заполнить реестр'));
      await _enter(t, 'basis', 'Табель № 66');
      await _enter(t, 'recipient_0', 'Получатель');
      await _tap(t, find.text('Проверить реестр'));
      expect(find.textContaining('Укажите срок перечисления'), findsOneWidget);
      expect(api.calls, isEmpty);
      await _tap(t, find.text('Срок перечисления · Не задано'));
      await _tap(t, find.text('OK'));
      await _tap(t, find.text('Добавить взнос'));
      await _enter(t, 'label_1', 'Взнос');
      await _enter(t, 'recipient_1', 'Фонд');
      await _enter(t, 'amount_1', '15000');
      await _enter(t, 'rate_1', 'По документу');
      await _tap(t, find.text('Срок перечисления · Не задано'));
      await _tap(t, find.text('OK'));
      expect(find.text(formatMoney(8500000)), findsOneWidget);
      await _tap(t, find.text('Проверить реестр'));
      expect(api.calls, isEmpty);
      await _tap(t, find.text('Подтвердить реестр'));
      final (path, body) = api.calls.single;
      expect(path, _path);
      expect(body['gross_cents'], 7000000);
      expect(body['revision'], 1);
      expect(body['rows'][0]['amount_cents'], 1000000);
      expect(body['rows'][1]['amount_cents'], 1500000);
      expect(body['rows'][1]['rate'], 'По документу');
      expect(find.text(formatMoney(6500000)), findsOneWidget);
      expect(find.text(formatMoney(4000000)), findsOneWidget);
      expect(find.text(formatMoney(2500000)), findsOneWidget);
    },
  );

  testWidgets(
    '№66 · частичный платёж и возврат привязаны к выписке и исходной оплате',
    (t) async {
      final api = await _open(t);
      await _tap(t, find.text('Записать оплату').first);
      await _enter(t, 'amount', '7500,01');
      await _enter(t, 'reference', 'Б-66');
      await _enter(t, 'candidate', '27');
      await _tap(t, find.text('Сверить с выпиской'));
      expect(api.calls, isEmpty);
      await _tap(t, find.text('Банк исполнил платёж'));
      final body = api.calls.single.$2;
      expect(body['candidate_id'], 27);
      expect(body['amount_cents'], 750001);
      expect(body['version'], 5);
      expect(body['account_id'], 9);
      expect(find.text('Выписка · строки 27'), findsOneWidget);
      await _tap(t, find.text('Записать возврат'));
      await _enter(t, 'reference', 'В-66');
      await _enter(t, 'amount', '100');
      await _tap(t, find.text('Сверить с выпиской'));
      await _tap(t, find.text('Возврат подтверждён'));
      expect(api.calls.last.$2['refund_of_id'], 24);
      expect(api.calls.last.$2['amount_cents'], 10000);
      expect(api.calls.last.$2['request_key'], isNot(body['request_key']));
      expect(api.paid, 740001);
    },
  );

  testWidgets('№66 · офлайн и новая версия сохраняют ввод без отправки', (
    t,
  ) async {
    final api = await _open(t);
    await _tap(t, find.text('Новая версия реестра'));
    await _enter(t, 'basis', 'Основание поправки');
    api.sync.update(offline: true);
    await t.pumpAndSettle();
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Проверить реестр'),
          )
          .onPressed,
      isNull,
    );
    api.contractVersion++;
    api.sync.update(offline: false);
    api.sync.changed();
    await t.pumpAndSettle();
    expect(find.text('Основание поправки'), findsOneWidget);
    expect(find.text('Требуется сверка'), findsOneWidget);
    expect(api.calls, isEmpty);
    api.sync.update(denied: true);
    await t.pumpAndSettle();
    expect(find.text('Основание поправки', skipOffstage: false), findsNothing);
  });
  testWidgets(
    '№66 · просмотр на узком экране не даёт прав оплаты и изменений',
    (t) async {
      await _open(t, roles: {'payroll.read'}, narrow: true);
      await t.dragUntilVisible(
        find.text('Версии и основания'),
        find.byType(ListView).first,
        const Offset(0, -310),
      );
      await _tap(t, find.text('Версии и основания'));
      expect(find.textContaining('Версия 1 · 01.07.2024'), findsOneWidget);
      expect(find.text('Новая версия реестра'), findsNothing);
      await t.dragUntilVisible(
        find.text('Фонд'),
        find.byType(ListView).first,
        const Offset(0, -310),
      );
      expect(find.text('Записать оплату'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('№66 · право выдачи не раскрывает реестр удержаний', (t) async {
    final api = await _open(t, roles: {'payroll.pay'});
    expect(find.text('Удержания и взносы'), findsNothing);
    expect(api.reads, ['/payroll/cards']);
  });
}
