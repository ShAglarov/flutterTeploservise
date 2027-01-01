import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/finance/receipts/payment_sources.dart';
import 'package:teploservice_flutter/models/cashier_detail_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/cashier_detail/cashier_receipt_dialog.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/cashier_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/print_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/utils/web_print.dart';

import 'cohesion_receipt_pdf_text.dart';
import 'offline/fake_adapter.dart';

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {PermissionKey.accountRead: true},
  );

  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

class _Local extends Fake implements OfflineCacheStore {
  @override
  Future<Map<String, dynamic>?> getDefaultOrgRequisites() async => {};
}

final _month = CashierDocumentDetails.fromJson({
  'id': 42,
  'period_date': '2026-10-01',
  'totals': {'paid': 8837.31, 'charged': 8837.31},
});

const _path = '/api/v1/payment-documents/42/receipt-data';
const _payment = <String, dynamic>{
  'doc_id': 42,
  'receipt_scope': 'operation',
  'tx_group_id': 'odn',
  'operation_id': 62,
  'receipt_number': 'Ч-42-62',
  'period_label': 'Октябрь 2026',
  'total_paid': 460.4,
  'document_total_paid': 8837.31,
  'total_debt': 50,
  'qr_reference': 'INV-AB12345XYZ',
  'qr_string': 'ST00011|Name=Тест',
  'qr_amount': 50,
  'qr_bytes': 'QUJD',
  'services': [
    {'label': 'Дом', 'charged': 8376.91, 'paid': 0},
    {'label': 'Свет', 'charged': 460.4, 'paid': 460.4},
  ],
};
const _document = <String, dynamic>{
  'doc_id': 42,
  'receipt_scope': 'document',
  'receipt_number': 'Ч-42',
  'period_label': 'Октябрь 2026',
  'total_paid': 8837.31,
  'services': [
    {'label': 'Дом', 'paid': 8376.91},
    {'label': 'Свет', 'paid': 460.4},
  ],
};

void _expectOutput(WidgetTester tester, bool enabled) {
  for (final key in ['receipt_save_pdf_btn', 'receipt_print_btn']) {
    final button = tester.widget<ButtonStyleButton>(find.byKey(Key(key)));
    expect(button.onPressed != null, enabled, reason: key);
  }
}

Future<void> _open(
  WidgetTester tester, {
  required Dio dio,
  required bool offline,
  bool mobile = true,
  String? primaryGroup = 'odn',
  bool pending = false,
  List<List<int>>? printed,
  List<List<int>>? saved,
  ValueNotifier<int>? operation,
  ReceiptDataModel? preloaded,
  int Function()? session,
  bool Function()? connectionLost,
}) async {
  tester.view.physicalSize = mobile
      ? const Size(390, 844)
      : const Size(1280, 960);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(dio.close);
  Widget dialog(int id) => CashierReceiptDialog(
    docId: 42,
    initialTxGroupId: id == 62 ? primaryGroup : 'maintenance',
    initialOperationId: id,
    fallbackDetails: _month,
    hasPendingOfflinePayments: pending,
    preloadedData: preloaded,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        permissionStateProvider.overrideWith(_Rights.new),
        isOfflineProvider.overrideWith(
          (ref) => connectionLost?.call() ?? offline,
        ),
        cashierSessionProvider.overrideWith((ref) => (7, session?.call() ?? 1)),
        printServiceProvider.overrideWithValue(
          PrintService(
            isWebOverride: true,
            isDesktopOverride: false,
            webPrinter: ({required bytes, required fileName}) async {
              printed!.add(bytes);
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
          saved!.add(bytes);
          return fileName;
        }),
        offlineCacheStoreProvider.overrideWithValue(_Local()),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: operation == null
              ? dialog(62)
              : ValueListenableBuilder<int>(
                  valueListenable: operation,
                  builder: (_, id, child) => dialog(id),
                ),
        ),
      ),
    ),
  );
  if (operation == null) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final mobile in [true, false]) {
    for (final staleError in [false, true]) {
      testWidgets(
        'После обрыва чек перечитывается до старого ответа, mobile=$mobile error=$staleError',
        (tester) async {
          final selection = ValueNotifier(62);
          addTearDown(selection.dispose);
          final pending = Completer<void>();
          var disconnected = false;
          var reads = 0;
          final dio = Dio()
            ..interceptors.add(
              InterceptorsWrapper(
                onRequest: (r, h) async {
                  expect(r.method, 'GET');
                  expect(r.queryParameters, {
                    'tx_group_id': 'odn',
                    'operation_id': 62,
                  });
                  final delayed = ++reads == 1;
                  if (delayed) {
                    await pending.future;
                    if (staleError) {
                      h.reject(
                        DioException(
                          requestOptions: r,
                          type: DioExceptionType.connectionError,
                        ),
                      );
                      return;
                    }
                  }
                  h.resolve(
                    Response(
                      requestOptions: r,
                      data: {
                        ..._payment,
                        'qr_bytes': null,
                        if (!delayed) ...{
                          'receipt_number': 'после оплаты',
                          'total_debt': 0,
                          'qr_string': null,
                          'qr_reference': null,
                          'qr_amount': 0,
                        },
                      },
                    ),
                  );
                },
              ),
            );
          await _open(
            tester,
            dio: dio,
            offline: false,
            mobile: mobile,
            operation: selection,
            connectionLost: () => disconnected,
          );
          await tester.pump(Duration.zero);
          await tester.pump(const Duration(milliseconds: 16));
          final dialog = find.byType(CashierReceiptDialog);
          final state = tester.state(dialog);
          final scope = ProviderScope.containerOf(tester.element(dialog));
          expect(reads, 1);
          disconnected = true;
          scope.invalidate(isOfflineProvider);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          _expectOutput(tester, false);
          expect(reads, 1);
          disconnected = false;
          scope.invalidate(isOfflineProvider);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          final beforeOld = reads;
          final freshBeforeOld = find
              .text('Чек после оплаты')
              .evaluate()
              .isNotEmpty;
          pending.complete();
          await tester.pumpAndSettle();
          expect(tester.state(dialog), same(state));
          expect(beforeOld, 2);
          expect(freshBeforeOld, isTrue);
          expect(reads, 2);
          expect(find.text('Чек после оплаты'), findsOneWidget);
          expect(find.textContaining('Ч-42-62'), findsNothing);
          expect(find.textContaining('ОФЛАЙН-КОПИЯ'), findsNothing);
          _expectOutput(tester, true);
        },
      );
    }
  }

  for (final issue in ['cache', 'timeout', '499', '403', 'revoke', 'event', 'persistent']) {
    testWidgets('Чек после оплаты без следующего события · $issue', (t) async {
      var reads = 0;
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (r, h) {
              expect(r.method, 'GET');
              if (r.queryParameters.isNotEmpty) {
                h.resolve(Response(requestOptions: r, data: _payment));
                return;
              }
              reads++;
              final code = int.tryParse(issue);
              if (reads == 2 && (issue == 'timeout' || code != null)) {
                h.reject(
                  DioException(
                    requestOptions: r,
                    type: code == null
                        ? DioExceptionType.receiveTimeout
                        : DioExceptionType.badResponse,
                    response: Response(requestOptions: r, statusCode: code),
                  ),
                );
                return;
              }
              final cached = reads == 2 || (issue == 'persistent' && reads > 2);
              h.resolve(
                Response(
                  requestOptions: r,
                  data: {..._document, 'receipt_number': reads > 2 ? 'Новый' : 'Старый'},
                  extra: {if (cached) offlineCacheExtraKey: true},
                ),
              );
            },
          ),
        );
      await _open(t, dio: dio, offline: false);
      await t.tap(find.text('Весь месяц'));
      await t.pumpAndSettle();
      expect(reads, 1);
      final scope = ProviderScope.containerOf(t.element(find.byType(CashierReceiptDialog)));
      Future<void> event() async {
        scope.read(realtimeEventBusProvider).publishForRemoteReaders(
          RealtimeDomainEvent(
            entityType: 'payment_document',
            entityId: '42',
            entityIdInt: 42,
            action: RealtimeAction.update,
            rawAction: 'pay_auto',
            receivedAt: t.binding.clock.now(),
          ),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 16));
        await t.pumpAndSettle();
      }

      await event();
      expect(reads, 2);
      _expectOutput(t, false);
      if (issue == 'event') await event();
      if (issue == 'revoke') {
        (scope.read(permissionStateProvider.notifier) as _Rights).revoke();
        await t.pump();
      }
      for (final seconds in [1, 3, 8, 60]) {
        await t.pump(Duration(seconds: seconds));
        await t.pumpAndSettle();
      }
      final denied = issue == '403' || issue == 'revoke';
      final blocked = denied || issue == 'persistent';
      expect(reads, denied ? 2 : blocked ? 5 : 3);
      expect(find.text('Чек Новый'), blocked ? findsNothing : findsOneWidget);
      expect(find.text('Чек Старый'), findsNothing);
      _expectOutput(t, !blocked);
    });
  }

  testWidgets(
    'Прерванное обновление месячного чека после оплаты не принимает копию из кэша',
    (tester) async {
      final pending = Completer<void>();
      var disconnected = false;
      var months = 0;
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (r, h) async {
              final month = r.queryParameters.isEmpty;
              final request = month ? ++months : 0;
              if (request == 2) await pending.future;
              h.resolve(
                Response(
                  requestOptions: r,
                  data: month ? _document : {..._payment, 'qr_bytes': null},
                  extra: request == 3 ? {offlineCacheExtraKey: true} : {},
                ),
              );
            },
          ),
        );
      await _open(
        tester,
        dio: dio,
        offline: false,
        connectionLost: () => disconnected,
      );
      await tester.tap(find.text('Весь месяц'));
      await tester.pumpAndSettle();
      expect(months, 1);
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(CashierReceiptDialog)),
      );
      scope
          .read(realtimeEventBusProvider)
          .publishForRemoteReaders(
            RealtimeDomainEvent(
              entityType: 'payment_document',
              entityId: '42',
              entityIdInt: 42,
              action: RealtimeAction.update,
              rawAction: 'pay',
              receivedAt: tester.binding.clock.now(),
            ),
          );
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 16));
      expect(months, 2);
      disconnected = true;
      scope.invalidate(isOfflineProvider);
      await tester.pump();
      disconnected = false;
      scope.invalidate(isOfflineProvider);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final beforeOld = months;
      pending.complete();
      await tester.pumpAndSettle();
      expect(beforeOld, 3);
      expect(
        find.text('Чек устарел. Обновите данные перед печатью.'),
        findsOneWidget,
      );
      _expectOutput(tester, false);
      await tester.tap(find.text('Повторить'));
      await tester.pumpAndSettle();
      expect(months, 4);
      expect(find.text('Чек Ч-42'), findsOneWidget);
      _expectOutput(tester, true);
    },
  );

  testWidgets('F05B. Без копии операции месячная сумма недоступна для печати', (
    tester,
  ) async {
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            ),
          ),
        ),
      );
    await _open(tester, dio: dio, offline: true);
    _expectOutput(tester, false);
    expect(find.textContaining('837,31'), findsNothing);
    await tester.tap(find.text('Весь месяц'));
    await tester.pumpAndSettle();
    _expectOutput(tester, true);
    expect(find.textContaining('837,31'), findsWidgets);
  });

  for (final offline in [true, false]) {
    testWidgets(
      'F05B. Точная копия операции в превью, печати и PDF при offline=$offline',
      (tester) async {
        final requests = <Map<String, dynamic>>[];
        final dio = Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                requests.add(options.queryParameters);
                handler.resolve(
                  Response(
                    requestOptions: options,
                    extra: {offlineCacheExtraKey: true},
                    data: _payment,
                  ),
                );
              },
            ),
          );
        final printed = <List<int>>[];
        final saved = <List<int>>[];
        await _open(
          tester,
          dio: dio,
          offline: offline,
          mobile: offline,
          printed: printed,
          saved: saved,
          pending: true,
        );
        expect(requests, [
          {'tx_group_id': 'odn', 'operation_id': 62},
        ]);
        expect(find.textContaining('460,40'), findsWidgets);
        expect(find.textContaining('Свет'), findsWidgets);
        expect(find.text('Дом'), findsNothing);
        expect(find.textContaining('ОФЛАЙН-КОПИЯ'), findsWidgets);
        _expectOutput(tester, true);
        for (final key in ['receipt_save_pdf_btn', 'receipt_print_btn']) {
          await tester.tap(find.byKey(Key(key)));
          await tester.pumpAndSettle();
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
        }
        for (final bytes in [printed.single, saved.single]) {
          final text = readReceiptPdfText(bytes);
          expect(text, contains('460,40'));
          expect(text, contains('Свет'));
          expect(text, isNot(contains('8837,31')));
          expect(text, isNot(contains('Дом')));
          expect(text, contains('ОФЛАЙН-КОПИЯ'));
        }
        final month = find.byKey(const Key('receipt_switch_to_full_month_btn'));
        await tester.ensureVisible(month);
        await tester.tap(month);
        await tester.pumpAndSettle();
        expect(find.textContaining('837,31'), findsWidgets);
        expect(
          find.byKey(const Key('receipt_partial_operation_banner')),
          findsNothing,
        );
        expect(requests, hasLength(1));
        await tester.tap(find.byKey(const Key('receipt_save_pdf_btn')));
        await tester.pumpAndSettle();
        final text = readReceiptPdfText(saved.last);
        expect(text, contains('8837,31'));
        expect(text, contains('ПРИНЯТООФЛАЙН'));
      },
    );
  }

  testWidgets(
    'F05B. Сетевая ошибка при загрузке оплаты оставляет только явный переход к месяцу',
    (tester) async {
      final server = FakeAdapter()
        ..on('GET', _path, (_) => const FakeReply.offline());
      await _open(tester, dio: fakeDio(server), offline: false, mobile: false);
      _expectOutput(tester, false);
      expect(
        find.textContaining('Чек выбранной оплаты недоступен'),
        findsOneWidget,
      );
      expect(find.textContaining('837,31'), findsNothing);
      await tester.tap(find.text('Открыть чек за весь месяц'));
      await tester.pumpAndSettle();
      expect(server.requests.last.queryParameters, isEmpty);
      _expectOutput(tester, true);
      expect(find.textContaining('837,31'), findsWidgets);
    },
  );

  test(
    'F05B. Принимается только выбранная операция. Платёж из журнала не заменяет её идентификатор',
    () async {
      final server = FakeAdapter();
      final dio = fakeDio(server);
      addTearDown(dio.close);
      final service = CashierService(dio);
      Future<ReceiptDataModel> read(
        Map<String, dynamic> response, {
        String? group = 'odn',
        int? id = 62,
      }) {
        server.on('GET', _path, (_) => FakeReply(200, response));
        return service.getReceiptData(42, txGroupId: group, operationId: id);
      }

      for (final wrong in [
        _document,
        {..._payment, 'doc_id': 43},
        {..._payment, 'receipt_scope': 'document'},
        {..._payment, 'operation_id': 61},
        {..._payment, 'tx_group_id': 'maintenance'},
        {
          ..._payment,
          'total_paid': null,
          'totals': {'paid': 8837.31},
        },
        {
          ..._payment,
          'operation_id': null,
          'tx_group_id': null,
          'payment_id': 62,
        },
      ]) {
        await expectLater(read(wrong), throwsFormatException);
      }
      await expectLater(
        read(_payment, group: null, id: null),
        throwsFormatException,
      );
      final byId = await read({
        ..._payment,
        'operation_id': '62',
        'payment_id': 901,
      }, group: null);
      expect(byId.copyWithCashierName('Тест').operationId, 62);
      expect(byId.paymentId, 901);
      expect(
        (await read({..._payment, 'operation_id': null})).totalPaid,
        460.4,
      );
      expect((await read(_payment, id: null)).totalPaid, 460.4);
    },
  );

  testWidgets('F05B. Чужой предзагруженный чек нельзя экспортировать', (
    tester,
  ) async {
    await _open(
      tester,
      dio: fakeDio(FakeAdapter()),
      offline: false,
      preloaded: ReceiptDataModel.fromJson(_document),
    );
    _expectOutput(tester, false);
    expect(find.textContaining('837,31'), findsNothing);
  });

  test(
    'F05B. Кэш различает два платежа, документ и права даже при сетевой ошибке',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final cache = OfflineCacheStore(db, organizationId: 7);
      await cache.ensureOwner(42);
      bool offline = false, fail = false, allowed = true;
      final server = FakeAdapter()
        ..on('GET', _path, (o) {
          if (fail) return const FakeReply.offline();
          if (o.queryParameters.isEmpty) return const FakeReply(200, _document);
          return FakeReply(
            200,
            o.queryParameters['operation_id'] == 61
                ? {
                    ..._payment,
                    'operation_id': 61,
                    'tx_group_id': 'maintenance',
                    'total_paid': 8376.91,
                    'receipt_number': 'Ч-42-61',
                  }
                : _payment,
          );
        });
      final dio = fakeDio(server)
        ..interceptors.add(
          OfflineCacheInterceptor(
            () => cache,
            () => offline,
            canRead: (_) => allowed,
          ),
        );
      addTearDown(dio.close);
      final svc = CashierService(dio);
      Future<ReceiptDataModel> first() =>
          svc.getReceiptData(42, txGroupId: 'maintenance', operationId: 61);
      Future<ReceiptDataModel> second() =>
          svc.getReceiptData(42, txGroupId: 'odn', operationId: 62);
      expect((await svc.getReceiptData(42)).totalPaid, 8837.31);
      expect((await first()).totalPaid, 8376.91);
      offline = true;
      await expectLater(second(), throwsA(isA<DioException>()));
      expect(server.calls, hasLength(2));
      offline = false;
      final fresh = await second();
      expect(fresh.qrReference, isNotNull);
      expect(fresh.isOfflineReceipt, isFalse);
      fail = true;
      for (final disconnected in [true, false]) {
        offline = disconnected;
        final cached = await second();
        expect(cached.isOfflineCopy, isTrue);
        expect(cached.isOfflinePending, isFalse);
        expect(cached.totalPaid, 460.4);
        expect(
          [
            cached.qrString,
            cached.qrReference,
            cached.qrBytesBase64,
            cached.qrAmount,
          ],
          [null, null, null, 0],
        );
        expect(cached.qrError, contains('получателей'));
        expect((await first()).totalPaid, 8376.91);
        expect((await svc.getReceiptData(42)).totalPaid, 8837.31);
      }
      offline = true;
      allowed = false;
      await expectLater(second(), throwsA(isA<DioException>()));
    },
  );

  testWidgets('F05B. Поздний ответ по оплате не заменяет открытый месяц', (
    tester,
  ) async {
    final selection = ValueNotifier(62);
    addTearDown(selection.dispose);
    final pending = Completer<void>();
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            if (options.queryParameters.isNotEmpty) await pending.future;
            handler.resolve(
              Response(
                requestOptions: options,
                data: options.queryParameters.isEmpty ? _document : _payment,
              ),
            );
          },
        ),
      );
    await _open(tester, dio: dio, offline: false, operation: selection);
    _expectOutput(tester, false);
    await tester.tap(find.text('Весь месяц'));
    await tester.pumpAndSettle();
    expect(find.textContaining('837,31'), findsWidgets);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('Чек Ч-42'), findsOneWidget);
    expect(
      find.byKey(const Key('receipt_partial_operation_banner')),
      findsNothing,
    );
    _expectOutput(tester, true);
  });

  testWidgets(
    'F05B. Смена выбранной оплаты очищает прежнюю модель. Ответ прошлой сессии не виден',
    (tester) async {
      final selection = ValueNotifier(62);
      addTearDown(selection.dispose);
      int session = 1;
      final pending = Completer<void>();
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) async {
              final id = options.queryParameters['operation_id'];
              if (id == 61) await pending.future;
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: id == 62
                      ? _payment
                      : {
                          ..._payment,
                          'operation_id': 61,
                          'tx_group_id': 'maintenance',
                          'total_paid': 8376.91,
                        },
                  extra: {offlineCacheExtraKey: true},
                ),
              );
            },
          ),
        );
      await _open(
        tester,
        dio: dio,
        offline: true,
        operation: selection,
        session: () => session,
      );
      await tester.pumpAndSettle();
      _expectOutput(tester, true);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(CashierReceiptDialog)),
      );
      selection.value = 61;
      await tester.pump();
      expect(find.textContaining('460,40'), findsNothing);
      _expectOutput(tester, false);
      session++;
      container.invalidate(cashierSessionProvider);
      await tester.pump();
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('376,91'), findsNothing);
      expect(find.byKey(const Key('receipt_print_btn')), findsNothing);
    },
  );

  for (final mobile in [true, false]) {
    testWidgets(
      'C7-22. Порядок услуг, граница полкопейки и отрицательный перерасчёт при mobile=$mobile',
      (tester) async {
        const lines = [
          {'label': 'Лифт', 'charged': 0.004, 'paid': 0.004, 'recalc': -0.004},
          {'label': 'Свет', 'paid': 0.005},
          {
            'label': 'Вода',
            'breakdown': {'summary': 'Норматив'},
          },
          {'label': 'Тепло', 'recalc': -0.005},
          {'label': 'Вывоз', 'paid': 460.395},
        ];
        final server = FakeAdapter()
          ..on(
            'GET',
            _path,
            (o) => FakeReply(200, {
              ...(o.queryParameters.isNotEmpty ? _payment : _document),
              'services': lines,
              'total_paid': 460.4,
              'total_recalc': -0.005,
              'total_debt': 0,
              'qr_reference': null,
              'qr_string': null,
              'qr_bytes': null,
            }),
          );
        final saved = <List<int>>[];
        await _open(
          tester,
          dio: fakeDio(server),
          offline: false,
          mobile: mobile,
          saved: saved,
        );
        for (final month in [false, true]) {
          if (month) {
            await tester.tap(find.text('Весь месяц'));
            await tester.pumpAndSettle();
          }
          final expected = [
            'Свет',
            if (month) ...['Вода', 'Тепло'],
            'Вывоз',
          ];
          final table = find.byKey(
            Key(mobile ? 'mobile_receipt_sheet' : 'preview_services_table'),
          );
          final labels = lines.map((row) => row['label']).toSet();
          final visible = tester
              .widgetList<Text>(
                find.descendant(of: table, matching: find.byType(Text)),
              )
              .map((text) => text.data)
              .where(labels.contains)
              .toList();
          expect(visible, expected);
          expect(
            find.byKey(const Key('receipt_charge_details')),
            month ? findsOneWidget : findsNothing,
          );
          await tester.tap(find.byKey(const Key('receipt_save_pdf_btn')));
          await tester.pumpAndSettle();
          expect(saved, hasLength(month ? 2 : 1));
          final text = readReceiptPdfText(saved.last);
          final actual = labels.cast<String>().where(text.contains).toList()
            ..sort(
              (a, b) => text.lastIndexOf(a).compareTo(text.lastIndexOf(b)),
            );
          expect(actual, expected);
          if (month) expect(text, contains('Норматив'));
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
        }
      },
    );
  }

  testWidgets(
    'F05B. Потеря связи после выбора оплаты убирает платёжный QR и помечает точную копию',
    (tester) async {
      bool disconnected = false;
      final server = FakeAdapter()
        ..on(
          'GET',
          _path,
          (_) => FakeReply(200, {..._payment, 'qr_bytes': null}),
        );
      final saved = <List<int>>[];
      await _open(
        tester,
        dio: fakeDio(server),
        offline: false,
        connectionLost: () => disconnected,
        saved: saved,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(CashierReceiptDialog)),
      );
      expect(find.textContaining('ОФЛАЙН-КОПИЯ'), findsNothing);
      disconnected = true;
      container.invalidate(isOfflineProvider);
      await tester.pumpAndSettle();
      expect(find.textContaining('ОФЛАЙН-КОПИЯ'), findsOneWidget);
      expect(find.textContaining('проверьте получателей'), findsWidgets);
      expect(server.requests, hasLength(1));
      await tester.tap(find.byKey(const Key('receipt_save_pdf_btn')));
      await tester.pumpAndSettle();
      final text = readReceiptPdfText(saved.single);
      expect(text, contains('460,40'));
      expect(text, isNot(contains('8837,31')));
      expect(text, contains('ОФЛАЙН-КОПИЯ'));
      disconnected = false;
      container.invalidate(isOfflineProvider);
      await tester.pumpAndSettle();
      expect(server.requests, hasLength(2));
      expect(find.textContaining('ОФЛАЙН-КОПИЯ'), findsNothing);
    },
  );

  testWidgets(
    'F05B. Месячный ответ сервера вместо операции отклоняется до успешной повторной загрузки',
    (tester) async {
      final server = FakeAdapter();
      server.on('GET', _path, (_) => const FakeReply(200, _document));
      await _open(tester, dio: fakeDio(server), offline: false);
      _expectOutput(tester, false);
      expect(find.textContaining('837,31'), findsNothing);
      server.on(
        'GET',
        _path,
        (_) => FakeReply(200, {
          ..._payment,
          'total_debt': 0,
          'qr_bytes': null,
          'qr_string': null,
        }),
      );
      await tester.tap(find.text('Повторить'));
      await tester.pumpAndSettle();
      expect(server.requests.last.queryParameters, {
        'operation_id': 62,
        'tx_group_id': 'odn',
      });
      _expectOutput(tester, true);
      expect(find.textContaining('460,40'), findsWidgets);
    },
  );

  testWidgets(
    'F05B. Отзыв прав закрывает загруженную офлайн-копию и переход на месяц',
    (tester) async {
      await _open(
        tester,
        dio: fakeDio(FakeAdapter()),
        offline: true,
        preloaded: ReceiptDataModel.fromJson(_payment),
      );
      _expectOutput(tester, true);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(CashierReceiptDialog)),
      );
      (container.read(permissionStateProvider.notifier) as _Rights).revoke();
      await tester.pumpAndSettle();
      _expectOutput(tester, false);
      expect(find.textContaining('Нет доступа'), findsOneWidget);
      expect(find.textContaining('460,40'), findsNothing);
      expect(find.text('Весь месяц'), findsNothing);
    },
  );
  testWidgets(
    'F05B. Отказ сервера не позволяет открыть локальные детали после 403',
    (tester) async {
      final server = FakeAdapter()
        ..on(
          'GET',
          _path,
          (_) => const FakeReply(403, {'detail': 'access denied'}),
        );
      await _open(
        tester,
        dio: fakeDio(server),
        offline: false,
        pending: true,
        mobile: false,
      );
      _expectOutput(tester, false);
      expect(find.textContaining('Нет доступа'), findsOneWidget);
      expect(find.textContaining('837,31'), findsNothing);
      expect(find.text('Весь месяц'), findsNothing);
    },
  );

  test(
    'F05B. Синтетическая группа старой операции принимается по номеру или точному псевдониму',
    () async {
      final server = FakeAdapter();
      final dio = fakeDio(server);
      addTearDown(dio.close);
      final service = CashierService(dio);
      for (final responseGroup in ['op:62', 'op-62']) {
        final old = {
          ..._payment,
          'tx_group_id': responseGroup,
          'payment_id': 907,
        }..remove('operation_id');
        server.on('GET', _path, (_) => FakeReply(200, old));
        for (final key in <ReceiptRequest>[
          (docId: 42, txGroupId: null, operationId: 62),
          (docId: 42, txGroupId: 'op-62', operationId: null),
          (docId: 42, txGroupId: 'op:62', operationId: null),
          (docId: 42, txGroupId: 'op-62', operationId: 62),
        ]) {
          final data = await service.getReceiptData(
            key.docId,
            txGroupId: key.txGroupId,
            operationId: key.operationId,
          );
          expect(data.totalPaid, 460.4);
          expect(data.paymentId, 907);
          expect(data.txGroupId, responseGroup);
          expect(key.matches(data.cachedReceipt), isTrue);
        }
      }
    },
  );

  test(
    'F05B. Синтетическая группа не допускает расхождений и свободного разбора номера',
    () {
      const byId = (docId: 42, txGroupId: null, operationId: 62);
      const byAlias = (docId: 42, txGroupId: 'op-62', operationId: null);
      ReceiptDataModel old(String? group, {int? operationId}) =>
          ReceiptDataModel.fromJson({
            ..._payment,
            'operation_id': operationId,
            'tx_group_id': group,
            'payment_id': 62,
          });
      for (final raw in <String?>[
        null,
        '62',
        'txn:62',
        'odn',
        'op:61',
        'op-63',
        'op:062',
        'op-00062',
        'op:0',
        'op:-62',
        'op:+62',
        'OP:62',
        'op:62.0',
        'op:62 ',
        ' op-62',
        'op:62\n',
        'op:62/1',
        'op_62',
      ]) {
        expect(byId.matches(old(raw)), isFalse, reason: raw);
        expect(byAlias.matches(old(raw)), isFalse, reason: raw);
      }
      const inconsistent = (docId: 42, txGroupId: 'op-62', operationId: 61);
      expect(inconsistent.isValid, isFalse);
      expect(inconsistent.matches(old('op-62')), isFalse);
      expect(byAlias.matches(old('op:62', operationId: 61)), isFalse);
      expect(byId.matches(old('op:61', operationId: 62)), isFalse);
      const regular = (docId: 42, txGroupId: 'odn', operationId: 62);
      expect(regular.matches(old('op:62')), isFalse);
      expect(regular.matches(old('op:62', operationId: 62)), isFalse);
      expect(byAlias.matches(old('odn', operationId: 62)), isFalse);
      expect(byAlias.matches(old(null, operationId: 62)), isTrue);
    },
  );

  testWidgets(
    'F05B. Синтетическая группа в кэшированном чеке без operation_id сохраняет выбор',
    (tester) async {
      final old = {..._payment, 'tx_group_id': 'op:62', 'payment_id': 907}
        ..remove('operation_id');
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              expect(options.queryParameters, {'operation_id': 62});
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: old,
                  extra: {offlineCacheExtraKey: true},
                ),
              );
            },
          ),
        );
      final saved = <List<int>>[];
      await _open(
        tester,
        dio: dio,
        offline: true,
        primaryGroup: null,
        saved: saved,
      );
      _expectOutput(tester, true);
      expect(find.textContaining('460,40'), findsWidgets);
      await tester.tap(find.byKey(const Key('receipt_save_pdf_btn')));
      await tester.pumpAndSettle();
      final text = readReceiptPdfText(saved.single);
      expect(text, contains('460,40'));
      expect(text, isNot(contains('8837,31')));
      expect(text, contains('ОФЛАЙН-КОПИЯ'));
    },
  );
}
