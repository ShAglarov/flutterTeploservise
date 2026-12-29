import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/reports/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Json = Map<String, dynamic>;

const _dates = {'from_date': '2026-03-10', 'to_date': '2026-03-15'};
const _header = {
  ..._dates,
  'today': '2026-03-15',
  'organization_id': 10,
  'generated_at': '2026-03-15T20:30:01+03:00',
};

_Json _main() => {
  ..._header,
  'organization_name': 'УК Сосны',
  'snapshot': 901,
  'filters': <String, String>{},
  'groups': <String, dynamic>{'day': []},
  'options': <String, dynamic>{
    'account_id': [
      {'key': 32, 'label': 'Банк участка'},
    ],
    'house_id': [
      {'key': 17, 'label': 'пр. Мира, 10'},
    ],
  },
  'rows': [],
  'totals': {
    'count': 0,
    for (final name in [
      'income',
      'expense',
      'gross_income',
      'gross_expense',
      'refund_income',
      'refund_expense',
      'transfer_in',
      'transfer_out',
      'change',
    ])
      '${name}_cents': 0,
  },
  'reconciliation': {
    'filtered': false,
    'accounts': [],
    for (final name in [
      'opening',
      'added',
      'change',
      'closing',
      'current',
      'difference',
      'restricted',
      'reserved',
      'pending',
      'conflict',
      'undated',
    ])
      '${name}_cents': 0,
    'pending_count': 0,
    'conflict_count': 0,
    'undated_count': 0,
  },
};

_Json _purchases(_Json query) {
  final empty = query['q'] == 'пусто';
  const base = {
    'incident_id': 418,
    'date': '2026-03-12',
    'revision': 2,
    'status': 'purchased',
    'status_label': 'Куплено',
    'supplier': 'Механика',
    'address': 'ул. Ленина, 10',
    'refunded_cents': 0,
    'pending_refund_cents': 0,
  };
  return {
    ..._header,
    ...query,
    'offset': query['offset'] ?? 0,
    'snapshot': 781,
    'options': {
      'status': [
        {'key': 'approved', 'label': 'Согласовано'},
        {'key': 'purchased', 'label': 'Куплено'},
      ],
      'comparison': [
        {'key': 'saving', 'label': 'Дешевле сметы'},
        {'key': 'limit_changed', 'label': 'Лимит отличается от сметы'},
      ],
    },
    'totals': {
      'count': empty ? 0 : 3,
      'actual_count': 2,
      'estimate_cents': 3800000,
      'limit_cents': 3300000,
      'actual_cents': 3050051,
      'variance_cents': 50051,
      'refunded_cents': 250000,
      'net_cents': 2800051,
      'pending_refund_cents': 50000,
    },
    'rows': [
      if (!empty && query['offset'] == null)
        {
          ...base,
          'id': 52,
          'title': 'Блок управления лифтом',
          'estimate_cents': 2000000,
          'limit_cents': 1900000,
          'actual_cents': 1850051,
          'variance_cents': -149949,
          'refunded_cents': 250000,
          'net_cents': 1600051,
          'pending_refund_cents': 50000,
        },
      if (!empty && query['offset'] != null) ...[
        {
          ...base,
          'id': 51,
          'title': 'Щит управления',
          'estimate_cents': 1000000,
          'limit_cents': 1400000,
          'actual_cents': 1200000,
          'variance_cents': 200000,
          'net_cents': 1200000,
        },
        {
          ...base,
          'id': 50,
          'title': 'Замок',
          'status_label': 'На согласовании',
          'estimate_cents': 800000,
          'limit_cents': null,
          'actual_cents': null,
          'variance_cents': null,
          'net_cents': null,
        },
      ],
    ],
  };
}

class _Api extends FinanceApi {
  _Api() : super(Dio());
  final queries = <_Json>[];
  int? failure;
  int snapshot = 781;
  Completer<_Json>? pending;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '/reports') return _main();
    expect(path, '/reports/purchases');
    queries.add(query!);
    if (failure != null) {
      final request = RequestOptions(path: path);
      throw DioException(
        requestOptions: request,
        response: Response(requestOptions: request, statusCode: failure),
      );
    }
    if (pending != null) return pending!.future;
    return {..._purchases(query), 'snapshot': snapshot};
  }
}

class _FakeSync extends FinanceSync {
  static const key = 'ui/reports/purchases';
  final drafts = <String, _Json>{};
  String? failure;

  @override
  bool offline = false;
  @override
  DateTime? get snapshotTime => offline ? DateTime(2026, 3, 10, 11) : null;
  @override
  int get pending => 0;
  @override
  bool denied = false;
  @override
  Future<_Json?> readDraft(String name) async {
    if (name == key && failure == 'read') throw StateError('read');
    return drafts[name];
  }

  @override
  Future<void> saveDraft(String name, _Json value) async {
    if (name == key && failure == 'save') throw StateError('save');
    drafts[name] = {...value};
  }

  @override
  Future<void> deleteDraft(String name) async {
    if (name == key && failure == 'delete') throw StateError('delete');
    drafts.remove(name);
  }

  @override
  void openQueue(BuildContext context) {}
  @override
  void reconnect() => changed();

  void revoke() {
    denied = true;
    notifyListeners();
    changed();
  }
}

_FakeSync _bind(_Api api) {
  final sync = _FakeSync();
  bindFinanceSync(api, sync);
  addTearDown(sync.dispose);
  return sync;
}

Future<void> _mount(
  WidgetTester tester,
  _Api api, {
  String permission = 'purchase.read',
  double width = 410,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 960);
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
            permissions: {'finance.read': true, permission: true},
          ),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const ReportsScreen(),
        routes: {
          '/finance/purchase': (context) => Scaffold(
            appBar: AppBar(),
            body: Text('Закупка ${ModalRoute.of(context)!.settings.arguments}'),
          ),
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _show(WidgetTester tester, String label) async {
  final target = find.text(label);
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      220,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  await _show(tester, label);
  await tester.tap(find.text(label).first);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester) async {
  await _tap(tester, 'Сверка');
  await _tap(tester, 'Смета и факт закупок');
}

void main() {
  testWidgets(
    'Права на документы и статус администратора не открывают сводку',
    (tester) async {
      final api = _Api();
      await _mount(tester, api, permission: 'purchase.documents');
      await _tap(tester, 'Сверка');
      expect(find.text('Смета и факт закупок'), findsNothing);
      expect(api.queries, isEmpty);
    },
  );

  testWidgets(
    'Полная смета и отклонение купленного за период до загрузки следующих строк',
    (tester) async {
      final api = _Api();
      await _mount(tester, api, width: 1200);
      await _open(tester);
      expect(api.queries.single, _dates);
      expect(find.text('Доступные заявки · 3'), findsOneWidget);
      expect(find.text('Совершено покупок · 2'), findsOneWidget);
      for (final cents in [3800000, 3000000, 3050051, 50051, 2800051]) {
        expect(find.text(formatMoney(cents)), findsOneWidget);
      }
      expect(find.text('Экономия'), findsOneWidget);
      expect(find.text(formatMoney(149949)), findsOneWidget);
      expect(find.text('Ожидаем возврат'), findsWidgets);
      await _tap(tester, 'Решение и версии цен');
      expect(find.text('Закупка 52'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(api.queries.last, _dates);
      await _tap(tester, 'Показать ещё · 1 из 3');
      expect(api.queries.last, {..._dates, 'offset': 1, 'snapshot': 781});
      expect(find.text('№ 51 · Щит управления'), findsOneWidget);
      await _show(tester, 'Покупка не проведена.');
      expect(find.text('Покупка не проведена.'), findsOneWidget);
      expect(find.text('Показать ещё · 1 из 3'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Отбор выполняется на сервере и сбрасывается без потери периода',
    (tester) async {
      final api = _Api();
      await _mount(tester, api, permission: 'purchase.approve');
      await _open(tester);
      await _tap(tester, 'Текущий месяц');
      expect(api.queries.last['from_date'], '2026-03-01');
      await _tap(tester, 'Фильтры закупок');
      await tester.enterText(
        find.byKey(const ValueKey('purchase-search')),
        ' пусто ',
      );
      await tester.enterText(
        find.byKey(const ValueKey('purchase-incident')),
        '418',
      );
      await _tap(tester, 'Статус заявки');
      await _tap(tester, 'Согласовано');
      await _tap(tester, 'Сравнение');
      await _tap(tester, 'Дешевле сметы');
      await _tap(tester, 'Применить');
      final month = {..._dates, 'from_date': '2026-03-01'};
      expect(api.queries.last, {
        ...month,
        'q': 'пусто',
        'incident_id': 418,
        'status': 'approved',
        'comparison': 'saving',
      });
      expect(
        find.textContaining('Нет заявок за выбранный период'),
        findsOneWidget,
      );
      await _tap(tester, 'Фильтры закупок');
      await _tap(tester, 'Сбросить');
      expect(api.queries.last, month);
    },
  );

  testWidgets('У назначенного покупателя изменился доступ во время просмотра', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api, permission: 'purchase.buy');
    await _open(tester);
    api.failure = 409;
    await _tap(tester, 'Показать ещё · 1 из 3');
    expect(find.textContaining('Заявки изменились'), findsOneWidget);
    expect(find.text('Доступные заявки · 3'), findsNothing);
    api.failure = null;
    await _tap(tester, 'Обновить');
    expect(api.queries.last, _dates);
    api.failure = 403;
    await tester.tap(find.byTooltip('Обновить закупки'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Недостаточно прав'), findsOneWidget);
    expect(find.textContaining('Блок управления лифтом'), findsNothing);
    expect(find.text('Доступные заявки · 3'), findsNothing);
  });

  testWidgets('После смены УК скрываются и старые заявки, и запоздалый ответ', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api, permission: 'purchase.create');
    await _open(tester);
    final waiting = api.pending = Completer<_Json>();
    await tester.tap(find.byTooltip('Обновить закупки'));
    await tester.pump();
    await _mount(tester, _Api());
    waiting.complete(_purchases({}));
    await tester.pumpAndSettle();
    expect(find.text('Смета и факт'), findsNothing);
    expect(find.text('УК Сосны'), findsOneWidget);
    expect(find.textContaining('Блок управления лифтом'), findsNothing);
  });

  testWidgets('Тёмная тема и крупный шрифт на узком экране', (tester) async {
    await _mount(tester, _Api(), width: 320, scale: 2);
    await _open(tester);
    await _tap(tester, 'Показать ещё · 1 из 3');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Общие фильтры действуют на полную сумму, поиск и статусы настроены отдельно',
    (tester) async {
      final api = _Api();
      final sync = _bind(api);
      sync.drafts[_FakeSync.key] = {'incident_id': 999, 'house_id': 888};
      await _mount(tester, api, width: 360);
      await _tap(tester, 'Поиск и фильтры');
      for (final (label, option) in [
        ('Состояние сверки', 'Проведено'),
        ('Касса или счёт', 'Банк участка'),
        ('Дом', 'пр. Мира, 10'),
        ('Вид деятельности', 'Управление домами'),
      ]) {
        await _tap(tester, label);
        await _tap(tester, option);
      }
      for (final item in const {
        'q': 'операция',
        'supplier': 'Механика',
        'incident_id': '418',
        'min_cents': '1,25',
        'max_cents': '18500.51',
      }.entries) {
        final field = find.byKey(ValueKey(item.key));
        await tester.ensureVisible(field);
        await tester.enterText(field, item.value);
      }
      await _tap(tester, 'Применить');
      await _open(tester);
      final expected = <String, dynamic>{
        ..._dates,
        'supplier': 'Механика',
        'incident_id': 418,
        'direction': 'uk',
        'account_id': 32,
        'house_id': 17,
        'min_cents': 125,
        'max_cents': 1850051,
      };
      expect(api.queries.single, expected);
      for (final label in [
        'Поставщик · Механика',
        'Инцидент · № 418',
        'Направление · Управление домами',
        'Счёт · Банк участка',
        'Дом · пр. Мира, 10',
        'Сумма от · ${formatMoney(125)}',
        'Сумма до · ${formatMoney(1850051)}',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.textContaining('вся закупка'), findsOneWidget);
      expect(find.textContaining('полную стоимость покупки'), findsOneWidget);
      final remove = find.byTooltip('Снять фильтр «Дом»');
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(api.queries.last, {...expected}..remove('house_id'));
      expect(sync.drafts[_FakeSync.key], isNull);
      expect(find.textContaining('вся закупка'), findsNothing);
      await _tap(tester, 'Сбросить фильтры');
      expect(api.queries.last, _dates);
      expect(find.byType(InputChip), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Синхронизация переносит все просмотренные страницы на новую версию без прокрутки',
    (tester) async {
      final api = _Api();
      final sync = _bind(api);
      await _mount(tester, api);
      await _open(tester);
      await _tap(tester, 'Показать ещё · 1 из 3');
      await _show(tester, 'Покупка не проведена.');
      final scroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final position = scroll.position.pixels;
      expect(position, greaterThan(0));
      api.snapshot = 891;
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.queries.skip(2), [
        _dates,
        {..._dates, 'offset': 1, 'snapshot': 891},
      ]);
      expect(find.text('№ 50 · Замок'), findsOneWidget);
      expect(scroll.position.pixels, closeTo(position, 1));
    },
  );

  testWidgets(
    'Сохранённая выборка без сети, новый снимок бережёт введённый текст и не раскрывает данные после отзыва прав',
    (tester) async {
      final api = _Api();
      final sync = _bind(api)..offline = true;
      sync.drafts[_FakeSync.key] = {
        'q': 'Сохранённый поиск',
        'status': 'approved',
        'offset': 99,
        'account_id': 204,
        'from_date': '2020-03-01',
      };
      await _mount(tester, api);
      await _open(tester);
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      expect(find.textContaining('Без сети'), findsOneWidget);
      final saved = {..._dates, 'q': 'Сохранённый поиск', 'status': 'approved'};
      expect(api.queries.single, saved);
      await _tap(tester, 'Фильтры закупок');
      final field = find.byKey(const ValueKey('purchase-search'));
      await tester.enterText(field, 'Новый поиск');
      api.snapshot = 800;
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.queries.last, saved);
      expect(find.text('Новый поиск'), findsOneWidget);
      expect(find.textContaining('Данные закупок обновились'), findsOneWidget);
      expect(sync.drafts[_FakeSync.key]!['q'], 'Сохранённый поиск');
      await _tap(tester, 'Применить');
      expect(sync.drafts[_FakeSync.key], {
        'q': 'Новый поиск',
        'status': 'approved',
      });
      await _tap(tester, 'Сбросить фильтры');
      expect(sync.drafts[_FakeSync.key], isNull);
      final count = api.queries.length;
      sync.revoke();
      await tester.pumpAndSettle();
      expect(api.queries.length, count);
      expect(find.textContaining('Блок управления лифтом'), findsNothing);
      expect(find.textContaining('Доступные заявки'), findsNothing);
    },
  );

  testWidgets(
    'Сигналы во время запроса и календаря объединяются и отрабатывают по одному разу',
    (tester) async {
      final api = _Api();
      final sync = _bind(api);
      await _mount(tester, api);
      await _open(tester);
      final loading = api.pending = Completer<_Json>();
      await tester.tap(find.byTooltip('Обновить закупки'));
      await tester.pump();
      sync.changed();
      sync.changed();
      await tester.pump();
      expect(api.queries, hasLength(2));
      api.pending = null;
      loading.complete(_purchases(_dates));
      await tester.pumpAndSettle();
      expect(api.queries, hasLength(3));
      await _tap(tester, '10.03.2026 – 15.03.2026');
      sync.changed();
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.queries, hasLength(3));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(api.queries, hasLength(4));
      expect(find.text('Смета и факт'), findsOneWidget);
    },
  );

  testWidgets('Ошибки восстановления, сохранения и сброса фильтров видны', (
    tester,
  ) async {
    final api = _Api();
    final sync = _bind(api)..failure = 'read';
    await _mount(tester, api);
    await _open(tester);
    expect(
      find.textContaining('Не удалось прочитать сохранённые фильтры'),
      findsOneWidget,
    );
    sync.failure = 'save';
    await _tap(tester, 'Фильтры закупок');
    await tester.enterText(
      find.byKey(const ValueKey('purchase-search')),
      'Механика',
    );
    await _tap(tester, 'Применить');
    expect(find.textContaining('Не удалось сохранить фильтры'), findsOneWidget);
    expect(api.queries.last, {..._dates, 'q': 'Механика'});
    sync.failure = 'delete';
    await _tap(tester, 'Сбросить фильтры');
    expect(
      find.textContaining('Не удалось удалить сохранённые фильтры'),
      findsOneWidget,
    );
    expect(api.queries.last, _dates);
  });
}
