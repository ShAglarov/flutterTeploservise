import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/purchases/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Json = Map<String, dynamic>;
const _day = '2026-07-14';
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
  bool loseAnswer = false;
  bool managerOnly = false;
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
              : _rights.keys.toList(),
          'today': _day,
        };
      case '/purchases/settings':
        return <String, dynamic>{'director_id': 42, 'reserve': true};
      case '/purchases/documents/template':
        return <String, dynamic>{
          'version': 3,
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
      case '/accounts':
        return [
          <String, dynamic>{
            'id': 11,
            'name': 'Касса участка',
            'kind': 'cash',
            'active': true,
          },
        ];
      case '/purchases':
        return [order];
      case '/purchases/52':
        return order;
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
        return [
          <String, dynamic>{
            'id': 789,
            'amount_cents': query!['amount_cents'],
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
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) =>
              const PermissionSnapshot(permissions: _rights, isLoaded: true),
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
  await tester.pumpAndSettle();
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

void main() {
  testWidgets('Настройка по одному finance.manage не читает ни одной заявки', (
    tester,
  ) async {
    final api = _Api()..managerOnly = true;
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
      await _tap(tester, find.text('Счёт поставщика'));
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
      await _tap(
        tester,
        find.widgetWithText(FilledButton, 'Согласовать и поручить'),
      );
      expect(api.writes.single.$2, {
        'version': 5,
        'buyer_id': 42,
        'account_id': 11,
        'deadline': _day,
        'limit_cents': 2000000,
        'conditions': '',
        'method': 'direct',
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
}
