import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_guide.dart';
import 'package:teploservice_flutter/finance/reports/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

typedef _Json = Map<String, dynamic>;

const _today = '2026-03-19';
const _balance = {
  'opening_cents': 90000,
  'added_cents': 0,
  'closing_cents': 90000,
  'change_cents': 0,
  'current_cents': 90000,
  'difference_cents': 0,
  'reserved_cents': 0,
  'restricted_cents': 0,
};
const _totals = {
  'count': 0,
  'income_cents': 0,
  'expense_cents': 0,
  'change_cents': 0,
  'gross_expense_cents': 0,
  'gross_income_cents': 0,
  'refund_expense_cents': 0,
  'refund_income_cents': 0,
  'transfer_in_cents': 0,
  'transfer_out_cents': 0,
};

class _Api extends FinanceApi {
  _Api() : super(Dio());
  final queries = <_Json>[];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    expect(path, '/reports');
    queries.add({...?query});
    return <String, dynamic>{
      'organization_id': 9,
      'organization_name': 'УК Озёрная',
      'generated_at': '${_today}T17:08:00+03:00',
      'today': _today,
      'from_date': query?['from_date'] ?? _today,
      'to_date': query?['to_date'] ?? _today,
      'snapshot': 18,
      'totals': _totals,
      'filters': <String, String>{
        if (query?['q'] != null) 'Поиск': query!['q'],
        if (query?['house_id'] != null) 'Дом': 'Заречная, 5',
      },
      'groups': <String, dynamic>{'day': [], 'house_id': [], 'source': []},
      'rows': [],
      'options': <String, dynamic>{
        'house_id': [
          {'key': 41, 'label': 'Заречная, 5'},
        ],
      },
      'reconciliation': <String, dynamic>{
        ..._balance,
        'difference_cents': 12,
        'filtered': false,
        'accounts': [
          for (final id in [1, 2])
            <String, dynamic>{
              ..._balance,
              'id': id,
              'name': id == 1 ? 'Касса' : 'Банк с расхождением',
              'kind': id == 1 ? 'cash' : 'bank',
              'opening_date': '2025-01-01',
              'difference_cents': id == 1 ? 0 : 12,
            },
        ],
        'pending_count': 1,
        'pending_cents': 100,
        'conflict_count': 0,
        'conflict_cents': 0,
        'undated_count': 0,
        'undated_cents': 0,
      },
    };
  }
}

Future<_Api> _open(
  WidgetTester tester, {
  bool narrow = false,
  bool export = false,
  bool purchases = false,
  bool payroll = false,
  bool dark = false,
}) async {
  final api = _Api();
  tester.view.physicalSize = narrow
      ? const Size(320, 650)
      : const Size(940, 1360);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            isAdmin: false,
            permissions: {
              'finance.read': true,
              'finance.export': export,
              'purchase.buy': purchases,
              'payroll.pay': payroll,
            },
          ),
        ),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(narrow ? 2 : 1)),
          child: child!,
        ),
        routes: {
          FinanceInsightRequest.route: (context) {
            final args =
                ModalRoute.of(context)!.settings.arguments
                    as FinanceInsightRequest;
            return Scaffold(
              body: Text('${args.topic} · ${args.from?.day}–${args.to?.day}'),
            );
          },
          '/finance/year': (_) => const Scaffold(body: Text('Выбор года')),
        },
        home: const ReportsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Справка и Pulse AI получают выбранный период без автоматического перехода',
    (tester) async {
      final api = await _open(tester);
      await _tap(tester, find.text('Неделя'));
      await _tap(tester, find.byKey(const ValueKey('finance-help-reports')));
      expect(find.textContaining('Нажмите на название отчёта'), findsOneWidget);
      await _tap(tester, find.byTooltip('Закрыть подсказку'));
      await _tap(tester, find.byKey(const ValueKey('finance-ai-reports')));
      expect(find.text('reports · 16–19'), findsOneWidget);
      expect(api.queries.length, 2);
    },
  );

  testWidgets('Выбор отчёта сохраняет период и скрывает недоступные разделы', (
    tester,
  ) async {
    final api = await _open(tester);
    await _tap(tester, find.text('Вчера'));
    await _tap(tester, find.byTooltip('Выбрать отчёт'));
    expect(find.text('Смета и факт закупок'), findsNothing);
    expect(find.text('Расчёты с сотрудниками'), findsNothing);
    await _tap(tester, find.text('Движение по домам'));
    expect(find.textContaining('Общая сумма не удваивается.'), findsOneWidget);
    expect(api.queries.last['from_date'], '2026-03-18');
    await _tap(tester, find.byTooltip('Выбрать отчёт'));
    await _tap(tester, find.text('Годовые отчёты'));
    expect(find.text('Выбор года'), findsOneWidget);
  });

  testWidgets(
    'Только расхождения оставляет общий итог и открывает конкретный счёт',
    (tester) async {
      final api = await _open(tester, purchases: true, payroll: true);
      await _tap(tester, find.byTooltip('Выбрать отчёт'));
      expect(find.text('Смета и факт закупок'), findsOneWidget);
      expect(find.text('Расчёты с сотрудниками'), findsOneWidget);
      await _tap(tester, find.text('Сверка остатков').last);
      expect(find.text('Счетов с расхождениями · 1'), findsOneWidget);
      expect(find.text('Открыть сверку банка'), findsNothing);
      await _tap(tester, find.text('Только расхождения'));
      expect(find.text('Все счета'), findsOneWidget);
      expect(find.text('Банк с расхождением'), findsOneWidget);
      expect(find.text('Касса'), findsNothing);
      expect(api.queries.length, 1);
      await _tap(tester, find.text('Операции счёта'));
      expect(api.queries.last['account_id'], 2);
    },
  );

  testWidgets('Снятие одного фильтра сохраняет остальные и границы периода', (
    tester,
  ) async {
    final api = await _open(tester);
    await _tap(tester, find.text('Поиск и фильтры'));
    await tester.enterText(find.byKey(const ValueKey('q')), '№ 25');
    await _tap(tester, find.text('Дом'));
    expect(find.textContaining('доля выбранного дома'), findsOneWidget);
    await _tap(tester, find.text('Заречная, 5'));
    await _tap(tester, find.text('Применить'));
    expect(api.queries.last['house_id'], 41);
    await _tap(tester, find.byTooltip('Снять фильтр «Дом»'));
    expect(api.queries.last, {
      'from_date': _today,
      'to_date': _today,
      'q': '№ 25',
    });
    expect(find.text('Поиск · № 25'), findsOneWidget);
  });

  testWidgets('Кнопка применения остаётся над клавиатурой на узком экране', (
    tester,
  ) async {
    final api = await _open(tester, narrow: true);
    await _tap(tester, find.text('Поиск и фильтры'));
    final query = find.byKey(const ValueKey('q'));
    await tester.ensureVisible(query);
    const longName =
        'Обслуживание лифта в доме на улице Заречной за предыдущий квартал';
    await tester.enterText(query, longName);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('Применить')).dy, lessThan(390));
    await tester.tap(find.text('Применить'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(api.queries.last['q'], longName);
    expect(find.byTooltip('Снять фильтр «Поиск»'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final dark in [true, false]) {
    testWidgets('Ширина 320 и двойной шрифт, тёмная тема $dark', (
      tester,
    ) async {
      await _open(tester, narrow: true, export: true, dark: dark);
      await _tap(tester, find.byTooltip('Выбрать отчёт'));
      await _tap(tester, find.text('Источники денег'));
      await _tap(tester, find.byTooltip('Выгрузить отчёт'));
      expect(find.text('Все страницы с текущими фильтрами'), findsOneWidget);
      expect(find.text('Итоги и сверка для печати'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Аналитика'));
      await _tap(tester, find.text('Поиск и фильтры'));
      await _tap(tester, find.text('Состояние сверки'));
      expect(find.textContaining('Для проверки выписки'), findsOneWidget);
      await _tap(tester, find.text('Расхождения'));
      await _tap(tester, find.text('Применить'));
      expect(tester.takeException(), isNull);
    });
  }
}
