import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/destinations.dart';
import 'package:teploservice_flutter/finance/finance_links.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/screens/settings/finance_search.dart';
import 'package:teploservice_flutter/screens/settings/settings_catalog.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

PermissionSnapshot _access(Set<String> grants) => PermissionSnapshot(
  isLoaded: true,
  permissions: {for (final key in grants) key: true},
);

List<SettingsCategory> _catalog(PermissionSnapshot access) => [
  SettingsCategory(
    id: 'documents',
    title: 'Документы и оплаты',
    shortSummary: 'Платёжки, дисциплина, XLS, аудит',
    introDescription: '',
    icon: Icons.receipt_long,
    color: Colors.indigo,
    groupIndex: 0,
    subgroups: [?financeSearchGroup(access, hasUk: true)],
  ),
];

void main() {
  final full = _catalog(_access(PermissionKey.financeKeys));

  test('Поиск охватывает все страницы финансов и годовые формы без дублей', () {
    final group = full.single.subgroups.single;
    expect(group.visibleEntries, isEmpty);
    expect(group.entries.map((e) => e.id).toSet().length, group.entries.length);
    expect(
      group.entries.map((e) => e.routeName),
      unorderedEquals([
        for (final page in MoneyPage.values)
          if (page != MoneyPage.tools) '/finance/${page.name}',
        '/finance/calendar',
        '/finance/cash-year',
        '/finance/cash-desks',
        '/finance/bank-routing',
        '/finance/rso',
        '/finance/obligations',
        '/finance/year',
        '/finance/annual',
        '/finance/activity',
        '/finance/building-year',
        '/finance/policy',
        FinanceAnalysisMenu.route,
      ]),
    );
    for (final entry in group.entries) {
      expect(entry.navigation, isNotNull);
      expect(entry.onTap, isNull);
      final match = searchSettingsCatalog(full, entry.title).first;
      expect(match.entry, same(entry));
      expect(match.breadcrumb, 'Документы и оплаты › Доходы и расходы');
    }
    for (final query in ['аудит', 'дисциплина', 'документы']) {
      expect(searchSettingsCatalog(full, query), isEmpty, reason: query);
    }
  });

  test(
    'Первый результат по названию, действию или синониму ведёт прямо в нужный раздел',
    () {
      for (final (query, target) in [
        ('обзор финансов', 'overview'),
        ('кассовый разрыв', 'calendar'),
        ('платежный календарь', 'calendar'),
        ('ожидаемый приход', 'obligations'),
        ('счет РСО', 'rso'),
        ('архив ФХД', 'activity'),
        ('бюджет дома', 'purchaseSettings'),
        ('годовой комплект', 'year'),
        ('страховые взносы', 'payroll'),
        ('полная выписка', 'bank'),
        ('проверка закрытия', 'periods'),
        ('статус оплаты по QR', 'shifts'),
        ('журнал операций', 'journal'),
        ('по кассам', 'accounts'),
        ('объединить кассы', 'accounts'),
        ('банковская касса', 'bank-routing'),
        ('оплаты по кассирам', 'cash-desks'),
        ('начальный остаток', 'accounts'),
        ('касса', 'shifts'),
        ('касса за год', 'cash-year'),
        ('обнуление кассы', 'cash-year'),
        ('закрыть смену', 'shifts'),
        ('банковская выписка', 'bank'),
        ('напоминания', 'tasks'),
        ('закупки и инциденты', 'purchases'),
        ('зарплата', 'payroll'),
        ('ГПХ', 'payroll'),
        ('итогов сверка', 'reports'),
        ('  ГОДОВЫЕ    отчеты ', 'year'),
        ('годовые бух отчеты', 'annual'),
        ('годовой баланс', 'annual'),
        ('скачать Excel баланс', 'annual'),
        ('бух. отчетность', 'annual'),
        ('ФХД', 'activity'),
        ('финансово хозяйственная деятельность', 'activity'),
        ('отчет по дому', 'building-year'),
        ('728/пр', 'building-year'),
        ('закрыть месяц', 'periods'),
        ('проверка учета', 'readiness'),
        ('часовой пояс', 'settings'),
        ('учетная политика', 'policy'),
        ('каталог товаров', 'purchaseSettings'),
        ('Pulse AI', 'analysis'),
        ('пульс аи', 'analysis'),
        ('ИИ аналитика финансов', 'analysis'),
      ]) {
        final results = searchSettingsCatalog(full, query);
        expect(results, isNotEmpty, reason: query);
        expect(
          results.first.entry.routeName,
          '/finance/$target',
          reason: query,
        );
      }
    },
  );

  test(
    'Набор результатов следует за разрешениями, включая одиночные права',
    () {
      for (final grant in PermissionKey.financeKeys) {
        final rights = _access({grant});
        expect(financeSearchGroup(rights, hasUk: false), isNull);
        final group = financeSearchGroup(rights, hasUk: true);
        final available = MoneyPage.tabs(rights, hasUk: true).isNotEmpty;
        expect(group != null, available, reason: grant);
        if (group == null) continue;
        final paths = group.entries.map((e) => e.routeName);
        for (final page in MoneyPage.values.where(
          (p) => p != MoneyPage.tools,
        )) {
          expect(
            paths.contains('/finance/${page.name}'),
            page.allowed(rights),
            reason: '$grant / $page',
          );
        }
        for (final page in ['calendar', 'rso', 'obligations']) {
          expect(
            paths.contains('/finance/$page'),
            grant == PermissionKey.financeRead,
          );
        }
        expect(
          paths.contains('/finance/annual'),
          grant == PermissionKey.financeRead,
        );
        expect(
          paths.contains('/finance/cash-desks'),
          grant == PermissionKey.financeRead,
        );
        expect(
          paths.contains('/finance/bank-routing'),
          grant == PermissionKey.financeManage,
        );
        expect(
          paths.contains('/finance/policy'),
          grant == PermissionKey.financeManage,
        );
        expect(
          paths.contains('/finance/cash-year'),
          const [
            PermissionKey.financeCashier,
            PermissionKey.financeRead,
            PermissionKey.financeReconcile,
          ].contains(grant),
        );
        expect(
          paths.contains('/finance/counts'),
          grant == PermissionKey.financeCashier,
        );
        expect(
          paths.contains(FinanceAnalysisMenu.route),
          FinanceAnalysisMenu.available(rights),
        );
      }
      for (final rights in [
        const PermissionSnapshot(isAdmin: true, isLoaded: true),
        const PermissionSnapshot(
          permissions: {PermissionKey.financeRead: true},
        ),
      ]) {
        expect(financeSearchGroup(rights, hasUk: true), isNull);
      }
    },
  );

  test(
    'Кассир видит пересчёт, бухгалтер без выгрузки не получает обещания экспорта',
    () {
      final cashier = _catalog(_access({PermissionKey.financeCashier}));
      expect(
        searchSettingsCatalog(
          cashier,
          'пересчёт наличных',
        ).single.entry.routeName,
        '/finance/counts',
      );
      expect(searchSettingsCatalog(cashier, 'штат'), isEmpty);
      expect(searchSettingsCatalog(cashier, 'ГПХ'), isEmpty);
      expect(availableQuickSearches(cashier), contains('Касса и смены'));
      expect(
        availableQuickSearches(cashier),
        isNot(contains('Годовые отчёты')),
      );
      final read = _catalog(_access({PermissionKey.financeRead}));
      expect(searchSettingsCatalog(read, 'годовой Excel'), isEmpty);
      expect(searchSettingsCatalog(read, 'скачать PDF'), isEmpty);
      expect(searchSettingsCatalog(read, 'годовые отчеты'), isNotEmpty);
    },
  );
}
