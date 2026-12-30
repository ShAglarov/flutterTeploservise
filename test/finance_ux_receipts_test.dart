import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_guide.dart';
import 'package:teploservice_flutter/finance/receipts/screens.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

import 'cohesion_finance_assertions.dart';

const _office = 'Касса центрального отделения на Набережной';
const _account = {
  'id': 42,
  'name': _office,
  'opening_date': '2026-03-01',
  'kind': 'cash',
  'active': true,
  'cashiers': [
    {'id': 8, 'name': 'Петрова Анна Ивановна'},
  ],
};
const _cashShift = {
  'id': 13,
  'account_id': 42,
  'name': _office,
  'cashier_id': 4,
  'cashier_name': 'Иванов',
  'status': 'open',
  'opened_at': '2026-04-04T13:12:34+03:00',
  'opening_cents': 50000,
  'income_cents': 300000,
  'expense_cents': 0,
  'expected_cents': 350000,
  'version': 2,
  'last_entry_id': 137,
  'pending_count': 0,
  'can_close': true,
};

const _cash = {
  'id': 22,
  'amount_cents': 300000,
  'advance_cents': 0,
  'payment_document_id': 123,
  'payment_date': '2026-04-04',
  'cashier_name': 'Иванов',
  'status': 'posted',
  'method': 'cashier',
  'channel': 'manual',
  'account_number': '00123',
  'version': 2,
  'can_allocate': true,
  'allowed_directions': ['uk', 'rso'],
};
final _bank = {
  ..._cash,
  'id': 23,
  'status': 'bank',
  'method': 'bank',
  'bank_name': 'Областной банк жилищного хозяйства',
  'candidate_id': 87,
  'candidate_status': 'pending',
  'can_attach_bank_proof': true,
};

class _Api extends FinanceApi {
  _Api() : super(Dio());
  Map<String, dynamic>? shift;
  Map<String, dynamic> cash = _cash;
  final writes = <(String, Map<String, dynamic>)>[];
  RouteSettings? target;
  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async =>
      switch (path) {
        '/receipts/shifts' => {
          'accounts': [_account],
          'reviewers': [
            {'id': 7, 'name': 'Главный бухгалтер'},
          ],
          'shifts': [?shift],
        },
        '/receipts/shifts/13' => shift!,
        '/receipts/payments' => [_cash, _bank],
        '/receipts/payments/22' => cash,
        '/accounts' => [_account],
        '/receipts/payments/23' => _bank,
        '/context' => {'today': '2026-04-05'},
        _ => throw StateError(path),
      };

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    writes.add((path, data as Map<String, dynamic>));
    return switch (path) {
      '/receipts/shifts' => shift = _cashShift,
      '/receipts/payments/22/review' => cash = _cash,
      '/receipts/shifts/13/close' => shift = {
        ..._cashShift,
        'status': 'closed',
        'counted_cents': data['counted_cents'],
        'difference_cents': data['counted_cents'] - 350000,
        'needs_review': true,
        'can_close': false,
      },
      _ => throw StateError(path),
    };
  }
}

Future<void> _show(
  WidgetTester t,
  _Api api, {
  Widget home = const CashShiftsScreen(),
  bool dark = false,
  bool cashier = true,
  double scale = 1.8,
}) async {
  t.view.physicalSize = const Size(320, 640);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        outboxActorScopeProvider.overrideWithValue(
          const OutboxActorScope(organizationId: 1, userId: 4),
        ),
        outboxActiveItemsProvider.overrideWith((_) => Stream.value(const [])),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            permissions: {
              'finance.read': true,
              'finance.post': true,
              'finance.correct': true,
              'finance.cashier': cashier,
              'account.read': cashier,
              'account.create': cashier,
            },
          ),
        ),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: home,
        onGenerateRoute: (settings) {
          api.target = settings;
          return MaterialPageRoute<void>(builder: (_) => const Scaffold());
        },
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _reveal(WidgetTester t, Finder target) async {
  if (!target.tryEvaluate()) {
    await t.scrollUntilVisible(
      target,
      220,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _tap(WidgetTester t, String label) async {
  final target = find.text(label);
  await _reveal(t, target);
  await t.tap(target);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void main() {
  testWidgets('3.05 · сверка чека на 320 px при 150%', (tester) async {
    final api = _Api()
      ..cash = {
        ..._cash,
        'status': 'pending',
        'needs_review': true,
        'can_review': true,
      };
    await _show(
      tester,
      api,
      home: const CashReceiptScreen(paymentId: 22),
      scale: 1.5,
    );
    await expectWrappedAction(tester, 'Разобрать расхождение');
    expect(api.writes, isEmpty);
  });

  for (final dark in [false, true]) {
    testWidgets(
      '320 px, шрифт 180%, ${dark ? "тёмная" : "светлая"} тема. Смена и пересчёт',
      (t) async {
        final api = _Api();
        await _show(t, api, dark: dark);
        expect(
          t.widget<FinanceGuide>(find.byType(FinanceGuide)).topic,
          'receipts',
        );
        await _tap(t, 'Как это работает');
        expect(
          find.textContaining('проверьте очередь устройств'),
          findsOneWidget,
        );
        await t.tap(find.byTooltip('Закрыть подсказку'));
        await t.pumpAndSettle();
        await _tap(t, _office);
        await _tap(t, 'Открыть смену');
        expect(api.writes, isEmpty);
        await _tap(t, 'Подтвердить');
        expect(api.writes.single.$2['account_id'], 42);
        expect(find.text('Наличные по журналу'), findsOneWidget);
        await _reveal(t, find.text('Принять оплату'));
        await _tap(t, 'Закрыть смену');
        final amount = find.byKey(const ValueKey('counted'));
        await _reveal(t, amount);
        await t.enterText(amount, '3499,99');
        await t.pumpAndSettle();
        expect(find.text('Недостача ${formatMoney(1)}'), findsOneWidget);
        await _tap(t, 'Главный бухгалтер');
        final note = find.byType(TextField).last;
        await _reveal(t, note);
        await t.enterText(note, 'Пересчитали дважды');
        await t.pumpAndSettle();
        await _tap(t, 'Петрова Анна Ивановна');
        expect(
          find.textContaining('До этого касса будет занята'),
          findsOneWidget,
        );
        await _tap(t, 'Закрыть с передачей на сверку');
        expect(api.writes, hasLength(1));
        await _tap(t, 'Подтвердить');
        expect(api.writes, hasLength(2));
        expect(api.writes.last.$2['counted_cents'], 349999);
        expect(api.writes.last.$2['reviewer_id'], 7);
        expect(api.writes.last.$2['receiver_id'], 8);
      },
    );
  }

  testWidgets('Безналичная оплата ведёт к конкретной банковской сверке', (
    t,
  ) async {
    final api = _Api();
    await _show(t, api, dark: true);
    await _tap(t, 'Оплаты жильцов');
    await _reveal(t, find.text('Касса · № 22'));
    expect(find.text('Наличные'), findsOneWidget);
    await _tap(t, 'Банк · № 23');
    expect(find.text('Безналичная оплата'), findsOneWidget);
    expect(find.textContaining('Остаток кассы не меняется'), findsOneWidget);
    expect(find.text('Распределить по направлениям'), findsNothing);
    await _tap(t, 'Приложить подтверждение зачисления');
    await _reveal(t, find.text('Передать на сверку'));
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await t.pageBack();
    await t.pumpAndSettle();
    await _tap(t, 'Банковская сверка');
    expect(api.target?.name, '/finance/bank');
    expect(api.target?.arguments, 87);
    expect(api.writes, isEmpty);
  });

  testWidgets('Доли чека остаются разборчивыми при крупном шрифте', (t) async {
    final api = _Api();
    await _show(t, api, home: const CashReceiptScreen(paymentId: 22));
    await _tap(t, 'Распределить по направлениям');
    final uk = find.byKey(const ValueKey('receipt-direction-uk'));
    await _reveal(t, uk);
    await t.enterText(uk, '1800');
    await t.pumpAndSettle();
    await _tap(t, 'Остаток');
    expect(find.text('Сумма совпадает с чеком'), findsOneWidget);
    final rso = find.byKey(const ValueKey('receipt-direction-rso'));
    expect(t.widget<TextField>(rso).controller!.text, '1200,00');
    expect(api.writes, isEmpty);
  });

  testWidgets('Сотруднику без прав кассира не предлагается приём платежей', (
    t,
  ) async {
    final api = _Api()..shift = {..._cashShift, 'can_close': false};
    await _show(
      t,
      api,
      cashier: false,
      home: const CashShiftsScreen(shiftId: 13),
    );
    await _reveal(t, find.text('Оплаты смены'));
    expect(find.text('Принять оплату'), findsNothing);
    expect(find.text('Закрыть смену'), findsNothing);
    expect(api.writes, isEmpty);
  });

  testWidgets('Проверка суммы при передаче кассы с открытой клавиатурой', (
    t,
  ) async {
    final api = _Api()
      ..shift = {
        ..._cashShift,
        'status': 'closed',
        'can_close': false,
        'can_receive': true,
        'receiver_id': 9,
        'counted_cents': 350000,
        'difference_cents': 0,
      };
    await _show(t, api, dark: true);
    expect(find.text('Касса для приёмки'), findsOneWidget);
    await _tap(t, '$_office · № 13');
    await _tap(t, 'Принять кассу');
    final field = find.byKey(const ValueKey('counted'));
    await _reveal(t, field);
    t.view.viewInsets = const FakeViewPadding(bottom: 270);
    await t.enterText(field, '3499');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.textContaining('Суммы различаются'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await t.enterText(field, '3500');
    await t.pumpAndSettle();
    expect(find.text('Суммы совпадают'), findsOneWidget);
    expect(
      t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    expect(api.writes, isEmpty);
  });

  testWidgets('Сверка показывает последствия и не создаёт лишний приход', (
    t,
  ) async {
    final api = _Api()
      ..cash = {
        ..._cash,
        'status': 'pending',
        'needs_review': true,
        'can_review': true,
        'can_post': true,
        'review_reason': 'Чек поступил после закрытия смены',
      };
    await _show(t, api, home: const CashReceiptScreen(paymentId: 22));
    await _tap(t, 'Разобрать расхождение');
    await _tap(t, 'Провести в кассе');
    expect(find.textContaining('ещё не учли их'), findsOneWidget);
    await _tap(t, _office);
    expect(find.textContaining('от 01.03.2026 до 05.04.2026'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await _tap(t, 'Закрыть без движения денег');
    expect(find.text('Указать дату проведения'), findsNothing);
    final reason = find.byType(TextField);
    await _reveal(t, reason);
    await t.enterText(reason, 'Учтено при пересчёте');
    await t.pumpAndSettle();
    await _tap(t, 'Завершить сверку');
    expect(api.writes, isEmpty);
    await _tap(t, 'Подтвердить');
    expect(api.writes.single.$1, '/receipts/payments/22/review');
    expect(api.writes.single.$2, {
      'action': 'resolve',
      'version': 2,
      'reason': 'Учтено при пересчёте',
    });
  });
}
