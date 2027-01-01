import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/meters/meter_bulk_readings_screen.dart';
import 'package:teploservice_flutter/screens/meters/meter_detail_screen.dart';
import 'package:teploservice_flutter/screens/meters/meters_screen.dart';
import 'package:teploservice_flutter/screens/reports_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'offline/fake_adapter.dart';
import 'support/action_rights.dart';

class _Socket extends Fake implements RealtimeService {
  final reconnect = StreamController<void>.broadcast();
  @override
  Stream<void> get onReconnect => reconnect.stream;
}

class _Reach extends ServerReachabilityNotifier {
  @override
  ServerReachability build() => ServerReachability.reachable;
  void publish(ServerReachability value) => state = value;
}

class _Session extends Notifier<int> {
  @override
  int build() => 1;
  void change() => state++;
}

final _session = NotifierProvider<_Session, int>(_Session.new);

class _Fixture {
  final api = FakeAdapter();
  final socket = _Socket();
  final reach = _Reach();
  final rights = ActionRights({
    PermissionKey.meterRead,
    PermissionKey.meterReadings,
    PermissionKey.reportRead,
    PermissionKey.savedLocationRead,
  });
  late final ProviderContainer scope;
  Object Function()? registry;
  Object Function()? passport;
  String label = 'Учебный-11';
  String stamp = '2027-01-01T10:00:00.123456Z';

  Map<String, dynamic> get meter => {
    'id': 11,
    'serial_number': label,
    'updated_at': stamp,
    'status': 'active',
    'meter_kind': 'individual',
    'resources': [
      {'id': 15, 'resource': 'cold_water', 'is_primary': true},
    ],
  };

  void get(String path, Object Function() body) =>
      api.on('GET', '/api/v1$path', (_) => FakeReply(200, body()));
  int calls(String path) =>
      api.calls.where((key) => key == 'GET /api/v1$path').length;

  Future<void> start(WidgetTester t, Widget page) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1200, 1000);
    addTearDown(t.view.reset);
    addTearDown(socket.reconnect.close);
    final dio = fakeDio(api);
    addTearDown(dio.close);
    scope = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        noNetworkInterfaceProvider.overrideWithValue(false),
        serverReachabilityProvider.overrideWith(() => reach),
        realtimeServiceProvider.overrideWithValue(socket),
        permissionStateProvider.overrideWith(() => rights),
        tenantSessionProvider.overrideWith((ref) => ref.watch(_session)),
      ],
    );
    addTearDown(scope.dispose);
    scope.read(serverReachabilityProvider);
    get(
      '/payment-documents/filters',
      () => {'locations': [], 'boiler_houses': []},
    );
    get(
      '/meters/',
      registry ??
          () => {
            'items': [meter],
            'total': 1,
          },
    );
    get('/meters/stats', () => {'total': 1, 'ipu_active': 1});
    get('/meters/11', passport ?? () => meter);
    get('/meters/11/values', () => []);
    get('/action-logs/', () => []);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: scope,
        child: MaterialApp(home: page),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(api.requests.where((r) => r.method != 'GET'), isEmpty);
  }

  Future<void> recover(WidgetTester t, {bool ws = true}) async {
    final count = api.calls.length;
    reach.publish(ServerReachability.unreachable);
    await t.pump();
    label = 'Учебный-22';
    reach.publish(ServerReachability.reconnecting);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(api.calls, hasLength(count));
    reach.publish(ServerReachability.reachable);
    if (ws) socket.reconnect.add(null);
    await settle(t);
  }

  Future<void> settle(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 15));
    expect(t.takeException(), isNull);
    expect(api.requests.where((r) => r.method != 'GET'), isEmpty);
  }
}

void main() {
  testWidgets(
    'ИПУ. Возврат сети и WS без события обновляет список и сводку один раз',
    (t) async {
      final f = _Fixture();
      await f.start(t, const MetersScreen());
      expect(find.textContaining(f.label), findsWidgets);
      await f.recover(t);
      expect(f.calls('/meters/'), 2);
      expect(f.calls('/meters/stats'), 2);
      expect(find.textContaining(f.label), findsWidgets);
      expect(find.textContaining('Учебный-11'), findsNothing);
    },
  );
  testWidgets(
    'ИПУ. Только восстановление WS обновляет открытый паспорт и показания',
    (t) async {
      final f = _Fixture();
      await f.start(t, const MeterDetailScreen(meterId: 11));
      expect(find.textContaining(f.label), findsWidgets);
      final audits = f.calls('/action-logs/');
      f.label = 'Учебный-22';
      f.socket.reconnect.add(null);
      await f.settle(t);
      expect(f.calls('/meters/11'), 2);
      expect(f.calls('/meters/11/values'), 2);
      expect(f.calls('/action-logs/'), audits, reason: 'Нет права на журнал');
      expect(find.textContaining(f.label), findsWidgets);
    },
  );
  for (final removed in [false, true]) {
    testWidgets(
      'Ведомость. Ввод сохранён без отправки, дом снят с баланса $removed',
      (t) async {
        final f = _Fixture();
        f.get(
          '/locations/',
          () => [
            {'id': 1, 'name': 'Дом 1'},
          ],
        );
        f.api.on(
          'GET',
          '/api/v1/meters/bulk-sheet',
          (request) => FakeReply(200, {
            'location_id': 1,
            'location_name': 'Дом 1',
            'period': request.queryParameters['period'],
            'scope': 'ipu',
            'rows_count': 1,
            'rows': [
              {
                'meter_id': 11,
                'meter_resource_id': 15,
                'meter_kind': 'individual',
                'serial_number': f.label,
                'resource': 'cold_water',
                'tariff_count': 1,
                'account_number': '001',
              },
            ],
            'balance': [],
          }),
        );
        await f.start(t, const MeterBulkReadingsScreen());
        final field = find.byKey(const Key('bulk_input_t1_15'));
        await t.enterText(field, '123');
        await t.pump();
        if (removed) f.get('/locations/', () => []);
        await f.recover(t);
        expect(f.calls('/locations/'), 2);
        expect(f.calls('/meters/bulk-sheet'), removed ? 1 : 2);
        expect(find.text('123'), findsOneWidget);
        if (removed) {
          expect(find.textContaining('Дом больше недоступен'), findsOneWidget);
        } else {
          expect(find.textContaining(f.label), findsWidgets);
        }
      },
    );
  }
  testWidgets(
    'Отчёты. После offline без WS обновляются периоды и открытые должники с прежним фильтром',
    (t) async {
      final f = _Fixture();
      f.get(
        '/tariffs/billing-periods',
        () => [
          {'period': '2026-12-01', 'is_closed': false},
        ],
      );
      const path = '/payment-documents/reports/debtors';
      f.get(
        path,
        () => {
          'items': [
            {
              'id': 42,
              'fio': f.label,
              'account_number': 'QA',
              'period_date': '2026-12-01',
              'total_debt_end': 120,
              'overdue_debt': 120,
            },
          ],
          'is_open_period': true,
          'totals': {'total_debt_end': 120, 'overdue_debt': 120},
          'total_matched': 1,
        },
      );
      await f.start(t, const ReportsScreen(initialReportType: 'debtors'));
      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      expect(find.text(f.label), findsOneWidget);
      await f.recover(t, ws: false);
      expect(f.calls('/tariffs/billing-periods'), 2);
      expect(f.calls(path), 3);
      final queries = f.api.requests
          .where((r) => r.path == path)
          .map((r) => r.queryParameters['only_overdue']);
      expect(queries, [true, false, false]);
      expect(find.text(f.label), findsOneWidget);
    },
  );
  testWidgets('Отчёты. Выбранный дом обновляется в открытой детализации', (
    t,
  ) async {
    final f = _Fixture();
    f.get(
      '/tariffs/billing-periods',
      () => [
        {'period': '2026-12-01', 'is_closed': true},
      ],
    );
    const path = '/payment-documents/collection-analytics';
    f.get(
      path,
      () => {
        'houses': [
          {'location_id': 42, 'name': 'Дом 42', 'total_accounts': 1},
        ],
        'totals': {'total_accounts': 1},
      },
    );
    f.get(
      '$path/42',
      () => {
        'summary': {
          'total_accounts': 1,
          'paid_accounts': 1,
          'unpaid_accounts': 0,
        },
        'accounts': [
          {'account_number': '100', 'fio': f.label, 'is_paid': true},
        ],
      },
    );
    await f.start(t, const ReportsScreen(initialReportType: 'house_summary'));
    final house = find.text('Дом 42');
    await t.ensureVisible(house);
    await t.pumpAndSettle();
    await t.tap(house);
    await t.pumpAndSettle();
    expect(find.textContaining(f.label), findsWidgets);
    await f.recover(t);
    expect(f.calls('$path/42'), 2);
    expect(find.textContaining(f.label), findsWidgets);
  });
  testWidgets('ИПУ. Смена сессии после запроса скрывает запоздалый паспорт', (
    t,
  ) async {
    final f = _Fixture();
    await f.start(t, const MeterDetailScreen(meterId: 11));
    final audits = f.calls('/action-logs/');
    f.get('/meters/11', () {
      f.scope.read(_session.notifier).change();
      return f.meter;
    });
    await f.recover(t);
    expect(f.calls('/meters/11'), 2);
    expect(find.textContaining(f.label), findsNothing);
    expect(f.calls('/action-logs/'), audits);
  });
  testWidgets('ИПУ. Проверка связи без обрыва не зацикливает загрузку', (
    t,
  ) async {
    final f = _Fixture();
    await f.start(t, const MetersScreen());
    await f.recover(t);
    f.reach.publish(ServerReachability.reconnecting);
    await t.pump();
    f.reach.publish(ServerReachability.reachable);
    await f.settle(t);
    expect(f.calls('/meters/'), 2);
  });
  testWidgets(
    'Отчёты. После отзыва права между периодами и строками нового запроса нет',
    (t) async {
      final f = _Fixture();
      const periods = '/tariffs/billing-periods';
      const rows = '/payment-documents/reports/debtors';
      f.get(
        periods,
        () => [
          {'period': '2026-12-01', 'is_closed': true},
        ],
      );
      f.get(rows, () => {'items': [], 'totals': {}, 'total_matched': 0});
      await f.start(t, const ReportsScreen(initialReportType: 'debtors'));
      f.get(periods, () {
        f.rights.change({});
        return [
          {'period': '2026-12-01', 'is_closed': true},
        ];
      });
      await f.recover(t);
      expect(f.calls(periods), 2);
      expect(f.calls(rows), 1);
    },
  );
  for (final stop in ['offline', 'disposed', 'revoked', 'session']) {
    testWidgets('ИПУ. Отложенное обновление отменено при $stop', (t) async {
      final f = _Fixture();
      await f.start(t, const MetersScreen());
      final before = f.api.calls.length;
      f.socket.reconnect.add(null);
      await t.pump();
      switch (stop) {
        case 'offline':
          f.reach.publish(ServerReachability.unreachable);
        case 'disposed':
          await t.pumpWidget(const SizedBox.shrink());
        case 'revoked':
          f.rights.change({});
        case 'session':
          f.scope.read(_session.notifier).change();
      }
      await f.settle(t);
      expect(f.api.calls, hasLength(before));
    });
  }

  for (final status in [401, 403, 503]) {
    testWidgets('ИПУ. Ответ реестра $status при возвращении связи', (t) async {
      final f = _Fixture();
      await f.start(t, const MetersScreen());
      final before = f.label;
      f.api.on(
        'GET',
        '/api/v1/meters/',
        (_) => FakeReply(status, {'detail': 'Доступ ограничен'}),
      );
      await f.recover(t);
      expect(f.calls('/meters/'), 2);
      expect(
        find.textContaining(before),
        status == 503 ? findsWidgets : findsNothing,
      );
      f.get(
        '/meters/',
        () => {
          'items': [f.meter],
          'total': 1,
        },
      );
      await f.recover(t);
      expect(find.textContaining(f.label), findsWidgets);
      expect(f.calls('/meters/'), 3);
    });
  }
  for (final list in [false, true]) {
    testWidgets(
      'ИПУ. Скрываем прибор список=$list сразу после отзыва, после возврата читаем один раз',
      (t) async {
        final f = _Fixture();
        final path = list ? "/meters/" : "/meters/11";
        await f.start(
          t,
          list ? const MetersScreen() : const MeterDetailScreen(meterId: 11),
        );
        expect(find.textContaining(f.label), findsWidgets);
        f.rights.change({});
        await t.pumpAndSettle();
        expect(find.textContaining(f.label), findsNothing);
        f.socket.reconnect.add(null);
        await f.settle(t);
        expect(f.calls(path), 1);
        expect(f.calls('/action-logs/'), 0);
        f.label = 'Учебный-22';
        f.rights.change({PermissionKey.meterRead});
        await t.pumpAndSettle();
        expect(find.textContaining(f.label), findsWidgets);
        expect(f.calls(path), 2);
        expect(f.calls('/action-logs/'), 0);
      },
    );
  }
  testWidgets('ИПУ. Без версии не удаляем даже с полными правами', (t) async {
    final f = _Fixture()..stamp = '';
    await f.start(t, const MeterDetailScreen(meterId: 11));
    f.rights.change({PermissionKey.meterRead, PermissionKey.meterWrite});
    await t.pumpAndSettle();
    final remove = find.widgetWithText(TextButton, 'Удалить');
    await t.ensureVisible(remove);
    await t.tap(remove);
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('проверить версию'), findsWidgets);
    expect(f.api.requests.where((r) => r.method != 'GET'), isEmpty);
  });
  for (final change in [
    'отзыв записи',
    'смена сессии',
    'новая версия',
    'конфликт сервера',
    'успех',
  ]) {
    testWidgets('ИПУ. Удаление после подтверждения — $change', (t) async {
      final f = _Fixture();
      await f.start(t, const MeterDetailScreen(meterId: 11));
      f.rights.change({PermissionKey.meterRead, PermissionKey.meterWrite});
      await t.pumpAndSettle();
      f.api.on('DELETE', '/api/v1/meters/11', (_) {
        if (change == 'конфликт сервера') {
          f.label = 'Паспорт после правки';
          return const FakeReply(409, {'code': 'conflict'});
        }
        return const FakeReply(200, {'id': 11, 'status': 'deleted'});
      });
      final remove = find.widgetWithText(TextButton, 'Удалить');
      await t.ensureVisible(remove);
      await t.tap(remove);
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      if (change == 'отзыв записи') {
        f.rights.change({PermissionKey.meterRead});
      } else if (change == 'смена сессии') {
        f.scope.read(_session.notifier).change();
      } else if (change == 'новая версия') {
        f.stamp = '2027-01-01T10:01:00Z';
        await f.recover(t);
      }
      await t.pumpAndSettle();
      if (change == 'смена сессии' || change == 'отзыв записи') {
        expect(find.byType(AlertDialog), findsNothing);
      }
      final confirm = find.widgetWithText(FilledButton, 'Удалить');
      if (confirm.evaluate().isNotEmpty) await t.tap(confirm);
      await t.pumpAndSettle();
      final writes = f.api.requests.where((r) => r.method != 'GET').toList();
      if (change == 'конфликт сервера') {
        expect(writes.single.method, 'DELETE');
        expect(f.calls('/meters/11'), 2);
        expect(find.textContaining('Паспорт после правки'), findsWidgets);
      } else if (change != 'успех') {
        expect(writes, isEmpty);
        expect(find.byType(AlertDialog), findsNothing);
      } else {
        expect(writes.single.method, 'DELETE');
        expect(writes.single.headers['If-Unmodified-Since'], f.stamp);
        expect(writes.single.headers['Idempotency-Key'], isNotEmpty);
        expect(find.textContaining(f.label), findsNothing);
      }
    });
  }
  for (final create in [true, false]) {
    for (final search in [false, true]) {
      final action = create ? 'create' : 'update';
      testWidgets('ИПУ. Адрес дома после WS $action, поиск по ЛС $search', (
        t,
      ) async {
        const account = '65095001';
        const address = 'Учебная улица, дом 8';
        final f = _Fixture();
        final row = {
          ...f.meter,
          'id': 12,
          'serial_number': '65098',
          'location_id': 227398,
          'resources': [
            {'id': 22, 'resource': 'hot_water', 'is_primary': true},
          ],
          'accounts': [
            {'account_id': 42, 'account_number': account, 'is_primary': true},
          ],
        };
        var changed = false;
        f.registry = () {
          final items = [
            if (!create || changed)
              {...row, 'location_name': changed ? address : 'Старый адрес'},
          ];
          return {'items': items, 'total': items.length};
        };
        await f.start(t, const MetersScreen());
        if (search) {
          await t.enterText(find.byType(EditableText).first, account);
          await t.pump(const Duration(milliseconds: 350));
          await t.pumpAndSettle();
        }
        final card = find.byKey(const Key('meters_card_12'));
        expect(card, create ? findsNothing : findsOneWidget);
        final before = f.calls('/meters/');
        changed = true;
        // Без поиска сервер прислал ресурсы и номер ЛС, но не имя дома.
        // С поиском даже полная строка не воспроизводит фильтр сервера по ЛС.
        f.scope
            .read(realtimeEventBusProvider)
            .publish(
              RealtimeDomainEvent(
                entityType: 'meter',
                action: create ? RealtimeAction.create : RealtimeAction.update,
                rawAction: action,
                entityId: '12',
                entityIdInt: 12,
                entityData: {...row, if (search) 'location_name': address},
                receivedAt: DateTime.now(),
              ),
            );
        await t.pump();
        await t.pump(const Duration(milliseconds: 250));
        await t.pumpAndSettle();
        expect(card, findsOneWidget);
        expect(
          find.descendant(of: card, matching: find.textContaining(address)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.textContaining(account)),
          findsOneWidget,
        );
        expect(find.textContaining('Старый адрес'), findsNothing);
        expect(f.calls('/meters/'), before + 1);
        final query = f.api.requests
            .lastWhere((r) => r.uri.path == '/api/v1/meters/')
            .queryParameters;
        expect(query['q'], search ? account : isNull);
      });
    }
  }
  for (final point in [true, false]) {
    testWidgets(
      'ИПУ. Смена номера связанного ЛС в открытом паспорте, point=$point',
      (t) async {
        final f = _Fixture();
        var number = '65099001';
        f.passport = () => {
          ...f.meter,
          'location_id': 77,
          'location_name': 'Учебный дом 65099',
          'accounts': [
            {
              'account_id': 41,
              'account_number': '65099000',
              'is_primary': true,
            },
            {'account_id': 42, 'account_number': number, 'is_primary': false},
          ],
        };
        await f.start(t, const MeterDetailScreen(meterId: 11));
        expect(find.textContaining(number), findsOneWidget);
        final bus = f.scope.read(realtimeEventBusProvider);
        Future<void> account(int id) async {
          bus.publish(
            RealtimeDomainEvent(
              entityType: 'account',
              action: point ? RealtimeAction.reload : RealtimeAction.update,
              rawAction: point ? 'reload' : 'update',
              entityId: '$id',
              entityIdInt: id,
              affectedIds: point ? [id] : null,
              changes: point ? {'point_reload': true} : null,
              receivedAt: DateTime.now(),
            ),
          );
          await t.pump();
          await t.pump(const Duration(milliseconds: 250));
          await t.pumpAndSettle();
        }

        await account(43);
        expect(f.calls('/meters/11'), 1);
        number = '65099003';
        await account(42);
        expect(find.textContaining(number), findsOneWidget);
        expect(find.textContaining('65099001'), findsNothing);
        expect(find.textContaining('65099000'), findsOneWidget);
        expect(f.calls('/meters/11'), 2);
        expect(f.calls('/meters/11/values'), 1);
        expect(f.api.requests.where((r) => r.method != 'GET'), isEmpty);
        f.rights.change({});
        await t.pumpAndSettle();
        await account(42);
        expect(f.calls('/meters/11'), 2);
        expect(find.textContaining(number), findsNothing);
      },
    );
  }
}
