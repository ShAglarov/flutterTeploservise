import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_guide.dart';
import 'package:teploservice_flutter/finance/payroll/payments.dart';
import 'package:teploservice_flutter/finance/payroll/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';

import 'cohesion_finance_assertions.dart';
import 'offline/fake_adapter.dart';

class _Access extends PermissionStateNotifier {
  _Access(this.role);
  final String role;

  @override
  PermissionSnapshot build() =>
      PermissionSnapshot(isLoaded: true, permissions: {role: true});
}

const _staff = {
  'id': 8,
  'version': 1,
  'user_id': 9,
  'account_id': 5,
  'name': 'Анна Орлова',
  'number': 'Т-9',
  'kind': 'staff',
  'workplace': 'Участок 3',
  'direction': 'uk',
  'accountant_id': 3,
  'tracking_from': '2026-03-01',
  'starts_on': '2026-03-01',
  'debt_cents': 1800000,
  'available_cents': 1800000,
  'reserved_cents': 0,
  'overdue_cents': 0,
  'paid_cents': 0,
  'opening_cents': 0,
  'expected_cents': 4200000,
  'advance_cents': 0,
  'overpaid_cents': 0,
  'terms': [
    {
      'effective_on': '2026-03-01',
      'gross_cents': 7000000,
      'source': 'Договор',
      'first_end_day': 15,
      'first_pay_day': 25,
      'final_pay_day': 10,
    },
  ],
  'accruals': [
    {
      'id': 2,
      'part': 'first',
      'month': '2026-03-01',
      'net_cents': 1800000,
      'paid_cents': 0,
      'reserved_cents': 0,
      'basis': 'Табель',
      'accrued_on': '2026-03-15',
      'due_on': '2026-03-25',
    },
  ],
  'periods': [
    {
      'id': 4,
      'version': 3,
      'month': '2026-03-01',
      'part': 'final',
      'starts_on': '2026-03-16',
      'ends_on': '2026-03-31',
      'accrued_on': '2026-03-31',
      'due_on': '2026-04-10',
      'status': 'waiting',
      'remaining_cents': 4200000,
      'reason': 'Проверьте итог месяца',
    },
  ],
};

Future<FakeAdapter> _show(
  WidgetTester tester,
  Widget home, {
  String role = 'payroll.manage',
  bool narrow = false,
  double narrowWidth = 340,
  double narrowScale = 1.65,
  bool dark = false,
  bool newEmployee = false,
}) async {
  tester.view.physicalSize = narrow
      ? Size(narrowWidth, 750)
      : const Size(810, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final adapter = FakeAdapter();
  void reply(String path, Object value) =>
      adapter.on('GET', '/api/v1/finance$path', (_) => FakeReply(200, value));
  reply('/payroll/cards', {
    'today': '2026-04-01',
    'contracts': [if (!newEmployee) _staff],
    'unconfigured': [
      if (newEmployee) {'id': 9, 'name': 'Анна Орлова'},
    ],
  });
  reply('/payroll/payment-accounts', [
    {'id': 5, 'kind': 'bank', 'name': 'Банк'},
  ]);
  reply('/payroll/payments', [
    {
      'id': 88,
      'sheet_id': 7,
      'account_id': 5,
      'account_name': 'Банк',
      'kind': 'bank',
      'status': 'prepared',
      'version': 2,
      'amount_cents': 1800000,
      'paid_cents': 0,
      'user_id': 9,
      'name': 'Анна Орлова',
      'actions': ['paid', 'transit', 'rejected', 'cancelled'],
    },
  ]);
  reply('/payroll/accountants', {
    'eligible': [
      {'id': 3, 'name': 'Бухгалтер'},
    ],
  });
  reply('/accounts', []);
  reply('/context', {'organization_id': 1, 'timezone': 'Europe/Moscow'});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(FinanceApi(fakeDio(adapter))),
        permissionStateProvider.overrideWith(() => _Access(role)),
        currentOrganizationProvider.overrideWithBuild((_, _) => 1),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(narrow ? narrowScale : 1)),
          child: child!,
        ),
        onGenerateRoute: (settings) {
          if (settings.name != FinanceInsightRequest.route) return null;
          final request = settings.arguments! as FinanceInsightRequest;
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => Scaffold(body: Text('Анализ ${request.topic}')),
          );
        },
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return adapter;
}

Future<void> _tap(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('3.05 · ведомость на 320 px при 150%', (tester) async {
    await _show(
      tester,
      const PayrollPaymentsScreen(contractId: 8),
      narrow: true,
      narrowWidth: 320,
      narrowScale: 1.5,
      dark: true,
    );
    await tester.enterText(
      find.byKey(const ValueKey('Основание ведомости')),
      'Табель № 12',
    );
    await tester.pumpAndSettle();
    await expectWrappedAction(tester, 'Проверить распределение');
  });

  testWidgets('3.05 · отступы карточки сотрудника на 320 px при 150%', (
    tester,
  ) async {
    await _show(
      tester,
      const PayrollScreen(userId: 9),
      narrow: true,
      narrowWidth: 320,
      narrowScale: 1.5,
    );
    final panel = find.ancestor(
      of: find.text('Осталось выплатить').first,
      matching: find.byType(IosGlassCard),
    );
    final card = tester.widget<IosGlassCard>(panel);
    expect(card.padding, const EdgeInsets.all(16));
    expect(card.margin, const EdgeInsets.only(bottom: 12));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Справка и Pulse AI открываются в разделе расчётов по праву чтения',
    (tester) async {
      await _show(
        tester,
        const PayrollScreen(),
        role: 'payroll.read',
        narrow: true,
        dark: true,
      );
      await _tap(tester, 'Как это работает');
      expect(find.textContaining('В поиске укажите имя'), findsOneWidget);
      await tester.tap(find.byTooltip('Закрыть подсказку'));
      await tester.pumpAndSettle();
      await _tap(tester, 'Pulse AI');
      expect(find.text('Анализ payroll'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Начало работы на узком экране ведёт к настройке договора', (
    tester,
  ) async {
    final server = await _show(
      tester,
      const PayrollScreen(),
      newEmployee: true,
      narrow: true,
    );
    expect(find.byKey(const ValueKey('finance-ai-payroll')), findsNothing);
    await tester.dragUntilVisible(
      find.text('Анна Орлова · № 9'),
      find.byType(ListView).first,
      const Offset(0, -360),
    );
    await _tap(tester, 'Анна Орлова · № 9');
    await _tap(tester, 'Настроить оплату');
    expect(find.text('Договор и даты'), findsOneWidget);
    await _tap(tester, 'Штат');
    await _tap(tester, 'ГПХ');
    expect(find.text('ГПХ'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('due_days')));
    await _tap(tester, 'Проверить расчёт');
    expect(find.text('Проверьте выделенные поля'), findsOneWidget);
    expect(find.byKey(const ValueKey('number')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(server.calls.where((v) => v.startsWith('POST')), isEmpty);
  });

  testWidgets(
    'Сверка удержаний показывает одну копейку и вычитает первую часть ровно один раз',
    (tester) async {
      final server = await _show(
        tester,
        const PayrollScreen(userId: 9),
        dark: true,
      );
      await _tap(tester, 'Подтвердить расчёт');
      Future<void> enter(String name, String value) async {
        final f = find.byKey(ValueKey(name));
        await tester.ensureVisible(f);
        await tester.enterText(f, value);
        await tester.pumpAndSettle();
      }

      await enter('net_cents', '60000,01');
      await enter('gross_cents', '70000,01');
      await _tap(tester, 'Добавить удержание');
      await enter('type_0', 'Удержание по документу');
      await enter('amount_0', '9999,99');
      expect(
        find.textContaining('Расхождение ${formatMoney(1)}'),
        findsOneWidget,
      );
      await enter('amount_0', '10000');
      expect(find.textContaining('Расхождение'), findsNothing);
      expect(find.text('Всего удержаний'), findsOneWidget);
      expect(find.text(formatMoney(1000000)), findsOneWidget);
      expect(find.text('К начислению сейчас'), findsOneWidget);
      expect(find.text(formatMoney(4200001)), findsOneWidget);
      await _tap(tester, 'Убрать последнее удержание');
      expect(find.text('Всего удержаний'), findsNothing);
      expect(
        find.textContaining('Расхождение ${formatMoney(1000000)}'),
        findsOneWidget,
      );
      await _tap(tester, 'Добавить удержание');
      expect(find.text('Удержание по документу'), findsNothing);
      expect(server.calls.where((v) => v.startsWith('POST')), isEmpty);
    },
  );

  testWidgets(
    'Бухгалтеру без выдачи доступна подготовка с раздельной проверкой суммы',
    (tester) async {
      final server = await _show(tester, const PayrollScreen(userId: 9));
      expect(find.text('Выплатить'), findsNothing);
      await _tap(tester, 'Подготовить выплату');
      expect(find.text('Откуда выплатить'), findsOneWidget);
      expect(find.text('Кому и сколько'), findsOneWidget);
      expect(find.text('Укажите основание ведомости.'), findsOneWidget);
      await _tap(tester, 'Часть суммы');
      expect(find.byKey(const ValueKey('Сумма, ₽')), findsOneWidget);
      expect(find.text('Подтвердить выдачу'), findsNothing);
      expect(server.calls.where((v) => v.startsWith('POST')), isEmpty);
    },
  );

  testWidgets(
    'Из сверки выплата открывается только для чтения даже с правом выдачи',
    (tester) async {
      final server = await _show(
        tester,
        const PayrollPaymentsScreen(paymentId: 88, readOnly: true),
        role: 'payroll.pay',
      );
      expect(find.textContaining('Анна Орлова'), findsOneWidget);
      expect(find.text('Подтвердить выдачу'), findsNothing);
      expect(find.text('Отменить подготовку'), findsNothing);
      expect(find.text('Списание по всей ведомости'), findsNothing);
      expect(find.text('Отказ банка'), findsNothing);
      expect(server.calls.where((v) => v.startsWith('POST')), isEmpty);
    },
  );

  testWidgets(
    'Крупный шрифт и клавиатура не мешают заполнить основание ведомости',
    (tester) async {
      final server = await _show(
        tester,
        const PayrollPaymentsScreen(contractId: 8),
        narrow: true,
        dark: true,
      );
      const basis = ValueKey('Основание ведомости');
      final field = find.byKey(basis);
      await tester.dragUntilVisible(
        field,
        find.byType(ListView).first,
        const Offset(0, -240),
      );
      await tester.enterText(field, 'Табель № 12');
      tester.view.viewInsets = const FakeViewPadding(bottom: 360);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Табель № 12'), findsOneWidget);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('Укажите основание ведомости.'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Проверить распределение'),
            )
            .onPressed,
        isNotNull,
      );
      expect(server.calls.where((v) => v.startsWith('POST')), isEmpty);
    },
  );

  for (final role in ['payroll.manage', 'payroll.read']) {
    testWidgets(
      'Права $role ограничивают действия даже при старом списке операций',
      (tester) async {
        await _show(
          tester,
          const PayrollPaymentsScreen(paymentId: 88),
          role: role,
          narrow: true,
          dark: true,
        );
        expect(find.textContaining('Анна Орлова'), findsOneWidget);
        expect(
          find.text('Отменить подготовку'),
          role == 'payroll.manage' ? findsOneWidget : findsNothing,
        );
        expect(find.text('Подтвердить выдачу'), findsNothing);
        expect(find.text('Списание по всей ведомости'), findsNothing);
        expect(find.text('Отказ банка'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
