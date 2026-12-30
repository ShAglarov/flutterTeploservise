import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/cashier_detail_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/cashier_detail_screen.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/screens/sync_queue_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';
import 'package:teploservice_flutter/utils/money_format.dart';
import 'package:teploservice_flutter/widgets/sync_center_sheet.dart';
import 'offline/fake_adapter.dart';

void main() {
  const owner = OutboxActorScope(organizationId: 7, userId: 42);
  late AppDatabase db;
  late OfflineOutboxRepository repo;
  late FakeAdapter server;
  late OfflineCacheStore cache;
  late bool cached;
  late OutboxActorScope actor;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = OfflineOutboxRepository(db);
    actor = owner;
    cache = OfflineCacheStore(db, organizationId: 7);
    cached = false;
    server = FakeAdapter();
    server.on(
      'GET',
      '/api/v1/payment-documents/42/details',
      (_) => const FakeReply(200, {
        'id': 42,
        'totals': {'debt_end': 2000},
        'services': [
          {'key': 'heating', 'debt_end': 2000},
        ],
      }),
    );
    server.on(
      'GET',
      '/api/v1/payment-documents/',
      (_) => const FakeReply(200, {
        'items': [
          {'id': 42, 'total_debt_end': 2000, 'account_number': '12345'},
        ],
        'total': 1,
      }),
    );
    server.on(
      'GET',
      '/api/v1/payment-documents/statistics',
      (_) => const FakeReply(200, {}),
    );
    server.on(
      'GET',
      '/api/v1/payment-documents/periods',
      (_) => const FakeReply(200, []),
    );
    server.on(
      'GET',
      '/api/v1/payment-documents/locations',
      (_) => const FakeReply(200, []),
    );
  });
  tearDown(() => db.close());

  Future<OfflineOutboxDb> add({
    int user = 42,
    int org = 7,
    int doc = 42,
    String key = 'tx1',
    Map<String, dynamic> payload = const {'paid_heating': 500},
    double amount = 500,
    String type = OutboxOperationType.cashierPayment,
  }) => repo.enqueue(
    organizationId: org,
    userId: user,
    operationType: type,
    title: 'Платёж за отопление',
    docId: doc,
    amount: amount,
    endpoint: '/payment-documents/$doc/pay',
    payload: payload,
    idempotencyKey: key,
  );

  Future<ProviderContainer> open(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(1280, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final dio = fakeDio(server);
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) {
          if (cached && response.requestOptions.path.endsWith('/operations')) {
            response.extra[offlineCacheExtraKey] = true;
          }
          handler.next(response);
        },
      ),
    );
    addTearDown(dio.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          offlineCacheStoreProvider.overrideWithValue(cache),
          outboxActorScopeProvider.overrideWith((_) => actor),
          dioProvider.overrideWithValue(dio),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              isLoaded: true,
              permissions: {
                PermissionKey.accountRead: true,
                PermissionKey.accountCreate: true,
              },
            ),
          ),
          isOfflineProvider.overrideWithValue(false),
          canReadOfflineProvider.overrideWithValue(false),
          canEditOfflineProvider.overrideWithValue(true),
          serverReachabilityProvider.overrideWith(
            () => ServerReachabilityNotifier(() async => true),
          ),
          syncActivityProvider.overrideWith((_) => const Stream.empty()),
          outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
        ],
        child: MaterialApp(home: page),
      ),
    );
    await t.pumpAndSettle();
    return ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(Duration.zero);
  }

  test(
    'Удаляется только подтверждённая версия записи того же владельца',
    () async {
      final row = await add();
      for (final changed in [
        row.copyWith(userId: 61),
        row.copyWith(organizationId: 89),
        row.copyWith(idempotencyKey: 'replacement'),
        row.copyWith(status: OutboxStatus.failedNeedsReview),
        row.copyWith(id: row.id + 1),
      ]) {
        expect(
          await repo.deleteItem(
            row.id,
            expected: changed,
            stillCurrent: () => true,
          ),
          0,
        );
      }
      expect(await repo.deleteItem(row.id), 0);
      expect(
        await repo.deleteItem(row.id, expected: row, stillCurrent: () => false),
        0,
      );
      expect(await repo.getById(row.id), row);
      await repo.markSynced(row.id);
      expect(
        await repo.deleteItem(row.id, expected: row, stillCurrent: () => true),
        0,
      );
      expect((await repo.getById(row.id))?.status, OutboxStatus.synced);
    },
  );

  for (final (label, page) in const [
    ('Документ', CashierDetailScreen(docId: 42)),
    ('Центр', Scaffold(body: SyncCenterSheet())),
    ('Очередь', SyncQueueScreen()),
  ]) {
    testWidgets(
      '$label. Сверка обязательна, начатую отправку отменить нельзя',
      (t) async {
        final item = await add();
        await open(t, page);
        final delete = switch (label) {
          'Центр' => find.byKey(Key('outbox_delete_${item.id}')),
          'Очередь' => find.byTooltip('Удалить из очереди'),
          _ => find.byKey(Key('cancel_pending_outbox_${item.id}')),
        };
        await t.tap(delete);
        await t.pumpAndSettle();
        final confirm = find.byKey(
          Key(
            label == 'Документ'
                ? 'confirm_cancel_local_outbox_btn'
                : 'confirm_delete_outbox_item_btn',
          ),
        );
        expect(t.widget<FilledButton>(confirm).onPressed, isNull);
        await t.tap(find.byType(Checkbox));
        await t.pumpAndSettle();
        expect(t.widget<FilledButton>(confirm).onPressed, isNotNull);
        expect(await repo.claim(item.id), isTrue);
        await t.pumpAndSettle();
        if (confirm.evaluate().isNotEmpty &&
            t.widget<FilledButton>(confirm).onPressed != null) {
          await t.tap(confirm);
          await t.pumpAndSettle();
        }
        expect((await repo.getById(item.id))?.status, OutboxStatus.syncing);
        expect(find.textContaining('Запись не удалена'), findsOneWidget);
        expect(find.textContaining('Платёж удалён'), findsNothing);
        if (label == 'Документ') {
          expect(t.widget<TextButton>(delete).onPressed, isNull);
        }
        await close(t);
      },
    );
  }

  testWidgets(
    'Смена пользователя при сверке платежа сохраняет прежнюю очередь',
    (t) async {
      final row = await add();
      final container = await open(t, const CashierDetailScreen(docId: 42));
      await t.tap(find.byKey(Key('cancel_pending_outbox_${row.id}')));
      await t.pumpAndSettle();
      await t.tap(find.byType(Checkbox));
      await t.pumpAndSettle();
      actor = const OutboxActorScope(organizationId: 7, userId: 9);
      container.invalidate(outboxActorScopeProvider);
      await t.pumpAndSettle();
      final button = find.byKey(const Key('confirm_cancel_local_outbox_btn'));
      if (button.evaluate().isNotEmpty &&
          t.widget<FilledButton>(button).onPressed != null) {
        await t.tap(button);
        await t.pumpAndSettle();
      }
      expect(await repo.getById(row.id), isNotNull);
      expect(find.textContaining('Платёж удалён'), findsNothing);
      expect(find.text('Платёж за отопление'), findsNothing);
      await close(t);
    },
  );

  test(
    'История использует принятую сумму и различает владельцев и документы',
    () async {
      await cache.ensureOwner(42);
      await add(
        key: 'manual',
        amount: 999,
        payload: {'paid_heating': 300.01, 'paid_water': 199.99},
      );
      final auto = await add(
        key: 'auto',
        amount: 1500,
        type: OutboxOperationType.cashierPayAuto,
        payload: {'total_amount': 1500, 'offline_accepted_cents': 100000},
      );
      await repo.markSyncing(auto.id);
      await add(key: 'known');
      await add(key: 'elsewhere', user: 90);
      await add(key: 'other', org: 18);
      await cache.putRecords(OfflineCollections.cashierOperation, [
        const OfflineRecord('1', {
          'id': 1,
          'payment_document_id': 42,
          'client_tx_id': 'known',
          'amount': 500,
        }, parentId: 42),
        const OfflineRecord('2', {
          'id': 2,
          'payment_document_id': 9,
          'client_tx_id': 'manual',
          'amount': 500,
        }, parentId: 9),
      ]);
      final rows = await cache.cashierOperations(docId: 42);
      expect(
        {for (final row in rows) row['client_tx_id']: row['amount']},
        {'manual': 500, 'auto': 1000, 'known': 500},
      );
      expect(rows, hasLength(3));
      final summary = await repo
          .watchSummary(organizationId: 7, userId: 42)
          .first;
      expect(summary.pendingAmount, 1500);
      final history = CashierOperationsPage.fromJson({
        'doc_id': 42,
        'operations': rows,
      });
      await repo.markFailedNeedsReview(
        auto.id,
        retryCount: 1,
        lastErrorRu: 'Отказ',
      );
      final shown = history.withCurrentOutbox(
        await cache.pendingCashierOperations(docId: 42),
      );
      expect(shown.total, 2);
      expect(
        shown.operations.map((row) => row.clientTxId),
        unorderedEquals(['manual', 'known']),
      );
    },
  );

  void refreshed({
    int total = 2,
    bool duplicate = false,
    bool wrongDoc = false,
    bool failSecond = false,
    bool unrelated = false,
  }) {
    server.on(
      'GET',
      '/api/v1/payment-documents/',
      (_) => const FakeReply(200, {
        'items': [
          {
            'id': 42,
            'total_debt_end': 1500,
            'total_paid': 500,
            'account_number': '12345',
          },
        ],
        'total': 1,
      }),
    );
    server.on(
      'GET',
      '/api/v1/payment-documents/42/details',
      (_) => const FakeReply(200, {
        'id': 42,
        'totals': {'debt_end': 1500, 'paid': 500},
        'ledger': [
          {'doc_id': 42, 'client_tx_id': 'other-key'},
        ],
      }),
    );
    server.on('GET', '/api/v1/payment-documents/42/operations', (request) {
      final offset = request.queryParameters['offset'] as int;
      if (failSecond && offset > 0) return const FakeReply.offline();
      return FakeReply(200, {
        'doc_id': wrongDoc ? 41 : 42,
        'total': total,
        'offset': offset,
        'truncated': offset + 1 < total,
        'operations': [
          {
            'id': duplicate ? 1 : offset + 1,
            'client_tx_id': offset == 0 || unrelated ? 'other-key' : 'tx1',
            'operation_type': 'payment',
            'amount': 500,
          },
        ],
      });
    });
  }

  void checkDebt(WidgetTester t, bool list, int amount) {
    if (list) {
      expect(
        find.descendant(
          of: find.byType(IosStatusPill),
          matching: find.text(formatRubForUi(amount)),
        ),
        findsOneWidget,
      );
    } else {
      expect(
        t.widget<Text>(find.byKey(const Key('cashier_debt_badge_amount'))).data,
        formatRubForUi(amount, trimZeroCents: true),
      );
    }
  }

  for (final failure in ['кэш', 'обрыв', 'повтор страницы', 'чужой документ']) {
    testWidgets('Неполная проверка не удваивает оплату. $failure', (t) async {
      final item = await add();
      await repo.markPendingRetry(item.id, retryCount: 1);
      cached = failure == 'кэш';
      refreshed(
        duplicate: failure == 'повтор страницы',
        wrongDoc: failure == 'чужой документ',
        failSecond: failure == 'обрыв',
      );
      await open(t, const PaymentDocumentsScreen());
      checkDebt(t, true, 1500);
      expect(find.textContaining('На сверке'), findsOneWidget);
      expect(
        server.requests.where((r) => r.path.endsWith('/operations')).length,
        lessThanOrEqualTo(2),
      );
      await close(t);
    });
  }

  for (final list in [true, false]) {
    final name = list ? 'Список' : 'Карточка';
    final page = list
        ? const PaymentDocumentsScreen()
        : const CashierDetailScreen(docId: 42);
    testWidgets(
      '$name. Сверка на второй странице и повторная отрисовка без повторных GET',
      (t) async {
        refreshed();
        final item = await add();
        await repo.markSyncing(item.id);
        await open(t, page);
        checkDebt(t, list, 1500);
        expect(find.textContaining('На сверке'), findsNothing);
        expect(find.textContaining('в очереди:'), findsNothing);
        expect(
          find.byKey(const Key('cashier_debt_pending_note')),
          findsNothing,
        );
        t.view.physicalSize = const Size(1240, 970);
        await t.pumpAndSettle();
        expect(
          server.requests
              .where((r) => r.path.endsWith('/operations'))
              .map((r) => r.queryParameters['offset']),
          [0, 1],
        );
        expect(
          server.requests.where((r) => r.path.endsWith('/42/details')),
          hasLength(1),
        );
        await repo.markSynced(item.id);
        await t.pumpAndSettle();
        checkDebt(t, list, 1500);
        await close(t);
      },
    );

    testWidgets('$name. Другой платёж той же суммы не считается повтором', (
      t,
    ) async {
      refreshed(total: 1, unrelated: true);
      await add();
      await open(t, page);
      checkDebt(t, list, 1000);
      await close(t);
    });

    testWidgets(
      '$name. Учитываются только свои строки, платёж без сдачи и без дубля',
      (t) async {
        await cache.ensureOwner(42);
        await add(
          key: 'manual',
          amount: 999,
          payload: {'paid_heating': 300.01, 'paid_water': 199.99},
        );
        final auto = await add(
          key: 'auto',
          amount: 1500,
          type: OutboxOperationType.cashierPayAuto,
          payload: {'total_amount': 1500, 'offline_accepted_cents': 100000},
        );
        await repo.markSyncing(auto.id);
        await add(key: 'known');
        await add(key: 'another', doc: 8);
        await add(key: 'elsewhere', user: 90);
        await add(key: 'other', org: 18);
        await cache.putRecords(OfflineCollections.cashierOperation, [
          const OfflineRecord('1', {
            'id': 1,
            'payment_document_id': 42,
            'client_tx_id': 'known',
          }, parentId: 42),
        ]);
        await open(t, page);
        checkDebt(t, list, 500);
        expect(server.calls.where((r) => r.endsWith('operations')), isEmpty);
        await close(t);
      },
    );

    testWidgets(
      '${list ? "Список" : "Карточка"}. После отказа сумма видна только для сверки',
      (t) async {
        final row = await add();
        final good = await add(
          doc: 43,
          key: 'another',
          amount: 900,
          payload: {'paid_heating': 900},
        );
        server.on(
          'POST',
          '/api/v1/payment-documents/42/pay',
          (_) => const FakeReply(422, {'detail': 'Лицевой счёт закрыт'}),
        );
        server.on(
          'POST',
          '/api/v1/payment-documents/43/pay',
          (_) => const FakeReply(200, {'status': 'ok'}),
        );
        final dio = fakeDio(server);
        addTearDown(dio.close);
        final sync = OutboxSyncService(
          repository: repo,
          dio: dio,
          actorScope: () => owner,
          isServerUnreachable: () => false,
        );
        addTearDown(sync.dispose);
        expect(await t.runAsync(sync.syncNow), 1);
        expect(
          (await repo.getById(row.id))?.status,
          OutboxStatus.failedNeedsReview,
        );
        expect((await repo.getById(good.id))?.status, OutboxStatus.synced);
        await open(t, page);
        checkDebt(t, list, 2000);
        if (list) {
          expect(find.textContaining('На сверке'), findsOneWidget);
          expect(find.textContaining('в очереди:'), findsNothing);
        } else {
          expect(
            find.byKey(const Key('cashier_debt_pending_note')),
            findsNothing,
          );
          expect(find.text('Платёж за отопление'), findsOneWidget);
        }
        expect(find.textContaining('500,00\u00A0₽'), findsWidgets);
        await close(t);
      },
    );
  }
}
