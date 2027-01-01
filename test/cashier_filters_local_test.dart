import 'offline/fake_adapter.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/cashier_attribution.dart';
import 'package:teploservice_flutter/models/cashier_detail_models.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';

void main() {
  late AppDatabase db;
  late OfflineCacheStore store;
  const both = {'cashier_id': '1', 'cash_account_id': '22'};
  const person = {'cashier_id': '1'};
  const desk = {'cash_account_id': '22'};

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    store = OfflineCacheStore(db);
    await store.putRecords(OfflineCollections.account, [
      const OfflineRecord('7', {'id': 7, 'account_number': '007'}),
    ]);
    await store.putRecords(OfflineCollections.paymentDocument, [
      for (final (doc, date, paid, debt) in [
        (70, '2026-01-01', 992.01, 400),
        (71, '2026-02-01', 400, 0),
      ])
        OfflineRecord('$doc', {
          'id': doc,
          'account_id': 7,
          'period_date': date,
          'total_paid': paid,
          'total_debt_end': debt,
        }, parentId: 7),
    ]);
    await store.putRecords(OfflineCollections.cashierOperation, [
      for (final (id, who, till, amount) in [
        (1, 1, 11, 100),
        (2, 2, 22, 200),
        (3, 1, 22, 30.01),
        (4, 1, 22, 20),
        (5, 1, 22, 600),
        (6, 1, 22, 8888),
        (7, 1, 22, 25),
        (8, 1, 22, 999),
      ])
        OfflineRecord('$id', {
          'id': id,
          'payment_document_id': 70,
          'account_id': 7,
          if (id == 4) 'note': 'Поздняя строка',
          'operation_type': id == 8 ? 'recalc' : 'payment',
          'amount': amount,
          'payment_method': id == 5 ? 'bank' : 'cashier',
          'payment_date': '2026-01-10',
          'tx_group_id': id == 7
              ? 'bank-qr:7'
              : id == 4
              ? 'tx3'
              : 'tx$id',
          'is_undone': id == 6,
          'cashier_id': who,
          'cashier_name': 'Тёзка',
          'cash_account_id': till,
          'cash_account_name': 'Точка $till',
          'created_by': 1,
          'created_by_name': 'Импорт',
        }, parentId: 70),
    ]);
    await store.putRecords('xls_payment_detail', [
      const OfflineRecord('1', {
        'id': 1,
        'register_id': -1,
        'channel': 'xls_registry',
        'cashier_id': 1,
        'cash_account_id': 22,
        'payment_document_id': 70,
        'amount': 17,
        'payment_date': '2026-01-09',
        'created_by_name': 'Импорт',
      }),
    ]);
    await store.markWarmed('payment_documents_full');
    await store.markWarmed('xls_payment_details');
  });
  tearDown(() => db.close());

  Future<dynamic> resolve(String path, [Map<String, String> q = const {}]) =>
      OfflineResolver.resolve(store, '/payment-documents$path', q);

  test('Частичная копия кассы не превращается в выборку всех ПД', () async {
    expect(await resolve('', both), isNull);
    expect(await resolve('/statistics', both), isNull);
    expect(await resolve('/reports/payments-register', both), isNull);
    expect(await resolve('/cashier-filters'), isNull);
  });

  test(
    'Суммы одного оператора в одной кассе не включают чужие части ПД',
    () async {
      await store.markWarmed('cashier_operations');
      final items = (await resolve('', both))['items'] as List;
      expect(items.single['id'], 70);
      expect(items.single['matched_paid'], 50.01);
      expect(items.single['total_paid'], 992.01);
      final totals = await resolve('/statistics', both);
      expect(totals['matched_paid'], 50.01);
      expect(totals['total_debt'], 0);
      expect((await resolve('/statistics', person))['matched_paid'], 150.01);
      expect((await resolve('/statistics', desk))['matched_paid'], 250.01);
      expect(
        (await resolve('', {
          'cashier_id': '2',
          'cash_account_id': '11',
        }))['items'],
        isEmpty,
      );
      expect((await resolve('/cashier-filters'))['cashiers'], hasLength(2));
      expect(
        (await resolve('/cashier-filters'))['cash_accounts'],
        hasLength(2),
      );
    },
  );

  test(
    'Банк, QR и XLS входят только в общую сумму, разделённый чек не удваивается',
    () async {
      await store.markWarmed('cashier_operations');
      const register = '/reports/payments-register';
      final rows = await resolve(register, both);
      expect(rows['count'], 1);
      expect(rows['rows'].single['operations_count'], 2);
      expect(rows['total'], 50.01);
      expect(
        (await resolve(register, {...both, 'payment_method': 'bank'}))['rows'],
        isEmpty,
      );
      expect(
        (await resolve(register, {...both, 'source': 'xls'}))['rows'],
        isEmpty,
      );
      final all = await resolve(register);
      expect(all['total'], 992.01);
      expect(all['by_payment_method']['bank']['amount'], 642);
      final people = await resolve('/reports/cashier-performance') as List;
      expect(people, hasLength(2));
      expect(
        {for (final row in people) row['cashier_id']: row['amount']},
        {1: 150.01, 2: 200},
      );
      final shift = await resolve('/reports/cashier-shift', {
        'date_from': '2026-01-01',
      });
      expect(shift['by_cash_account'], hasLength(2));
      expect(shift['total'], 975.01);
    },
  );

  test(
    'Сумма из одного фильтра не сохраняется как свойство документа',
    () async {
      await OfflineResolver.absorb(store, '/payment-documents', both, {
        'items': [
          {'id': 99, 'account_id': 7, 'total_paid': 900, 'matched_paid': 50},
        ],
      });
      final cached = await store.getRecord(
        OfflineCollections.paymentDocument,
        '99',
      );
      expect(cached!['total_paid'], 900);
      expect(cached.containsKey('matched_paid'), isFalse);
    },
  );

  test(
    'Явное отсутствие кассира не подменяется автором, печать не меняет оператора',
    () {
      const row = {
        'created_by': 4,
        'created_by_name': 'Автор',
        'operation_type': 'payment',
        'kind': 'payment',
      };
      expect(CashierAttribution.fromPayment(row)?.person, 'Автор');
      expect(
        CashierAttribution.fromPayment({...row, 'cashier_id': null})?.person,
        isNull,
      );
      expect(
        CashierAttribution.fromPayment({...row, 'client_tx_id': 'bank-qr:99'}),
        isNull,
      );
      final receipt = ReceiptDataModel.fromJson({
        'doc_id': 70,
        'cashier_name': 'Для печати',
        'accepted_by': {
          'cashier_id': 1,
          'cashier_name': 'Оператор',
          'cash_account_id': 22,
          'cash_account_name': 'Север',
        },
      });
      expect(receipt.cashierName, 'Для печати');
      expect(receipt.cachedReceipt.acceptedBy?.person, 'Оператор');
      expect(receipt.cachedReceipt.acceptedBy?.desk, 'Север');
      expect(
        CashierLedgerEvent.fromJson({
          ...row,
          'payment_method': 'bank',
        }).attribution,
        isNull,
      );
      expect(
        CashierOperationItem.fromJson({
          ...row,
          'payment_method': 'bank',
        }).attribution,
        isNull,
      );
    },
  );

  test(
    'Топ и смена отражают сумму разных чеков одного кассира по ПД',
    () async {
      await store.markWarmed('cashier_operations');
      final top = await resolve('/reports/top-payments', person);
      expect(top, hasLength(1));
      expect(top.single['total_paid'], 150.01);
      final shift = await resolve('/reports/cashier-shift', {
        ...person,
        'date_from': '2026-01-01',
      });
      expect(shift['operations'], 2);
      expect(shift['operations_count'], 3);
      expect(shift['accounts'], 1);
      expect(shift['by_day'].single['total'], 150.01);
      expect(shift['by_cash_account'], hasLength(2));
      expect(shift['by_cashier'].single['amount'], 150.01);
    },
  );

  test(
    'Клиентский и прежний серверный чеки с одинаковым номером раздельны',
    () async {
      await store.putRecords(OfflineCollections.cashierOperation, [
        for (final id in [20, 21])
          OfflineRecord('$id', {
            'id': id,
            'payment_document_id': 70,
            'account_id': 7,
            'operation_type': 'payment',
            'amount': id,
            'cashier_id': 3,
            'payment_date': '2026-01-12',
            'tx_group_id': 'same',
            if (id == 21) 'client_tx_id': 'same',
          }, parentId: 70),
      ]);
      await store.markWarmed('cashier_operations');
      const q = {'cashier_id': '3', 'date_from': '2026-01-01'};
      final shift = await resolve('/reports/cashier-shift', q);
      expect(shift['operations'], 2);
      expect(shift['total'], 41);
      final register = await resolve('/reports/payments-register', q);
      expect(
        (register['rows'] as List).map((r) => r['amount']),
        unorderedEquals([20, 21]),
      );
    },
  );

  test(
    'Офлайн. Клиентский номер без группы, два автора и банк не смешиваются',
    () async {
      await store.putRecords(OfflineCollections.cashierOperation, [
        for (final (id, author, service, amount) in [
          (20, 3, 'heating', 1.01),
          (21, 3, 'hot_water', 2.04),
          (22, 4, 'maintenance', 7.03),
          (23, 3, 'waste', 4.93),
        ])
          OfflineRecord('$id', {
            'id': id,
            'account_id': 7,
            'payment_document_id': 70,
            'operation_type': 'payment',
            'payment_date': '2026-01-15',
            'service': service,
            'amount': amount,
            'created_by': author,
            'client_tx_id': 'same',
            if (id == 21) 'tx_group_id': '',
            'payment_method': id == 23 ? 'bank' : 'cashier',
          }, parentId: 70),
      ]);
      await store.markWarmed('cashier_operations');
      const q = {'date_from': '2026-01-15'};
      const path = '/reports/payments-register';
      final register = await resolve(path, q);
      expect(register['count'], 3);
      expect(register['operations_count'], 4);
      expect(register['total'], 15.01);
      expect(
        (register['rows'] as List).map((r) => r['amount']),
        unorderedEquals([3.05, 7.03, 4.93]),
      );
      final shift = await resolve('/reports/cashier-shift', q);
      expect(shift['operations'], 3);
      expect(
        {for (final r in shift['by_cashier']) r['cashier_id']: r['total']},
        {3: 3.05, 4: 7.03},
      );
      expect((await resolve(path, {...q, 'group_by_tx': 'false'}))['count'], 4);
    },
  );

  test('Офлайн. Два клиентских номера в одной группе дают два чека', () async {
    await store.putRecords(OfflineCollections.cashierOperation, [
      for (final id in [31, 32])
        OfflineRecord('$id', {
          'id': id,
          'account_id': 7,
          'payment_document_id': 70,
          'operation_type': 'payment',
          'payment_date': '2026-01-15',
          'amount': id == 31 ? 1.00 : 1.01,
          'created_by': 3,
          'tx_group_id': 'server',
          'client_tx_id': 'mobile:$id',
        }, parentId: 70),
    ]);
    await store.markWarmed('cashier_operations');
    final shift = await resolve('/reports/cashier-shift', {
      'date_from': '2026-01-15',
      'cashier_id': '3',
    });
    expect(shift['operations'], 2);
    expect(shift['total'], 2.01);
    expect(shift['average'], 1.01);
  });

  test(
    'Один чек с несколькими услугами и месяцами считает каждую строку по её назначению',
    () async {
      await store.putRecords(OfflineCollections.cashierOperation, [
        for (final (id, service, date, amount) in [
          (20, 'heating', '2026-01-01', 100),
          (21, 'hot_water', '2025-12-01', 50),
          (22, 'heating', '2026-01-01', 10),
          (23, 'water', '2026-02-01', 20),
        ])
          OfflineRecord('$id', {
            'id': id,
            'payment_document_id': 70,
            'account_id': 7,
            'operation_type': 'payment',
            'amount': amount,
            'cashier_id': 3,
            'service': service,
            'payment_date': '2026-01-12',
            'tx_group_id': 'one',
            'period_from': date,
            'period_to': date,
          }, parentId: 70),
      ]);
      await store.markWarmed('cashier_operations');
      const q = {'cashier_id': '3', 'date_from': '2026-01-01'};
      final shift = await resolve('/reports/cashier-shift', q);
      expect(shift['operations'], 1);
      expect(shift['operations_count'], 4);
      expect(shift['total'], 180);
      final services = shift['by_service'] as List;
      expect(
        {for (final r in services) r['key']: r['amount']},
        {'heating': 110, 'hot_water': 50, 'water': 20},
      );
      expect(services.every((r) => r['count'] == 1), isTrue);
      final parts = await resolve('/reports/payment-structure', q);
      expect(
        {for (final r in parts['buckets']) r['key']: r['amount']},
        {'current': 110, 'debt': 50, 'advance': 20},
      );
    },
  );

  test(
    'После отзыва доступа автономный реестр оставляет кассира и скрывает кассу',
    () async {
      await store.markWarmed('cashier_operations');
      var visible = true;
      final dio = fakeDio(FakeAdapter())
        ..interceptors.add(
          OfflineCacheInterceptor(
            () => store,
            () => true,
            canReadCachedCashAccounts: () => visible,
          ),
        );
      addTearDown(dio.close);
      Future<dynamic> register() async => (await dio.get(
        '/payment-documents/reports/payments-register',
        queryParameters: person,
      )).data;
      expect((await register())['rows'].first['cash_account_id'], isNotNull);
      visible = false;
      final rows = (await register())['rows'] as List;
      expect(
        rows.every(
          (row) =>
              row['cash_account_id'] == null &&
              row['cash_account_name'] == null,
        ),
        isTrue,
      );
      expect(rows.first['cashier_id'], 1);
      final choices = (await dio.get(
        '/payment-documents/cashier-filters',
      )).data;
      expect(choices['cash_accounts'], isEmpty);
      expect(choices['cashiers'], hasLength(2));
      visible = true;
      expect((await register())['rows'].first['cash_account_id'], isNotNull);
    },
  );

  test(
    'Поиск по примечанию включает чек целиком и не ищет по имени кассира',
    () async {
      await store.markWarmed('cashier_operations');
      const path = '/reports/payments-register';
      expect((await resolve(path, {'search': 'поздняя'}))['total'], 50.01);
      expect((await resolve(path, {'search': 'Тёзка'}))['count'], 0);
    },
  );
}
