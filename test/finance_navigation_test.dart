import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/destinations.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/finance/payroll/payments.dart';
import 'package:teploservice_flutter/finance/payroll/screens.dart';
import 'package:teploservice_flutter/finance/receipts/screens.dart';
import 'package:teploservice_flutter/finance/route_arguments.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

class _Api extends FinanceApi {
  _Api() : super(Dio());
  final paths = <String>[];
  final versions = <Map<String, dynamic>>[];
  Map<String, dynamic>? paidQuery;
  final settings = <String, dynamic>{
    'enabled': true,
    'permissions': ['finance.manage'],
    'today': '2026-06-02',
    'timezone': 'Europe/Moscow',
  };
  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    paths.add(path);
    if (path == '/payroll/payments') {
      paidQuery = query;
      return <Map<String, dynamic>>[];
    }
    if (path == '/journal/counts') return [];
    if (path == '/cash-desks/routing') {
      return {'organization_id': 1, 'revision': 0, 'accounts': []};
    }
    if (path == '/cash-desks/summary') {
      const empty = <String, dynamic>{
        'bank_income_cents': 0,
        'bank_refund_cents': 0,
      };
      return {
        'today': settings['today'],
        'from_date': '2026-06-01',
        'to_date': settings['today'],
        'desks': [],
        'bank_total': empty,
        'separate_bank': empty,
      };
    }
    if (path == '/policy') {
      return {
        'versions': versions,
        'today': settings['today'],
        'active': versions.firstOrNull?['version'],
      };
    }
    if (path == '/readiness') {
      return {
        'date_from': '2026-11-01',
        'date_to': '2026-11-30',
        'timezone': 'Europe/Moscow',
        'ready': false,
        'checks': [
          {
            'title': 'Сверка с банком',
            'status': 'warning',
            'detail': 'Не подтверждено',
          },
        ],
        'accounts': [],
      };
    }
    if (path != '/context') throw StateError(path);
    return settings;
  }

  @override
  Future<dynamic> put(String path, [Object? data]) async {
    if (path == '/policy') {
      final record = data as Map;
      expect(record['version'], versions.length);
      expect(record['effective_on'], settings['today']);
      versions.insert(0, {
        ...record.cast<String, dynamic>(),
        'version': versions.length + 1,
        'approved_name': 'Ирина',
      });
      return versions.first;
    }
    expect(path, '/settings');
    paths.add(path);
    settings.addAll(data! as Map<String, dynamic>);
    return settings;
  }
}

PermissionSnapshot _allow(List<String> codes) => PermissionSnapshot(
  isLoaded: true,
  isAdmin: true,
  permissions: {for (final k in codes) k: true},
);

Future<ProviderContainer> _show(
  WidgetTester tester,
  _Api api, {
  OrganizationFunction mode = OrganizationFunction.both,
  Widget home = const FinanceHome(initial: MoneyPage.tools),
  List<String> grants = const ['finance.manage', 'finance.read'],
}) async {
  final scope = ProviderContainer(
    overrides: [
      tenantSessionProvider.overrideWithValue(3),
      currentOrganizationProvider.overrideWithBuild((_, _) => 1),
      currentOrganizationFunctionProvider.overrideWithBuild((_, _) => mode),
      permissionStateProvider.overrideWithBuild((_, _) => _allow(grants)),
      financeApiProvider.overrideWithValue(api),
    ],
  );
  addTearDown(scope.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: scope,
      child: MaterialApp(onGenerateRoute: financeRoute, home: home),
    ),
  );
  await tester.pumpAndSettle();
  return scope;
}

void main() {
  for (final (route, path, grant, enabled, mode) in [
    ('cash-desks', 'summary', 'finance.read', true, OrganizationFunction.both),
    (
      'cash-desks',
      'summary',
      'finance.cashier',
      false,
      OrganizationFunction.uk,
    ),
    (
      'bank-routing',
      'routing',
      'finance.manage',
      true,
      OrganizationFunction.uk,
    ),
    ('bank-routing', 'routing', 'finance.read', false, OrganizationFunction.uk),
    (
      'bank-routing',
      'routing',
      'finance.manage',
      false,
      OrganizationFunction.rso,
    ),
  ]) {
    testWidgets('Права на $route · $grant · ${mode.name}', (t) async {
      final api = _Api();
      final scope = await _show(
        t,
        api,
        grants: [grant],
        mode: mode,
        home: const Scaffold(),
      );
      Navigator.of(
        t.element(find.byType(Scaffold)),
      ).pushNamed('/finance/$route');
      await t.pumpAndSettle();
      if (enabled) {
        expect(api.paths, ['/cash-desks/$path']);
        final title = path == 'summary'
            ? 'Кассы и кассиры'
            : 'Поступления банка';
        expect(find.text(title), findsOneWidget);
        await t.scrollUntilVisible(find.text('Кассы и счета'), 180);
        expect(find.text('Кассы и счета'), findsOneWidget);
        scope.read(currentOrganizationProvider.notifier).set(2);
        await t.pumpAndSettle();
        expect(find.text(title), findsNothing);
        expect(find.text('Кассы и счета'), findsNothing);
      } else {
        expect(api.paths, isEmpty);
      }
      expect(find.textContaining('Раздел недоступен'), findsOneWidget);
    });
  }

  testWidgets('2.12. У чека, выплаты и движения независимые адресаты', (
    t,
  ) async {
    final api = _Api();
    await _show(
      t,
      api,
      home: const Scaffold(),
      grants: ['finance.read', 'payroll.read'],
    );
    final nav = Navigator.of(t.element(find.byType(Scaffold)));
    Future<void> open(String suffix, Object value) async {
      if (nav.canPop()) {
        nav.pop();
        await t.pumpAndSettle();
      }
      nav.pushNamed('/finance/$suffix', arguments: value);
      await t.pumpAndSettle();
    }

    for (final route in ['receipt', 'payment']) {
      await open(route, 34);
      expect(
        t.widget<CashReceiptScreen>(find.byType(CashReceiptScreen)).paymentId,
        34,
      );
    }
    await open('payout', 34);
    final payment = t.widget<PayrollScreen>(find.byType(PayrollScreen));
    expect(payment.paymentId, 34);
    expect(payment.userId, isNull);
    await open('payout-entry', 34);
    final group = t.widget<PayrollPaymentsScreen>(
      find.byType(PayrollPaymentsScreen),
    );
    expect(group.entryId, 34);
    expect(group.paymentId, isNull);
    await open('receipt', const ReceiptTarget(34));
    expect(
      t.widget<CashReceiptScreen>(find.byType(CashReceiptScreen)).paymentId,
      34,
    );
    for (final (route, value) in <(String, Object)>[
      ('receipt', const PayoutTarget(34)),
      ('payout', const PayoutEntryTarget(34)),
      ('payout-entry', const ReceiptTarget(34)),
      ('payment', 0),
      ('receipt', 0),
      ('payout', 0),
      ('payout-entry', 0),
    ]) {
      await open(route, value);
      expect(find.textContaining('Раздел недоступен'), findsOneWidget);
    }
  });

  testWidgets(
    'Вход в годовые формы доступен только в своей УК и зависит от прав',
    (tester) async {
      tester.view.physicalSize = const Size(350, 940);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _Api();
      final scope = await _show(tester, api, grants: ['finance.read']);
      await tester.tap(find.text('Годовые отчёты'));
      await tester.pumpAndSettle();
      expect(find.text('Бухгалтерская отчётность'), findsOneWidget);
      expect(find.text('Финансово-хозяйственная деятельность'), findsOneWidget);
      expect(find.text('Отчёт об управлении домом'), findsOneWidget);
      await tester.ensureVisible(find.textContaining('Для сохранения файла'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Для изменения отчётных данных'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      expect(api.paths, isEmpty);
      scope.read(currentOrganizationProvider.notifier).set(2);
      await tester.pumpAndSettle();
      expect(find.textContaining('Раздел недоступен'), findsOneWidget);
      expect(find.text('Бухгалтерская отчётность'), findsNothing);
    },
  );
  testWidgets(
    'Прямая ссылка на годовые отчёты не даёт кассиру полномочия бухгалтера',
    (tester) async {
      final api = _Api();
      await _show(
        tester,
        api,
        grants: ['finance.cashier'],
        home: const Scaffold(),
      );
      Navigator.of(
        tester.element(find.byType(Scaffold)),
      ).pushNamed('/finance/year');
      await tester.pumpAndSettle();
      expect(find.textContaining('Раздел недоступен'), findsOneWidget);
      expect(api.paths, isEmpty);
    },
  );
  testWidgets(
    'Кассир переходит к пересчёту без доступа к справочнику и чужим кассам',
    (tester) async {
      final api = _Api();
      await _show(
        tester,
        api,
        grants: ['finance.cashier'],
        home: const Scaffold(),
      );
      final ctx = tester.element(find.byType(Scaffold));
      Navigator.of(ctx).pushNamed('/finance/counts');
      await tester.pumpAndSettle();
      expect(api.paths, contains('/journal/counts'));
      expect(api.paths, isNot(contains('/journal/accounts')));
      expect(api.paths, isNot(contains('/staff')));
      expect(find.text('Пересчёт наличных'), findsOneWidget);
    },
  );
  testWidgets(
    'Пять решений организации сохраняются только после подтверждения',
    (tester) async {
      final api = _Api();
      await _show(tester, api);
      Future<void> tapLabel(String label) async {
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tapLabel('Настройки учёта');
      await tapLabel('Правила организации');
      await tapLabel('Утвердить редакцию');
      expect(find.text('Заполните решение'), findsNWidgets(5));
      for (var i = 0; i < 5; i++) {
        await tester.enterText(find.byType(TextFormField).at(i), 'Решение $i');
      }
      await tapLabel('Утвердить редакцию');
      expect(api.versions, isEmpty);
      await tapLabel('Утвердить');
      expect(api.versions.single['gph'], 'Решение 4');
      expect(find.text('Действует версия №1'), findsOneWidget);
      expect(find.textContaining('Ирина'), findsOneWidget);
    },
  );
  testWidgets('Наблюдатель не видит решения организации по прямой ссылке', (
    tester,
  ) async {
    final api = _Api();
    await _show(tester, api, grants: ['finance.read']);
    Navigator.of(
      tester.element(find.byType(NavigationBar)),
    ).pushNamed('/finance/policy');
    await tester.pumpAndSettle();
    expect(find.textContaining('Раздел недоступен'), findsOneWidget);
    expect(api.paths, isEmpty);
  });
  test(
    'Отдельные полномочия УК, без автоматического доступа администратора',
    () {
      List<MoneyPage> tabs(List<String> keys, {bool uk = true}) =>
          MoneyPage.tabs(_allow(keys), hasUk: uk);
      expect(tabs(['account.read']), isEmpty);
      expect(tabs(['finance.read'], uk: false), isEmpty);
      expect(tabs(['finance.post']), isEmpty);
      expect(tabs(['purchase.create']), [MoneyPage.purchases, MoneyPage.tasks]);
      expect(tabs(['payroll.read']), [MoneyPage.payroll, MoneyPage.tasks]);
      expect(tabs(['finance.cashier']), [
        MoneyPage.shifts,
        MoneyPage.payroll,
        MoneyPage.tasks,
      ]);
      expect(tabs(['finance.read']), [
        MoneyPage.overview,
        MoneyPage.journal,
        MoneyPage.tools,
      ]);
      expect(
        tabs(['finance.read', 'purchase.read', 'payroll.read']),
        hasLength(5),
      );
      expect(financeRoute(const RouteSettings(name: '/other')), isNull);
    },
  );
  testWidgets('Настройка директора не требует доступа к чужим заявлениям', (
    tester,
  ) async {
    final api = _Api();
    await _show(tester, api, grants: ['finance.manage']);
    await tester.tap(find.text('Настройки закупок'));
    await tester.pumpAndSettle();
    expect(find.text('Директор и замещение'), findsOneWidget);
    expect(find.text('Каталог товаров'), findsOneWidget);
    expect(api.paths, ['/context']);
  });
  testWidgets(
    'Ссылка на выдачу передаёт номер проводки отдельно от номера выплаты',
    (tester) async {
      final api = _Api();
      await _show(tester, api, grants: ['finance.read', 'payroll.manage']);
      Navigator.of(
        tester.element(find.byType(NavigationBar)),
      ).pushNamed('/finance/payout-entry', arguments: 34);
      await tester.pumpAndSettle();
      expect(api.paidQuery, {'entry_id': 34});
    },
  );
  testWidgets(
    'Финансовый журнал без кадровых полномочий не открывает выплату',
    (tester) async {
      final api = _Api();
      await _show(tester, api, grants: ['finance.read']);
      Navigator.of(
        tester.element(find.byType(NavigationBar)),
      ).pushNamed('/finance/payout-entry', arguments: 34);
      await tester.pumpAndSettle();
      expect(find.textContaining('Раздел недоступен'), findsOneWidget);
      expect(api.paths, isEmpty);
    },
  );
  testWidgets('РСО не делает финансовых запросов даже по прямой ссылке', (
    tester,
  ) async {
    final api = _Api();
    await _show(tester, api, mode: OrganizationFunction.rso);
    expect(find.textContaining('Раздел недоступен'), findsOneWidget);
    Navigator.of(
      tester.element(find.byType(Scaffold)),
    ).pushNamed('/finance/settings');
    await tester.pumpAndSettle();
    expect(find.textContaining('Раздел недоступен'), findsOneWidget);
    expect(api.paths, isEmpty);
  });
  testWidgets(
    'Пауза требует подтверждения, смена УК закрывает старую карточку',
    (tester) async {
      final api = _Api();
      final scope = await _show(tester, api, mode: OrganizationFunction.uk);
      expect(find.byType(NavigationBar), findsOneWidget);
      await tester.ensureVisible(find.text('Настройки учёта'));
      await tester.tap(find.text('Настройки учёта'));
      await tester.pumpAndSettle();
      expect(api.paths, ['/context']);
      await tester.tap(find.text('Проведение операций'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Сохранить настройки'));
      await tester.tap(find.text('Сохранить настройки'));
      await tester.pumpAndSettle();
      expect(api.paths, ['/context']);
      await tester.tap(find.text('Применить'));
      await tester.pumpAndSettle();
      expect(api.paths, ['/context', '/settings', '/context']);
      expect(api.settings['enabled'], isFalse);
      scope.read(currentOrganizationProvider.notifier).set(2);
      await tester.pumpAndSettle();
      expect(find.textContaining('Раздел недоступен'), findsOneWidget);
      expect(find.text('Europe/Moscow'), findsNothing);
    },
  );
  testWidgets('Планшет открывает контроль периода из боковой навигации', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1240, 780);
    addTearDown(tester.view.reset);
    final api = _Api();
    await _show(tester, api);
    expect(find.byType(NavigationRail), findsOneWidget);
    await tester.tap(find.text('Проверка учёта'));
    await tester.pumpAndSettle();
    expect(api.paths, ['/readiness']);
    expect(find.text('Не подтверждено'), findsOneWidget);
    expect(find.text('Есть вопросы к учёту'), findsOneWidget);
  });
}
