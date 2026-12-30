import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/reports/rso.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Json = Map<String, dynamic>;

class _Sync extends FinanceSync {
  @override
  bool offline = false;
  @override
  DateTime? snapshotTime;
  @override
  bool denied = false;
  @override
  int pending = 0;
  final drafts = <String, _Json>{};
  @override
  Future<_Json?> readDraft(String key) async => drafts[key];
  @override
  Future<void> saveDraft(String key, _Json value) async => drafts[key] = value;
  @override
  Future<void> deleteDraft(String key) async => drafts.remove(key);
  @override
  void openQueue(BuildContext context) {}
  @override
  void reconnect() => changed();
}

class _Api extends FinanceApi {
  _Api() : super(Dio());
  int reads = 0;
  final writes = <(String, _Json)>[];
  final sync = _Sync();
  String recipient = 'Теплосеть';
  bool linked = false;
  final tasks = <_Json>[];

  _Json get row => {
    'id': 42,
    'house_id': 9,
    'house': 'Мира, 10',
    'service': 'heating',
    'service_name': 'Отопление',
    'version': 1,
    'period': '2024-01-01',
    'direct': false,
    'document': 'Счёт 67',
    'contract': 'Договор 67',
    'recipient': recipient,
    'due_on': '2024-02-20',
    'open_tasks': 0,
    'late_tasks': 0,
    'total_cents': 200000000,
    'outstanding_cents': linked ? 150000000 : 200000000,
    'paid_cents': linked ? 50000000 : 0,
  };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    reads++;
    if (path == '/reports/rso') {
      return <String, dynamic>{
        'today': '2024-01-24',
        'houses': [
          <String, dynamic>{'id': 9, 'name': 'Мира, 10', 'active': true},
        ],
        'services': {
          'heating': 'Отопление',
          'hot_water': 'ГВС и подогрев воды',
        },
        'rows': [row],
      };
    }
    if (path.endsWith('/expenses')) {
      return [
        <String, dynamic>{
          'entry_id': 4,
          'amount_cents': 50000000,
          'category': 'Тепло',
          'occurred_on': '2024-02-15',
        },
      ];
    }
    expect(path, '/reports/rso/42');
    return <String, dynamic>{
      ...row,
      'today': '2024-01-24',
      'amount_cents': 200000000,
      'correction_cents': 0,
      'charged_cents': 180000000,
      'collected_cents': 150000000,
      'recalc_cents': 0,
      'invoice_gap_cents': 20000000,
      'collection_gap_cents': 30000000,
      'total_gap_cents': 50000000,
      'calculated_cents': 200000000,
      'old_cents': 0,
      'advance_cents': 0,
      'pending_cents': 0,
      'credit_cents': 0,
      'ambiguous_cents': 0,
      'direct_paid_cents': 0,
      'direct_charged_cents': 0,
      'bank_queue_cents': 0,
      'returned_cents': 0,
      'unknown': 0,
      'accounts': 1,
      'warnings': <String>[],
      'meter_end_on': '2024-02-01',
      'meter_volume_milli': 1000000,
      'evidence': <String, dynamic>{
        'unit': 'Гкал',
        'volume_milli': 1000000,
        'price_cents': 200000,
        'meter_start_milli': 0,
        'meter_end_milli': 1000000,
        'act': 'Акт 1',
        'correction_reason': '',
      },
      'tasks': tasks,
      'documents': <_Json>[],
      'staff': [
        <String, dynamic>{'id': 5, 'name': 'Бухгалтер'},
      ],
      'payments': [
        if (linked)
          <String, dynamic>{
            'entry_id': 4,
            'amount_cents': 50000000,
            'applied_cents': 50000000,
            'occurred_on': '2024-02-15',
          },
      ],
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    writes.add((path, data as _Json));
    if (path.endsWith('/payments')) linked = true;
    if (path.endsWith('/tasks')) {
      tasks.add({...data, 'id': 8, 'assignee': 'Бухгалтер'});
    }
    if (path.endsWith('/resolve')) {
      tasks.single.addAll({...data, 'resolved_on': '2024-01-30'});
    }
    return <String, dynamic>{'id': 42, 'version': 2};
  }

  @override
  Future<dynamic> put(String path, [Object? data]) => post(path, data);
}

Future<_Api> _mount(
  WidgetTester t, {
  bool read = true,
  bool manage = true,
  bool direct = false,
  bool offline = false,
  double scale = 1.0,
  double width = 390,
}) async {
  final api = _Api();
  api.sync.offline = offline;
  bindFinanceSync(api, api.sync);
  addTearDown(api.sync.dispose);
  t.view.physicalSize = Size(width, 860);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            permissions: {'finance.read': read, 'finance.manage': manage},
            isAdmin: false,
          ),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: RsoReconciliationScreen(invoiceId: direct ? 42 : null),
      ),
    ),
  );
  await t.pumpAndSettle();
  return api;
}

Future<void> _show(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      f,
      310,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(f.first);
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, String label) async {
  final f = find.text(label);
  await _show(t, f);
  await t.tap(f.last);
  await t.pumpAndSettle();
}

Future<void> _fill(WidgetTester t, String key, String value) async {
  final f = find.byKey(ValueKey('rso-$key'));
  await _show(t, f);
  await t.enterText(f, value);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('67 · нет чтения, нет запроса даже по ссылке из календаря', (
    t,
  ) async {
    final api = await _mount(t, read: false, direct: true);
    expect(api.reads, 0);
    expect(find.text('Нет доступа к финансовым отчётам.'), findsOneWidget);
  });

  testWidgets('67 · три независимые разницы и чтение на узком экране', (
    t,
  ) async {
    final api = await _mount(t, manage: false, width: 320, scale: 1.55);
    expect(find.text('Добавить счёт'), findsNothing);
    await _tap(t, 'Открыть сверку');
    for (final n in [20000000, 30000000, 50000000]) {
      await _show(t, find.text(formatMoney(n)));
      expect(find.text(formatMoney(n)), findsOneWidget);
    }
    await _show(t, find.text('Задачи по разнице'));
    expect(find.text('Связать расход'), findsNothing);
    expect(find.text('Поставить задачу'), findsNothing);
    expect(api.writes, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('67 · обновление по сигналу, снятие доступа и поиск', (t) async {
    final api = await _mount(t);
    await t.enterText(find.byType(TextField), 'котельная');
    await t.pumpAndSettle();
    expect(find.text('Открыть сверку'), findsNothing);
    api.recipient = 'Котельная';
    api.sync.changed();
    await t.pumpAndSettle();
    expect(api.reads, 2);
    expect(find.text('котельная'), findsOneWidget);
    expect(find.text('Открыть сверку'), findsOneWidget);
    api.sync.denied = true;
    api.sync.notifyListeners();
    await t.pumpAndSettle();
    expect(find.text('Открыть сверку'), findsNothing);
  });

  testWidgets('67 · привязка без второго списания и без сброса суммы', (
    t,
  ) async {
    final api = await _mount(t, direct: true);
    await _tap(t, 'Связать расход');
    await _tap(t, 'Проведённый расход');
    final option = find.textContaining('№4 ·');
    await _show(t, option);
    await t.tap(option);
    await t.pumpAndSettle();
    await _fill(t, 'amount', '500000,01');
    await _tap(t, 'Подтвердить связь');
    expect(api.writes, isEmpty);
    await _fill(t, 'amount', '500000,00');
    await _tap(t, 'Подтвердить связь');
    expect(api.writes.single.$1, '/reports/rso/42/payments');
    expect(api.writes.single.$2, {
      'entry_id': 4,
      'version': 1,
      'amount_cents': 50000000,
    });
    await _show(t, find.text('Убрать связь'));
    expect(t.takeException(), isNull);
  });

  testWidgets('67 · при потере сети черновик сохраняется только локально', (
    t,
  ) async {
    final api = await _mount(t, direct: true, offline: true);
    await _tap(t, 'Связать расход');
    expect(api.reads, 1);
    await _tap(t, 'Уточнить счёт');
    await _fill(t, 'contract', 'Поправка № 3');
    api.sync.changed();
    await t.pumpAndSettle();
    expect(find.text('Поправка № 3'), findsOneWidget);
    await _tap(t, 'Сохранить изменения');
    expect(api.writes, isEmpty);
    await _tap(t, 'Сохранить черновик');
    expect(api.sync.drafts.values.single['fields']['contract'], 'Поправка № 3');
    await _tap(t, 'Уточнить счёт');
    await _tap(t, 'Восстановить черновик');
    expect(find.text('Поправка № 3'), findsOneWidget);
    expect(api.writes, isEmpty);
  });

  testWidgets('67 · ввод счёта в копейках, ОДПУ и корректировка', (t) async {
    final api = await _mount(t, width: 320, scale: 1.4);
    await _tap(t, 'Добавить счёт');
    await _tap(t, 'Дом');
    await _tap(t, 'Мира, 10');
    await _tap(t, 'Услуга');
    await _tap(t, 'Отопление');
    await _fill(t, 'document', 'Счёт 67');
    await _fill(t, 'recipient', 'Теплосеть');
    await _fill(t, 'contract', 'Договор 67');
    await _fill(t, 'price', '2000');
    await _fill(t, 'volume', '1000,123');
    await _fill(t, 'amount', '2 000 000,01');
    await _fill(t, 'correction', '0,01');
    await _tap(t, 'Вычесть из счёта');
    await _fill(t, 'correction_reason', 'Округление');
    await _fill(t, 'meter_start', '150,01');
    await _fill(t, 'meter_end', '1150,133');
    await _tap(t, 'Создать сверку');
    final sent = api.writes.single.$2;
    expect(sent['period'], '2024-01-01');
    expect(sent['amount_cents'], 200000001);
    expect(sent['correction_cents'], -1);
    expect(sent['evidence']['volume_milli'], 1000123);
    expect(sent['evidence']['meter_start_milli'], 150010);
    expect(sent.containsKey('charged_cents'), isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('67 · задача бухгалтеру и решение без изменения начислений', (
    t,
  ) async {
    final api = await _mount(t, direct: true);
    await _tap(t, 'Поставить задачу');
    await _tap(t, 'Вид проверки');
    await _tap(t, 'Уточнить счёт РСО');
    await _tap(t, 'Вид проверки');
    await _tap(t, 'Проверить платежи');
    await _tap(t, 'Ответственный');
    await _tap(t, 'Бухгалтер');
    await _fill(t, 'instruction', 'Уточнить период чека');
    await _tap(t, 'Поставить задачу');
    expect(api.writes.single.$1, '/reports/rso/42/tasks');
    expect(api.writes.single.$2['amount_cents'], 30000000);
    expect(api.writes.single.$2['assignee_id'], 5);
    expect(api.writes.single.$2['category'], 'payment');
    await _tap(t, 'Записать решение');
    await _fill(t, 'decision', 'Период подтверждён');
    await _tap(t, 'Записать решение');
    expect(api.writes.last.$1, '/reports/rso/42/tasks/8/resolve');
    expect(api.writes.last.$2['decision'], 'Период подтверждён');
    expect(api.writes, hasLength(2));
    expect(t.takeException(), isNull);
  });
}
