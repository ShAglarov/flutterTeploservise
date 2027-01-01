import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/finance/finance_vault_memory.dart';
import 'package:teploservice_flutter/finance/receipts/payment_sources.dart';
import 'package:teploservice_flutter/finance/receipts/screens.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Json = Map<String, dynamic>;

class _ShiftVault extends VaultStore implements FinanceVault {
  _ShiftVault() : super(UniqueKey().toString());
}

const _account = {
  'id': 42,
  'name': 'Касса № 2',
  'kind': 'cash',
  'active': true,
  'opening_date': '2026-03-01',
  'cashiers': [
    {'id': 8, 'name': 'Петрова'},
  ],
};
const _openShift = {
  'id': 13,
  'account_id': 42,
  'name': 'Касса № 2',
  'cashier_id': 4,
  'cashier_name': 'Иванов',
  'status': 'open',
  'opened_at': '2026-04-04T00:12:34+03:00',
  'opening_cents': 400000,
  'income_cents': 50000,
  'expense_cents': 0,
  'refund_income_cents': 0,
  'refund_expense_cents': 0,
  'transfer_in_cents': 0,
  'transfer_out_cents': 100000,
  'in_transit_cents': 100000,
  'expected_cents': 350000,
  'version': 2,
  'last_entry_id': 137,
  'pending_count': 0,
  'can_close': true,
};

const _payment = {
  'id': 22,
  'amount_cents': 100000,
  'advance_cents': 5000,
  'offline_accepted_cents': 99000,
  'payment_document_id': 123,
  'payment_date': '2026-04-04',
  'cashier_name': 'Иванов',
  'accepted_at': '2026-04-04T00:12:34+03:00',
  'synced_at': '2026-04-04T01:22:00+03:00',
  'status': 'pending',
  'method': 'cashier',
  'channel': 'offline',
  'review_reason': 'Разница',
  'account_number': '00123',
  'version': 2,
  'shift_id': 13,
  'account_id': 42,
  'services': [
    {'label': 'Отопление', 'amount_cents': 99090},
    {'label': 'Содержание', 'amount_cents': 910},
  ],
  'needs_review': true,
  'can_review': true,
  'can_post': true,
};

final _posted = {
  ..._payment,
  'amount_cents': 300000,
  'offline_accepted_cents': null,
  'advance_cents': 0,
  'status': 'posted',
  'entry_id': 441,
  'needs_review': false,
  'can_review': false,
  'can_post': false,
  'can_allocate': true,
  'services': [
    {'label': 'Содержание', 'amount_cents': 180000},
    {'label': 'Отопление', 'amount_cents': 120000},
  ],
  'allowed_directions': ['uk', 'rso', 'common', 'unallocated'],
  'allocations': <_Json>[],
};
const _correct = ['finance.read', 'finance.correct'];
const _card = CashReceiptScreen(paymentId: 22);

class FakeSync extends FinanceSync {
  final drafts = <String, _Json>{};
  bool failSave = false;
  bool queueOpened = false;
  @override
  bool offline = false;
  @override
  bool denied = false;
  @override
  DateTime? snapshotTime;
  @override
  int pending = 0;
  @override
  Future<Map<String, dynamic>?> readDraft(String key) async => drafts[key];
  @override
  Future<void> saveDraft(String key, Map<String, dynamic> value) async {
    if (failSave) throw StateError('storage unavailable');
    drafts[key] = {...value};
  }

  @override
  Future<void> deleteDraft(String key) async => drafts.remove(key);
  @override
  void openQueue(BuildContext context) => queueOpened = true;
  @override
  void reconnect() {
    offline = false;
    notifyListeners();
    changed();
  }

  void disconnect() {
    offline = true;
    notifyListeners();
  }

  void revoke() {
    denied = true;
    notifyListeners();
  }
}

class _Api extends FinanceApi {
  _Api({this.shift = _openShift, this.payment = _payment}) : super(Dio());
  _Json? shift, secondShift;
  final yearTotals = <String, dynamic>{};
  _Json payment;
  final reads = <String>[];
  final writes = <(String, _Json)>[];
  _Json? queryParams;
  bool reportOnly = false;
  bool loseReply = false;
  bool failRead = false;
  bool failReadAfterWrite = false;
  Future<void> Function()? beforeList;
  Future<void> Function()? beforeDetail;
  List<_Json> reviewers = [
    {'id': 6, 'name': 'Бухгалтер'},
  ];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    reads.add(path);
    if (path == '/receipts/shifts') await beforeList?.call();
    if (path == '/receipts/shifts/13') await beforeDetail?.call();
    if (failRead) throw StateError('read failed');
    if (query != null) queryParams = query;
    return switch (path) {
      '/receipts/shifts' => {
        if (reportOnly) 'year_accounts': [_account],
        'accounts': reportOnly
            ? []
            : [
                _account,
                {'id': 9, 'name': 'Запасная', 'opening_date': null},
              ],
        'reviewers': reviewers,
        'shifts': [?shift, ?secondShift],
      },
      '/receipts/cash-year' => <String, dynamic>{
        'account_id': query!['account_id'],
        'year': query['year'] ?? 2027,
        'current_year': 2027,
        'first_year': 2025,
        'name': 'Касса № 2',
        'from_date': query['year'] == null ? '2027-01-01' : '2026-01-01',
        'to_date': query['year'] == null ? '2027-01-01' : '2026-12-31',
        'opening_cents': query['year'] == null ? 4100000 : 4000000,
        'closing_cents': 4100000,
        'balance_cents': 4100000,
        'income_cents': query['year'] == null ? 0 : 100000,
        'expense_cents': 0,
        'transfer_in_cents': 0,
        'transfer_out_cents': 0,
        'refund_cents': 0,
        'expense_refund_cents': 0,
        ...yearTotals,
      },
      '/receipts/shifts/13' => shift!,
      '/receipts/payments' => [payment],
      '/receipts/payments/22' => payment,
      '/context' => {'today': '2026-04-06'},
      '/accounts' => [
        _account,
        {..._account, 'id': 500, 'name': 'Чужая смена'},
      ],
      _ => throw StateError(path),
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    writes.add((path, data as _Json));
    if (path == '/receipts/shifts') shift = _openShift;
    if (path.endsWith('/close')) {
      shift = {
        ..._openShift,
        'status': 'closed',
        'can_close': false,
        'counted_cents': data['counted_cents'],
        'difference_cents': data['counted_cents'] - 350000,
        'needs_review': data['reviewer_id'] != null,
      };
    }
    if (path.endsWith('/directions')) {
      payment = {
        ...payment,
        'allocations': data['allocations'],
        'version': data['version'] + 1,
        'history': [
          {
            'action': 'Распределение по направлениям',
            'at': '2026-04-04T01:30:00+03:00',
            'actor_id': 4,
            'entry_id': payment['entry_id'],
            'reason': data['reason'],
            'before_allocations': payment['allocations'],
            'allocations': data['allocations'],
          },
        ],
      };
    }
    if (loseReply) {
      throw DioException(
        requestOptions: RequestOptions(path: path, method: 'POST'),
      );
    }
    if (failReadAfterWrite) failRead = true;
    return path.endsWith('/directions') ? payment : shift;
  }
}

OfflineOutboxDb _local(int id, String json, {int organization = 1}) =>
    OfflineOutboxDb(
      id: id,
      organizationId: organization,
      userId: 4,
      idempotencyKey: '$id',
      operationType: OutboxOperationType.cashierPayment,
      title: '',
      endpoint: '',
      method: 'POST',
      payloadJson: json,
      status: 'pending',
      retryCount: 0,
      clientCreatedAt: DateTime(2026, 4),
      updatedAt: DateTime(2026, 4),
    );

Future<void> _show(
  WidgetTester tester,
  FinanceApi api, {
  List<OfflineOutboxDb> queue = const [],
  List<String> permissions = const [
    'finance.cashier',
    'finance.reconcile',
    'finance.post',
  ],
  Widget home = const CashShiftsScreen(),
  double scale = 1,
  double width = 680,
  RouteFactory? onGenerateRoute,
}) async {
  tester.view.physicalSize = Size(width, 1250);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        outboxActorScopeProvider.overrideWithValue(
          const OutboxActorScope(organizationId: 1, userId: 4),
        ),
        outboxActiveItemsProvider.overrideWith((_) => Stream.value(queue)),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            permissions: {for (final key in permissions) key: true},
            isLoaded: true,
          ),
        ),
      ],
      child: MaterialApp(
        home: home,
        onGenerateRoute: onGenerateRoute,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Две смены · один перевод после обрыва виден у обоих кассиров', (
    t,
  ) async {
    final api = _Api();
    final sync = FakeSync();
    addTearDown(sync.dispose);
    bindFinanceSync(api, sync);
    api.secondShift = {
      ..._openShift,
      'id': 14,
      'account_id': 9,
      'name': 'Касса № 9',
      'cashier_id': 8,
      'cashier_name': 'Второй кассир',
      'can_close': false,
      'opening_cents': 501,
      'income_cents': 34100,
      'expense_cents': 201,
      'transfer_out_cents': 0,
      'in_transit_cents': 0,
      'expected_cents': 34400,
    };
    await _show(t, api);
    expect(find.text(formatMoney(350000)), findsOneWidget);
    expect(find.text(formatMoney(34400)), findsOneWidget);
    sync.disconnect();
    await t.pump();
    api.shift = {
      ..._openShift,
      'transfer_out_cents': 110001,
      'expected_cents': 339999,
    };
    api.secondShift = {
      ...api.secondShift!,
      'transfer_in_cents': 10001,
      'expected_cents': 44401,
    };
    sync.reconnect();
    await t.pumpAndSettle();
    expect(find.text(formatMoney(339999)), findsOneWidget);
    expect(find.text(formatMoney(44401)), findsOneWidget);
    expect(find.text(formatMoney(350000)), findsNothing);
    expect(find.text(formatMoney(34400)), findsNothing);
    expect(api.reads.where((p) => p == '/receipts/shifts'), hasLength(2));
    expect(api.writes, isEmpty);
  });

  testWidgets('Касса за год · возвраты и остаток приходят на открытый экран', (
    t,
  ) async {
    final api = _Api();
    final sync = FakeSync();
    addTearDown(sync.dispose);
    bindFinanceSync(api, sync);
    await _show(t, api, home: const CashYearScreen());
    sync.disconnect();
    await t.pump();
    api.yearTotals.addAll({
      'income_cents': 10011,
      'refund_cents': 807,
      'expense_cents': 3126,
      'expense_refund_cents': 107,
      'closing_cents': 4106185,
      'balance_cents': 4106185,
    });
    sync.reconnect();
    await t.pumpAndSettle();
    for (final cents in [10011, 807, 3126, 107, 4106185]) {
      expect(find.text(formatMoney(cents)), findsOneWidget);
    }
    expect(api.queryParams, {'account_id': 42});
    expect(api.writes, isEmpty);
  });

  testWidgets(
    'Смена · реконнект обходит зависшее чтение и показывает оба возврата',
    (t) async {
      final api = _Api();
      final sync = FakeSync();
      addTearDown(sync.dispose);
      bindFinanceSync(api, sync);
      await _show(t, api, home: const CashShiftsScreen(shiftId: 13));
      expect(find.text(formatMoney(350000)), findsWidgets);
      final old = Completer<void>();
      api.beforeList = () async {
        api.beforeList = null;
        await old.future;
      };
      sync.changed();
      await t.pump();
      expect(api.reads.where((p) => p == '/receipts/shifts/13'), hasLength(2));
      sync.disconnect();
      await t.pump();
      api.shift = {
        ..._openShift,
        'expense_cents': 5102,
        'refund_income_cents': 201,
        'refund_expense_cents': 103,
        'expected_cents': 344800,
        'entries': [
          {
            'id': 138,
            'kind': 'expense',
            'delta_cents': -5102,
            'occurred_on': '2026-04-04',
          },
          {
            'id': 139,
            'kind': 'refund_income',
            'delta_cents': -201,
            'occurred_on': '2026-04-04',
          },
          {
            'id': 140,
            'kind': 'refund_expense',
            'delta_cents': 103,
            'occurred_on': '2026-04-04',
          },
        ],
      };
      sync.reconnect();
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text(formatMoney(344800)), findsWidgets);
      old.complete();
      await t.pumpAndSettle();
      expect(api.reads.where((p) => p == '/receipts/shifts/13'), hasLength(3));
      expect(find.text(formatMoney(350000)), findsNothing);
      expect(find.text(formatMoney(344800)), findsWidgets);
      await t.scrollUntilVisible(
        find.textContaining('Возврат расхода № 140'),
        150,
      );
      expect(find.textContaining('Возврат прихода № 139'), findsOneWidget);
      expect(find.textContaining('Расход № 138'), findsOneWidget);
      expect(find.text('Открыть в журнале'), findsNothing);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets(
    'Итог кассы до первой смены доступен бухгалтеру без права открытия',
    (tester) async {
      final api = _Api(shift: null)..reportOnly = true;
      await _show(
        tester,
        api,
        home: const CashYearScreen(),
        permissions: ['finance.read'],
      );
      expect(api.queryParams, {'account_id': 42});
      expect(find.text('Остаток на сегодня'), findsOneWidget);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets(
    'Из поиска открывается итог назначенной кассы с проверкой доступа',
    (tester) async {
      final api = _Api();
      await _show(
        tester,
        api,
        home: const CashYearScreen(),
        permissions: ['finance.cashier'],
      );
      expect(
        api.reads,
        containsAllInOrder(['/receipts/shifts', '/receipts/cash-year']),
      );
      expect(find.text('Остаток на сегодня'), findsOneWidget);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets(
    'Переход между годами показывает перенос остатка без новой оплаты',
    (tester) async {
      final api = _Api();
      await _show(tester, api, width: 340, scale: 1.2);
      await _tap(tester, 'Касса за год');
      expect(api.queryParams, {'account_id': 42});
      expect(find.text('С начала 2027 года'), findsOneWidget);
      expect(find.text(formatMoney(4100000)), findsNWidgets(2));
      expect(find.text(formatMoney(100000)), findsNothing);
      await _tap(tester, '2026 год');
      expect(api.queryParams, {'account_id': 42, 'year': 2026});
      expect(find.text(formatMoney(100000)), findsOneWidget);
      await _tap(tester, 'С начала 2027 года');
      expect(find.text(formatMoney(100000)), findsNothing);
      expect(api.writes, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Карточка смены по ссылке проверяет смену и список доступных касс',
    (tester) async {
      final api = _Api();
      await _show(tester, api, home: const CashShiftsScreen(shiftId: 13));
      expect(find.text('Смена № 13'), findsOneWidget);
      expect(
        api.reads,
        containsAll(['/receipts/shifts/13', '/receipts/shifts']),
      );
      expect(api.writes, isEmpty);
    },
  );
  testWidgets(
    'Только подтверждённая точка, смена открывается после подтверждения',
    (tester) async {
      final api = _Api(shift: null);
      await _show(tester, api);
      expect(find.text('Запасная · Остаток не задан'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Открыть смену'),
            )
            .onPressed,
        isNull,
      );
      await _tap(tester, 'Касса № 2');
      await _tap(tester, 'Открыть смену');
      expect(api.writes, isEmpty);
      await _tap(tester, 'Подтвердить');
      expect(api.writes.single.$1, '/receipts/shifts');
      expect(api.writes.single.$2['account_id'], 42);
      expect(api.writes.single.$2['request_id'], hasLength(36));
      expect(find.text('Начало 04.04.2026 · 00:12'), findsOneWidget);
      expect(find.text('Из них в пути'), findsOneWidget);
    },
  );

  testWidgets(
    'Недостача, устройства и передача фиксируются одним закрытием без расхода',
    (tester) async {
      final api = _Api();
      await _show(
        tester,
        api,
        queue: [
          _local(1, '{"shift_id":13}'),
          _local(2, '{"shift_id":14}'),
          _local(3, '{"payment_method":"bank"}'),
          _local(4, '{"shift_id":13}', organization: 2),
        ],
      );
      await _tap(tester, 'Касса № 2 · № 13');
      await _tap(tester, 'Закрыть смену');
      expect(find.textContaining('операции кассы (1)'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('counted')), '3 450,00');
      await tester.pumpAndSettle();
      expect(find.text('Недостача ${formatMoney(5000)}'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(
                FilledButton,
                'Закрыть с передачей на сверку',
              ),
            )
            .onPressed,
        isNull,
      );
      await _tap(tester, 'Бухгалтер');
      await tester.enterText(find.byType(TextField).last, 'Пересчитано дважды');
      await tester.pumpAndSettle();
      await _tap(tester, 'Петрова');
      await _tap(tester, 'Закрыть с передачей на сверку');
      await _tap(tester, 'Подтвердить');
      expect(api.writes.single.$1, '/receipts/shifts/13/close');
      expect(api.writes.single.$2, {
        'version': 2,
        'expected_cents': 350000,
        'counted_cents': 345000,
        'pending_count': 0,
        'last_entry_id': 137,
        'comment': 'Пересчитано дважды',
        'reviewer_id': 6,
        'receiver_id': 8,
        'devices': 'На этом устройстве ждут синхронизации операции кассы (1)',
      });
      expect(find.textContaining('Закрыта · Нужна сверка'), findsOneWidget);
    },
  );

  testWidgets('Приёмка требует точного физического пересчёта', (tester) async {
    final api = _Api(
      shift: {
        ..._openShift,
        'status': 'closed',
        'counted_cents': 345000,
        'difference_cents': -5000,
        'can_close': false,
        'can_receive': true,
        'receiver_id': 4,
      },
    );
    await _show(tester, api);
    await _tap(tester, 'Касса № 2 · № 13');
    await _tap(tester, 'Принять кассу');
    await tester.enterText(find.byType(TextField), '3449,99');
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextField), '3450');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await _tap(tester, 'Подтвердить');
    expect(api.writes.single.$1, '/receipts/shifts/13/receive');
    expect(api.writes.single.$2, {'version': 2, 'counted_cents': 345000});
  });

  testWidgets(
    'Разбор старой оплаты и проверка автономной суммы не создают доход автоматически',
    (tester) async {
      final api = _Api();
      await _show(tester, api);
      await _tap(tester, 'Оплаты на сверке');
      expect(api.queryParams?['review'], true);
      await _tap(tester, 'Касса · № 22');
      for (final cents in [99090, 910, 5000, 1000]) {
        expect(find.text(formatMoney(cents)), findsOneWidget);
      }
      expect(find.text('Синхронизация 04.04.2026 · 01:22'), findsOneWidget);
      await _tap(tester, 'Разобрать расхождение');
      await _tap(tester, 'Провести в кассе');
      expect(find.text('Чужая смена'), findsNothing);
      expect(api.writes, isEmpty);
      await _tap(tester, 'Закрыть без движения денег');
      await tester.enterText(find.byType(TextField), 'Включено в начало дня');
      await tester.pumpAndSettle();
      await _tap(tester, 'Завершить сверку');
      await _tap(tester, 'Подтвердить');
      expect(api.writes.single.$1, '/receipts/payments/22/review');
      expect(api.writes.single.$2, {
        'version': 2,
        'action': 'resolve',
        'reason': 'Включено в начало дня',
      });
    },
  );

  for (final (flag, expected) in <(bool?, String)>[
    (true, 'Расчётное время приёма по регистрации чека'),
    (false, 'Приём 04.04.2026'),
    (null, 'Время приёма не указано'),
  ]) {
    testWidgets('Исторический чек · $expected', (tester) async {
      final api = _Api(
        payment: {
          ..._payment,
          'channel': 'legacy',
          'accepted_time_estimated': flag,
        },
      );
      await _show(tester, api, home: const CashReceiptScreen(paymentId: 22));
      expect(find.textContaining(expected), findsOneWidget);
      expect(find.textContaining('История кассы'), findsOneWidget);
    });
  }

  testWidgets('После смены организации прежняя карточка скрывается', (
    tester,
  ) async {
    final api = _Api(
      payment: {
        ..._payment,
        'method': 'bank',
        'status': 'bank',
        'can_post': false,
      },
    );
    await _show(tester, api, home: const CashReceiptScreen(paymentId: 22));
    expect(find.textContaining('Лицевой счёт 00123'), findsOneWidget);
    await _tap(tester, 'Разобрать расхождение');
    expect(find.text('Провести в кассе'), findsNothing);
    expect(api.reads, ['/receipts/payments/22']);
    final next = _Api();
    await _show(tester, next, home: const CashReceiptScreen(paymentId: 22));
    await tester.pumpAndSettle();
    expect(find.textContaining('00123'), findsNothing);
    expect(
      find.textContaining('Проверьте выбранную организацию'),
      findsOneWidget,
    );
    expect(next.reads, isEmpty);
  });

  testWidgets('Без финансовых прав запросы не выполняются', (tester) async {
    final api = _Api();
    await _show(tester, api, permissions: ['account.read']);
    expect(api.reads, isEmpty);
    expect(find.text('Открыть смену'), findsNothing);
  });

  testWidgets('Поздний приход требует кассу, дату и основание', (tester) async {
    final api = _Api();
    await _show(tester, api, home: const CashReceiptScreen(paymentId: 22));
    await _tap(tester, 'Разобрать расхождение');
    await _tap(tester, 'Провести в кассе');
    await _tap(tester, 'Касса № 2');
    await tester.enterText(find.byType(TextField), 'Проверили чек');
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await _tap(tester, 'Указать дату проведения');
    await _tap(tester, 'OK');
    await _tap(tester, 'Подтвердить приход');
    await _tap(tester, 'Подтвердить');
    expect(api.writes.single.$1, '/receipts/payments/22/review');
    expect(api.writes.single.$2, {
      'version': 2,
      'action': 'post',
      'reason': 'Проверили чек',
      'account_id': 42,
      'occurred_on': '2026-04-06',
    });
  });
  testWidgets('Отдельное решение по закрытой смене не меняет пересчёт', (
    tester,
  ) async {
    final api = _Api(
      shift: {
        ..._openShift,
        'status': 'closed',
        'counted_cents': 345000,
        'difference_cents': -5000,
        'can_close': false,
        'can_review': true,
        'needs_review': true,
        'late_count': 2,
      },
    );
    await _show(tester, api, permissions: ['finance.reconcile']);
    await _tap(tester, 'Касса № 2 · № 13');
    expect(find.textContaining('Поздних оплат — 2'), findsOneWidget);
    await _tap(tester, 'Подтвердить сверку');
    await tester.enterText(find.byType(TextField), 'Выявили двойную запись');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await _tap(tester, 'Подтвердить');
    expect(api.writes.single.$1, '/receipts/shifts/13/review');
    expect(api.writes.single.$2, {
      'version': 2,
      'decision': 'Выявили двойную запись',
    });
  });
  testWidgets('Узкий экран и крупный шрифт при длинном названии точки', (
    tester,
  ) async {
    final api = _Api(
      shift: {
        ..._openShift,
        'name': 'Длинное название точки приёма платежей управляющей компании',
        'cashier_name': 'Петрова Иванна Александровна',
      },
    );
    await _show(tester, api, width: 320, scale: 1.6);
    await tester.tap(find.textContaining('Длинное название'));
    await tester.pumpAndSettle();
    expect(find.text('На начало смены'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('После потери ответа сверяем смену без повторной отправки', (
    tester,
  ) async {
    final api = _Api()..loseReply = true;
    await _show(tester, api);
    await _tap(tester, 'Касса № 2 · № 13');
    await _tap(tester, 'Закрыть смену');
    await tester.enterText(find.byKey(const ValueKey('counted')), '3500');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await _tap(tester, 'Подтвердить');
    await _tap(tester, 'Проверить результат');
    expect(api.writes, hasLength(1));
    expect(api.reads.last, '/receipts/shifts/13');
    expect(find.textContaining('Иванов · Закрыта'), findsOneWidget);
  });
  testWidgets('Сдача выручки открывает перевод именно из этой кассы', (
    tester,
  ) async {
    final api = _Api();
    RouteSettings? target;
    await _show(
      tester,
      api,
      permissions: ['finance.read', 'finance.post'],
      onGenerateRoute: (settings) {
        target = settings;
        return MaterialPageRoute<void>(builder: (_) => const Scaffold());
      },
    );
    await _tap(tester, 'Касса № 2 · № 13');
    await _tap(tester, 'Сдать выручку через «Свой перевод»');
    expect(target?.name, '/finance/journal');
    expect(target?.arguments, 42);
    expect(api.writes, isEmpty);
  });

  Finder amount(String direction) =>
      find.byKey(ValueKey('receipt-direction-$direction'));
  final reason = find.byKey(const ValueKey('receipt-allocation-reason'));
  bool enabled(WidgetTester tester) =>
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Сохранить распределение'),
          )
          .onPressed !=
      null;

  testWidgets('Один приход на 3000 ₽ распределяется между УК и РСО', (
    tester,
  ) async {
    final api = _Api(payment: _posted);
    await _show(tester, api, permissions: _correct, home: _card);
    expect(find.text('Требует распределения'), findsOneWidget);
    await _tap(tester, 'Распределить по направлениям');
    expect(
      tester.widget<TextField>(amount('unallocated')).controller!.text,
      isEmpty,
    );
    expect(find.text('Содержание'), findsOneWidget);
    expect(find.text('Отопление'), findsOneWidget);
    await tester.enterText(reason, '  По услугам чека  ');
    await tester.pumpAndSettle();
    expect(enabled(tester), isFalse);
    await tester.enterText(amount('uk'), '1 800,00');
    await tester.pumpAndSettle();
    expect(
      find.text('Осталось распределить ${formatMoney(120000)}'),
      findsOneWidget,
    );
    expect(enabled(tester), isFalse);
    await tester.tap(
      find.descendant(of: amount('rso'), matching: find.text('Остаток')),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(amount('rso')).controller!.text, '1200,00');
    await _tap(tester, 'Сохранить распределение');
    expect(api.writes, isEmpty);
    await _tap(tester, 'Подтвердить');
    expect(api.writes.single.$1, '/receipts/payments/22/directions');
    expect(api.writes.single.$2, {
      'version': 2,
      'reason': 'По услугам чека',
      'allocations': [
        {'direction': 'uk', 'amount_cents': 180000},
        {'direction': 'rso', 'amount_cents': 120000},
      ],
    });
    expect(find.text('Управление домами'), findsOneWidget);
    expect(find.text('Ресурсоснабжение'), findsOneWidget);
    expect(find.text('Требует распределения'), findsNothing);
    expect(find.text('Движение № 441'), findsOneWidget);
    expect(
      find.textContaining(
        'Было — Требует распределения ${formatMoney(300000)}',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Стало — Управление домами ${formatMoney(180000)} · Ресурсоснабжение ${formatMoney(120000)}',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'Только УК, проверка копеек, причин, повторов и потерянного ответа',
    (tester) async {
      final api = _Api(
        payment: {
          ..._posted,
          'allowed_directions': ['uk', 'uk', 'common', 'unallocated'],
          'allocations': [
            {'direction': 'uk', 'amount_cents': 200000},
            {'direction': 'common', 'amount_cents': 100000},
          ],
        },
      )..loseReply = true;
      await _show(tester, api, permissions: _correct, home: _card);
      await _tap(tester, 'Распределить по направлениям');
      expect(amount('rso'), findsNothing);
      expect(amount('uk'), findsOneWidget);
      expect(
        tester.widget<TextField>(amount('common')).controller!.text,
        '1000,00',
      );
      await tester.enterText(reason, 'Исправление долей');
      for (final value in ['0', '-1', '999,999', '1999.99', '2000.01']) {
        await tester.enterText(amount('uk'), value);
        await tester.pumpAndSettle();
        expect(enabled(tester), isFalse);
      }
      expect(find.text('Сверх суммы чека ${formatMoney(1)}'), findsOneWidget);
      await tester.enterText(reason, '  А  ');
      await tester.enterText(amount('common'), '999.99');
      await tester.pumpAndSettle();
      expect(enabled(tester), isFalse);
      await tester.enterText(reason, 'Исправление долей');
      await tester.pumpAndSettle();
      await _tap(tester, 'Сохранить распределение');
      await _tap(tester, 'Подтвердить');
      await _tap(tester, 'Проверить результат');
      expect(api.writes.single.$2['allocations'], [
        {'direction': 'uk', 'amount_cents': 200001},
        {'direction': 'common', 'amount_cents': 99999},
      ]);
      expect(find.text(formatMoney(200001)), findsOneWidget);
    },
  );

  for (final permission in _correct) {
    testWidgets('Одного права $permission недостаточно для распределения', (
      tester,
    ) async {
      final api = _Api(payment: _posted);
      await _show(tester, api, permissions: [permission], home: _card);
      expect(find.text('Распределить по направлениям'), findsNothing);
      expect(api.writes, isEmpty);
    });
  }
  testWidgets('Запрет сервера сильнее локальных полномочий', (tester) async {
    final api = _Api(payment: {..._posted, 'can_allocate': false});
    await _show(tester, api, permissions: _correct, home: _card);
    expect(find.text('Требует распределения'), findsOneWidget);
    expect(find.text('Распределить по направлениям'), findsNothing);
  });
  testWidgets('Повтор одного направления в исходных данных требует проверки', (
    tester,
  ) async {
    final api = _Api(
      payment: {
        ..._posted,
        'allocations': [
          {'direction': 'uk', 'amount_cents': 100000},
          {'direction': 'uk', 'amount_cents': 200000},
        ],
      },
    );
    await _show(tester, api, permissions: _correct, home: _card);
    expect(find.textContaining('Направления повторяются'), findsOneWidget);
    expect(find.text('Распределить по направлениям'), findsNothing);
  });

  FakeSync bind(_Api api) {
    final sync = FakeSync();
    addTearDown(sync.dispose);
    bindFinanceSync(api, sync);
    return sync;
  }

  for (final close in [false, true]) {
    final action = close ? 'Закрытие' : 'Открытие';
    testWidgets('$action смены обновляет источник до повторного чтения', (
      t,
    ) async {
      final api = _Api(shift: close ? _openShift : null)
        ..failReadAfterWrite = true;
      final sync = bind(api);
      await _show(t, api);
      final scope = ProviderScope.containerOf(
        t.element(find.byType(CashShiftsScreen)),
        listen: false,
      );
      if (close) {
        expect(scope.read(selectedShiftProvider), 13);
        await _tap(t, 'Касса № 2 · № 13');
        await _tap(t, 'Закрыть смену');
        await t.enterText(find.byKey(const ValueKey('counted')), '3500');
        await t.pumpAndSettle();
        await t.tap(find.byType(FilledButton));
        await t.pumpAndSettle();
      } else {
        expect(scope.read(selectedShiftProvider), isNull);
        await _tap(t, 'Касса № 2');
        await _tap(t, 'Открыть смену');
      }
      await _tap(t, 'Подтвердить');
      sync.disconnect();
      await t.pump();
      expect(api.writes, hasLength(1));
      expect(scope.read(selectedShiftProvider), close ? null : 13);
    });
  }

  for (final detail in [false, true]) {
    final page = detail ? 'Карточка смены' : 'Список смен';
    testWidgets('$page сохраняет подтверждённый номер для оплаты без сети', (
      t,
    ) async {
      final api = _Api();
      final sync = bind(api);
      await _show(t, api, home: CashShiftsScreen(shiftId: detail ? 13 : null));
      final scope = ProviderScope.containerOf(
        t.element(find.byType(CashShiftsScreen)),
        listen: false,
      );
      expect(scope.read(selectedShiftProvider), 13);
      sync.disconnect();
      await t.pump();
      expect(scope.read(selectedShiftProvider), 13);

      api.shift = {..._openShift, 'status': 'closed', 'can_close': false};
      api.secondShift = {
        ..._openShift,
        'id': 14,
        'cashier_id': 9,
        'can_close': false,
      };
      sync.reconnect();
      await t.pumpAndSettle();
      expect(scope.read(selectedShiftProvider), isNull);
      expect(api.writes, isEmpty);
    });
  }

  for (final next in [
    'свободна',
    'занята',
    'отзыв до ответа',
    'отзыв',
    'другая организация',
    'отказ сервера',
  ]) {
    testWidgets('Закрытие видно до конца повторного чтения · $next', (t) async {
      final api = _Api();
      final sync = bind(api);
      await _show(t, api, width: 951);
      await _tap(t, 'Касса № 2 · № 13');
      await _tap(t, 'Закрыть смену');
      await t.enterText(find.byKey(const ValueKey('counted')), '3500');
      await t.pumpAndSettle();
      await t.tap(find.byType(FilledButton));
      await t.pumpAndSettle();
      await _tap(t, 'Подтвердить');
      expect(find.textContaining('· Закрыта'), findsOneWidget);

      // Возврат требует ответа сервера. Сигнал в полёте ставит в очередь
      // ещё одно чтение, которое может завершиться существенно позже.
      final first = Completer<void>();
      final second = Completer<void>();
      var reads = 0;
      api.beforeList = () async {
        if (++reads == 1) return first.future;
        await second.future;
        if (next == 'отказ сервера') {
          final request = RequestOptions(path: '/receipts/shifts');
          throw DioException.badResponse(
            statusCode: 403,
            requestOptions: request,
            response: Response(requestOptions: request, statusCode: 403),
          );
        }
      };
      await t.pageBack();
      await t.pumpAndSettle();
      sync.changed();
      await t.pump();
      expect(reads, 1);
      if (next == 'отзыв до ответа') sync.revoke();
      first.complete();
      await t.pumpAndSettle();
      if (next == 'отзыв до ответа') {
        expect(reads, 1);
        expect(find.text('Касса № 2 · № 13'), findsNothing);
        expect(find.text('Открыть смену'), findsNothing);
        expect(api.writes.single.$1, '/receipts/shifts/13/close');
        return;
      }
      expect(reads, 2);
      expect(find.text('Открыта'), findsNothing);
      expect(find.text('Закрыта'), findsOneWidget);
      expect(find.text('Открыть смену'), findsNothing);
      expect(find.text('Ваша смена'), findsNothing);

      expect(find.text('Проверяем доступность касс…'), findsOneWidget);
      api.secondShift = api.shift;
      api.shift = {..._openShift, 'id': 14};
      if (next == 'отзыв') {
        sync.revoke();
        await t.pumpAndSettle();
        expect(find.text('Закрыта'), findsNothing);
      } else if (next == 'другая организация') {
        await _show(t, _Api(shift: null));
      } else if (next == 'свободна') {
        api.shift = null;
      }
      second.complete();
      await t.pumpAndSettle();
      expect(find.text('Проверяем доступность касс…'), findsNothing);
      expect(
        find.text('Касса № 2 · № 14'),
        next == 'занята' ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Открыть смену'),
        next == 'свободна' || next == 'другая организация'
            ? findsOneWidget
            : findsNothing,
      );
      if (next == 'отзыв') {
        expect(
          find.text('Доступ изменился. Откройте раздел заново.'),
          findsOneWidget,
        );
      }
      if (next == 'отказ сервера') {
        expect(
          find.text('Недостаточно прав для этой операции.'),
          findsOneWidget,
        );
      }
      if (next != 'занята' && next != 'свободна') {
        expect(find.text('Касса № 2 · № 13'), findsNothing);
      }
      expect(reads, 2);
      expect(api.writes.single.$1, '/receipts/shifts/13/close');
      expect(t.takeException(), isNull);
    });
  }

  for (final occupied in [false, true]) {
    testWidgets('Проверка открытия ждёт актуальный ответ · занята $occupied', (
      t,
    ) async {
      final api = _Api(shift: null);
      final sync = bind(api);
      await _show(t, api);
      await _tap(t, 'Касса № 2');
      await _tap(t, 'Открыть смену');
      final first = Completer<void>();
      final second = Completer<void>();
      var reads = 0;
      api.beforeList = () => ++reads == 1 ? first.future : second.future;
      await _tap(t, 'Подтвердить');
      sync.changed();
      await t.pump();
      first.complete();
      await t.pumpAndSettle();
      expect(api.writes, isEmpty);
      expect(reads, 2);
      if (occupied) api.shift = {..._openShift, 'id': 14};
      second.complete();
      await t.pumpAndSettle();
      if (occupied) {
        expect(api.writes, isEmpty);
        expect(find.text('Касса № 2 · № 14'), findsOneWidget);
      } else {
        expect(api.writes.single.$1, '/receipts/shifts');
        expect(find.text('Смена № 13'), findsOneWidget);
      }
    });
  }

  testWidgets(
    'Сохранённый список и поздний ответ не заменяют выбранную смену',
    (t) async {
      final api = _Api();
      final sync = bind(api)..snapshotTime = DateTime(2026, 4, 4);
      await _show(t, api);
      final scope = ProviderScope.containerOf(
        t.element(find.byType(CashShiftsScreen)),
        listen: false,
      );
      expect(scope.read(selectedShiftProvider), isNull);
      sync.snapshotTime = null;
      final delayed = Completer<void>();
      api.beforeList = () => delayed.future;
      sync.changed();
      await t.pump();
      expect(api.reads, hasLength(2));
      scope.read(selectedShiftProvider.notifier).select(14);
      delayed.complete();
      await t.pumpAndSettle();
      expect(scope.read(selectedShiftProvider), 14);
      api.shift = {..._openShift, 'id': 15};
      sync.changed();
      await t.pumpAndSettle();
      sync.disconnect();
      await t.pump();
      expect(scope.read(selectedShiftProvider), 15);
    },
  );

  testWidgets(
    'Событие после открытия смены не прерывает карточку и не повторяет POST',
    (tester) async {
      final api = _Api(shift: null);
      bind(api);
      var detailReads = 0;
      api.beforeDetail = () async {
        if (++detailReads == 1) {
          api.shift = {..._openShift, 'expected_cents': 168594};
          throw const FinanceReadInvalidated();
        }
      };
      await _show(tester, api, width: 390);
      await _tap(tester, 'Касса № 2');
      await _tap(tester, 'Открыть смену');
      await _tap(tester, 'Подтвердить');
      expect(api.writes.single.$1, '/receipts/shifts');
      expect(find.text('Смена № 13'), findsOneWidget);
      expect(find.text('Проверить результат'), findsNothing);
      expect(detailReads, 2);
      expect(find.text(formatMoney(168594)), findsWidgets);
    },
  );

  testWidgets('Карточка перечитывает обе части после смены версии списка', (
    tester,
  ) async {
    final api = _Api();
    bind(api);
    var calls = 0;
    api.beforeList = () async {
      if (++calls == 1) throw const FinanceReadInvalidated();
    };
    await _show(tester, api, home: const CashShiftsScreen(shiftId: 13));
    expect(api.reads.where((p) => p.endsWith('/13')), hasLength(2));
    expect(calls, 2);
    expect(find.text('Наличные по журналу'), findsOneWidget);
    expect(api.writes, isEmpty);
  });

  for (final scenario in [
    'отзыв',
    'офлайн',
    'обычная ошибка',
    'повторная смена версии',
  ]) {
    testWidgets('Карточка смены ограничивает повтор чтения — $scenario', (
      tester,
    ) async {
      final api = _Api();
      final sync = bind(api);
      var calls = 0;
      api.beforeDetail = () async {
        calls++;
        if (scenario == 'отзыв') sync.denied = true;
        if (scenario == 'офлайн') sync.offline = true;
        if (scenario == 'обычная ошибка') throw StateError('read failed');
        throw const FinanceReadInvalidated();
      };
      await _show(tester, api, home: const CashShiftsScreen(shiftId: 13));
      expect(calls, scenario == 'повторная смена версии' ? 2 : 1);
      expect(find.text('Наличные по журналу'), findsNothing);
      expect(api.writes, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  bool canSend(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;

  testWidgets(
    'Назад после открытия смены не показывает ошибку устаревшего списка',
    (tester) async {
      final server = _Api(shift: null);
      final vault = _ShiftVault();
      final opening = Completer<void>();
      final oldList = Completer<void>();
      final onReturn = Completer<void>();
      var saving = false;
      var outdated = 0;
      var returning = false;
      var checks = 0;
      final api = FinanceApi(
        Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (r, handler) async {
                final path = r.path.substring('/finance'.length);
                dynamic data;
                if (path == '/changes') {
                  data = {'revision': 'one', 'changed': false};
                } else if (r.method == 'POST') {
                  saving = true;
                  await opening.future;
                  data = await server.post(path, r.data);
                } else {
                  data = await server.get(path);
                  if (path == '/receipts/shifts') {
                    if (saving && !opening.isCompleted) {
                      outdated++;
                      await oldList.future;
                    } else if (returning) {
                      checks++;
                      await onReturn.future;
                    }
                  }
                }
                handler.resolve(
                  Response(requestOptions: r, statusCode: 200, data: data),
                );
              },
            ),
          ),
      )..enableOffline(vault, org: 1, offline: false, checkRights: () async {});
      addTearDown(vault.clear);
      addTearDown(api.close);
      await _show(tester, api);
      await _tap(tester, 'Касса № 2');
      await _tap(tester, 'Открыть смену');
      await _tap(tester, 'Подтвердить');
      expect(saving, isTrue);
      // Список начал читать старую версию до завершения POST.
      financeSyncFor(api)!.changed();
      await tester.pump(const Duration(milliseconds: 100));
      expect(outdated, 1);
      opening.complete();
      await tester.pumpAndSettle();
      expect(find.text('Смена № 13'), findsOneWidget);
      oldList.complete();
      await tester.pumpAndSettle();

      returning = true;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(checks, 1);
      expect(find.text('Данные изменились. Обновите страницу.'), findsNothing);
      expect(find.text('Проверить результат'), findsNothing);
      onReturn.complete();
      await tester.pumpAndSettle();
      expect(find.text('Касса № 2 · № 13'), findsOneWidget);
      expect(server.writes.single.$1, '/receipts/shifts');
      api.close();
    },
  );

  for (final change in ['отзыв прав', 'офлайн', 'другая организация']) {
    testWidgets('Смена версии списка и $change исключают повторный GET', (
      tester,
    ) async {
      final api = _Api();
      final sync = bind(api);
      await _show(tester, api);
      final blocked = Completer<void>();
      api.beforeList = () async {
        await blocked.future;
        throw const FinanceReadInvalidated();
      };
      sync.changed();
      await tester.pump();
      expect(api.reads, hasLength(2));
      switch (change) {
        case 'отзыв прав':
          sync.revoke();
        case 'офлайн':
          sync.offline = true;
        case 'другая организация':
          await _show(tester, _Api(shift: null));
      }
      blocked.complete();
      await tester.pumpAndSettle();
      expect(find.text('Касса № 2 · № 13'), findsNothing);
      expect(api.reads, hasLength(2));
      expect(api.writes, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Второе изменение списка требует ручного чтения без цикла', (
    tester,
  ) async {
    final api = _Api();
    final sync = bind(api);
    await _show(tester, api);
    api.beforeList = () async => throw const FinanceReadInvalidated();
    sync.changed();
    await tester.pumpAndSettle();
    expect(api.reads, hasLength(3));
    expect(find.text('Данные изменились. Обновите страницу.'), findsOneWidget);
    expect(find.text('Касса № 2 · № 13'), findsNothing);
    api.beforeList = null;
    await _tap(tester, 'Проверить результат');
    expect(api.reads, hasLength(4));
    expect(find.text('Касса № 2 · № 13'), findsOneWidget);
    expect(api.writes, isEmpty);
  });

  for (final source in ['сервер', 'снимок', 'офлайн']) {
    testWidgets(
      'Потерянный ответ открытия · ключ для следующей смены · $source',
      (t) async {
        final api = _Api(shift: null)..loseReply = true;
        final sync = bind(api);
        await _show(t, api);
        await _tap(t, 'Касса № 2');
        await _tap(t, 'Открыть смену');
        await _tap(t, 'Подтвердить');
        final first = api.writes.single.$2['request_id'];
        expect(first, isNotEmpty);

        // Ответ на POST утерян. Смена открыта, затем на другой
        // сессии того же кассира её успели закрыть.
        if (source == 'снимок') sync.snapshotTime = DateTime(2026, 4, 4);
        if (source == 'офлайн') sync.disconnect();
        sync.changed();
        await t.pumpAndSettle();
        expect(find.text('Ваша смена'), findsOneWidget);
        api.shift = {
          ..._openShift,
          'status': 'closed',
          'counted_cents': 350000,
          'difference_cents': 0,
          'can_close': false,
        };
        sync.snapshotTime = null;
        sync.reconnect();
        await t.pumpAndSettle();
        expect(find.text('Ваша смена'), findsNothing);
        expect(api.writes, hasLength(1));

        api.loseReply = false;
        await _tap(t, 'Открыть смену');
        await _tap(t, 'Подтвердить');
        expect(api.writes, hasLength(2));
        final next = api.writes.last.$2['request_id'];
        expect(next, isNotEmpty);
        expect(next, source == 'сервер' ? isNot(first) : equals(first));
      },
    );
  }

  testWidgets('Список смен не повторяет отказ в доступе', (tester) async {
    final api = _Api();
    final sync = bind(api);
    await _show(tester, api);
    final request = RequestOptions(path: '/receipts/shifts');
    api.beforeList = () async => throw DioException.badResponse(
      statusCode: 403,
      requestOptions: request,
      response: Response(requestOptions: request, statusCode: 403),
    );
    sync.changed();
    await tester.pumpAndSettle();
    expect(api.reads, hasLength(2));
    expect(find.textContaining('Недостаточно прав'), findsOneWidget);
    expect(find.text('Касса № 2 · № 13'), findsNothing);
    expect(api.writes, isEmpty);
  });

  testWidgets('Сохранённая карточка не снимает известную паузу кассы', (
    tester,
  ) async {
    final api = _Api(shift: {..._openShift, 'enabled': false});
    final sync = bind(api);
    await _show(tester, api, home: const CashShiftsScreen(shiftId: 13));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CashShiftsScreen)),
      listen: false,
    );
    expect(container.read(cashierPausedProvider), isTrue);
    api.shift = {..._openShift, 'enabled': true};
    sync.snapshotTime = DateTime(2026, 4, 4);
    sync.changed();
    await tester.pumpAndSettle();
    expect(find.text('Смена № 13'), findsOneWidget);
    expect(container.read(cashierPausedProvider), isTrue);
    sync.snapshotTime = null;
    sync.reconnect();
    await tester.pumpAndSettle();
    expect(container.read(cashierPausedProvider), isFalse);
    expect(api.writes, isEmpty);
  });

  testWidgets('Открытие сверяет занятость кассы без сигнала об изменении', (
    tester,
  ) async {
    final api = _Api(shift: null);
    bind(api);
    await _show(tester, api);
    await _tap(tester, 'Касса № 2');
    await _tap(tester, 'Открыть смену');
    api.shift = _openShift;
    await _tap(tester, 'Подтвердить');
    expect(api.writes, isEmpty);
    expect(find.text('Касса № 2 · № 13'), findsOneWidget);
  });

  testWidgets('Перед закрытием сверяем остаток даже без уведомления', (
    tester,
  ) async {
    final api = _Api();
    bind(api);
    await _show(tester, api, home: const CashShiftsScreen(shiftId: 13));
    await _tap(tester, 'Закрыть смену');
    await tester.enterText(find.byKey(const ValueKey('counted')), '3500');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    api.shift = {..._openShift, 'expected_cents': 350001, 'last_entry_id': 138};
    await _tap(tester, 'Подтвердить');
    expect(api.writes, isEmpty);
    expect(find.textContaining('Смена изменилась.'), findsOneWidget);
    expect(find.text('3500'), findsOneWidget);
    expect(canSend(tester), isFalse);
  });

  testWidgets(
    'Список обновляет отобранные смены, сохраняет фильтр и открывает общую очередь',
    (tester) async {
      final api = _Api();
      final sync = bind(api)..pending = 2;
      await _show(tester, api);
      await _tap(tester, 'На проверке · 2');
      expect(sync.queueOpened, isTrue);
      await _tap(tester, 'Требуют внимания');
      expect(find.text('Касса № 2 · № 13'), findsNothing);
      api.shift = {..._openShift, 'needs_review': true};
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('Касса № 2 · № 13'), findsOneWidget);
      expect(
        tester.widget<FilterChip>(find.byType(FilterChip)).selected,
        isTrue,
      );
      await _tap(tester, 'Касса № 2 · № 13');
      api.shift = {..._openShift, 'expected_cents': 460055};
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text(formatMoney(460055)), findsOneWidget);
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets(
    'Кассовая операция во время подтверждения не затирает пересчёт и блокирует старую версию',
    (tester) async {
      final api = _Api();
      final sync = bind(api);
      await _show(tester, api, home: const CashShiftsScreen(shiftId: 13));
      await _tap(tester, 'Закрыть смену');
      await tester.enterText(find.byKey(const ValueKey('counted')), '3500');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Пересчёт в офисе');
      sync.changed();
      await tester.pumpAndSettle();
      expect(canSend(tester), isTrue);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      api.shift = {
        ..._openShift,
        'expected_cents': 350001,
        'last_entry_id': 138,
      };
      sync.changed();
      await tester.pumpAndSettle();
      await _tap(tester, 'Подтвердить');
      expect(api.writes, isEmpty);
      expect(find.textContaining('Смена изменилась.'), findsOneWidget);
      expect(find.text('3500'), findsOneWidget);
      expect(find.text('Пересчёт в офисе'), findsOneWidget);
      expect(find.text('Недостача ${formatMoney(1)}'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('counted')), '3500,01');
      await tester.pumpAndSettle();
      expect(canSend(tester), isFalse);
      await _tap(tester, 'Новые данные проверены');
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      await _tap(tester, 'Подтвердить');
      expect(api.writes.single.$2['last_entry_id'], 138);
      expect(api.writes.single.$2['expected_cents'], 350001);
    },
  );

  testWidgets(
    'Локальный черновик закрытия без файла, восстановление и явное подтверждение после подключения',
    (tester) async {
      final api = _Api();
      final sync = bind(api)..offline = true;
      await _show(tester, api, home: const CashShiftsScreen(shiftId: 13));
      await _tap(tester, 'Закрыть смену');
      expect(find.text('Без сети'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('counted')), '3450');
      await tester.pumpAndSettle();
      await _tap(tester, 'Бухгалтер');
      await tester.enterText(find.byType(TextField).last, 'Подсчитано дважды');
      await _tap(tester, 'Петрова');
      await _tap(tester, 'Сохранить черновик');
      expect(sync.drafts.keys.single, 'ui/receipts/shift/13/close');
      final saved = sync.drafts.values.single;
      expect(saved['reviewer'], 6);
      expect(saved['receiver'], 8);
      expect(saved['counted'], '3450');
      expect(saved.containsKey('document_name'), isFalse);
      expect(saved.containsKey('document_base64'), isFalse);
      expect(canSend(tester), isFalse);
      saved['had_document'] = true;
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, 'Закрыть смену');
      await _tap(tester, 'Восстановить черновик');
      expect(find.text('Подсчитано дважды'), findsOneWidget);
      expect(find.textContaining('Выберите документ заново'), findsOneWidget);
      sync.reconnect();
      await tester.pumpAndSettle();
      expect(api.writes, isEmpty);
      expect(canSend(tester), isFalse);
      await _tap(tester, 'Убрать файл');
      expect(canSend(tester), isTrue);
      await _tap(tester, 'Закрыть с передачей на сверку');
      await _tap(tester, 'Подтвердить');
      expect(api.writes.single.$2['reviewer_id'], 6);
      expect(api.writes.single.$2['receiver_id'], 8);
      expect(sync.drafts, isEmpty);
    },
  );

  testWidgets(
    'Обновление справочника снимает недоступного проверяющего, ошибка видна',
    (tester) async {
      final api = _Api();
      final sync = bind(api)..failSave = true;
      await _show(tester, api);
      await _tap(tester, 'Касса № 2 · № 13');
      api.reviewers = [
        {'id': 7, 'name': 'Второй бухгалтер'},
      ];
      sync.changed();
      await tester.pumpAndSettle();
      await _tap(tester, 'Закрыть смену');
      await tester.enterText(find.byKey(const ValueKey('counted')), '3499');
      await tester.pumpAndSettle();
      await _tap(tester, 'Второй бухгалтер');
      await tester.enterText(find.byType(TextField).last, 'Требуется проверка');
      await _tap(tester, 'Сохранить черновик');
      expect(
        find.textContaining('Не удалось сохранить черновик'),
        findsOneWidget,
      );
      api.failRead = true;
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('Проверить результат'), findsOneWidget);
      expect(canSend(tester), isFalse);
      api.failRead = false;
      api.reviewers = [];
      await _tap(tester, 'Проверить результат');
      expect(find.textContaining('Нет доступных проверяющих'), findsOneWidget);
      expect(find.text('Требуется проверка'), findsOneWidget);
      expect(canSend(tester), isFalse);
      expect(api.writes, isEmpty);
    },
  );

  for (final receive in [true, false]) {
    final action = receive ? 'receive' : 'review';
    testWidgets(
      'Обновление смены блокирует $action, отзыв доступа скрывает форму',
      (tester) async {
        final api = _Api(
          shift: {
            ..._openShift,
            'status': 'closed',
            'counted_cents': 350000,
            'difference_cents': 0,
            'can_close': false,
            'can_$action': true,
          },
        );
        final sync = bind(api);
        await _show(tester, api, home: const CashShiftsScreen(shiftId: 13));
        await _tap(tester, receive ? 'Принять кассу' : 'Подтвердить сверку');
        final text = receive ? '3500' : 'Проверили документы';
        await tester.enterText(find.byType(TextField), text);
        await tester.pumpAndSettle();
        expect(canSend(tester), isTrue);
        await _tap(tester, 'Сохранить черновик');
        expect(sync.drafts.keys.single, 'ui/receipts/shift/13/$action');
        api.shift = {...api.shift!, 'version': 3, 'can_$action': false};
        sync.changed();
        await tester.pumpAndSettle();
        expect(
          find.textContaining('действие больше недоступно'),
          findsOneWidget,
        );
        expect(find.text(text), findsOneWidget);
        expect(canSend(tester), isFalse);
        sync.revoke();
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(api.writes, isEmpty);
      },
    );
  }
}
