import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/payroll/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'finance_payroll_sync_fake.dart';
import 'offline/fake_adapter.dart';

const _base = '/api/v1/finance';
const _cards = '$_base/payroll/cards';
const _person = {'id': 42, 'name': 'Елена Иванова', 'position': 'Мастер'};
const _month = '2024-02-01';

class _Rights extends PermissionStateNotifier {
  _Rights(this.permissions);
  final List<String> permissions;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isAdmin: true,
    isLoaded: true,
    permissions: {for (final p in permissions) p: true},
  );

  void revoke() =>
      state = const PermissionSnapshot(isAdmin: true, isLoaded: true);
}

Map<String, dynamic> _contract({bool act = false}) => {
  'id': 7,
  'user_id': 42,
  'name': _person['name'],
  'position': _person['position'],
  'number': 'Т-82',
  'kind': act ? 'gph' : 'staff',
  'workplace': 'Участок 2',
  'subject': act ? 'Диагностика' : '',
  'direction': 'uk',
  'accountant_id': 1,
  'starts_on': _month,
  'tracking_from': _month,
  'version': 3,
  'debt_cents': 600000,
  'overdue_cents': 600000,
  'reserved_cents': 200000,
  'paid_cents': 2000000,
  'available_cents': 400000,
  'opening_cents': 0,
  'expected_cents': 2500000,
  'overpaid_cents': 0,
  'advance_cents': 0,
  'terms': [
    {
      'effective_on': _month,
      'gross_cents': 8000000,
      'source': 'Табель',
      'first_end_day': 15,
      'first_pay_day': 25,
      'final_pay_day': 10,
      'due_days': 5,
    },
  ],
  'forecast': [
    if (!act)
      {
        'part': 'final',
        'starts_on': '2024-03-16',
        'ends_on': '2024-03-31',
        'accrued_on': '2024-03-31',
        'due_on': '2024-04-10',
        'expected_cents': 8000000,
        'reason': 'Нужен подтверждённый расчёт',
        'gross_only': true,
      },
  ],
  'periods': [
    {
      'id': 8,
      'version': 4,
      'month': _month,
      'part': act ? 'act' : 'final',
      'starts_on': act ? _month : '2024-02-16',
      'ends_on': '2024-02-29',
      'accrued_on': '2024-02-29',
      'due_on': act ? null : '2024-03-07',
      'status': 'waiting',
      'remaining_cents': 2500000,
      'reason': 'Нужна проверка',
      'documents': [
        if (act) {'id': 73, 'filename': 'Акт.pdf'},
      ],
    },
  ],
  'accruals': [
    if (!act)
      {
        'id': 9,
        'month': _month,
        'part': 'first',
        'net_cents': 2600000,
        'paid_cents': 2000000,
        'reserved_cents': 200000,
        'basis': 'Табель № 1',
        'accrued_on': '2024-02-15',
        'due_on': '2024-02-22',
      },
  ],
};

Future<({FakeAdapter adapter, _Rights rights})> _show(
  WidgetTester tester, {
  List<String> permissions = const ['payroll.manage'],
  int? userId = 42,
  bool act = false,
  bool empty = false,
  bool large = false,
  List<Map<String, dynamic>>? contracts,
  PayrollSyncFake? sync,
  Map<String, dynamic>? lastRun,
}) async {
  final adapter = FakeAdapter();
  adapter.on(
    'GET',
    _cards,
    (_) => FakeReply(200, {
      'today': '2024-03-11',
      'contracts': contracts ?? [if (!empty) _contract(act: act)],
      'unconfigured': [if (empty) _person],
      'last_run': lastRun ?? <String, dynamic>{},
    }),
  );
  adapter.on('GET', '$_base/accounts', (_) => const FakeReply(200, []));
  adapter.on(
    'GET',
    '$_base/payroll/accountants',
    (_) => const FakeReply(200, {
      'eligible': [
        {'id': 77, 'name': 'Анна Орлова', 'position': 'Бухгалтер'},
      ],
      'sources': [
        {
          'id': 19,
          'name': 'Нина Орлова',
          'position': 'Бухгалтер',
          'disabled': true,
          'count': 126,
          'token': 'revision-4',
        },
      ],
    }),
  );
  adapter.on(
    'GET',
    '$_base/context',
    (_) => const FakeReply(200, {
      'organization_id': 1,
      'timezone': 'Europe/Moscow',
    }),
  );
  final rights = _Rights(permissions);
  // Large payroll snapshots otherwise decode in a separate isolate outside
  // the widget test's simulated clock.
  final api = FinanceApi(fakeDio(adapter)..transformer = SyncTransformer());
  if (sync != null) bindFinanceSync(api, sync);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWith(() => rights),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(large ? 1.65 : 1)),
          child: child!,
        ),
        home: PayrollScreen(userId: userId),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (adapter: adapter, rights: rights);
}

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String key, String input) async {
  final field = find.byKey(ValueKey(key));
  await tester.ensureVisible(field);
  await tester.enterText(field, input);
  await tester.pumpAndSettle();
}

Map<String, dynamic> _openContract() => {
  ..._contract(act: true),
  'purchases': {'advance_cents': 120015, 'reimbursement_cents': 49067},
  'open_payments': [
    {
      'id': 112,
      'sheet_id': 3,
      'status': 'prepared',
      'amount_cents': 200000,
      'advance': false,
    },
    {
      'id': 113,
      'sheet_id': 4,
      'status': 'transit',
      'amount_cents': 70000,
      'advance': true,
    },
  ],
};

Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.byType(BackButton).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'live filters and status counters cover 126 contracts without replaying the run',
    (tester) async {
      final sync = PayrollSyncFake();
      addTearDown(sync.dispose);
      final contracts = List.generate(
        126,
        (index) => {
          ..._contract(),
          'id': index + 1,
          'user_id': index + 100,
          'name': 'Мастер ${index + 1}',
          'number': 'Д-${index + 1}',
        },
      );
      final lastRun = <String, dynamic>{
        'date': '2024-03-11',
        'checked': 126,
        'checked_ids': List.generate(126, (i) => i + 1),
        'automatic': 120,
        'automatic_ids': List.generate(120, (i) => i + 1),
        'waiting_act': 2,
        'waiting_act_ids': [121, 122],
        'waiting_calculation': 3,
        'waiting_calculation_ids': [123, 124, 125],
        'closed': 1,
        'closed_ids': [126],
      };
      final server = (await _show(
        tester,
        userId: null,
        sync: sync,
        contracts: contracts,
        lastRun: lastRun,
      )).adapter;
      expect(find.text('Проверено 126'), findsOneWidget);
      await _tap(tester, 'Ждут акта 2');
      await tester.enterText(find.byType(TextField), 'Мастер 12');
      await tester.pumpAndSettle();
      expect(find.text('Сотрудников найдено 2'), findsOneWidget);
      lastRun.addAll({
        'waiting_act': 1,
        'waiting_act_ids': [122],
        'waiting_calculation': 4,
        'waiting_calculation_ids': [121, 123, 124, 125],
      });
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('Ждут акта 1'), findsOneWidget);
      expect(find.text('Требуют расчёта 4'), findsOneWidget);
      expect(find.text('Мастер 12'), findsOneWidget);
      expect(find.text('Сотрудников найдено 1'), findsOneWidget);
      expect(find.text('Мастер 122 · № 221'), findsOneWidget);
      expect(server.calls, ['GET $_cards', 'GET $_cards']);
      sync.update(offline: true, pending: 2);
      await tester.pumpAndSettle();
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      expect(find.text('Без сети'), findsOneWidget);
      await _tap(tester, 'На проверке · 2');
      expect(sync.queueOpens, 1);
      await _tap(tester, 'Проверить пропущенные периоды');
      expect(server.calls, hasLength(2));
      sync.update(offline: false);
      server.on('POST', '$_base/payroll/run', (_) {
        sync.changed();
        return const FakeReply(200, {});
      });
      await _tap(tester, 'Проверить пропущенные периоды');
      expect(server.calls.where((v) => v.startsWith('POST')), hasLength(1));
      expect(server.calls.last, 'GET $_cards');
      final calls = server.calls.length;
      await tester.pump(const Duration(seconds: 4));
      expect(server.calls, hasLength(calls));
    },
  );

  testWidgets(
    'card updates in place and changed period cannot be signed from an open dialog',
    (tester) async {
      final sync = PayrollSyncFake();
      addTearDown(sync.dispose);
      final contract = _contract();
      final session = await _show(tester, sync: sync, contracts: [contract]);
      contract['debt_cents'] = 567893;
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text(formatMoney(567893)), findsWidgets);
      await _tap(tester, 'Подтвердить расчёт');
      await _enter(tester, 'basis', 'Сохранить основание 54');
      await _enter(tester, 'net_cents', '60000');
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Данные изменились'), findsNothing);
      await _tap(tester, 'Проверить начисление');
      contract['periods'][0]['version'] = 5;
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('Проверка начисления'), findsOneWidget);
      await _tap(tester, 'Подтвердить');
      expect(find.text('Сохранить основание 54'), findsOneWidget);
      expect(find.textContaining('Данные изменились'), findsOneWidget);
      expect(session.adapter.calls.where((v) => v.startsWith('POST')), isEmpty);
      sync.update(denied: true);
      await tester.pumpAndSettle();
      expect(
        find.text('Сохранить основание 54', skipOffstage: false),
        findsNothing,
      );
      expect(find.textContaining('Доступ изменился'), findsOneWidget);
    },
  );

  testWidgets(
    'report catches up after closing the calendar and blocks offline export',
    (tester) async {
      tester.view.physicalSize = const Size(340, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final sync = PayrollSyncFake();
      addTearDown(sync.dispose);
      final server = (await _show(
        tester,
        sync: sync,
        large: true,
        permissions: ['payroll.read', 'payroll.export'],
      )).adapter;
      var closing = 123456;
      const report = '$_base/payroll/report';
      server.on(
        'GET',
        report,
        (_) => FakeReply(200, {
          'rows': [],
          'totals': {
            'opening_cents': 1000000,
            'accrued_cents': 2000000,
            'adjustments_cents': 0,
            'paid_cents': 3000000 - closing,
            'returned_cents': 0,
            'closing_cents': closing,
          },
        }),
      );
      await _tap(tester, 'Персональный отчёт');
      await _tap(tester, 'С 01.03.2024');
      closing = 543210;
      sync.changed();
      await tester.pumpAndSettle();
      expect(server.calls.where((v) => v == 'GET $report'), hasLength(1));
      Navigator.pop(tester.element(find.byType(DatePickerDialog)));
      await tester.pumpAndSettle();
      expect(find.text(formatMoney(closing)), findsOneWidget);
      expect(server.calls.where((v) => v == 'GET $report'), hasLength(2));
      expect(server.requests.last.queryParameters, {
        'from_date': '2024-03-01',
        'to_date': '2024-03-11',
        'user_id': 42,
      });
      sync.update(offline: true);
      await tester.pumpAndSettle();
      expect(find.text('Без сети'), findsOneWidget);
      await _tap(tester, 'Сохранить CSV');
      expect(server.calls, ['GET $_cards', 'GET $report', 'GET $report']);
    },
  );

  testWidgets(
    'only a real handoff change warns and refreshing preserves the reason',
    (tester) async {
      final sync = PayrollSyncFake();
      addTearDown(sync.dispose);
      final server = (await _show(tester, userId: null, sync: sync)).adapter;
      await _tap(tester, 'Передача договоров');
      await _enter(tester, 'reason', 'Передача участка 19');
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Данные изменились'), findsNothing);
      server.on(
        'GET',
        '$_base/payroll/accountants',
        (_) => const FakeReply(200, {
          'eligible': [
            {'id': 77, 'name': 'Анна Орлова'},
          ],
          'sources': [
            {
              'id': 19,
              'name': 'Нина Орлова',
              'count': 125,
              'disabled': true,
              'token': 'revision-5',
            },
          ],
        }),
      );
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Данные изменились'), findsOneWidget);
      await _tap(tester, 'Обновить список бухгалтеров');
      expect(find.text('Передача участка 19'), findsOneWidget);
      expect(find.text('Выбывший бухгалтер · всего 125'), findsOneWidget);
      expect(find.textContaining('Данные изменились'), findsNothing);
      expect(server.calls.where((v) => v.startsWith('POST')), isEmpty);
      expect(
        server.calls.where((v) => v.endsWith('/accountants')),
        hasLength(4),
      );
    },
  );

  testWidgets(
    'cached data cannot sign an act and a permission loss closes its dialog',
    (tester) async {
      final sync = PayrollSyncFake()..snapshotTime = DateTime(2024, 3, 10);
      addTearDown(sync.dispose);
      final server = (await _show(tester, sync: sync, act: true)).adapter;
      expect(find.textContaining('Сохранённые данные'), findsOneWidget);
      await _tap(tester, 'Принять этап');
      await _enter(tester, 'stage', '1');
      await _enter(tester, 'parties', 'Договор № Т-82');
      await _enter(tester, 'result', 'Диагностика');
      await _enter(tester, 'basis', 'Акт № 103');
      await _enter(tester, 'net_cents', '15500');
      await _tap(
        tester,
        'Проверены подписи, номер договора, период и сумма акта',
      );
      await _tap(tester, 'Проверить начисление');
      expect(find.text('Проверка начисления'), findsNothing);
      sync.snapshotTime = null;
      sync.update(offline: false);
      sync.changed();
      await tester.pumpAndSettle();
      await _tap(tester, 'Проверить начисление');
      expect(find.text('Проверка начисления'), findsOneWidget);
      server.on('GET', _cards, (_) => const FakeReply(404, {}));
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('Проверка начисления'), findsNothing);
      expect(find.text('Акт № 103', skipOffstage: false), findsNothing);
      expect(find.text('Форма больше недоступна'), findsOneWidget);
      expect(server.calls.where((v) => v.startsWith('POST')), isEmpty);
    },
  );

  testWidgets('admin without explicit rights never requests payroll', (
    tester,
  ) async {
    final session = await _show(tester, permissions: []);
    expect(find.text('Нет доступа к расчётам'), findsOneWidget);
    expect(session.adapter.calls, isEmpty);
  });

  testWidgets(
    'monthly final preview subtracts accrued first part, sends cumulative net',
    (tester) async {
      final session = await _show(tester);
      final server = session.adapter;
      expect(server.requests.single.queryParameters, {'user_id': 42});
      const path = '$_base/payroll/periods/8/confirm';
      server.on('POST', path, (_) => const FakeReply(200, {'id': 21}));
      await _tap(tester, 'Подтвердить расчёт');
      await _enter(tester, 'basis', 'Табель № 2');
      await _enter(tester, 'net_cents', '60 000,00');
      await _enter(tester, 'gross_cents', '70000');
      await _tap(tester, 'Добавить удержание');
      await _enter(tester, 'type_0', 'По ведомости');
      await _enter(tester, 'amount_0', '10000');
      await _tap(tester, 'Проверить начисление');
      expect(find.text('Начислить ${formatMoney(3400000)}'), findsOneWidget);
      expect(server.calls, ['GET $_cards']);
      await _tap(tester, 'Подтвердить');
      expect(server.calls, ['GET $_cards', 'POST $path', 'GET $_cards']);
      expect(server.requests[1].data, {
        'version': 4,
        'net_cents': 6000000,
        'gross_cents': 7000000,
        'deductions': {'По ведомости': 1000000},
        'basis': 'Табель № 2',
        'accrued_on': '2024-02-29',
        'due_on': '2024-03-07',
      });
    },
  );

  testWidgets(
    'unsigned act cannot be accepted and revocation dismisses open form',
    (tester) async {
      final session = await _show(tester, act: true);
      await _tap(tester, 'Принять этап');
      await _enter(tester, 'stage', '1');
      await _enter(tester, 'parties', 'Договор № Т-82');
      await _enter(tester, 'result', 'Диагностика выполнена');
      await _enter(tester, 'basis', 'Акт № 5');
      await _enter(tester, 'net_cents', '15000');
      await _tap(tester, 'Проверить начисление');
      expect(
        find.text('Проверьте и подтвердите подписи на акте'),
        findsOneWidget,
      );
      expect(session.adapter.calls, ['GET $_cards']);
      session.rights.revoke();
      await tester.pumpAndSettle();
      expect(find.text('Нет доступа к расчётам'), findsOneWidget);
      expect(find.text('Акт № 5', skipOffstage: false), findsNothing);
      expect(find.textContaining('Иванова', skipOffstage: false), findsNothing);
    },
  );

  testWidgets('new contract requires review before saving even on overlap', (
    tester,
  ) async {
    final session = await _show(tester, empty: true);
    final server = session.adapter;
    const path = '$_base/payroll/contracts';
    server.on(
      'POST',
      '$path/preview',
      (_) => const FakeReply(200, {
        'name': 'Елена Иванова',
        'overlap': true,
        'periods': [],
      }),
    );
    server.on('POST', path, (_) => const FakeReply(200, {'id': 21}));
    await _tap(tester, 'Настроить оплату');
    await _enter(tester, 'number', 'Т-149');
    await _enter(tester, 'workplace', 'Север');
    await _enter(tester, 'gross_cents', '85000,01');
    await _enter(tester, 'source', 'Табель');
    await _tap(tester, 'Проверить расчёт');
    expect(find.textContaining('уже есть договор'), findsOneWidget);
    expect(server.calls.last, 'POST $path/preview');
    final json = server.requests.last.data;
    expect(json['terms']['gross_cents'], 8500001);
    expect(json['terms']['net_cents'], isNull);
    expect(json['user_id'], 42);
    expect(json['accountant_id'], 77);
    expect(server.calls, isNot(contains('GET $_base/staff')));
    expect(
      find.text('Ответственный бухгалтер · Анна Орлова · № 77'),
      findsOneWidget,
    );
    await _tap(tester, 'Подтвердить условия');
    expect(server.calls.where((v) => v == 'POST $path'), hasLength(1));
    expect(server.requests[server.requests.length - 2].data, json);
  });

  testWidgets(
    'read-only report filters person, cannot change terms or export',
    (tester) async {
      final session = await _show(tester, permissions: ['payroll.read']);
      expect(find.text('Изменить условия'), findsNothing);
      expect(find.text('Подтвердить расчёт'), findsNothing);
      expect(find.text('Выплатить'), findsNothing);
      session.adapter.on(
        'GET',
        '$_base/payroll/report',
        (_) => const FakeReply(200, {
          'rows': [],
          'totals': {
            'opening_cents': 4000000,
            'accrued_cents': 6000000,
            'adjustments_cents': 0,
            'paid_cents': 7000000,
            'returned_cents': 0,
            'closing_cents': 3000000,
          },
        }),
      );
      await _tap(tester, 'Персональный отчёт');
      expect(find.text('Сохранить CSV'), findsNothing);
      expect(find.text(formatMoney(3000000)), findsOneWidget);
      expect(session.adapter.requests.last.queryParameters, {
        'user_id': 42,
        'from_date': '2024-03-01',
        'to_date': '2024-03-11',
      });
    },
  );

  testWidgets(
    'wide directory searches people and reports a clear empty state',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _show(tester, userId: null, large: true);
      expect(find.text('Штат № Т-82'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Петров');
      await tester.pumpAndSettle();
      expect(find.text('Нет подходящих сотрудников'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Т-82');
      await tester.pumpAndSettle();
      expect(find.text('Штат № Т-82'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'signed partial acceptance uses the exact act, period and server date',
    (tester) async {
      final session = await _show(tester, act: true);
      const path = '$_base/payroll/periods/8/confirm';
      session.adapter.on('POST', path, (_) => const FakeReply(200, {'id': 87}));
      await _tap(tester, 'Принять этап');
      await _enter(tester, 'stage', '1');
      await _enter(tester, 'parties', 'Договор № Т-82');
      await _enter(tester, 'result', 'Диагностика выполнена');
      await _tap(
        tester,
        'Проверены подписи, номер договора, период и сумма акта',
      );
      await _enter(tester, 'basis', 'Акт № 5');
      await _enter(tester, 'net_cents', '25000,01');
      await _tap(tester, 'Проверить начисление');
      expect(
        find.text('Сумма превышает непринятый остаток по договору'),
        findsOneWidget,
      );
      await _enter(tester, 'net_cents', '15000');
      await _tap(tester, 'Проверить начисление');
      expect(
        find.text('Останется к приёмке ${formatMoney(1000000)}'),
        findsOneWidget,
      );
      await _tap(tester, 'Подтвердить');
      expect(session.adapter.calls, [
        'GET $_cards',
        'POST $path',
        'GET $_cards',
      ]);
      expect(session.adapter.requests[1].data, {
        'version': 4,
        'stage': '1',
        'signed': true,
        'document_id': 73,
        'net_cents': 1500000,
        'accrued_on': '2024-03-11',
        'basis': 'Акт № 5',
        'deductions': <String, int>{},
        'parties': 'Договор № Т-82',
        'result': 'Диагностика выполнена',
      });
    },
  );

  testWidgets('pay-only rights do not show confidential history or report', (
    tester,
  ) async {
    await _show(tester, permissions: ['payroll.pay']);
    expect(find.text('История условий'), findsNothing);
    expect(find.text('Персональный отчёт'), findsNothing);
    expect(find.text('Выплатить'), findsOneWidget);
    expect(find.textContaining('Табель'), findsNothing);
  });

  testWidgets(
    'catch-up refreshes the directory and opens the matching contracts',
    (tester) async {
      final session = await _show(tester, userId: null);
      session.adapter.on(
        'POST',
        '$_base/payroll/run',
        (_) => const FakeReply(200, {}),
      );
      session.adapter.on(
        'GET',
        _cards,
        (_) => FakeReply(200, {
          'today': '2024-03-11',
          'contracts': [
            _contract(),
            {..._contract(), 'id': 8, 'user_id': 53, 'name': 'Елена Петрова'},
          ],
          'last_run': {
            'date': '2024-03-11',
            'checked': 2,
            'checked_ids': [7, 8],
            'waiting': 2,
            'waiting_ids': [7, 8],
            'waiting_act': 1,
            'waiting_act_ids': [8],
            'waiting_calculation': 1,
            'waiting_calculation_ids': [7],
            'automatic': 0,
            'automatic_ids': [],
            'closed': 0,
            'closed_ids': [],
          },
        }),
      );
      await _tap(tester, 'Проверить пропущенные периоды');
      expect(session.adapter.calls, [
        'GET $_cards',
        'POST $_base/payroll/run',
        'GET $_cards',
      ]);
      await _tap(tester, 'Ждут акта 1');
      expect(find.text('Сотрудников найдено 1'), findsOneWidget);
      expect(find.text('Елена Петрова · № 53'), findsOneWidget);
      expect(find.text('Елена Иванова · № 42'), findsNothing);
      await _tap(tester, 'Требуют расчёта 1');
      expect(find.text('Сотрудников найдено 1'), findsOneWidget);
      expect(find.text('Елена Иванова · № 42'), findsOneWidget);
      expect(find.text('Елена Петрова · № 53'), findsNothing);
      await _tap(tester, 'Елена Иванова · № 42');
      expect(find.text('Прогноз · в долг не включён'), findsOneWidget);
      expect(
        find.textContaining('До удержаний ${formatMoney(8000000)}'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a new finance session removes a pending confirmation and private values',
    (tester) async {
      final old = await _show(tester);
      await _tap(tester, 'Подтвердить расчёт');
      await _enter(tester, 'basis', 'Ведомость № 75');
      await _enter(tester, 'net_cents', '60000');
      await _tap(tester, 'Проверить начисление');
      expect(find.text('Проверка начисления'), findsOneWidget);
      final next = await _show(tester, empty: true);
      expect(old.adapter.calls, ['GET $_cards']);
      expect(next.adapter.calls, ['GET $_cards']);
      expect(find.text('Настроить оплату'), findsOneWidget);
      expect(
        find.textContaining('Ведомость № 75', skipOffstage: false),
        findsNothing,
      );
      expect(
        find.text('Проверка начисления', skipOffstage: false),
        findsNothing,
      );
      expect(find.text('Штат № Т-82', skipOffstage: false), findsNothing);
    },
  );

  testWidgets('the narrow phone layout supports a large accessibility font', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(340, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _show(tester, large: true);
    await tester.scrollUntilVisible(
      find.text('Штат № Т-82'),
      320,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await _tap(tester, 'Изменить условия');
    await _enter(tester, 'source', 'Соглашение № 12');
    expect(find.text('Проверить и сохранить'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a manager with no cards can transfer all contracts using the displayed snapshot',
    (tester) async {
      final session = await _show(tester, userId: null, empty: true);
      const path = '$_base/payroll/reassign';
      session.adapter.on(
        'POST',
        path,
        (_) => const FakeReply(200, {'count': 126}),
      );
      await _tap(tester, 'Передача договоров');
      expect(find.text('Выбывший бухгалтер · всего 126'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('to_19')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Анна Орлова · № 77').last);
      await tester.pumpAndSettle();
      await _enter(tester, 'reason', 'Распоряжение № 7');
      await _tap(tester, 'Проверить передачу');
      expect(find.text('От кого · Нина Орлова · № 19'), findsOneWidget);
      expect(find.text('Кому · Анна Орлова · № 77'), findsOneWidget);
      expect(
        find.textContaining('все договоры, включая завершённые'),
        findsOneWidget,
      );
      await _tap(tester, 'Назад');
      expect(session.adapter.calls, isNot(contains('POST $path')));
      await _tap(tester, 'Проверить передачу');
      await _tap(tester, 'Передать все договоры');
      expect(session.adapter.calls, [
        'GET $_cards',
        'GET $_base/payroll/accountants',
        'POST $path',
        'GET $_cards',
      ]);
      expect(session.adapter.requests[2].data, {
        'from_id': 19,
        'to_id': 77,
        'token': 'revision-4',
        'reason': 'Распоряжение № 7',
      });
      expect(find.text('Передано договоров · 126'), findsOneWidget);
    },
  );

  testWidgets('revoking access removes accountant transfer form and reason', (
    tester,
  ) async {
    final old = await _show(tester, userId: null, empty: true);
    await _tap(tester, 'Передача договоров');
    await _enter(tester, 'reason', 'Распоряжение № 8');
    old.rights.revoke();
    await tester.pumpAndSettle();
    expect(find.textContaining('Орлова', skipOffstage: false), findsNothing);
    expect(find.text('Распоряжение № 8', skipOffstage: false), findsNothing);
    expect(old.adapter.calls, [
      'GET $_cards',
      'GET $_base/payroll/accountants',
    ]);
  });

  testWidgets(
    'a current accountant cannot transfer to themselves and has to review stale data again',
    (tester) async {
      final session = await _show(tester, userId: null);
      final server = session.adapter;
      const directory = '$_base/payroll/accountants';
      const path = '$_base/payroll/reassign';
      server.on(
        'GET',
        directory,
        (_) => const FakeReply(200, {
          'eligible': [
            {'id': 8, 'name': 'Елена Иванова'},
            {'id': 9, 'name': 'Елена Иванова'},
          ],
          'sources': [
            {
              'id': 8,
              'name': 'Елена Иванова',
              'disabled': false,
              'count': 1,
              'token': 'v1',
            },
          ],
        }),
      );
      server.on(
        'POST',
        path,
        (_) => const FakeReply(409, {'detail': 'Список договоров изменился'}),
      );
      await _tap(tester, 'Передача договоров');
      expect(find.text('Ваши договоры · всего 1'), findsOneWidget);
      final successor = tester.widget<DropdownButtonFormField<int>>(
        find.byKey(const ValueKey('to_8')),
      );
      expect(successor.initialValue, isNull);
      await tester.tap(find.byKey(const ValueKey('to_8')));
      await tester.pumpAndSettle();
      expect(find.text('Елена Иванова · № 8'), findsOneWidget);
      await tester.tap(find.text('Елена Иванова · № 9').last);
      await tester.pumpAndSettle();
      await _enter(tester, 'reason', 'Новое назначение');
      await _tap(tester, 'Проверить передачу');
      await _tap(tester, 'Передать все договоры');
      expect(find.text('Список договоров изменился'), findsOneWidget);
      server.on(
        'GET',
        directory,
        (_) => const FakeReply(200, {'sources': [], 'eligible': []}),
      );
      await _tap(tester, 'Обновить список бухгалтеров');
      expect(find.textContaining('Договоров для передачи нет'), findsOneWidget);
      expect(server.calls.where((v) => v == 'POST $path'), hasLength(1));
    },
  );

  testWidgets(
    'a person has separate payroll, purchase advance and reimbursement amounts even across contracts',
    (tester) async {
      final first = _openContract();
      await _show(
        tester,
        contracts: [
          first,
          {
            ..._contract(),
            'id': 15,
            'number': 'Т-83',
            'overdue_cents': 0,
            'purchases': first['purchases'],
          },
        ],
      );
      expect(find.text('Подотчёт'), findsOneWidget);
      expect(find.text('К возмещению за покупки'), findsOneWidget);
      expect(find.text(formatMoney(120015)), findsOneWidget);
      expect(find.text(formatMoney(49067)), findsOneWidget);
      expect(find.text(formatMoney(1200000)), findsOneWidget);
      expect(find.text(formatMoney(1200000 - 120015 + 49067)), findsNothing);
      await _show(tester);
      expect(find.text('Подотчёт'), findsNothing);
    },
  );

  testWidgets(
    'pay-only rights cannot reveal purchase balances or open act/payment details',
    (tester) async {
      await _show(
        tester,
        permissions: ['payroll.pay'],
        contracts: [_openContract()],
      );
      expect(find.text('Подотчёт'), findsNothing);
      expect(find.text('К возмещению за покупки'), findsNothing);
      expect(find.text('Приёмка ГПХ · 02.2024'), findsNothing);
      expect(find.textContaining('Выплата № 112'), findsNothing);
    },
  );

  testWidgets(
    'a terminated contract keeps pending stages readable without granting acceptance',
    (tester) async {
      final card = _openContract();
      final period = card['periods'].first as Map<String, dynamic>;
      card['ends_on'] = '2024-02-29';
      card['periods'] = [
        {...period, 'status': 'partial'},
        {...period, 'status': 'closed', 'id': 17, 'month': '2024-01-01'},
        {...period, 'status': 'declined', 'id': 18, 'month': '2023-12-01'},
        {...period, 'status': 'confirmed', 'id': 19, 'month': '2023-11-01'},
      ];
      await _show(tester, permissions: ['payroll.read'], contracts: [card]);
      expect(find.text('Окончательный расчёт'), findsOneWidget);
      expect(find.text('Приёмка ГПХ · 01.2024'), findsOneWidget);
      expect(find.text('Приёмка ГПХ · 12.2023'), findsNothing);
      expect(find.text('Приёмка ГПХ · 11.2023'), findsNothing);
      await _tap(tester, 'Приёмка ГПХ · 02.2024');
      expect(find.text('Приёмка ГПХ'), findsOneWidget);
      expect(find.text('Акт.pdf'), findsOneWidget);
      expect(find.text('Принять этап'), findsNothing);
      expect(find.text('Отказаться от приёмки остатка'), findsNothing);
    },
  );

  testWidgets(
    'final settlement links to a payment and an act then refreshes the contract before confirmation',
    (tester) async {
      final contract = _openContract();
      final session = await _show(tester, contracts: [contract]);
      final server = session.adapter;
      server.on(
        'GET',
        '$_base/payroll/payments',
        (_) => const FakeReply(200, []),
      );
      server.on(
        'POST',
        '$_base/payroll/contracts/7/end',
        (_) => const FakeReply(200, {'id': 7}),
      );
      await tester.scrollUntilVisible(
        find.text('Завершить договор'),
        320,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(tester, 'Завершить договор');
      expect(find.text('Окончательный расчёт'), findsOneWidget);
      expect(find.text('Выплата № 112 · ведомость № 3'), findsOneWidget);
      expect(
        find.text('Предоплата · В пути · ${formatMoney(70000)}'),
        findsOneWidget,
      );
      await _enter(tester, 'reason', 'Договор исполнен');
      await _tap(tester, 'Выплата № 112 · ведомость № 3');
      expect(server.requests.last.queryParameters, {'payment_id': 112});
      contract['open_payments'] = [];
      contract['version'] = 5;
      await _back(tester);
      expect(find.textContaining('Выплата № 112'), findsNothing);
      expect(find.text('Договор исполнен'), findsOneWidget);
      await _tap(tester, 'Приёмка ГПХ · 02.2024');
      await _tap(tester, 'Принять этап');
      expect(find.text('Приёмка результата'), findsOneWidget);
      await _back(tester);
      await _back(tester);
      expect(find.text('Договор исполнен'), findsOneWidget);
      expect(server.calls.where((v) => v.startsWith('POST')), isEmpty);
      await _tap(tester, 'Проверить и сохранить');
      await _tap(tester, 'Сохранить');
      final post = server.requests.singleWhere((r) => r.method == 'POST');
      expect(post.data, {
        'version': 5,
        'ends_on': '2024-03-11',
        'reason': 'Договор исполнен',
      });
    },
  );

  testWidgets(
    'a restricted response prevents stale manager access to final settlement',
    (tester) async {
      final contract = _contract();
      contract['ends_on'] = '2024-12-31';
      await _show(tester, contracts: [contract]);
      expect(find.text('Окончательный расчёт'), findsNothing);
      contract.remove('terms');
      contract.remove('periods');
      contract.remove('starts_on');
      await _tap(tester, 'Завершить договор');
      expect(find.text('Договор недоступен'), findsOneWidget);
      expect(find.text('Проверить и сохранить'), findsNothing);
      await _back(tester);
      expect(find.text('Карточка недоступна'), findsOneWidget);
      expect(find.text('Завершить договор'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
