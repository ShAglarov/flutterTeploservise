import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/reports/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Json = Map<String, dynamic>;

const _today = '2026-03-01';
const _stamp = '2026-03-01T00:01:00+03:00';
const _totals = {
  'count': 2,
  'income_cents': 100001,
  'expense_cents': 20002,
  'gross_income_cents': 100001,
  'gross_expense_cents': 20002,
  'refund_income_cents': 0,
  'refund_expense_cents': 0,
  'transfer_in_cents': 0,
  'transfer_out_cents': 0,
  'change_cents': 79999,
};

const _balance = {
  'opening_cents': 60000,
  'added_cents': 0,
  'change_cents': 79999,
  'closing_cents': 139999,
  'current_cents': 139999,
  'difference_cents': 0,
  'restricted_cents': 15000,
  'reserved_cents': 10000,
};

_Json _row(bool personal) => {
  'id': personal ? 45 : 46,
  'occurred_on': _today,
  'created_at': _stamp,
  'kind_label': personal ? 'Расход' : 'Поступление',
  'account_name': 'Касса участка',
  'source': personal ? 'payroll' : 'cashier',
  'source_label': personal ? 'Выплаты сотрудникам' : 'Кассир',
  'method_label': 'Наличные',
  'status_label': 'Проведено',
  'direction_label': 'Общие',
  'category': personal ? 'Секретная статья' : 'Ремонт',
  'description': personal ? 'Секретные данные' : 'Чек № 435',
  'house': personal ? 'Секретный адрес' : 'Мира, 10',
  'incident_id': personal ? 89 : null,
  'delta_cents': personal ? -20002 : 100001,
  'balance_after_cents': personal ? 139999 : 160001,
};

const _summary = {
  'id': 0,
  'aggregate': true,
  'source': 'payroll',
  'delta_cents': -20002,
  'balance_after_cents': null,
  'occurred_on': null,
  'created_at': null,
  'account_id': null,
};

_Json _response(_Json query, String organisation) => {
  'organization_id': 10,
  'organization_name': organisation,
  'generated_at': _stamp,
  'today': _today,
  'from_date': query['from_date'] ?? _today,
  'to_date': query['to_date'] ?? _today,
  'snapshot': 781,
  'offset': query['offset'] ?? 0,
  'limit': 1,
  'filters': <String, String>{
    if (query.containsKey('q')) 'Поиск': query['q'],
    if (query.containsKey('house_id')) 'Дом': 'Мира, 10',
    if (query.containsKey('direction')) 'Направление': 'Управление домами',
  },
  'options': <String, dynamic>{
    'house_id': [
      {'key': 5, 'label': 'Мира, 10'},
    ],
  },
  'totals': _totals,
  'groups': <String, dynamic>{
    'day': [
      if (query['from_date'] == '2026-02-23')
        {
          ..._totals,
          'key': '2026-02-28',
          'label': '28.02.2026',
          'income_cents': -1000,
          'expense_cents': 0,
          'refund_income_cents': 1000,
        },
      {..._totals, 'key': _today, 'label': '01.03.2026'},
    ],
    'house_id': [
      {..._totals, 'key': 5, 'label': 'Мира, 10'},
    ],
    'direction': [
      {..._totals, 'key': 'uk', 'label': 'Управление домами'},
    ],
  },
  'reconciliation': <String, dynamic>{
    ..._balance,
    'filtered': query.containsKey('q'),
    'pending_count': 1,
    'conflict_count': 2,
    'pending_cents': 300,
    'conflict_cents': 240,
    'undated_count': 3,
    'undated_cents': 156,
    'accounts': [
      for (final difference in [-1, 1])
        <String, dynamic>{
          ..._balance,
          'id': 10 + difference,
          'kind': 'cash',
          'name': 'Касса участка',
          'opening_date': '2025-01-01',
          'reconciled_on': null,
          'difference_cents': difference,
        },
    ],
  },
  'rows': [
    if (query['house_id'] == 5)
      {
        ..._row(false),
        'delta_cents': 40000,
        'full_delta_cents': 100001,
        'house': 'Мира, 10 · 400,00 ₽, Ленина, 8 · 600,01 ₽',
      }
    else if (query['direction'] == 'uk')
      {
        ..._row(false),
        'kind_label': 'Расход',
        'delta_cents': -201,
        'full_delta_cents': -901,
        'balance_after_cents': 99400,
        'direction_label': 'Управление домами · 2,01 ₽, Общие · 7,00 ₽',
      }
    else if (query['offset'] == 1)
      _summary
    else
      _row(false),
  ],
};

const _filterKey = 'ui/reports/filters';

class _FakeSync extends FinanceSync {
  _FakeSync() {
    addTearDown(dispose);
  }

  final drafts = <String, _Json>{};
  bool failSave = false;
  @override
  bool offline = false;
  @override
  DateTime? snapshotTime;
  @override
  bool denied = false;
  @override
  int pending = 0;

  void connection({
    bool disconnected = false,
    DateTime? snapshot,
    bool revoked = false,
  }) {
    offline = disconnected;
    snapshotTime = snapshot;
    denied = revoked;
    notifyListeners();
  }

  @override
  Future<_Json?> readDraft(String key) async => drafts[key];

  @override
  Future<void> saveDraft(String key, _Json value) async {
    if (failSave) throw StateError('storage unavailable');
    drafts[key] = {...value};
  }

  @override
  Future<void> deleteDraft(String key) async => drafts.remove(key);

  @override
  void openQueue(BuildContext context) {}

  @override
  void reconnect() => connection();
}

class _Api extends FinanceApi {
  _Api([this.name = 'УК Солнце']) : super(Dio());

  final String name;
  final queries = <_Json>[];
  final exports = <(String, _Json)>[];
  int? failure;
  void Function(_Json)? adjust;
  String day = _today;
  Completer<_Json>? pendingPage;
  Completer<Uint8List>? pendingExport;

  DioException _error(int code) {
    final request = RequestOptions(path: '/reports');
    return DioException(
      requestOptions: request,
      response: Response(requestOptions: request, statusCode: code),
    );
  }

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    expect(path, '/reports');
    queries.add(query!);
    if (failure != null) throw _error(failure!);
    if (pendingPage != null) return pendingPage!.future;
    final result = _response(query, name);
    if (day != _today) {
      final stamp = '${day}T23:59:00+05:00';
      result['generated_at'] = stamp;
      result['today'] = day;
      result['from_date'] = query['from_date'] ?? day;
      result['to_date'] = query['to_date'] ?? day;
      result['groups']['day'] = [
        {..._totals, 'key': day, 'label': day.split('-').reversed.join('.')},
      ];
      if (result['rows'].first['aggregate'] != true) {
        result['rows'].first['occurred_on'] = day;
        result['rows'].first['created_at'] = stamp;
      }
    }
    adjust?.call(result);
    return result;
  }

  @override
  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) async {
    exports.add((path, query!));
    if (pendingExport != null) return pendingExport!.future;
    throw _error(409);
  }
}

Future<void> _mount(
  WidgetTester tester,
  _Api api, {
  bool read = true,
  bool export = false,
  double scale = 1,
  double width = 410,
  double height = 980,
  Locale locale = const Locale("en"),
  bool reconcile = false,
  String? payrollPermission,
  _FakeSync? sync,
}) async {
  if (sync != null) bindFinanceSync(api, sync);
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            isAdmin: true,
            permissions: {
              'finance.read': read,
              'finance.export': export,
              'finance.reconcile': reconcile,
              ?payrollPermission: true,
            },
          ),
        ),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('ru')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        routes: {
          '/finance/payout-entry': (context) => Scaffold(
            body: Text('Выплата ${ModalRoute.of(context)!.settings.arguments}'),
          ),
          '/finance/entry': (context) => Scaffold(
            body: Text(
              'Карточка ${ModalRoute.of(context)!.settings.arguments}',
            ),
          ),
        },
        home: const ReportsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _nextPage(WidgetTester tester) =>
    _tapInList(tester, 'Показать ещё · 1 из 2');

// Sliver children outside the viewport may not have been built yet.
Future<void> _tapInList(WidgetTester tester, String label) async {
  await tester.scrollUntilVisible(
    find.text(label),
    160,
    scrollable: find
        .descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await _tap(tester, label);
}

void main() {
  testWidgets('Администратор без finance.read не запрашивает отчёт', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api, read: false, export: true);
    expect(api.queries, isEmpty);
    expect(find.textContaining('Нет доступа'), findsOneWidget);
    expect(find.byTooltip('Выгрузить отчёт'), findsNothing);
  });

  testWidgets('Итоги всей выборки, страницы и обезличенные выплаты', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api);
    expect(find.byTooltip('Выгрузить отчёт'), findsNothing);
    expect(find.textContaining('01.03.2026 в 00:01'), findsOneWidget);
    await _tap(tester, 'Операции');
    expect(find.text('Вся выборка · 2'), findsOneWidget);
    expect(find.text(formatMoney(20002)), findsOneWidget);
    await _nextPage(tester);
    expect(api.queries.last, {
      'from_date': _today,
      'to_date': _today,
      'snapshot': 781,
      'offset': 1,
    });
    expect(find.text('№ 46 · Ремонт'), findsOneWidget);
    expect(find.text('Оплата труда'), findsOneWidget);
    expect(find.textContaining('Секрет'), findsNothing);
    expect(find.text('Инцидент № 89'), findsNothing);
    await _tap(tester, 'Оплата труда');
    expect(find.text('Выплата 0'), findsNothing);
    expect(find.text('Карточка 0'), findsNothing);
    await _tap(tester, '№ 46 · Ремонт');
    expect(find.text('Карточка 46'), findsOneWidget);
  });

  testWidgets('Страницы на коротком экране при другой локали и дате УК', (
    tester,
  ) async {
    final api = _Api()..day = '2028-02-29';
    await _mount(
      tester,
      api,
      width: 360,
      height: 600,
      locale: const Locale('ru'),
    );
    expect(find.textContaining('29.02.2028 в 23:59'), findsOneWidget);
    await _tap(tester, 'Операции');
    await _nextPage(tester);
    expect(api.queries.last, {
      'from_date': '2028-02-29',
      'to_date': '2028-02-29',
      'snapshot': 781,
      'offset': 1,
    });
    await tester.scrollUntilVisible(
      find.text('Оплата труда'),
      180,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Секрет'), findsNothing);
    expect(find.text('Оплата труда'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Фильтры в копейках, вчера по дате УК и сверка без отбора', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api, width: 1200, reconcile: true);
    await _tap(tester, 'Вчера');
    expect(api.queries.last['from_date'], '2026-02-28');
    await _tap(tester, 'Поиск и фильтры');
    expect(find.text('Без оплаты труда'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('q')), '№ 435');
    final low = find.byKey(const ValueKey('min_cents'));
    await tester.ensureVisible(low);
    await tester.enterText(low, '1 234,567');
    await _tap(tester, 'Применить');
    expect(find.textContaining('до копейки'), findsOneWidget);
    await tester.enterText(low, '1 234,56');
    await _tap(tester, 'Применить');
    expect(api.queries.last, {
      'from_date': '2026-02-28',
      'to_date': '2026-02-28',
      'q': '№ 435',
      'min_cents': 123456,
    });
    await _tap(tester, 'Сверка');
    expect(
      find.textContaining('Фильтры по операциям не применяются.'),
      findsOneWidget,
    );
    expect(find.text('Счетов с расхождениями · 2'), findsOneWidget);
    expect(find.text('Открыть сверку банка'), findsOneWidget);
    expect(find.text('Без даты, вне периода · 3'), findsOneWidget);
    expect(find.text('Расчёты с сотрудниками'), findsNothing);
    await _tap(tester, 'Сбросить');
    expect(api.queries.last, {
      'from_date': '2026-02-28',
      'to_date': '2026-02-28',
    });
  });

  testWidgets('Расшифровка по дому сохраняет исходный график', (tester) async {
    final api = _Api();
    await _mount(tester, api);
    await _tap(tester, 'По домам');
    await _tap(tester, 'Мира, 10 · 2');
    expect(api.queries.last, {
      'from_date': _today,
      'to_date': _today,
      'house_id': 5,
    });
    expect(find.text('Вся выборка · 2'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Мира, 10 · 2'), findsOneWidget);
    expect(api.queries, hasLength(2));
  });

  testWidgets('Экспорт не ограничен страницей, при 409 требуется обновление', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api, export: true);
    for (final (label, ext) in [
      ('XLSX · Все операции', 'xlsx'),
      ('PDF · Сводка', 'pdf'),
    ]) {
      await tester.tap(find.byTooltip('Выгрузить отчёт'));
      await tester.pumpAndSettle();
      await _tap(tester, label);
      expect(api.exports.last.$1, '/reports/export/$ext');
      expect(api.exports.last.$2, {
        'from_date': _today,
        'to_date': _today,
        'snapshot': 781,
      });
      expect(find.textContaining('Данные изменились'), findsOneWidget);
      await _tap(tester, 'Обновить');
    }
  });

  testWidgets('Нет сети сохраняет предыдущие суммы, отказ в доступе убирает', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api);
    api.failure = 503;
    await tester.tap(find.byTooltip('Обновить отчёт'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Показан предыдущий отчёт'), findsOneWidget);
    expect(find.text('УК Солнце'), findsOneWidget);
    api.failure = 403;
    await _tap(tester, 'Обновить');
    expect(find.text('УК Солнце'), findsNothing);
    expect(find.textContaining('Недостаточно прав'), findsOneWidget);
  });

  testWidgets('Смена УК закрывает форму и сбрасывает поиск', (tester) async {
    final previous = _Api();
    await _mount(tester, previous);
    await _tap(tester, 'Поиск и фильтры');
    await tester.enterText(find.byKey(const ValueKey('q')), 'Личный фильтр');
    final next = _Api('УК Восход');
    await _mount(tester, next);
    expect(find.text('Личный фильтр'), findsNothing);
    expect(find.text('УК Солнце'), findsNothing);
    expect(find.text('УК Восход'), findsOneWidget);
    expect(next.queries.single, isEmpty);
  });

  testWidgets('Тёмная тема и крупный шрифт на узком экране', (tester) async {
    await _mount(
      tester,
      _Api('Управляющая компания с очень длинным названием'),
      width: 320,
      scale: 2,
      export: true,
    );
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -800),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Детализация в широком окне и сброс при смене организации', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api, width: 1200);
    await tester.tap(find.text('Поступления').first);
    await tester.pumpAndSettle();
    expect(api.queries.last['movement'], 'income');
    await _tap(tester, '№ 46 · Ремонт');
    expect(find.text('Чек № 435'), findsOneWidget);
    expect(tester.getCenter(find.text('Чек № 435')).dx, greaterThan(860));
    expect(find.text('До операции'), findsOneWidget);
    expect(find.text(formatMoney(60000)), findsOneWidget);
    expect(find.text('Полная сумма'), findsNothing);
    expect(find.text('Регистрация 01.03.2026 в 00:01'), findsOneWidget);
    final next = _Api('УК Восход');
    await _mount(tester, next, width: 1200);
    expect(find.text('Чек № 435'), findsNothing);
    expect(find.text('УК Восход'), findsOneWidget);
    expect(next.queries.single, isEmpty);
  });

  testWidgets('Ответ предыдущего сеанса не меняет открытый отчёт', (
    tester,
  ) async {
    final previous = _Api();
    await _mount(tester, previous);
    final pending = previous.pendingPage = Completer<_Json>();
    await tester.tap(find.byTooltip('Обновить отчёт'));
    await tester.pump();
    await _mount(tester, _Api('Другая УК'));
    pending.complete(_response({}, previous.name));
    await tester.pumpAndSettle();
    expect(find.text('Другая УК'), findsOneWidget);
    expect(find.text('УК Солнце'), findsNothing);
  });

  testWidgets('Узкая форма с увеличенным шрифтом передаёт независимые отборы', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api, width: 320, scale: 2);
    await _tap(tester, 'Поиск и фильтры');
    await _tap(tester, 'Дом');
    await _tap(tester, 'Мира, 10');
    await _tap(tester, 'Источник ввода');
    await _tap(tester, 'Ручной ввод');
    await _tap(tester, 'Применить');
    expect(api.queries.last, {
      'from_date': _today,
      'to_date': _today,
      'source': 'manual',
      'house_id': 5,
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('Переход из графика за неделю ограничивает выборку днём', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api, width: 1200);
    final day = find.byKey(const ValueKey('day-2026-03-01'));
    expect(day, findsNothing);
    await _tap(tester, 'Неделя');
    expect(api.queries.last['from_date'], '2026-02-23');
    await tester.ensureVisible(day);
    await tester.pumpAndSettle();
    await tester.tap(day);
    await tester.pumpAndSettle();
    expect(api.queries.last, {'from_date': _today, 'to_date': _today});
    expect(find.text('Вся выборка · 2'), findsOneWidget);
  });

  testWidgets('На телефоне доля поступления по дому не искажает остатки', (
    tester,
  ) async {
    await _mount(tester, _Api());
    await _tap(tester, 'По домам');
    expect(find.textContaining('Общая сумма не удваивается.'), findsOneWidget);
    await _tap(tester, 'Мира, 10 · 2');
    expect(find.text('Доля +${formatMoney(40000)}'), findsOneWidget);
    expect(find.text('В выборке учтена доля операции'), findsOneWidget);
    expect(find.text('Полная сумма'), findsOneWidget);
    expect(find.text('+${formatMoney(100001)}'), findsOneWidget);
    expect(find.text(formatMoney(60000)), findsOneWidget);
    expect(find.text(formatMoney(160001)), findsOneWidget);
    expect(find.textContaining('Ленина, 8 · 600,01 ₽'), findsOneWidget);
  });

  testWidgets(
    'В широкой карточке остаток до расхода учитывает все направления',
    (tester) async {
      final api = _Api();
      await _mount(tester, api, width: 1200);
      await _tap(tester, 'По направлениям');
      expect(
        find.textContaining('Общая сумма не удваивается.'),
        findsOneWidget,
      );
      await _tap(tester, 'Управление домами · 2');
      expect(api.queries.last['direction'], 'uk');
      await _tap(tester, '№ 46 · Ремонт');
      expect(find.text('Доля ${formatMoney(-201)}'), findsOneWidget);
      expect(find.text('В выборке учтена доля операции'), findsOneWidget);
      expect(find.text('Полная сумма'), findsOneWidget);
      expect(find.text(formatMoney(-901)), findsOneWidget);
      expect(find.text(formatMoney(100301)), findsOneWidget);
      expect(find.text(formatMoney(99400)), findsOneWidget);
      expect(find.textContaining('Общие · 7,00 ₽'), findsOneWidget);
    },
  );

  for (final (permission, width) in [
    ('payroll.read', 410.0),
    ('payroll.manage', 1200.0),
    ('payroll.pay', 1200.0),
  ]) {
    testWidgets('Переход по реальной выплате с $permission', (tester) async {
      final api = _Api()..adjust = (result) => result['rows'] = [_row(true)];
      await _mount(tester, api, width: width, payrollPermission: permission);
      await _tap(tester, 'Операции');
      expect(find.textContaining('Секрет'), findsNothing);
      expect(find.text('Инцидент № 89'), findsNothing);
      await _tap(tester, 'Выплаты сотрудникам');
      expect(find.text('Выплата 45'), findsOneWidget);
    });
  }

  testWidgets('Одно payroll.export не даёт перейти к реальной выплате', (
    tester,
  ) async {
    final api = _Api()..adjust = (result) => result['rows'] = [_row(true)];
    await _mount(tester, api, payrollPermission: 'payroll.export');
    await _tap(tester, 'Операции');
    expect(find.text('Выплаты сотрудникам'), findsNothing);
    expect(find.textContaining('Секрет'), findsNothing);
    expect(find.textContaining('Касса участка'), findsNothing);
  });

  testWidgets('Сводная зарплата без даты, графика и расшифровки', (
    tester,
  ) async {
    const note = 'Расчёты с сотрудниками показаны одной строкой.';
    final api = _Api()
      ..adjust = (result) {
        result['privacy_note'] = note;
        result['reconciliation']['change_cents'] = null;
        result['reconciliation']['accounts'].first['change_cents'] = null;
        result['rows'] = [
          {..._summary, 'description': 'Секрет', 'account_name': 'Секрет'},
        ];
        final groups = result['groups'] as _Json;
        for (final key in [
          'day',
          'account_id',
          'method',
          'house_id',
          'direction',
        ]) {
          groups[key] = [
            {
              ..._totals,
              'key': null,
              'label': 'Оплата труда',
              'change_cents': -20002,
            },
            if (key == 'day') ...groups['day'],
          ];
        }
      };
    await _mount(tester, api, width: 1200);
    expect(find.text(note), findsOneWidget);
    expect(find.text('Дни с операциями'), findsNothing);
    await _tap(tester, 'Неделя');
    expect(find.text('Дни с операциями'), findsOneWidget);
    expect(find.byKey(const ValueKey('day-null')), findsNothing);
    expect(find.byKey(const ValueKey('day-2026-03-01')), findsOneWidget);
    for (final group in [
      'По дням',
      'По счетам',
      'По способам оплаты',
      'По домам',
      'По направлениям',
    ]) {
      await _tap(tester, group);
      await _tap(tester, 'Оплата труда');
      expect(api.queries, hasLength(2));
    }
    await _tap(tester, 'Операции');
    expect(find.text(note), findsOneWidget);
    expect(find.text('Оплата труда'), findsOneWidget);
    expect(find.text(formatMoney(-20002)), findsOneWidget);
    expect(find.textContaining('Секрет'), findsNothing);
    expect(find.textContaining('№ 0'), findsNothing);
    expect(find.textContaining('Регистрация'), findsNothing);
    expect(find.text('До операции'), findsNothing);
    expect(find.text('После операции'), findsNothing);
    await _tap(tester, 'Оплата труда');
    expect(find.text(note), findsOneWidget);
    expect(api.queries, hasLength(2));
    await _tap(tester, 'Сверка');
    expect(find.text(note), findsOneWidget);
  });

  for (final width in [410.0, 1200.0]) {
    testWidgets('Скрытые остатки обычной операции при ширине $width', (
      tester,
    ) async {
      final api = _Api()
        ..adjust = (result) =>
            result['rows'].first['balance_after_cents'] = null;
      await _mount(tester, api, width: width);
      await _tap(tester, 'Операции');
      if (width > 1024) await _tap(tester, '№ 46 · Ремонт');
      expect(find.text('Чек № 435'), findsOneWidget);
      expect(find.text('До операции'), findsNothing);
      expect(find.textContaining('После '), findsNothing);
      expect(find.textContaining('Не задано'), findsNothing);
    });
  }

  testWidgets('Фильтр без оплаты труда передаётся только при включении', (
    tester,
  ) async {
    final api = _Api()
      ..adjust = (result) {
        result['privacy_note'] = 'Оплата труда показана одной строкой.';
      };
    await _mount(tester, api);
    await _tap(tester, 'Поиск и фильтры');
    await _tap(tester, 'Без оплаты труда');
    await _tap(tester, 'Применить');
    expect(api.queries.last['exclude_payroll'], isTrue);
    await _tap(tester, 'Вчера');
    expect(api.queries.last, {
      'from_date': '2026-02-28',
      'to_date': '2026-02-28',
      'exclude_payroll': true,
    });
    await _tap(tester, 'Поиск и фильтры');
    await _tap(tester, 'Без оплаты труда');
    await _tap(tester, 'Применить');
    expect(api.queries.last, {
      'from_date': '2026-02-28',
      'to_date': '2026-02-28',
    });
  });

  testWidgets('День из графика и списка исключает сводную оплату труда', (
    tester,
  ) async {
    final api = _Api()
      ..adjust = (result) {
        result['privacy_note'] = 'Оплата труда показана одной строкой.';
      };
    await _mount(tester, api, width: 1200, height: 1800);
    await _tap(tester, 'Неделя');
    await tester.tap(find.byKey(const ValueKey('day-2026-03-01')));
    await tester.pumpAndSettle();
    expect(api.queries.last, {
      'from_date': _today,
      'to_date': _today,
      'exclude_payroll': true,
    });
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, '28.02.2026 · 2');
    expect(api.queries.last, {
      'from_date': '2026-02-28',
      'to_date': '2026-02-28',
      'exclude_payroll': true,
    });
  });

  testWidgets(
    'Синхронизация предупреждает в форме и обновляет выбранную вкладку после ввода',
    (tester) async {
      final api = _Api();
      final sync = _FakeSync()..pending = 2;
      await _mount(tester, api, sync: sync);
      await _tap(tester, 'Операции');
      await _tap(tester, 'Поиск и фильтры');
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      expect(find.text('На проверке · 2'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('q')), 'Монтаж');
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Данные отчёта изменились.'), findsOneWidget);
      expect(find.text('Монтаж'), findsOneWidget);
      await _tap(tester, 'Применить');
      expect(api.queries.last['q'], 'Монтаж');
      final before = api.queries.length;
      api.adjust = (result) =>
          result['rows'].first['description'] = 'После обновления';
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.queries.length, greaterThan(before));
      expect(api.queries.last['q'], 'Монтаж');
      expect(find.text('Вся выборка · 2'), findsOneWidget);
      expect(find.text('После обновления'), findsOneWidget);
      expect(find.textContaining('Данные отчёта изменились.'), findsNothing);
      expect(find.byType(FinanceSyncBar), findsOneWidget);
    },
  );

  testWidgets('Сигнал во время загрузки догоняет выбранный период', (
    tester,
  ) async {
    final api = _Api();
    final sync = _FakeSync();
    await _mount(tester, api, sync: sync);
    final pending = api.pendingPage = Completer<_Json>();
    await tester.tap(find.text('Вчера'));
    await tester.pump();
    expect(api.queries, hasLength(2));
    final selected = api.queries.last;
    expect(selected['from_date'], '2026-02-28');
    sync.changed();
    await tester.pump();
    expect(api.queries, hasLength(2));
    api.pendingPage = null;
    pending.complete(_response(selected, api.name));
    await tester.pumpAndSettle();
    expect(api.queries, hasLength(3));
    expect(api.queries.last, selected);
    expect(find.text('28.02.2026'), findsOneWidget);
  });

  testWidgets('Сохранение, восстановление и сброс фильтров корневого отчёта', (
    tester,
  ) async {
    final api = _Api();
    final sync = _FakeSync();
    await _mount(tester, api, sync: sync);
    expect(sync.drafts, isEmpty);
    await _tap(tester, 'Вчера');
    expect(sync.drafts[_filterKey]?['query'], {
      'from_date': '2026-02-28',
      'to_date': '2026-02-28',
    });
    await _tap(tester, 'Поиск и фильтры');
    await tester.enterText(find.byKey(const ValueKey('q')), 'Счёт 418');
    await _tap(tester, 'Применить');
    final selected = api.queries.last;
    expect(selected['q'], 'Счёт 418');
    expect(sync.drafts[_filterKey]?['query'], selected);
    await _tap(tester, 'Операции');
    await _nextPage(tester);
    expect(sync.drafts[_filterKey]?['query'], selected);
    await _tap(tester, 'Аналитика');
    await _tapInList(tester, 'По домам');
    await _tapInList(tester, 'Мира, 10 · 2');
    expect(api.queries.last['house_id'], 5);
    expect(sync.drafts[_filterKey]?['query'], selected);
    await tester.pumpWidget(const SizedBox.shrink());
    final reopened = _Api();
    await _mount(tester, reopened, sync: sync);
    expect(reopened.queries.single, selected);
    expect(find.text('Поиск · Счёт 418'), findsOneWidget);
    await _tap(tester, 'Сбросить');
    expect(reopened.queries.last, {
      'from_date': '2026-02-28',
      'to_date': '2026-02-28',
    });
    expect(sync.drafts.containsKey(_filterKey), isFalse);
  });

  testWidgets('Отказ сервера не сохраняет фильтры, ошибка хранилища видна', (
    tester,
  ) async {
    final api = _Api();
    final sync = _FakeSync();
    await _mount(tester, api, sync: sync);
    api.failure = 422;
    await _tap(tester, 'Вчера');
    expect(sync.drafts, isEmpty);
    api.failure = null;
    sync.failSave = true;
    await _tap(tester, 'Вчера');
    expect(find.text('Не удалось сохранить фильтры отчёта.'), findsOneWidget);
    expect(find.text('28.02.2026'), findsOneWidget);
    expect(sync.drafts, isEmpty);
  });

  testWidgets(
    'Офлайн и сохранённый снимок блокируют экспорт, отзыв доступа скрывает экран',
    (tester) async {
      final api = _Api();
      final sync = _FakeSync();
      await _mount(tester, api, sync: sync, export: true);
      bool exportEnabled() => tester
          .widget<PopupMenuButton<String>>(find.byType(PopupMenuButton<String>))
          .enabled;
      expect(exportEnabled(), isTrue);
      sync.connection(disconnected: true);
      await tester.pumpAndSettle();
      expect(find.text('Без сети'), findsOneWidget);
      expect(find.text('УК Солнце'), findsOneWidget);
      expect(exportEnabled(), isFalse);
      final beforeReconnect = api.queries.length;
      sync.connection();
      await tester.pumpAndSettle();
      expect(api.queries.length, beforeReconnect);
      expect(exportEnabled(), isFalse);
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.queries.length, beforeReconnect + 1);
      expect(exportEnabled(), isTrue);
      sync.connection(snapshot: DateTime(2026, 3, 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('Сохранённые данные'), findsOneWidget);
      expect(find.text('УК Солнце'), findsOneWidget);
      expect(exportEnabled(), isFalse);
      sync.connection(revoked: true);
      await tester.pumpAndSettle();
      expect(find.text('УК Солнце'), findsNothing);
      expect(find.byTooltip('Выгрузить отчёт'), findsNothing);
      expect(find.textContaining('Доступ изменился'), findsOneWidget);
      expect(api.exports, isEmpty);
    },
  );

  testWidgets('Отзыв доступа скрывает открытые фильтры без записи черновика', (
    tester,
  ) async {
    final api = _Api();
    final sync = _FakeSync();
    await _mount(tester, api, sync: sync);
    await _tap(tester, 'Поиск и фильтры');
    await tester.enterText(find.byKey(const ValueKey('q')), 'Личный запрос');
    sync.connection(revoked: true);
    await tester.pumpAndSettle();
    expect(find.text('Личный запрос'), findsNothing);
    expect(find.text('Применить'), findsNothing);
    expect(find.text('УК Солнце'), findsNothing);
    expect(find.textContaining('Доступ изменился'), findsOneWidget);
    expect(sync.drafts, isEmpty);
  });

  testWidgets(
    'После отмены формы обновление использует исходные фильтры один раз',
    (tester) async {
      final api = _Api();
      final sync = _FakeSync();
      await _mount(tester, api, sync: sync);
      await _tap(tester, 'Вчера');
      final selected = api.queries.last;
      final before = api.queries.length;
      await _tap(tester, 'Поиск и фильтры');
      await tester.enterText(find.byKey(const ValueKey('q')), 'Не применять');
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.queries.length, before);
      expect(find.text('Не применять'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(api.queries.sublist(before), [selected]);
      expect(sync.drafts[_filterKey]?['query'], selected);
      expect(find.textContaining('Не применять'), findsNothing);
    },
  );

  testWidgets(
    'При новом снимке обновляются обе страницы без потери прокрутки',
    (tester) async {
      final api = _Api();
      final sync = _FakeSync();
      await _mount(tester, api, height: 680, sync: sync);
      await _tap(tester, 'Операции');
      await _nextPage(tester);
      await _tapInList(tester, 'Оплата труда');
      final controller = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      final offset = controller.offset;
      expect(offset, greaterThan(0));
      final before = api.queries.length;
      api.adjust = (result) {
        result['snapshot'] = 782;
        if (result['offset'] == 1) {
          result['rows'] = [
            {..._summary, 'delta_cents': -20005},
          ];
        }
      };
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.queries.sublist(before), [
        api.queries.first,
        {'from_date': _today, 'to_date': _today, 'snapshot': 782, 'offset': 1},
      ]);
      expect(find.text(formatMoney(-20005)), findsOneWidget);
      expect(controller.offset, closeTo(offset, 0.1));
      expect(find.textContaining('Показать ещё'), findsNothing);
    },
  );

  testWidgets(
    'Сохранённая зарплатная детализация требует повторной проверки прав',
    (tester) async {
      final api = _Api()..adjust = (result) => result['rows'] = [_row(true)];
      final sync = _FakeSync()..connection(disconnected: true);
      await _mount(tester, api, sync: sync, export: true);
      expect(find.textContaining('Для проверки доступа'), findsOneWidget);
      expect(find.text('УК Солнце'), findsNothing);
      expect(find.byTooltip('Выгрузить отчёт'), findsNothing);
      api.adjust = null;
      sync.connection();
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('УК Солнце'), findsOneWidget);
      expect(find.textContaining('Для проверки доступа'), findsNothing);
    },
  );

  testWidgets(
    'При изменении выборки во время выгрузки файл не передаётся на сохранение',
    (tester) async {
      final api = _Api();
      final pending = api.pendingExport = Completer<Uint8List>();
      final sync = _FakeSync();
      await _mount(tester, api, sync: sync, export: true);
      await tester.tap(find.byTooltip('Выгрузить отчёт'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PDF · Сводка'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(api.exports.single.$2['snapshot'], 781);
      api.adjust = (result) => result['snapshot'] = 782;
      sync.changed();
      await tester.pump();
      pending.complete(Uint8List.fromList([1, 2, 3]));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Повторите выгрузку после обновления.'),
        findsOneWidget,
      );
      expect(find.text('Файл сохранён.'), findsNothing);
      expect(api.queries.length, 2);
      expect(tester.takeException(), isNull);
    },
  );
}
