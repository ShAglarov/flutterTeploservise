import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/activity/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/journal/forms.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'finance_activity_screen_test.dart' show FakeSync;

typedef _Row = Map<String, dynamic>;

_Row _flow(int amount) => {
  'gross_income_cents': 0,
  'income_cents': 0,
  'gross_expense_cents': amount,
  'expense_cents': amount,
  'refund_expense_cents': 0,
  'refund_income_cents': 0,
  'transfer_in_cents': 0,
  'transfer_out_cents': 0,
  'change_cents': -amount,
};

const _homes = [
  {'id': 42, 'name': 'Садовая'},
  {'id': 19, 'name': 'Морская'},
  {'id': 27, 'name': 'Новая'},
];
const _periods = [
  {'id': 10, 'through': '2025-12-31', 'active': true},
];
const _changes = [
  {'label': 'Декабрь · Выплаты', 'before': 100000, 'after': 90000},
];

_Row _report(String snapshot, int amount) => {
  'organization_id': 9,
  'organization_name': 'Учебная УК',
  'year': 2025,
  'today': '2026-03-20',
  'from_date': '2025-01-01',
  'to_date': '2025-12-31',
  'generated_at': '2026-03-20T14:12:00+03:00',
  'snapshot': snapshot,
  'totals': {
    ..._flow(amount),
    'gross_expense_cents': 100000,
    'refund_expense_cents': 100000 - amount,
  },
  'complete': true,
  'has_movements': true,
  'reconciliation': {
    'opening_cents': 200000,
    'closing_cents': 200000 - amount,
    'difference_cents': 0,
    'added_cents': 0,
  },
  'directions': [],
  'months': [],
  'categories': [],
  'warnings': [],
  'houses': [
    for (final home in _homes)
      {
        'house_id': home['id'],
        'label': home['name'],
        'receipt_maintenance': _flow(0),
        'accruals': [],
        'directions': [],
        'services': [],
        'totals': _flow(
          amount == 90000
              ? 30000
              : home['id'] == 19
              ? 33334
              : 33333,
        ),
      },
  ],
  'accrual_note': 'Учебные начисления',
  'periods': _periods,
  'unallocated': _flow(0),
  'distributions': [
    {
      'method': 'equal',
      'entry_id': 818,
      'occurred_on': '2025-12-10',
      'rule_version': 1,
      'kind': 'expense',
      'amount_cents': 100000,
      'unallocated_cents': 0,
      'shares': [
        {'house_id': 19, 'amount_cents': 33334},
        {'house_id': 27, 'amount_cents': 33333},
        {'house_id': 42, 'amount_cents': 33333},
      ],
    },
  ],
  'origins': [
    if (amount < 100000)
      {
        'month': '2025-12',
        'source': 'Ручной ввод',
        'kind': 'Возврат расхода',
        'category': 'Прочие расходы',
        'delta_cents': 100000 - amount,
        'entry_ids': [819],
      },
    {
      'month': '2025-12',
      'source': 'Ручной ввод',
      'kind': 'Расход',
      'category': 'Прочие расходы',
      'delta_cents': -100000,
      'entry_ids': [818],
    },
  ],
};

class _Api extends FinanceApi {
  _Api() : super(Dio());
  String current = 'two';
  final versions = <_Row>[
    {
      'id': 15,
      'version': 1,
      'year': 2025,
      'organization_id': 9,
      'actor_id': 30,
      'created_at': '2026-02-20T10:00:00',
      'reason': 'Итоги года',
      'snapshot': 'one',
    },
  ];
  final writes = <_Row>[];
  final downloads = <String>[];
  bool fail = false, foreign = false;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    switch (path) {
      case '/journal/options':
        return {
          'today': '2025-12-10',
          'staff': [],
          'houses': _homes,
          'accounts': [
            {
              'id': 3,
              'kind': 'cash',
              'name': 'Касса',
              'active': true,
              'balance_cents': 200000,
              'available_cents': 200000,
              'opening_date': '2025-01-01',
            },
          ],
        };
      case '/activity':
        return {..._report(current, 90000), 'latest_version': versions.length};
      case '/activity/versions':
        expect(query, {'year': 2025});
        return versions.toList();
      case '/activity/versions/15':
        return {
          ...versions.last,
          'exceptions': ['Сверка за март'],
          'periods': _periods,
          'changes': [],
          'report': {
            ..._report('one', 100000),
            if (foreign) 'organization_id': 8,
          },
        };
      case '/activity/versions/15/compare':
        if (query != null) expect(query, {'other_id': 16});
        return {
          'year': 2025,
          'organization_id': 9,
          'version': 1,
          if (query != null) 'other_version': 2,
          'snapshot': current,
          'changes': _changes,
        };
      default:
        throw StateError(path);
    }
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    final body = data as _Row;
    writes.add(body);
    if (path == '/journal/manual') return {'entry_id': 818};
    expect(path, '/activity/versions');
    if (fail) {
      throw DioException(
        requestOptions: RequestOptions(path: path, method: 'POST'),
      );
    }
    final row = {
      ...versions.last,
      'id': 16,
      'previous_id': 15,
      'version': 2,
      'snapshot': current,
      'reason': body['reason'],
    };
    versions.insert(0, row);
    return row;
  }

  @override
  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) async {
    downloads.add(path);
    expect(query, isNull);
    return Uint8List.fromList('%PDF-1.7'.codeUnits);
  }
}

Future<void> _open(
  WidgetTester t,
  _Api api, {
  bool form = false,
  bool manage = true,
  bool export = true,
  bool narrow = false,
}) async {
  t.view.physicalSize = narrow ? const Size(320, 680) : const Size(420, 865);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        currentOrganizationProvider.overrideWithBuild((_, _) => 9),
        currentOrganizationFunctionProvider.overrideWithBuild(
          (_, _) => OrganizationFunction.both,
        ),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            permissions: {
              'finance.read': true,
              'finance.post': true,
              'finance.manage': manage,
              'finance.export': export,
            },
          ),
        ),
        financeApiProvider.overrideWithValue(api),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(narrow ? 2 : 1)),
          child: child!,
        ),
        home: form
            ? Builder(
                builder: (c) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(c).push<int>(
                      MaterialPageRoute<int>(
                        builder: (_) => const JournalForm(action: 'expense'),
                      ),
                    ),
                    child: const Text('Открыть'),
                  ),
                ),
              )
            : const ActivityReportScreen(),
      ),
    ),
  );
  await t.pumpAndSettle();
  await _tap(t, form ? 'Открыть' : 'Версии отчёта · 1');
}

Future<void> _tap(WidgetTester t, String label) async {
  final finder = find.text(label).first;
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('№70 · Один расход, три дома, копейка по меньшему ID', (t) async {
    final api = _Api();
    await _open(t, api, form: true);
    for (final item in {
      'amount': '1 000',
      'counterparty': 'Подрядчик',
      'document': 'Акт № 5',
      'description': 'Общая услуга',
      'reason': 'Работы по договору',
    }.entries) {
      final field = find.byKey(ValueKey(item.key));
      await t.ensureVisible(field);
      await t.enterText(field, item.value);
    }
    await _tap(t, 'Поровну между домами');
    await _tap(t, 'Садовая');
    await _tap(t, 'Проверить');
    expect(find.textContaining('Выберите от 2 до 500'), findsOneWidget);
    await _tap(t, 'Морская');
    await _tap(t, 'Новая');
    await _tap(t, 'Проверить');
    expect(find.text('Морская (№ 19) · ${formatMoney(33334)}'), findsOneWidget);
    expect(find.textContaining(formatMoney(33333)), findsNWidgets(2));
    expect(find.text('Не распределено · ${formatMoney(0)}'), findsOneWidget);
    expect(api.writes, isEmpty);
    await _tap(t, 'Провести операцию');
    expect(api.writes.single['amount_cents'], 100000);
    expect(api.writes.single['house_rule'], {
      'method': 'equal',
      'version': 1,
      'house_ids': [19, 27, 42],
    });
    expect(api.writes.single.containsKey('house_id'), isFalse);
  });

  testWidgets(
    '№72 · Изменение расчёта сохраняет ввод и требует проверки, повтор с тем же номером',
    (t) async {
      final api = _Api();
      final sync = FakeSync(api);
      await _open(t, api);
      await _tap(t, 'Зафиксировать версию');
      await t.enterText(
        find.byType(TextField).first,
        'Вернули часть суммы в декабре',
      );
      await t.enterText(find.byType(TextField).last, 'Нет актов за март');
      api.current = 'three';
      sync.changed();
      await t.pumpAndSettle();
      expect(find.textContaining('Сверьте новый расчёт'), findsOneWidget);
      await _tap(t, 'Подтвердить выпуск');
      expect(api.writes, isEmpty);
      await _tap(t, 'Принять новый расчёт');
      api.fail = true;
      await _tap(t, 'Подтвердить выпуск');
      expect(api.writes.single['reason'], 'Вернули часть суммы в декабре');
      expect(api.writes.single['snapshot'], 'three');
      expect(api.writes.single['expected_version'], 1);
      expect(api.writes.single['exceptions'], ['Нет актов за март']);
      api.fail = false;
      await _tap(t, 'Подтвердить выпуск');
      expect(api.writes.last['request_id'], api.writes.first['request_id']);
      expect(find.text('Версия № 2 сохранена за 2025 год.'), findsOneWidget);
      expect(find.text('Версия № 2'), findsOneWidget);
      expect(find.text('Версия № 1'), findsOneWidget);
      await _tap(t, 'Версия № 1');
      await _tap(t, 'Сравнить с другой версией');
      await _tap(t, 'Версия № 1 → № 2');
      await _tap(t, 'С версией № 2 · 1');
      expect(find.textContaining('Декабрь · Выплаты'), findsOneWidget);
    },
  );

  testWidgets('№73 · Архивный PDF, доли и сравнение с текущим расчётом', (
    t,
  ) async {
    final api = _Api();
    const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
    final messenger = t.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return 'saved';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await _open(t, api, manage: false, narrow: true);
    expect(find.text('Зафиксировать версию'), findsNothing);
    await _tap(t, 'Версия № 1');
    expect(find.text('Архив · 2025 год · версия № 1'), findsOneWidget);
    expect(find.text('• Сверка за март'), findsOneWidget);
    await _tap(t, 'Сравнить с текущим расчётом');
    await _tap(t, 'С текущим расчётом · 1');
    expect(find.textContaining('Декабрь · Выплаты'), findsOneWidget);
    await _tap(t, 'Сохранить архивный PDF');
    expect(api.downloads.single, '/activity/versions/15/pdf');
    expect(calls.single.arguments['fileName'], 'ФХД_9_2025_v1.pdf');
    expect(find.text('Архивный PDF версии № 1 сохранён.'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await _tap(t, 'Доли общих операций');
    expect(find.textContaining('Поровну · версия 1'), findsOneWidget);
    expect(find.text(formatMoney(33334)), findsOneWidget);
    expect(find.text(formatMoney(33333)), findsNWidgets(2));
    await _tap(t, 'Проводки по источникам');
    expect(find.text('Прочие расходы · № 818'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('№73 · Офлайн только просмотр, отзыв прав скрывает архив', (
    t,
  ) async {
    final api = _Api();
    final sync = FakeSync(api)..offline = true;
    await _open(t, api, export: false);
    await _tap(t, 'Версия № 1');
    await _tap(t, 'Зафиксировать версию');
    expect(find.text('Сохранить архивный PDF'), findsNothing);
    expect(find.text('Подтвердить выпуск'), findsNothing);
    expect(find.textContaining('Архив · 2025'), findsOneWidget);
    sync.denied = true;
    sync.publish();
    await t.pumpAndSettle();
    expect(find.textContaining('Архив · 2025'), findsNothing);
    expect(find.textContaining('Нет доступа'), findsOneWidget);
    expect(api.writes, isEmpty);
  });

  testWidgets('№73 · Не открывать снимок чужой организации', (t) async {
    final api = _Api()..foreign = true;
    await _open(t, api);
    await _tap(t, 'Версия № 1');
    expect(find.textContaining('Архив · 2025'), findsNothing);
    expect(find.text('Сохранить архивный PDF'), findsNothing);
  });
}
