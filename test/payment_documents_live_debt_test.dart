import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/models/cashier_attribution.dart';
import 'package:teploservice_flutter/models/cashier_outbox.dart';
import 'package:teploservice_flutter/providers/cashier_outbox_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/cashier_detail_screen.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';

import 'finance_journal_sync_support.dart';
import 'offline/fake_adapter.dart';
import 'support/action_rights.dart';

const _pd = '/payment-documents/';
const _details = '/payment-documents/77/details';
const _stats = '/payment-documents/statistics';

class _Client {
  final requests = <RequestOptions>[];
  final bus = RealtimeEventBus();
  final sync = JournalTestSync();
  final rights = ActionRights({
    PermissionKey.accountRead,
    PermissionKey.financeRead,
  });
  final gates = <String, Completer<void>>{};
  int version = 1;
  int returnedDoc = 77;
  bool cached = false;
  bool failure = false;
  bool matched = true;
  bool waitingForBalance = false;
  bool empty = false;
  bool failStats = false;

  Completer<void> hold(String path) => gates[path] = Completer<void>();
  int count(String path) => requests.where((r) => r.path == path).length;
  String debt(WidgetTester t) =>
      t.widget<Text>(find.byKey(const Key('cashier_debt_badge_amount'))).data!;

  Object response(RequestOptions req) {
    final query = req.queryParameters;
    final search = query['search'] ?? 'А';
    final matchedPaid = search == 'Б'
        ? 21.67
        : search == 'В'
        ? 13.82
        : 74.41;
    final debt = 1000 - 100 * version;
    final fields = {'charged': 1000, 'paid': 100 * version, 'debt_end': debt};
    final month = '2027-01-01';
    if (empty && req.path == _pd) return {'items': [], 'total': 0};
    if (empty && req.path == _stats) return {'total_paid': 0, 'total_debt': 0};
    return switch (req.path) {
      _details => {
        'id': returnedDoc,
        'account_id': 10,
        'account_number': 'ЛС-77',
        'period_date': month,
        'updated_at': '2027-01-01T04:30:0$version.000Z',
        'document_status': 'debt',
        'is_latest_period': true,
        'services': [
          {'key': 'heating', 'label': 'Отопление', ...fields},
        ],
        'totals': fields,
      },
      '/payment-documents/77/operations' => {'operations': []},
      '/payment-documents/cashier-filters' => {
        'cashiers': [
          {'id': 8, 'name': 'Кассир 8'},
          {'id': 9, 'name': 'Кассир 9'},
        ],
        'cash_accounts': [
          {'id': 11, 'name': 'Учебная касса'},
        ],
      },
      '/payment-documents/periods' => [month],
      '/payment-documents/locations' || '/import/xls-details/10' => [],
      _pd => {
        'items': [
          {
            'id': 77,
            'account_id': 10,
            'account_number': 'ЛС-$search',
            'fio': 'Абонент $search',
            'period_date': month,
            'total_charged': 1000,
            'total_paid': 100 * version,
            'total_debt_end': debt,
            'matched_paid': matchedPaid,
          },
        ],
        'total': 1,
      },
      _stats => {
        'total_paid': 100 * version,
        'matched_paid': matchedPaid,
        'total_debt': debt,
        'total_charged': 1000,
        'debtors_count': 1,
      },
      _ => <String, dynamic>{},
    };
  }

  Future<void> start(
    WidgetTester t, {
    bool list = false,
    double width = 1280,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 1024);
    addTearDown(t.view.reset);
    addTearDown(bus.dispose);
    addTearDown(sync.dispose);
    final dio = fakeDio(FakeAdapter());
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          requests.add(request);
          final reply = response(request);
          final fromCache = cached;
          final fail = failure;
          final statsError = failStats && request.path == _stats;
          final confirmed = matched;
          final wait = gates.remove(request.path);
          if (wait != null) await wait.future;
          if (statsError || (fail && request.path == _details)) {
            handler.reject(
              DioException(
                requestOptions: request,
                type: DioExceptionType.receiveTimeout,
              ),
            );
            return;
          }
          handler.resolve(
            Response(
              requestOptions: request,
              data: reply,
              statusCode: 200,
              extra: {if (fromCache) offlineCacheExtraKey: true},
              headers: Headers.fromMap({
                if (confirmed)
                  CashierAttribution.header: [
                    CashierAttribution.signature(request.queryParameters),
                  ],
              }),
            ),
          );
        },
      ),
    );
    final api = FinanceApi(dio);
    bindFinanceSync(api, sync);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          permissionStateProvider.overrideWith(() => rights),
          financeApiProvider.overrideWithValue(api),
          realtimeEventBusProvider.overrideWithValue(bus),
          cashierOutboxProvider.overrideWith(
            (_, _) => CashierOutbox(waitingForBalance: waitingForBalance),
          ),
          outboxActorScopeProvider.overrideWithValue(
            const OutboxActorScope(organizationId: 1, userId: 2),
          ),
          outboxSummaryProvider.overrideWith(
            (_) => Stream.value(const OutboxSummary()),
          ),
          outboxActiveItemsProvider.overrideWith((_) => Stream.value(const [])),
          outboxDocItemsProvider(
            77,
          ).overrideWith((_) => Stream.value(const [])),
          outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
          serverReachabilityProvider.overrideWithBuild(
            (_, _) => ServerReachability.reachable,
          ),
          isOfflineProvider.overrideWithValue(false),
          canEditOfflineProvider.overrideWithValue(false),
        ],
        child: MaterialApp(
          home: list
              ? const PaymentDocumentsScreen()
              : const CashierDetailScreen(docId: 77),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  void event({
    int id = 77,
    String type = 'payment_document',
    bool point = true,
  }) {
    bus.publish(
      RealtimeDomainEvent.fromActionMap({
        'entity_type': type,
        'entity_id': id,
        'action_type': 'reload',
        'affected_ids': [id],
        if (point) 'changes': {'point_reload': true},
      }),
    );
  }

  Future<void> selectCashier(WidgetTester t, {bool desk = true}) async {
    final filter = find.byKey(const Key('cashier_filter'));
    await t.ensureVisible(filter);
    await t.tap(filter);
    await t.pumpAndSettle();
    for (final text in ['Кассир 8', if (desk) 'Учебная касса', 'Применить']) {
      final item = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(text),
      );
      await t.ensureVisible(item);
      await t.tap(item);
      await t.pumpAndSettle();
    }
  }

  Future<void> search(WidgetTester t, String value) async {
    await t.enterText(
      find.descendant(
        of: find.byType(IosSearchBar),
        matching: find.byType(TextField),
      ),
      value,
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 410));
    await t.pump(Duration.zero);
  }
}

Future<void> _turn(WidgetTester t) async {
  await t.pump(Duration.zero);
  await t.pump(const Duration(milliseconds: 100));
  await t.pump(Duration.zero);
}

void main() {
  for (final desk in [false, true]) {
    testWidgets('ПД. Старые итоги скрыты до конца повторной сверки, фильтр=$desk', (t) async {
      final c = _Client();
      await c.start(t, list: true);
      if (desk) await c.selectCashier(t);
      final updating = find.text('Обновляем итоги…');
      final count = c.count(_stats);
      c.version = 2;
      final old = c.hold(_stats);
      c.event();
      await _turn(t);
      expect(updating, findsOneWidget);
      final page = c.hold(_pd);
      c.version = 3;
      c.event(type: 'cashier_operation', id: 80);
      await _turn(t);
      old.complete();
      await _turn(t);
      expect(updating, findsOneWidget);
      final fresh = c.hold(_stats);
      page.complete();
      await _turn(t);
      expect(updating, findsOneWidget);
      fresh.complete();
      await t.pumpAndSettle();
      expect(updating, findsNothing);
      expect(c.count(_stats), count + 2);
      expect(
        find.descendant(
          of: find.ancestor(of: find.text('Общий долг'), matching: find.byType(IosGlassCard)),
          matching: find.text('700,00\u00a0₽'),
        ),
        findsOneWidget,
      );
    });
  }

  for (final failNewStats in [false, true]) {
    testWidgets(
      'ПД. Первая строка поиска не ждёт старые итоги, ошибка новой сводки=$failNewStats',
      (t) async {
        final c = _Client()..empty = true;
        await c.start(t, list: true);
        final old = c.hold(_stats);
        await c.search(t, '77');
        await _turn(t);
        expect(c.gates, isEmpty);
        final lists = c.count(_pd);
        final stats = c.count(_stats);
        c.empty = false;
        c.failStats = failNewStats;
        c.event();
        await _turn(t);
        expect(c.count(_pd), lists + 1);
        final page = c.requests.lastWhere((r) => r.path == _pd);
        expect(page.queryParameters['search'], '77');
        expect(page.extra[offlineBypassExtraKey], isTrue);
        expect(find.text('Абонент 77'), findsOneWidget);
        expect(c.count(_stats), stats + 1);
        old.complete();
        await t.pump(const Duration(seconds: 3));
        await t.pumpAndSettle();
        expect(c.count(_pd), lists + 1);
        expect(
          find.text('Начислено'),
          failNewStats ? findsNothing : findsOneWidget,
        );
        if (!failNewStats) {
          expect(
            find.descendant(
              of: find.ancestor(
                of: find.text('Общий долг'),
                matching: find.byType(IosGlassCard),
              ),
              matching: find.text('900,00\u00a0₽'),
            ),
            findsOneWidget,
          );
        }
        expect(find.text('Обновляем итоги…'), findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets('ПД. Поток чужих изменений не множит отложенные сводки', (
    t,
  ) async {
    final c = _Client()..empty = true;
    await c.start(t, list: true);
    final old = c.hold(_stats);
    await c.search(t, '77');
    await _turn(t);
    final lists = c.count(_pd);
    final next = c.hold(_stats);
    c.event(id: 88);
    await _turn(t);
    expect(c.count(_pd), lists + 1);
    for (var i = 0; i < 10; i++) {
      c.event(id: 100 + i);
      await _turn(t);
    }
    expect(c.count(_pd), lists + 1);
    old.complete();
    await _turn(t);
    expect(c.count(_pd), lists + 1);
    c.empty = false;
    next.complete();
    await t.pumpAndSettle();
    expect(c.count(_pd), lists + 2);
    expect(find.text('Абонент 77'), findsOneWidget);
  });

  testWidgets('ПД. Сигнал во время поиска опережает сводку пустой страницы', (
    t,
  ) async {
    final c = _Client()..empty = true;
    await c.start(t, list: true);
    final old = c.hold(_pd);
    await c.search(t, '77');
    await _turn(t);
    final lists = c.count(_pd);
    final stats = c.count(_stats);
    c.empty = false;
    c.event();
    await _turn(t);
    expect(c.count(_pd), lists);
    old.complete();
    await _turn(t);
    expect(c.count(_pd), lists + 1);
    expect(c.count(_stats), stats + 1);
    expect(find.text('Абонент 77'), findsOneWidget);
  });

  testWidgets(
    'ПД. До ответа карточка показывает проверку, после ответа виден новый долг',
    (t) async {
      final c = _Client();
      await c.start(t);
      expect(c.debt(t), '900\u00a0₽');
      final wait = c.hold(_details);
      c.version = 2;
      c.event();
      await _turn(t);
      expect(c.count(_details), 2);
      await t.pump(const Duration(seconds: 18));
      expect(c.debt(t), '900\u00a0₽');
      expect(find.text('Обновлено'), findsNothing);
      expect(find.text('Проверяем…'), findsOneWidget);
      wait.complete();
      await _turn(t);
      expect(c.debt(t), '800\u00a0₽');
      expect(find.text('Обновлено'), findsOneWidget);
    },
  );

  testWidgets(
    'ПД. На телефоне при сверке принятой оплаты ошибка появляется только после отказа',
    (t) async {
      final c = _Client()..waitingForBalance = true;
      await c.start(t, width: 390);
      final wait = c.hold(_details);
      c.failure = true;
      c.event();
      await _turn(t);
      const alert = 'Остаток требует сверки. Обновите документ.';
      expect(find.text(alert), findsNothing);
      expect(find.text('Проверяем изменения документа…'), findsOneWidget);
      wait.complete();
      await _turn(t);
      expect(find.text(alert), findsOneWidget);
    },
  );

  testWidgets(
    'ПД. Касса ожидает сверку без повторного запуска, после ошибки доступен повтор',
    (t) async {
      final c = _Client()..waitingForBalance = true;
      c.rights.initial.add(PermissionKey.accountCreate);
      await c.start(t);
      final wait = c.hold(_details);
      c.failure = true;
      c.event();
      await _turn(t);
      final retry = find.text('Документ изменился. Повторить загрузку');
      expect(retry, findsNothing);
      expect(find.byKey(const Key('cashier_refreshing')), findsOneWidget);
      wait.complete();
      await _turn(t);
      expect(find.byKey(const Key('cashier_refreshing')), findsNothing);
      expect(retry, findsOneWidget);
    },
  );

  for (final reason in ['cache', 'error', 'older', 'wrong document']) {
    testWidgets(
      'ПД. Сомнительный ответ не подтверждает прежний долг, $reason',
      (t) async {
        final c = _Client()..version = 3;
        await c.start(t);
        expect(c.debt(t), '700\u00a0₽');
        c.version = reason == 'older' ? 2 : 4;
        c.returnedDoc = reason == 'wrong document' ? 78 : 77;
        c.failure = reason == 'error';
        c.cached = reason == 'cache';
        c.event();
        await _turn(t);
        expect(c.debt(t), '700\u00a0₽');
        expect(find.text('Обновлено'), findsNothing);
        expect(find.text('Нет свежих данных'), findsOneWidget);
        c.version = 4;
        c.cached = c.failure = false;
        c.returnedDoc = 77;
        c.event();
        await _turn(t);
        expect(c.debt(t), '600\u00a0₽');
        expect(find.text('Обновлено'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'ПД. Посторонний point_reload не заставляет ждать другой документ и ЛС',
    (t) async {
      final c = _Client();
      await c.start(t);
      c.version = 2;
      final wait = c.hold(_details);
      c.event();
      await _turn(t);
      final foreign = c.hold(_details);
      c.event(id: 83);
      c.event(type: 'account', id: 340);
      await _turn(t);
      wait.complete();
      await _turn(t);
      expect(c.debt(t), '800\u00a0₽');
      expect(c.count(_details), 2);
      foreign.complete();
      c.version = 3;
      c.event(type: 'account', id: 10);
      await _turn(t);
      expect(c.debt(t), '700\u00a0₽');
      c.version = 4;
      c.event(id: 83, point: false);
      await _turn(t);
      expect(c.debt(t), '600\u00a0₽');
    },
  );

  testWidgets(
    'ПД. Поздний GET не меняет обновлённый остаток и не восстанавливает отозванный доступ',
    (t) async {
      final c = _Client();
      await c.start(t, width: 390);
      final late = c.hold(_details);
      c.version = 2;
      c.event();
      await _turn(t);
      c.version = 3;
      c.event();
      await _turn(t);
      expect(c.debt(t), '700\u00a0₽');
      late.complete();
      await _turn(t);
      expect(c.debt(t), '700\u00a0₽');
      final blocked = c.hold(_details);
      c.event();
      await _turn(t);
      c.rights.change({});
      blocked.complete();
      await _turn(t);
      expect(find.byKey(const Key('cashier_debt_badge_amount')), findsNothing);
      expect(find.text('Нет доступа к платёжному документу.'), findsOneWidget);
    },
  );

  for (final desk in [false, true]) {
    testWidgets(
      'ПД. Поиск при фильтре кассира не выдаёт итог прошлого ЛС за новый, касса=$desk',
      (t) async {
        final c = _Client();
        await c.start(t, list: true);
        await c.selectCashier(t, desk: desk);
        Finder amount(String amount) =>
            find.textContaining(amount, findRichText: true);
        expect(amount('74,41'), findsWidgets);
        final late = c.hold(_pd);
        await c.search(t, 'Б');
        final search = c.requests.lastWhere((r) => r.path == _pd);
        expect(search.queryParameters['search'], 'Б');
        expect(search.queryParameters['cashier_id'], 8);
        expect(search.queryParameters['cash_account_id'], desk ? 11 : null);
        expect(amount('74,41').hitTestable(), findsNothing);
        await c.search(t, 'В');
        await t.pumpAndSettle();
        expect(amount('13,82'), findsWidgets);
        late.complete();
        await t.pumpAndSettle();
        expect(amount('21,67'), findsNothing);
        expect(amount('13,82'), findsWidgets);
        final q = c.requests.lastWhere((r) => r.path == _stats).queryParameters;
        expect(q['search'], 'В');
        expect(q['cashier_id'], 8);
        expect(q['cash_account_id'], desk ? 11 : null);
      },
    );
  }
  testWidgets(
    'ПД. Старые итоги после нового поиска, уведомления и очистки не возвращаются',
    (t) async {
      final c = _Client();
      await c.start(t, list: true);
      await c.selectCashier(t);
      final oldStats = c.hold(_stats);
      await c.search(t, 'Б');
      await _turn(t);
      expect(c.gates, isEmpty);
      await c.search(t, ' В ');
      await t.pumpAndSettle();
      oldStats.complete();
      await _turn(t);
      expect(find.textContaining('13,82', findRichText: true), findsWidgets);
      expect(find.textContaining('21,67', findRichText: true), findsNothing);
      final before = c.count(_pd);
      c.sync.changed();
      c.event(type: 'cashier_operation', id: 123);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(c.count(_pd), before + 1);
      for (final path in [_pd, _stats]) {
        final q = c.requests.lastWhere((r) => r.path == path).queryParameters;
        expect(q['search'], 'В');
        expect(q['cashier_id'], 8);
        expect(q['cash_account_id'], 11);
      }
      await t.tap(
        find.descendant(
          of: find.byType(IosSearchBar),
          matching: find.byTooltip('Очистить'),
        ),
      );
      await t.pumpAndSettle();
      final query = c.requests.lastWhere((r) => r.path == _pd).queryParameters;
      expect(query, isNot(contains('search')));
      expect(query['cashier_id'], 8);
      expect(query['cash_account_id'], 11);
      expect(find.textContaining('74,41', findRichText: true), findsWidgets);
    },
  );

  testWidgets(
    'ПД. Отказ подтверждения фильтра не показывает старые суммы и сохраняет поиск для повтора',
    (t) async {
      final c = _Client();
      await c.start(t, list: true);
      await c.selectCashier(t);
      c.matched = false;
      await c.search(t, 'Б');
      await t.pumpAndSettle();
      expect(
        find.text(
          'Сервер не подтвердил фильтр по кассе или кассиру. Обновите список.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('74,41', findRichText: true), findsNothing);
      expect(find.textContaining('21,67', findRichText: true), findsNothing);
      c.matched = true;
      await t.tap(find.text('Повторить'));
      await t.pumpAndSettle();
      final query = c.requests.lastWhere((r) => r.path == _pd).queryParameters;
      expect(query['search'], 'Б');
      expect(query['cashier_id'], 8);
      expect(query['cash_account_id'], 11);
      expect(find.textContaining('21,67', findRichText: true), findsWidgets);
    },
  );

  testWidgets(
    'ПД. После отзыва account.read старый поиск не публикуется даже при новом сигнале',
    (t) async {
      final c = _Client();
      await c.start(t, list: true);
      await c.selectCashier(t);
      final reply = c.hold(_pd);
      await c.search(t, 'Б');
      expect(c.gates, isEmpty);
      final before = c.count(_pd);
      c.rights.change({PermissionKey.financeRead});
      c.event();
      reply.complete();
      await t.pumpAndSettle();
      expect(c.count(_pd), before);
      expect(find.text('Нет доступа к платёжным документам'), findsOneWidget);
      expect(find.textContaining('74,41', findRichText: true), findsNothing);
      expect(find.textContaining('21,67', findRichText: true), findsNothing);
    },
  );
}
