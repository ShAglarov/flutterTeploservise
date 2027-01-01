import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/models/cashier_outbox.dart';
import 'package:teploservice_flutter/providers/cashier_outbox_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/screens/reports/cashier_filters.dart';
import 'package:teploservice_flutter/screens/reports/payments_register_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'finance_journal_sync_support.dart';
import 'support/action_rights.dart';

const _pd = '/payment-documents/';
const _register = '${_pd}reports/payments-register';
const _choices = '${_pd}cashier-filters';

class _Socket extends Fake implements RealtimeService {
  final reconnect = StreamController<void>.broadcast();
  @override
  Stream<void> get onReconnect => reconnect.stream;
}

void main() {
  late _Socket socket;
  final chip = find.byKey(const Key('cashier_filter'));
  late JournalTestSync sync;
  late RealtimeEventBus bus;
  late ActionRights rights;
  late List<RequestOptions> requests;
  late bool assigned;
  late bool second;
  late bool removed;
  late bool missingHeader;
  String? registerFailure;
  String? documentFailure;
  bool nextPage = false;
  bool forbidden = false;
  bool withoutAmount = false;
  Completer<void>? blocked;
  String? delayed;
  int reads(String path) => requests.where((r) => r.path == path).length;
  Object response(RequestOptions req) {
    final filter = req.queryParameters['cash_account_id'];
    final cents = filter == null || assigned ? 7481 : 3030;
    final amount = cents / 100;
    return switch (req.path) {
      _choices => {
        'cashiers': [
          {'id': 8, 'name': 'Марина'},
          if (second) {'id': 9, 'name': 'Лидия'},
        ],
        'cash_accounts': [
          if (!removed) {'id': 11, 'name': 'Север'},
          if (second) {'id': 12, 'name': 'Юг'},
        ],
      },
      '${_pd}periods' => ['2026-01-01'],
      '${_pd}locations' => [],
      '${_pd}statistics' => {
        'total_paid': 74.81,
        if (!withoutAmount) 'matched_paid': amount,
      },
      _pd => {
        'items': [
          {
            'id': 7,
            'account_id': 1,
            'account_number': '001',
            'period_date': '2026-01-01',
            'total_paid': 74.81,
            if (!withoutAmount) 'matched_paid': amount,
          },
        ],
        'total': nextPage && filter != null ? 2 : 1,
      },
      _register => {
        'total': amount,
        'count': 1,
        'has_more': false,
        'rows': [
          <String, dynamic>{
            'id': 100,
            'date': '2026-01-10',
            'account_number': '001',
            'channel': 'cashier',
            'payment_method': 'cashier',
            'amount': amount,
            'cashier_id': 8,
            'cashier_name': 'Марина',
            if (filter != null || assigned) ...{
              'cash_account_id': registerFailure == 'row' ? 12 : 11,
              'cash_account_name': 'Север',
            },
          },
        ],
      },
      _ => <String, dynamic>{},
    };
  }

  Future<void> start(WidgetTester t, Widget page) async {
    assigned = second = removed = missingHeader = false;
    registerFailure = documentFailure = null;
    nextPage = forbidden = withoutAmount = false;
    requests = [];
    blocked = null;
    delayed = null;
    socket = _Socket();
    addTearDown(socket.reconnect.close);
    sync = JournalTestSync();
    addTearDown(sync.dispose);
    bus = RealtimeEventBus();
    addTearDown(bus.dispose);
    rights = ActionRights({
      PermissionKey.accountRead,
      PermissionKey.financeRead,
    });
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (req, handler) async {
            requests.add(req);
            final failedPage = switch (documentFailure) {
              'summary' => req.path == '${_pd}statistics',
              'list' => req.path == _pd && req.queryParameters['skip'] == 0,
              'next' => req.path == _pd && req.queryParameters['skip'] != 0,
              _ => false,
            };
            final data = response(req);
            if (req.path == delayed) {
              delayed = null;
              await blocked!.future;
            }
            if ((removed && req.queryParameters['cash_account_id'] == 11) ||
                (forbidden && failedPage)) {
              handler.reject(
                DioException.badResponse(
                  statusCode: 403,
                  requestOptions: req,
                  response: Response(requestOptions: req, statusCode: 403),
                ),
              );
              return;
            }
            final failure = req.path == _register ? registerFailure : null;
            if (failure == 'wrapped') {
              handler.reject(
                DioException.requestCancelled(
                  requestOptions: req,
                  reason: CashierFilterMismatch(),
                  stackTrace: StackTrace.current,
                ),
              );
              return;
            }
            handler.resolve(
              Response(
                requestOptions: req,
                data: data,
                statusCode: 200,
                headers: Headers.fromMap({
                  if (!missingHeader && !failedPage)
                    CashierAttribution.header: [
                      if (failure == 'wrong')
                        '8:12'
                      else
                        CashierAttribution.signature(req.queryParameters),
                      if (failure == 'duplicate') '8:11',
                    ],
                }),
              ),
            );
          },
        ),
      );
    addTearDown(dio.close);
    final api = FinanceApi(dio);
    bindFinanceSync(api, sync);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1140, 990);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          realtimeServiceProvider.overrideWithValue(socket),
          dioProvider.overrideWithValue(dio),
          permissionStateProvider.overrideWith(() => rights),
          financeApiProvider.overrideWithValue(api),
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
        child: MaterialApp(home: page),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Finder inPicker(String text) =>
      find.descendant(of: find.byType(AlertDialog), matching: find.text(text));
  Future<void> select(WidgetTester t) async {
    await tap(t, chip);
    for (final text in ['Марина', 'Север', 'Применить']) {
      await tap(t, inPicker(text));
    }
  }

  Future<void> tick(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
  }

  void receiptEvent() => bus.publish(
    RealtimeDomainEvent.fromActionMap({
      'entity_type': 'cashier_operation',
      'action_type': 'reload',
    }),
  );

  testWidgets(
    'Реестр · ревизия, WS и восстановление сети дают одно обновление',
    (t) async {
      await start(t, const PaymentsRegisterScreen());
      await select(t);
      final before = reads(_register);
      assigned = true;
      socket.reconnect.add(null);
      sync.changed();
      receiptEvent();
      await tick(t);
      expect(reads(_register), before + 1);
      expect(find.textContaining('74.81', findRichText: true), findsWidgets);
      socket.reconnect.add(null);
      await t.pump();
      rights.change({});
      await tick(t);
      expect(reads(_register), before + 1);
      expect(find.textContaining('74.81', findRichText: true), findsNothing);
      expect(find.textContaining('Север'), findsNothing);
    },
  );

  for (final failure in ['missing', 'wrong', 'duplicate', 'wrapped', 'row']) {
    testWidgets(
      'Реестр · неподтверждённая выборка при обновлении скрывает старый итог ($failure)',
      (t) async {
        await start(t, const PaymentsRegisterScreen());
        await select(t);
        expect(find.textContaining('30.30', findRichText: true), findsWidgets);
        final before = reads(_register);
        assigned = true;
        registerFailure = failure;
        missingHeader = failure == 'missing';
        if (failure == 'wrong') {
          socket.reconnect.add(null);
        } else if (failure == 'row') {
          receiptEvent();
        } else {
          sync.changed();
        }
        await tick(t);
        expect(reads(_register), before + 1);
        expect(find.textContaining('30.30', findRichText: true), findsNothing);
        expect(find.textContaining('74.81', findRichText: true), findsNothing);
        final error = failure == 'row'
            ? 'Не удалось подтвердить выборку'
            : 'Сервер не подтвердил фильтр';
        expect(find.textContaining(error), findsOneWidget);
        expect(find.textContaining('Операция отменена'), findsNothing);

        registerFailure = null;
        missingHeader = false;
        await tap(t, find.text('Повторить'));
        expect(reads(_register), before + 2);
        final q = requests.lastWhere((r) => r.path == _register).queryParameters;
        expect(q['cashier_id'], 8);
        expect(q['cash_account_id'], 11);
        expect(find.textContaining('74.81', findRichText: true), findsWidgets);
        expect(t.takeException(), isNull);
      },
    );
  }

  for (final busy in [false, true]) {
    testWidgets(
      'Реестр · после реконнекта без событий обновляет пару касса/кассир, занятость $busy',
      (t) async {
        await start(t, const PaymentsRegisterScreen());
        await select(t);
        if (busy) {
          blocked = Completer<void>();
          delayed = _register;
          receiptEvent();
          await t.pump();
          await t.pump(const Duration(milliseconds: 300));
          expect(delayed, isNull);
        }
        final before = reads(_register);
        assigned = true;
        socket.reconnect.add(null);
        socket.reconnect.add(null);
        await t.pump();
        await t.pump(const Duration(milliseconds: 200));
        await t.pump();
        expect(reads(_register), before + 1);
        expect(find.textContaining('74.81', findRichText: true), findsWidgets);
        final q = requests
            .lastWhere((r) => r.path == _register)
            .queryParameters;
        expect(q['cashier_id'], 8);
        expect(q['cash_account_id'], 11);
        blocked?.complete();
        await tick(t);
        expect(reads(_register), before + 1);
        expect(find.textContaining('30.30', findRichText: true), findsNothing);
        expect(find.textContaining('74.81', findRichText: true), findsWidgets);
      },
    );
  }

  for (final page in ['list', 'summary', 'next']) {
    testWidgets('ПД · после восстановления связи отказ на $page очищает выборку', (
      t,
    ) async {
      await start(t, const PaymentDocumentsScreen());
      await select(t);
      final before = reads(_pd);
      nextPage = page == 'next';
      forbidden = true;
      documentFailure = page;
      socket.reconnect.add(null);
      await tick(t);
      final q = requests.lastWhere((r) => r.path == _pd).queryParameters;
      expect(q['cashier_id'], 8);
      expect(q, isNot(contains('cash_account_id')));
      expect(find.textContaining('Север'), findsNothing);
      expect(find.textContaining('30,30', findRichText: true), findsNothing);
      expect(find.text('Касса недоступна. Фильтр по кассе снят.'), findsOneWidget);
      // Отказ при повторном чтении без кассы не запускает бесконечный запрос.
      expect(reads(_pd), before + (nextPage ? 3 : 2));
      if (!nextPage) {
        expect(find.text('Не удалось загрузить документы'), findsOneWidget);
        expect(find.textContaining('74,81', findRichText: true), findsNothing);
      }
    });

    testWidgets('ПД · неподтверждённый фильтр на $page не смешивает список и сводку', (
      t,
    ) async {
      await start(t, const PaymentDocumentsScreen());
      await select(t);
      expect(find.textContaining('30,30', findRichText: true), findsWidgets);
      nextPage = page == 'next';
      documentFailure = page;
      sync.changed();
      await tick(t);
      expect(find.textContaining('Сервер не подтвердил'), findsOneWidget);
      expect(find.textContaining('30,30', findRichText: true), findsNothing);
      expect(find.text('0 док.'), findsOneWidget);
      documentFailure = null;
      nextPage = false;
      assigned = true;
      await tap(t, find.text('Повторить'));
      final q = requests.lastWhere((r) => r.path == _pd).queryParameters;
      expect(q['cashier_id'], 8);
      expect(q['cash_account_id'], 11);
      expect(find.textContaining('74,81', findRichText: true), findsWidgets);
    });
  }

  testWidgets('ПД · нет суммы по подтверждённому фильтру', (t) async {
    await start(t, const PaymentDocumentsScreen());
    await select(t);
    withoutAmount = true;
    receiptEvent();
    await tick(t);
    expect(find.textContaining('Сервер не подтвердил'), findsOneWidget);
    expect(find.textContaining('30,30', findRichText: true), findsNothing);
    expect(find.text('0 док.'), findsOneWidget);
  });

  testWidgets('ПД · поздний отказ по сводке до обрыва не снимает актуальную кассу', (
    t,
  ) async {
    await start(t, const PaymentDocumentsScreen());
    await select(t);
    delayed = '${_pd}statistics';
    blocked = Completer<void>();
    documentFailure = 'summary';
    forbidden = true;
    sync.changed();
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(delayed, isNull);
    final before = reads(_pd);
    documentFailure = null;
    assigned = true;
    socket.reconnect.add(null);
    await tick(t);
    blocked!.complete();
    await tick(t);
    expect(reads(_pd), before + 1);
    expect(find.textContaining('Север'), findsWidgets);
    expect(find.textContaining('74,81', findRichText: true), findsWidgets);
    expect(find.textContaining('Касса недоступна'), findsNothing);
  });

  testWidgets(
    'ПД поясняют неподтверждённый фильтр, ручной повтор сохраняет оба условия',
    (t) async {
      await start(t, const PaymentDocumentsScreen());
      final before = reads(_pd);
      missingHeader = true;
      await select(t);
      await tick(t);
      expect(reads(_pd), before + 1);
      expect(
        find.text(
          'Сервер не подтвердил фильтр по кассе или кассиру. Обновите список.',
        ),
        findsOneWidget,
      );
      expect(find.text('Операция отменена'), findsNothing);
      expect(find.textContaining('30,30', findRichText: true), findsNothing);
      missingHeader = false;
      await tap(t, find.text('Повторить'));
      final query = requests.lastWhere((r) => r.path == _pd).queryParameters;
      expect(query['cashier_id'], 8);
      expect(query['cash_account_id'], 11);
      expect(reads(_pd), before + 2);
      expect(find.textContaining('30,30', findRichText: true), findsWidgets);
    },
  );

  for (final (label, page, path) in <(String, Widget, String)>[
    ('ПД', const PaymentDocumentsScreen(), _pd),
    ('Реестр', const PaymentsRegisterScreen(), _register),
  ]) {
    testWidgets(
      '$label · привязка чека к кассе обновляет суммы по выбранной паре без публичного события',
      (t) async {
        await start(t, page);
        await select(t);
        final before = reads(path);
        expect(
          find.textContaining(
            path == _pd ? '30,30' : '30.30',
            findRichText: true,
          ),
          findsWidgets,
        );
        assigned = true;
        for (var i = 0; i < 10; i++) {
          sync.changed();
        }
        await tick(t);
        expect(reads(path), before + 1);
        expect(
          find.textContaining(
            path == _pd ? '30,30' : '30.30',
            findRichText: true,
          ),
          findsNothing,
        );
        expect(
          find.textContaining(
            path == _pd ? '74,81' : '74.81',
            findRichText: true,
          ),
          findsWidgets,
        );
        final q = requests.lastWhere((r) => r.path == path).queryParameters;
        expect(q['cashier_id'], 8);
        expect(q['cash_account_id'], 11);
        expect(reads(_choices), 1);
      },
    );

    testWidgets(
      '$label · снятие кассы у сотрудника не оставляет старую сумму даже при прежних правах',
      (t) async {
        await start(t, page);
        await select(t);
        final before = reads(path);
        removed = true;
        sync.changed();
        await tick(t);
        expect(reads(path), before + 2);
        expect(
          find.text('Касса недоступна. Фильтр по кассе снят.'),
          findsOneWidget,
        );
        final q = requests.lastWhere((r) => r.path == path).queryParameters;
        expect(q['cashier_id'], 8);
        expect(q, isNot(contains('cash_account_id')));
        expect(find.textContaining('Север'), findsNothing);
        expect(
          find.textContaining(
            path == _pd ? '30,30' : '30.30',
            findRichText: true,
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      '$label · один запрос при одновременных сигналах WebSocket и финансовой ревизии',
      (t) async {
        await start(t, page);
        await select(t);
        final before = reads(path);
        assigned = true;
        sync.changed();
        receiptEvent();
        await tick(t);
        expect(reads(path), before + 1);
      },
    );

    testWidgets(
      '$label · пока фильтр открыт, обновляем только справочник, по отмене догоняем список',
      (t) async {
        await start(t, page);
        await select(t);
        await tap(t, chip);
        final before = reads(path);
        second = assigned = true;
        sync.changed();
        await tick(t);
        expect(inPicker('Юг'), findsOneWidget);
        expect(reads(path), before);
        await tap(t, inPicker('Отмена'));
        await tick(t);
        expect(reads(path), before + 1);
        expect(
          find.textContaining(
            path == _pd ? '30,30' : '30.30',
            findRichText: true,
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      '$label · медленный ответ и сигналы после отзыва прав не восстанавливают старый отчёт',
      (t) async {
        await start(t, page);
        await select(t);
        blocked = Completer<void>();
        delayed = path;
        sync.changed();
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        expect(delayed, isNull);
        final before = reads(path);
        rights.change({});
        await t.pump();
        blocked!.complete();
        sync.changed();
        receiptEvent();
        await tick(t);
        expect(find.textContaining('Север'), findsNothing);
        expect(find.textContaining('Марина'), findsNothing);
        expect(reads(path), before);
      },
    );
  }

  testWidgets(
    'В реестре без фильтра к ранее ожидавшему чеку добавляется название кассы',
    (t) async {
      await start(t, const PaymentsRegisterScreen());
      expect(find.textContaining('Север'), findsNothing);
      assigned = true;
      sync.changed();
      await tick(t);
      expect(find.textContaining('Север'), findsWidgets);
      expect(reads(_choices), 0);
    },
  );

  testWidgets('Снятое назначение нельзя применить из уже открытого диалога', (
    t,
  ) async {
    await start(t, const PaymentDocumentsScreen());
    await tap(t, chip);
    await tap(t, inPicker('Марина'));
    await tap(t, inPicker('Север'));
    removed = true;
    sync.changed();
    await tick(t);
    expect(inPicker('Север'), findsNothing);
    expect(inPicker('Сбросить'), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Применить'))
          .onPressed,
      isNull,
    );
  });

  testWidgets(
    'Отказ в финансовой подписке сразу закрывает выбор и не принимает запоздалый ответ',
    (t) async {
      await start(t, const PaymentDocumentsScreen());
      await tap(t, chip);
      blocked = Completer<void>();
      delayed = _choices;
      sync.changed();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(delayed, isNull);
      sync.denied = true;
      sync.changed();
      await t.pump();
      blocked!.complete();
      await tick(t);
      expect(inPicker('Доступ изменился'), findsOneWidget);
      expect(inPicker('Север'), findsNothing);
      expect(inPicker('Применить'), findsNothing);
    },
  );

  testWidgets(
    'Список касс обновляет выбор, не теряет сотрудника и догоняет сигнал при медленном GET',
    (t) async {
      await start(t, const PaymentDocumentsScreen());
      await tap(t, chip);
      await tap(t, inPicker('Марина'));
      blocked = Completer<void>();
      delayed = _choices;
      sync.changed();
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(reads(_choices), 2);
      second = true;
      for (var i = 0; i < 10; i++) {
        sync.changed();
      }
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(reads(_choices), 2);
      blocked!.complete();
      await tick(t);
      expect(reads(_choices), 3);
      expect(inPicker('Юг'), findsOneWidget);
      expect(inPicker('Лидия'), findsOneWidget);
      await tap(t, inPicker('Юг'));
      await tap(t, inPicker('Применить'));
      final q = requests.lastWhere((r) => r.path == _pd).queryParameters;
      expect(q['cash_account_id'], 12);
      expect(q['cashier_id'], 8);
    },
  );

  testWidgets(
    'Новая оплата по WebSocket добавляет сотрудника в открытое окно даже без финансовых прав',
    (t) async {
      await start(t, const PaymentDocumentsScreen());
      rights.change({PermissionKey.accountRead});
      await t.pumpAndSettle();
      await tap(t, chip);
      second = true;
      receiptEvent();
      await tick(t);
      expect(inPicker('Лидия'), findsOneWidget);
      expect(inPicker('Юг'), findsNothing);
    },
  );

  testWidgets(
    'ПД с фильтром только по кассиру не зависят от привязки чека к кассе',
    (t) async {
      await start(t, const PaymentDocumentsScreen());
      await tap(t, chip);
      await tap(t, inPicker('Марина'));
      await tap(t, inPicker('Применить'));
      final before = reads(_pd);
      sync.changed();
      await tick(t);
      expect(reads(_pd), before);
      expect(reads(_choices), 1);
    },
  );

  testWidgets(
    'Не перечитываем обычные ПД или реестр банка из-за частного сигнала кассы',
    (t) async {
      await start(t, const PaymentDocumentsScreen());
      final before = reads(_pd);
      sync.changed();
      await tick(t);
      expect(reads(_pd), before);
      await t.pumpWidget(const SizedBox.shrink());
      await start(t, const PaymentsRegisterScreen());
      await tap(t, find.text('Банк').first);
      final loaded = reads(_register);
      sync.changed();
      await tick(t);
      expect(reads(_register), loaded);
    },
  );

  testWidgets(
    'После сужения доступа к назначенным кассам не остаётся строк с прежними правами',
    (t) async {
      await start(t, const PaymentsRegisterScreen());
      await select(t);
      final before = reads(_register);
      rights.change({PermissionKey.accountRead, PermissionKey.financeCashier});
      await tick(t);
      expect(find.textContaining('Север'), findsNothing);
      expect(reads(_register), before + 1);
      expect(
        requests.lastWhere((r) => r.path == _register).queryParameters,
        isNot(contains('cash_account_id')),
      );
    },
  );
}
