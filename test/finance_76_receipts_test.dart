import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/receipts/screens.dart';
import 'package:teploservice_flutter/models/cashier_detail_models.dart';
import 'package:teploservice_flutter/models/whatsapp_broadcast_models.dart';
import 'package:teploservice_flutter/widgets/whatsapp_payment_preview.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/qr_payments/invoice_status.dart';
import 'package:teploservice_flutter/screens/qr_payments/review_screen.dart';
import 'package:teploservice_flutter/services/cashier_service.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/qr_payments_service.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/utils/cp1251.dart';

const _code = 'INV-AB12345XYZ';
const _reason = 'Назначение и получатель сверены с выпиской';
const _purpose = 'ST00011|Name=ТСН Тест|Sum=320000|Purpose=$_code Оплата';
const _day = '2026-12-01';

class _Local implements HttpClientAdapter {
  late final dio = Dio()..httpClientAdapter = this;
  late final finance = FinanceApi(dio);
  RouteSettings? target;
  final writes = <RequestOptions>[];
  String status = 'pending';
  bool second = false, fail = false, stale = false, matched = false;
  int get amount => second ? 320000 : 300000;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? stream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    final result = switch (path) {
      '/qr-payments/invoices/$_code' => {
        'payment_document_id': 9,
        'account_id': 7,
        'personal_account': '000124',
        'period': _day,
        'amount_kopecks': 320000,
        'reference': _code,
        'status': status,
        'paid_kopecks': status == 'partial' ? 300000 : 0,
        'booked_on': status == 'partial' ? _day : null,
        'payment_method': 'bank',
        'qr_string': _purpose,
        'qr_bytes': base64Encode(cp1251Encode(_purpose)),
      },
      '/qr-payments/reviews' => {
        'items': [
          {
            'id': 42,
            'amount_kopecks': amount,
            'booked_on': _day,
            'reference': _code,
            'reason': second ? 'Повторный перевод' : 'Суммы различаются',
            'purpose': _code,
            'can_resolve': true,
          },
        ],
        'total': 1,
      },
      '/qr-payments/reviews/decisions' => {
        'items': [
          {
            'action': 'partial',
            'amount_kopecks': 300000,
            'bank_id': 'bank-1',
            'reference': _code,
            'reason': _reason,
            'decided_at': '2026-12-01T10:00:00+00:00',
            'actor_id': 1,
            'reviewer_name': 'Петрова Анна',
            'payment_id': 31,
            'entry_id': 17,
            'statement_id': 58,
          },
        ],
        'has_more': false,
      },
      '/qr-payments/reviews/42/options' => {
        'review_id': 42,
        'bank_id': 'bank-1',
        'booked_on': _day,
        'invoice_kopecks': 320000,
        'amount_kopecks': stale ? amount + 1 : amount,
        'debt_kopecks': second ? 0 : 320000,
        'personal_account': '000124',
        'reference': _code,
        'payment_document_id': 9,
        'entry_id': 17,
        'statement_id': 58,
        'actions': [second ? 'advance' : 'partial', 'refund', 'clarify'],
        'directions': ['uk', 'common'],
        'revision': 'a' * 64,
      },
      '/qr-payments/reviews/42/resolve' => {
        'review_id': 42,
        'bank_id': 'bank-1',
        'entry_id': 17,
        'amount_kopecks': amount,
        'actor_id': 1,
        'action': options.data['action'],
        'reason': options.data['reason'],
        'payment_id': ['partial', 'advance'].contains(options.data['action'])
            ? 31
            : null,
      },
      '/finance/receipts/payments/31' => {
        'id': 31,
        'amount_cents': 320001,
        'advance_cents': 0,
        'payment_date': _day,
        'payment_document_id': 9,
        'entry_id': matched ? 17 : null,
        'channel': 'bank_qr',
        'method': 'bank',
        'status': 'bank',
        'account_number': '000124',
        'candidate_id': 58,
        'candidate_status': matched ? 'matched' : 'pending',
        'services': [
          {'label': 'Отопление', 'amount_cents': 320001},
        ],
        'qr_journey': {
          'reference': _code,
          'movement_status': matched ? 'posted' : 'pending',
          'payment_id': 31,
          'payment_status': 'credited',
          'entry_id': matched ? 17 : null,
          'day_status': matched ? 'matched' : 'pending',
          'day': _day,
          'checked_at': matched ? '2026-12-02T09:30:00+03:00' : null,
          'reviewer_name': 'Петрова Анна',
        },
      },
      _ => throw StateError(path),
    };
    if (options.method == 'POST') writes.add(options);
    return ResponseBody.fromString(
      jsonEncode(result),
      fail && options.method == 'POST' ? 503 : 200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}

Future<void> _show(
  WidgetTester t,
  _Local local,
  Widget page, {
  bool dark = false,
  bool post = true,
  bool offline = false,
}) async {
  t.view.physicalSize = const Size(320, 640);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(local.dio),
        financeApiProvider.overrideWithValue(local.finance),
        isOfflineProvider.overrideWithValue(offline),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            permissions: {
              'account.create': true,
              'account.read': true,
              'finance.read': true,
              'finance.reconcile': true,
              'finance.post': post,
            },
          ),
        ),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: page,
        onGenerateRoute: (settings) {
          local.target = settings;
          return MaterialPageRoute<void>(builder: (_) => const Scaffold());
        },
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.7)),
          child: child!,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _reveal(WidgetTester t, Finder target) async {
  if (!target.tryEvaluate()) {
    await t.scrollUntilVisible(
      target,
      180,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await _reveal(t, target);
  await t.tap(target);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _open(WidgetTester t, _Local local, {bool post = true}) async {
  await _show(t, local, const QrReviewScreen(), dark: true, post: post);
  await _tap(t, find.byKey(const Key('qr-transfer-42')));
}

Future<void> _resolve(WidgetTester t, String label, {bool post = false}) async {
  await _tap(t, find.text(label));
  if (post) await _tap(t, find.text('Управление домами'));
  final field = find.byKey(const Key('qr-decision-reason'));
  await _reveal(t, field);
  await t.enterText(field, _reason);
  await t.pumpAndSettle();
  await _tap(t, find.byType(CheckboxListTile));
  await _tap(t, find.text('Подтвердить · $label'));
}

void main() {
  testWidgets(
    '57. До подтверждения ожидаем банк, частичный зачёт обновляет долг',
    (t) async {
      final local = _Local();
      int updates = 0;
      await _show(
        t,
        local,
        Scaffold(
          body: QrInvoiceStatus(
            documentId: 9,
            accountId: 7,
            account: '000124',
            debtKopecks: 320000,
            reference: _code,
            onPaid: () => updates++,
            onInvalidated: () => fail('unexpected invalidation'),
            onRejected: (msg) => fail(msg),
          ),
        ),
      );
      expect(find.text('Ожидаем банк'), findsOneWidget);
      expect(updates, 0);
      local.status = 'partial';
      await t.pump(const Duration(seconds: 31));
      await t.pumpAndSettle();
      expect(updates, 1);
      expect(local.writes, isEmpty);
      expect(find.textContaining('Частичная оплата учтена'), findsOneWidget);
    },
  );

  for (final checked in [false, true]) {
    testWidgets('58. Оплата по QR, журнал и подпись дня раздельно · $checked', (
      t,
    ) async {
      final local = _Local()..matched = checked;
      await _show(
        t,
        local,
        const CashReceiptScreen(paymentId: 31),
        dark: checked,
      );
      expect(find.text('Банк · QR · Оплата учтена'), findsOneWidget);
      expect(find.text('Наличные в смене не меняются.'), findsOneWidget);
      if (checked) {
        expect(find.text('Приход в журнале № 17'), findsOneWidget);
        expect(find.textContaining('Петрова Анна'), findsOneWidget);
        expect(find.textContaining('02.12.2026'), findsOneWidget);
        await _tap(t, find.text('Движение № 17'));
        expect(local.target?.name, '/finance/entry');
        expect(local.target?.arguments, 17);
      } else {
        expect(find.textContaining('ждёт сопоставления'), findsOneWidget);
        expect(find.text('Сверка дня не завершена'), findsOneWidget);
        expect(find.textContaining('Петрова'), findsNothing);
        await _tap(t, find.text('Банковская сверка'));
        expect(local.target?.arguments, 58);
      }
    });
  }

  testWidgets('59. Зачёт на 3000 без передачи суммы с телефона', (t) async {
    final local = _Local();
    await _open(t, local);
    await _reveal(t, find.text('Частичный зачёт'));
    expect(
      find.textContaining('останется долг ${formatMoney(20000)}'),
      findsOneWidget,
    );
    await _resolve(t, 'Частичный зачёт', post: true);
    final request = local.writes.single;
    expect(request.data, {
      'action': 'partial',
      'reason': _reason,
      'revision': 'a' * 64,
      'direction': 'uk',
    });
    expect(request.extra[retrySkipExtraKey], true);
    expect(request.extra[offlineNoStoreExtraKey], true);
    expect(request.extra[offlineSkipFallbackExtraKey], true);
    await _tap(t, find.text('Оплата № 31'));
    expect(local.target?.name, '/finance/payment');
    expect(local.target?.arguments, 31);
  });

  testWidgets('59. Запрет без права проведения', (t) async {
    final local = _Local();
    await _open(t, local, post: false);
    await _reveal(t, find.text('Передать на возврат'));
    expect(find.text('Частичный зачёт'), findsNothing);
    expect(local.writes, isEmpty);
  });

  testWidgets('59. Поменялась сумма — форма закрыта', (t) async {
    final local = _Local()..stale = true;
    await _open(t, local);
    expect(find.text('Частичный зачёт'), findsNothing);
    expect(find.textContaining('Не удалось проверить'), findsOneWidget);
    expect(local.writes, isEmpty);
  });

  testWidgets(
    '60. Возврат только как решение, без повторной отправки после сбоя',
    (t) async {
      final local = _Local()
        ..second = true
        ..fail = true;
      await _open(t, local);
      await _reveal(t, find.text('Зачислить аванс'));
      expect(find.text('Зачислить аванс'), findsOneWidget);
      expect(find.text('Частичный зачёт'), findsNothing);
      await _resolve(t, 'Передать на возврат');
      expect(local.writes.single.data, {
        'action': 'refund',
        'reason': _reason,
        'revision': 'a' * 64,
      });
      await _reveal(t, find.text('Вернуться к сверке'));
      expect(find.text('Подтвердить · Передать на возврат'), findsNothing);
    },
  );

  testWidgets('60. Принятое решение видно с автором, основанием и движением', (
    t,
  ) async {
    final local = _Local();
    await _show(t, local, const QrReviewScreen());
    await _tap(t, find.text('Принятые решения'));
    await _reveal(t, find.text(_reason));
    expect(find.textContaining('Петрова Анна'), findsOneWidget);
    expect(find.textContaining('Номер банка bank-1'), findsOneWidget);
    await _tap(t, find.text('Движение № 17'));
    expect(local.target?.name, '/finance/entry');
    expect(local.writes, isEmpty);
  });

  testWidgets('60. Офлайн только подсказка, без очереди', (t) async {
    final local = _Local();
    await _show(t, local, const QrReviewScreen(), offline: true);
    expect(find.textContaining('только при подключении'), findsOneWidget);
    expect(local.writes, isEmpty);
  });

  test(
    '61. На локальной и кэшированной квитанции платёжный QR скрыт',
    () async {
      final details = CashierDocumentDetails.fromJson({
        'id': 9,
        'account_number': '000124',
        'period_date': _day,
        'totals': {'debt_end': 3200},
      });
      final local = ReceiptDataModel.fromLocalDetails(
        details,
        allowPaymentQr: false,
      );
      expect(local.qrString, isNull);
      expect(local.qrError, contains('получателей'));
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  extra: {offlineCacheExtraKey: true},
                  data: {
                    'doc_id': 9,
                    'total_debt': 3200,
                    'qr_string': _purpose,
                    'qr_bytes': 'aabb',
                    'qr_reference': _code,
                  },
                ),
              );
            },
          ),
        );
      final cached = await CashierService(dio).getReceiptData(9);
      expect(
        [cached.qrString, cached.qrReference, cached.qrBytesBase64],
        [null, null, null],
      );
      expect(cached.qrError, contains('получателей'));
    },
  );

  testWidgets(
    '61. В предпросмотре рассылки есть причина исключения документа',
    (t) async {
      final preview = WhatsappPreviewResponse.fromJson({
        'payment_excluded': {'payees': 1},
        'total_recipients': 0,
      });
      await _show(
        t,
        _Local(),
        Scaffold(
          body: SingleChildScrollView(
            child: WhatsappPaymentPreview(
              preview: preview,
              loading: false,
              schedule: '',
              error: null,
              onRefresh: null,
            ),
          ),
        ),
      );
      expect(
        find.textContaining('разделите суммы по получателям'),
        findsOneWidget,
      );
      expect(
        find.textContaining('разные или неполные реквизиты — 1'),
        findsOneWidget,
      );
    },
  );

  test(
    '61. Пакетный предпросмотр и PDF сохраняют только информационные коды',
    () {
      final item = <String, dynamic>{
        'doc_id': 9,
        'total_debt': 3200,
        'qr_reference': _code,
        'qr_string': _purpose,
        'qr_bytes': 'aabb',
        'info_qrs': [
          {'title': 'Кабинет', 'url': 'https://example.invalid/portal'},
        ],
      };
      final original = ReceiptDataModel.fromJson(item);
      final print = original.offlinePrintCopy;
      expect(original.qrString, isNotNull);
      expect(
        [print.qrString, print.qrBytesBase64, print.qrReference],
        [null, null, null],
      );
      expect(print.infoQrs, hasLength(1));
      expect(ReceiptDataModel.suppressOfflinePaymentQr(item), true);
      expect(item['qr_string'], isNull);
      expect(item['qr_bytes'], isNull);
      expect(item['info_qrs'], hasLength(1));
    },
  );

  test('61. Выводится инструкция без чужих данных', () {
    final options = RequestOptions(path: '/qr-payments/invoices');
    final error = DioException(
      requestOptions: options,
      response: Response(
        requestOptions: options,
        statusCode: 409,
        data: {'detail': 'Разделите начисления secret'},
      ),
    );
    expect(qrFailure(error), contains('разделите суммы'));
    expect(qrFailure(error), isNot(contains('secret')));
  });
}
