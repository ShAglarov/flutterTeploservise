import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/cashier_detail/cashier_receipt_dialog.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/print_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/money_format.dart';
import 'package:teploservice_flutter/utils/web_print.dart';
import 'package:teploservice_flutter/widgets/auto_dismiss_scaffold_messenger.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';

import 'cohesion_receipt_pdf_text.dart';

const _scope = OutboxActorScope(organizationId: 7, userId: 3);
const _doc = '/payment-documents/42';
const _account = 'Учебный абонент';
const _period = '2026-10-01';
const _snapshots = [
  (paid: 0.0, debt: 1000.0, version: '2026-10-02T10:00:00Z'),
  (paid: 33.33, debt: 966.67, version: '2026-10-02T10:01:00Z'),
  (paid: 156.78, debt: 843.22, version: '2026-10-02T10:02:00Z'),
];
const _payments = [
  (id: 61, payment: 501, group: 'grp-61', amount: 33.33),
  (id: 62, payment: 502, group: 'grp-62', amount: 123.45),
];

enum _Reply { success, lostAfterPosting, recoverFirst, refused }

// Заданные снимки сервера. Ни долги, ни суммы здесь не рассчитываются.
class _Server implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Iterable<RequestOptions> get writes => requests.where(
    (r) => r.method != 'GET' && !r.path.endsWith('/preview-operation'),
  );
  Iterable<RequestOptions> get receipts =>
      requests.where((r) => r.path == '$_doc/receipt-data');
  int snapshot = 0;
  _Reply reply = _Reply.success;
  Completer<void>? hold;
  final keys = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions request,
    Stream<Uint8List>? body,
    Future<void>? cancelFuture,
  ) async {
    requests.add(request);
    ResponseBody json(Object data, [int status = 200]) =>
        ResponseBody.fromString(
          jsonEncode(data),
          status,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
    final path = request.path;
    if (path == '$_doc/pay-auto') {
      await hold?.future;
      if (reply == _Reply.lostAfterPosting) {
        snapshot = 1;
        keys.add(request.data['client_tx_id']);
        throw DioException(
          requestOptions: request,
          type: DioExceptionType.receiveTimeout,
        );
      }
      if (reply == _Reply.recoverFirst) {
        return json({
          'status': 'ok',
          'operation_id': 61,
          'payment_id': 501,
          'tx_group_id': 'grp-61',
          'updated_at': _snapshots[1].version,
        });
      }
      if (reply == _Reply.refused) {
        return json({'detail': 'Лицевой счёт закрыт'}, 422);
      }
      final payment = _payments[snapshot++];
      keys.add(request.data['client_tx_id']);
      return json({
        'status': 'ok',
        'operation_id': payment.id,
        'payment_id': payment.payment,
        'tx_group_id': payment.group,
        'total_paid': payment.amount,
        'updated_at': _snapshots[snapshot].version,
      });
    }
    final state = _snapshots[snapshot];
    final document = {
      'id': 42,
      'account_id': 9,
      'account_number': 'Л-42',
      'fio': _account,
      'period_date': _period,
      'total_paid': state.paid,
      'total_debt_end': state.debt,
      'total_charged': 1000,
      'paid_heating': state.paid,
      'charged_heating': 1000,
      'debt_heating_end': state.debt,
      'updated_at': state.version,
    };
    final operations = [
      for (final (index, payment) in _payments.take(snapshot).indexed)
        {
          'id': payment.id,
          'operation_id': payment.id,
          'doc_id': 42,
          'payment_document_id': 42,
          'payment_id': payment.payment,
          'tx_group_id': payment.group,
          'client_tx_id': keys[index],
          'operation_type': 'payment',
          'operation_label': 'Оплата',
          'kind': 'payment',
          'service': 'heating',
          'service_label': 'Отопление',
          'payment_method': 'cashier',
          'payment_date': '2026-10-02',
          'created_at': _snapshots[index + 1].version,
          'amount': payment.amount,
        },
    ];
    switch (path) {
      case '/payment-documents/':
        return json({
          'items': [document],
          'total': 1,
        });
      case '/payment-documents/statistics':
        return json({});
      case '/payment-documents/locations':
      case '/payment-documents/periods':
      case '/import/xls-details/9':
        return json([]);
      case '$_doc/details':
        return json({
          ...document,
          'is_latest_period': true,
          'document_status': 'debt',
          'services': [
            {
              'key': 'heating',
              'label': 'Отопление',
              'charged': 1000,
              'paid': state.paid,
              'debt_end': state.debt,
            },
          ],
          'totals': {
            'debt_end': state.debt,
            'paid': state.paid,
            'charged': 1000,
          },
          'ledger': [
            for (final op in operations)
              {...op, 'amount': -(op['amount'] as num)},
          ],
        });
      case '$_doc/operations':
        return json({'doc_id': 42, 'operations': operations.reversed.toList()});
      case '$_doc/preview-operation':
        return json({
          'doc_id': 42,
          'operation': request.data['operation'],
          'can_apply': true,
        });
      case '/finance/receipts/sources':
        return json({
          'enabled': true,
          'shifts': [
            {'id': 12, 'account_id': 7, 'name': 'Учебная касса'},
          ],
          'banks': [],
        });
      case '$_doc/receipt-data':
        final single = request.queryParameters['tx_group_id'] == 'grp-62';
        return json({
          'doc_id': 42,
          'period_label': 'Октябрь 2026',
          'receipt_scope': single ? 'operation' : 'document',
          'receipt_number': single ? 'Ч-42-62' : 'Ч-42',
          if (single) ...{'payment_id': 502, 'tx_group_id': 'grp-62'},
          'total_paid': single ? 123.45 : state.paid,
          'document_total_paid': state.paid,
          'total_debt': state.debt,
          'services': [
            {
              'key': 'heating',
              'label': 'Отопление',
              'paid': single ? 123.45 : state.paid,
            },
          ],
        });
      case '/finance/receipts/payments/502':
        return json({
          'id': 502,
          'amount_cents': 12345,
          'payment_document_id': 42,
          'account_number': 'Л-42',
          'status': 'posted',
          'method': 'cashier',
          'channel': 'auto',
          'shift_id': 12,
          'entry_id': 902,
          'tx_group_id': 'grp-62',
          'operation_id': 62,
          'payment_date': '2026-10-02',
        });
      case '/finance/journal/entries/902':
        return json({
          'id': 902,
          'account_id': 7,
          'account_name': 'Учебная касса',
          'category': 'Оплата ЖКУ',
          'source': 'cashier',
          'kind': 'income',
          'status': 'posted',
          'method': 'cashier',
          'created_at': '2026-10-02T10:02:00Z',
          'occurred_on': '2026-10-02',
          'delta_cents': 12345,
          'balance_before_cents': 3333,
          'balance_after_cents': 15678,
          'details': {'payment_document_id': 42, 'account_number': 'Л-42'},
        });
      default:
        return json({'detail': 'Учебный маршрут не задан'}, 404);
    }
  }

  @override
  void close({bool force = false}) {}
}

Finder _key(String id) => find.byKey(Key(id));

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

// Барьер даёт повтору забрать запись между последней проверкой диалога
// и транзакцией. Сама проверка статуса и число удалённых строк — из Drift.
class _DeleteBarrier extends OfflineOutboxRepository {
  _DeleteBarrier(super.db);
  final started = Completer<void>();
  final proceed = Completer<void>();
  int? removed;
  @override
  Future<int> deleteItem(
    int id, {
    OfflineOutboxDb? expected,
    bool Function()? stillCurrent,
  }) async {
    started.complete();
    await proceed.future;
    final count = await super.deleteItem(
      id,
      expected: expected,
      stillCurrent: stillCurrent,
    );
    removed = count;
    return count;
  }
}

class _Flow {
  final server = _Server();
  final printed = <List<int>>[];
  final saved = <List<int>>[];
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  late final repo = _DeleteBarrier(db);
  late final OutboxSyncService sync;
  late final ProviderContainer container;
  bool offline = false;

  Future<void> start(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1440, 1080);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(db.close);
    final cache = OfflineCacheStore(db, organizationId: 7);
    await cache.ensureOwner(3);
    final dio = Dio(BaseOptions(baseUrl: 'https://test.local/api/v1'))
      ..httpClientAdapter = server;
    dio.interceptors.add(OfflineCacheInterceptor(() => cache, () => offline));
    addTearDown(dio.close);
    final api = FinanceApi(dio);
    addTearDown(api.close);
    sync = OutboxSyncService(
      repository: repo,
      dio: dio,
      actorScope: () => _scope,
      isServerUnreachable: () => offline,
    );
    addTearDown(sync.dispose);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          offlineCacheStoreProvider.overrideWithValue(cache),
          offlineOutboxRepositoryProvider.overrideWithValue(repo),
          outboxActorScopeProvider.overrideWithValue(_scope),
          outboxSyncServiceProvider.overrideWithValue(sync),
          currentOrganizationProvider.overrideWithBuild((_, _) => 7),
          currentOrganizationFunctionProvider.overrideWithBuild(
            (_, _) => OrganizationFunction.uk,
          ),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              isLoaded: true,
              permissions: {
                PermissionKey.accountRead: true,
                PermissionKey.accountCreate: true,
                PermissionKey.financeCashier: true,
                PermissionKey.financeRead: true,
              },
            ),
          ),
          dioProvider.overrideWithValue(dio),
          financeApiProvider.overrideWithValue(api),
          isOfflineProvider.overrideWith((_) => offline),
          canReadOfflineProvider.overrideWithValue(true),
          canEditOfflineProvider.overrideWithValue(true),
          serverReachabilityProvider.overrideWith(
            () => ServerReachabilityNotifier(() async => true),
          ),
          syncActivityProvider.overrideWith((_) => const Stream.empty()),
          printServiceProvider.overrideWithValue(
            PrintService(
              isWebOverride: true,
              isDesktopOverride: false,
              webPrinter: ({required bytes, required fileName}) async {
                printed.add(bytes);
                return WebPrintOutcome.printed;
              },
            ),
          ),
          receiptPdfExporterProvider.overrideWithValue(({
            required bytes,
            required fileName,
            mimeType,
            subject,
          }) async {
            saved.add(bytes);
            return fileName;
          }),
        ],
        child: MaterialApp(
          home: const PaymentDocumentsScreen(),
          onGenerateRoute: financeRoute,
          builder: (_, child) =>
              AutoDismissScaffoldMessenger(session: _scope, child: child!),
        ),
      ),
    );
    await t.pumpAndSettle();
    container = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
    expect(
      find.descendant(
        of: find.byType(IosStatusPill),
        matching: find.text(formatRubForUi(1000)),
      ),
      findsOneWidget,
    );
    await _tap(t, find.text(_account));
    debt(t, 1000);
  }

  void debt(WidgetTester t, double value) {
    expect(
      t.widget<Text>(_key('cashier_debt_badge_amount')).data,
      formatRubForUi(value, trimZeroCents: true),
    );
  }

  Future<void> pay(WidgetTester t, String amount, {bool twice = false}) async {
    final field = _key('cashier_smart_amount_field');
    await t.ensureVisible(field);
    await t.enterText(field, amount);
    await t.pump(const Duration(milliseconds: 350));
    final submit = _key('cashier_sheet_submit_btn');
    await t.ensureVisible(submit);
    await t.pumpAndSettle();
    await t.tap(submit);
    if (twice) await t.tap(submit);
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
  }

  Future<void> setOffline(WidgetTester t, bool value) async {
    offline = value;
    container.invalidate(isOfflineProvider);
    await t.pumpAndSettle();
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(Duration.zero);
    expect(t.takeException(), isNull);
  }
}

Future<void> _closeReceipt(WidgetTester t) async {
  await _tap(
    t,
    find
        .descendant(
          of: find.byType(CashierReceiptDialog),
          matching: find.byIcon(Icons.close_rounded),
        )
        .first,
  );
}

void main() {
  testWidgets('F05. Два приёма в одной кассе и чек только второй операции', (
    t,
  ) async {
    final f = _Flow();
    try {
      await f.start(t);
      final server = f.server;
      server.hold = Completer<void>();
      await f.pay(t, '33,33', twice: true);
      expect(server.writes, hasLength(1));
      final first = server.writes.single;
      expect(first.data['total_amount'], 33.33);
      expect(first.data['shift_id'], 12);
      expect(first.headers['Idempotency-Key'], first.data['client_tx_id']);
      final queued = await f.db.select(f.db.offlineOutbox).getSingle();
      expect(queued.status, OutboxStatus.syncing);
      expect(queued.idempotencyKey, first.data['client_tx_id']);
      expect(
        t
            .widget<TextButton>(_key('cancel_pending_outbox_${queued.id}'))
            .onPressed,
        isNull,
      );
      expect(
        t
            .widget<ButtonStyleButton>(_key('cashier_panel_receipt_btn'))
            .onPressed,
        isNull,
      );
      expect(await f.sync.syncNow(), 0);
      // В ожидании доступна только локальная сводка с заметной отметкой.
      await t.tap(_key('cashier_appbar_receipt_btn'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(CashierReceiptDialog), findsOneWidget);
      expect(find.textContaining('33,33'), findsWidgets);
      expect(server.receipts, isEmpty);
      await t.tap(_key('receipt_print_btn'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(readReceiptPdfText(f.printed.single), contains('ПРИНЯТООФЛАЙН'));
      expect(readReceiptPdfText(f.printed.single), contains('33,33'));
      Navigator.of(t.element(find.byType(CashierReceiptDialog))).pop();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(server.writes, hasLength(1));
      server.hold!.complete();
      await t.pumpAndSettle();
      f.debt(t, 966.67);
      await t.pump(const Duration(seconds: 7));
      await t.pumpAndSettle();
      expect(find.byType(SnackBarAction), findsNothing);
      await f.pay(t, '123,45');
      await t.pumpAndSettle();
      expect(server.writes, hasLength(2));
      final second = server.writes.last;
      expect(second.data['total_amount'], 123.45);
      expect(second.data['offline_accepted_cents'], 12345);
      expect(second.data['shift_id'], 12);
      expect(second.headers['If-Unmodified-Since'], _snapshots[1].version);
      expect(second.data['client_tx_id'], isNotEmpty);
      expect(second.data['client_tx_id'], isNot(first.data['client_tx_id']));
      expect(second.headers['Idempotency-Key'], second.data['client_tx_id']);
      f.debt(t, 843.22);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining('123,45'),
        ),
        findsOneWidget,
      );
      // После двух оплат в локальной карточке есть весь месяц, но копии
      // выбранной операции пока нет.
      await f.setOffline(t, true);
      await _tap(t, find.widgetWithText(SnackBarAction, 'Чек'));
      expect(
        find.textContaining('Чек выбранной оплаты недоступен'),
        findsOneWidget,
      );
      expect(find.text('Открыть чек за весь месяц'), findsOneWidget);
      for (final key in ['receipt_print_btn', 'receipt_save_pdf_btn']) {
        expect(t.widget<ButtonStyleButton>(_key(key)).onPressed, isNull);
      }
      expect(f.printed, hasLength(1));
      expect(f.saved, isEmpty);
      expect(server.receipts, isEmpty);
      await f.setOffline(t, false);
      expect(
        find.textContaining('Чек выбранной оплаты недоступен'),
        findsNothing,
      );
      expect(server.receipts.single.queryParameters, {
        'tx_group_id': 'grp-62',
        'operation_id': 62,
      });
      expect(find.textContaining('123,45'), findsWidgets);
      await _tap(t, _key('receipt_print_btn'));
      await _tap(t, _key('receipt_save_pdf_btn'));
      expect(f.printed, hasLength(2));
      for (final bytes in [f.printed.last, f.saved.single]) {
        final text = readReceiptPdfText(bytes);
        expect(text, contains('123,45'));
        expect(text, isNot(contains('156,78')));
        expect(text, isNot(contains('33,33')));
        expect(text, isNot(contains('ПРИНЯТООФЛАЙН')));
      }
      await _tap(t, _key('finance_payment_502'));
      expect(find.text('Лицевой счёт Л-42'), findsOneWidget);
      expect(find.textContaining('123,45'), findsWidgets);
      expect(
        server.requests.where(
          (r) => r.path == '/finance/receipts/payments/502',
        ),
        hasLength(1),
      );
      await _tap(t, find.text('Движение № 902'));
      expect(find.text('Операция № 902'), findsOneWidget);
      expect(find.textContaining('+123,45'), findsWidgets);
      expect(
        server.requests.where((r) => r.path == '/finance/journal/entries/902'),
        hasLength(1),
      );
      await t.pageBack();
      await t.pumpAndSettle();
      await _tap(t, find.text('Открыть чек'));
      expect(server.receipts, hasLength(2));
      expect(server.receipts.last.queryParameters, {
        'tx_group_id': 'grp-62',
        'operation_id': 62,
      });
      expect(find.textContaining('123,45'), findsWidgets);
      await _closeReceipt(t);
      await t.pageBack();
      await t.pumpAndSettle();
      await _closeReceipt(t);
      await _tap(t, _key('history_tab_journal'));
      expect(_key('journal_receipt_btn_61'), findsOneWidget);
      expect(_key('journal_receipt_btn_62'), findsOneWidget);
      for (final (id, amount, payment) in [
        (61, 33.33, 501),
        (62, 123.45, 502),
      ]) {
        final card = _key('journal_operation_$id');
        expect(
          find.descendant(
            of: card,
            matching: find.text(formatRubForUi(amount)),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: _key('finance_payment_$payment')),
          findsOneWidget,
        );
      }
      // Тот же самый чек теперь доступен из локального кэша по обоим ключам.
      await f.setOffline(t, true);
      final downloads = server.receipts.length;
      await _tap(t, _key('journal_receipt_btn_62'));
      expect(find.textContaining('123,45'), findsWidgets);
      expect(find.textContaining('ОФЛАЙН-КОПИЯ'), findsWidgets);
      await _tap(t, _key('receipt_save_pdf_btn'));
      final cached = readReceiptPdfText(f.saved.last);
      expect(f.saved, hasLength(2));
      expect(cached, contains('ОФЛАЙН-КОПИЯ'));
      expect(cached, contains('123,45'));
      expect(cached, isNot(contains('156,78')));
      await _closeReceipt(t);
      await _tap(t, _key('journal_receipt_btn_61'));
      expect(
        find.textContaining('Чек выбранной оплаты недоступен'),
        findsOneWidget,
      );
      await _tap(t, find.text('Открыть чек за весь месяц'));
      await _tap(t, _key('receipt_save_pdf_btn'));
      expect(f.saved, hasLength(3));
      expect(readReceiptPdfText(f.saved.last), contains('156,78'));
      expect(server.receipts, hasLength(downloads));
      await _closeReceipt(t);
      await f.setOffline(t, false);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(IosStatusPill),
          matching: find.text(formatRubForUi(843.22)),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('156,78'), findsWidgets);
      expect(server.writes, hasLength(2));
      final rows = await f.db.select(f.db.offlineOutbox).get();
      expect(rows, hasLength(2));
      expect(
        rows.map((r) => r.idempotencyKey),
        unorderedEquals([
          first.data['client_tx_id'],
          second.data['client_tx_id'],
        ]),
      );
      for (final row in rows) {
        expect(row.status, OutboxStatus.synced);
        expect(row.docId, 42);
        expect(row.organizationId, 7);
        expect(row.userId, 3);
      }
    } finally {
      await f.end(t);
    }
  });
  testWidgets(
    'F05. Обрыв после приёма, повтор, гонка отмены и 422 после восстановления',
    (t) async {
      final f = _Flow();
      final server = f.server;
      try {
        await f.start(t);
        server.reply = _Reply.lostAfterPosting;
        await f.pay(t, '33,33');
        await t.pumpAndSettle();
        final first = server.writes.single;
        final queued = await f.db.select(f.db.offlineOutbox).getSingle();
        expect(queued.status, OutboxStatus.pending);
        expect(queued.idempotencyKey, first.data['client_tx_id']);
        expect(queued.amount, 33.33);
        expect(find.textContaining('Ожидает синхронизации'), findsWidgets);
        // В свежем ПД уже есть первая операция, ответ ещё не подтверждён.
        f.debt(t, 966.67);
        expect(
          find.byKey(const Key('cashier_debt_pending_note')),
          findsNothing,
        );
        server.reply = _Reply.recoverFirst;
        final resend = f.sync.syncNow();
        await t.pumpAndSettle();
        expect(server.writes, hasLength(2));
        expect(await resend, 1);
        expect(await f.sync.syncNow(), 0);
        expect(server.writes, hasLength(2));
        final replay = server.writes.last;
        expect(replay.headers['Idempotency-Key'], queued.idempotencyKey);
        expect(replay.headers['If-Unmodified-Since'], _snapshots.first.version);
        expect(replay.headers['X-Offline-Write'], '1');
        expect(replay.data, first.data);
        expect((await f.repo.getById(queued.id))!.status, OutboxStatus.synced);
        f.debt(t, 966.67);

        await f.setOffline(t, true);
        await f.pay(t, '123,45');
        await t.pumpAndSettle();
        expect(server.writes, hasLength(2));
        final local = (await f.repo.getDuePending(
          organizationId: 7,
          userId: 3,
          ignoreSchedule: true,
        )).single;
        expect(local.amount, 123.45);
        expect(local.idempotencyKey, isNot(queued.idempotencyKey));
        f.debt(t, 843.22);
        await _tap(t, _key('cancel_pending_outbox_${local.id}'));
        final confirm = _key('confirm_cancel_local_outbox_btn');
        expect(t.widget<FilledButton>(confirm).onPressed, isNull);
        await _tap(t, find.byType(Checkbox));
        expect(t.widget<FilledButton>(confirm).onPressed, isNotNull);
        await _tap(t, confirm);
        expect(f.repo.started.isCompleted, isTrue);

        await f.setOffline(t, false);
        server.hold = Completer<void>();
        server.reply = _Reply.refused;
        final sending = f.sync.syncNow();
        await t.pump();
        await t.pump(const Duration(milliseconds: 200));
        expect(server.writes, hasLength(3));
        final attempt = server.writes.last;
        expect(attempt.headers['Idempotency-Key'], local.idempotencyKey);
        expect(attempt.data['client_tx_id'], local.idempotencyKey);
        expect(attempt.data['offline_accepted_cents'], 12345);
        expect(attempt.data['shift_id'], 12);
        expect((await f.repo.getById(local.id))!.status, OutboxStatus.syncing);
        f.repo.proceed.complete();
        await t.pumpAndSettle();
        expect(f.repo.removed, 0);
        expect(find.textContaining('Запись не удалена'), findsOneWidget);
        expect(find.textContaining('Платёж удалён'), findsNothing);
        expect(
          t
              .widget<TextButton>(_key('cancel_pending_outbox_${local.id}'))
              .onPressed,
          isNull,
        );
        await t.ensureVisible(_key('doc_pending_outbox_card'));
        await t.pumpAndSettle();
        await t.tap(_key('doc_pending_outbox_card'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        expect(find.text('Центр синхронизации'), findsOneWidget);
        final sendAll = _key('sync_center_send_all_btn');
        expect(t.widget<ButtonStyleButton>(sendAll).onPressed, isNull);
        expect(
          t
              .widget<ButtonStyleButton>(_key('outbox_delete_${local.id}'))
              .onPressed,
          isNull,
        );
        expect(_key('outbox_retry_${local.id}'), findsNothing);
        Navigator.of(t.element(sendAll)).pop();
        await t.pumpAndSettle();
        expect(await f.sync.syncNow(), 0);
        expect(server.writes, hasLength(3));
        server.hold!.complete();
        await t.pumpAndSettle();
        expect(await sending, 0);
        final rejected = (await f.repo.getById(local.id))!;
        expect(rejected.status, OutboxStatus.failedNeedsReview);
        expect(rejected.idempotencyKey, local.idempotencyKey);
        expect(rejected.amount, 123.45);
        expect(rejected.lastErrorRu, contains('Лицевой счёт закрыт'));
        expect(await f.sync.syncNow(), 0);
        await t.pumpAndSettle();
        f.debt(t, 966.67);
        expect(find.textContaining('На сверке · 123,45'), findsOneWidget);
        expect(_key('cashier_debt_pending_note'), findsNothing);
        await _tap(t, _key('doc_pending_outbox_card'));
        expect(find.textContaining('Лицевой счёт закрыт'), findsOneWidget);
        expect(_key('outbox_retry_${local.id}'), findsOneWidget);
        Navigator.of(t.element(_key('sync_center_send_all_btn'))).pop();
        await t.pumpAndSettle();
        await _tap(t, _key('history_tab_journal'));
        expect(_key('journal_receipt_btn_61'), findsOneWidget);
        expect(_key('journal_receipt_btn_62'), findsNothing);
        await t.pageBack();
        await t.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(IosStatusPill),
            matching: find.text(formatRubForUi(966.67)),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('На сверке · 123,45'), findsOneWidget);
        expect(find.textContaining('33,33'), findsWidgets);
        expect(find.textContaining('156,78'), findsNothing);
        expect(server.writes, hasLength(3));
        expect(server.writes.every((r) => r.path == '$_doc/pay-auto'), isTrue);
      } finally {
        await f.end(t);
      }
    },
  );
}
