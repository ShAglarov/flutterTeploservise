import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/cashier_detail_models.dart';
import 'package:teploservice_flutter/models/cashier_outbox.dart';
import 'package:teploservice_flutter/providers/cashier_outbox_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/cashier_detail/cashier_unified_history.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/screens/reports/cashier_filters.dart';
import 'package:teploservice_flutter/screens/reports/payments_register_screen.dart';
import 'package:teploservice_flutter/screens/reports/report_fetchers.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'support/action_rights.dart';

const _filter = CashierAttribution(cashierId: 8, cashAccountId: 11);

class _Report with ReportFetchers {
  @override
  Map<String, int> get cashierFilters => _filter.query;
  @override
  String? get periodFrom => '2026-01-01';
  @override
  String? get periodTo => '2026-01-01';
  @override
  int? get selectedLocationId => 4;
  @override
  int get topN => 10;
  @override
  double get debtThreshold => 0;
  @override
  final Map<String, dynamic> reportResult = {};
}

void main() {
  late List<RequestOptions> requests;
  late Dio dio;
  late ActionRights rights;
  late RealtimeEventBus bus;
  late double paid;
  late bool stale;
  final chip = find.byKey(const Key('cashier_filter'));
  const info = {
    'cashier_id': 8,
    'cashier_name': 'Марина',
    'cash_account_id': 11,
    'cash_account_name': 'Север',
  };
  setUp(() {
    requests = [];
    paid = 150.01;
    stale = false;
    rights = ActionRights({
      PermissionKey.accountRead,
      PermissionKey.financeRead,
    });
    bus = RealtimeEventBus();
    addTearDown(bus.dispose);
    dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            final active = request.queryParameters['cashier_id'] == 8;
            final data = switch (request.path) {
              '/payment-documents/cashier-filters' => {
                'cashiers': [
                  {'id': 8, 'name': 'Марина'},
                  {'id': 9, 'name': 'Лидия'},
                ],
                'cash_accounts': [
                  {'id': 11, 'name': 'Север'},
                  {'id': 12, 'name': 'Юг'},
                ],
              },
              '/payment-documents/locations' => [],
              '/payment-documents/periods' => ['2026-01-01'],
              '/payment-documents/statistics' => {
                'total_paid': 500,
                if (active) 'matched_paid': paid,
              },
              '/payment-documents/' => {
                'items': [
                  {
                    'id': 7,
                    'account_id': 1,
                    'period_date': '2026-01-01',
                    'account_number': '001',
                    'total_paid': 500,
                    if (active) 'matched_paid': paid,
                  },
                ],
                'total': 1,
              },
              '/payment-documents/reports/payments-register' => {
                'total': paid,
                'count': 1,
                'has_more': false,
                'rows': [
                  <String, dynamic>{
                    'id': 100,
                    'date': '2026-01-10',
                    'account_number': '001',
                    'amount': paid,
                    'payment_method': 'cashier',
                    'channel': 'cashier',
                    ...info,
                    if (stale) 'cashier_id': 9,
                  },
                ],
                'by_channel': <String, dynamic>{},
              },
              _ => <String, dynamic>{},
            };
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: data,
                headers: Headers.fromMap({
                  CashierAttribution.header: [
                    CashierAttribution.signature(request.queryParameters),
                  ],
                }),
              ),
            );
          },
        ),
      );
    addTearDown(dio.close);
  });

  Future<void> start(WidgetTester t, Widget home, {double width = 1140}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 990);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          permissionStateProvider.overrideWith(() => rights),
          realtimeEventBusProvider.overrideWithValue(bus),
          cashierOutboxProvider.overrideWith((_, _) => const CashierOutbox()),
          outboxSummaryProvider.overrideWith(
            (_) => Stream.value(const OutboxSummary()),
          ),
          outboxActiveItemsProvider.overrideWith((_) => Stream.value(const [])),
          outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
          serverReachabilityProvider.overrideWithBuild(
            (_, _) => ServerReachability.reachable,
          ),
          isOfflineProvider.overrideWithValue(false),
        ],
        child: MaterialApp(home: home),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> select(WidgetTester t) async {
    await t.ensureVisible(chip);
    await t.tap(chip);
    await t.pumpAndSettle();
    for (final text in ['Марина', 'Север', 'Применить']) {
      final target = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(text),
      );
      await t.ensureVisible(target);
      await t.tap(target);
      await t.pumpAndSettle();
    }
  }

  testWidgets(
    'ПД показывают сумму по фильтру отдельно от общей, обновляют и сбрасывают выбор',
    (t) async {
      await start(t, const PaymentDocumentsScreen());
      await select(t);
      for (final path in [
        '/payment-documents/',
        '/payment-documents/statistics',
      ]) {
        final params = requests
            .lastWhere((r) => r.path == path)
            .queryParameters;
        expect(params['cashier_id'], 8);
        expect(params['cash_account_id'], 11);
      }
      expect(find.textContaining('По фильтру'), findsWidgets);
      expect(find.textContaining('150,01', findRichText: true), findsWidgets);
      expect(find.textContaining('500', findRichText: true), findsWidgets);
      paid = 144.15;
      bus.publish(
        RealtimeDomainEvent.fromActionMap({
          'entity_type': 'cashier_operation',
          'action_type': 'reload',
        }),
      );
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(find.textContaining('144,15', findRichText: true), findsWidgets);
      await t.tap(chip);
      await t.pumpAndSettle();
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Сбросить'),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('По фильтру'), findsNothing);
      expect(
        requests
            .lastWhere((r) => r.path == '/payment-documents/')
            .queryParameters,
        isNot(contains('cashier_id')),
      );
    },
  );

  testWidgets('Реестр передаёт оба условия, выбор банка снимает их', (t) async {
    await start(t, const PaymentsRegisterScreen());
    await select(t);
    Map params() => requests
        .lastWhere((r) => r.path.endsWith('/payments-register'))
        .queryParameters;
    expect(params()['cashier_id'], 8);
    expect(params()['cash_account_id'], 11);
    expect(find.textContaining('Кассир · Марина'), findsWidgets);
    await t.tap(find.text('Банк').first);
    await t.pumpAndSettle();
    expect(params()['payment_method'], 'bank');
    expect(params(), isNot(contains('cashier_id')));
    expect(params(), isNot(contains('cash_account_id')));
  });

  testWidgets(
    'Право отчётов без доступа к кассам и отзыв прав при открытом выборе',
    (t) async {
      rights = ActionRights({PermissionKey.reportRead});
      await start(
        t,
        Scaffold(
          body: CashierFilterChip(
            value: const CashierAttribution(),
            onChanged: (_) => fail('Доступ отозван'),
          ),
        ),
        width: 340,
      );
      await t.tap(chip);
      await t.pumpAndSettle();
      expect(find.text('Марина'), findsOneWidget);
      expect(find.text('Север'), findsNothing);
      rights.change({});
      await t.pumpAndSettle();
      expect(find.text('Марина'), findsNothing);
      expect(find.text('Применить'), findsNothing);
      expect(chip, findsNothing);
    },
  );

  test(
    'Все денежные секции используют одинаковый фильтр без затрагивания начислений',
    () async {
      final report = _Report();
      for (final section in ReportFetchers.cashierEndpoints.keys) {
        await report.loadCashierSection(dio, section, 'all');
        expect(requests.last.queryParameters['cashier_id'], 8);
        expect(requests.last.queryParameters['cash_account_id'], 11);
      }
      expect(report.reportFilters, isNot(contains('cashier_id')));
    },
  );

  testWidgets('Журнал ЛС отличает автора банка от кассира и его кассы', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CashierUnifiedHistory(
              details: CashierDocumentDetails.fromJson({
                'id': 7,
                'period_date': '2026-01-01',
                'account_number': '001',
              }),
              operationsPage: CashierOperationsPage.fromJson({
                'doc_id': 7,
                'operations': [
                  {
                    'id': 3,
                    'operation_type': 'payment',
                    'amount': 140,
                    'created_by_name': 'Иванова И.И.',
                  },
                  for (final id in [1, 2])
                    {
                      'id': id,
                      'operation_type': 'payment',
                      'amount': 100,
                      'payment_method': id == 1 ? 'bank' : 'cashier',
                      'created_by_name': 'Импорт',
                      'created_at': '2026-01-10T00:00:00',
                      ...info,
                    },
                ],
              }),
              operationsLoading: false,
              xlsDetails: const [],
              onLoadOperations: () {},
              onOpenPeriodDoc: (_) {},
              onOpenReceipt: ({txGroupId, operationId}) {},
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('history_tab_journal')));
    await t.pumpAndSettle();
    expect(find.textContaining('Кассир · Марина'), findsOneWidget);
    expect(find.textContaining('Касса · Север'), findsOneWidget);
    expect(find.textContaining('Автор записи · Импорт'), findsNWidgets(2));
    expect(find.textContaining('Иванова И.И.'), findsOneWidget);
  });

  testWidgets(
    'На узком экране реестр открывает выбор и не принимает чужую строку',
    (t) async {
      await start(t, const PaymentsRegisterScreen(), width: 375);
      await t.tap(find.byKey(const Key('payments_register_filters')));
      await t.pumpAndSettle();
      stale = true;
      await select(t);
      expect(find.textContaining('подтвердить выборку'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  test(
    'Без подтверждения фильтра старый сервер не может показать общий итог сотрудника',
    () async {
      final old = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: 200,
                  data: {'total': 500},
                ),
              );
            },
          ),
        );
      addTearDown(old.close);
      await expectLater(
        _Report().loadCashierSection(old, 'cashier_shift', 'all'),
        throwsStateError,
      );
      expect(
        () => CashierAttribution.verify(_filter.query, '8:12'),
        throwsStateError,
      );
      expect(CashierAttribution.signature({'cash_account_id': 11}), ':11');
    },
  );
}
