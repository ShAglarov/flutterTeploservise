import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/purchases/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Json = Map<String, dynamic>;
const _day = '2026-07-14';
const _shortage = 'Недостаточно свободных средств. Обратитесь к бухгалтеру';
const _shortageAmount =
    'На выбранном счёте не хватает 2 500,00 ₽. Обратитесь к бухгалтеру';
const _handoff = 'Передать бухгалтеру';
const _rights = {
  'purchase.create': true,
  'purchase.buy': true,
  'incident.read': true,
};

_Json _line(String name, int price, {String kind = 'item'}) => {
  'kind': kind,
  'name': name,
  'model': '',
  'sku': '',
  'unit': 'шт',
  'quantity_milli': 1000,
  'price_cents': price,
  'amount_cents': price,
  'tax_included': true,
  'reason': kind == 'extra' ? 'Перевозка' : '',
};

class _Sync extends FinanceSync {
  @override
  bool offline = false;
  @override
  bool denied = false;
  @override
  int pending = 0;
  @override
  DateTime? get snapshotTime => offline ? DateTime(2026, 7, 14) : null;
  @override
  void openQueue(BuildContext context) {}
  @override
  void reconnect() => signal(connected: true);
  @override
  Future<void> deleteDraft(String key) async {}
  @override
  Future<_Json?> readDraft(String key) async => null;
  @override
  Future<void> saveDraft(String key, _Json value) async {}

  void signal({bool? connected}) {
    if (connected != null) offline = !connected;
    notifyListeners();
    changed();
  }
}

_Sync _live(_Api api) {
  final sync = _Sync();
  bindFinanceSync(api, sync);
  addTearDown(sync.dispose);
  return sync;
}

class _Api extends FinanceApi {
  _Api({String method = 'direct', bool hasAct = true}) : super(Dio()) {
    order = {
      'id': 52,
      'version': 5,
      'revision': 2,
      'title': 'Блок управления',
      'author_name': 'А. Заявитель',
      'incident_id': 418,
      'needed_on': _day,
      'today': _day,
      'local_time': '13:07',
      'supplier': 'Магазин',
      'object_name': 'Лифт № 2',
      'address': 'Садовая 10',
      'direction': 'uk',
      'house_id': 10,
      'decision': <String, dynamic>{
        'date': _day,
        'deadline': _day,
        'limit_cents': 2000000,
        'revision': 2,
        'actor_name': 'Директор',
        'method': method,
        'buyer_name': 'Покупатель',
        'account_name': 'Касса участка',
        'reserved': true,
      },
      'has_act': hasAct,
      'limit_cents': 2000000,
      'status': 'approved',
      'status_label': 'Поручено',
      'blocked': hasAct ? null : 'Загрузите и проверьте акт',
      'total_cents': 2000000,
      'actions': [if (hasAct) 'buy', 'revise'],
      'items': [
        _line('Блок', 1900000),
        _line('Доставка', 100000, kind: 'extra'),
      ],
      'history': [
        _Json.from({
          'action': 'Возвращено',
          'reason': 'Нужна вторая цена',
          'actor_name': 'Директор',
          'created_at': _day,
        }),
      ],
    };
  }

  late _Json order;
  final List<_Json> others = [];
  bool loseAnswer = false;
  bool deferred = false;
  bool managerOnly = false;
  bool legacy = false;
  bool conflict = false;
  Completer<_Json>? heldOrder;
  bool reserve = true;
  int templateVersion = 3;
  bool financeRead = false;
  String? buyError;
  int buyErrorStatus = 409;
  Map<String, bool> get rights => {
    ..._rights,
    if (financeRead) 'finance.read': true,
  };
  String? purpose;
  String? accountPurpose;
  int? expenseAmount;
  final reads = <String>[];
  final writes = <(String, _Json)>[];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    reads.add(path);
    switch (path) {
      case '/context':
        return <String, dynamic>{
          'permissions': managerOnly
              ? ['finance.manage']
              : rights.keys.toList(),
          'today': _day,
        };
      case '/purchases/settings':
        return <String, dynamic>{'director_id': 42, 'reserve': reserve};
      case '/purchases/documents/template':
        return <String, dynamic>{
          'version': templateVersion,
          'title': 'Акт на закупку',
          'basis': '',
          'extra_signer': '',
          'applied_at': '2026-03-19T13:03:00Z',
          'actor_name': 'Главный бухгалтер',
        };
      case '/purchases/catalog':
        return [
          <String, dynamic>{'name': 'Трос', 'unit': 'м'},
        ];
      case '/purchases/staff':
        return [
          <String, dynamic>{
            'id': 42,
            'name': 'Мастер',
            'can_buy': true,
            'can_approve': true,
            'position': 'Ремонтник',
          },
        ];
      case '/purchases/cash-purposes':
        if (legacy) {
          final request = RequestOptions(path: path);
          throw DioException(
            requestOptions: request,
            response: Response(requestOptions: request, statusCode: 404),
          );
        }
        return [
          if (purpose != null) <String, dynamic>{'id': 11, 'purpose': purpose},
        ];
      case '/accounts':
        return [
          <String, dynamic>{
            'id': 11,
            'name': 'Касса участка',
            'kind': 'cash',
            if (accountPurpose != null) 'details': {'purpose': accountPurpose},
            'active': true,
          },
        ];
      case '/purchases':
        return [order, ...others];
      case '/purchases/52':
        final held = heldOrder;
        if (held != null) {
          heldOrder = null;
          return held.future;
        }
        return order;
      case '/purchases/52/controllers':
        return [
          <String, dynamic>{
            'id': 87,
            'name': 'Елена Сергеева',
            'position': 'Бухгалтер',
          },
        ];
      case '/purchases/incident/418':
        return <String, dynamic>{
          'id': 418,
          'title': 'Неисправность лифта',
          'both': false,
          'closed': false,
          'houses': [
            <String, dynamic>{'id': 10, 'name': 'Садовая 10'},
          ],
          'objects': [],
        };
      case '/purchases/52/expenses':
        expenseAmount = query!['amount_cents'];
        return [
          <String, dynamic>{
            'id': 789,
            'amount_cents': expenseAmount,
            if (order['actions'].contains('settle')) 'reference': 'BANK-1234',
            'occurred_on': _day,
            'description': 'Счёт поставщика',
          },
        ];
    }
    throw StateError(path);
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    final body = data as _Json;
    writes.add((path, body));
    if (deferred) return <String, dynamic>{'queued': true};
    if (path == '/purchases/52/buy' && buyError != null) {
      final request = RequestOptions(path: path, method: 'POST');
      throw DioException(
        requestOptions: request,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: request,
          statusCode: buyErrorStatus,
          data: <String, dynamic>{'detail': buyError},
        ),
      );
    }
    if (conflict) {
      final request = RequestOptions(path: path, method: 'POST');
      throw DioException(
        requestOptions: request,
        response: Response(requestOptions: request, statusCode: 409),
      );
    }
    if (path == '/purchases/52/control') {
      order = {
        ...order,
        'version': 6,
        'control_id': body['control_id'],
        'control_name': 'Елена Сергеева',
        'exception': true,
        'actions': <String>[],
        'history': [
          <String, dynamic>{
            'action': 'Передано на отдельный контроль',
            'actor_name': 'Мастер',
            'reason': body['reason'],
            'control_name': 'Елена Сергеева',
            'created_at': _day,
          },
        ],
      };
    }
    if (path == '/purchases/52/buy') {
      order = {
        ...order,
        'version': 6,
        'status': 'purchased',
        'status_label': 'Куплено',
        'actual_cents': 1850000,
        'actual': body,
        'entry_id': body['entry_id'] ?? 815,
        'actions': ['report', 'read_entry'],
      };
      if (loseAnswer) {
        throw DioException(
          requestOptions: RequestOptions(path: path, method: 'POST'),
        );
      }
    }
    return order;
  }

  @override
  Future<dynamic> put(String path, [Object? data]) async {
    writes.add((path, data as _Json));
    return order;
  }
}

Future<void> _build(
  WidgetTester tester,
  _Api api, {
  PurchasesScreen screen = const PurchasesScreen(purchaseId: 52),
  double scale = 1,
  bool settle = true,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(permissions: api.rights, isLoaded: true),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        home: MediaQuery(
          data: MediaQueryData.fromView(
            tester.view,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: screen,
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _edit(WidgetTester tester, Finder field, String value) async {
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> _buy(WidgetTester tester) async {
  await _tap(tester, find.byType(SwitchListTile));
  await _edit(tester, find.byType(TextFormField).first, '17500,00');
  await _edit(tester, find.byType(TextFormField).last, 'Чек 17');
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Future<_Api> _failedBuy(
  WidgetTester tester, {
  String detail = _shortage,
  int status = 409,
  bool canControl = true,
  bool financeRead = false,
  bool assigned = false,
}) async {
  final api = _Api()
    ..financeRead = financeRead
    ..buyError = detail
    ..buyErrorStatus = status;
  api.order.addAll({
    'actions': ['buy', if (canControl && !assigned) 'control'],
    if (assigned) 'control_id': 87,
  });
  await _build(tester, api);
  await _buy(tester);
  await _tap(tester, find.text('Подтвердить расход ${formatMoney(1850000)}'));
  expect(api.writes.single.$1, '/purchases/52/buy');
  return api;
}

Future<void> _approve(WidgetTester tester, _Api api, {String? method}) async {
  api.order.addAll({
    'status': 'submitted',
    'actions': ['approve'],
    'decision': <String, dynamic>{},
  });
  await _build(tester, api);
  await _tap(tester, find.text('Согласовать и поручить'));
  await _tap(tester, find.text('Исполнитель'));
  await _tap(tester, find.text('Мастер № 42 · Ремонтник').last);
  if (method != null) {
    await _tap(tester, find.text('Прямая оплата из кассы'));
    await _tap(tester, find.text(method).last);
  }
  await _tap(tester, find.text('Источник оплаты'));
  await _tap(tester, find.text('Касса участка № 11').last);
}

void main() {
  testWidgets('Live · фильтры, поиск, новые заявления и отсутствие циклов', (
    tester,
  ) async {
    final api = _Api();
    final sync = _live(api)
      ..offline = true
      ..pending = 2;
    await _build(tester, api, screen: const PurchasesScreen());
    expect(find.textContaining('Без сети'), findsOneWidget);
    expect(find.text('На проверке · 2'), findsOneWidget);
    await _tap(tester, find.text('На согласовании'));
    await _edit(tester, find.byType(TextField), 'кабель');
    expect(find.textContaining('Блок управления'), findsNothing);
    api.others.addAll([
      {...api.order, 'id': 53, 'title': 'Кабель', 'status': 'submitted'},
      {...api.order, 'id': 54, 'title': 'Кабель другой', 'status': 'approved'},
      {...api.order, 'id': 55, 'title': 'Датчик', 'status': 'submitted'},
    ]);
    sync.signal(connected: true);
    await tester.pumpAndSettle();
    expect(find.text('№ 53 · Кабель'), findsOneWidget);
    expect(find.textContaining('Кабель другой'), findsNothing);
    expect(find.textContaining('Датчик'), findsNothing);
    expect(find.text('кабель'), findsOneWidget);
    expect(find.textContaining('Без сети'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    expect(api.reads, ['/context', '/purchases', '/purchases']);
    expect(api.writes, isEmpty);
  });

  testWidgets(
    'Live · карточка догоняет сигнал во время загрузки и закрывается при потере доступа',
    (tester) async {
      final api = _Api();
      final sync = _live(api);
      final held = Completer<_Json>();
      api.heldOrder = held;
      await _build(tester, api, settle: false);
      sync.changed();
      await tester.pump();
      final initial = api.order;
      api.order = {...initial, 'version': 6, 'title': 'Новая редакция'};
      held.complete(initial);
      await tester.pumpAndSettle();
      expect(find.text('Новая редакция'), findsOneWidget);
      expect(api.reads.where((e) => e == '/purchases/52'), hasLength(2));
      sync
        ..denied = true
        ..changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Доступ изменился'), findsOneWidget);
      expect(find.text('Новая редакция', skipOffstage: false), findsNothing);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets(
    'Live · отложенный ответ не подтверждает оплату и не повторяет запись',
    (tester) async {
      final api = _Api()..deferred = true;
      final sync = _live(api);
      await _build(tester, api);
      await _buy(tester);
      await _tap(
        tester,
        find.text('Подтвердить расход ${formatMoney(1850000)}'),
      );
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('Чек 17'), findsOneWidget);
      expect(find.text('Проверить состояние закупки'), findsOneWidget);
      expect(api.writes, hasLength(1));
    },
  );

  testWidgets(
    'Live · смена статуса за формой сохраняет чек, один GET на сигнал',
    (tester) async {
      final api = _Api();
      final sync = _live(api);
      await _build(tester, api);
      await _buy(tester);
      api.reads.clear();
      sync.signal(connected: false);
      await tester.pumpAndSettle();
      expect(find.text('Чек 17'), findsOneWidget);
      expect(find.textContaining('Закупка изменилась'), findsNothing);
      final buy = find.widgetWithText(
        FilledButton,
        'Подтвердить расход ${formatMoney(1850000)}',
      );
      expect(tester.widget<FilledButton>(buy).onPressed, isNull);
      sync.signal(connected: true);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(buy).onPressed, isNotNull);
      expect(find.textContaining('Закупка изменилась'), findsNothing);
      api.order = {
        ...api.order,
        'version': 6,
        'status': 'revoked',
        'status_label': 'Поручение отозвано',
        'actions': <String>[],
      };
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Закупка изменилась'), findsOneWidget);
      expect(find.text('17500,00'), findsOneWidget);
      expect(find.text('Чек 17'), findsOneWidget);
      expect(tester.widget<FilledButton>(buy).onPressed, isNull);
      expect(api.reads, List.filled(3, '/purchases/52'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.textContaining('Поручение отозвано'), findsOneWidget);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets('Live · просмотр новой версии заявления не сбрасывает причину', (
    tester,
  ) async {
    final api = _Api();
    api.order = {
      ...api.order,
      'status': 'draft',
      'preview': 'Предпросмотр',
      'preview_hash': 'v1',
      'actions': ['edit', 'submit'],
      'similar': [
        <String, dynamic>{'id': null, 'title': 'Блок'},
      ],
    };
    final sync = _live(api);
    await _build(tester, api);
    await _tap(tester, find.text('Отправить на согласование'));
    await _edit(
      tester,
      _field('Зачем нужна ещё одна закупка'),
      'Для второго подъезда',
    );
    api.order = {
      ...api.order,
      'preview_hash': 'v2',
      'preview': 'Уточнённые реквизиты',
    };
    sync.changed();
    await tester.pumpAndSettle();
    expect(find.textContaining('Закупка изменилась'), findsOneWidget);
    expect(find.text('Для второго подъезда'), findsOneWidget);
    expect(api.writes, isEmpty);
  });

  testWidgets(
    'Нехватка средств · возврат к чеку и передача без повторной покупки',
    (tester) async {
      final api = await _failedBuy(tester);
      expect(find.textContaining(_shortage), findsOneWidget);
      await _tap(tester, find.text(_handoff));
      expect(api.reads, [
        '/context',
        '/purchases/52',
        '/context',
        '/purchases/52',
        '/context',
        '/purchases/52',
        '/purchases/52/controllers',
      ]);
      expect(api.writes, hasLength(1));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('17500,00'), findsOneWidget);
      expect(find.text('Чек 17'), findsOneWidget);
      await _tap(tester, find.text(_handoff));
      expect(api.reads.where((path) => path == '/purchases/52'), hasLength(4));
      await _tap(tester, find.text('Ответственный за контроль'));
      await _tap(tester, find.text('Елена Сергеева · Бухгалтер · № 87').last);
      await _edit(
        tester,
        _field('Причина и пояснения'),
        'Проверить доступные средства',
      );
      expect(api.writes, hasLength(1));
      await _tap(
        tester,
        find.widgetWithText(FilledButton, 'Передать на отдельный контроль'),
      );
      expect(api.writes.map((call) => call.$1), [
        '/purchases/52/buy',
        '/purchases/52/control',
      ]);
      expect(api.writes.last.$2, {
        'version': 5,
        'control_id': 87,
        'reason': 'Проверить доступные средства',
      });
      expect(
        find.text('Отдельный контроль · Елена Сергеева · № 87'),
        findsOneWidget,
      );
      expect(find.text(_handoff), findsNothing);
    },
  );

  testWidgets(
    'Нехватка средств · сумма скрыта без finance.read даже при подробном ответе',
    (tester) async {
      final api = await _failedBuy(tester, detail: _shortageAmount);
      expect(find.textContaining(_shortage), findsOneWidget);
      expect(find.textContaining(RegExp(r'2\s?500,00')), findsNothing);
      await _tap(tester, find.text(_handoff));
      expect(find.textContaining(RegExp(r'2\s?500,00')), findsNothing);
      expect(api.writes, hasLength(1));
    },
  );

  testWidgets('Нехватка средств · с finance.read видна точная сумма', (
    tester,
  ) async {
    await _failedBuy(tester, detail: _shortageAmount, financeRead: true);
    expect(find.textContaining(RegExp(r'2\s?500,00')), findsOneWidget);
    expect(find.text(_handoff), findsOneWidget);
  });

  testWidgets('Нехватка средств · уже назначен отдельный контроль', (
    tester,
  ) async {
    await _failedBuy(tester, assigned: true);
    expect(find.text(_handoff), findsNothing);
    expect(
      find.textContaining('Закупка уже передана на отдельный контроль.'),
      findsOneWidget,
    );
  });

  testWidgets('Нехватка средств · другого бухгалтера назначили после отказа', (
    tester,
  ) async {
    final api = await _failedBuy(tester);
    api.order = {
      ...api.order,
      'control_id': 87,
      'version': 6,
      'actions': ['buy'],
    };
    await _tap(tester, find.text(_handoff));
    expect(
      find.text('Закупка уже передана на отдельный контроль.'),
      findsOneWidget,
    );
    expect(find.text(_handoff), findsNothing);
    expect(api.reads, isNot(contains('/purchases/52/controllers')));
    expect(api.writes, hasLength(1));
  });

  testWidgets('Нехватка средств · доступ к остатку отозван перед отправкой', (
    tester,
  ) async {
    final api = _Api()
      ..financeRead = true
      ..buyError = _shortageAmount;
    api.order['actions'] = ['buy', 'control'];
    await _build(tester, api);
    await _buy(tester);
    api.financeRead = false;
    await _tap(tester, find.text('Подтвердить расход ${formatMoney(1850000)}'));
    expect(find.text(_shortage), findsOneWidget);
    expect(find.textContaining('2 500,00'), findsNothing);
    expect(find.text(_handoff), findsOneWidget);
    expect(api.writes, hasLength(1));
  });

  for (final (caseName, detail, canControl) in [
    ('нет действия control', _shortage, false),
    ('другой конфликт 409', 'Поручение истекло. Обратитесь к бухгалтеру', true),
  ]) {
    testWidgets('Нехватка средств · $caseName, доступна только проверка', (
      tester,
    ) async {
      final api = await _failedBuy(
        tester,
        detail: detail,
        canControl: canControl,
      );
      expect(find.text(_handoff), findsNothing);
      await _tap(tester, find.text('Проверить состояние закупки'));
      expect(api.reads.last, '/purchases/52');
      expect(api.writes, hasLength(1));
    });
  }

  testWidgets('Нехватка средств · отказ в доступе не даёт перейти к передаче', (
    tester,
  ) async {
    await _failedBuy(tester, status: 403);
    expect(find.text(_handoff), findsNothing);
  });

  for (final changedVersion in [true, false]) {
    testWidgets(
      'Нехватка средств · проверка перед передачей, ${changedVersion ? 'изменилась версия' : 'сняты права'}',
      (tester) async {
        final api = await _failedBuy(tester);
        api.order = {
          ...api.order,
          if (changedVersion) 'version': 6 else 'actions': ['buy'],
        };
        await _tap(tester, find.text(_handoff));
        expect(api.reads.last, '/purchases/52');
        expect(api.reads, isNot(contains('/purchases/52/controllers')));
        expect(find.text('Ответственный за контроль'), findsNothing);
        expect(api.writes, hasLength(1));
      },
    );
  }

  testWidgets(
    'Нехватка средств · смена сеанса закрывает и покупку, и выбор бухгалтера',
    (tester) async {
      final api = await _failedBuy(tester);
      await _tap(tester, find.text(_handoff));
      expect(find.text('Ответственный за контроль'), findsOneWidget);
      final other = _Api();
      await _build(tester, other);
      expect(find.textContaining('Сеанс или доступ изменился'), findsOneWidget);
      expect(
        find.text('Ответственный за контроль', skipOffstage: false),
        findsNothing,
      );
      expect(find.text('Чек 17', skipOffstage: false), findsNothing);
      expect(api.writes, hasLength(1));
      expect(other.reads, isEmpty);
      expect(other.writes, isEmpty);
    },
  );

  testWidgets('На моём контроле только назначенные мне поручения', (
    tester,
  ) async {
    final api = _Api();
    api.order.addAll({
      'control_id': 7,
      'control_name': 'Ольга',
      'on_my_control': true,
    });
    api.others.add({
      ...api.order,
      'id': 53,
      'title': 'Кабель',
      'control_id': 9,
      'control_name': 'Пётр',
      'on_my_control': false,
    });
    await _build(tester, api, screen: const PurchasesScreen());
    expect(find.text('На контроле · Пётр · № 9'), findsOneWidget);
    await _tap(tester, find.text('На моём контроле'));
    expect(find.text('На контроле · Ольга · № 7'), findsOneWidget);
    expect(find.text('На контроле · Пётр · № 9'), findsNothing);
    expect(api.writes, isEmpty);
  });

  testWidgets(
    'Передача закупки требует явного выбора ответственного и причины',
    (tester) async {
      final api = _Api();
      api.order['actions'] = ['control'];
      await _build(tester, api);
      const label = 'Передать на отдельный контроль';
      await _tap(tester, find.text(label));
      final submit = find.widgetWithText(FilledButton, label);
      expect(api.reads.last, '/purchases/52/controllers');
      await _tap(tester, submit);
      expect(find.text('Укажите конкретную причину.'), findsOneWidget);
      await _edit(tester, _field('Причина и пояснения'), 'Ожидаем акт');
      await _tap(tester, submit);
      expect(find.text('Выберите ответственного за контроль.'), findsOneWidget);
      expect(api.writes, isEmpty);
      await _tap(tester, find.text('Ответственный за контроль'));
      await _tap(tester, find.text('Елена Сергеева · Бухгалтер · № 87').last);
      await _tap(tester, submit);
      expect(api.writes.single.$1, '/purchases/52/control');
      expect(api.writes.single.$2, {
        'version': 5,
        'control_id': 87,
        'reason': 'Ожидаем акт',
      });
      expect(
        find.text('Отдельный контроль · Елена Сергеева · № 87'),
        findsOneWidget,
      );
      expect(
        find.text('Ответственный за контроль · Елена Сергеева'),
        findsOneWidget,
      );
    },
  );

  Future<void> settings(WidgetTester tester, _Api api) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          financeApiProvider.overrideWithValue(api),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              permissions: {'finance.manage': true},
              isLoaded: true,
            ),
          ),
        ],
        child: const MaterialApp(home: PurchaseSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Live · новые настройки и форма акта не затирают текущую правку',
    (tester) async {
      final api = _Api()..managerOnly = true;
      final sync = _live(api);
      await settings(tester, api);
      await _tap(tester, find.text('Директор и замещение'));
      await _tap(tester, find.text('Резервировать деньги при согласовании'));
      sync.changed();
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse,
      );
      expect(find.textContaining('Правила закупок изменились'), findsNothing);
      api.reserve = false;
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Правила закупок изменились'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Сохранить'),
            )
            .onPressed,
        isNull,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Форма внутреннего акта'));
      await _edit(tester, find.byType(TextFormField).first, 'Моё поручение');
      api.templateVersion++;
      sync.changed();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Появилась новая редакция формы'),
        findsOneWidget,
      );
      expect(find.text('Моё поручение № 418-1'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Сохранить форму'),
            )
            .onPressed,
        isNull,
      );
      expect(api.reads, isNot(contains('/purchases')));
      expect(api.writes, isEmpty);
    },
  );

  testWidgets('Настройка по одному finance.manage не читает ни одной заявки', (
    tester,
  ) async {
    final api = _Api()..managerOnly = true;
    await settings(tester, api);
    expect(api.reads, ['/context']);
    await _tap(tester, find.text('Директор и замещение'));
    expect(find.text('Заместитель'), findsOneWidget);
    await _tap(tester, find.text('Резервировать деньги при согласовании'));
    await _tap(tester, find.text('Сохранить'));
    expect(api.writes.single.$1, '/purchases/settings');
    expect(api.writes.single.$2['reserve'], isFalse);
    await _tap(tester, find.text('Форма внутреннего акта'));
    expect(find.textContaining('Редакция № 3'), findsOneWidget);
    await _tap(tester, find.text('Акт на приобретение материалов'));
    expect(find.text('Акт на приобретение материалов № 418-1'), findsOneWidget);
    await _edit(tester, find.byType(TextFormField).first, ' ');
    await _tap(tester, find.text('Сохранить форму'));
    expect(find.text('Укажите название для печати.'), findsOneWidget);
    expect(api.writes, hasLength(1));
    await _edit(tester, find.byType(TextFormField).first, 'Задание на закупку');
    await _edit(tester, find.byType(TextFormField).at(1), 'Приложение 7');
    await _edit(tester, find.byType(TextFormField).last, 'Главный инженер');
    expect(find.text('Задание на закупку № 418-1'), findsOneWidget);
    expect(find.text('Главный инженер __________'), findsOneWidget);
    await _tap(tester, find.text('Сохранить форму'));
    expect(api.writes.last.$1, '/purchases/documents/template');
    expect(api.writes.last.$2, {
      'version': 3,
      'title': 'Задание на закупку',
      'basis': 'Приложение 7',
      'extra_signer': 'Главный инженер',
    });
    await _tap(tester, find.text('Каталог товаров'));
    expect(find.text('Трос'), findsOneWidget);
    expect(find.byTooltip('Новый товар'), findsOneWidget);
    expect(api.reads, [
      '/context',
      '/purchases/settings',
      '/purchases/staff',
      '/purchases/documents/template',
      '/purchases/catalog',
    ]);
    expect(find.text('Добавить закупку'), findsNothing);
  });

  testWidgets(
    'Без проверенного акта переключатель заблокирован, есть пояснение',
    (tester) async {
      final api = _Api(hasAct: false);
      await _build(tester, api);
      expect(find.text('Загрузите и проверьте акт'), findsOneWidget);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
        isNull,
      );
      expect(api.writes, isEmpty);
    },
  );

  testWidgets('Цена выше лимита ведёт на согласование и не списывает деньги', (
    tester,
  ) async {
    final api = _Api();
    await _build(tester, api);
    await _tap(tester, find.byType(SwitchListTile));
    await _edit(tester, find.byType(TextFormField).first, '19500');
    expect(
      find.textContaining('Превышение ${formatMoney(50000)}'),
      findsOneWidget,
    );
    await _edit(tester, find.byType(TextFormField).last, 'Повысилась цена');
    await _tap(tester, find.text('Запросить новое согласование'));
    expect(api.writes.single.$1, '/purchases/52/revise');
    expect(api.writes.single.$2, {'version': 5, 'reason': 'Повысилась цена'});
  });

  testWidgets(
    'Потерянный ответ проверяется чтением, расход не отправляется повторно',
    (tester) async {
      final api = _Api()..loseAnswer = true;
      await _build(tester, api);
      await _buy(tester);
      await _tap(
        tester,
        find.text('Подтвердить расход ${formatMoney(1850000)}'),
      );
      expect(api.writes.single.$1, '/purchases/52/buy');
      expect(api.writes.single.$2, {
        'version': 5,
        'time': '13:07',
        'occurred_on': _day,
        'prices': [1750000, 100000],
        'reference': 'Чек 17',
        'supplier': 'Магазин',
      });
      await _tap(tester, find.text('Проверить состояние закупки'));
      expect(api.writes, hasLength(1));
      expect(api.reads.last, '/purchases/52');
      expect(find.text('Открыть расход № 815'), findsOneWidget);
      final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
      expect(tile.value, isTrue);
      expect(tile.onChanged, isNull);
      expect(find.text('Экономия ${formatMoney(150000)}'), findsOneWidget);
    },
  );

  testWidgets(
    'Готовый платёж указывается по идентификатору и подтверждается один раз',
    (tester) async {
      final api = _Api(method: 'link');
      await _build(tester, api);
      await _buy(tester);
      await _tap(tester, find.text('Связать с оплатой'));
      await _tap(tester, find.textContaining('Счёт поставщика'));
      await _tap(
        tester,
        find.text('Связать с оплатой ${formatMoney(1850000)}'),
      );
      expect(api.writes.single.$2['entry_id'], 789);
      expect(find.text('Открыть расход № 789'), findsOneWidget);
    },
  );

  testWidgets(
    'Смена организации убирает открытое подтверждение вместе с ценами',
    (tester) async {
      final api = _Api();
      await _build(tester, api);
      await _buy(tester);
      final another = _Api();
      await _build(tester, another);
      expect(find.textContaining('Сеанс или доступ изменился'), findsOneWidget);
      expect(find.text('Магазин'), findsNothing);
      expect(api.writes, isEmpty);
      expect(another.reads, isEmpty);
    },
  );

  testWidgets('Исправление сметы сохраняет обе строки без серверных итогов', (
    tester,
  ) async {
    final api = _Api();
    api.order.addAll({
      'status': 'returned',
      'actions': ['edit'],
      'reason': 'Ремонт',
      'preview': 'Предпросмотр',
    });
    await _build(tester, api);
    await _tap(tester, find.text('Исправить смету и обоснование'));
    await _tap(tester, find.text('Составить заявление'));
    final (path, body) = api.writes.single;
    expect(path, '/purchases/52');
    expect(body['version'], 5);
    expect(body['items'], hasLength(2));
    expect(body['items'].first, isNot(contains('amount_cents')));
    expect(body['incident_id'], 418);
    expect(body['house_id'], 10);
  });

  testWidgets('Очередь и деталь работают рядом на широком экране', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2400, 1800);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final api = _Api();
    await _build(
      tester,
      api,
      screen: const PurchasesScreen(incidentId: 418),
      scale: 1.4,
    );
    await _tap(tester, find.textContaining('Блок управления'));
    expect(find.text('Закупка № 52'), findsOneWidget);
    expect(find.text('Закупки · № 418'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Смета из инцидента · количество, цена и округление до копеек', (
    tester,
  ) async {
    final api = _Api();
    await _build(
      tester,
      api,
      screen: const PurchasesScreen(incidentId: 418, create: true),
    );
    await _edit(tester, find.byType(TextFormField).first, 'Лифт № 2');
    await _tap(tester, find.text('Добавить позицию'));
    await _edit(tester, find.byType(TextFormField).first, 'Кабель');
    await _edit(tester, find.byType(TextFormField).at(5), '2,5');
    await _edit(tester, find.byType(TextFormField).last, '10,01');
    await _tap(tester, find.text('Сохранить позицию'));
    expect(
      find.text('Проверьте количество для выбранной единицы.'),
      findsOneWidget,
    );
    await _edit(tester, find.byType(TextFormField).at(4), 'м');
    await _tap(tester, find.text('Сохранить позицию'));
    expect(find.text('Итого ${formatMoney(2503)}'), findsOneWidget);
    await _edit(tester, find.byType(TextFormField).at(1), 'Ремонт');
    await _tap(tester, find.text('Составить заявление'));
    final (path, data) = api.writes.single;
    expect(path, '/purchases');
    expect(data['request_id'], isNotEmpty);
    expect(data['incident_id'], 418);
    expect(data['items'].single['quantity_milli'], 2500);
    expect(data['items'].single['price_cents'], 1001);
  });

  testWidgets(
    'При отправке проверяется предпросмотр, повторы требуют пояснения',
    (tester) async {
      final api = _Api();
      api.order.addAll({
        'actions': ['edit', 'submit'],
        'status': 'draft',
        'preview': 'Текст заявления',
        'preview_hash':
            'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        'similar': [
          <String, dynamic>{'id': null, 'title': 'Похожая заявка'},
        ],
      });
      await _build(tester, api);
      await _tap(tester, find.text('Отправить на согласование'));
      final submit = find.widgetWithText(
        FilledButton,
        'Отправить на согласование',
      );
      await _tap(tester, submit);
      expect(api.writes, isEmpty);
      await _edit(tester, find.byType(TextFormField), 'Второй подъезд');
      await _tap(tester, submit);
      expect(api.writes.single.$2, {
        'version': 5,
        'duplicate_reason': 'Второй подъезд',
        'preview_hash':
            'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      });
    },
  );

  testWidgets(
    'Директор и заместитель · видны актуальный адресат и прежнее решение',
    (tester) async {
      final api = _Api();
      api.order.addAll({
        'status': 'submitted',
        'actions': ['approve', 'return'],
        'recipient_name': 'Заместитель',
        'director_id': 9,
        'statement': <String, dynamic>{'recipient_name': 'Директор'},
        'history': [
          <String, dynamic>{
            'action': 'Согласовано',
            'actor_name': 'Директор',
            'decision': api.order['decision'],
            'revision': 1,
          },
        ],
        'decision': <String, dynamic>{},
      });
      await _build(tester, api);
      expect(find.text('Согласующий · Заместитель · № 9'), findsOneWidget);
      expect(find.text('Адресат при отправке · Директор'), findsOneWidget);
      await _tap(tester, find.text('Решение · редакция № 1'));
      expect(find.text('Исполнитель · Покупатель'), findsOneWidget);
      await _tap(tester, find.text('Согласовать и поручить'));
      await _tap(tester, find.text('Исполнитель'));
      await _tap(tester, find.text('Мастер № 42 · Ремонтник').last);
      await _tap(tester, find.text('Источник оплаты'));
      await _tap(tester, find.text('Касса участка № 11').last);
      final submit = find.widgetWithText(
        FilledButton,
        'Согласовать и поручить',
      );
      await _tap(tester, submit);
      expect(api.writes, isEmpty);
      await _edit(tester, _field('Происхождение наличных'), 'Средства УК');
      await _edit(tester, _field('Разрешённая цель'), 'Ремонт');
      await _tap(tester, submit);
      expect(api.writes, isEmpty);
      await _tap(tester, find.byType(CheckboxListTile));
      await _tap(tester, submit);
      expect(api.writes.single.$2, {
        'version': 5,
        'buyer_id': 42,
        'account_id': 11,
        'deadline': _day,
        'limit_cents': 2000000,
        'conditions': '',
        'method': 'direct',
        'cash': {
          'origin': 'Средства УК',
          'purpose': 'Ремонт',
          'confirmed': true,
          'contract': '',
          'supplier': '',
          'limit_cents': null,
          'prior_cents': 0,
        },
      });
    },
  );

  testWidgets('Сумму больше подотчёта подтвердить нельзя', (tester) async {
    final api = _Api(method: 'advance');
    api.order['advance_cents'] = 1850000;
    await _build(tester, api);
    await _tap(tester, find.byType(SwitchListTile));
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await _edit(tester, find.byType(TextFormField).first, '17500');
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    expect(api.writes, isEmpty);
  });

  testWidgets(
    'У пользователя без доступа к файлам нет кнопок просмотра и печати',
    (tester) async {
      final api = _Api(hasAct: false);
      api.order.addAll({
        'documents': [],
        'upload_kinds': ['act'],
      });
      await _build(tester, api);
      expect(
        find.textContaining('право доступа к закрытым документам'),
        findsOneWidget,
      );
      expect(find.text('Закрытые документы'), findsNothing);
      expect(find.byType(SwitchListTile), findsOneWidget);
      expect(api.reads, ['/context', '/purchases/52']);
    },
  );

  testWidgets('Частичный возврат сначала заказывается с причиной', (
    tester,
  ) async {
    final api = _Api();
    api.order.addAll({
      'actual_cents': 1850000,
      'status': 'purchased',
      'actions': ['refund_request'],
    });
    await _build(tester, api);
    await _tap(tester, find.text('Оформить ожидаемый возврат'));
    await _edit(tester, find.byType(TextFormField).first, '2000');
    await _edit(
      tester,
      find.byType(TextFormField).last,
      'Поставщик принял товар',
    );
    await _tap(
      tester,
      find.widgetWithText(FilledButton, 'Оформить ожидаемый возврат'),
    );
    expect(api.writes.single.$1, '/purchases/52/refund_request');
    expect(api.writes.single.$2, {
      'version': 5,
      'amount_cents': 200000,
      'reason': 'Поставщик принял товар',
    });
  });

  testWidgets('Длинные названия на узком экране при крупном шрифте', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(680, 1440);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final api = _Api();
    api.order['title'] =
        'Очень длинное название оборудования и материалов ' * 3;
    api.order['author_name'] = 'Иванов-Сидоров Вячеслав Константинович';
    await _build(tester, api, scale: 1.65);
    await _tap(tester, find.byType(SwitchListTile));
    await _edit(tester, find.byType(TextFormField).first, '17500');
    expect(
      find.text('Подтвердить расход ${formatMoney(1850000)}'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Договор при выдаче под отчёт · поставщик, лимит УК и прошлые оплаты',
    (tester) async {
      final api = _Api()..purpose = 'Ремонт лифтов';
      await _approve(tester, api, method: 'Под отчёт');
      expect(
        find.text('Разрешённая цель кассы · Ремонт лифтов'),
        findsOneWidget,
      );
      expect(_field('Разрешённая цель'), findsNothing);
      await _edit(tester, _field('Происхождение наличных'), 'Выручка');
      await _edit(tester, _field('Договор, если есть'), 'П-15');
      expect(find.text('Магазин'), findsOneWidget);
      await _edit(tester, _field('Лимит по договору'), '50000,05');
      await _edit(tester, _field('Оплачено вне приложения'), '1500,02');
      await _tap(tester, find.byType(CheckboxListTile));
      await _tap(
        tester,
        find.widgetWithText(FilledButton, 'Согласовать и поручить'),
      );
      final data = api.writes.single.$2;
      expect(data['method'], 'advance');
      expect(data['cash'], {
        'origin': 'Выручка',
        'purpose': 'Ремонт лифтов',
        'confirmed': true,
        'contract': 'П-15',
        'supplier': 'Магазин',
        'limit_cents': 5000005,
        'prior_cents': 150002,
      });
    },
  );

  testWidgets(
    'При старом API цель берётся из кассы, лимит по договору необязателен',
    (tester) async {
      final api = _Api()
        ..legacy = true
        ..accountPurpose = 'Обслуживание лифта';
      await _approve(tester, api, method: 'Отсрочка поставщика');
      await _edit(tester, _field('Происхождение наличных'), 'Снятие со счёта');
      await _edit(tester, _field('Договор, если есть'), 'Д-25');
      await _tap(tester, find.byType(CheckboxListTile));
      await _tap(
        tester,
        find.widgetWithText(FilledButton, 'Согласовать и поручить'),
      );
      expect(api.writes.single.$2['cash']['purpose'], 'Обслуживание лифта');
      expect(api.writes.single.$2['cash']['limit_cents'], isNull);
    },
  );

  testWidgets('Согласованный по договору поставщик закреплён при покупке', (
    tester,
  ) async {
    final api = _Api();
    api.order['decision']['cash'] = <String, dynamic>{
      'origin': 'Средства УК',
      'purpose': 'Обслуживание',
      'confirmed': true,
      'contract': 'Д-7',
      'supplier': 'ЛифтСнаб',
      'limit_cents': 3000000,
      'prior_cents': 22000,
    };
    await _build(tester, api);
    expect(find.text('Договор · Д-7 · ЛифтСнаб'), findsOneWidget);
    await _buy(tester);
    expect(find.text('Поставщик по договору · ЛифтСнаб'), findsOneWidget);
    expect(
      find.text('Оплачено вне приложения · ${formatMoney(22000)}'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Подтвердить расход ${formatMoney(1850000)}'));
    expect(api.writes.single.$2['supplier'], 'ЛифтСнаб');
  });

  for (final (kind, method) in [
    ('bank', 'deferred'),
    ('special', 'personal'),
  ]) {
    testWidgets(
      'Оплата с $kind связывается с готовым расходом по факту $method',
      (tester) async {
        final api = _Api(method: method);
        api.order.addAll({
          'status': method == 'personal' ? 'reimbursement' : 'deferred',
          'actions': ['settle'],
          'actual_cents': 1850000,
          'today': '2026-07-18',
        });
        api.order['decision']['account_kind'] = kind;
        await _build(tester, api);
        await _tap(
          tester,
          find.text(
            method == 'personal'
                ? 'Подтвердить возмещение'
                : 'Подтвердить оплату',
          ),
        );
        await _edit(
          tester,
          _field('Номер подтверждения банка'),
          'Старый номер',
        );
        await _tap(tester, find.text('Расход уже проведён в журнале'));
        await _tap(tester, find.text('Выбрать банковский расход'));
        await _tap(tester, find.textContaining('Счёт поставщика'));
        expect(find.text('BANK-1234'), findsOneWidget);
        expect(
          find.textContaining('Расход № 789 · 14.07.2026'),
          findsOneWidget,
        );
        expect(api.expenseAmount, 1850000);
        await _tap(tester, find.text('Связать с банковским расходом'));
        expect(api.writes.single.$1, '/purchases/52/settle');
        expect(api.writes.single.$2, {
          'entry_id': 789,
          'reference': 'BANK-1234',
          'occurred_on': _day,
          'version': 5,
        });
      },
    );
  }

  testWidgets('Конфликт 409 на выдаче разрешает только проверку через GET', (
    tester,
  ) async {
    final api = _Api(method: 'advance')..conflict = true;
    api.order['actions'] = ['issue'];
    await _build(tester, api);
    await _tap(tester, find.text('Выдать под отчёт'));
    await _edit(tester, _field('Подтверждающий документ'), 'РКО № 3');
    await _tap(tester, find.widgetWithText(FilledButton, 'Выдать под отчёт'));
    await _tap(tester, find.text('Проверить состояние закупки'));
    expect(api.writes.single.$1, '/purchases/52/issue');
    expect(api.reads.last, '/purchases/52');
  });

  for (final (label, code) in [
    ('Личные средства с возмещением', 'personal'),
    ('Связать с готовой оплатой', 'link'),
  ]) {
    testWidgets('Проверка наличных при способе оплаты «$label»', (
      tester,
    ) async {
      final api = _Api();
      await _approve(tester, api, method: label);
      await _edit(tester, _field('Происхождение наличных'), 'Средства УК');
      await _edit(tester, _field('Разрешённая цель'), 'Ремонт');
      await _tap(tester, find.byType(CheckboxListTile));
      await _tap(
        tester,
        find.widgetWithText(FilledButton, 'Согласовать и поручить'),
      );
      expect(api.writes.single.$2['method'], code);
      expect(api.writes.single.$2['cash']['confirmed'], isTrue);
    });
  }

  testWidgets('Новая банковская оплата требует номер и не передаёт привязку', (
    tester,
  ) async {
    final api = _Api(method: 'personal');
    api.order['decision']['account_kind'] = 'bank';
    api.order.addAll({
      'status': 'reimbursement',
      'actions': ['settle'],
      'actual_cents': 1850000,
    });
    await _build(tester, api);
    await _tap(tester, find.text('Подтвердить возмещение'));
    final submit = find.widgetWithText(FilledButton, 'Подтвердить возмещение');
    await _tap(tester, submit);
    expect(api.writes, isEmpty);
    await _edit(tester, _field('Номер подтверждения банка'), 'V-428');
    await _tap(tester, submit);
    expect(api.writes.single.$2, {
      'occurred_on': _day,
      'version': 5,
      'reference': 'V-428',
    });
  });
}
