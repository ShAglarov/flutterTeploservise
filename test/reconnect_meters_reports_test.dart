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
  String label = 'Учебный-11';

  Map<String, dynamic> get meter => {
    'id': 11,
    'serial_number': label,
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
      () => {
        'items': [meter],
        'total': 1,
      },
    );
    get('/meters/stats', () => {'total': 1, 'ipu_active': 1});
    get('/meters/11', () => meter);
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
}
