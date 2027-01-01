import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/journal/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'finance_journal_sync_support.dart';

typedef _Json = Map<String, dynamic>;

const _account = {
  'id': 5,
  'kind': 'cash',
  'name': 'Офис',
  'active': true,
  'opening_date': '2026-03-01',
  'balance_cents': 350000,
  'opening_cents': 4000000,
  'restricted_cents': 0,
  'available_cents': 350000,
  'assignee_ids': <int>[],
  'details': <String, dynamic>{},
};
const _entry = <String, dynamic>{
  'id': 15,
  'account_id': 5,
  'delta_cents': -1850000,
  'category': 'Лифт',
  'kind': 'expense',
  'source': 'purchase',
  'status': 'posted',
  'account_name': 'Офис',
  'incident_id': 418,
  'direction': 'uk',
  'actor_name': 'Диспетчер',
  'balance_before_cents': 5200000,
  'balance_after_cents': 3350000,
  'organization_name': 'УК Заря',
  'occurred_on': '2026-03-04',
  'occurred_time': null,
  'timezone': 'Europe/Moscow',
  'created_at': '2026-03-05T05:30:25Z',
  'details': {'purchase_id': 88, 'document': 'Акт 99'},
};
const _period = {
  'opening_cents': 20000000,
  'closing_cents': 20350000,
  'started_cents': 0,
  'income_cents': 4200000,
  'expense_cents': 3850000,
  'change_cents': 350000,
  'transfer_cents': 1000000,
  'incomes': [
    {'account_kind': 'cash', 'amount_cents': 1200000},
  ],
  'expenses': [
    {'category': 'Лифт', 'amount_cents': 1850000},
  ],
};

class _Rights extends PermissionStateNotifier {
  _Rights(this.rights);
  final Set<String> rights;
  void withdrawPayroll() => state = const PermissionSnapshot(
    isLoaded: true,
    permissions: {'finance.read': true},
  );
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {for (final key in rights) key: true},
  );
}

class _Api extends FinanceApi {
  _Api() : super(Dio());
  final List<String> paths = [];
  final List<_Json> pages = [];
  final List<_Json> overviewFilters = [];
  Completer<void>? holdNextPage;
  Completer<void>? holdOverview;
  int? failure;
  int total = 1;
  _Json entry = _entry;
  _Json tasks = {};
  _Json overview = {};
  _Json page = {};
  _Json totals = {};
  List<_Json> periods = [];
  _Json result = {'entry_id': 15};

  @override
  Future<dynamic> get(String path, {_Json? query}) async {
    paths.add(path);
    if (path == '/journal/entries') pages.add(query!);
    if (failure case final int code) {
      final options = RequestOptions(path: path);
      throw DioException(
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: code),
      );
    }
    switch (path) {
      case '/journal/overview':
        overviewFilters.add({...?query});
        if (holdOverview case final wait?) {
          holdOverview = null;
          await wait.future;
        }
        return {
          'organization_name': 'УК Заря',
          'today': '2026-03-05',
          'timezone': 'Europe/Moscow',
          'from_date': query?['from_date'] ?? '2026-03-04',
          'to_date': query?['to_date'] ?? '2026-03-04',
          'updated_at': '2026-03-05T09:30:11Z',
          'accounts': [_account],
          'current': {
            'balance_cents': 20750000,
            'available_cents': 20750000,
            'restricted_cents': 0,
            'reserved_cents': 0,
            'transit_cents': 0,
            'unconfirmed_count': 0,
          },
          'period': _period,
          'attention': {
            ...tasks,
            'bank_count': 2,
            'transit_count': 1,
            'unallocated_count': 0,
          },
          'recent': [entry],
          ...overview,
        };
      case '/journal/entries':
        final response = <String, dynamic>{
          'items': [entry],
          'accounts': [_account],
          'snapshot': 73,
          'total': total,
          'today': '2026-03-05',
          'totals': {
            'in_cents': 5200000,
            'out_cents': 4850000,
            'income_cents': 4200000,
            'expense_cents': 3850000,
            'refund_income_cents': 10000,
            'refund_expense_cents': 25000,
            'change_cents': 350000,
            ...totals,
          },
          ...page,
        };
        // Зафиксировать ответ до следующего события, как при задержке сети.
        final release = holdNextPage;
        holdNextPage = null;
        if (release != null) await release.future;
        return response;
      case '/journal/entries/15':
        return entry;
      case '/journal/results/Req-id_1':
        return result;
      case '/journal/periods':
        return periods;
      case '/staff':
        return [];
      case '/journal/accounts':
        return [_account];
      case '/context':
        return {'today': '2026-03-05'};
      default:
        throw StateError(path);
    }
  }
}

class _ExpenseApi extends _Api {
  bool officeActive = true;
  final writes = <_Json>[];

  @override
  Future<dynamic> get(String path, {_Json? query}) async {
    if (path != '/journal/options') return super.get(path, query: query);
    paths.add(path);
    return {
      'today': '2026-03-05',
      'accounts': [
        if (officeActive) _account,
        {..._account, 'id': 6, 'name': 'Касса участка'},
      ],
      'staff': [],
      'houses': [],
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    if (path != '/journal/manual') throw StateError(path);
    final request = data as _Json;
    writes.add(request);
    entry = {
      ..._entry,
      'source': 'manual',
      'description': request['description'],
      'details': request,
      'delta_cents': -(request['amount_cents'] as int),
    };
    return {'entry_id': 15};
  }
}

Future<ProviderContainer> _show(
  WidgetTester tester,
  Widget screen,
  _Api api, {
  Set<String> rights = const {'finance.read'},
  double width = 430,
  double scale = 1,
  List<RouteSettings>? targets,
  JournalTestSync? sync,
}) async {
  if (sync != null) {
    bindFinanceSync(api, sync);
    addTearDown(sync.dispose);
  }
  tester.view.physicalSize = Size(width, 960);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final scope = ProviderContainer.test(
    overrides: [
      financeApiProvider.overrideWithValue(api),
      permissionStateProvider.overrideWith(() => _Rights(rights)),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: scope,
      child: MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: screen,
        onGenerateRoute: (settings) {
          targets?.add(settings);
          return MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Источник')),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return scope;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _changed(WidgetTester tester, JournalTestSync sync) async {
  sync.changed();
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  group('Ручной расход', () {
    final payee = find.byKey(const ValueKey('counterparty'));

    EditableText editor(WidgetTester t) => t.widget<EditableText>(
      find.descendant(of: payee, matching: find.byType(EditableText)),
    );

    Future<void> start(
      WidgetTester t,
      _ExpenseApi api,
      JournalTestSync sync,
    ) async {
      await _show(
        t,
        const JournalScreen(filters: {'q': 'Акт'}),
        api,
        rights: {'finance.read', 'finance.post'},
        width: 1200,
        sync: sync,
      );
      await _tap(t, find.byTooltip('Новая операция'));
      await _tap(t, find.text('Прочий расход'));
      await _tap(t, find.text('Выберите').first);
      await _tap(t, find.text('Офис'));
      await t.enterText(find.byKey(const ValueKey('amount')), '23,45');
      await t.enterText(find.byKey(const ValueKey('document')), 'Акт № 5');
      await t.pumpAndSettle();
    }

    Future<void> focusPayee(WidgetTester t) async {
      await t.ensureVisible(payee);
      await t.pumpAndSettle();
      t.semantics.tap(find.semantics.byLabel('Получатель'));
      await t.pumpAndSettle();
      expect(editor(t).focusNode.hasFocus, isTrue);
    }

    testWidgets(
      'Семантический переход от документа к получателю и возврат из карточки без повторной записи',
      (t) async {
        final api = _ExpenseApi();
        final sync = JournalTestSync();
        await start(t, api, sync);
        await focusPayee(t);
        await t.enterText(
          find.byKey(const ValueKey('description')),
          'Материалы',
        );
        await t.enterText(find.byKey(const ValueKey('reason')), 'Ручной учёт');
        await focusPayee(t);
        t.testTextInput.enterText('Получатель платежа');
        await t.pumpAndSettle();
        await _tap(t, find.text('Проверить'));
        await _tap(t, find.text('Изменить'));
        expect(editor(t).controller.text, 'Получатель платежа');
        expect(find.text('Акт № 5'), findsOneWidget);
        await _tap(t, find.text('Проверить'));
        await _tap(t, find.text('Провести операцию'));
        expect(find.text('Операция № 15'), findsOneWidget);
        expect(api.writes.single['counterparty'], 'Получатель платежа');
        expect(api.writes.single['amount_cents'], 2345);
        expect(api.writes.single['account_id'], 5);
        expect(api.writes.single['document'], 'Акт № 5');
        await _changed(t, sync);
        expect(api.pages, hasLength(1));
        await t.pageBack();
        await t.pumpAndSettle();
        expect(find.text('Журнал операций'), findsOneWidget);
        expect(api.pages, hasLength(2));
        expect(api.pages.last, {'q': 'Акт', 'limit': 50, 'offset': 0});
        expect(api.writes, hasLength(1));
        expect(api.paths.where((p) => p == '/journal/options'), hasLength(1));
        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpAndSettle();
        expect(sync.listeners, 0);
      },
    );

    testWidgets(
      'Изменение доступных касс не сбрасывает фокус и курсор получателя',
      (t) async {
        final api = _ExpenseApi();
        final sync = JournalTestSync();
        await start(t, api, sync);
        await focusPayee(t);
        const input = TextEditingValue(
          text: 'Учебный получатель',
          selection: TextSelection.collapsed(offset: 4),
        );
        t.testTextInput.updateEditingValue(input);
        await t.pumpAndSettle();
        expect(editor(t).controller.value, input);
        api.officeActive = false;
        await _changed(t, sync);
        expect(find.text('Выберите'), findsOneWidget);
        expect(editor(t).focusNode.hasFocus, isTrue);
        expect(editor(t).controller.value, input);
        expect(find.text('Акт № 5'), findsOneWidget);
        expect(api.writes, isEmpty);
      },
    );
  });

  testWidgets('Период открывает операции счёта только за даты закрытия', (
    tester,
  ) async {
    final api = _Api()
      ..periods = [
        {
          'active': true,
          'id': 42,
          'actor_id': 3,
          'created_at': '2026-03-05T05:30:25Z',
          'through': '2026-03-04',
          'details': {
            'from': '2026-03-01',
            'reason': 'Сверено',
            'total_cents': 350000,
            'accounts': [
              {..._account, 'in_cents': 1200000, 'out_cents': 4850000},
            ],
          },
        },
      ];
    await _show(tester, const PeriodsScreen(), api);
    await _tap(tester, find.text('01.03.2026 — 04.03.2026'));
    await _tap(tester, find.text('Посмотреть операции'));
    expect(api.pages.last, containsPair('account_id', 5));
    expect(api.pages.last, containsPair('from_date', '2026-03-01'));
    expect(api.pages.last, containsPair('to_date', '2026-03-04'));
  });
  for (final right in ['payroll.read', 'payroll.manage', 'payroll.pay']) {
    testWidgets('Переход из журнала к выплате по номеру проводки с $right', (
      tester,
    ) async {
      final api = _Api()
        ..entry = {
          ..._entry,
          'source': 'payroll',
          'details': {'payment_id': 707, 'document': 'Секрет'},
        };
      final events = <RouteSettings>[];
      await _show(
        tester,
        const JournalScreen(entryId: 15),
        api,
        rights: {'finance.read', right},
        targets: events,
      );
      expect(find.textContaining('Секрет'), findsNothing);
      await _tap(tester, find.text('Расчёты с сотрудниками'));
      expect(events.single.name, '/finance/payout-entry');
      expect(events.single.arguments, 15);
    });
  }

  testWidgets(
    'Прошлый период отдельно от текущего баланса и переход с итоговой суммы',
    (tester) async {
      final api = _Api();
      await _show(tester, const OverviewScreen(), api);
      expect(find.text('На конец выбранного периода'), findsOneWidget);
      expect(find.text(formatMoney(20350000)), findsWidgets);
      expect(find.text('Сейчас · ${formatMoney(20750000)}'), findsOneWidget);
      expect(find.byTooltip('Новая операция'), findsNothing);
      await _tap(tester, find.text('Расходы'));
      expect(api.pages.last, containsPair('movement', 'expense'));
      expect(api.pages.last, containsPair('from_date', '2026-03-04'));
      expect(api.pages.last, containsPair('to_date', '2026-03-04'));
      expect(find.textContaining('Время не указано'), findsOneWidget);
      expect(find.text(formatMoney(-1850000)), findsOneWidget);
      expect(find.text('Вся выборка · 1'), findsOneWidget);
    },
  );

  testWidgets(
    'Потеря сети сохраняет прежнее время. Отказ доступа очищает суммы',
    (tester) async {
      final api = _Api();
      await _show(tester, const OverviewScreen(), api);
      api.failure = 503;
      await _tap(tester, find.byTooltip('Обновить'));
      expect(find.textContaining('09:30:11'), findsOneWidget);
      expect(find.text(formatMoney(20350000)), findsWidgets);
      api.failure = 403;
      await _tap(tester, find.byTooltip('Обновить'));
      expect(find.textContaining('09:30:11'), findsNothing);
      expect(find.text(formatMoney(20350000)), findsNothing);
      expect(find.textContaining('Недостаточно прав'), findsOneWidget);
    },
  );

  testWidgets(
    'Смена организации убирает документ и блокирует повтор старого номера',
    (tester) async {
      final api = _Api();
      final container = await _show(
        tester,
        const JournalScreen(entryId: 15),
        api,
      );
      expect(find.text('Акт 99'), findsOneWidget);
      final replacement = _Api();
      container.updateOverrides([
        financeApiProvider.overrideWithValue(replacement),
        permissionStateProvider.overrideWith(() => _Rights({'finance.read'})),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Акт 99'), findsNothing);
      expect(find.textContaining('Сеанс изменился'), findsOneWidget);
      expect(replacement.paths, isEmpty);
    },
  );

  testWidgets('Полномочие проведения не открывает журнал', (tester) async {
    final api = _Api();
    await _show(tester, const JournalScreen(), api, rights: {'finance.post'});
    expect(api.paths, isEmpty);
    expect(find.textContaining('Нет доступа'), findsOneWidget);
  });

  testWidgets('Журнал и карточка указывают банк как источник своего перевода', (
    tester,
  ) async {
    final api = _Api()
      ..entry = {
        ..._entry,
        'source': 'transfer',
        'kind': 'transfer',
        'account_kind': 'cash',
        'category': 'Перевод между счетами',
        'delta_cents': 100000,
        'details': {'transfer_from_kind': 'bank'},
      };
    await _show(tester, const JournalScreen(), api);
    expect(find.textContaining('С расчётного счёта'), findsOneWidget);
    await _tap(tester, find.text('Перевод между счетами'));
    expect(find.text('С расчётного счёта'), findsOneWidget);
    expect(find.textContaining('Свой перевод'), findsWidgets);
  });

  final privateEntry = {
    ..._entry,
    'source': 'payroll',
    'category': 'Секрет',
    'actor_name': 'Секрет',
    'description': 'Секрет',
    'details': {'document': 'Секрет', 'purchase_id': 77},
  };

  testWidgets(
    'Журнал скрывает старый ответ с персональными выплатами без допуска',
    (tester) async {
      final api = _Api()..entry = privateEntry;
      await _show(tester, const JournalScreen(), api, scale: 1.55, width: 375);
      expect(find.textContaining('Секрет'), findsNothing);
      expect(find.text(formatMoney(-1850000)), findsNothing);
      expect(find.textContaining('№ 15'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Устаревшая ссылка не показывает сумму даже при старом ответе сервера',
    (tester) async {
      final api = _Api()..entry = privateEntry;
      await _show(tester, const JournalScreen(entryId: 15), api);
      expect(
        find.text('Запись не найдена или больше недоступна.'),
        findsOneWidget,
      );
      expect(find.text(formatMoney(-1850000)), findsNothing);
      expect(find.text('Расчёты с сотрудниками'), findsNothing);
    },
  );

  testWidgets(
    'Отзыв права сразу скрывает открытую карточку даже до смены сеанса',
    (tester) async {
      final api = _Api()..entry = privateEntry;
      final container = await _show(
        tester,
        const JournalScreen(entryId: 15),
        api,
        rights: {'finance.read', 'payroll.pay'},
      );
      expect(find.text(formatMoney(-1850000)), findsOneWidget);
      final rights =
          container.read(permissionStateProvider.notifier) as _Rights;
      rights.withdrawPayroll();
      await tester.pumpAndSettle();
      expect(find.text(formatMoney(-1850000)), findsNothing);
      expect(find.textContaining('№ 15'), findsNothing);
      expect(find.text('Расчёты с сотрудниками'), findsNothing);
    },
  );

  testWidgets(
    'Ответ 404 при перепроверке старой выплаты очищает последнюю запись',
    (tester) async {
      final api = _Api()..entry = privateEntry;
      await _show(
        tester,
        const JournalScreen(entryId: 15),
        api,
        rights: {'finance.read', 'payroll.read'},
      );
      expect(find.text(formatMoney(-1850000)), findsOneWidget);
      api.failure = 404;
      await _tap(tester, find.byTooltip('Обновить'));
      expect(find.text(formatMoney(-1850000)), findsNothing);
      expect(find.text('Расчёты с сотрудниками'), findsNothing);
    },
  );

  testWidgets(
    'Вместо пустого списка показан общий итог оплаты труда за полный период',
    (tester) async {
      final api = _Api()
        ..page = {
          'items': [],
          'total': 0,
          'period_adjusted': true,
          'from_date': null,
          'to_date': '2026-02-28',
        }
        ..totals = {'payroll_cents': 378451};
      await _show(tester, const JournalScreen(), api);
      expect(find.textContaining('Отдельные выплаты скрыты'), findsOneWidget);
      expect(
        find.textContaining('с начала учёта по 28.02.2026'),
        findsOneWidget,
      );
      expect(find.text('Операций по этим условиям нет'), findsNothing);
      expect(find.text('Оплата труда'), findsOneWidget);
      expect(find.text(formatMoney(378451)), findsOneWidget);
      await _tap(tester, find.text('Оплата труда'));
      expect(api.paths, ['/journal/entries']);
    },
  );

  testWidgets(
    'По счёту видны предупреждение и закрытые остатки в таблице и карточке',
    (tester) async {
      final api = _Api()
        ..page = {'payroll_excluded': true}
        ..entry = {
          ..._entry,
          'balance_private': true,
          'balance_before_cents': null,
          'balance_after_cents': null,
          'linked': [privateEntry],
        };
      await _show(tester, const JournalScreen(accountId: 5), api, width: 1440);
      expect(find.text('Отбор и итоги без оплаты труда'), findsOneWidget);
      expect(find.text('Скрыто'), findsOneWidget);
      await _tap(tester, find.textContaining('Лифт'));
      expect(find.text('Скрыто'), findsNWidgets(3));
      expect(find.text('Остаток не задан'), findsNothing);
      expect(find.text('Связанные операции'), findsNothing);
    },
  );

  testWidgets('Вместо оборотов зарплатных счетов остаются итоги компании', (
    tester,
  ) async {
    final hidden = {
      ..._account,
      'balance_private': true,
      'balance_cents': null,
      'available_cents': null,
      'reserved_cents': null,
      'in_cents': null,
      'out_cents': null,
    };
    final api = _Api()
      ..overview = {
        'accounts': [
          hidden,
          {...hidden, 'id': 8, 'kind': 'bank', 'name': 'Банк'},
        ],
      };
    await _show(tester, const OverviewScreen(), api);
    expect(
      find.textContaining('Остатки отдельных счетов скрыты'),
      findsOneWidget,
    );
    expect(find.text(formatMoney(20750000)), findsWidgets);
    await tester.scrollUntilVisible(find.text('Кассы и счета'), 120);
    expect(find.text('Скрыто'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Позиция журнала хранит только отбор, данные после возврата читаются заново',
    (tester) async {
      final api = _Api();
      final position = JournalPosition();
      await _show(tester, JournalScreen(position: position), api);
      await _tap(tester, find.text('Фильтры и поиск'));
      await tester.enterText(find.byKey(const ValueKey('q')), 'Лифт');
      await _tap(tester, find.text('Применить'));
      final count = api.pages.length;
      expect(position.filters['q'], 'Лифт');
      await tester.pumpWidget(const SizedBox.shrink());
      await _show(tester, JournalScreen(position: position), api);
      expect(api.pages.length, greaterThan(count));
      expect(api.pages.last['q'], 'Лифт');
      expect(find.text('«Лифт»'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Выбытие.*Лифт.*Офис')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Из обзора доступна только статья оплаты труда за фактический период',
    (tester) async {
      final api = _Api()
        ..overview = {
          'period_adjusted': true,
          'from_date': '2026-02-01',
          'to_date': '2026-02-28',
          'period': {
            ..._period,
            'expenses': [
              {'category': 'Оплата труда', 'amount_cents': 378451},
            ],
          },
          'recent': [privateEntry],
        }
        ..page = {'items': [], 'total': 0}
        ..totals = {'payroll_cents': 378451};
      await _show(tester, const OverviewScreen(), api);
      expect(find.textContaining('полные месяцы'), findsOneWidget);
      expect(find.textContaining('с 01.02.2026 по 28.02.2026'), findsWidgets);
      await tester.scrollUntilVisible(find.text('Последние операции'), 220);
      expect(find.textContaining('Отдельные выплаты скрыты'), findsOneWidget);
      expect(find.text(formatMoney(-1850000)), findsNothing);
      await _tap(tester, find.text('Оплата труда'));
      expect(api.pages.last, containsPair('category', 'Оплата труда'));
      expect(api.pages.last, containsPair('from_date', '2026-02-01'));
      expect(api.pages.last, containsPair('to_date', '2026-02-28'));
      expect(find.text('Общий итог'), findsOneWidget);
    },
  );

  testWidgets(
    'Поиск и явная зарплатная статья не отправляются вместе без допуска',
    (tester) async {
      final api = _Api()
        ..page = {'items': [], 'total': 0}
        ..totals = {'payroll_cents': 0};
      await _show(
        tester,
        const JournalScreen(filters: {'category': 'Оплата труда'}),
        api,
      );
      await _tap(tester, find.text('Фильтры и поиск'));
      await tester.enterText(find.byKey(const ValueKey('q')), '15');
      await _tap(tester, find.text('Применить'));
      expect(find.textContaining('Уберите уточняющие фильтры'), findsOneWidget);
      expect(api.pages, hasLength(1));
    },
  );

  testWidgets(
    'Касса и поиск переживают возврат из карточки. Ссылка ведёт в закупку',
    (tester) async {
      final api = _Api();
      final events = <RouteSettings>[];
      await _show(
        tester,
        const JournalScreen(accountId: 5),
        api,
        rights: {'finance.read', 'purchase.read'},
        targets: events,
      );
      await _tap(tester, find.text('Фильтры и поиск'));
      await tester.enterText(find.byKey(const ValueKey('q')), 'Акт 99');
      await _tap(tester, find.text('Вчера'));
      await _tap(tester, find.text('Применить'));
      final query = api.pages.last;
      expect(query, containsPair('account_id', 5));
      expect(query, containsPair('q', 'Акт 99'));
      expect(query, containsPair('from_date', '2026-03-04'));
      await _tap(tester, find.text('Лифт'));
      expect(find.text(formatMoney(5200000)), findsOneWidget);
      expect(find.text(formatMoney(3350000)), findsOneWidget);
      await _tap(tester, find.text('Закупка'));
      expect(events.single.name, '/finance/purchase');
      expect(events.single.arguments, 88);
      Navigator.of(tester.element(find.text('Источник'))).pop();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(api.pages.last, query);
      expect(find.text('«Акт 99»'), findsOneWidget);
    },
  );

  testWidgets(
    'Крупный экран открывает карточку рядом. Страницы используют один снимок',
    (tester) async {
      final api = _Api()..total = 51;
      await _show(tester, const JournalScreen(), api, width: 1440);
      expect(find.text('После на счёте'), findsOneWidget);
      await _tap(tester, find.textContaining('Лифт'));
      expect(find.text('Операция № 15'), findsOneWidget);
      expect(find.text('Вся выборка · 51'), findsOneWidget);
      await _tap(tester, find.byTooltip('Следующая страница'));
      expect(api.pages.last, containsPair('snapshot', 73));
      expect(api.pages.last, containsPair('offset', 50));
      expect(find.text('Операция № 15'), findsNothing);
    },
  );

  testWidgets(
    'Зачисление в пути проверяет операцию повторно перед вводом документа',
    (tester) async {
      final api = _Api()
        ..entry = {
          ..._entry,
          'kind': 'transfer',
          'source': 'transfer',
          'can_confirm': true,
          'transfer_id': 9,
          'status': 'pending',
          'details': {'from_account': 'Касса', 'to_account': 'Банк'},
        };
      await _show(
        tester,
        const JournalScreen(entryId: 15),
        api,
        rights: {'finance.read', 'finance.post'},
      );
      await _tap(tester, find.text('Подтвердить зачисление'));
      expect(api.paths.where((p) => p == '/journal/entries/15'), hasLength(2));
      expect(find.text('Касса → Банк'), findsOneWidget);
      expect(find.text('Документ-основание'), findsOneWidget);
    },
  );

  testWidgets(
    'Доли по направлениям видны отдельно. Чек открывается по номеру оплаты',
    (tester) async {
      final api = _Api()
        ..entry = {
          ..._entry,
          'source': 'cashier',
          'kind': 'income',
          'category': 'Платёж жильца',
          'filtered_cents': 180000,
          'delta_cents': 300000,
          'details': {
            'payment_id': 19,
            'payment_document_id': 139,
            'cashier_name': 'Кассир смены',
            'services': [
              {'label': 'Содержание', 'amount_cents': 180000},
              {'label': 'Отопление', 'amount_cents': 120000},
            ],
            'allocations': [
              {'direction': 'uk', 'amount_cents': 180000},
              {'direction': 'rso', 'amount_cents': 120000},
            ],
          },
        };
      final targets = <RouteSettings>[];
      await _show(
        tester,
        const JournalScreen(filters: {'direction': 'uk'}),
        api,
        targets: targets,
      );
      expect(find.text('+${formatMoney(180000)}'), findsOneWidget);
      await _tap(tester, find.text('Платёж жильца'));
      expect(find.text('+${formatMoney(300000)}'), findsOneWidget);
      expect(find.text('Ресурсоснабжение'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Отопление'), 260);
      expect(find.text('Отопление'), findsOneWidget);
      await _tap(tester, find.text('Открыть чек'));
      expect(targets.single.name, '/finance/payment');
      expect(targets.single.arguments, 19);
    },
  );

  testWidgets(
    'Доля закупки по дому открывает полную разбивку по направлениям',
    (tester) async {
      final api = _Api()
        ..entry = {
          ..._entry,
          'filtered_cents': -700000,
          'details': {
            'purchase_id': 88,
            'allocations': [
              {'house_id': 1, 'direction': 'uk', 'amount_cents': 700000},
              {'house_id': 2, 'direction': 'rso', 'amount_cents': 1150000},
            ],
          },
        };
      await _show(
        tester,
        const JournalScreen(filters: {'house_id': 1, 'direction': 'uk'}),
        api,
      );
      expect(api.pages.last, containsPair('house_id', 1));
      expect(find.text(formatMoney(-700000)), findsOneWidget);
      await _tap(tester, find.text('Лифт'));
      expect(find.text(formatMoney(-1850000)), findsOneWidget);
      expect(find.text('Дом № 1 · Управление домами'), findsOneWidget);
      expect(find.text('Дом № 2 · Ресурсоснабжение'), findsOneWidget);
    },
  );

  testWidgets(
    'Отбор переводов в пути учитывает передачи из предыдущих периодов',
    (tester) async {
      final api = _Api();
      await _show(tester, const OverviewScreen(), api);
      await tester.scrollUntilVisible(find.text('Ожидают зачисления'), 300);
      await _tap(tester, find.text('Ожидают зачисления'));
      expect(api.pages.last, containsPair('movement', 'transfer'));
      expect(api.pages.last, containsPair('status', 'pending'));
      expect(api.pages.last.containsKey('from_date'), isFalse);
      expect(api.pages.last.containsKey('to_date'), isFalse);
    },
  );

  testWidgets(
    'Конфликт страниц требует явного обновления с прежними фильтрами и без снимка',
    (tester) async {
      final api = _Api()..total = 51;
      await _show(tester, const JournalScreen(accountId: 5), api);
      api.failure = 409;
      await _tap(tester, find.byTooltip('Следующая страница'));
      expect(api.pages.last, containsPair('snapshot', 73));
      expect(api.pages.last, containsPair('offset', 50));
      expect(find.textContaining('Данные изменились'), findsOneWidget);
      api.failure = null;
      await _tap(tester, find.text('Обновить'));
      expect(api.pages.last, containsPair('account_id', 5));
      expect(api.pages.last, containsPair('offset', 0));
      expect(api.pages.last.containsKey('snapshot'), isFalse);
    },
  );

  for (final purchases in [false, true]) {
    testWidgets('Задачи смен и отбор по праву purchase.read = $purchases', (
      tester,
    ) async {
      final api = _Api()
        ..tasks = {
          'shift_count': 1,
          'purchase_count': 3,
          'act_count': 0,
          'due_count': 2,
        };
      final events = <RouteSettings>[];
      await _show(
        tester,
        const OverviewScreen(),
        api,
        rights: {'finance.read', if (purchases) 'purchase.read'},
        targets: events,
      );
      await tester.scrollUntilVisible(find.text('Смены на сверке'), 300);
      expect(find.text('Закупки без акта'), findsNothing);
      expect(
        find.text('Истекает срок закупки'),
        purchases ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Ожидают решения'),
        purchases ? findsOneWidget : findsNothing,
      );
      await _tap(
        tester,
        find.text(purchases ? 'Ожидают решения' : 'Смены на сверке'),
      );
      expect(
        events.single.name,
        purchases ? '/finance/purchases' : '/finance/shifts',
      );
    });
  }

  const checkTitle = 'Проверить результат по номеру';
  testWidgets(
    'Проверка номера после перезапуска только читает сохранённый результат',
    (tester) async {
      final api = _Api()
        ..entry = {
          ..._entry,
          'details': {'supplier': 'Снабжение', 'counterparty': 'Снабжение'},
        };
      await _show(
        tester,
        const OverviewScreen(),
        api,
        rights: {'finance.read', 'finance.post'},
      );
      await _tap(tester, find.byTooltip('Новая операция'));
      await _tap(tester, find.text(checkTitle));
      await tester.enterText(find.byType(TextField), '../id_12');
      await _tap(tester, find.text('Проверить'));
      expect(find.textContaining('от 8 до 64'), findsOneWidget);
      expect(api.paths, ['/journal/overview']);
      await tester.enterText(find.byType(TextField), 'Req-id_1');
      await _tap(tester, find.text('Проверить'));
      expect(api.paths, [
        '/journal/overview',
        '/journal/results/Req-id_1',
        '/journal/entries/15',
      ]);
      expect(find.text('Операция № 15'), findsOneWidget);
      expect(find.text('Снабжение'), findsOneWidget);
      expect(find.text('Поставщик'), findsNothing);
    },
  );
  testWidgets(
    'Проверяющий без проведения видит предупреждение при 404. При смене организации номер скрыт',
    (tester) async {
      final api = _Api();
      final container = await _show(
        tester,
        const JournalScreen(),
        api,
        rights: {'finance.read', 'finance.correct'},
      );
      expect(find.byTooltip('Новая операция'), findsNothing);
      await _tap(tester, find.byTooltip(checkTitle));
      api.failure = 404;
      await tester.enterText(find.byType(TextField), 'Req-id_1');
      await _tap(tester, find.text('Проверить'));
      expect(
        find.textContaining('Не выдавайте деньги повторно'),
        findsOneWidget,
      );
      expect(api.paths, ['/journal/entries', '/journal/results/Req-id_1']);
      final replacement = _Api();
      container.updateOverrides([
        financeApiProvider.overrideWithValue(replacement),
        permissionStateProvider.overrideWith(
          () => _Rights({'finance.read', 'finance.correct'}),
        ),
      ]);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Проверить'), findsNothing);
      expect(replacement.paths, isEmpty);
    },
  );
  for (final account in [false, true]) {
    testWidgets(
      'Сохранённый номер ведёт в справочник ${account ? 'счетов' : 'периодов'}',
      (tester) async {
        final api = _Api()
          ..result = account ? {'name': 'Офис'} : {'through': '2026-03-01'};
        await _show(
          tester,
          const JournalScreen(),
          api,
          rights: {'finance.read', 'finance.correct'},
        );
        await _tap(tester, find.byTooltip(checkTitle));
        await tester.enterText(find.byType(TextField), 'Req-id_1');
        await _tap(tester, find.text('Проверить'));
        expect(
          find.byType(account ? AccountsScreen : PeriodsScreen),
          findsOneWidget,
        );
        expect(
          api.paths,
          contains(account ? '/journal/accounts' : '/journal/periods'),
        );
      },
    );
  }

  group('Обновления финансового журнала', () {
    for (final width in [393.0, 1100.0]) {
      testWidgets('Позиция кассы при обновлении обзора на ширине $width', (
        tester,
      ) async {
        final sync = JournalTestSync();
        final api = _Api();
        List<_Json> accounts(int cents) => [
          for (int i = 1; i <= 7; i++)
            {
              ..._account,
              'name': 'Касса $i',
              'id': i,
              'balance_cents': cents + i,
            },
        ];
        api.overview = {'accounts': accounts(200000)};
        await _show(
          tester,
          const OverviewScreen(),
          api,
          width: width,
          sync: sync,
        );
        final target = find.text('Касса 5');
        await tester.scrollUntilVisible(
          target,
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await Scrollable.ensureVisible(tester.element(target), alignment: .6);
        await tester.pumpAndSettle();
        final start = tester.getCenter(target);
        final reply = api.holdOverview = Completer<void>();
        sync.changed();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(api.holdOverview, isNull);
        expect(api.overviewFilters, hasLength(2));
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        final during = tester.getCenter(target);
        api.overview = {'accounts': accounts(200100)};
        reply.complete();
        await tester.pumpAndSettle();
        expect(find.text(formatMoney(200105)), findsWidgets);
        expect(api.overviewFilters, hasLength(2));
        expect(
          during,
          start,
          reason: 'При ожидании платежа счёт должен остаться под пальцем',
        );
        expect(tester.getCenter(target), start);
        expect(find.byType(LinearProgressIndicator), findsNothing);
      });
    }

    testWidgets(
      'Обзор сохраняет выбранный в календаре период и получает новые итоги',
      (tester) async {
        final sync = JournalTestSync(pending: 1);
        final api = _Api();
        await _show(tester, const OverviewScreen(), api, sync: sync);
        expect(find.byType(FinanceSyncBar), findsOneWidget);
        expect(find.text('Платёжный календарь'), findsOneWidget);
        expect(find.byIcon(Icons.event_note_rounded), findsOneWidget);
        await _tap(tester, find.byIcon(Icons.date_range_outlined));
        Navigator.of(tester.element(find.byType(DateRangePickerDialog))).pop(
          DateTimeRange(start: DateTime(2026, 3, 1), end: DateTime(2026, 3, 4)),
        );
        await tester.pumpAndSettle();
        const selected = {'from_date': '2026-03-01', 'to_date': '2026-03-04'};
        expect(api.overviewFilters.last, selected);
        final calls = api.overviewFilters.length;
        api.overview = {
          'period': {..._period, 'closing_cents': 20555003},
          'updated_at': '2026-03-05T09:32:24Z',
        };
        await _changed(tester, sync);
        expect(api.overviewFilters, hasLength(calls + 1));
        expect(api.overviewFilters.last, selected);
        expect(find.textContaining('09:32:24'), findsOneWidget);
        expect(find.text(formatMoney(20555003)), findsWidgets);
        expect(find.text(formatMoney(20350000)), findsNothing);
      },
    );

    testWidgets(
      'Вторая страница и выбранная карточка обновляются один раз без старого снимка',
      (tester) async {
        final sync = JournalTestSync(pending: 2);
        final api = _Api()..total = 51;
        const filters = {
          'q': 'Акт 99',
          'from_date': '2026-03-01',
          'to_date': '2026-03-04',
        };
        await _show(
          tester,
          const JournalScreen(accountId: 5, filters: filters),
          api,
          width: 1440,
          sync: sync,
        );
        await _tap(tester, find.byTooltip('Следующая страница'));
        expect(api.pages.last['snapshot'], 73);
        await _tap(tester, find.textContaining('Лифт'));
        expect(find.text('Операция № 15'), findsOneWidget);
        expect(find.byType(FinanceSyncBar), findsOneWidget);
        expect(find.text('На проверке · 2'), findsOneWidget);
        final listeners = sync.listeners;
        final calls = api.paths.length;
        for (final width in [1480.0, 1440.0]) {
          tester.view.physicalSize = Size(width, 960);
          await tester.pumpAndSettle();
        }
        expect(sync.listeners, listeners);
        expect(api.paths, hasLength(calls));
        api.page = {'snapshot': 74};
        api.entry = {
          ..._entry,
          'status': 'matched',
          'details': {'document': 'Акт 99 после сверки'},
        };
        await _changed(tester, sync);
        expect(
          api.paths.skip(calls),
          unorderedEquals(['/journal/entries', '/journal/entries/15']),
        );
        expect(api.pages.last, {
          ...filters,
          'account_id': 5,
          'limit': 50,
          'offset': 50,
        });
        expect(find.text('Операция № 15'), findsOneWidget);
        expect(find.text('Акт 99 после сверки'), findsOneWidget);
        expect(find.text('Сверено'), findsOneWidget);
        expect(find.byType(FinanceSyncBar), findsOneWidget);
        expect(sync.listeners, listeners);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        expect(sync.listeners, 0);
        final afterDispose = api.paths.length;
        await _changed(tester, sync);
        expect(api.paths, hasLength(afterDispose));
      },
    );

    testWidgets(
      'На узком экране одна полоса с очередью и переподключением в списке и карточке',
      (tester) async {
        final sync = JournalTestSync(
          offline: true,
          pending: 3,
          snapshotTime: DateTime(2026, 3, 5, 12, 30),
        );
        final api = _Api();
        await _show(
          tester,
          const JournalScreen(),
          api,
          width: 320,
          scale: 1.2,
          sync: sync,
        );
        final bar = find.byType(FinanceSyncBar);
        expect(bar, findsOneWidget);
        expect(find.textContaining('Без сети'), findsOneWidget);
        await _tap(tester, find.text('На проверке · 3'));
        await _tap(
          tester,
          find.descendant(of: bar, matching: find.text('Обновить')),
        );
        expect(sync.queueOpens, 1);
        expect(sync.reconnects, 1);
        sync.update(offline: false, pending: 1);
        await tester.pumpAndSettle();
        expect(find.text('На проверке · 1'), findsOneWidget);
        await _tap(tester, find.text('Лифт'));
        expect(bar, findsOneWidget);
        expect(find.text('На проверке · 1'), findsOneWidget);
        final requests = api.paths
            .where((p) => p == '/journal/entries/15')
            .length;
        api.entry = {..._entry, 'delta_cents': -143322};
        await _changed(tester, sync);
        expect(
          api.paths.where((p) => p == '/journal/entries/15'),
          hasLength(requests + 1),
        );
        expect(find.text(formatMoney(-143322)), findsOneWidget);
        expect(find.text(formatMoney(-1850000)), findsNothing);
        final beforeBack = api.pages.length;
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(api.pages, hasLength(beforeBack + 1));
        // После возврата журнал остаётся прокрученным до выбранной строки.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 320));
        await tester.pumpAndSettle();
        expect(bar, findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    for (final manual in [true, false]) {
      testWidgets(
        'События во время ${manual ? 'ручного' : 'автоматического'} обновления дают ещё одно чтение',
        (tester) async {
          final sync = JournalTestSync();
          final api = _Api();
          await _show(
            tester,
            const JournalScreen(accountId: 5),
            api,
            sync: sync,
          );
          final started = api.pages.length;
          final release = Completer<void>();
          api.holdNextPage = release;
          api.entry = {..._entry, 'category': 'Промежуточный ответ'};
          if (manual) {
            await tester.tap(find.byTooltip('Обновить'));
          } else {
            sync.changed();
          }
          await tester.pump();
          expect(api.pages, hasLength(started + 1));
          api.entry = {..._entry, 'category': 'После зачисления'};
          sync.changed();
          sync.changed();
          await tester.pump();
          expect(api.pages, hasLength(started + 1));
          release.complete();
          await tester.pumpAndSettle();
          expect(api.pages, hasLength(started + 2));
          expect(api.pages.last['account_id'], 5);
          expect(find.text('После зачисления'), findsOneWidget);
          expect(find.text('Промежуточный ответ'), findsNothing);
        },
      );
    }

    testWidgets(
      'При переподключении повторяем страницу с прежним отбором и новым снимком',
      (tester) async {
        final sync = JournalTestSync();
        final api = _Api()..total = 51;
        await _show(tester, const JournalScreen(accountId: 5), api, sync: sync);
        api.failure = 503;
        await _tap(tester, find.byTooltip('Следующая страница'));
        expect(api.pages.last['snapshot'], 73);
        api.failure = null;
        api.page = {'snapshot': 74};
        await _changed(tester, sync);
        expect(api.pages.last, {'account_id': 5, 'limit': 50, 'offset': 50});
        expect(find.text('Лифт'), findsOneWidget);
      },
    );

    testWidgets(
      'Снимок ответа по номеру не подтверждает проводку без связи с сервером',
      (tester) async {
        final sync = JournalTestSync(offline: true);
        final api = _Api();
        await _show(
          tester,
          const JournalScreen(),
          api,
          sync: sync,
          rights: {'finance.read', 'finance.correct'},
        );
        await _tap(tester, find.byTooltip(checkTitle));
        await tester.enterText(find.byType(TextField), 'Req-id_1');
        await _tap(tester, find.text('Проверить'));
        expect(find.textContaining('нужна связь с сервером'), findsOneWidget);
        expect(api.paths, ['/journal/entries']);
        sync.snapshotTime = DateTime(2026, 3, 5);
        sync.update(offline: false);
        await _tap(tester, find.text('Проверить'));
        expect(api.paths.last, '/journal/results/Req-id_1');
        expect(find.text('Операция № 15'), findsNothing);
        expect(find.text('Req-id_1'), findsOneWidget);
        sync.snapshotTime = null;
        await _tap(tester, find.text('Проверить'));
        expect(find.text('Операция № 15'), findsOneWidget);
      },
    );

    testWidgets(
      'Событие сохраняет незавершённый поиск, применяем только новый фильтр',
      (tester) async {
        final sync = JournalTestSync();
        final api = _Api();
        await _show(tester, const JournalScreen(accountId: 5), api, sync: sync);
        await _tap(tester, find.text('Фильтры и поиск'));
        await tester.enterText(find.byKey(const ValueKey('q')), 'Акт 99');
        sync.update(pending: 1);
        await tester.pumpAndSettle();
        expect(find.textContaining('Журнал обновится'), findsNothing);
        await _changed(tester, sync);
        expect(find.textContaining('Журнал обновится'), findsOneWidget);
        expect(find.text('Акт 99'), findsOneWidget);
        expect(api.pages, hasLength(1));
        await _tap(tester, find.text('Применить'));
        expect(api.pages, hasLength(2));
        expect(api.pages.last, containsPair('q', 'Акт 99'));
        expect(api.pages.last, containsPair('account_id', 5));
      },
    );

    testWidgets(
      'Событие за диалогом проверки не стирает номер и не теряется после закрытия',
      (tester) async {
        final sync = JournalTestSync();
        final api = _Api();
        await _show(
          tester,
          const JournalScreen(),
          api,
          sync: sync,
          rights: {'finance.read', 'finance.correct'},
        );
        await _tap(tester, find.byTooltip(checkTitle));
        await tester.enterText(find.byType(TextField), 'Req-id_1');
        final calls = api.pages.length;
        api.entry = {..._entry, 'category': 'Новые данные'};
        await _changed(tester, sync);
        expect(find.text('Req-id_1'), findsOneWidget);
        await _tap(tester, find.text('Закрыть'));
        expect(api.pages.length, greaterThan(calls));
        expect(find.text('Новые данные'), findsOneWidget);
        expect(api.paths.where((p) => p.contains('/results/')), isEmpty);
      },
    );

    testWidgets(
      'Отзыв доступа скрывает остатки немедленно. После разрешения действует тот же отбор',
      (tester) async {
        final sync = JournalTestSync();
        final api = _Api();
        await _show(tester, const JournalScreen(accountId: 5), api, sync: sync);
        await _tap(tester, find.text('Фильтры и поиск'));
        await tester.enterText(find.byKey(const ValueKey('q')), 'Акт 99');
        await _tap(tester, find.text('Применить'));
        expect(find.text(formatMoney(-1850000)), findsOneWidget);
        sync.update(denied: true);
        await tester.pumpAndSettle();
        expect(find.textContaining('Доступ изменился'), findsWidgets);
        expect(find.text(formatMoney(-1850000)), findsNothing);
        expect(find.text('Лифт'), findsNothing);
        api.entry = {..._entry, 'category': 'После проверки прав'};
        sync.update(denied: false);
        await _changed(tester, sync);
        expect(api.pages.last, containsPair('q', 'Акт 99'));
        expect(api.pages.last, containsPair('account_id', 5));
        expect(find.text('«Акт 99»'), findsOneWidget);
        expect(find.text('После проверки прав'), findsOneWidget);
      },
    );

    testWidgets('Без службы синхронизации остаётся ручное обновление', (
      tester,
    ) async {
      final api = _Api();
      await _show(tester, const JournalScreen(), api);
      expect(find.textContaining('Без сети'), findsNothing);
      expect(find.textContaining('На проверке'), findsNothing);
      api.entry = {..._entry, 'category': 'После обновления'};
      await _tap(tester, find.byTooltip('Обновить'));
      expect(find.text('После обновления'), findsOneWidget);
      expect(api.pages, hasLength(2));
    });
  });
}
