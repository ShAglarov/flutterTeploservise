import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/screens/reports/report_utils.dart';
import 'package:teploservice_flutter/services/local_reports_engine.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';

typedef _Row = Map<String, dynamic>;

List<_Row> _fractionalDocs() => [
  for (final (id, period) in [(12, '2024-02-01'), (11, '2024-01-01')])
    {
      'id': id,
      'account_id': 1,
      'period_date': period,
      'total_charged': 0.004,
      'charged_heating': 0.004,
      'extra_charges': [
        {'code': 'A', 'name': 'Связь', 'charged': 0.004},
      ],
    },
];

Future<OfflineCacheStore> _cache(List<_Row> docs) async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  addTearDown(db.close);
  final store = OfflineCacheStore(db);
  await store.putRecords(OfflineCollections.paymentDocument, [
    for (final doc in docs)
      OfflineRecord('${doc['id']}', doc, parentId: doc['account_id'] as int),
  ]);
  await store.markWarmed('payment_documents_full');
  return store;
}

Future<dynamic> _report(OfflineCacheStore store, String kind, {String? sort}) =>
    LocalReportsEngine.resolve(store, '/payment-documents/reports/$kind', {
      'period_from': '2024-01-01',
      'period_to': '2024-02-01',
      'sort_order': ?sort,
    });

List<_Row> _docs() => [
  for (final (id, date, start, charge, recalc, paid, end) in [
    (202, '2024-02-01', 1350.25, 500, -100, 300, 1450.25),
    (101, '2024-01-01', 1000, 500, 0, 200, 1300),
  ])
    {
      'id': id,
      'account_id': 10,
      'account_number': 'LS-10',
      'period_date': date,
      'location_id': 5,
      'total_debt_start': start,
      'total_charged': charge,
      'total_recalc': recalc,
      'total_paid': paid,
      'total_debt_end': end,
      'debt_heating_start': start,
      'charged_heating': charge,
      'recalc_heating': recalc,
      'paid_heating': paid,
      'debt_heating_end': end,
      'extra_charges': [
        if (id == 101)
          {
            'name': 'Связь',
            'code': 'A',
            'debt_start': 5,
            'paid': 2,
            'debt_end': 3,
          },
        if (id == 202)
          {
            'name': 'Связь',
            'code': 'B',
            'debt_start': 9,
            'charged': 3.14,
            'debt_end': 12.14,
          },
        {
          'service_name': 'Архив',
          'code': 'C',
          'charged': id == 101 ? 1.01 : 3.14,
          'recalc': -0.05,
        },
      ],
    },
];

const _expected = {
  'total_debt_start': 1000,
  'total_charged': 1000,
  'total_paid': 500,
  'total_recalc': -100,
  'total_debt_end': 1450.25,
  'balance_adjustment': 50.25,
};

void _expectAmounts(dynamic value) {
  for (final entry in _expected.entries) {
    expect(value[entry.key], entry.value, reason: entry.key);
  }
}

void main() {
  test(
    'Две строки по 0,004 дают ноль при сложении по ЛС, услуге и коду',
    () async {
      final docs = _fractionalDocs();
      final store = await _cache(docs);
      final turnover = await _report(store, 'turnover');
      expect(turnover['total']['total_charged'], 0);
      expect(turnover['adjustment_accounts'], isEmpty);
      for (final row in [
        aggregateTurnoverDocsRange(docs).single,
        turnover['accounts'].single,
      ]) {
        expect(row['total_charged'], 0);
        expect(row['balance_adjustment'], 0);
        expect(row['charged_heating'], 0);
        expect(row['extra_charges'].single['charged'], 0);
      }
      expect(docs.first['id'], 12);
    },
  );
  test('Обороты, услуги и общая сводка сходятся на одном наборе ПД', () async {
    final docs = _docs();
    final store = await _cache(docs);
    final calculated = aggregateTurnoverDocsRange(docs).single;
    final turnover = await _report(store, 'turnover');
    final offline = turnover['accounts'].single as _Row;
    for (final row in [
      calculated,
      offline,
      turnover['total'],
      turnover['by_service']['heating'],
      (await _report(store, 'by-services')).single,
      await _report(store, 'statistics-range'),
      await _report(store, 'collection-summary'),
    ]) {
      _expectAmounts(row);
    }
    expect(offline['location_id'], 5);
    expect(offline['id'], 202);
    expect(offline['months_count'], 2);
    expect(turnover['adjustment_accounts'].single['adjustment'], 50.25);
    for (final key in [
      'debt_heating_start',
      'charged_heating',
      'paid_heating',
      'recalc_heating',
      'debt_heating_end',
      'extra_charges',
    ]) {
      expect(offline[key], calculated[key], reason: key);
    }
    final extras = (offline['extra_charges'] as List).cast<Map>();
    expect(extras.map((e) => e['code']), ['A', 'C', 'B']);
    expect(extras.map((e) => e['debt_start']), [5, 0, 0]);
    expect(extras.map((e) => e['debt_end']), [0, 0, 12.14]);
    expect(extras[1]['charged'], 4.15);
    expect(extras[1]['recalc'], -0.10);
  });

  test(
    'Офлайн сортировка квитанций по долгу не меняет сальдо и корректировку',
    () async {
      final store = await _cache(_docs());
      for (final order in ['asc', 'desc']) {
        final result = await _report(store, 'receipts', sort: order);
        expect(result['items'].first['id'], order == 'asc' ? 101 : 202);
        _expectAmounts(result['totals']);
      }
    },
  );

  test('Один период сортируется по ID, разные ЛС не сливаются', () async {
    final docs = _docs();
    docs.first['period_date'] = docs.last['period_date'];
    docs.insert(1, {
      'id': 42,
      'account_id': 42,
      'period_date': '2024-01-01',
      'total_debt_end': -5.25,
    });
    final store = await _cache(docs);
    for (final rows in [
      aggregateTurnoverDocsRange(docs),
      (await _report(store, 'turnover'))['accounts'],
    ]) {
      expect(rows.length, 2);
      expect(rows.first['id'], 202);
      _expectAmounts(rows.first);
      expect(rows.last['balance_adjustment'], -5.25);
    }
    expect(docs.first['id'], 202);
  });

  test('Старые ключи ЛС и услуги без кода не смешиваются с ID и кодом', () {
    final rows = aggregateTurnoverDocsRange([
      {
        'id': 42,
        'account_number': '10',
        'period': '2024-01',
        'total_debt_end': 5,
        'extra_charges': [
          {'code': 'AA', 'name': 'Связь', 'charged': 1},
          {'name': 'AA', 'charged': 2},
          {'service_name': 'AA', 'charged': 3},
        ],
      },
      {'id': 53, 'account_id': 10, 'period': '2024-02', 'total_debt_end': 1},
    ]);
    expect(rows.length, 2);
    expect(rows.first['period_date'], '2024-01');
    expect(rows.first['extra_charges'].map((e) => e['charged']), [1, 5]);
  });
}
