import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/cash.dart';
import 'package:teploservice_flutter/finance/finance_api.dart'
    show financeError, formatMoney;
import 'package:teploservice_flutter/utils/app_theme.dart';

const _today = '2026-12-30';
const _account = {
  'account_id': 30,
  'name': 'Главная касса',
  'shift_id': 87,
  'shift_status': 'mine',
  'physical_cents': 500000,
  'eligible_cents': 210000,
  'available_cents': 120000,
  'sources': {
    'bank': 200000,
    'revenue': 10000,
    'agent': 210000,
    'returned': 80000,
    'unknown': 0,
  },
  'policy': {'mode': 'pulse', 'limit_cents': null, 'complete': false},
};
const _rko = {
  'id': 'immutable',
  'status': 'prepared',
  'date': _today,
  'series': 'РКО',
  'kind': 'issue',
  'account_id': 30,
  'shift_id': 87,
  'cashier_id': 17,
  'cashier_name': 'Петрова Анна',
  'number': '2026-000001',
  'amount_cents': 120000,
  'basis': 'Приказ № 1',
};
const _checks = [
  'identity_checked',
  'signatures_checked',
  'amount_checked',
  'attachments_checked',
  'recipient_signed',
  'handed',
  'cashier_signed',
];

class _Api extends AdvanceApi {
  _Api() : super(Dio());
  final entries = <AdvanceJson>[];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    return switch (path) {
      '/cash/desk' => {
        'accounts': [_account],
        'today': _today,
        'queue': [
          {
            'id': 9,
            'number': '100',
            'buyer_name': 'Петров Иван',
            'kind': 'issue',
            'amount_cents': 120000,
            'ready': true,
          },
        ],
      },
      '/cash/book' => {
        'day': _today,
        'complete': false,
        'title': 'Выписка по подотчёту',
        'income_cents': 0,
        'expense_cents': 120000,
        'opening_cents': 620000,
        'closing_cents': 500000,
        'discrepancies': ['Остались неисполненные ордера.'],
        'orders': [_rko],
        'entries': entries,
      },
      _ => throw StateError(path),
    };
  }
}

class _Flow {
  final api = _Api();
  final actions = <(String, AdvanceJson)>[];
  int? opened;
  int refreshes = 0;
  bool uncertain = false;
  bool cashier = true;
  bool self = false;
  bool accountant = false;
  final scans = <int?>[];
  String? rejection;
  final panel = <String, dynamic>{
    'accounts': [_account],
    'issue_cents': 120000,
  };
  final state = <String, dynamic>{
    'method': 'cash',
    'issue_due': _today,
    'ready': true,
    'issued_cents': 0,
    'reserved_cents': 120000,
    'order': {'number': '1', 'date': _today, 'status': 'signed'},
  };
  AdvanceScope scope({bool desk = false}) => AdvanceScope(
    api: api,
    contextData: {
      'today': _today,
      'user_id': 17,
      'organization_id': 3,
      'rights': [
        cashier ? 'advance.cash' : 'advance.buy',
        if (accountant) 'advance.account',
      ],
    },
    purchase: desk
        ? null
        : {
            'id': 9,
            'version': 4,
            'buyer_id': self ? 17 : 5,
            'author_id': 5,
            'status': 'approved',
            'account_id': 30,
            'limit_cents': 120000,
            'decision': {'buyer_name': 'Петров Иван'},
            'panels': {'cash': panel},
            'state': state,
          },
    refresh: () async {
      refreshes++;
    },
    open: (id) async {
      opened = id;
    },
    upload: (kind) async {
      expect(kind, 'cash');
      return scans.isEmpty ? 36 : scans.removeAt(0);
    },
    command: (action, body, {requestId, purchaseId, version}) async {
      expect(requestId, isNotEmpty);
      actions.add((action, body));
      if (uncertain) throw const AdvanceException('Ответ не получен');
      if (rejection != null && body['file_id'] == 36) {
        final options = RequestOptions(
          method: 'POST',
          path: '/advances/command',
        );
        final failure = DioException.badResponse(
          statusCode: 422,
          requestOptions: options,
          response: Response(
            requestOptions: options,
            statusCode: 422,
            data: {'detail': rejection},
          ),
        );
        throw AdvanceException(financeError(failure), statusCode: 422);
      }
      return {'result': {}, 'replayed': false};
    },
  );
}

Future<void> _show(
  WidgetTester t,
  _Flow f, {
  bool desk = false,
  bool dark = false,
}) async {
  t.view.physicalSize = const Size(320, 640);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  addTearDown(f.api.close);
  await t.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(1.7)),
        child: child!,
      ),
      home: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: CashSection(scope: f.scope(desk: desk)),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void main() {
  testWidgets('№89 Нет смены — показана причина и нет выдачи', (t) async {
    final f = _Flow();
    f.panel['accounts'] = [
      {..._account, 'shift_id': null, 'shift_status': 'closed'},
    ];
    f.panel['issue_blocked'] = 'Откройте смену в назначенной кассе.';
    await _show(t, f);
    expect(find.text('Откройте смену в назначенной кассе.'), findsOneWidget);
    await _tap(t, find.textContaining('Подготовить РКО'));
    expect(find.byType(TextField), findsNothing);
    expect(f.actions, isEmpty);
  });

  testWidgets('№89 Кассир не может выдать деньги себе', (t) async {
    final f = _Flow()..self = true;
    await _show(t, f);
    expect(find.textContaining('другому кассиру'), findsOneWidget);
    expect(find.textContaining('Подготовить РКО'), findsNothing);
    expect(find.text('Разрешено с учётом резерва'), findsNothing);
  });

  testWidgets('№89 Мастер не видит остаток кассы', (t) async {
    final f = _Flow()..cashier = false;
    await _show(t, f);
    expect(find.textContaining('Главная касса'), findsNothing);
    expect(find.textContaining('Подготовить РКО'), findsNothing);
  });

  testWidgets('№90 Источники и журнал с разными остатками на узком экране', (
    t,
  ) async {
    final f = _Flow();
    await _show(t, f, desk: true, dark: true);
    expect(find.text('Физический остаток'), findsOneWidget);
    expect(find.text('Свободно без резервов'), findsOneWidget);
    expect(find.text('Возврат подотчёта'), findsOneWidget);
    expect(find.text('Агентские средства'), findsOneWidget);
    expect(find.text(formatMoney(80000)), findsOneWidget);
    await _tap(t, find.textContaining('№ 100'));
    expect(f.opened, 9);
  });

  testWidgets('№92 Подготовка бланка не подтверждает выдачу', (t) async {
    final f = _Flow();
    await _show(t, f);
    await _tap(t, find.textContaining('Подготовить РКО'));
    expect(find.textContaining('Подготовка не меняет'), findsOneWidget);
    await _tap(t, find.widgetWithText(FilledButton, 'Подготовить ордер'));
    expect(f.actions.single.$1, 'cash.prepare');
    expect(f.actions.single.$2, {
      'account_id': 30,
      'kind': 'issue',
      'amount_cents': 120000,
    });
  });

  testWidgets('№93 Потеря ответа переводит кассира к сверке без повтора', (
    t,
  ) async {
    final f = _Flow()..uncertain = true;
    f.state['cash_orders'] = [_rko];
    await _show(t, f, dark: true);
    expect(find.text('Печать РКО'), findsOneWidget);
    await _tap(t, find.text('Подтвердить выдачу'));
    await _tap(t, find.text('Деньги выданы'));
    expect(f.actions, isEmpty);
    for (final key in _checks) {
      await _tap(t, find.byKey(ValueKey(key)));
    }
    await _tap(t, find.text('Деньги выданы'));
    expect(f.actions.single.$1, 'cash.execute');
    expect(f.actions.single.$2['order_id'], 'immutable');
    expect(find.text('Деньги выданы'), findsNothing);
    await _tap(t, find.text('Проверить операцию'));
    expect(f.refreshes, 1);
    expect(f.actions, hasLength(1));
  });

  testWidgets('№94 Копейки частичной выдачи и контроль лимита', (t) async {
    final f = _Flow();
    await _show(t, f);
    await _tap(t, find.textContaining('Подготовить РКО'));
    final send = find.widgetWithText(FilledButton, 'Подготовить ордер');
    await t.enterText(find.byType(TextField), '1200,01');
    await _tap(t, send);
    expect(find.textContaining('превышает доступный остаток'), findsOneWidget);
    expect(f.actions, isEmpty);
    await t.enterText(find.byType(TextField), '819,07');
    await _tap(t, send);
    expect(f.actions.single.$2['amount_cents'], 81907);
  });

  testWidgets('№95 Неполная касса явно помечена выпиской', (t) async {
    final f = _Flow();
    await _show(t, f, desk: true);
    expect(find.text('Выписка по подотчёту'), findsOneWidget);
    expect(find.text('Кассовая книга КО-4'), findsNothing);
    expect(
      find.textContaining('Остались неисполненные ордера'),
      findsOneWidget,
    );
  });

  for (final (delta, series) in [(407, 'ПКО'), (-407, 'РКО')]) {
    testWidgets('Передача · замена копии $series до регистрации', (t) async {
      final f = _Flow()
        ..accountant = true
        ..rejection =
            'Этот файл уже приложен к передаче. Выберите отдельную копию $series.';
      f.api.entries.add({'id': 42, 'source': 'transfer', 'delta_cents': delta});
      f.scans.addAll([36, null, 36, 37]);
      await _show(t, f, desk: true, dark: delta < 0);
      await _tap(t, find.textContaining('Зарегистрировать ордер'));
      await t.enterText(find.byType(TextField).first, 'Д-42');
      await t.enterText(find.byType(TextField).last, 'Передача наличных');
      await _tap(t, find.text('Приложить копию'));
      final send = find.widgetWithText(
        FilledButton,
        'Учесть первичный документ',
      );
      await _tap(t, send);
      expect(find.text(f.rejection!), findsOneWidget);
      final replace = find.text('Копия приложена · заменить');
      expect(replace, findsOneWidget);
      expect(find.text('$series · движение № 42 · 30.12.2026'), findsOneWidget);
      expect(find.textContaining('отдельными файлами'), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        // Cancelling the picker or selecting the same file keeps the warning.
        await _tap(t, replace);
        expect(find.text(f.rejection!), findsOneWidget);
      }
      await _tap(t, replace);
      expect(find.text(f.rejection!), findsNothing);
      expect(f.actions, hasLength(1));
      await _tap(t, send);
      expect(f.actions, hasLength(2));
      final first = f.actions.first;
      expect(first.$1, 'cash.record');
      expect(first.$2, {
        'account_id': 30,
        'entry_id': 42,
        'file_id': 36,
        'number': 'Д-42',
        'basis': 'Передача наличных',
      });
      expect(f.actions.last.$1, 'cash.record');
      expect(f.actions.last.$2, {...first.$2, 'file_id': 37});
    });
  }

  testWidgets('Нет ответа по ордеру · замена и повтор заблокированы', (
    t,
  ) async {
    final f = _Flow()
      ..accountant = true
      ..uncertain = true;
    f.api.entries.add({'id': 42, 'source': 'transfer', 'delta_cents': -407});
    await _show(t, f, desk: true);
    await _tap(t, find.textContaining('Зарегистрировать ордер'));
    await t.enterText(find.byType(TextField).first, 'Д-42');
    await t.enterText(find.byType(TextField).last, 'Передача наличных');
    await _tap(t, find.text('Приложить копию'));
    final send = find.widgetWithText(FilledButton, 'Учесть первичный документ');
    await _tap(t, send);
    expect(send, findsNothing);
    expect(find.text('Копия приложена · заменить'), findsNothing);
    final scan = find.widgetWithText(OutlinedButton, 'Копия приложена');
    expect(t.widget<OutlinedButton>(scan).onPressed, isNull);
    await _tap(t, find.text('Проверить операцию'));
    expect(f.actions, hasLength(1));
  });

  testWidgets('Права кассира не открывают регистрацию ордера', (t) async {
    final f = _Flow();
    f.api.entries.add({'id': 42, 'source': 'transfer', 'delta_cents': -407});
    await _show(t, f, desk: true);
    expect(find.textContaining('Зарегистрировать ордер'), findsNothing);
  });

  testWidgets('№94 Выдача строки приказа с точной суммой', (t) async {
    final f = _Flow();
    f.panel['next_tranche'] = {
      'index': 1,
      'total': 3,
      'amount_cents': 55678,
      'issue_due': _today,
    };
    await _show(t, f);
    expect(find.text('Выдача 1 из 3'), findsOneWidget);
    await _tap(t, find.textContaining('Подготовить РКО'));
    final send = find.widgetWithText(FilledButton, 'Подготовить ордер');
    await t.enterText(find.byType(TextField), '500');
    await _tap(t, send);
    expect(f.actions, isEmpty);
    await t.enterText(find.byType(TextField), '556,78');
    await _tap(t, send);
    expect(f.actions.single.$2['amount_cents'], 55678);
  });

  testWidgets('№95 Без номера и ссылки внешний РКО не готовится', (t) async {
    final f = _Flow();
    f.panel['accounts'] = [
      {
        ..._account,
        'policy': {'mode': 'external'},
      },
    ];
    await _show(t, f);
    await _tap(t, find.textContaining('Подготовить РКО'));
    final send = find.widgetWithText(FilledButton, 'Подготовить ордер');
    await _tap(t, send);
    expect(f.actions, isEmpty);
    await t.enterText(find.byType(TextField).at(1), 'К-42');
    await t.enterText(find.byType(TextField).at(2), 'Документ 1С-777');
    await _tap(t, send);
    expect(f.actions.single.$2['external_number'], 'К-42');
    expect(f.actions.single.$2['external_ref'], 'Документ 1С-777');
    expect(f.actions.single.$2['date'], _today);
  });

  testWidgets('№100 Подтверждение ПКО требует квитанцию и подписи', (t) async {
    final f = _Flow();
    f.state['cash_orders'] = [
      {..._rko, 'series': 'ПКО', 'kind': 'return', 'amount_cents': 8001},
    ];
    await _show(t, f, dark: true);
    await _tap(t, find.text('Подтвердить приём'));
    for (final key in _checks) {
      await _tap(t, find.byKey(ValueKey(key)));
    }
    await _tap(t, find.text('Деньги приняты'));
    expect(f.actions, isEmpty);
    await _tap(t, find.byKey(const ValueKey('receipt_given')));
    await _tap(t, find.text('Приложить копию'));
    await _tap(t, find.text('Деньги приняты'));
    expect(f.actions.single.$2['file_id'], 36);
    expect(f.actions.single.$2['receipt_given'], true);
  });
}
