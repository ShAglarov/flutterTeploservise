import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/finance/destinations.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/finance/payroll/payments.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';

import 'finance_payroll_sync_fake.dart';

typedef _Map = Map<String, dynamic>;

// Each widget test runs in a separate FakeAsync zone. Never chain its futures
// to a previously disposed test zone through the app-wide platform lock.
Future<T> _isolated<T>(Future<T> Function() action) => action();

class _Rights extends PermissionStateNotifier {
  _Rights(this.permissions);
  final Map<String, bool> permissions;
  @override
  PermissionSnapshot build() =>
      PermissionSnapshot(isLoaded: true, permissions: permissions);
  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

class _OtherPaymentSnapshot extends PayrollSyncFake {
  @override
  DateTime? snapshotFor(Iterable<String> keys) =>
      keys.contains(
        financeReadKey('/payroll/payments', query: {'payment_id': 7}),
      )
      ? snapshotTime
      : null;
}

class _Api extends FinanceApi {
  _Api() : super(Dio());
  final calls = <(String, _Map)>[];
  final reads = <(String, _Map?)>[];
  int contractVersion = 2;
  int reviewVersion = 1;
  bool failAfterPosting = false;
  bool failBeforePosting = false;
  String? savedBeforePost;
  final otherPayments = <_Map>[];
  _Map payment = {
    'id': 20,
    'version': 3,
    'sheet_id': 8,
    'account_id': 4,
    'account_name': 'Банк',
    'amount_cents': 2000000,
    'paid_cents': 0,
    'refunded_cents': 0,
    'sheet_cents': 10000000,
    'actions': ['paid', 'rejected', 'transit'],
    'kind': 'bank',
    'basis': 'Ведомость',
    'name': 'Мира Мирова',
    'user_id': 5,
    'contract_id': 7,
    'number': 'Р-3',
    'status': 'prepared',
    'debt_cents': 6000000,
    'balance_cents': 3350000,
    'allocations': [
      {'period': '2026-04', 'amount_cents': 2000000, 'due_on': '2026-05-06'},
    ],
  };

  @override
  Future<dynamic> get(String path, {_Map? query}) async {
    reads.add((path, query));
    if (failBeforePosting && query?['request_key'] != null) return <_Map>[];
    return switch (path) {
      '/context' => {'today': '2026-06-02', 'organization_id': 1},
      '/payroll/payment-reviews/3' => {
        'version': reviewVersion,
        'payment_id': 20,
        'sheet_id': 8,
        'request_key': 'review-01',
        'found': false,
        'checked_at': '2026-06-02T10:00:0$reviewVersion.000Z',
      },
      '/payroll/payment-accounts' => [
        {'id': 4, 'kind': 'bank', 'name': 'Банк', 'cashiers': []},
        {'id': 6, 'kind': 'transit', 'name': 'В пути', 'cashiers': []},
      ],
      '/payroll/payments' => [payment, ...otherPayments],
      '/payroll/cards' => {
        'today': '2026-06-02',
        'contracts': [
          {
            'id': 7,
            'version': contractVersion,
            'number': 'Р-3',
            'kind': 'staff',
            'user_id': 5,
            'account_id': 4,
            'name': 'Мира Мирова',
            'debt_cents': 6000000,
            'reserved_cents': 1000000,
            'available_cents': 5000000,
            'accruals': [
              {
                'month': '2026-04-01',
                'part': 'final',
                'net_cents': 6000000,
                'paid_cents': 0,
                'reserved_cents': 1000000,
                'accrued_on': '2026-04-30',
              },
            ],
          },
        ],
      },
      _ => throw ArgumentError(path),
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    final body = data! as _Map;
    calls.add((path, body));
    if (body['action'] == 'paid') {
      savedBeforePost = (await appSecureStorage.readAll()).values.single;
    }
    if (path == '/payroll/payments/20/review') {
      payment.addAll({'actions': [], 'review': 'review'});
      return {
        'state': 'open',
        'payment_id': 20,
        'checked_at': '2026-06-02T10:00:00Z',
      };
    }
    if (failBeforePosting) {
      throw DioException(
        requestOptions: RequestOptions(path: path, method: 'POST'),
      );
    }
    if (path.endsWith('/preview')) {
      return [
        {
          ...payment,
          'id': null,
          'status': 'preview',
          'preview_token': 'a' * 64,
        },
      ];
    }
    if (path == '/payroll/payments') return [payment];
    if (path.endsWith('/transit')) {
      payment = {
        ...payment,
        'status': 'transit',
        'version': 4,
        'actions': ['paid', 'rejected'],
      };
      return [payment];
    }
    final refund = body['action'] == 'refund';
    payment = {
      ...payment,
      'status': 'paid',
      'version': 4,
      'actions': ['refund'],
      'entry_id': 45,
      'paid_cents': refund ? 1300000 : 2000000,
      'refunded_cents': refund ? 700000 : 0,
      'document': body['document'],
      'occurred_on': body['occurred_on'],
    };
    if (failAfterPosting) {
      throw DioException(
        requestOptions: RequestOptions(path: path, method: 'POST'),
      );
    }
    return payment;
  }
}

Future<void> _open(
  WidgetTester tester,
  _Api api, {
  bool draft = false,
  bool narrow = false,
  bool register = false,
  int? entryId,
  int org = 1,
  int user = 7,
  bool platformLock = false,
  Future<T> Function<T>(Future<T> Function())? storageLock,
  _Rights? rights,
}) async {
  tester.view.physicalSize = narrow
      ? const Size(340, 750)
      : const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        if (!platformLock)
          payrollStorageLockProvider.overrideWithValue(
            storageLock ?? _isolated,
          ),
        currentOrganizationProvider.overrideWithBuild((_, _) => org),
        offlineIdentityProvider.overrideWithBuild(
          (_, _) =>
              (org: org, user: user, folder: 'server_${org}_$user', suffix: ''),
        ),
        permissionStateProvider.overrideWith(
          () =>
              rights ??
              _Rights({'payroll.pay': true, 'finance.reconcile': true}),
        ),
      ],
      child: MaterialApp(
        theme: narrow ? ThemeData.dark() : null,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(narrow ? 1.6 : 1)),
          child: child!,
        ),
        home: PayrollPaymentsScreen(
          contractId: draft ? 7 : null,
          entryId: entryId,
          paymentId: draft || register || entryId != null ? null : 20,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == label,
  );
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

PayrollSyncFake _sync(_Api api) {
  final sync = PayrollSyncFake();
  bindFinanceSync(api, sync);
  addTearDown(sync.dispose);
  return sync;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets(
    'Потеря сети под блокировкой сохраняет исходную квитанцию без повторной выдачи',
    (tester) async {
      final prior = _Api()..failAfterPosting = true;
      await _open(tester, prior);
      await _tap(tester, 'Подтвердить выдачу');
      await _enter(tester, 'Подтверждение исполнения банка', 'Б-33');
      await _tap(tester, 'Банк подтвердил выплату получателю');
      await _tap(tester, 'Подтвердить операцию');
      final key = prior.calls.single.$2['request_key'];
      final saved = Map.of(await appSecureStorage.readAll());
      await tester.pumpWidget(const SizedBox.shrink());
      await appSecureStorage.deleteAll();

      final api = _Api();
      final sync = _sync(api);
      bool disconnect = false;
      Future<T> lock<T>(Future<T> Function() task) async {
        final result = await task();
        if (disconnect) sync.update(offline: true);
        return result;
      }

      await _open(tester, api, storageLock: lock);
      await _tap(tester, 'Подтвердить выдачу');
      await _enter(tester, 'Подтверждение исполнения банка', 'Б-33');
      await _tap(tester, 'Банк подтвердил выплату получателю');
      await appSecureStorage.write(
        key: saved.keys.single,
        value: saved.values.single,
      );
      disconnect = true;
      await _tap(tester, 'Подтвердить операцию');
      expect(api.calls, isEmpty);
      expect(find.textContaining(key), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      sync.update(denied: true);
      await tester.pumpAndSettle();
      expect(find.textContaining(key), findsNothing);
      expect(await appSecureStorage.readAll(), saved);
    },
  );

  testWidgets(
    'Пока открыт календарь, обновления объединяются и догоняют после закрытия',
    (tester) async {
      final api = _Api();
      final sync = _sync(api);
      await _open(tester, api);
      await _tap(tester, 'Подтвердить выдачу');
      await _enter(tester, 'Подтверждение исполнения банка', 'Б-33');
      await _tap(tester, 'Дата факта');
      final before = api.reads.length;
      sync.changed();
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.reads, hasLength(before));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(api.reads, hasLength(before + 2));
      expect(find.text('Б-33'), findsOneWidget);
      expect(api.calls, isEmpty);
    },
  );

  testWidgets(
    'Событие меняет выплаты без сброса поиска и закрывает доступ при запрете',
    (tester) async {
      final api = _Api();
      final sync = _sync(api);
      await _open(tester, api, register: true);
      await _enter(tester, 'Получатель, статус, счёт или номер', 'Мира');
      api.payment = {...api.payment, 'name': 'Мира Обновлённая'};
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('Мира'), findsOneWidget);
      expect(find.textContaining('Мира Обновлённая'), findsOneWidget);
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      sync.update(offline: true, pending: 1);
      await tester.pumpAndSettle();
      expect(find.text('Без сети'), findsOneWidget);
      await _tap(tester, 'На проверке · 1');
      expect(sync.queueOpens, 1);
      sync.update(denied: true);
      await tester.pumpAndSettle();
      expect(find.textContaining('Мира Обновлённая'), findsNothing);
      expect(find.textContaining('Доступ изменился'), findsOneWidget);
      expect(api.calls, isEmpty);
    },
  );

  testWidgets(
    'Обновление ведомости сохраняет сумму и поясняет изменение условий только при новой версии',
    (tester) async {
      final api = _Api();
      final sync = _sync(api);
      await _open(tester, api, draft: true);
      await _enter(tester, 'Основание ведомости', 'Апрель');
      await _tap(tester, 'Часть суммы');
      await _enter(tester, 'Сумма, ₽', '1650,20');
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Данные ведомости изменились'), findsNothing);
      api.contractVersion++;
      sync.changed();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Данные ведомости изменились'),
        findsOneWidget,
      );
      expect(find.text('Апрель'), findsOneWidget);
      expect(find.text('1650,20'), findsOneWidget);
      sync.update(offline: true);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Проверить распределение'),
            )
            .onPressed,
        isNull,
      );
      expect(api.calls, isEmpty);
    },
  );

  testWidgets(
    'Введённый документ и подтверждение сохраняются, новая версия запрещает отправку',
    (tester) async {
      final api = _Api();
      final sync = _sync(api);
      await _open(tester, api);
      await _tap(tester, 'Подтвердить выдачу');
      await _enter(tester, 'Подтверждение исполнения банка', 'Б-33');
      await _tap(tester, 'Банк подтвердил выплату получателю');
      sync.changed();
      await tester.pumpAndSettle();
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );
      expect(find.textContaining('Данные выплаты изменились'), findsNothing);
      sync.update(offline: true);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Подтвердить операцию'),
            )
            .onPressed,
        isNull,
      );
      api.payment = {...api.payment, 'version': 4};
      sync.update(offline: false);
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Данные выплаты изменились'), findsOneWidget);
      expect(find.text('Б-33'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Подтвердить операцию'),
            )
            .onPressed,
        isNull,
      );
      expect(api.calls, isEmpty);
    },
  );

  testWidgets(
    'Синхронизация проверяет код, квитанцию снимает только явная проверка онлайн',
    (tester) async {
      final api = _Api()..failAfterPosting = true;
      final sync = _sync(api);
      await _open(tester, api);
      await _tap(tester, 'Подтвердить выдачу');
      await _enter(tester, 'Подтверждение исполнения банка', 'Б-33');
      await _tap(tester, 'Банк подтвердил выплату получателю');
      await _tap(tester, 'Подтвердить операцию');
      final key = api.calls.single.$2['request_key'];
      final saved = Map.of(await appSecureStorage.readAll());
      sync.update(offline: true);
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.reads.where((r) => r.$2?['request_key'] == key), isEmpty);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Проверить результат'),
            )
            .onPressed,
        isNull,
      );
      expect(await appSecureStorage.readAll(), saved);
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      sync.update(offline: false);
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining(key), findsOneWidget);
      expect(api.reads.any((r) => r.$2?['request_key'] == key), isTrue);
      expect(await appSecureStorage.readAll(), saved);
      await _tap(tester, 'Проверить результат');
      expect(await appSecureStorage.readAll(), isEmpty);
      expect(api.calls, hasLength(1));
    },
  );

  testWidgets('Проверка по номеру не сбрасывает выбор при повторном чтении', (
    tester,
  ) async {
    final api = _Api();
    final sync = _sync(api);
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          financeApiProvider.overrideWithValue(api),
          permissionStateProvider.overrideWith(
            () => _Rights({'payroll.manage': true}),
          ),
        ],
        child: const MaterialApp(home: PaymentReviewScreen(reviewId: 3)),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, 'Деньги не передавались');
    await _tap(tester, 'Факт передачи проверен по документам');
    sync.changed();
    await tester.pumpAndSettle();
    expect(api.reads, hasLength(2));
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    expect(find.byType(FinanceSyncBar), findsOneWidget);
    sync.update(offline: true);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Завершить сверку'),
          )
          .onPressed,
      isNull,
    );
    sync.update(offline: false);
    api.reviewVersion++;
    sync.changed();
    await tester.pumpAndSettle();
    expect(find.textContaining('Состояние сверки изменилось'), findsOneWidget);
    expect(api.calls, isEmpty);
  });

  testWidgets(
    'Без подтверждённого владельца защищённого хранилища выдача не отправляется',
    (tester) async {
      final api = _Api();
      await _open(tester, api, user: 0);
      await _tap(tester, 'Подтвердить выдачу');
      await _enter(tester, 'Подтверждение исполнения банка', 'Б-33');
      await _tap(tester, 'Банк подтвердил выплату получателю');
      await _tap(tester, 'Подтвердить операцию');
      expect(api.calls, isEmpty);
      expect(await appSecureStorage.readAll(), isEmpty);
      expect(find.textContaining('Выплата не отправлена'), findsOneWidget);
    },
  );

  testWidgets(
    'Перезапуск сохраняет только номер и версию для своего сотрудника и УК',
    (tester) async {
      final api = _Api()..failAfterPosting = true;
      await _open(tester, api, platformLock: true);
      await _tap(tester, 'Подтвердить выдачу');
      await _enter(tester, 'Подтверждение исполнения банка', 'Б-33');
      await _tap(tester, 'Банк подтвердил выплату получателю');
      await _tap(tester, 'Подтвердить операцию');
      final key = api.calls.single.$2['request_key'];
      expect(jsonDecode(api.savedBeforePost!), [
        {'payment_id': 20, 'version': 3, 'request_key': key},
      ]);
      final saved = Map.of(await appSecureStorage.readAll());
      expect(saved.values.single, api.savedBeforePost);
      for (final (org, user) in [(2, 7), (1, 8)]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await _open(tester, api, org: org, user: user, platformLock: true);
        expect(find.text('Проверить выдачу по номеру'), findsNothing);
        expect(find.textContaining(key), findsNothing);
        expect(await appSecureStorage.readAll(), saved);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await _open(tester, api, platformLock: true);
      expect(find.textContaining(key), findsOneWidget);
      expect(find.text('Оформить возврат'), findsNothing);
      await _tap(tester, 'Проверить выдачу по номеру');
      expect(api.reads.where((r) => r.$2?['request_key'] == key), hasLength(1));
      expect(api.calls, hasLength(1));
      expect(find.text('Операция № 45'), findsOneWidget);
      expect(await appSecureStorage.readAll(), isEmpty);
    },
  );

  testWidgets(
    'Неизвестная выдача передаётся по исходному номеру без повторной оплаты',
    (tester) async {
      final api = _Api()..failBeforePosting = true;
      await _open(tester, api);
      await _tap(tester, 'Подтвердить выдачу');
      await _enter(tester, 'Подтверждение исполнения банка', 'Б-33');
      await _tap(tester, 'Банк подтвердил выплату получателю');
      await _tap(tester, 'Подтвердить операцию');
      expect(find.text('Передать бухгалтеру на сверку'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await _open(tester, api);
      expect(find.text('Подтвердить выдачу'), findsNothing);
      await _tap(tester, 'Проверить выдачу по номеру');
      expect(find.textContaining('Отправить ту же запись'), findsNothing);
      final key = api.calls.single.$2['request_key'];
      expect(api.reads.last.$2, {'request_key': key});
      await _tap(tester, 'Передать бухгалтеру на сверку');
      expect(find.textContaining('Задача передана'), findsOneWidget);
      expect(find.textContaining('Последняя проверка ·'), findsOneWidget);
      expect(api.calls.map((c) => c.$1), [
        '/payroll/payments/20/action',
        '/payroll/payments/20/review',
      ]);
      expect(api.calls.last.$2, {'request_key': key, 'version': 3});
      expect(await appSecureStorage.readAll(), isEmpty);
      await _tap(tester, 'К списку для сверки');
      expect(find.textContaining('Выдача на сверке'), findsOneWidget);
      expect(find.text('Подтвердить выдачу'), findsNothing);
    },
  );

  testWidgets(
    'После проверки уже переданных денег доступна только запись с номером сверки',
    (tester) async {
      final api = _Api();
      api.payment.addAll({
        'review': 'document',
        'review_id': 34,
        'actions': ['paid'],
      });
      await _open(tester, api);
      expect(find.text('Подтвердить выдачу'), findsNothing);
      await _tap(tester, 'Оформить запись по документу');
      await _enter(tester, 'Подтверждение исполнения банка', 'Б-33');
      await _tap(
        tester,
        'Деньги уже переданы. Подтверждаю только запись ранее совершённой выплаты.',
      );
      await _tap(tester, 'Записать состоявшуюся выплату');
      expect(api.calls.single.$2['review_id'], 34);
      expect(await appSecureStorage.readAll(), isEmpty);
    },
  );

  testWidgets(
    'Смена вкладки и поворот не сбрасывают ключ выдачи при потере ответа',
    (tester) async {
      tester.view.physicalSize = const Size(780, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _Api()..failAfterPosting = true;
      api.payment.addAll({
        'actions': ['paid', 'absent'],
        'kind': 'cash',
        'allocations': [],
        'number': null,
        'debt_cents': null,
        'balance_cents': null,
        'basis': '',
        'contract_id': null,
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tenantSessionProvider.overrideWithValue(1),
            payrollStorageLockProvider.overrideWithValue(_isolated),
            currentOrganizationProvider.overrideWithBuild((_, _) => 1),
            offlineIdentityProvider.overrideWithBuild(
              (_, _) => (org: 1, user: 7, folder: 'server_1_7', suffix: ''),
            ),
            currentOrganizationFunctionProvider.overrideWithBuild(
              (_, _) => OrganizationFunction.uk,
            ),
            permissionStateProvider.overrideWith(
              () => _Rights({'finance.cashier': true}),
            ),
            financeApiProvider.overrideWithValue(api),
          ],
          child: const MaterialApp(
            onGenerateRoute: financeRoute,
            home: FinanceHome(initial: MoneyPage.payroll),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, 'Мира Мирова · сотрудник № 5');
      await _tap(tester, 'Подтвердить выдачу');
      await _enter(tester, 'Реквизиты кассового документа', 'РКО-701');
      await _tap(tester, 'Получатель получил деньги в кассе');
      await _tap(tester, 'Подтвердить операцию');
      expect(api.calls, hasLength(1));
      expect(find.text('Не передавайте деньги повторно'), findsOneWidget);
      await _tap(tester, 'Задачи');
      expect(find.text('Не передавайте деньги повторно'), findsOneWidget);
      tester.view.physicalSize = const Size(1050, 1280);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.text('Не передавайте деньги повторно'), findsOneWidget);
      await _tap(tester, 'Проверить результат');
      expect(
        api.reads.any(
          (r) => r.$2?['request_key'] == api.calls.single.$2['request_key'],
        ),
        isTrue,
      );
      expect(api.calls, hasLength(1));
    },
  );

  testWidgets('Переход из журнала запрашивает операцию и раскрывает выплату', (
    tester,
  ) async {
    final api = _Api();
    api.payment.addAll({
      'status': 'paid',
      'paid_cents': 2000000,
      'actions': ['refund'],
      'entry_id': 45,
    });
    await _open(tester, api, entryId: 45);
    expect(api.reads.single.$1, '/payroll/payments');
    expect(api.reads.single.$2, {'entry_id': 45});
    expect(find.text('Операция № 45'), findsOneWidget);
    expect(find.text('Оформить возврат'), findsOneWidget);
    expect(find.text('Новая ведомость'), findsNothing);
    expect(api.calls, isEmpty);
  });
  testWidgets(
    'Итоги кассы и банка учитывают только успешные выдачи выбранных ведомостей',
    (tester) async {
      final api = _Api();
      api.payment.addAll({
        'status': 'paid',
        'paid_cents': 2000000,
        'account_name': 'Касса',
        'kind': 'cash',
      });
      api.otherPayments.addAll([
        {
          ...api.payment,
          'id': 21,
          'status': 'absent',
          'amount_cents': 1000000,
          'paid_cents': 0,
        },
        {
          ...api.payment,
          'id': 22,
          'status': 'paid',
          'amount_cents': 2500000,
          'paid_cents': 2500000,
          'kind': 'bank',
          'account_name': 'Банк',
          'account_id': 9,
          'sheet_id': 9,
        },
        {
          ...api.payment,
          'id': 23,
          'status': 'rejected',
          'amount_cents': 1500000,
          'paid_cents': 0,
          'kind': 'bank',
          'account_name': 'Банк',
          'account_id': 9,
          'sheet_id': 9,
        },
      ]);
      await _open(tester, api, register: true);
      expect(
        find.text(
          'Подготовлено ${formatMoney(7000000)} · Выплачено ${formatMoney(4500000)} · Не исполнено ${formatMoney(2500000)}',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await _tap(tester, 'Ведомость № 9 · Банк');
      expect(
        find.text(
          'Подготовлено ${formatMoney(4000000)} · Выплачено ${formatMoney(2500000)} · Не исполнено ${formatMoney(1500000)}',
        ),
        findsOneWidget,
      );
    },
  );
  testWidgets('Явный месяц требует объяснения при распределении', (
    tester,
  ) async {
    final api = _Api();
    await _open(tester, api, draft: true);
    await _enter(tester, 'Основание ведомости', 'Апрель');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await _tap(tester, 'Только 04.2026');
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Проверить распределение'),
          )
          .onPressed,
      isNull,
    );
    await _enter(
      tester,
      'Причина выбора месяца или разрешение на предоплату',
      'Акт за апрель',
    );
    await _tap(tester, 'Проверить распределение');
    expect(
      api.calls.single.$2['rows'].single,
      containsPair('period', '2026-04'),
    );
    expect(
      api.calls.single.$2['rows'].single,
      containsPair('reason', 'Акт за апрель'),
    );
  });
  testWidgets('На узком экране с крупным шрифтом можно открыть подготовку', (
    tester,
  ) async {
    final api = _Api();
    await _open(tester, api, draft: true, narrow: true);
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Проверить распределение'), findsOneWidget);
  });
  testWidgets(
    'Доступный остаток исключает резерв, предпросмотр не исполняет выплату',
    (tester) async {
      final api = _Api();
      await _open(tester, api, draft: true);
      await _enter(tester, 'Основание ведомости', 'Апрель');
      await _tap(tester, 'Часть суммы');
      await _enter(tester, 'Сумма, ₽', '50 000,01');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Проверить распределение'),
            )
            .onPressed,
        isNull,
      );
      await _enter(tester, 'Сумма, ₽', '20 000,00');
      await _tap(tester, 'Проверить распределение');
      expect(api.calls.single.$1, '/payroll/payments/preview');
      expect(api.calls.single.$2['rows'].single, {
        'contract_id': 7,
        'version': 2,
        'amount_cents': 2000000,
        'advance': false,
      });
      expect(find.text('Останется ${formatMoney(4000000)}'), findsOneWidget);
      expect(find.textContaining(formatMoney(1350000)), findsWidgets);
      await _tap(tester, 'Подготовить ведомость');
      expect(api.calls.last.$1, '/payroll/payments');
      expect(api.calls.last.$2['preview_token'], 'a' * 64);
      expect(
        api.calls.first.$2['request_key'],
        api.calls.last.$2['request_key'],
      );
      expect(find.textContaining('Подготовлено ·'), findsOneWidget);
    },
  );

  testWidgets('Потерянный ответ проверяется чтением по тому же ключу', (
    tester,
  ) async {
    final api = _Api()..failAfterPosting = true;
    final sync = _OtherPaymentSnapshot()..snapshotTime = DateTime(2026, 4, 12);
    bindFinanceSync(api, sync);
    addTearDown(sync.dispose);
    await _open(tester, api);
    await _tap(tester, 'Подтвердить выдачу');
    await _enter(tester, 'Подтверждение исполнения банка', 'Б-33');
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Подтвердить операцию'),
          )
          .onPressed,
      isNull,
    );
    await _tap(tester, 'Банк подтвердил выплату получателю');
    await _tap(tester, 'Подтвердить операцию');
    expect(api.calls.single.$1, '/payroll/payments/20/action');
    expect(api.calls.single.$2, containsPair('version', 3));
    expect(api.calls.single.$2, containsPair('occurred_on', '2026-06-02'));
    expect(find.text('Не передавайте деньги повторно'), findsOneWidget);
    await _tap(tester, 'Проверить результат');
    expect(
      api.reads.any(
        (r) => r.$2?['request_key'] == api.calls.single.$2['request_key'],
      ),
      isTrue,
    );
    expect(api.reads.where((r) => r.$2?['request_key'] != null), hasLength(1));
    expect(find.textContaining('Сохранённые данные'), findsNothing);
    expect(api.calls, hasLength(1));
    expect(find.text('Операция № 45'), findsOneWidget);
  });

  testWidgets('Возврат ограничен чистой выдачей и передаётся в копейках', (
    tester,
  ) async {
    final api = _Api();
    api.payment.addAll({
      'status': 'paid',
      'paid_cents': 2000000,
      'actions': ['refund'],
      'entry_id': 45,
    });
    await _open(tester, api);
    await _tap(tester, 'Оформить возврат');
    await _enter(tester, 'Реквизиты документа возврата', 'ВБ-91');
    await _enter(tester, 'Сумма возврата, ₽', '20001');
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).onChanged,
      isNull,
    );
    await _enter(tester, 'Сумма возврата, ₽', '7000');
    await _tap(tester, 'Деньги фактически вернулись в источник');
    await _tap(tester, 'Подтвердить операцию');
    expect(api.calls.single.$2, containsPair('amount_cents', 700000));
    expect(api.calls.single.$2, containsPair('action', 'refund'));
    expect(
      find.textContaining('Чистая выдача ${formatMoney(1300000)}'),
      findsOneWidget,
    );
  });

  testWidgets('Одна строка списания переводит всю ведомость в путь', (
    tester,
  ) async {
    final api = _Api();
    await _open(tester, api);
    await _tap(tester, 'Списание по всей ведомости');
    await _tap(tester, 'Деньги в пути');
    await _tap(tester, 'В пути · № 6');
    await _enter(tester, '№ строки выписки для сверки (если есть)', '123');
    const proof = 'Подтверждение списания по ведомости';
    await _enter(tester, proof, 'Д' * 121);
    expect(find.textContaining('длиннее 120 символов'), findsOneWidget);
    expect(api.calls, isEmpty);
    await _enter(tester, proof, 'Реестр 1');
    expect(find.textContaining('длиннее 120 символов'), findsNothing);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await _tap(tester, 'Подтвердить операцию');
    expect(api.calls.single.$1, '/payroll/sheets/8/transit');
    expect(api.calls.single.$2, containsPair('candidate_id', 123));
    expect(api.calls.single.$2, containsPair('amount_cents', 10000000));
    expect(api.calls.single.$2, containsPair('transit_account_id', 6));
  });

  testWidgets(
    'Кассир видит только назначенные действия, отзыв прав удаляет сведения',
    (tester) async {
      final api = _Api();
      final rights = _Rights({'finance.cashier': true});
      api.payment.addAll({
        'actions': ['paid', 'absent'],
        'kind': 'cash',
        'allocations': [],
        'number': null,
        'debt_cents': null,
        'balance_cents': null,
        'basis': '',
        'contract_id': null,
      });
      await _open(tester, api, rights: rights);
      expect(find.textContaining('Мира Мирова'), findsOneWidget);
      expect(find.textContaining('Долг'), findsNothing);
      expect(find.text('Отменить подготовку'), findsNothing);
      await _tap(tester, 'Подтвердить выдачу');
      rights.revoke();
      await tester.pumpAndSettle();
      expect(find.textContaining('Мира Мирова'), findsNothing);
      expect(find.text('Доступ к выплатам закрыт'), findsOneWidget);
      expect(api.calls, isEmpty);
    },
  );

  testWidgets(
    'Одиночная банковская выдача и возврат сверяются по отдельным строкам выписки',
    (tester) async {
      final api = _Api();
      const candidate = '№ строки выписки для сверки (если есть)';
      const document = 'Подтверждение исполнения банка';
      await _open(tester, api);
      await _tap(tester, 'Подтвердить выдачу');
      expect(
        find.textContaining('без ФИО и назначения платежа'),
        findsOneWidget,
      );
      await _enter(tester, document, 'Д' * 121);
      expect(find.textContaining('длиннее 120 символов'), findsOneWidget);
      expect(
        tester
            .widget<CheckboxListTile>(find.byType(CheckboxListTile))
            .onChanged,
        isNull,
      );
      await _enter(tester, document, 'Д' * 120);
      await _enter(tester, candidate, '0');
      expect(
        tester
            .widget<CheckboxListTile>(find.byType(CheckboxListTile))
            .onChanged,
        isNull,
      );
      await _enter(tester, candidate, '706');
      await _tap(tester, 'Банк подтвердил выплату получателю');
      await _tap(tester, 'Подтвердить операцию');
      expect(api.calls.single.$2, containsPair('candidate_id', 706));
      expect(api.calls.single.$2, containsPair('document', 'Д' * 120));
      await _tap(tester, 'Оформить возврат');
      await _enter(tester, 'Сумма возврата, ₽', '7000');
      await _enter(tester, 'Реквизиты документа возврата', 'V-708');
      await _enter(tester, candidate, '708');
      await _tap(tester, 'Деньги фактически вернулись в источник');
      await _tap(tester, 'Подтвердить операцию');
      expect(api.calls, hasLength(2));
      expect(api.calls.last.$2, containsPair('action', 'refund'));
      expect(api.calls.last.$2, containsPair('candidate_id', 708));
      expect(api.calls.last.$2, containsPair('document', 'V-708'));
    },
  );
}
