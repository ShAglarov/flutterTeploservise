import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/destinations.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/qr_payments/invoice_status.dart';
import 'package:teploservice_flutter/screens/qr_payments/review_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/qr_payments_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/cp1251.dart';
import 'package:teploservice_flutter/widgets/bank_qr_image.dart';
import 'package:teploservice_flutter/widgets/payment_document_actions.dart';

const refCode = 'INV-AB12345XYZ';
const transferKey = Key('qr-transfer-44');
const payload =
    'ST00011|Name=ТСН Тест|PersonalAcc=00000000000000000001|BankName=Банк|BIC=000000001|CorrespAcc=00000000000000000000|Sum=150001|Purpose=$refCode Оплата ЖКУ';

Map<String, dynamic> invoice([String status = 'pending']) => {
  'payment_document_id': 77,
  'account_id': 12,
  'personal_account': '0077-1',
  'period': '2026-10-01',
  'amount_kopecks': 150001,
  'paid_kopecks': status == 'paid' ? 150001 : 0,
  'reference': refCode,
  'status': status,
  'qr_string': status == 'pending' ? payload : null,
  'qr_bytes': status == 'pending' ? base64Encode(cp1251Encode(payload)) : null,
  'booked_on': status == 'paid' ? '2026-10-12' : null,
};

class _Grants extends PermissionStateNotifier {
  final bool review;
  _Grants(this.review);
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.accountCreate: true,
      PermissionKey.financeReconcile: review,
    },
  );
}

class _BankStub implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  late final dio = Dio()..httpClientAdapter = this;
  Map<String, dynamic>? latest;
  int amount = 150001;
  bool disconnected = false;
  bool matched = false;
  bool canMatch = true;
  int? failure;
  int? matchFailure;
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? stream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    final operation = '${options.method} ${options.path}';
    dynamic data = failure == 503
        ? {'detail': 'Банковская сверка по QR для организации не подключена'}
        : null;
    int status = failure ?? 200;
    if (failure == null) {
      switch (operation) {
        case 'GET /qr-payments/invoices':
          data = latest;
        case 'POST /qr-payments/invoices':
          data = latest = invoice();
        case 'GET /qr-payments/invoices/$refCode':
          data = latest ?? invoice();
        case 'GET /qr-payments/reviews':
          data = {
            'items': [
              if (!matched)
                {
                  'id': 44,
                  'can_match': canMatch,
                  'amount_kopecks': amount,
                  'booked_on': '2026-10-12',
                  'purpose': 'Перевод по реквизитам',
                  'reason': 'Нет кода',
                  'reference': null,
                },
            ],
            'total': matched ? 0 : 1,
          };
        case 'POST /qr-payments/reviews/44/match':
          matched = true;
          status = matchFailure ?? 200;
          data = invoice('paid');
        default:
          throw StateError(operation);
      }
    }
    return ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  Widget app(Widget screen, {bool review = true, bool offline = false}) =>
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          isOfflineProvider.overrideWith((_) => offline || disconnected),
          permissionStateProvider.overrideWith(() => _Grants(review)),
        ],
        child: MaterialApp(home: screen),
      );
}

Widget invoicePage(
  VoidCallback onPaid, {
  VoidCallback? onInvalidated,
  ValueChanged<String>? onRejected,
  bool awaitingReview = false,
}) => Scaffold(
  body: QrInvoiceStatus(
    awaitingReview: awaitingReview,
    documentId: 77,
    accountId: 12,
    account: '0077-1',
    debtKopecks: 150001,
    reference: refCode,
    onPaid: onPaid,
    onInvalidated: onInvalidated ?? () => fail('unexpected invalidation'),
    onRejected: onRejected ?? (message) => fail(message),
  ),
);

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _lookup(WidgetTester tester, _BankStub bank) async {
  await tester.pumpWidget(bank.app(const QrReviewScreen()));
  await tester.pumpAndSettle();
  await tap(tester, find.byKey(transferKey));
  await tester.enterText(
    find.byKey(const Key('qr-reference')),
    refCode.toLowerCase(),
  );
  await tester.pumpAndSettle();
  await tap(tester, find.text('Найти счёт'));
}

void main() {
  for (final staleFirst in [false, true]) {
    testWidgets(
      'QR при возврате сети сразу проверяет оплату (старый GET завершился первым — $staleFirst)',
      (tester) async {
        final bank = _BankStub()..latest = invoice();
        addTearDown(bank.dio.close);
        final delayed = Completer<void>();
        final fresh = Completer<void>();
        var held = false;
        bank.dio.interceptors.add(
          InterceptorsWrapper(
            onResponse: (response, handler) async {
              if (!held) {
                held = true;
                await delayed.future;
              } else if (staleFirst) {
                await fresh.future;
              }
              handler.next(response);
            },
          ),
        );
        var offline = false;
        var credits = 0;
        final scope = ProviderContainer(
          overrides: [
            dioProvider.overrideWithValue(bank.dio),
            permissionStateProvider.overrideWith(() => _Grants(false)),
            isOfflineProvider.overrideWith((_) => offline),
          ],
        );
        addTearDown(scope.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: scope,
            child: MaterialApp(home: invoicePage(() => credits++)),
          ),
        );
        await tester.pumpAndSettle();
        expect(held, isTrue);
        offline = true;
        scope.invalidate(isOfflineProvider);
        await tester.pumpAndSettle();
        expect(find.text(refCode), findsNothing);
        bank.latest = invoice('paid');
        offline = false;
        scope.invalidate(isOfflineProvider);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 100));
        final atReconnect = bank.calls.length;
        delayed.complete();
        await tester.pumpAndSettle();
        if (staleFirst) {
          expect(credits, 0);
          expect(find.text('Ожидаем перевод'), findsNothing);
          fresh.complete();
          await tester.pumpAndSettle();
        }
        expect(
          atReconnect,
          2,
          reason:
              'Старый GET не должен задержать проверку при возвращении связи',
        );
        expect(credits, 1);
        expect(find.text('Ожидаем перевод'), findsNothing);
        await tester.pump(const Duration(seconds: 31));
        expect(bank.calls.map((r) => r.method), ['GET', 'GET']);
        expect(credits, 1);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  test(
    'QR-сверка не даёт доступ к финансам, без account.create недоступна',
    () {
      expect(PermissionKey.allKeys, contains('qr_payments.reconcile'));
      expect(
        PermissionKey.financeKeys,
        isNot(contains('qr_payments.reconcile')),
      );
      for (final mode in OrganizationFunction.values) {
        for (final create in [false, true]) {
          for (final qr in [false, true]) {
            for (final finance in [false, true]) {
              final permissions = PermissionSnapshot(
                isLoaded: true,
                isAdmin: true,
                permissions: {
                  PermissionKey.accountCreate: create,
                  PermissionKey.qrPaymentsReconcile: qr,
                  PermissionKey.financeReconcile: finance,
                },
              );
              expect(
                permissions.canReviewQrPayments(hasUk: mode.hasUk),
                create && (qr || (finance && mode != OrganizationFunction.rso)),
              );
              if (!finance || mode == OrganizationFunction.rso) {
                expect(MoneyPage.tabs(permissions, hasUk: mode.hasUk), isEmpty);
              }
            }
          }
        }
      }
    },
  );

  testWidgets('Переход в РСО закрывает открытую сверку по старому праву', (
    tester,
  ) async {
    final bank = _BankStub();
    await tester.pumpWidget(bank.app(const QrReviewScreen()));
    await tester.pumpAndSettle();
    expect(find.byKey(transferKey), findsOneWidget);
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(QrReviewScreen)),
      listen: false,
    );
    final old = scope.read(qrPaymentsProvider);
    scope
        .read(currentOrganizationFunctionProvider.notifier)
        .set(OrganizationFunction.rso);
    await tester.pumpAndSettle();
    expect(find.byKey(transferKey), findsNothing);
    expect(find.textContaining('нет права'), findsOneWidget);
    expect(scope.read(qrPaymentsProvider).canIssue, isTrue);
    expect(scope.read(qrPaymentsProvider).canReview, isFalse);
    await expectLater(old.reviews(0), throwsStateError);
    await expectLater(
      scope.read(qrPaymentsProvider).reviews(0),
      throwsStateError,
    );
    expect(bank.calls, hasLength(1));
  });

  test('Explicit API issuance only sends the document identifier', () async {
    final bank = _BankStub();
    final api = QrPaymentsService(bank.dio, canIssue: true, canReview: false);
    final bill = await api.issue(77);
    expect(bank.calls.single.data, {'payment_document_id': 77});
    expect(bank.calls.single.extra[skipAuthReplayExtraKey], true);
    expect(bill.bytes, cp1251Encode(payload));
  });

  testWidgets(
    'Receipt monitors its own reference using GET only and confirms once',
    (tester) async {
      tester.view.physicalSize = const Size(340, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final bank = _BankStub();
      int updates = 0;
      await tester.pumpWidget(bank.app(invoicePage(() => updates++)));
      await tester.pumpAndSettle();
      expect(bank.calls.single.path, '/qr-payments/invoices/$refCode');
      expect(find.text(refCode), findsOneWidget);
      expect(find.text('Ожидаем перевод'), findsOneWidget);
      expect(find.text('Получить QR-код'), findsNothing);
      expect(updates, 0);
      bank.latest = invoice('paid');
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text('Оплата зачислена в кассу'), findsOneWidget);
      expect(updates, 1);
      expect(bank.calls.length, 2);
      for (final req in bank.calls) {
        expect(req.method, 'GET');
        expect(req.headers['Cache-Control'], 'no-store');
        expect(req.extra[offlineNoStoreExtraKey], true);
        expect(req.extra[offlineSkipFallbackExtraKey], true);
        expect(req.extra[retrySkipExtraKey], true);
        expect(req.extra[httpOnlyExtraKey], true);
        expect(req.followRedirects, false);
      }
      await tester.pump(const Duration(minutes: 1));
      expect(bank.calls.length, 2);
    },
  );

  testWidgets('A changed session immediately hides the receipt status', (
    tester,
  ) async {
    final bank = _BankStub()..latest = invoice();
    await tester.pumpWidget(bank.app(invoicePage(() => fail('not confirmed'))));
    await tester.pumpAndSettle();
    expect(find.text(refCode), findsOneWidget);
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(QrInvoiceStatus)),
      listen: false,
    );
    scope.read(currentOrganizationProvider.notifier).set(2);
    await tester.pumpAndSettle();
    expect(find.text(refCode), findsNothing);
    await tester.pump(const Duration(seconds: 31));
    expect(bank.calls.single.method, 'GET');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Status recovers from a lost poll without retrying a write', (
    tester,
  ) async {
    final bank = _BankStub()..latest = invoice();
    int updates = 0;
    await tester.pumpWidget(bank.app(invoicePage(() => updates++)));
    await tester.pumpAndSettle();
    bank.failure = 502;
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.text('Нет связи для проверки перевода'), findsOneWidget);
    expect(updates, 0);
    bank.failure = null;
    bank.latest = invoice('paid');
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(updates, 1);
    expect(bank.calls.every((o) => o.method == 'GET'), isTrue);
  });

  for (final status in [403, 503]) {
    testWidgets('Receipt rejects stale bank code after HTTP $status', (
      tester,
    ) async {
      final bank = _BankStub()..latest = invoice();
      String? failure;
      await tester.pumpWidget(
        bank.app(
          invoicePage(
            () => fail('not confirmed'),
            onRejected: (msg) => failure = msg,
          ),
        ),
      );
      await tester.pumpAndSettle();
      bank.failure = status;
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(
        failure,
        contains(
          status == 403
              ? 'Доступ к платежам закрыт'
              : 'Сверка с банком отключена',
        ),
      );
      await tester.pump(const Duration(minutes: 1));
      expect(bank.calls.length, 2);
      expect(bank.calls.every((request) => request.method == 'GET'), isTrue);
    });
  }

  testWidgets('A payment for a different account cannot update the receipt', (
    tester,
  ) async {
    final bank = _BankStub()..latest = (invoice('paid')..['account_id'] = 9999);
    String? failure;
    await tester.pumpWidget(
      bank.app(
        invoicePage(
          () => fail('wrong account'),
          onRejected: (message) => failure = message,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(failure, isNotNull);
    expect(find.text('Оплата зачислена в кассу'), findsNothing);
    expect(bank.calls.single.method, 'GET');
  });

  testWidgets('Polling stops in the background and resumes on foreground', (
    tester,
  ) async {
    final bank = _BankStub()..latest = invoice();
    int updates = 0;
    await tester.pumpWidget(bank.app(invoicePage(() => updates++)));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    bank.latest = invoice('paid');
    await tester.pump(const Duration(minutes: 2));
    expect(bank.calls.length, 1);
    expect(updates, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(updates, 1);
    expect(bank.calls.length, 2);
  });

  testWidgets('No offline status or payment command', (tester) async {
    final bank = _BankStub();
    await tester.pumpWidget(
      bank.app(invoicePage(() => fail('not confirmed')), offline: true),
    );
    await tester.pumpAndSettle();
    expect(bank.calls, isEmpty);
    expect(find.text(refCode), findsNothing);
  });

  for (final status in ['review', 'superseded']) {
    testWidgets('Receipt refreshes a $status bill without a new payment', (
      tester,
    ) async {
      final bank = _BankStub()..latest = invoice(status);
      int refreshes = 0;
      await tester.pumpWidget(
        bank.app(
          invoicePage(
            () => fail('not confirmed'),
            onInvalidated: () => refreshes++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 1));
      expect(refreshes, 1);
      expect(bank.calls.single.method, 'GET');
    });
  }

  testWidgets('Сверка в чеке только для чтения не запрашивает счёт', (t) async {
    final bank = _BankStub();
    addTearDown(bank.dio.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(bank.dio),
          isOfflineProvider.overrideWithValue(false),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              isLoaded: true,
              permissions: {PermissionKey.accountRead: true},
            ),
          ),
        ],
        child: MaterialApp(
          home: invoicePage(() => fail('unexpected payment'), awaitingReview: true),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.pump(const Duration(minutes: 2));
    expect(find.text('$refCode · Перевод на сверке'), findsOneWidget);
    expect(bank.calls, isEmpty);
  });

  for (final outcome in ['partial', 'superseded']) {
    testWidgets('Сверка без события · при возврате из фона $outcome', (t) async {
      final bank = _BankStub()..latest = invoice('review');
      addTearDown(bank.dio.close);
      var payments = 0, invalidations = 0;
      await t.pumpWidget(
        bank.app(
          invoicePage(
            () => payments++,
            awaitingReview: true,
            onInvalidated: () => invalidations++,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('$refCode · Перевод на сверке'), findsOneWidget);
      expect(bank.calls, hasLength(1));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      bank.latest = invoice(outcome);
      if (outcome == 'partial') {
        bank.latest!['paid_kopecks'] = 150000;
        bank.latest!['booked_on'] = '2026-10-12';
      }
      await t.pump(const Duration(minutes: 2));
      expect(bank.calls, hasLength(1));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(find.text('$refCode · Перевод на сверке'), findsNothing);
      await t.pump(const Duration(minutes: 2));
      expect(payments, outcome == 'partial' ? 1 : 0);
      expect(invalidations, outcome == 'superseded' ? 1 : 0);
      expect(bank.calls, hasLength(2));
      expect(bank.calls.map((r) => r.method), everyElement('GET'));
    });
  }

  test(
    'Reject contradictory QR and unconfirmed amount, including cached replies',
    () async {
      final bank = _BankStub();
      final api = QrPaymentsService(bank.dio, canIssue: true, canReview: false);
      for (final obj in [
        invoice()..['amount_kopecks'] = 1,
        invoice()..['reference'] = 'INV-1111111111',
        invoice()..['qr_bytes'] = base64Encode(utf8.encode(payload)),
        invoice('paid')..['paid_kopecks'] = 0,
        invoice('paid')..['payment_document_id'] = 88,
      ]) {
        bank.latest = obj;
        await expectLater(api.latest(77), throwsFormatException);
      }
      bank.latest = invoice('paid');
      bank.dio.interceptors.add(
        InterceptorsWrapper(
          onResponse: (response, handler) {
            response.extra[offlineCacheExtraKey] = true;
            handler.next(response);
          },
        ),
      );
      await expectLater(api.latest(77), throwsFormatException);
      final count = bank.calls.length;
      await expectLater(api.find('../reviews'), throwsFormatException);
      await expectLater(api.reviews(0), throwsStateError);
      expect(bank.calls.length, count);
      api.close();
    },
  );

  testWidgets(
    'A cashier without reconciliation rights has no access to the queue',
    (tester) async {
      const permissions = PermissionSnapshot(
        isLoaded: true,
        permissions: {PermissionKey.accountCreate: true},
      );
      expect(
        documentActions(
          permissions,
          mobile: true,
          hasUk: true,
        ).values.expand((g) => g),
        isNot(contains(DocumentAction.qrTransfers)),
      );
      final bank = _BankStub();
      await tester.pumpWidget(bank.app(const QrReviewScreen(), review: false));
      await tester.pumpAndSettle();
      expect(bank.calls, isEmpty);
      expect(find.textContaining('нет права'), findsOneWidget);
    },
  );

  testWidgets('Blocked bank credits are read-only even for reconcilers', (
    tester,
  ) async {
    final bank = _BankStub()..canMatch = false;
    await tester.pumpWidget(bank.app(const QrReviewScreen()));
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(transferKey));
    expect(find.textContaining('Ручная привязка недоступна'), findsOneWidget);
    expect(find.byKey(const Key('qr-reference')), findsNothing);
    expect(bank.calls.single.method, 'GET');
  });

  test('Service rejects non-matchable credits before dispatch', () async {
    final bank = _BankStub()..canMatch = false;
    final api = QrPaymentsService(bank.dio, canIssue: true, canReview: true);
    final transfer = (await api.reviews(0)).items.single;
    final target = await api.find(refCode);
    await expectLater(
      api.match(transfer, target, 'Проверили реквизиты'),
      throwsFormatException,
    );
    expect(bank.calls.every((o) => o.method == 'GET'), isTrue);
  });

  test('Legacy and server-issued QR preserve their declared code page', () {
    final data = cp1251Encode(payload);
    expect(BankQrImage.receipt(text: payload, size: 180).bytes, data);
    expect(
      BankQrImage.receipt(
        text: payload,
        size: 180,
        base64Bytes: base64Encode(data),
      ).bytes,
      data,
    );
    final utf = payload.replaceFirst('ST00011', 'ST00012');
    expect(BankQrImage.receipt(text: utf, size: 180).bytes, utf8.encode(utf));
  });

  testWidgets('Новый поиск счёта после обрыва не ждёт прежний ответ', (
    t,
  ) async {
    final bank = _BankStub();
    addTearDown(bank.dio.close);
    await _lookup(t, bank);
    final scope = ProviderScope.containerOf(
      t.element(find.byType(MaterialApp)),
      listen: false,
    );
    final old = Completer<void>();
    final fresh = Completer<void>();
    var reads = 0;
    bank.dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) async {
          if (response.requestOptions.path.endsWith(refCode)) {
            await (++reads == 1 ? old : fresh).future;
          }
          handler.next(response);
        },
      ),
    );
    final lookup = find.widgetWithText(OutlinedButton, 'Найти счёт');
    await t.ensureVisible(lookup);
    await t.pumpAndSettle();
    await t.tap(lookup);
    await t.pump(const Duration(milliseconds: 100));
    expect(reads, 1);
    bank.disconnected = true;
    scope.invalidate(isOfflineProvider);
    await t.pump();
    bank.disconnected = false;
    scope.invalidate(isOfflineProvider);
    await t.pumpAndSettle();
    expect(reads, 1);
    expect(t.widget<OutlinedButton>(lookup).onPressed, isNotNull);
    bank.latest = invoice()..['personal_account'] = 'updated';
    await t.ensureVisible(lookup);
    await t.pumpAndSettle();
    await t.tap(lookup);
    await t.pump(const Duration(milliseconds: 100));
    expect(reads, 2);
    old.complete();
    await t.pump(const Duration(milliseconds: 50));
    expect(t.widget<OutlinedButton>(lookup).onPressed, isNull);
    expect(find.text('ЛС 0077-1'), findsNothing);
    fresh.complete();
    await t.pumpAndSettle();
    expect(find.text('ЛС updated'), findsOneWidget);
    expect(bank.calls.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets('Обрыв во время привязки не повторяет POST', (t) async {
    final bank = _BankStub()..matchFailure = 504;
    addTearDown(bank.dio.close);
    await _lookup(t, bank);
    final scope = ProviderScope.containerOf(
      t.element(find.byType(MaterialApp)),
      listen: false,
    );
    await t.drag(find.byType(ListView), const Offset(0, -400));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const Key('qr-reason')),
      'Сверены реквизиты платежа',
    );
    await t.pumpAndSettle();
    await tap(t, find.byType(CheckboxListTile));
    final delayed = Completer<void>();
    bank.dio.interceptors.add(
      InterceptorsWrapper(
        onError: (error, handler) async {
          if (error.requestOptions.method == 'POST') await delayed.future;
          handler.next(error);
        },
      ),
    );
    final submit = find.byKey(const Key('qr-match'));
    await t.ensureVisible(submit);
    await t.pumpAndSettle();
    await t.tap(submit);
    await t.pump(const Duration(milliseconds: 100));
    int writes() => bank.calls.where((o) => o.method == 'POST').length;
    expect(writes(), 1);
    bank.disconnected = true;
    scope.invalidate(isOfflineProvider);
    await t.pump();
    bank.disconnected = false;
    scope.invalidate(isOfflineProvider);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(submit, findsNothing);
    final lookup = find.widgetWithText(OutlinedButton, 'Найти счёт');
    expect(t.widget<OutlinedButton>(lookup).onPressed, isNull);
    delayed.complete();
    await t.pumpAndSettle();
    expect(find.textContaining('проверьте результат сверки'), findsOneWidget);
    expect(t.widget<OutlinedButton>(lookup).onPressed, isNull);
    expect(writes(), 1);
  });

  testWidgets('Even a one-kopeck mismatch blocks posting', (tester) async {
    final bank = _BankStub()..amount = 150000;
    await _lookup(tester, bank);
    expect(find.textContaining('Суммы различаются'), findsOneWidget);
    expect(find.byKey(const Key('qr-match')), findsNothing);
    expect(bank.calls.every((o) => o.method == 'GET'), isTrue);
  });

  for (final failure in [null, 504]) {
    testWidgets(
      'Match requires explicit confirmation. No replay if response lost (HTTP $failure)',
      (tester) async {
        final bank = _BankStub()..matchFailure = failure;
        await _lookup(tester, bank);
        await tester.drag(find.byType(ListView), const Offset(0, -400));
        await tester.pumpAndSettle();
        final submit = find.byKey(const Key('qr-match'));
        expect(tester.widget<FilledButton>(submit).onPressed, isNull);
        await tester.enterText(
          find.byKey(const Key('qr-reason')),
          'Сверены реквизиты платежа',
        );
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(submit).onPressed, isNull);
        await tap(tester, find.byType(CheckboxListTile));
        await tap(tester, submit);
        final match = bank.calls.where((o) => o.method == 'POST').single;
        expect(match.path, '/qr-payments/reviews/44/match');
        expect(match.data, {
          'reference': refCode,
          'reason': 'Сверены реквизиты платежа',
        });
        expect(match.extra[skipAuthReplayExtraKey], true);
        expect(submit, findsNothing);
        expect(
          find.textContaining(
            failure == null ? 'Нет переводов' : 'проверьте результат сверки',
          ),
          findsOneWidget,
        );
      },
    );
  }
}
