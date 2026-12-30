import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/bank/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

class _Permissions extends PermissionStateNotifier {
  _Permissions(this.granted);
  final Set<String> granted;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      for (final permission in granted) 'finance.$permission': true,
    },
  );

  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

const today = '2026-05-12';
const account = {
  'id': 1,
  'name': 'Счёт УК',
  'active': true,
  'balance_cents': 500000,
  'available_cents': 300000,
  'opening_date': '2026-04-01',
  'reconciled_on': null,
};
Map<String, dynamic> _row(int id, int amount, {String source = 'statement'}) =>
    {
      'id': id,
      'source': source,
      'account_id': 1,
      'occurred_on': today,
      'status': 'pending',
      'amount_cents': amount,
      'remaining_cents': amount,
      'revision': 'r$id',
      'details': <String, dynamic>{
        'reference': '№$id',
        'payer': 'Плательщик $id',
        'purpose': 'Услуги ЖКХ',
      },
    };

class _FakeSync extends FinanceSync {
  final drafts = <String, String>{};
  bool failSave = false;

  @override
  bool offline = false;
  @override
  bool denied = false;

  void revoke() {
    denied = true;
    notifyListeners();
  }

  @override
  int get pending => 1;
  @override
  DateTime? get snapshotTime => null;
  @override
  void openQueue(BuildContext context) {}

  void disconnect() {
    offline = true;
    notifyListeners();
  }

  @override
  void reconnect() {
    offline = false;
    notifyListeners();
    changed();
  }

  @override
  Future<void> saveDraft(String key, Map<String, dynamic> value) async {
    if (failSave) throw StateError('Storage unavailable');
    drafts[key] = jsonEncode(value);
  }

  @override
  Future<Map<String, dynamic>?> readDraft(String key) async {
    final value = drafts[key];
    return value == null ? null : jsonDecode(value) as Map<String, dynamic>;
  }

  @override
  Future<void> deleteDraft(String key) async {
    drafts.remove(key);
  }
}

class _Fixture {
  _Fixture({this.sync});
  final _FakeSync? sync;
  int dayClosing = 500000;
  final requests = <RequestOptions>[];
  Iterable<RequestOptions> get writes =>
      requests.where((r) => r.method == 'POST');
  final row = _row(7, 985000);
  final child = _row(8, 40000, source: 'xls')..['account_id'] = 2;
  final accounts = <Map<String, dynamic>>[account];
  void otherAccounts() {
    row.addAll(_row(7, 100000, source: 'xls'));
    accounts.addAll([
      {...account, 'id': 2, 'name': 'Капремонт', 'kind': 'special'},
      {...account, 'id': 3, 'name': 'Запасной', 'kind': 'bank'},
      {...account, 'id': 4, 'name': 'Архивный', 'active': false},
      {...account, 'id': 5, 'name': 'Без остатка', 'opening_date': null},
    ]);
  }

  void split() {
    otherAccounts();
    row['remaining_cents'] = 60000;
    row['share_cents'] = 60000;
    row['details']['split'] = {
      'actor_id': 52,
      'at': '2026-05-10T09:30:00Z',
      'reason': 'Два счёта',
      'parts': [
        {'candidate_id': 7, 'account_id': 1, 'amount_cents': 60000},
        {'candidate_id': 8, 'account_id': 2, 'amount_cents': 40000},
      ],
    };
    child['details']['parent_id'] = 7;
  }

  final suggestions = <Map<String, dynamic>>[];
  final entries = <Map<String, dynamic>>[];
  final links = <Map<String, dynamic>>[];
  final holds = <Map<String, dynamic>>[];
  void reserve({int amount = 200000}) {
    holds.add({
      'entry_id': 41,
      'revision': 'hold-3',
      'amount_cents': amount,
      'history': [
        {
          'action': 'reserve',
          'actor_id': 45,
          'on': '2026-05-10',
          'amount_cents': 300000,
          'remaining_cents': 300000,
          'reason': 'Плательщик неизвестен',
        },
        {
          'action': 'allocate',
          'actor_id': 56,
          'on': today,
          'amount_cents': 300000 - amount,
          'remaining_cents': amount,
          'reason': 'Получена расшифровка',
          'category': 'Вода',
          'direction': 'rso',
          'account_number': '0012',
        },
      ],
    });
  }

  final grant = {'read', 'reconcile', 'export', 'correct', 'post'};
  late final permissions = _Permissions(grant);
  Completer<void>? postWait, listWait;

  Future<void> start(
    WidgetTester tester, {
    double width = 390,
    double height = 1280,
    ThemeData? theme,
    int? candidateId,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final binding = sync;
    if (binding != null) addTearDown(binding.dispose);
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          requests.add(options);
          if (options.path == '/finance/bank' && listWait != null) {
            await listWait!.future;
          }
          if (options.method == 'POST' && postWait != null) {
            await postWait!.future;
          }
          final data = switch (options.path) {
            '/finance/bank' => {
              'today': today,
              'accounts': accounts,
              'rows': [row],
              'total': 1,
              'versions': [
                {
                  'id': 9,
                  'period': '2026-05-01',
                  'filename': 'май.xlsx',
                  'version': 2,
                  'previous_id': 8,
                  'account_id': 1,
                  'row_count': 2,
                  'total_cents': 1000000,
                  'created_at': today,
                  'details': <String, dynamic>{
                    'added': 1,
                    'unchanged': 1,
                    'removed': 1,
                  },
                },
              ],
              'issues': [
                {
                  'id': 17,
                  'kind': holds.isEmpty ? 'missing' : 'unallocated',
                  'candidate_id': 7,
                  'status': 'open',
                  'account_id': 1,
                  'description': holds.isEmpty
                      ? 'Строка исчезла'
                      : 'Проверьте резерв',
                  'created_at': today,
                  'version_id': 9,
                  'previous_id': 8,
                },
              ],
            },
            '/finance/bank/8' => {...child, 'account': accounts[1]},
            '/finance/bank/7' => {
              ...row,
              'links': links,
              'holds': holds,
              'account': account,
              'entries': entries,
              'candidates': suggestions,
            },
            '/finance/bank/day' => {
              'opening_cents': 500000,
              'closing_cents': dayClosing,
              'pending_count': 1,
              'statement_cents': 985000,
              'candidate_ids': [7],
            },
            '/finance/bank/export.xlsx' => Uint8List.fromList([80, 75, 3, 4]),
            '/finance/bank/import' || '/finance/bank/statement' => {
              'created': 1,
              'matched': 0,
              'duplicates': 0,
            },
            _ => row,
          };
          handler.resolve(
            Response(requestOptions: options, statusCode: 200, data: data),
          );
        },
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentOrganizationProvider.overrideWithBuild((_, _) => 1),
          financeApiProvider.overrideWith((ref) {
            ref.watch(currentOrganizationProvider);
            final api = FinanceApi(dio);
            if (binding != null) bindFinanceSync(api, binding);
            ref.onDispose(api.close);
            return api;
          }),
          permissionStateProvider.overrideWith(() => permissions),
        ],
        child: MaterialApp(
          theme: theme,
          home: BankScreen(candidateId: candidateId),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, String text) async {
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String label, String value) async {
  final field = find.widgetWithText(TextField, label).last;
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pump();
}

List<MethodCall> _mockCsvPicker(WidgetTester tester) {
  const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
  final messenger = tester.binding.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  messenger.setMockMethodCallHandler(channel, (call) async {
    calls.add(call);
    if (call.method == 'save') return null;
    final data = Uint8List.fromList('12.05.2026;123;55,00;AA;BB;100'.codeUnits);
    return [
      {
        'name': 'bank.csv',
        'size': data.length,
        'bytes': data,
        'path': 'bank.csv',
      },
    ];
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return calls;
}

void _oneSyncBar() {
  expect(find.byType(FinanceSyncBar), findsOneWidget);
  expect(find.text('На проверке · 1'), findsOneWidget);
}

Future<void> _openDay(WidgetTester tester) async {
  await _tap(tester, 'Все счета');
  await _tap(tester, 'Счёт УК');
  await _tap(tester, 'Сверка дня');
}

Future<void> _roundTripDraft(
  WidgetTester tester,
  _Fixture bank,
  String reopen,
  Map<String, String> fields,
) async {
  final sync = bank.sync!;
  _oneSyncBar();
  for (final field in fields.entries) {
    await _type(tester, field.key, field.value);
  }
  await _tap(tester, 'Сохранить черновик');
  expect(find.text('Черновик сохранён'), findsOneWidget);
  expect(sync.drafts.keys.single, startsWith('ui/bank/'));
  expect(bank.writes, isEmpty);
  await tester.pageBack();
  await tester.pumpAndSettle();
  await _tap(tester, reopen);
  expect(find.text(fields.values.last), findsNothing);
  await _tap(tester, 'Восстановить черновик');
  expect(find.text('Черновик восстановлен'), findsOneWidget);
  for (final field in fields.entries) {
    final input = find.widgetWithText(TextField, field.key).last;
    expect(tester.widget<TextField>(input).controller!.text, field.value);
  }
  expect(bank.writes, isEmpty);
  await _tap(tester, 'Удалить черновик');
  expect(find.text('Черновик удалён'), findsOneWidget);
  expect(sync.drafts, isEmpty);
  expect(bank.writes, isEmpty);
}

void main() {
  testWidgets('3.02 Третья цифра копеек блокирует списание у поля', (tester) async {
    final bank = _Fixture();
    await bank.start(tester);
    await tester.tap(find.byTooltip('Добавить выписку'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Ввести строку вручную');
    await _tap(tester, 'Поступление');
    await _tap(tester, 'Списание');
    await _type(tester, 'Номер операции банка', '007');
    await _type(tester, 'Контрагент', 'Банк');
    await _type(tester, 'Назначение платежа', 'Комиссия');
    await _type(tester, 'Сумма по выписке', '1,234');
    final error = find.text('Укажите рубли и до двух знаков копеек');
    expect(error, findsOneWidget);
    await _tap(tester, 'Добавить для сверки');
    expect(error, findsOneWidget);
    expect(bank.writes, isEmpty);
    await _type(tester, 'Сумма по выписке', '1,23');
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    await _tap(tester, 'Добавить для сверки');
    expect(bank.writes.single.data['amount_cents'], -123);
  });

  testWidgets(
    'Сигналы во время запроса догружают список один раз и сохраняют поиск',
    (tester) async {
      final sync = _FakeSync();
      final bank = _Fixture(sync: sync);
      await bank.start(tester);
      await _type(tester, 'Номер, контрагент, ЛС', 'Текст без отправки');
      bank.requests.clear();
      bank.listWait = Completer<void>();
      sync.changed();
      await tester.pumpAndSettle();
      expect(bank.requests, hasLength(1));
      expect(find.text('Текст без отправки'), findsOneWidget);
      for (int i = 0; i < 10; i++) {
        sync.changed();
      }
      await tester.pumpAndSettle();
      expect(bank.requests, hasLength(1));
      bank.listWait!.complete();
      await tester.pumpAndSettle();
      expect(bank.requests, hasLength(2));
      expect(bank.requests.last.queryParameters.containsKey('q'), isFalse);
      expect(find.text('Текст без отправки'), findsOneWidget);
    },
  );

  testWidgets(
    'Отзыв доступа через синхронизацию закрывает вложенный редактор',
    (tester) async {
      final sync = _FakeSync();
      final bank = _Fixture(sync: sync);
      await bank.start(tester, height: 1900);
      await _tap(tester, 'Плательщик 7');
      await _tap(tester, 'Новое движение');
      await _type(tester, 'Основание подтверждения', 'Не оставлять на экране');
      sync.revoke();
      await tester.pumpAndSettle();
      expect(find.textContaining('Доступ изменился'), findsOneWidget);
      expect(find.text('Плательщик 7'), findsNothing);
      expect(find.text('Не оставлять на экране'), findsNothing);
      expect(bank.writes, isEmpty);
    },
  );

  testWidgets(
    'Введённая вручную строка отправляется один раз после проверки и удаляется из черновиков',
    (tester) async {
      final sync = _FakeSync();
      final bank = _Fixture(sync: sync);
      await bank.start(tester, height: 1900);
      Future<void> open() async {
        await tester.tap(find.byTooltip('Добавить выписку'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Ввести строку вручную');
      }

      await open();
      sync.disconnect();
      await tester.pumpAndSettle();
      await _type(tester, 'Сумма по выписке', '25,');
      await _type(tester, 'Номер операции банка', '00029');
      await _type(tester, 'Контрагент', 'Ромашка');
      await _type(tester, 'Назначение платежа', 'Оплата по счёту');
      await _tap(tester, 'Сохранить черновик');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await open();
      await _tap(tester, 'Восстановить черновик');
      expect(find.text('25,'), findsOneWidget);
      await _type(tester, 'Сумма по выписке', '25,07');
      sync.reconnect();
      await tester.pumpAndSettle();
      expect(bank.writes, isEmpty);
      await _tap(tester, 'Добавить для сверки');
      expect(bank.writes.single.data['amount_cents'], 2507);
      expect(bank.writes.single.data['reference'], '00029');
      expect(sync.drafts, isEmpty);
      sync.changed();
      await tester.pumpAndSettle();
      expect(bank.writes, hasLength(1));
    },
  );

  testWidgets(
    'Черновик распределения хранит основание и сумму без снятия резерва',
    (tester) async {
      final bank = _Fixture(sync: _FakeSync())..reserve();
      await bank.start(tester, candidateId: 7, height: 2000);
      await _tap(tester, 'Распределить');
      await _roundTripDraft(tester, bank, 'Распределить', {
        'Сумма к распределению': '155,02',
        'Уточнённая статья': 'Отопление',
        'Основание решения': 'Проверен лицевой счёт',
      });
    },
  );

  testWidgets('Черновик внешней доли не исключает платёж при восстановлении', (
    tester,
  ) async {
    final bank = _Fixture(sync: _FakeSync())..otherAccounts();
    await bank.start(tester, candidateId: 7, height: 2000);
    await _tap(tester, 'Платёж другому получателю');
    await _roundTripDraft(tester, bank, 'Платёж другому получателю', {
      'Сумма другому получателю': '99,15',
      'Фактический получатель': 'Внешняя организация',
      'Основание исключения': 'Прямой договор',
    });
  });
  for (final width in [390.0, 1300.0]) {
    testWidgets('Сигнал обновляет список и открытую операцию, ширина $width', (
      tester,
    ) async {
      final sync = _FakeSync();
      final bank = _Fixture(sync: sync);
      await bank.start(tester, width: width, height: 1700);
      _oneSyncBar();
      await _type(tester, 'Номер, контрагент, ЛС', '007');
      await tester.tap(find.byTooltip('Найти'));
      await tester.pumpAndSettle();
      final query = {...bank.requests.last.queryParameters};
      expect(query['q'], '007');
      bank.requests.clear();
      bank.row['details']['payer'] = 'Житель 007';
      sync.changed();
      await tester.pumpAndSettle();
      expect(
        bank.requests
            .where((r) => r.path == '/finance/bank')
            .last
            .queryParameters,
        query,
      );
      expect(find.text('Житель 007'), findsOneWidget);
      expect(find.text('Сбросить'), findsOneWidget);

      await _tap(tester, 'Житель 007');
      _oneSyncBar();
      bank.requests.clear();
      bank.row['revision'] = 'r7-next';
      bank.row['details']['purpose'] = 'Уточнённая оплата за май';
      sync.changed();
      await tester.pumpAndSettle();
      expect(bank.requests.map((r) => r.path), contains('/finance/bank/7'));
      expect(find.text('Уточнённая оплата за май'), findsOneWidget);
      expect(find.text('Основание'), findsOneWidget);
      _oneSyncBar();
      if (width < 940) {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(find.text('Сбросить'), findsOneWidget);
      expect(bank.writes, isEmpty);
    });
  }

  testWidgets(
    'Сверка дня обновляет итог и сохраняет выбранную вкладку и счёт',
    (tester) async {
      final sync = _FakeSync();
      final bank = _Fixture(sync: sync);
      await bank.start(tester, width: 1000);
      await _openDay(tester);
      _oneSyncBar();
      bank.requests.clear();
      bank.dayClosing = 512345;
      sync.changed();
      await tester.pumpAndSettle();
      final day = bank.requests
          .where((r) => r.path == '/finance/bank/day')
          .last;
      expect(day.queryParameters, {'account_id': 1, 'day': today});
      expect(find.text(formatMoney(512345)), findsOneWidget);
      expect(find.text('Сверить по выписке'), findsOneWidget);
      _oneSyncBar();
      expect(bank.writes, isEmpty);
    },
  );

  testWidgets('Изменение данных и возврат связи не отправляют открытую форму', (
    tester,
  ) async {
    final sync = _FakeSync();
    final bank = _Fixture(sync: sync);
    await bank.start(tester, candidateId: 7, height: 1900);
    _oneSyncBar();
    await _tap(tester, 'Новое движение');
    await _type(tester, 'Статья поступления', 'Оплата услуг');
    await _type(tester, 'Основание подтверждения', 'Экземпляр бухгалтера');
    await _type(tester, 'Сумма зачисления', '150,07');
    bank.row['revision'] = 'r7-updated';
    sync.changed();
    await tester.pumpAndSettle();
    expect(find.textContaining('Данные могли измениться'), findsOneWidget);
    expect(find.text('Экземпляр бухгалтера'), findsOneWidget);
    expect(find.text('150,07'), findsOneWidget);
    sync.disconnect();
    await tester.pumpAndSettle();
    _oneSyncBar();
    expect(find.textContaining('Без сети'), findsWidgets);
    final action = find.widgetWithText(FilledButton, 'Подтвердить проведение');
    expect(tester.widget<FilledButton>(action).onPressed, isNull);
    await tester.tap(action, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(bank.writes, isEmpty);
    await _tap(tester, 'Обновить');
    expect(sync.offline, isFalse);
    expect(find.text('Экземпляр бухгалтера'), findsOneWidget);
    expect(find.text('150,07'), findsOneWidget);
    expect(bank.writes, isEmpty);
    expect(sync.drafts, isEmpty);
  });

  testWidgets(
    'Без сети нет экспорта и импорта CSV, после подключения нет отправки',
    (tester) async {
      final calls = _mockCsvPicker(tester);
      final sync = _FakeSync();
      final bank = _Fixture(sync: sync);
      await bank.start(tester);
      sync.disconnect();
      await tester.pumpAndSettle();
      final export = find.byWidgetPredicate(
        (widget) =>
            widget is IconButton &&
            widget.tooltip == 'Выгрузить отобранные операции в Excel',
      );
      expect(tester.widget<IconButton>(export).onPressed, isNull);
      await tester.tap(export, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(bank.requests.any((r) => r.path.endsWith('export.xlsx')), isFalse);
      expect(calls, isEmpty);
      await _tap(tester, 'Обновить');
      await tester.tap(find.byTooltip('Добавить выписку'));
      await tester.pumpAndSettle();
      await _tap(tester, 'Загрузить выписку CSV');
      await _tap(tester, 'Выбрать CSV');
      sync.disconnect();
      await tester.pumpAndSettle();
      expect(find.text('bank.csv'), findsOneWidget);
      final submit = find.widgetWithText(FilledButton, 'Загрузить для сверки');
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.tap(submit, warnIfMissed: false);
      await tester.pumpAndSettle();
      await _tap(tester, 'Обновить');
      expect(bank.writes, isEmpty);
      expect(sync.drafts, isEmpty);
      expect(find.text('bank.csv'), findsOneWidget);
      await _tap(tester, 'Загрузить для сверки');
      sync.reconnect();
      await tester.pumpAndSettle();
      expect(bank.writes.single.path, '/finance/bank/import');
      expect(calls, hasLength(1));
    },
  );

  testWidgets(
    'Черновик сверки дня доступен без сети только после явного восстановления',
    (tester) async {
      final sync = _FakeSync();
      final bank = _Fixture(sync: sync);
      await bank.start(tester, width: 1000, height: 1700);
      await _openDay(tester);
      await _tap(tester, 'Сверить по выписке');
      sync.disconnect();
      await tester.pumpAndSettle();
      await _roundTripDraft(tester, bank, 'Сверить по выписке', {
        'По выписке на начало': '5020,03',
        'По выписке на конец': '5511,09',
        'Основание и пояснение разницы': 'Сверка по бумажному экземпляру',
      });
      sync.reconnect();
      await tester.pumpAndSettle();
      expect(bank.writes, isEmpty);
    },
  );

  testWidgets(
    'Черновик разделения сохраняет выбранный счёт, обе суммы и основание',
    (tester) async {
      final bank = _Fixture(sync: _FakeSync())..otherAccounts();
      await bank.start(tester, height: 1900);
      await _tap(tester, 'Плательщик 7');
      await _tap(tester, 'Разделить по счетам');
      await _tap(tester, 'Счёт части 2');
      await _tap(tester, 'Капремонт');
      await _roundTripDraft(tester, bank, 'Разделить по счетам', {
        'Сумма части 1': '399,94',
        'Сумма части 2': '600,06',
        'Основание разделения': 'Счета двух получателей',
      });
      expect(find.text('Капремонт'), findsOneWidget);
    },
  );

  testWidgets(
    'Черновик подтверждения хранит сумму, комиссию и введённый текст',
    (tester) async {
      final bank = _Fixture(sync: _FakeSync());
      await bank.start(tester, height: 1900);
      await _tap(tester, 'Плательщик 7');
      await _tap(tester, 'Новое движение');
      await _roundTripDraft(tester, bank, 'Новое движение', {
        'Сумма зачисления': '1485,37',
        'Удержанная комиссия': '10,03',
        'Статья поступления': 'Услуги по договору',
        'Основание подтверждения': 'Сводная выписка за май',
      });
    },
  );

  testWidgets(
    'Изменение версии строки блокирует подтверждение и восстановление подбора',
    (tester) async {
      final sync = _FakeSync();
      final bank = _Fixture(sync: sync);
      bank.suggestions.add(_row(8, 600000, source: 'xls'));
      await bank.start(tester, height: 2100);
      await _tap(tester, 'Плательщик 7');
      const label = 'Включить строку № 8';
      final choice = find.widgetWithText(CheckboxListTile, label);
      bool? selected() => tester.widget<CheckboxListTile>(choice).value;

      await _tap(tester, label);
      await _tap(tester, 'Сохранить подбор');
      expect(find.text('Подбор сохранён'), findsOneWidget);
      final key = sync.drafts.keys.single;
      expect(key, 'ui/bank/selection/7/1');
      expect(await sync.readDraft(key), {
        'revision': 'r7',
        'parts': [
          {'id': 8, 'revision': 'r8'},
        ],
      });
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, 'Плательщик 7');
      expect(selected(), isFalse);
      await _tap(tester, 'Восстановить подбор');
      expect(selected(), isTrue);
      expect(find.textContaining('Подбор восстановлен'), findsOneWidget);

      bank.suggestions[0] = {...bank.suggestions.single, 'revision': 'r8-next'};
      sync.changed();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Выбранные данные изменились'),
        findsOneWidget,
      );
      expect(selected(), isTrue);
      final save = find.widgetWithText(TextButton, 'Сохранить подбор');
      expect(tester.widget<TextButton>(save).onPressed, isNull);
      await _tap(tester, 'Новое движение');
      expect(
        find.textContaining('Сверьте изменившиеся строки'),
        findsOneWidget,
      );
      expect(find.text('Подтвердить проведение'), findsNothing);
      await _tap(tester, 'Сбросить подбор');
      expect(selected(), isFalse);
      await _tap(tester, 'Восстановить подбор');
      expect(find.text('Данные изменились. Повторите подбор.'), findsOneWidget);
      expect(selected(), isFalse);
      await _tap(tester, 'Удалить сохранённый подбор');
      expect(sync.drafts, isEmpty);
      expect(bank.writes, isEmpty);
    },
  );

  testWidgets(
    'Черновик прежней версии операции не заменяет текущий ввод подтверждения',
    (tester) async {
      final sync = _FakeSync();
      final bank = _Fixture(sync: sync);
      await bank.start(tester, candidateId: 7, height: 1900);
      await _tap(tester, 'Новое движение');
      await _type(tester, 'Сумма зачисления', '625,34');
      await _type(tester, 'Основание подтверждения', 'Первоначальные сведения');
      await _tap(tester, 'Сохранить черновик');
      final saved = sync.drafts.values.single;
      await tester.pageBack();
      await tester.pumpAndSettle();

      bank.row['revision'] = 'r7-next';
      sync.changed();
      await tester.pumpAndSettle();
      await _tap(tester, 'Новое движение');
      await _type(tester, 'Сумма зачисления', '643,52');
      await _type(tester, 'Основание подтверждения', 'Уточнённые сведения');
      await _tap(tester, 'Восстановить черновик');
      expect(
        find.textContaining('Строка, счёт или движение изменились'),
        findsOneWidget,
      );
      expect(find.text('Черновик восстановлен'), findsNothing);
      expect(find.text('Уточнённые сведения'), findsOneWidget);
      expect(find.text('643,52'), findsOneWidget);
      expect(find.text('Первоначальные сведения'), findsNothing);
      expect(sync.drafts.values.single, saved);
      expect(bank.writes, isEmpty);
    },
  );

  testWidgets(
    'Ошибка сохранения не стирает текст и не отправляет подтверждение',
    (tester) async {
      final sync = _FakeSync()..failSave = true;
      final bank = _Fixture(sync: sync);
      await bank.start(tester, candidateId: 7, height: 1800);
      await _tap(tester, 'Новое движение');
      await _type(tester, 'Основание подтверждения', 'Незаполненный документ');
      await _tap(tester, 'Сохранить черновик');
      expect(
        find.textContaining('Не удалось сохранить черновик'),
        findsOneWidget,
      );
      expect(find.text('Незаполненный документ'), findsOneWidget);
      expect(sync.drafts, isEmpty);
      sync.failSave = false;
      await _tap(tester, 'Сохранить черновик');
      expect(sync.drafts.keys.single, startsWith('ui/bank/'));
      expect(bank.writes, isEmpty);
    },
  );

  testWidgets(
    'Переход по задаче банка загружает конкретную операцию без проведения',
    (tester) async {
      final f = _Fixture();
      await f.start(tester, candidateId: 7);
      expect(find.text('Операция № 7'), findsOneWidget);
      expect(f.requests.map((r) => r.path), contains('/finance/bank/7'));
      expect(f.writes, isEmpty);
    },
  );
  testWidgets('Нет прав — нет обращения к банку', (tester) async {
    final bank = _Fixture()..grant.clear();
    await bank.start(tester);
    expect(bank.requests, isEmpty);
    expect(find.textContaining('Нет доступа'), findsOneWidget);
  });

  testWidgets('Узкий экран и режим чтения. Отзыв доступа закрывает карточку', (
    tester,
  ) async {
    final bank = _Fixture()..grant.removeWhere((key) => key != 'read');
    await bank.start(tester, width: 320, height: 780);
    expect(find.byTooltip('Добавить выписку'), findsNothing);
    expect(
      find.byTooltip('Выгрузить отобранные операции в Excel'),
      findsNothing,
    );
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Новое движение'), findsNothing);
    expect(find.text('Основание'), findsOneWidget);
    bank.permissions.revoke();
    await tester.pumpAndSettle();
    expect(find.textContaining('Нет доступа'), findsOneWidget);
    expect(find.text('Плательщик 7'), findsNothing);
    expect(bank.writes, isEmpty);
  });

  testWidgets('Ручное списание хранит знак, копейки и ведущие нули номера', (
    tester,
  ) async {
    final bank = _Fixture();
    await bank.start(tester);
    await tester.tap(find.byTooltip('Добавить выписку'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Ввести строку вручную');
    await _tap(tester, 'Поступление');
    await _tap(tester, 'Списание');
    await _type(tester, 'Номер операции банка', '0017');
    await _type(tester, 'Контрагент', 'Банк');
    await _type(tester, 'Назначение платежа', 'Комиссия');
    await _type(tester, 'Сумма по выписке', '44,501');
    await _tap(tester, 'Добавить для сверки');
    expect(bank.writes, isEmpty);
    await _type(tester, 'Сумма по выписке', '44,50');
    await _tap(tester, 'Добавить для сверки');
    expect(bank.writes.single.data, {
      'account_id': 1,
      'occurred_on': today,
      'amount_cents': -4450,
      'reference': '0017',
      'payer': 'Банк',
      'purpose': 'Комиссия',
    });
    expect(bank.requests.last.queryParameters['source'], 'statement');
  });

  testWidgets('Сводная сумма и комиссия. Защита от второго нажатия', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.suggestions.addAll([
      _row(8, 600000, source: 'xls'),
      _row(9, 400000, source: 'xls'),
    ]);
    await bank.start(tester, height: 2000);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Включить строку № 8');
    await _tap(tester, 'Включить строку № 9');
    await _tap(tester, 'Новое движение');
    await _type(tester, 'Статья поступления', 'Оплата услуг');
    await _type(
      tester,
      'Основание подтверждения',
      'Реестр и подтверждение банка',
    );
    await _tap(tester, 'Подтвердить проведение');
    expect(find.textContaining('превышает сумму движения'), findsOneWidget);
    expect(bank.writes, isEmpty);
    await _type(tester, 'Удержанная комиссия', '150');
    expect(find.text(formatMoney(1485000)), findsOneWidget);
    bank.postWait = Completer<void>();
    await tester.tap(find.text('Подтвердить проведение'));
    await tester.pump();
    await tester.tap(find.text('Подтвердить проведение'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(bank.writes.single.path, '/finance/bank/7/confirm');
    final body = bank.writes.single.data;
    expect(body['fee_cents'], 15000);
    expect(body['amount_cents'], 985000);
    expect(body['revision'], 'r7');
    expect(body['allocations'], [
      {'candidate_id': 8, 'revision': 'r8', 'amount_cents': 600000},
      {'candidate_id': 9, 'revision': 'r9', 'amount_cents': 400000},
    ]);
    bank.postWait!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('На широком экране частичная связь списания не создаёт расход', (
    tester,
  ) async {
    final bank = _Fixture()..grant.remove('post');
    bank.row.addAll(_row(7, -10000));
    bank.entries.add({
      'id': 34,
      'account_id': 1,
      'account_kind': 'bank',
      'source': 'purchase',
      'category': 'Материалы',
      'delta_cents': -10000,
      'available_cents': -2500,
      'occurred_on': today,
      'reasons': ['Сумма'],
    });
    await bank.start(tester, width: 1300);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Новое движение'), findsNothing);
    await _tap(tester, 'Связать с движением');
    expect(find.text(formatMoney(-7500)), findsOneWidget);
    await _type(tester, 'Основание подтверждения', 'Частичная выписка');
    await _tap(tester, 'Подтвердить связь');
    final body = bank.writes.single.data;
    expect(body['entry_id'], 34);
    expect(body['amount_cents'], -2500);
    expect(body['fee_cents'], 0);
  });

  testWidgets('Утраченная строка открывает предыдущую версию без проведения', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row['details']['missing_version_id'] = 9;
    await bank.start(tester);
    await _tap(tester, 'Расхождения');
    await _tap(tester, 'Было · № 8');
    expect(bank.requests.last.queryParameters['version_id'], 8);
    await _tap(tester, 'Плательщик 7');
    expect(find.textContaining('отсутствует в версии'), findsOneWidget);
    expect(find.text('Новое движение'), findsNothing);
  });

  testWidgets(
    'Снятая пара связывается с исходной комиссией без нового расхода',
    (tester) async {
      final bank = _Fixture();
      bank.entries.add({
        'id': 50,
        'account_id': 1,
        'account_kind': 'bank',
        'source': 'bank',
        'category': 'Оплата ЖКХ',
        'delta_cents': 1000000,
        'available_cents': 1000000,
        'occurred_on': today,
        'fee_entry_id': 51,
        'fee_cents': 15000,
      });
      await bank.start(tester);
      await _tap(tester, 'Плательщик 7');
      await _tap(tester, 'Связать с движением');
      expect(find.textContaining('без повторного списания'), findsOneWidget);
      expect(find.text('Удержанная комиссия'), findsNothing);
      expect(find.text(formatMoney(500000)), findsOneWidget);
      await _type(tester, 'Основание подтверждения', 'Восстановление связи');
      await _tap(tester, 'Подтвердить связь');
      final body = bank.writes.single.data;
      expect(body['fee_cents'], 15000);
      expect(body['amount_cents'], 985000);
      expect(body['entry_id'], 50);
    },
  );

  testWidgets('Комментарий кассира не подставляется вместо номера банка', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll(_row(7, 15000, source: 'cashier'));
    bank.row['details']['reference'] = 'Зачислено со слов жильца';
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Комментарий кассира'), findsOneWidget);
    await _tap(tester, 'Новое движение');
    await _type(tester, 'Основание подтверждения', 'Квитанция и выписка');
    await _type(tester, 'Статья поступления', 'Вода');
    await _tap(tester, 'Подтвердить проведение');
    expect(bank.writes, isEmpty);
    await _type(tester, 'Номер операции банка', '003');
    await _tap(tester, 'Подтвердить проведение');
    expect(bank.writes.single.data['reference'], '003');
  });

  testWidgets('Ручные остатки и открытие несверенных строк дня', (
    tester,
  ) async {
    final bank = _Fixture();
    await bank.start(tester, width: 1000);
    await _tap(tester, 'Все счета');
    await _tap(tester, 'Счёт УК');
    await _tap(tester, 'Сверка дня');
    await _tap(tester, 'Проверить расхождения');
    await _tap(tester, 'Выписка № 7');
    expect(find.text('Операция № 7'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, 'Сверить по выписке');
    await _type(tester, 'По выписке на начало', '5000');
    await _type(tester, 'По выписке на конец', '14850,01');
    await _type(
      tester,
      'Основание и пояснение разницы',
      'Ожидает подтверждения',
    );
    expect(find.text(formatMoney(1)), findsOneWidget);
    await _tap(tester, 'Сохранить сверку');
    expect(bank.writes.single.path, '/finance/bank/day');
    expect(bank.writes.single.data['closing_cents'], 1485001);
  });

  testWidgets('Снятие связи не вызывает исправление движения', (tester) async {
    final bank = _Fixture();
    bank.row.addAll({
      'status': 'matched',
      'entry_id': 39,
      'remaining_cents': 0,
    });
    bank.links.add({
      'entry_id': 39,
      'id': 15,
      'entry_source': 'purchase',
      'reason': 'Счёт на оплату',
      'role': 'principal',
      'amount_cents': 985000,
      'active': true,
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Исправить движение'), findsNothing);
    await _tap(tester, 'Разделить пару');
    await _type(tester, 'Основание', 'Ошибочная связь');
    await _tap(tester, 'Подтвердить решение');
    expect(bank.writes.single.path, '/finance/bank/7/unlink');
    expect(bank.writes.single.data['link_id'], 15);
  });

  testWidgets('Возврат части суммы требует выбора исходного движения', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll(_row(7, -1550));
    bank.entries.add({
      'id': 76,
      'account_id': 1,
      'account_kind': 'bank',
      'source': 'bank',
      'category': 'Оплата ЖКХ',
      'delta_cents': 100000,
      'available_cents': 0,
      'occurred_on': today,
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Оформить возврат');
    await _type(tester, 'Основание подтверждения', 'Переплата');
    await _tap(tester, 'Подтвердить возврат');
    expect(bank.writes.single.data['reversal_of_id'], 76);
    expect(bank.writes.single.data['amount_cents'], -1550);
  });

  testWidgets('Дата и поиск передаются на сервер с сохранением фильтров', (
    tester,
  ) async {
    final bank = _Fixture();
    await bank.start(tester);
    await _type(tester, 'Номер, контрагент, ЛС', '012');
    await tester.tap(find.byTooltip('Найти'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Фильтры'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Вчера');
    await _tap(tester, 'Применить');
    final query = bank.requests.last.queryParameters;
    expect(query['q'], '012');
    expect(query['date_from'], '2026-05-11');
    expect(query['date_to'], '2026-05-11');
    await _tap(tester, 'Сбросить');
    expect(bank.requests.last.queryParameters, {'offset': 0, 'limit': 50});
  });

  testWidgets('Импорт CSV и Excel без постраничного лимита', (tester) async {
    final calls = _mockCsvPicker(tester);
    final bank = _Fixture();
    await bank.start(tester);
    await tester.tap(find.byTooltip('Добавить выписку'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Загрузить выписку CSV');
    await _tap(tester, 'Выбрать CSV');
    expect(find.text('bank.csv'), findsOneWidget);
    await _tap(tester, 'Загрузить для сверки');
    expect(bank.writes.single.path, '/finance/bank/import');
    final body = bank.writes.single.data as FormData;
    expect(body.fields.single.value, '1');
    expect(body.files.single.value.filename, 'bank.csv');
    await tester.tap(find.byTooltip('Выгрузить отобранные операции в Excel'));
    await tester.pumpAndSettle();
    expect(bank.requests.last.path, '/finance/bank/export.xlsx');
    expect(bank.requests.last.queryParameters, {
      'account_id': 1,
      'source': 'statement',
    });
    expect(calls.last.method, 'save');
    expect(calls.last.arguments['bytes'], [80, 75, 3, 4]);
  });

  testWidgets('Вложенная форма закрывается после отзыва прав', (tester) async {
    final bank = _Fixture();
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Новое движение');
    await _type(tester, 'Статья поступления', 'Вода');
    bank.permissions.revoke();
    await tester.pumpAndSettle();
    expect(find.textContaining('Нет доступа'), findsOneWidget);
    expect(find.text('Вода'), findsNothing);
    expect(bank.writes, isEmpty);
  });

  testWidgets('Изменение чека позволяет оставить подтверждённое зачисление', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll({
      'source': 'cashier',
      'status': 'conflict',
      'entry_id': 97,
      'remaining_cents': 0,
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Оставить зачисление по выписке');
    await _type(tester, 'Основание', 'Сверено по записи банка');
    await _tap(tester, 'Подтвердить решение');
    expect(bank.writes.single.path, '/finance/bank/7/verify');
    expect(bank.writes.single.data, {
      'revision': 'r7',
      'reason': 'Сверено по записи банка',
    });
  });

  testWidgets('Для выплаты доступна только связь с проведённым расходом', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll(_row(7, -20000));
    bank.row['details']['purpose'] = 'Расчёты с сотрудниками';
    bank.entries.add({
      'id': 55,
      'account_id': 1,
      'account_kind': 'bank',
      'source': 'payroll',
      'category': 'Расчёты с сотрудниками',
      'delta_cents': -20000,
      'available_cents': -20000,
      'occurred_on': today,
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Новое движение'), findsNothing);
    expect(find.text('Связать с движением'), findsOneWidget);
  });

  testWidgets('Исправление банковского движения передаёт положительную часть', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll({
      'status': 'matched',
      'entry_id': 21,
      'remaining_cents': 0,
    });
    bank.links.add({
      'id': 74,
      'entry_id': 21,
      'entry_source': 'bank',
      'amount_cents': 985000,
      'delta_cents': 985000,
      'active': true,
      'reason': 'Подтверждено',
      'role': 'principal',
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Исправить движение');
    await _type(tester, 'Сумма исправления', '56,78');
    await _type(tester, 'Основание исправления', 'Частичный возврат');
    expect(find.text(formatMoney(494322)), findsOneWidget);
    await _tap(tester, 'Провести исправление');
    expect(bank.writes.single.path, '/finance/bank/7/reverse');
    expect(bank.writes.single.data['amount_cents'], 5678);
  });

  testWidgets('Тёмная тема, крупный шрифт и длинное название на телефоне', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final bank = _Fixture();
    const name =
        'Общество с ограниченной ответственностью «Водоснабжение и водоотведение»';
    bank.row['details']['payer'] = name;
    await bank.start(
      tester,
      width: 360,
      height: 814,
      theme: AppTheme.darkTheme,
    );
    await _tap(tester, name);
    expect(find.text('Основание'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Проводку с закупкой нельзя исправить или вернуть через банк', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll({'entry_id': 21, 'remaining_cents': 5000});
    bank.links.add({
      'id': 74,
      'entry_id': 21,
      'entry_source': 'bank',
      'amount_cents': 980000,
      'delta_cents': 980000,
      'active': true,
      'reason': 'Подтверждено',
      'role': 'principal',
      'can_reverse': false,
    });
    bank.entries.add({
      'id': 22,
      'account_id': 1,
      'account_kind': 'bank',
      'source': 'bank',
      'category': 'Материалы',
      'delta_cents': -20000,
      'available_cents': 0,
      'occurred_on': today,
      'can_reverse': false,
    });
    await bank.start(tester, height: 1900);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Исправить движение'), findsNothing);
    expect(find.text('Оформить возврат'), findsNothing);
    expect(find.textContaining('в разделе закупок.'), findsNWidgets(2));
    expect(find.text('Разделить пару'), findsOneWidget);
  });

  testWidgets('Одна комиссия при смене связи на другое поступление', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.links.add({
      'id': 15,
      'entry_id': 81,
      'entry_source': 'bank',
      'amount_cents': -15000,
      'active': false,
      'role': 'fee',
      'reason': 'Снято',
    });
    bank.entries.add({
      'id': 99,
      'account_id': 1,
      'account_kind': 'bank',
      'source': 'bank',
      'category': 'Услуги',
      'delta_cents': 1000000,
      'available_cents': 1000000,
      'occurred_on': today,
    });
    await bank.start(tester, height: 1900);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Связать с движением');
    await tester.tap(find.textContaining('Связать с комиссией № 81'));
    await tester.pumpAndSettle();
    expect(find.text(formatMoney(500000)), findsOneWidget);
    await _type(
      tester,
      'Основание подтверждения',
      'Связь с верным зачислением',
    );
    await _tap(tester, 'Подтвердить связь');
    expect(bank.writes.single.data['entry_id'], 99);
    expect(bank.writes.single.data['fee_cents'], 15000);
  });

  testWidgets('До выяснения резервируется сумма без комиссии', (tester) async {
    final bank = _Fixture();
    await bank.start(tester, height: 1900);
    expect(find.text('Доступно к расходованию'), findsOneWidget);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Новое движение');
    await _type(tester, 'Удержанная комиссия', '150');
    await _type(tester, 'Основание подтверждения', 'Нет реквизитов договора');
    await _tap(tester, 'До выяснения');
    expect(find.text('Статья поступления'), findsNothing);
    expect(find.text('В резерв до выяснения'), findsOneWidget);
    expect(find.text(formatMoney(300000)), findsOneWidget);
    expect(find.text(formatMoney(1000000)), findsOneWidget);
    await _tap(tester, 'Подтвердить проведение');
    final body = bank.writes.single.data;
    expect(body['category'], 'До выяснения');
    expect(body['amount_cents'], 985000);
    expect(body['fee_cents'], 15000);
    expect(body['reason'], 'Нет реквизитов договора');
  });

  testWidgets(
    'Через расхождения открывается история даже после разделения пары',
    (tester) async {
      final bank = _Fixture()..reserve();
      await bank.start(tester, width: 950, height: 1500);
      await _tap(tester, 'Расхождения');
      expect(find.text('Закрыть с пояснением'), findsNothing);
      await _tap(tester, 'Резерв по операции № 7');
      await _tap(tester, 'История резерва (2)');
      expect(find.text('10.05.2026 · сотрудник № 45'), findsOneWidget);
      expect(find.text('12.05.2026 · сотрудник № 56'), findsOneWidget);
      expect(find.text('РСО'), findsOneWidget);
      expect(find.text('0012'), findsOneWidget);
      expect(find.text('Распределить'), findsOneWidget);
    },
  );

  testWidgets(
    'Распределение использует ревизию резерва, проверяет остаток и сохраняет ЛС',
    (tester) async {
      final bank = _Fixture()..reserve();
      await bank.start(tester);
      await _tap(tester, 'Плательщик 7');
      await _tap(tester, 'Распределить');
      await _type(tester, 'Уточнённая статья', 'Содержание');
      await _tap(tester, 'Направление');
      await _tap(tester, 'УК');
      await _type(tester, 'Лицевой счёт, если указан', '00011');
      await _type(tester, 'Основание решения', 'Письмо плательщика');
      await _type(tester, 'Сумма к распределению', '2000,01');
      await _tap(tester, 'Подтвердить распределение');
      expect(bank.writes, isEmpty);
      await _type(tester, 'Сумма к распределению', '1400,09');
      expect(find.text(formatMoney(59991)), findsOneWidget);
      expect(find.text(formatMoney(440009)), findsOneWidget);
      await _tap(tester, 'Подтвердить распределение');
      expect(bank.writes.single.path, '/finance/bank/7/allocate');
      expect(bank.writes.single.data, {
        'entry_id': 41,
        'action': 'allocate',
        'revision': 'hold-3',
        'amount_cents': 140009,
        'category': 'Содержание',
        'direction': 'uk',
        'account_number': '00011',
        'reason': 'Письмо плательщика',
      });
    },
  );

  testWidgets('Частичное снятие резерва не запрашивает статью и дату', (
    tester,
  ) async {
    final bank = _Fixture()..reserve();
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Снять резерв');
    expect(find.text('Уточнённая статья'), findsNothing);
    await _type(tester, 'Сумма снятия', '0,01');
    await _type(tester, 'Основание решения', 'Освободить остаток');
    await _tap(tester, 'Подтвердить снятие');
    expect(bank.writes.single.data, {
      'entry_id': 41,
      'action': 'release',
      'revision': 'hold-3',
      'amount_cents': 1,
      'reason': 'Освободить остаток',
    });
  });

  for (final removed in ['post', 'reconcile', 'zero']) {
    testWidgets('Нельзя изменить резерв без прав или остатка $removed', (
      tester,
    ) async {
      final bank = _Fixture()..reserve(amount: removed == 'zero' ? 0 : 200000);
      bank.grant.remove(removed);
      await bank.start(tester);
      await _tap(tester, 'Плательщик 7');
      expect(find.text('История резерва (2)'), findsOneWidget);
      expect(find.text('Распределить'), findsNothing);
      expect(find.text('Снять резерв'), findsNothing);
    });
  }

  testWidgets('Непроверенный получатель в реестре исключается без зачисления', (
    tester,
  ) async {
    final bank = _Fixture()..grant.remove('post');
    bank.row.addAll(_row(7, 1500, source: 'xls'));
    bank.row['details'].addAll({
      'recipient_unverified': true,
      'recipient': 'Фонд капитального ремонта',
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Подбор совпадений'), findsNothing);
    await _tap(tester, 'Платёж другому получателю');
    expect(find.text('Получатель по документу'), findsOneWidget);
    expect(find.text('Сумма другому получателю'), findsNothing);
    expect(find.text('Фактический получатель'), findsNothing);
    await _type(tester, 'Основание исключения', 'Счёт фонда в квитанции');
    await _tap(tester, 'Подтвердить исключение');
    expect(bank.writes.single.path, '/finance/bank/7/exclude');
    expect(bank.writes.single.data, {
      'recipient': 'Фонд капитального ремонта',
      'reason': 'Счёт фонда в квитанции',
      'revision': 'r7',
    });
  });

  testWidgets('Исключение сохраняет дату, автора и основание', (tester) async {
    final bank = _Fixture();
    bank.row.addAll({
      'source': 'xls',
      'status': 'ignored',
      'remaining_cents': 0,
    });
    bank.row['details'].addAll({
      'external_recipient': true,
      'recipient': 'Фонд капремонта',
      'excluded_at': '2026-05-10T09:30:12Z',
      'excluded_by': 23,
      'reason': 'Оплата по прямому договору',
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('10.05.2026, 09:30 UTC'), findsOneWidget);
    expect(find.text('23'), findsOneWidget);
    expect(find.text('Оплата по прямому договору'), findsOneWidget);
    expect(find.text('Новое движение'), findsNothing);
    expect(find.text('Платёж другому получателю'), findsNothing);
  });

  testWidgets('Кассир не может подменить получателя после зачисления', (
    tester,
  ) async {
    final bank = _Fixture();
    bank.row.addAll({
      'source': 'cashier',
      'entry_id': 42,
      'status': 'matched',
      'remaining_cents': 0,
    });
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Платёж другому получателю'), findsNothing);
  });

  testWidgets(
    'Для исключения обязательны получатель и основание, сверяющий видит чек',
    (tester) async {
      final bank = _Fixture()..grant.remove('read');
      bank.row['source'] = 'cashier';
      bank.row['details']['payment_id'] = 87;
      await bank.start(tester);
      await _tap(tester, 'Плательщик 7');
      expect(find.text('Чек № 87'), findsOneWidget);
      await _tap(tester, 'Платёж другому получателю');
      await _type(tester, 'Основание исключения', 'Прямой договор');
      await _tap(tester, 'Подтвердить исключение');
      expect(bank.writes, isEmpty);
      await _type(tester, 'Фактический получатель', 'Водоканал');
      await _tap(tester, 'Подтвердить исключение');
      expect(bank.writes.single.data['recipient'], 'Водоканал');
      expect(bank.writes.single.data.containsKey('amount_cents'), isFalse);
    },
  );

  testWidgets('Строка реестра с чужим получателем недоступна для расшифровки', (
    tester,
  ) async {
    final bank = _Fixture();
    final other = _row(9, 985000, source: 'xls');
    other['details'].addAll({
      'recipient_unverified': true,
      'recipient': 'Ресурсная компания',
    });
    bank.suggestions.add(other);
    await bank.start(tester);
    await _tap(tester, 'Плательщик 7');
    expect(find.textContaining('Не подтверждён получатель'), findsOneWidget);
    expect(find.text('Включить строку № 9'), findsNothing);
  });

  testWidgets('После смены УК форма резерва исчезает вместе с суммами', (
    tester,
  ) async {
    final bank = _Fixture()..reserve();
    await bank.start(tester);
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(BankScreen)),
      listen: false,
    );
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Распределить');
    await _type(tester, 'Уточнённая статья', 'Оплата за воду');
    bank.holds.clear();
    bank.row['details']['payer'] = 'Новая организация';
    scope.read(currentOrganizationProvider.notifier).set(2);
    await tester.pumpAndSettle();
    expect(find.text('Оплата за воду'), findsNothing);
    expect(find.text('Осталось в резерве'), findsNothing);
    expect(find.text('Новая организация'), findsOneWidget);
    expect(bank.writes, isEmpty);
  });

  testWidgets(
    'Смешанная квитанция. Исключаем только часть без превышения остатка',
    (tester) async {
      final bank = _Fixture()..grant.remove('post');
      bank.row.addAll(_row(7, 300000, source: 'xls'));
      await bank.start(tester);
      await _tap(tester, 'Плательщик 7');
      await _tap(tester, 'Платёж другому получателю');
      await _type(tester, 'Фактический получатель', 'Фонд капремонта');
      await _type(tester, 'Основание исключения', 'Сводная квитанция');
      await _type(tester, 'Сумма другому получателю', '3000,01');
      await _tap(tester, 'Подтвердить исключение');
      expect(bank.writes, isEmpty);
      expect(find.text('Сумма превышает несверенный остаток'), findsOneWidget);
      await _type(tester, 'Сумма другому получателю', '500,09');
      expect(find.text(formatMoney(249991)), findsOneWidget);
      await _tap(tester, 'Подтвердить исключение');
      expect(bank.writes.single.path, '/finance/bank/7/exclude');
      expect(bank.writes.single.data, {
        'revision': 'r7',
        'amount_cents': 50009,
        'recipient': 'Фонд капремонта',
        'reason': 'Сводная квитанция',
      });
    },
  );

  testWidgets(
    'После частичного зачисления исключаем только остаток кассового платежа',
    (tester) async {
      final bank = _Fixture();
      bank.row.addAll({
        'source': 'cashier',
        'entry_id': 41,
        'remaining_cents': 56007,
      });
      await bank.start(tester);
      await _tap(tester, 'Плательщик 7');
      await _tap(tester, 'Платёж другому получателю');
      expect(find.text('560,07'), findsOneWidget);
      await _type(tester, 'Фактический получатель', 'Теплосеть');
      await _type(tester, 'Основание исключения', 'Договор с РСО');
      await _tap(tester, 'Подтвердить исключение');
      expect(bank.writes.single.data['amount_cents'], 56007);
    },
  );

  testWidgets(
    'Ещё один получатель. История видна и при исключении всего остатка',
    (tester) async {
      final bank = _Fixture();
      bank.row.addAll(_row(7, 100000, source: 'xls'));
      bank.row['remaining_cents'] = 70000;
      bank.row['details']['external_parts'] = [
        {
          'amount_cents': 30000,
          'recipient': 'Водоканал',
          'reason': 'Прямой договор',
          'excluded_by': 6,
          'excluded_at': '2026-05-08T11:15:12+00:00',
        },
      ];
      await bank.start(tester, height: 1700);
      await _tap(tester, 'Плательщик 7');
      expect(find.text('Водоканал'), findsOneWidget);
      expect(find.text('Прямой договор'), findsOneWidget);
      expect(
        find.text('08.05.2026, 11:15 UTC · сотрудник № 6'),
        findsOneWidget,
      );
      expect(find.text('Исключить с пояснением'), findsNothing);
      await _tap(tester, 'Платёж другому получателю');
      await _type(tester, 'Фактический получатель', 'Энергосбыт');
      await _type(tester, 'Основание исключения', 'Счёт за электроэнергию');
      bank.row.addAll({'remaining_cents': 0, 'status': 'ignored'});
      bank.row['details']['external_parts'].add({
        'amount_cents': 70000,
        'recipient': 'Энергосбыт',
        'reason': 'Счёт за электроэнергию',
        'excluded_by': 7,
        'excluded_at': '2026-05-10T09:30:00Z',
      });
      await _tap(tester, 'Подтвердить исключение');
      expect(bank.writes.single.data['amount_cents'], 70000);
      expect(find.text('Платёж другому получателю'), findsNothing);
      expect(find.text('Энергосбыт'), findsOneWidget);
      expect(find.text('Водоканал'), findsOneWidget);
    },
  );

  for (final blocked in ['missing', 'conflict', 'recipient']) {
    testWidgets('Распределение смешанного платежа недоступно при $blocked', (
      tester,
    ) async {
      final bank = _Fixture();
      bank.row['source'] = 'xls';
      if (blocked == 'missing') bank.row['details']['missing_version_id'] = 90;
      if (blocked == 'conflict') bank.row['status'] = 'conflict';
      if (blocked == 'recipient') {
        bank.row['details']['recipient'] = 'Сторонний получатель';
      }
      await bank.start(tester);
      await _tap(tester, 'Плательщик 7');
      await _tap(tester, 'Платёж другому получателю');
      expect(find.text('Сумма другому получателю'), findsNothing);
    });
  }

  testWidgets(
    'Два своих счёта после внешней доли. Сумма должна сойтись до копейки',
    (tester) async {
      final bank = _Fixture()..otherAccounts();
      bank.grant.remove('post');
      bank.row['remaining_cents'] = 80000;
      bank.row['details']['external_parts'] = [
        {
          'amount_cents': 20000,
          'recipient': 'Водоканал',
          'reason': 'Прямой договор',
          'excluded_by': 6,
          'excluded_at': '2026-05-08T11:15:12+00:00',
        },
      ];
      await bank.start(tester, height: 1700);
      await _tap(tester, 'Плательщик 7');
      await _tap(tester, 'Разделить по счетам');
      expect(find.text('Счёт по документу'), findsOneWidget);
      expect(find.text('Счёт части 1'), findsNothing);
      expect(
        find.textContaining('отменить разделение будет нельзя'),
        findsOneWidget,
      );
      await _tap(tester, 'Счёт части 2');
      expect(find.text('Без остатка'), findsNothing);
      expect(find.text('Архивный'), findsNothing);
      expect(find.text('Счёт УК'), findsOneWidget);
      await _tap(tester, 'Капремонт');
      await _type(tester, 'Сумма части 1', '299,95');
      await _type(tester, 'Сумма части 2', '500,04');
      await _type(tester, 'Основание разделения', 'Сводная квитанция');
      await _tap(tester, 'Подтвердить разделение');
      expect(bank.writes, isEmpty);
      expect(find.textContaining('точно совпадать'), findsOneWidget);
      await _tap(tester, 'Внести остаток ${formatMoney(50005)}');
      await _tap(tester, 'Подтвердить разделение');
      expect(bank.writes.single.path, '/finance/bank/7/split');
      expect(bank.writes.single.data, {
        'revision': 'r7',
        'reason': 'Сводная квитанция',
        'parts': [
          {'account_id': 1, 'amount_cents': 29995},
          {'account_id': 2, 'amount_cents': 50005},
        ],
      });
    },
  );

  testWidgets('Счета выбираются один раз и могут быть добавлены или удалены', (
    tester,
  ) async {
    final bank = _Fixture()..otherAccounts();
    bank.row['source'] = 'cashier';
    bank.row['account_id'] = null;
    await bank.start(tester, height: 1900);
    await _tap(tester, 'Плательщик 7');
    await _tap(tester, 'Разделить по счетам');
    await _tap(tester, 'Счёт части 1');
    await _tap(tester, 'Счёт УК');
    await _tap(tester, 'Счёт части 2');
    expect(find.text('Счёт УК'), findsOneWidget);
    await _tap(tester, 'Капремонт');
    await _tap(tester, 'Добавить счёт');
    expect(find.text('Счёт части 3'), findsOneWidget);
    expect(find.text('Добавить счёт'), findsNothing);
    await _tap(tester, 'Убрать часть');
    expect(find.text('Счёт части 3'), findsNothing);
    expect(find.text('Капремонт'), findsOneWidget);
    expect(bank.writes, isEmpty);
  });

  testWidgets('Части открываются в обе стороны без фильтра чужого счёта', (
    tester,
  ) async {
    final bank = _Fixture()..split();
    await bank.start(tester, height: 1700);
    await _tap(tester, 'Все счета');
    await _tap(tester, 'Счёт УК');
    await _tap(tester, 'Плательщик 7');
    expect(find.text('Платёж другому получателю'), findsNothing);
    expect(find.text('Исключить с пояснением'), findsNothing);
    expect(find.text('Разделить по счетам'), findsNothing);
    expect(find.text('Новое движение'), findsOneWidget);
    await _tap(tester, 'Открыть часть № 8');
    expect(bank.requests.last.path, '/finance/bank/8');
    expect(
      bank.requests.last.queryParameters.containsKey('account_id'),
      isFalse,
    );
    expect(find.text('Платёж другому получателю'), findsNothing);
    expect(find.text('Исключить с пояснением'), findsNothing);
    expect(find.text('Отменить разделение'), findsNothing);
    expect(find.text('Новое движение'), findsOneWidget);
    await _tap(tester, 'Исходная строка № 7');
    expect(find.text('Части по счетам УК'), findsOneWidget);
    expect(find.text('Доля на этом счёте'), findsOneWidget);
    expect(find.text('Отменить разделение'), findsOneWidget);
    expect(bank.writes, isEmpty);
  });

  testWidgets(
    'Отмена сохраняет прежние части и возвращает исходную квитанцию',
    (tester) async {
      final bank = _Fixture()..split();
      await bank.start(tester, height: 1800);
      await _tap(tester, 'Плательщик 7');
      await _tap(tester, 'Отменить разделение');
      await _type(tester, 'Основание', 'Исправление реквизитов');
      final d = bank.row['details'];
      bank.row['details'] = {
        'payer': 'Плательщик 7',
        'split_history': [
          {
            'split': d['split'],
            'reason': 'Исправление реквизитов',
            'at': '2026-05-11T08:18:00Z',
            'actor_id': 34,
          },
        ],
      };
      bank.row['remaining_cents'] = 100000;
      bank.child['status'] = 'ignored';
      bank.child['details']['split_cancelled'] = true;
      await _tap(tester, 'Подтвердить решение');
      expect(bank.writes.single.path, '/finance/bank/7/undo-split');
      expect(bank.writes.single.data, {
        'revision': 'r7',
        'reason': 'Исправление реквизитов',
      });
      expect(find.text('Разделить по счетам'), findsOneWidget);
      await _tap(tester, 'История отмен (1)');
      expect(find.text('Исправление реквизитов'), findsOneWidget);
      expect(find.text('Два счёта'), findsOneWidget);
      await _tap(tester, 'Открыть часть № 8');
      expect(find.text('Разделение отменено'), findsOneWidget);
      expect(find.text('Новое движение'), findsNothing);
    },
  );

  testWidgets(
    'До зачисления можно отменить долю внешней организации без разделения по счетам',
    (tester) async {
      final bank = _Fixture();
      bank.row.addAll(_row(7, 10000, source: 'cashier'));
      bank.row['remaining_cents'] = 5000;
      bank.row['details']['external_parts'] = [
        {
          'amount_cents': 5000,
          'recipient': 'Водоканал',
          'reason': 'Прямой договор',
          'excluded_by': 6,
          'excluded_at': '2026-05-08T11:15:12+00:00',
        },
      ];
      await bank.start(tester, height: 1700);
      await _tap(tester, 'Плательщик 7');
      await _tap(tester, 'Отменить разделение');
      await _type(tester, 'Основание', 'Получатель указан неверно');
      await _tap(tester, 'Подтвердить решение');
      expect(bank.writes.single.path, '/finance/bank/7/undo-split');
    },
  );

  for (final block in ['correct', 'reconcile', 'entry', 'old_link']) {
    testWidgets('Отмена разделения недоступна при $block', (tester) async {
      final bank = _Fixture()..split();
      bank.grant.remove(block);
      if (block == 'entry') bank.row['entry_id'] = 152;
      if (block == 'old_link') {
        bank.links.add({
          'id': 45,
          'entry_id': 16,
          'role': 'principal',
          'amount_cents': 20000,
          'active': false,
        });
      }
      await bank.start(tester, height: 1700);
      await _tap(tester, 'Плательщик 7');
      expect(find.text('Отменить разделение'), findsNothing);
      expect(find.text('Исключить с пояснением'), findsNothing);
      expect(find.text('Платёж другому получателю'), findsNothing);
      expect(bank.writes, isEmpty);
    });
  }
}
