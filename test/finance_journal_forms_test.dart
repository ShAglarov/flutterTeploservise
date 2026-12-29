import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/journal/forms.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

class _Permissions extends PermissionStateNotifier {
  final bool readOnly;
  _Permissions(this.readOnly);
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    version: 1,
    permissions: {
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

class _Api extends FinanceApi {
  _Api({this.details = const {}, this.both}) : super(Dio());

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
        'houses': [],
      },
      '/journal/accounts' => [
        {...account, 'details': details},
        bank,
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
        'can_confirm': true,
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
      details = {
        'opening_proof': {
          'type': 'png',
          'sha256': sha256.convert(imageBytes).toString(),
        },
      };
      return {...account, 'details': details};
    }
    writes.add((path, data as Map<String, dynamic>));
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
  bool? both,
  Map<String, dynamic> details = const {},
  Future<PlatformFile?> Function()? picker,
}) async {
  final api = _Api(both: both, details: details);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        if (picker != null)
          openingProofPickerProvider.overrideWithValue(picker),
        permissionStateProvider.overrideWith(() => _Permissions(readOnly)),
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

  testWidgets('Остаток не задан и подтверждённый ноль различаются', (t) async {
    final api = await _open(t, const AccountsScreen());
    await _tap(t, 'Банк');
    await _tap(t, 'Задать остаток');
    await _fill(t, {'opening': '0', 'opening_document': 'Выписка № 5'});
    await _tap(t, 'Проверить');
    await _tap(t, 'Подтвердить');
    expect(api.writes.single.$1, '/journal/accounts/8/opening');
    final body = api.writes.single.$2;
    expect(body['version'], 3);
    expect(body['opening_cents'], 0);
    expect(body['opening_date'], _Api.today);
  });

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

  testWidgets('Новая касса с ограничениями и документом о начале учёта', (
    t,
  ) async {
    final api = await _open(t, const AccountsScreen());
    await _tap(t, 'Добавить кассу или счёт');
    await _tap(t, 'Подтвердить начальный остаток');
    await _fill(t, {
      'name': 'Офис',
      'opening': '40 000',
      'restricted': '6000',
      'opening_document': 'Сверка',
    });
    await _tap(t, 'Проверить');
    expect(find.text('Укажите основание ограничения'), findsOneWidget);
    await _fill(t, {'restriction_reason': 'Средства получателя'});
    await _tap(t, 'Проверить');
    await _tap(t, 'Подтвердить');
    expect(api.writes.single.$1, '/journal/accounts');
    final data = api.writes.single.$2;
    expect(data['opening_cents'], 4000000);
    expect(data['restricted_cents'], 600000);
    expect(data['details']['restriction_reason'], 'Средства получателя');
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
