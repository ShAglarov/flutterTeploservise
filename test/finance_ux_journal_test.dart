import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_guide.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/journal/forms.dart';
import 'package:teploservice_flutter/finance/journal/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

import 'finance_journal_sync_support.dart';

typedef _Row = Map<String, dynamic>;

class _Rights extends PermissionStateNotifier {
  _Rights(this.grants);
  final Set<String> grants;
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {for (final k in grants) k: true},
  );
}

const _bank = <String, dynamic>{
  'id': 8,
  'name': 'Банк',
  'kind': 'bank',
  'active': true,
  'version': 1,
  'opening_date': '2026-03-01',
  'opening_cents': 125000,
  'available_cents': 125000,
  'balance_cents': 125000,
  'restricted_cents': 0,
  'details': <String, dynamic>{},
  'assignee_ids': <int>[],
};
final _cash = <String, dynamic>{
  ..._bank,
  'id': 9,
  'name': 'Касса участка',
  'kind': 'cash',
};
const _day = '2026-03-29';
const _entry = <String, dynamic>{
  'id': 88,
  'kind': 'transfer',
  'account_id': 9,
  'account_name': 'Касса участка',
  'delta_cents': -100000,
  'category': 'Инкассация',
  'source': 'transfer',
  'status': 'pending',
  'direction': 'uk',
  'occurred_on': _day,
  'transfer_id': 9,
  'balance_before_cents': 225000,
  'balance_after_cents': 125000,
  'can_confirm': true,
  'organization_name': 'УК Озёрный',
  'created_at': '2026-03-29T04:30:25Z',
  'details': {'from_account': 'Касса участка', 'to_account': 'Банк'},
};

class _Api extends FinanceApi {
  _Api() : super(Dio());
  final sync = JournalTestSync();
  final queries = <_Row>[];
  final paths = <String>[];
  final routes = <RouteSettings>[];
  @override
  Future<dynamic> get(String path, {_Row? query}) async {
    paths.add(path);
    if (path == '/journal/entries') queries.add(query!);
    return switch (path) {
      '/context' => {'today': _day},
      '/journal/overview' => {
        'organization_name': 'УК Озёрный',
        'today': _day,
        'timezone': 'Europe/Moscow',
        'from_date': '2026-03-01',
        'to_date': _day,
        'updated_at': '2026-03-29T05:30:00Z',
        'accounts': [_bank, _cash],
        'current': {
          'balance_cents': 250000,
          'available_cents': 250000,
          'restricted_cents': 0,
          'reserved_cents': 0,
          'transit_cents': 0,
          'unconfirmed_count': 0,
        },
        'period': {
          'opening_cents': 250000,
          'closing_cents': 250000,
          'started_cents': 0,
          'income_cents': 0,
          'expense_cents': 0,
          'change_cents': 0,
          'transfer_cents': 100000,
        },
        'attention': {
          'transit_count': 0,
          'bank_count': 0,
          'unallocated_count': 0,
        },
        'recent': [_entry],
      },
      '/journal/entries' => {
        'accounts': [_bank, _cash],
        'items': [_entry],
        'total': 1,
        'today': '2026-06-01',
        'snapshot': 12,
        'totals': {
          'in_cents': 0,
          'out_cents': 100000,
          'income_cents': 0,
          'expense_cents': 0,
          'refund_income_cents': 0,
          'refund_expense_cents': 0,
          'change_cents': -100000,
        },
      },
      '/journal/accounts' => [_bank, _cash],
      '/journal/counts' => [
        {
          'id': 9,
          'kind': 'cash',
          'name': 'Касса участка',
          'version': 3,
          'details': <String, dynamic>{},
        },
      ],
      '/journal/entries/88' => _entry,
      '/staff' => [],
      '/journal/options' => {
        'today': _day,
        'staff': [
          {'id': 1, 'name': 'Кассир'},
        ],
        'houses': [],
        'accounts': [_bank, _cash],
      },
      _ => throw StateError(path),
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async =>
      fail('Неожиданный запрос $path');
}

Future<_Api> _open(
  WidgetTester t,
  Widget page, {
  bool dark = false,
  Set<String> grants = const {'finance.read', 'finance.post', 'finance.manage'},
}) async {
  t.view.physicalSize = const Size(320, 690);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = _Api();
  bindFinanceSync(api, api.sync);
  addTearDown(api.sync.dispose);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWith(() => _Rights(grants)),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.7)),
          child: child!,
        ),
        home: page,
        onGenerateRoute: (settings) {
          api.routes.add(settings);
          return MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Переход')),
          );
        },
      ),
    ),
  );
  await t.pumpAndSettle();
  return api;
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void main() {
  for (final dark in [false, true]) {
    final theme = dark ? 'Ночь' : 'День';
    testWidgets('$theme · обзор передаёт даты в Pulse AI только по нажатию', (
      t,
    ) async {
      final api = await _open(t, const OverviewScreen(), dark: dark);
      final button = find.byKey(const ValueKey('finance-ai-overview'));
      await t.scrollUntilVisible(button, 150);
      expect(api.routes, isEmpty);
      await _tap(t, button);
      final route = api.routes.single;
      expect(route.name, FinanceInsightRequest.route);
      final request = route.arguments as FinanceInsightRequest;
      expect(request.topic, 'overview');
      expect(request.from, DateTime(2026, 3));
      expect(request.to, DateTime(2026, 3, 29));
    });

    testWidgets('$theme · перевод в пути, справка и детали на 320 точках', (
      t,
    ) async {
      final api = await _open(t, const JournalScreen(), dark: dark);
      await _tap(t, find.byKey(const ValueKey('finance-help-journal')));
      expect(find.textContaining('итоги по всем страницам'), findsOneWidget);
      await _tap(t, find.byTooltip('Закрыть подсказку'));
      expect(api.queries, hasLength(1));
      await _tap(t, find.text('Переводы в пути'));
      expect(api.queries.last['movement'], 'transfer');
      expect(api.queries.last['status'], 'pending');
      await t.scrollUntilVisible(find.text('Инкассация'), 140);
      await _tap(t, find.text('Инкассация'));
      expect(find.text('Операция № 88'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Подтвердить зачисление'), 180);
      expect(find.textContaining('на счёт получателя'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('$theme · кнопки кассы и банка ведут к разным действиям', (
      t,
    ) async {
      final api = await _open(t, const AccountsScreen(), dark: dark);
      expect(find.byKey(const ValueKey('finance-ai-accounts')), findsOneWidget);
      await _tap(t, find.text('Банк'));
      await _tap(t, find.text('Сверка с банком'));
      expect(api.routes.single.name, '/finance/bank');
      Navigator.of(t.element(find.text('Переход'))).pop();
      await t.pumpAndSettle();
      expect(api.paths.where((p) => p == '/journal/accounts'), hasLength(2));
      await _tap(t, find.text('Операции'));
      expect(api.queries.single['account_id'], 8);
    });
  }

  testWidgets(
    'Назначенный кассир видит справку и пересчёт без доступа к аналитике или банку',
    (t) async {
      final api = await _open(
        t,
        const AccountsScreen(),
        grants: {'finance.cashier'},
      );
      expect(
        find.byKey(const ValueKey('finance-help-accounts')),
        findsOneWidget,
      );
      expect(find.text('Pulse AI'), findsNothing);
      await _tap(t, find.text('Касса участка'));
      expect(find.text('Сверка с банком'), findsNothing);
      expect(find.text('Операции'), findsNothing);
      await _tap(t, find.text('Пересчитать наличные'));
      await _tap(t, find.byTooltip('Подсказка · Пересчитано, ₽'));
      expect(find.textContaining('Если денег не было'), findsOneWidget);
      await _tap(t, find.text('Понятно'));
      expect(api.paths.toSet(), {'/journal/counts', '/context'});
    },
  );

  testWidgets('Форма сохраняет сумму при подсказке и возвращает к ошибке', (
    t,
  ) async {
    final api = await _open(
      t,
      const JournalForm(action: 'transfer', accountId: 9),
      dark: true,
    );
    final field = find.byKey(const ValueKey('amount'));
    await t.ensureVisible(field);
    await t.enterText(field, '21,50');
    await _tap(t, find.byTooltip('Подсказка · Сумма, ₽'));
    expect(find.textContaining('1250,50'), findsOneWidget);
    await _tap(t, find.text('Понятно'));
    api.sync.update(offline: true, pending: 1);
    await t.pumpAndSettle();
    expect(find.text('21,50'), findsOneWidget);
    expect(find.text('Без сети'), findsOneWidget);
    await _tap(t, find.text('Проверить'));
    expect(find.text('Сделайте выбор'), findsWidgets);
    expect(find.text('Выберите').first.hitTestable(), findsOneWidget);
    expect(t.getTopLeft(find.text('Куда')).dy, inInclusiveRange(56, 380));
  });

  testWidgets(
    'Поиск переносит запрос в журнал, суммы можно задавать независимо',
    (t) async {
      final api = await _open(t, const JournalScreen());
      await _tap(t, find.text('Фильтры и поиск'));
      await t.enterText(find.byKey(const ValueKey('q')), 'Акт № 42');
      final from = find.byKey(const ValueKey('min_cents'));
      await t.ensureVisible(from);
      await t.enterText(from, '15,50');
      await _tap(t, find.text('Применить'));
      expect(api.queries.last['q'], 'Акт № 42');
      expect(api.queries.last['min_cents'], 1550);
      expect(api.queries.last.containsKey('max_cents'), isFalse);
    },
  );

  testWidgets(
    'В первый понедельник месяца выбрана только одна кнопка периода',
    (t) async {
      final api = await _open(
        t,
        const JournalScreen(),
        grants: {'finance.read'},
      );
      expect(find.byTooltip('Новая операция'), findsNothing);
      await _tap(t, find.text('Фильтры и поиск'));
      for (final label in ['Неделя', 'Месяц', 'Сегодня']) {
        await _tap(t, find.widgetWithText(ChoiceChip, label));
        final selected = t
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .where((c) => c.selected);
        expect(selected, hasLength(1));
        expect((selected.single.label as Text).data, label);
      }
      await _tap(t, find.text('Применить'));
      expect(api.queries.last['from_date'], '2026-06-01');
      expect(api.queries.last['to_date'], '2026-06-01');
    },
  );

  testWidgets(
    'Событие за листом справки не меняет открытый экран и перечитывает прежний отбор',
    (t) async {
      final api = await _open(t, const JournalScreen(accountId: 9));
      await _tap(t, find.byKey(const ValueKey('finance-help-journal')));
      api.sync.changed();
      await t.pumpAndSettle();
      expect(api.queries, hasLength(1));
      expect(find.byTooltip('Закрыть подсказку'), findsOneWidget);
      await _tap(t, find.byTooltip('Закрыть подсказку'));
      expect(api.queries, hasLength(2));
      expect(api.queries.last['account_id'], 9);
    },
  );
}
