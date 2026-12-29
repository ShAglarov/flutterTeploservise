import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/purchases/screens.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';

typedef _Json = Map<String, dynamic>;
const _rights = {
  'purchase.create': true,
  'purchase.buy': true,
  'incident.read': true,
};
const _today = '2026-03-10';

class _Api extends FinanceApi {
  _Api() : super(Dio());
  int org = 7;
  int revision = 2;
  int version = 5;
  int incident = 418;
  bool offline = false;
  bool closed = false;
  bool allowed = true;
  bool bought = false;
  bool lost = false;
  bool act = true;
  final reads = <String>[];
  final writes = <(String, _Json)>[];

  _Json get order => {
    'id': 52,
    'incident_id': incident,
    'revision': revision,
    'version': version,
    'actions': [if (!bought && allowed && act) 'buy'],
    'status': bought ? 'purchased' : 'approved',
    'has_act': act,
    'total_cents': 5000,
    'limit_cents': 5000,
    'buyer_id': 11,
    'title': 'Кабель',
    'status_label': bought ? 'Куплено' : 'Поручено',
    'needed_on': _today,
    'supplier': 'Завод',
    'today': _today,
    'local_time': '15:37',
    'author_name': 'Чужая фамилия',
    'object_name': 'Лифт',
    'address': 'Дом 1',
    'decision': {
      'date': _today,
      'deadline': _today,
      'method': 'direct',
      'revision': revision,
      'actor_name': 'Директор',
      'limit_cents': 5000,
      'buyer_name': 'Исполнитель',
      'account_name': 'Касса',
    },
    'items': [
      <String, dynamic>{
        'kind': 'item',
        'name': 'Кабель',
        'unit': 'шт',
        'quantity_milli': 1000,
        'price_cents': 5000,
        'amount_cents': 5000,
        'tax_included': true,
      },
    ],
    if (bought) ...{
      'actual_cents': 4900,
      'actual': <String, dynamic>{
        'prices': [4900],
        'reference': 'Чек 77',
        'supplier': 'Магазин',
        'occurred_on': _today,
        'time': '15:37',
      },
    },
  };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    reads.add(path);
    if (offline) throw DioException(requestOptions: RequestOptions(path: path));
    return switch (path) {
      '/context' => {
        'organization_id': org,
        'permissions': allowed ? _rights.keys.toList() : ['finance.read'],
        'today': _today,
      },
      '/purchases' => <_Json>[],
      '/purchases/52' => order,
      _ when path == '/purchases/incident/$incident' => {
        'id': incident,
        'title': 'Подъезд',
        'closed': closed,
        'both': false,
        'houses': [
          <String, dynamic>{'id': 1, 'name': 'Дом 1'},
        ],
        'objects': [],
      },
      _ => throw StateError(path),
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    writes.add((path, data as _Json));
    if (path.endsWith('/buy')) {
      bought = true;
      version++;
    }
    if (lost) {
      throw DioException(
        requestOptions: RequestOptions(path: path, method: 'POST'),
      );
    }
    return order;
  }
}

Future<void> _show(
  WidgetTester tester,
  _Api api, {
  bool buy = true,
  int user = 11,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        offlineIdentityProvider.overrideWithBuild(
          (_, _) =>
              (org: api.org, user: user, suffix: '_test', folder: 'server'),
        ),
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) =>
              const PermissionSnapshot(permissions: _rights, isLoaded: true),
        ),
      ],
      child: MaterialApp(
        home: buy
            ? const PurchasesScreen(purchaseId: 52)
            : PurchasesScreen(incidentId: api.incident, create: true),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (buy && !api.bought) await _tap(tester, find.byType(SwitchListTile));
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, int index, String value) async {
  final field = find.byType(TextFormField).at(index);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pump();
}

Future<void> _fill(WidgetTester tester) async {
  await _type(tester, 0, '49,00');
  await _type(tester, 1, 'Магазин');
  await _type(tester, 2, 'Чек 77');
}

Future<Map<String, String>> _stored() =>
    SecureStorageService.synchronized(() => appSecureStorage.readAll());

// Незавершённая позиция и смета восстанавливаются после выхода. Закрытый инцидент блокирует передачу
Future<void> _estimate(WidgetTester tester) async {
  final api = _Api();
  await _show(tester, api, buy: false);
  await _type(tester, 0, 'Лифт № 5');
  await _type(tester, 1, 'Ремонт');
  await _tap(tester, find.text('Добавить позицию'));
  await _type(tester, 0, 'Провод');
  await _type(tester, 6, '2,');
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
  final initial = jsonDecode((await _stored()).values.single)['fields'];
  expect(initial['line']['fields']['price'], '2,');
  expect(api.writes, isEmpty);
  await _show(tester, api, buy: false);
  expect(find.text('Лифт № 5'), findsNothing);
  await _tap(tester, find.text('Восстановить'));
  expect(find.text('Лифт № 5'), findsOneWidget);
  await _tap(tester, find.text('Продолжить незавершённую позицию'));
  expect(find.text('2,'), findsOneWidget);
  await _type(tester, 6, '2,30');
  await _tap(tester, find.text('Сохранить позицию'));
  api.closed = true;
  await _tap(tester, find.text('Составить заявление'));
  expect(api.writes, isEmpty);
  expect(find.textContaining('Инцидент изменился'), findsOneWidget);
  api.closed = false;
  api.lost = true;
  await _tap(tester, find.text('Составить заявление'));
  expect(api.writes.single.$2['request_id'], initial['request_id']);
  expect((await _stored()), isNotEmpty);
  api.lost = false;
  await _show(tester, api, buy: false);
  await _tap(tester, find.text('Восстановить'));
  expect(api.writes, hasLength(1));
  await _tap(tester, find.text('Составить заявление'));
  expect(api.writes.last.$2['request_id'], initial['request_id']);
  expect(api.writes.last.$2['items'].single['price_cents'], 230);
  expect(await _stored(), isEmpty);
}

// Нет сети. Только черновик. Восстановление требует действующего поручения и явного подтверждения
Future<void> _purchase(WidgetTester tester) async {
  final api = _Api();
  await _show(tester, api);
  await _fill(tester);
  api.offline = true;
  final confirm = find.text('Подтвердить расход ${formatMoney(4900)}');
  await _tap(tester, confirm);
  expect(api.writes, isEmpty);
  final raw = (await _stored()).values.single;
  expect(raw, contains('Чек 77'));
  for (final private in [
    'Директор',
    'Чужая фамилия',
    'Подъезд',
    'entry_id',
    '/buy',
    'actions',
  ]) {
    expect(raw, isNot(contains(private)));
  }
  api.offline = false;
  await _tap(tester, find.text('Проверить состояние закупки'));
  expect(api.writes, isEmpty);
  await _tap(tester, find.byType(SwitchListTile));
  await _tap(tester, find.text('Восстановить'));
  expect(find.text('Чек 77'), findsOneWidget);
  expect(api.writes, isEmpty);
  api.act = false;
  await _tap(tester, confirm);
  expect(api.writes, isEmpty);
  expect(find.textContaining('Закупка изменилась'), findsOneWidget);
  api.act = true;
  api.allowed = false;
  await _tap(tester, confirm);
  expect(api.writes, isEmpty);
  expect(find.textContaining('Полномочия изменились'), findsOneWidget);
  api.allowed = true;
  api.lost = true;
  await _tap(tester, confirm);
  expect(api.reads.last, '/purchases/52');
  expect(api.writes.single.$1, '/purchases/52/buy');
  expect(api.writes.single.$2['prices'], [4900]);
  expect(await _stored(), isNotEmpty);
  await _tap(tester, find.text('Проверить состояние закупки'));
  expect(api.writes, hasLength(1));
  expect(await _stored(), isEmpty);
}

// Разделение по УК, сотруднику, инциденту и редакции. Устаревший черновик можно только удалить
Future<void> _isolation(WidgetTester tester) async {
  final api = _Api();
  await _show(tester, api);
  await _fill(tester);
  await tester.pageBack();
  await tester.pumpAndSettle();
  expect(await _stored(), hasLength(1));
  for (final (org, actor, incident, revision) in [
    (7, 12, 418, 2),
    (8, 11, 418, 2),
    (7, 11, 419, 2),
    (7, 11, 418, 3),
  ]) {
    api
      ..org = org
      ..incident = incident
      ..revision = revision;
    await _show(tester, api, user: actor);
    expect(find.text('Восстановить'), findsNothing);
    expect(find.text('Чек 77'), findsNothing);
  }
  api
    ..revision = 2
    ..version = 6;
  await _show(tester, api);
  expect(find.text('Карточка изменилась'), findsOneWidget);
  expect(find.text('Восстановить'), findsNothing);
  await _tap(tester, find.text('Удалить черновик'));
  expect(await _stored(), isEmpty);
  expect(api.writes, isEmpty);
}

// Уход в фон сохраняет ввод, отмена не воскрешает запись таймером
Future<void> _discard(WidgetTester tester) async {
  final api = _Api();
  await _show(tester, api);
  await _fill(tester);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  await tester.pump();
  expect((await _stored()).values.single, contains('Чек 77'));
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
  await _type(tester, 2, 'Чек 78');
  await _tap(tester, find.text('Удалить черновик'));
  await _tap(tester, find.text('Удалить'));
  await tester.pump(const Duration(seconds: 1));
  expect(await _stored(), isEmpty);
  expect(api.writes, isEmpty);
}

Future<void> _reopen(WidgetTester tester) async {
  final api = _Api()..lost = true;
  await _show(tester, api);
  await _fill(tester);
  await _tap(tester, find.text('Подтвердить расход ${formatMoney(4900)}'));
  expect(await _stored(), isNotEmpty);
  await _show(tester, api);
  expect(find.text('Восстановить'), findsNothing);
  expect(await _stored(), isEmpty);
  expect(api.writes, hasLength(1));
}

void main() {
  // The application's shared secure storage FIFO must stay in the same fake
  // async zone across form exits and re-login to exercise write ordering.
  testWidgets(
    'Черновики сметы и покупки · восстановление, изоляция, запрет повтора и удаление',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      await _estimate(tester);
      await _purchase(tester);
      await _isolation(tester);
      await _discard(tester);
      await _reopen(tester);
    },
  );
}
