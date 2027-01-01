import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/journal/forms.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'finance_journal_sync_support.dart';

class _Permissions extends PermissionStateNotifier {
  final bool readOnly;
  final bool cashierOnly;
  _Permissions(this.readOnly, {this.cashierOnly = false});

  void keepCashierOnly() => state = const PermissionSnapshot(
    isLoaded: true,
    version: 2,
    permissions: {'finance.cashier': true},
  );

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    version: 1,
    permissions: cashierOnly
        ? {'finance.cashier': true}
        : {
            'finance.read': true,
            'finance.post': !readOnly,
            'finance.reconcile': !readOnly,
            'finance.manage': !readOnly,
            'finance.close': !readOnly,
            'finance.reopen': !readOnly,
            'finance.correct': !readOnly,
          },
  );
}

class _OptionsSync extends JournalTestSync {
  String stale = financeReadKey(
    '/journal/options',
    query: {'include_houses': false},
  );

  @override
  DateTime? snapshotFor(Iterable<String> keys) =>
      keys.contains(stale) ? DateTime(2026, 4, 12) : null;
}

class _Api extends FinanceApi {
  _Api({
    this.details = const {},
    this.both,
    this.newCash = false,
    this.mayConfirm = false,
  }) : super(Dio());

  final bool newCash;
  bool mayConfirm;
  bool canReceive = true;
  int version = 3;
  Map<String, dynamic> bankDetails = {};
  static const openingCount = {
    'actor_id': 17,
    'opening_cents': 4000000,
    'opening_date': '2026-04-14',
    'opening_document': 'Сверка',
    'created_at': '2026-04-15T11:23:00',
  };

  final bool? both;
  Map<String, dynamic> details;
  String? uploadedPath;
  FormData? uploadedFile;
  static final imageBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  @override
  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) async {
    gets.add(path);
    return imageBytes;
  }

  final gets = <String>[];
  final optionQueries = <Map<String, dynamic>?>[];
  bool oldCacheOnly = false;
  bool missingHouses = false;
  Completer<void>? houseDelay;
  List<Map<String, dynamic>> houses = const [];
  final writes = <(String, Map<String, dynamic>)>[];
  bool timeout = false;
  bool bankConflict = false;

  static const account = <String, dynamic>{
    'id': 42,
    'kind': 'cash',
    'name': 'Касса участка',
    'active': true,
    'balance_cents': 4000000,
    'restricted_cents': 600000,
    'available_cents': 3000000,
    'opening_date': '2026-04-01',
    'opening_cents': 4000000,
    'details': {},
    'version': 3,
    'assignee_ids': [17],
  };
  static final bank = <String, dynamic>{
    ...account,
    'id': 8,
    'kind': 'bank',
    'name': 'Банк',
    'opening_date': null,
    'balance_cents': 0,
    'restricted_cents': 0,
    'available_cents': 0,
  };
  static const staff = [
    {'id': 17, 'name': 'Кассир'},
    {'id': 18, 'name': 'Сотрудник'},
  ];
  static const today = '2026-04-15';
  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    gets.add(path);
    if (path == '/journal/options') {
      optionQueries.add(query);
      if (oldCacheOnly && query != null) {
        throw const FinanceOfflineException('Нет свежей копии');
      }
      if (query == null) {
        await houseDelay?.future;
        if (missingHouses) {
          throw const FinanceOfflineException('Справочник домов недоступен');
        }
      }
    }
    if (path.startsWith('/journal/results/')) return {'entry_id': 9};
    return switch (path) {
      '/context' => {'today': today},
      '/journal/bank-requisites' => [
        {
          'id': 27,
          'bank_name': 'Банк УК',
          'bank_account': '40702810000000001234',
          'is_default': true,
          'exists': false,
          'currency': 'RUB',
        },
        {
          'id': 28,
          'bank_name': 'Резервный банк',
          'bank_account': '40702810000000004321',
          'is_default': false,
          'exists': true,
          'currency': 'RUB',
        },
      ],
      '/journal/options' => {
        if (both != null) 'both': both,
        'today': today,
        'staff': staff,
        'accounts': [
          account,
          {...bank, 'opening_date': today},
        ],
        if (query == null) 'houses': houses,
      },
      '/journal/accounts' => [
        {
          ...account,
          'details': details,
          'version': version,
          if (newCash) ...{
            'opening_date': null,
            'balance_cents': 0,
            'opening_cents': 0,
            'restricted_cents': 0,
            'available_cents': 0,
            'can_confirm_count': mayConfirm,
          },
        },
        {...bank, 'details': bankDetails, 'version': version},
      ],
      '/journal/counts' => [
        {
          'id': 42,
          'name': 'Касса участка',
          'version': version,
          'details': {'opening_count': details['opening_count']},
        },
      ],
      '/journal/entries/7' => {
        'id': 7,
        'delta_cents': 100000,
        'amount_cents': 100000,
        'account_id': 42,
        'account_name': 'Касса участка',
        'details': {'to_account': 'Банк'},
        'kind': 'income',
        'category': 'Аренда',
        'can_refund': true,
        'refundable_cents': 2050,
        'occurred_on': '2026-04-10',
        'can_confirm': canReceive,
        'transfer_id': 25,
      },
      '/journal/periods' => [
        {
          'id': 5,
          'active': true,
          'through': '2026-04-11',
          'actor_id': 17,
          'created_at': '2026-04-12T10:00:00',
          'details': {
            'from': '2026-04-01',
            'total_cents': 4000000,
            'accounts': [],
            'reason': 'Сверено',
          },
        },
      ],
      '/staff' => staff,
      _ => throw StateError(path),
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    if (data is FormData) {
      uploadedFile = data;
      uploadedPath = path;
      final proof = {
        'opening_proof': {
          'type': 'png',
          'sha256': sha256.convert(imageBytes).toString(),
        },
      };
      version++;
      if (path == '/journal/accounts/8/proof') {
        bankDetails = proof;
        return {...bank, 'version': version, 'details': proof};
      }
      details = proof;
      return {...account, 'version': version, 'details': proof};
    }
    writes.add((path, data as Map<String, dynamic>));
    if (path == '/journal/accounts/42/count') {
      mayConfirm = false;
      version++;
      details = {
        'opening_count': {...openingCount, ...data},
      };
      return {'id': 42, 'version': version};
    }
    if (bankConflict) {
      final request = RequestOptions(path: path, method: 'POST');
      throw DioException(
        requestOptions: request,
        response: Response(
          requestOptions: request,
          statusCode: 409,
          data: {
            'detail': {
              'code': 'bank_reference_exists',
              'message':
                  'Документ уже учтён. Сопоставьте выписку с готовой операцией.',
            },
          },
        ),
      );
    }
    if (timeout) {
      throw DioException(
        requestOptions: RequestOptions(path: path, method: 'POST'),
        type: DioExceptionType.receiveTimeout,
      );
    }
    return {'id': 31, 'entry_id': 9};
  }

  @override
  Future<dynamic> patch(String path, [Object? data]) => post(path, data);
}

Future<_Api> _open(
  WidgetTester t,
  Widget page, {
  bool readOnly = false,
  bool cashierOnly = false,
  _Api? injected,
  bool? both,
  Map<String, dynamic> details = const {},
  Future<PlatformFile?> Function()? picker,
}) async {
  final api = injected ?? _Api(both: both, details: details);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        if (picker != null)
          openingProofPickerProvider.overrideWithValue(picker),
        permissionStateProvider.overrideWith(
          () => _Permissions(readOnly, cashierOnly: cashierOnly),
        ),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push<int>(MaterialPageRoute<int>(builder: (_) => page)),
              child: const Text('Начать'),
            ),
          ),
        ),
      ),
    ),
  );
  await _tap(t, 'Начать');
  return api;
}

Future<void> _tap(WidgetTester t, String label) async {
  final finder = find.text(label).first;
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

Future<void> _fill(WidgetTester t, Map<String, String> values) async {
  for (final item in values.entries) {
    final field = find.byKey(ValueKey(item.key));
    await t.ensureVisible(field);
    await t.enterText(field, item.value);
  }
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Проведение перевода блокирует только снимок его запроса', (
    t,
  ) async {
    final api = _Api();
    final sync = _OptionsSync();
    addTearDown(sync.dispose);
    bindFinanceSync(api, sync);
    await _open(
      t,
      const JournalForm(action: 'transfer', accountId: 42),
      injected: api,
    );
    for (final choice in ['Банк', 'Кассир', 'Сотрудник']) {
      await _tap(t, 'Выберите');
      await _tap(t, choice);
    }
    await _fill(t, {
      'amount': '123,45',
      'document': 'Акт № 5',
      'description': 'Учебный перевод',
    });
    await _tap(t, 'Проверить');
    final button = find.widgetWithText(FilledButton, 'Провести операцию');
    expect(t.widget<FilledButton>(button).onPressed, isNull);
    expect(find.textContaining('Сохранённые данные'), findsOneWidget);
    sync.stale = '/journal/options';
    sync.update();
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(button).onPressed, isNotNull);
    expect(find.textContaining('Сохранённые данные'), findsNothing);
    expect(api.writes, isEmpty);
  });

  testWidgets(
    'Для перевода, поступления и расхода достаточно лёгкого справочника',
    (t) async {
      final api = _Api();
      final sync = JournalTestSync();
      final action = ValueNotifier('transfer');
      addTearDown(action.dispose);
      addTearDown(sync.dispose);
      bindFinanceSync(api, sync);
      await _open(
        t,
        ValueListenableBuilder<String>(
          valueListenable: action,
          builder: (_, op, _) => JournalForm(action: op, accountId: 42),
        ),
        injected: api,
      );
      const light = {'include_houses': false};
      String key() =>
          t.widget<FinanceSyncBar>(find.byType(FinanceSyncBar)).keys.single;
      expect(api.optionQueries, [light]);
      expect(key(), financeReadKey('/journal/options', query: light));
      expect(find.text('Связи с домом и договором'), findsNothing);
      await _fill(t, {'amount': '999,10'});
      sync.changed();
      await t.pumpAndSettle();
      expect(api.optionQueries, [light, light]);
      expect(find.text('999,10'), findsOneWidget);
      for (final op in ['expense', 'income']) {
        action.value = op;
        await t.pumpAndSettle();
        expect(find.text('Связи с домом и договором'), findsOneWidget);
        expect(find.text('999,10'), findsNothing);
        expect(key(), financeReadKey('/journal/options', query: light));
        expect(find.text('Выбрать дом'), findsOneWidget);
      }
      expect(api.optionQueries, [light, light, light, light]);
      expect(api.writes, isEmpty);
    },
  );

  const manual = {
    'amount': '123,45',
    'counterparty': 'Сервис',
    'document': 'Акт № 5',
    'description': 'Учебная услуга',
    'reason': 'По договору',
  };
  const light = {'include_houses': false};

  testWidgets('Исправленные поля расхода не остаются пустыми для проверки', (
    t,
  ) async {
    final api = await _open(
      t,
      const JournalForm(action: 'expense', accountId: 42),
    );
    await _tap(t, 'Проверить');
    expect(find.text('Проверьте выделенные поля'), findsOneWidget);
    expect(find.text('Заполните поле'), findsNWidgets(manual.length));
    await _fill(t, {'amount': '0'});
    expect(find.text('Сумма должна быть больше нуля'), findsOneWidget);
    expect(find.text('Заполните поле'), findsNWidgets(manual.length - 1));
    await _fill(t, manual);
    expect(find.text('Сумма должна быть больше нуля'), findsNothing);
    expect(find.text('Заполните поле'), findsNothing);
    expect(find.text('Проверьте выделенные поля'), findsNothing);
    await _tap(t, 'Проверить');
    expect(find.text('Провести операцию'), findsOneWidget);
    expect(api.writes, isEmpty);
  });

  for (final action in ['expense', 'income']) {
    testWidgets(
      'Операция $action без дома не читает полный список даже при обновлении',
      (t) async {
        final api = _Api()..missingHouses = true;
        final sync = JournalTestSync();
        bindFinanceSync(api, sync);
        addTearDown(sync.dispose);
        await _open(
          t,
          JournalForm(action: action, accountId: 42),
          injected: api,
        );
        await _fill(t, manual);
        sync.changed();
        await t.pumpAndSettle();
        await _tap(t, 'Проверить');
        await _tap(t, 'Провести операцию');
        expect(api.optionQueries, [light, light]);
        expect(api.writes.single.$2['amount_cents'], 12345);
        expect(api.writes.single.$2.containsKey('house_id'), isFalse);
        expect(api.writes.single.$2.containsKey('house_rule'), isFalse);
      },
    );
  }

  testWidgets(
    '87 тысяч домов загружаются по запросу, фильтр и выбор переживают проверку',
    (t) async {
      final api = _Api()
        ..houses = List.generate(
          87000,
          (i) => {'id': i + 1, 'name': 'Адрес ${i + 1}'},
        );
      final sync = _OptionsSync()..stale = '/journal/options';
      bindFinanceSync(api, sync);
      addTearDown(sync.dispose);
      await _open(
        t,
        const JournalForm(action: 'income', accountId: 42),
        injected: api,
      );
      await _fill(t, manual);
      expect(api.optionQueries, [light]);
      expect(find.textContaining('Сохранённые данные'), findsNothing);
      await _tap(t, 'Выбрать дом');
      expect(api.optionQueries, [light, null]);
      expect(find.textContaining('Сохранённые данные'), findsOneWidget);
      expect(find.text('Адрес 87000'), findsNothing);
      final search = find.byKey(const ValueKey('house_search'));
      await t.ensureVisible(search);
      await t.enterText(search, '87000');
      await t.pumpAndSettle();
      await _tap(t, 'Адрес 87000');
      await _tap(t, 'Проверить');
      final button = find.widgetWithText(FilledButton, 'Провести операцию');
      expect(t.widget<FilledButton>(button).onPressed, isNull);
      await _tap(t, 'Изменить');
      expect(find.text('87000'), findsOneWidget);
      expect(find.text('123,45'), findsOneWidget);
      sync.stale = '';
      sync.changed();
      await t.pumpAndSettle();
      expect(api.optionQueries, [light, null, null]);
      expect(find.text('87000'), findsOneWidget);
      await _tap(t, 'Проверить');
      await _tap(t, 'Провести операцию');
      expect(api.writes.single.$2['house_id'], 87000);
    },
  );

  testWidgets('Распределение сохраняет выбор из разных результатов поиска', (
    t,
  ) async {
    final api = _Api()
      ..houses = [
        for (int id = 1; id <= 100; id++) {'id': id, 'name': 'Адрес $id'},
        {'id': 112, 'name': 'Речная'},
        {'id': 222, 'name': 'Центральная'},
      ];
    await _open(
      t,
      const JournalForm(action: 'expense', accountId: 42),
      injected: api,
    );
    await _fill(t, manual);
    await _tap(t, 'Поровну между домами');
    final search = find.byKey(const ValueKey('house_search'));
    for (final name in ['Центральная', 'Речная']) {
      await t.ensureVisible(search);
      await t.enterText(search, name.toUpperCase());
      await t.pumpAndSettle();
      await _tap(t, name);
    }
    await _tap(t, 'Проверить');
    expect(find.text('Речная (№ 112) · ${formatMoney(6173)}'), findsOneWidget);
    expect(
      find.text('Центральная (№ 222) · ${formatMoney(6172)}'),
      findsOneWidget,
    );
    await _tap(t, 'Провести операцию');
    expect(api.optionQueries, [light, null]);
    expect(api.writes.single.$2['house_rule'], {
      'method': 'equal',
      'version': 1,
      'house_ids': [112, 222],
    });
  });

  testWidgets('Отзыв прав раньше ответа скрывает адреса и ввод', (t) async {
    final api = _Api()
      ..houses = [
        {'id': 12, 'name': 'Скрытый адрес'},
      ];
    final delayed = api.houseDelay = Completer<void>();
    final sync = JournalTestSync();
    bindFinanceSync(api, sync);
    addTearDown(sync.dispose);
    await _open(
      t,
      const JournalForm(action: 'expense', accountId: 42),
      injected: api,
    );
    await _fill(t, manual);
    final open = find.text('Поровну между домами');
    await t.ensureVisible(open);
    await t.tap(open);
    await t.pump();
    expect(api.optionQueries, [light, null]);
    sync.update(denied: true);
    await t.pump();
    delayed.complete();
    await t.pumpAndSettle();
    expect(find.text('Скрытый адрес'), findsNothing);
    expect(find.text('123,45'), findsNothing);
    expect(find.text('Проверить'), findsNothing);
    expect(api.writes, isEmpty);
  });

  testWidgets(
    'Ошибка домов оставляет ввод, повтор и событие обновляют выбранные дома',
    (t) async {
      final api = _Api()
        ..missingHouses = true
        ..houses = [
          {'id': 12, 'name': 'Первый'},
          {'id': 23, 'name': 'Второй'},
        ];
      final sync = JournalTestSync();
      bindFinanceSync(api, sync);
      addTearDown(sync.dispose);
      await _open(
        t,
        const JournalForm(action: 'expense', accountId: 42),
        injected: api,
      );
      await _fill(t, manual);
      await _tap(t, 'Поровну между домами');
      expect(find.text('Справочник домов недоступен'), findsOneWidget);
      await _tap(t, 'Проверить');
      expect(find.text('Провести операцию'), findsNothing);
      api.missingHouses = false;
      final delayed = api.houseDelay = Completer<void>();
      final retry = find.text('Повторить загрузку домов');
      await t.ensureVisible(retry);
      await t.tap(retry);
      await t.pump();
      sync.changed();
      await t.pump();
      expect(api.optionQueries, [light, null, null]);
      delayed.complete();
      await t.pumpAndSettle();
      expect(api.optionQueries, [light, null, null, null]);
      expect(find.text('123,45'), findsOneWidget);
      await _tap(t, 'Второй');
      await _tap(t, 'Первый');
      await _tap(t, 'Проверить');
      api.houses = [api.houses.first];
      sync.changed();
      await t.pumpAndSettle();
      expect(find.text('Проверьте выбор дома.'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Провести операцию'),
            )
            .onPressed,
        isNull,
      );
      expect(api.writes, isEmpty);
    },
  );

  testWidgets('Старая офлайн-копия доступна для поступления с домом', (
    t,
  ) async {
    final api = _Api()
      ..oldCacheOnly = true
      ..houses = [
        {'id': 25, 'name': 'Пятый дом'},
      ];
    final sync = JournalTestSync(offline: true);
    bindFinanceSync(api, sync);
    addTearDown(sync.dispose);
    await _open(
      t,
      const JournalForm(action: 'income', accountId: 42),
      injected: api,
    );
    expect(api.optionQueries, [light, null]);
    expect(t.widget<FinanceSyncBar>(find.byType(FinanceSyncBar)).keys, [
      '/journal/options',
    ]);
    await _fill(t, manual);
    await _tap(t, 'Выбрать дом');
    await _tap(t, 'Не выбрано');
    await _tap(t, 'Пятый дом');
    await _tap(t, 'Проверить');
    expect(find.text('Пятый дом'), findsOneWidget);
    expect(find.text('Сохранить на проверку'), findsOneWidget);
    expect(api.writes, isEmpty);
  });

  testWidgets('Без сети перевод может читать полную копию прежней версии', (
    t,
  ) async {
    final api = _Api()..oldCacheOnly = true;
    final sync = JournalTestSync(offline: true);
    addTearDown(sync.dispose);
    bindFinanceSync(api, sync);
    await _open(
      t,
      const JournalForm(action: 'transfer', accountId: 42),
      injected: api,
    );
    expect(api.optionQueries, [
      {'include_houses': false},
      null,
    ]);
    expect(find.text('Между своими счетами'), findsOneWidget);
    expect(t.widget<FinanceSyncBar>(find.byType(FinanceSyncBar)).keys, [
      '/journal/options',
    ]);
    expect(api.writes, isEmpty);
  });

  testWidgets('Номер из выписки уже учтён. Повторное проведение недоступно', (
    t,
  ) async {
    final api = await _open(
      t,
      const JournalForm(action: 'income', accountId: 8),
    );
    await _fill(t, {
      'amount': '10 000',
      'counterparty': 'Жилец',
      'document': '№123',
      'description': 'Поступление',
      'reason': 'По выписке',
    });
    await _tap(t, 'Проверить');
    api.bankConflict = true;
    await _tap(t, 'Провести операцию');
    expect(api.writes.length, 1);
    expect(find.textContaining('Документ уже учтён'), findsOneWidget);
    expect(find.text('Сопоставить с выпиской'), findsOneWidget);
    expect(find.text('Провести операцию'), findsNothing);
    await _tap(t, 'Изменить');
    expect(find.text('№123'), findsOneWidget);
  });

  testWidgets('Проверка суммы до записи, распределение и потерянный ответ', (
    t,
  ) async {
    final api = await _open(
      t,
      const JournalForm(action: 'income', accountId: 42),
    );
    await _fill(t, {
      'amount': '3 000,001',
      'counterparty': 'Жилец',
      'document': 'Акт № 5',
      'description': 'Возмещение',
      'reason': 'По заявлению',
    });
    await _tap(t, 'Проверить');
    expect(find.text('Введите рубли и до двух знаков копеек'), findsOneWidget);
    expect(api.writes, isEmpty);
    await _tap(t, 'Распределить между УК и РСО');
    await _fill(t, {'amount': '3 000,00', 'uk': '1800', 'rso': '1200.01'});
    await _tap(t, 'Проверить');
    expect(find.textContaining('должны совпадать'), findsOneWidget);
    await _fill(t, {'rso': '1200'});
    await _tap(t, 'Проверить');
    expect(api.writes, isEmpty);
    await _tap(t, 'Изменить');
    expect(find.text('Возмещение'), findsOneWidget);
    await _tap(t, 'Проверить');
    api.timeout = true;
    await _tap(t, 'Провести операцию');
    expect(find.textContaining('Проверьте журнал и остатки'), findsOneWidget);
    expect(find.text('Провести операцию'), findsNothing);
    expect(api.writes.single.$1, '/journal/manual');
    final body = api.writes.single.$2;
    expect(body['amount_cents'], 300000);
    expect(body['occurred_on'], _Api.today);
    expect(body['allocations'], [
      {'direction': 'uk', 'amount_cents': 180000},
      {'direction': 'rso', 'amount_cents': 120000},
    ]);
    await _tap(t, 'Проверить результат');
    expect(api.gets.last, '/journal/results/${body['request_id']}');
    expect(api.writes.length, 1);
    expect(find.text('Начать'), findsOneWidget);
  });

  testWidgets(
    'Выписка до старта, нулевой остаток подтверждается новой версией',
    (t) async {
      final api = await _open(
        t,
        const AccountsScreen(),
        picker: () async => PlatformFile(
          name: 'Выписка.png',
          size: _Api.imageBytes.length,
          bytes: _Api.imageBytes,
        ),
      );
      await _tap(t, 'Банк');
      expect(find.text('Подтвердить остаток'), findsNothing);
      await _tap(t, 'Прикрепить выписку');
      await _tap(t, 'Выбрать файл');
      await _tap(t, 'Проверить');
      expect(
        find.text('Начальный остаток ещё не подтверждён.'),
        findsOneWidget,
      );
      await _tap(t, 'Прикрепить копию');
      expect(api.uploadedPath, '/journal/accounts/8/proof');
      if (find.text('Подтвердить остаток').evaluate().isEmpty) {
        await _tap(t, 'Банк');
      }
      expect(find.text('Открыть копию основания'), findsOneWidget);
      await _tap(t, 'Подтвердить остаток');
      await _fill(t, {'opening': '0', 'opening_document': 'Выписка № 5'});
      await _tap(t, 'Проверить');
      await _tap(t, 'Подтвердить');
      expect(api.writes.single.$1, '/journal/accounts/8/opening');
      final body = api.writes.single.$2;
      expect(body['version'], 4);
      expect(body['opening_cents'], 0);
      expect(body['opening_date'], _Api.today);
    },
  );

  testWidgets(
    'Настройки меняют назначения, остаток недоступен для перезаписи',
    (t) async {
      final api = await _open(t, const AccountsScreen());
      await _tap(t, 'Касса участка');
      expect(find.text('Резервы · ${formatMoney(400000)}'), findsOneWidget);
      await _tap(t, 'Настройки');
      expect(find.byKey(const ValueKey('opening')), findsNothing);
      await _tap(t, 'Назначить кассиров');
      await _tap(t, 'Сотрудник');
      await _fill(t, {
        'reason': 'Дополнительная смена',
        'restriction_reason': 'Агентские',
      });
      await _tap(t, 'Проверить');
      await _tap(t, 'Подтвердить');
      expect(api.writes.single.$1, '/journal/accounts/42');
      final body = api.writes.single.$2;
      expect(body['version'], 3);
      expect(body['assignee_ids'], [17, 18]);
      expect(body.containsKey('opening_cents'), isFalse);
      expect(body['restricted_cents'], 600000);
    },
  );

  testWidgets('Проверяющий видит историю итогов без кнопок изменения', (
    t,
  ) async {
    final api = await _open(t, const PeriodsScreen(), readOnly: true);
    await _tap(t, '01.04.2026 — 11.04.2026');
    expect(find.text('Основание · Сверено'), findsOneWidget);
    expect(find.text('Закрыть период'), findsNothing);
    expect(find.text('Открыть повторно'), findsNothing);
    expect(api.writes, isEmpty);
  });

  testWidgets('Возврат с учётом уже возвращённого остатка', (t) async {
    final api = await _open(
      t,
      const JournalForm(action: 'refund', entry: {'id': 7}),
    );
    await _fill(t, {
      'amount': '20,51',
      'counterparty': 'Жилец',
      'document': 'Документ',
      'reason': 'Двойное зачисление',
    });
    await _tap(t, 'Проверить');
    expect(find.textContaining('Доступно не более'), findsOneWidget);
    await _fill(t, {'amount': '20,50'});
    await _tap(t, 'Проверить');
    await _tap(t, 'Провести возврат');
    expect(api.writes.single.$1, '/journal/entries/7/reverse');
    expect(api.writes.single.$2['amount_cents'], 2050);
  });

  testWidgets(
    'Зачисленный другим сотрудником перевод нельзя подтвердить ещё раз',
    (t) async {
      final api = _Api();
      final sync = JournalTestSync();
      addTearDown(sync.dispose);
      bindFinanceSync(api, sync);
      await _open(
        t,
        const JournalForm(action: 'confirm', entry: {'id': 7}),
        injected: api,
      );
      await _fill(t, {'document': 'Выписка 123'});
      await _tap(t, 'Проверить');
      api.canReceive = false;
      sync.changed();
      await t.pumpAndSettle();
      expect(find.text('Выписка 123'), findsOneWidget);
      expect(find.textContaining('Действие больше недоступно'), findsOneWidget);
      final button = find.widgetWithText(
        FilledButton,
        'Подтвердить зачисление',
      );
      expect(t.widget<FilledButton>(button).onPressed, isNull);
      expect(
        api.gets.where((path) => path == '/journal/entries/7'),
        hasLength(2),
      );
      expect(api.writes, isEmpty);
    },
  );

  testWidgets(
    'Изменение версии кассы сохраняет акт и блокирует устаревший остаток',
    (t) async {
      final api = _Api(
        newCash: true,
        mayConfirm: true,
        details: const {'opening_count': _Api.openingCount},
      );
      final sync = JournalTestSync();
      addTearDown(sync.dispose);
      bindFinanceSync(api, sync);
      await _open(t, const AccountsScreen(), injected: api);
      await _tap(t, 'Касса участка');
      await _tap(t, 'Подтвердить остаток');
      await _fill(t, {'opening_document': 'Акт № 123'});
      await _tap(t, 'Проверить');
      api.version++;
      sync.changed();
      await t.pumpAndSettle();
      expect(find.textContaining('Счёт уже изменился'), findsOneWidget);
      expect(find.text('Акт № 123'), findsOneWidget);
      final button = find.widgetWithText(FilledButton, 'Подтвердить');
      expect(t.widget<FilledButton>(button).onPressed, isNull);
      await _tap(t, 'Изменить');
      expect(find.text('Акт № 123'), findsOneWidget);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets(
    'Подтверждение перевода использует номер перевода, без второй суммы',
    (t) async {
      final api = await _open(
        t,
        const JournalForm(action: 'confirm', entry: {'id': 7}),
      );
      await _fill(t, {'document': 'Выписка'});
      await _tap(t, 'Проверить');
      await _tap(t, 'Подтвердить зачисление');
      expect(api.writes.single.$1, '/journal/transfers/25/confirm');
      expect(
        api.writes.single.$2.keys,
        unorderedEquals(['request_id', 'occurred_on', 'document']),
      );
    },
  );

  testWidgets('В пути учитываются обе стороны и лимит свободных средств', (
    t,
  ) async {
    final api = await _open(
      t,
      const JournalForm(action: 'transfer', accountId: 42),
    );
    await _tap(t, 'Выберите');
    await _tap(t, 'Банк');
    await _tap(t, 'В пути');
    await _tap(t, 'Выберите');
    await _tap(t, 'Кассир');
    await _tap(t, 'Выберите');
    await _tap(t, 'Сотрудник');
    await _fill(t, {
      'amount': '30 000,01',
      'occurred_time': '16:00',
      'document': 'Документ № 42',
      'description': 'Инкассация',
    });
    await _tap(t, 'Проверить');
    expect(find.textContaining('Доступно не более'), findsOneWidget);
    await _fill(t, {'amount': '10 000'});
    await _tap(t, 'Проверить');
    expect(find.textContaining('В пути до зачисления'), findsOneWidget);
    await _tap(t, 'Провести операцию');
    expect(api.writes.single.$1, '/journal/transfers');
    final data = api.writes.single.$2;
    expect(data['source_id'], 42);
    expect(data['destination_id'], 8);
    expect(data['sender_id'], 17);
    expect(data['recipient_id'], 18);
    expect(data['in_transit'], true);
    expect(data['amount_cents'], 1000000);
    expect(data['occurred_time'], '16:00');
  });

  testWidgets('Новая касса без старта направляет на пересчёт', (t) async {
    final api = await _open(t, const AccountsScreen());
    await _tap(t, 'Добавить кассу или счёт');
    await _fill(t, {'name': 'Офис'});
    expect(find.byKey(const ValueKey('opening')), findsNothing);
    expect(find.textContaining('Пересчитайте наличные'), findsOneWidget);
    await _tap(t, 'Проверить');
    await _tap(t, 'Подтвердить');
    expect(api.writes.single.$1, '/journal/accounts');
    final data = api.writes.single.$2;
    expect(data['kind'], 'cash');
    expect(data.containsKey('opening_cents'), isFalse);
    expect(data.containsKey('balance_cents'), isFalse);
  });

  testWidgets('Реквизиты УК загружаются по выбору и заполняют рублёвый счёт', (
    t,
  ) async {
    final api = await _open(t, const AccountsScreen());
    await _tap(t, 'Добавить кассу или счёт');
    expect(find.text('Заполнить из реквизитов УК'), findsNothing);
    await _tap(t, 'Касса');
    await _tap(t, 'Расчётный счёт');
    expect(api.gets, isNot(contains('/journal/bank-requisites')));
    await _tap(t, 'Заполнить из реквизитов УК');
    expect(api.gets.last, '/journal/bank-requisites');
    expect(find.textContaining('4070281000000000'), findsNothing);
    expect(find.textContaining('Уже добавлен'), findsOneWidget);
    final existing = find.widgetWithText(
      ListTile,
      'Резервный банк · •••• 4321',
    );
    expect(t.widget<ListTile>(existing).onTap, isNull);
    await _tap(t, 'Банк УК · •••• 1234');
    expect(
      find.textContaining('Номер счёта · 40702810000000001234'),
      findsOneWidget,
    );
    expect(api.writes, isEmpty);
    await _tap(t, 'Проверить');
    expect(find.textContaining('российский рубль (RUB)'), findsOneWidget);
    await _tap(t, 'Подтвердить');
    final data = api.writes.single.$2;
    expect(data['bank_requisites_id'], 27);
    expect(data['name'], 'Банк УК · •••• 1234');
    expect(data['details']['bank_name'], 'Банк УК');
    expect(data['details']['bank_account'], '40702810000000001234');
    expect(data['details']['currency'], 'RUB');
  });

  testWidgets('Ручное исправление номера снимает привязку к реквизитам', (
    t,
  ) async {
    final api = await _open(t, const AccountsScreen());
    await _tap(t, 'Добавить кассу или счёт');
    await _tap(t, 'Касса');
    await _tap(t, 'Расчётный счёт');
    await _fill(t, {'name': 'Платежи жителей'});
    await _tap(t, 'Заполнить из реквизитов УК');
    await _tap(t, 'Банк УК · •••• 1234');
    await _tap(t, 'Изменить реквизиты');
    await _fill(t, {'bank_account': '40702810000000006789'});
    await _tap(t, 'Проверить');
    await _tap(t, 'Подтвердить');
    final data = api.writes.single.$2;
    expect(data, isNot(contains('bank_requisites_id')));
    expect(data['name'], 'Платежи жителей');
    expect(data['details']['bank_account'], '40702810000000006789');
  });

  testWidgets('Чтение журнала не открывает реквизиты УК', (t) async {
    final api = await _open(t, const AccountsScreen(), readOnly: true);
    expect(find.text('Добавить кассу или счёт'), findsNothing);
    expect(api.gets, isNot(contains('/journal/bank-requisites')));
  });

  testWidgets(
    'Кассир видит только назначенные кассы. Повторный пересчёт использует новую версию',
    (t) async {
      final api = await _open(t, const AccountsScreen(), cashierOnly: true);
      expect(api.gets, ['/journal/counts']);
      expect(find.text('Банк'), findsNothing);
      expect(find.byTooltip('Периоды'), findsNothing);
      expect(find.text('Добавить кассу или счёт'), findsNothing);
      await _tap(t, 'Касса участка');
      expect(find.text('Настройки'), findsNothing);
      expect(find.text('Операции'), findsNothing);
      await _tap(t, 'Пересчитать наличные');
      await _fill(t, {
        'opening': '40 000,01',
        'opening_document': 'Пересчёт 1',
      });
      expect(find.byKey(const ValueKey('restricted')), findsNothing);
      await _tap(t, 'Проверить');
      await _tap(t, 'Сохранить пересчёт');
      expect(api.writes.single.$1, '/journal/accounts/42/count');
      final body = api.writes.single.$2;
      expect(body['opening_cents'], 4000001);
      expect(body['version'], 3);
      expect(
        body.keys,
        unorderedEquals([
          'request_id',
          'version',
          'opening_date',
          'opening_cents',
          'opening_document',
        ]),
      );
      if (find.text('Пересчитать повторно').evaluate().isEmpty) {
        await _tap(t, 'Касса участка');
      }
      expect(find.text('Подтвердить остаток'), findsNothing);
      await _tap(t, 'Пересчитать повторно');
      await _fill(t, {'opening': '0', 'opening_document': 'Пересчёт 2'});
      await _tap(t, 'Проверить');
      await _tap(t, 'Сохранить пересчёт');
      expect(api.writes.last.$2['version'], 4);
      expect(api.writes.last.$2['opening_cents'], 0);
      expect(api.gets.toSet(), {'/journal/counts', '/context'});
    },
  );

  testWidgets(
    'Автор пересчёта с правом настройки не может подтвердить свою сумму',
    (t) async {
      final api = await _open(
        t,
        const AccountsScreen(),
        injected: _Api(newCash: true),
      );
      await _tap(t, 'Касса участка');
      expect(find.text('Подтвердить остаток'), findsNothing);
      await _tap(t, 'Пересчитать наличные');
      await _fill(t, {'opening': '40 000', 'opening_document': 'Пересчёт'});
      await _tap(t, 'Проверить');
      await _tap(t, 'Сохранить пересчёт');
      expect(api.writes.single.$1, '/journal/accounts/42/count');
      if (find.text('Пересчитать повторно').evaluate().isEmpty) {
        await _tap(t, 'Касса участка');
      }
      expect(
        find.textContaining('Ждём подтверждения другим сотрудником'),
        findsOneWidget,
      );
      expect(find.text('Подтвердить остаток'), findsNothing);
    },
  );

  testWidgets(
    'Другой сотрудник подтверждает только дату и сумму последнего пересчёта',
    (t) async {
      final api = await _open(
        t,
        const AccountsScreen(),
        injected: _Api(
          newCash: true,
          mayConfirm: true,
          details: const {'opening_count': _Api.openingCount},
        ),
      );
      await _tap(t, 'Касса участка');
      await _tap(t, 'Подтвердить остаток');
      expect(find.byKey(const ValueKey('opening')), findsNothing);
      expect(find.byType(CalendarDatePicker), findsNothing);
      expect(
        find.text('Пересчёт на 14.04.2026 · ${formatMoney(4000000)}'),
        findsOneWidget,
      );
      await _fill(t, {'restricted': '6000', 'opening_document': 'Акт сверки'});
      await _tap(t, 'Проверить');
      expect(find.text('Укажите основание ограничения'), findsOneWidget);
      await _fill(t, {'restriction_reason': 'Средства получателя'});
      await _tap(t, 'Проверить');
      await _tap(t, 'Подтвердить');
      expect(api.writes.single.$1, '/journal/accounts/42/opening');
      final data = api.writes.single.$2;
      expect(data['opening_date'], '2026-04-14');
      expect(data['opening_document'], 'Акт сверки');
      expect(data['opening_cents'], 4000000);
      expect(data['restricted_cents'], 600000);
      expect(data['restriction_reason'], 'Средства получателя');
      expect(data.containsKey('balance_cents'), isFalse);
    },
  );

  testWidgets('Повторное открытие требует основания, сохраняет номер версии', (
    t,
  ) async {
    final api = await _open(t, const PeriodsScreen());
    await _tap(t, '01.04.2026 — 11.04.2026');
    await _tap(t, 'Открыть повторно');
    await _tap(t, 'Проверить');
    expect(find.text('Заполните поле'), findsOneWidget);
    await _fill(t, {'reason': 'Поздняя оплата, решение № 9'});
    await _tap(t, 'Проверить');
    await _tap(t, 'Подтвердить');
    expect(api.writes.single.$1, '/journal/periods/5/reopen');
    expect(api.writes.single.$2['reason'], 'Поздняя оплата, решение № 9');
    expect(api.gets.where((path) => path == '/journal/periods').length, 2);
  });

  testWidgets(
    'Смена прав на кассира скрывает справочник даже в прежнем сеансе',
    (t) async {
      await _open(t, const AccountsScreen());
      expect(find.text('Банк'), findsOneWidget);
      final provider = ProviderScope.containerOf(
        t.element(find.byType(AccountsScreen)),
        listen: false,
      );
      final access =
          provider.read(permissionStateProvider.notifier) as _Permissions;
      access.keepCashierOnly();
      await t.pumpAndSettle();
      expect(find.text('Банк'), findsNothing);
      expect(find.text('Касса участка'), findsNothing);
      expect(find.textContaining('Сеанс или права изменились'), findsOneWidget);
    },
  );

  testWidgets(
    'При смене сеанса заполненная форма скрывается с суммой и именами',
    (t) async {
      final api = await _open(
        t,
        const JournalForm(action: 'expense', accountId: 42),
      );
      await _fill(t, {'amount': '9 000', 'counterparty': 'Контрагент'});
      final provider = ProviderScope.containerOf(
        t.element(find.byType(JournalForm)),
        listen: false,
      );
      provider.updateOverrides([
        financeApiProvider.overrideWithValue(_Api()),
        permissionStateProvider.overrideWith(() => _Permissions(false)),
      ]);
      await t.pumpAndSettle();
      expect(find.text('9 000'), findsNothing);
      expect(find.text('Контрагент'), findsNothing);
      expect(find.text('Касса участка'), findsNothing);
      expect(find.textContaining('Сеанс или права изменились'), findsOneWidget);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets('УК без функции РСО видит только свои направления', (t) async {
    await _open(
      t,
      const JournalForm(action: 'income', accountId: 42),
      both: false,
    );
    expect(find.text('Распределить между УК и РСО'), findsNothing);
    await _tap(t, 'Требует распределения');
    expect(find.text('Ресурсоснабжение'), findsNothing);
    expect(find.text('Управление домами'), findsOneWidget);
  });

  testWidgets('Системный счёт защищён от изменения и прикрепления копии', (
    t,
  ) async {
    await _open(t, const AccountsScreen(), details: {'system': true});
    await _tap(t, 'Касса участка');
    expect(find.text('Операции'), findsOneWidget);
    expect(find.text('Настройки'), findsNothing);
    expect(find.text('В архив'), findsNothing);
    expect(find.text('Прикрепить копию основания'), findsNothing);
  });

  testWidgets('Основание недоступно проверяющему даже при наличии метаданных', (
    t,
  ) async {
    final api = await _open(
      t,
      const AccountsScreen(),
      readOnly: true,
      details: {
        'opening_proof': {'type': 'pdf'},
      },
    );
    await _tap(t, 'Касса участка');
    expect(find.text('Открыть копию основания'), findsNothing);
    expect(find.text('Прикрепить копию основания'), findsNothing);
    expect(api.gets.any((path) => path.endsWith('/proof')), isFalse);
  });

  testWidgets(
    'Основание проверяет размер, загружает одну копию, скрывает её при смене сеанса',
    (t) async {
      final pickedFiles = [
        PlatformFile(name: 'большой.pdf', size: 5242881),
        PlatformFile(
          name: 'Платёж.PNG',
          size: _Api.imageBytes.length,
          readStream: Stream.value(_Api.imageBytes),
        ),
      ];
      Future<PlatformFile> picker() async => pickedFiles.removeAt(0);
      final api = await _open(t, const AccountsScreen(), picker: picker);
      await _tap(t, 'Касса участка');
      await _tap(t, 'Прикрепить копию основания');
      await _tap(t, 'Выбрать файл');
      expect(
        find.text('Размер файла должен быть не более 5 МБ'),
        findsOneWidget,
      );
      expect(api.uploadedFile, isNull);
      await _tap(t, 'Выбрать файл');
      await _tap(t, 'Проверить');
      expect(api.uploadedFile, isNull);
      await _tap(t, 'Прикрепить копию');
      expect(api.uploadedPath, '/journal/accounts/42/proof');
      final upload = api.uploadedFile!;
      final fields = Map.fromEntries(upload.fields);
      expect(fields['version'], '3');
      expect(fields['request_id'], isNotEmpty);
      expect(upload.files.single.key, 'file');
      expect(upload.files.single.value.filename, 'opening.png');
      expect(upload.files.single.value.length, _Api.imageBytes.length);
      if (find.text('Открыть копию основания').evaluate().isEmpty) {
        await _tap(t, 'Касса участка');
      }
      expect(find.text('Прикрепить копию основания'), findsNothing);
      await _tap(t, 'Открыть копию основания');
      expect(api.gets.last, '/journal/accounts/42/proof');
      expect(find.byType(InteractiveViewer), findsOneWidget);
      final provider = ProviderScope.containerOf(
        t.element(find.byType(InteractiveViewer)),
        listen: false,
      );
      provider.updateOverrides([
        financeApiProvider.overrideWithValue(_Api()),
        openingProofPickerProvider.overrideWithValue(picker),
        permissionStateProvider.overrideWith(() => _Permissions(false)),
      ]);
      await t.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(find.textContaining('Сеанс или права изменились'), findsOneWidget);
    },
  );

  testWidgets('Копия с неверной контрольной суммой не отображается', (t) async {
    final api = await _open(
      t,
      const AccountsScreen(),
      details: {
        'opening_proof': {'type': 'png', 'sha256': '0' * 64},
      },
    );
    await _tap(t, 'Касса участка');
    await _tap(t, 'Открыть копию основания');
    expect(api.gets.last, '/journal/accounts/42/proof');
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(find.text('Обновить'), findsOneWidget);
  });
}
