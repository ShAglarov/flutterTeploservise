import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/annual/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

typedef _Json = Map<String, dynamic>;

const _draftKey = 'ui/annual/7/2025';

class _FakeSync extends FinanceSync {
  _FakeSync(_Api api, {Map<String, _Json>? storage})
    : persisted = storage ?? {} {
    bindFinanceSync(api, this);
    addTearDown(dispose);
  }

  final Map<String, _Json> persisted;
  final reads = <String>[];
  final writes = <String>[];
  final deletes = <String>[];
  bool failWrites = false;
  _Json get local => persisted[_draftKey]!['local'] as _Json;
  String get amount => local['amounts']['1150'][0] as String;

  @override
  bool offline = false;
  @override
  bool denied = false;
  @override
  int get pending => 0;
  @override
  DateTime? get snapshotTime => null;

  void signal({bool? offline, bool? denied}) {
    this.offline = offline ?? this.offline;
    this.denied = denied ?? this.denied;
    notifyListeners();
    changed();
  }

  // Копируем снимки, чтобы мутация карты редактора не выглядела записью на диск.
  _Json _copy(_Json value) => jsonDecode(jsonEncode(value)) as _Json;

  @override
  Future<_Json?> readDraft(String key) async {
    reads.add(key);
    final data = persisted[key];
    return data == null ? null : _copy(data);
  }

  @override
  Future<void> saveDraft(String key, _Json value) async {
    writes.add(key);
    if (failWrites) throw StateError('Ошибка записи');
    persisted[key] = _copy(value);
  }

  @override
  Future<void> deleteDraft(String key) async {
    deletes.add(key);
    if (failWrites) throw StateError('Ошибка удаления');
    persisted.remove(key);
  }

  @override
  void reconnect() => signal(offline: false);

  @override
  void openQueue(BuildContext context) {}
}

class _Api extends FinanceApi {
  _Api({this.name = 'Учебная УК', this.organizationId = 7}) : super(Dio());

  final int organizationId;

  final String name;
  final queries = <_Json>[];
  final posts = <(String, _Json)>[];
  final downloads = <String>[];
  final history = <_Json>[];
  final versions = <int, _Json>{};
  final loadedIds = <int>[];
  int startYear = 2025;
  int? failure;
  bool missingSnapshot = false;
  Completer<void>? posting;
  List<String> issues = [];
  _Json suggested = {};
  Completer<Uint8List>? pending;

  DioException _failure(int status) {
    final request = RequestOptions(path: '/annual');
    return DioException(
      requestOptions: request,
      response: Response(requestOptions: request, statusCode: status),
    );
  }

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (failure != null) throw _failure(failure!);
    if (path.startsWith('/annual/versions/')) {
      if (missingSnapshot) throw _failure(503);
      final id = int.parse(path.split('/').last);
      loadedIds.add(id);
      return versions[id];
    }
    expect(path, '/annual');
    queries.add(query!);
    final year = query['year'] as int? ?? startYear;
    final simple = query['mode'] == 'simple';
    final capital = !simple || query['capital'] == true;
    final cashflow = !simple || query['cashflow'] == true;
    _Json section(
      String key,
      String number,
      List<String> codes,
      List<String> columns,
    ) => {
      'key': key,
      'number': number,
      'title': 'Форма $number',
      'columns': columns,
      'rows': [
        for (final code in codes)
          {
            'key': code,
            'label': 'Статья $code',
            'group': 'Раздел',
            'total': code == '1600',
            'codes': [code, if (simple && code == '1150') '1160'],
            'negative': code == '2120',
          },
      ],
    };
    return {
      'organization_id': organizationId,
      'today': '2026-03-10',
      'year': year,
      'mode': simple ? 'simple' : 'full',
      'capital': capital,
      'cashflow': cashflow,
      'fields': [
        for (final key in [
          'name',
          if (startYear > 2025) ...['first_start', 'prior_start'],
          'complete',
          'policy',
        ])
          {
            'key': key,
            'label': 'Поле $key',
            'group': key == 'policy' ? 'Пояснения' : 'Организация',
            'required': true,
            'limit': key == 'policy' ? 10000 : 250,
            'options': key == 'complete' ? ['Да', 'Нет'] : [],
          },
      ],
      'defaults': {'name': name},
      'sections': [
        section(
          'balance',
          '0710001',
          ['1150', '1600'],
          ['$year', '${year - 1}', '${year - 2}'],
        ),
        section(
          'results',
          '0710002',
          ['2120', if (!simple) '2900'],
          ['$year', '${year - 1}'],
        ),
        if (capital)
          section('capital', '0710004', [
            '3300',
          ], List.generate(7, (i) => 'Компонент $i')),
        if (cashflow)
          section('cashflow', '0710005', ['4500'], ['$year', '${year - 1}']),
      ],
      'history': [...history],
      'latest_id': history
          .where((item) => item['year'] == year)
          .firstOrNull?['id'],
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    final payload = data as _Json;
    posts.add((path, payload));
    if (posting != null) await posting!.future;
    if (failure != null) throw _failure(failure!);
    if (path == '/annual/check') {
      return {'issues': issues, 'suggested': suggested};
    }
    expect(path, '/annual/versions');
    return _store(payload);
  }

  // Новая редакция, сохранённая другим бухгалтером, не является POST клиента.
  void publish(int amount) {
    _store({
      'organization_id': organizationId,
      'year': startYear,
      'status': 'draft',
      'mode': 'full',
      'capital': true,
      'cashflow': true,
      'fields': {'name': name},
      'codes': <String, String>{},
      'refs': <String, String>{},
      'amounts': {
        '1150': [amount, null, null],
      },
    });
  }

  _Json _store(_Json payload) {
    final id = 100 + history.length;
    final version =
        history.where((e) => e['year'] == payload['year']).length + 1;
    final meta = {
      'id': id,
      'version': version,
      'created_at': '2026-03-10T12:30:00Z',
    };
    history.insert(0, {
      ...meta,
      'year': payload['year'],
      'mode': payload['mode'],
      'status': payload['status'],
      'issue_count': issues.length,
    });
    return versions[id] = {...meta, 'report': payload, 'issues': issues};
  }

  @override
  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) async {
    downloads.add(path);
    if (pending != null) return pending!.future;
    throw _failure(failure ?? 404);
  }
}

Future<void> _mount(
  WidgetTester tester,
  _Api api, {
  bool read = true,
  bool manage = true,
  bool export = true,
  double width = 1100,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 940);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        currentOrganizationProvider.overrideWithBuild(
          (_, _) => api.organizationId,
        ),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            isAdmin: true,
            permissions: {
              'finance.read': read,
              'finance.manage': manage,
              'finance.export': export,
            },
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
        home: const AnnualReportScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label).first;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String key, String value) async {
  final field = find.byKey(ValueKey(key));
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> _flush(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pumpAndSettle();
}

Future<void> _tapContaining(WidgetTester tester, String label) async {
  final target = find.textContaining(label).first;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

// Действие может скрываться или оставаться отключённым в режиме без сети.
Future<void> _attempt(WidgetTester tester, String label) async {
  final target = find.text(label);
  if (target.evaluate().isEmpty) return;
  await tester.ensureVisible(target.first);
  await tester.tap(target.first, warnIfMissed: false);
  await tester.pumpAndSettle();
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await _flush(tester);
}

Future<_Api> _previous() async {
  final api = _Api()..startYear = 2026;
  for (final (status, amount) in [
    ('prepared', 110),
    ('prepared', 120),
    ('draft', 130),
  ]) {
    await api.post('/annual/versions', {
      'organization_id': 7,
      'year': 2025,
      'status': status,
      'mode': 'full',
      'cashflow': true,
      'capital': true,
      'fields': {'name': 'Архив', 'complete': 'Да', 'signer': 'Тест'},
      'codes': {'1150': '1160'},
      'refs': {'1150': '2'},
      'amounts': {
        '1150': [amount, 85, 50],
        '1600': [125, null, null],
        '2120': [-42, -39],
        '4500': [0, 5],
        '3300': [null, null, null, null, null, null, 23],
        '9999': [7, 8],
      },
    });
  }
  api.posts.clear();
  return api;
}

void main() {
  testWidgets('3.05 · выход из УК во время подтверждения смены года', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api);
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(AnnualReportScreen)),
      listen: false,
    );
    await _enter(tester, 'name', 'Местные правки');
    await tester.tap(find.byTooltip('Отчётный год'));
    await tester.pumpAndSettle();
    await _tap(tester, '2026');
    final confirm = find.widgetWithText(FilledButton, 'Сбросить правки');
    // Right after pop, before showDialog's future is handled.
    tester.widget<FilledButton>(confirm).onPressed!();
    scope.read(currentOrganizationProvider.notifier).set(null);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Местные правки'), findsNothing);
    expect(find.textContaining('Нет доступа'), findsOneWidget);
    expect(api.queries, hasLength(1));
    expect(api.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('3.05 · отмена и смена УК в отчёте при том же API', (
    tester,
  ) async {
    final api = _Api();
    final sync = _FakeSync(api)
      ..offline = true
      ..failWrites = true;
    await _mount(tester, api, width: 320, scale: 1.5);
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(AnnualReportScreen)),
      listen: false,
    );
    await _enter(tester, 'name', 'Местные правки');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final exit = find.widgetWithText(FilledButton, 'Выйти без сохранения');
    expect(exit.hitTestable(), findsOneWidget);
    expect(sync.writes, contains(_draftKey));
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.text('Местные правки'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final stale = tester.widget<FilledButton>(exit).onPressed!;
    scope.read(currentOrganizationProvider.notifier).set(8);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Местные правки'), findsNothing);
    stale();
    await tester.pumpAndSettle();
    expect(find.byType(AnnualReportScreen), findsOneWidget);
    expect(sync.persisted, isEmpty);
    expect(api.posts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Права read, manage и export независимы от роли', (tester) async {
    final api = _Api();
    await _mount(tester, api, read: false);
    expect(api.queries, isEmpty);
    expect(find.textContaining('Нет доступа'), findsOneWidget);
  });

  testWidgets('Только чтение без изменения данных', (tester) async {
    final api = _Api();
    await _mount(tester, api, manage: false, export: false);
    expect(api.queries, hasLength(1));
    expect(find.text('Сохранить черновик'), findsNothing);
    expect(find.text('Проверить'), findsNothing);
    await _tap(tester, 'Баланс');
    expect(find.text('Вставить таблицу'), findsNothing);
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const ValueKey('amount-1150-0')),
              matching: find.byType(TextField),
            ),
          )
          .readOnly,
      isTrue,
    );
    expect(api.posts, isEmpty);
  });

  testWidgets(
    'Вставка проверяет пакет целиком, сохраняет знак, пустоты, ноль и годы',
    (tester) async {
      final api = _Api();
      await _mount(tester, api);
      await _tap(tester, 'Баланс');
      await _enter(tester, 'amount-1150-2', '81');
      await _enter(tester, 'ref-1150', '2.1');
      await _tap(tester, 'Вставить таблицу');
      for (final bad in [
        '1150;1\n1150;2',
        ';1',
        '9999;1',
        '1150;=1',
        '1150;1,25',
        '1150;1000000000000',
        '1150;-9223372036854775808',
        '1150;1;2;3;4',
      ]) {
        await _enter(tester, 'csv', bad);
        await _tap(tester, 'Показать изменения');
        expect(find.textContaining('Строка '), findsOneWidget);
        expect(find.text('Применить изменения'), findsNothing);
      }
      await _enter(tester, 'csv', '\uFEFF1150\t1 234\t0\r\n1600\t\t(30)\t−4');
      await _tap(tester, 'Показать изменения');
      expect(find.textContaining('1234   /   0   /   81'), findsOneWidget);
      await _tap(tester, 'Применить изменения');
      await _tap(tester, 'Результаты');
      expect(find.textContaining('в копейках на акцию'), findsOneWidget);
      await _enter(tester, 'amount-2120-0', '-680');
      await _enter(tester, 'amount-2900-0', '120');
      await _tap(tester, 'Пояснения');
      await _enter(tester, 'policy', 'Учебная политика');
      await _tap(tester, 'Сохранить черновик');
      final (path, data) = api.posts.single;
      expect(path, '/annual/versions');
      expect(data['organization_id'], 7);
      expect(data['year'], 2025);
      expect(data['base_id'], isNull);
      expect(data['status'], 'draft');
      expect(data['fields'], {'name': api.name, 'policy': 'Учебная политика'});
      expect(data['refs'], {'1150': '2.1'});
      expect(data['amounts'], {
        '1150': [1234, 0, 81],
        '1600': [null, -30, -4],
        '2120': [-680, null],
        '2900': [120, null],
      });
      expect(find.text('Черновик · версия 1'), findsOneWidget);
      await _tap(tester, 'PDF');
      await _tap(tester, 'XLSX');
      expect(api.downloads, [
        '/annual/versions/100/export/pdf',
        '/annual/versions/100/export/xlsx',
      ]);
    },
  );

  testWidgets(
    'Упрощённая форма, код, приложение, восстановление последней версии',
    (tester) async {
      final api = _Api();
      await _mount(tester, api);
      await _tap(tester, 'Баланс');
      await _enter(tester, 'amount-1150-0', '890');
      await _tap(tester, 'Комплект');
      await _tap(tester, 'Упрощённая');
      await _tap(tester, 'Продолжить');
      expect(find.text('Капитал'), findsNothing);
      expect(find.text('ДДС'), findsNothing);
      await _tap(tester, 'Изменения капитала');
      expect(find.text('Капитал'), findsOneWidget);
      await _tap(tester, 'Баланс');
      expect(find.text('890'), findsNothing);
      await _tap(tester, 'Не указано');
      await _tap(tester, '1160');
      await _enter(tester, 'amount-1150-0', '420');
      await _tap(tester, 'Сохранить черновик');
      final data = api.posts.single.$2;
      expect(data['mode'], 'simple');
      expect(data['capital'], isTrue);
      expect(data['cashflow'], isFalse);
      expect(data['codes'], {'1150': '1160'});
      await tester.tap(find.byTooltip('Обновить данные'));
      await tester.pumpAndSettle();
      expect(api.queries.last['mode'], 'simple');
      await _tap(tester, 'Баланс');
      expect(find.text('420'), findsOneWidget);
      await _tap(tester, 'Проверить');
      expect(api.posts.last.$2['base_id'], 100);
    },
  );

  testWidgets(
    'Проверка и расчёт только пустых итогов требуют явного согласия',
    (tester) async {
      final api = _Api()
        ..issues = ['Проверьте 1600']
        ..suggested = {
          '1600': [12, 8, null],
        };
      await _mount(tester, api);
      await _tap(tester, 'Баланс');
      await _enter(tester, 'amount-1600-0', '13');
      await _tap(tester, 'Проверить');
      expect(find.textContaining('Проверьте 1600'), findsOneWidget);
      expect(api.posts.single.$1, '/annual/check');
      expect(find.text('Сохранить подготовленную версию'), findsNothing);
      await _tap(tester, 'Заполнить пустые итоги');
      expect(find.text('Сохранить подготовленную версию'), findsNothing);
      api.issues = [];
      await _tap(tester, 'Проверить');
      expect(api.posts.last.$2['amounts']['1600'], [13, 8, null]);
      await _tap(tester, 'Сохранить подготовленную версию');
      expect(api.posts.last.$2['status'], 'prepared');
      expect(find.text('Подготовлено · версия 1'), findsOneWidget);
    },
  );

  testWidgets('Невалидная сумма и конфликт версии не теряют данные', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api);
    await _tap(tester, 'Баланс');
    await _enter(tester, 'amount-1150-0', '1.50');
    await _tap(tester, 'Сохранить черновик');
    expect(api.posts, isEmpty);
    expect(find.textContaining('Строка 1150.'), findsOneWidget);
    await _enter(tester, 'amount-1150-0', '28');
    api.failure = 409;
    await _tap(tester, 'Сохранить черновик');
    expect(find.textContaining('Версия изменилась'), findsOneWidget);
    expect(find.text('28'), findsOneWidget);
    expect(find.text('Проверить'), findsNothing);
    await tester.tap(find.byTooltip('Обновить данные'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Отмена');
    expect(find.text('28'), findsOneWidget);
    api.failure = 403;
    await tester.tap(find.byTooltip('Обновить данные'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Сбросить правки');
    expect(find.text('28'), findsNothing);
    expect(find.textContaining('Недостаточно прав'), findsOneWidget);
  });

  testWidgets('Правка сбрасывает предыдущую отметку полноты', (tester) async {
    final api = _Api();
    await _mount(tester, api);
    await _tap(tester, 'Не указано');
    await _tap(tester, 'Да');
    await _tap(tester, 'Проверить');
    expect(api.posts.last.$2['fields']['complete'], 'Да');
    await _tap(tester, 'Комплект');
    await _enter(tester, 'name', 'Тестовая организация');
    await _tap(tester, 'Проверить');
    expect(api.posts.last.$2['fields'].containsKey('complete'), isFalse);
  });

  testWidgets('Смена УК отменяет сохранение файла прежней версии', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api);
    await _tap(tester, 'Сохранить черновик');
    await _tap(tester, 'Комплект');
    await _enter(tester, 'name', 'Другая редакция');
    await _tap(tester, 'Сохранить черновик');
    expect(find.text('Черновик · версия 2'), findsOneWidget);
    final pending = api.pending = Completer<Uint8List>();
    await tester.tap(find.text('PDF').last);
    await tester.pump();
    expect(api.downloads, ['/annual/versions/100/export/pdf']);
    await _mount(tester, _Api(name: 'Другой пример'));
    pending.complete(Uint8List.fromList([37, 80, 68, 70]));
    await tester.pumpAndSettle();
    expect(find.text('Другой пример'), findsOneWidget);
    expect(find.text('Другая редакция'), findsNothing);
    expect(find.textContaining('файл'), findsNothing);
  });

  testWidgets('Для сохранённой версии управление не открывает выгрузку', (
    tester,
  ) async {
    final api = _Api();
    await _mount(tester, api, export: false);
    await _tap(tester, 'Сохранить черновик');
    expect(find.text('Черновик · версия 1'), findsOneWidget);
    expect(find.text('PDF'), findsNothing);
    expect(find.text('XLSX'), findsNothing);
    expect(api.downloads, isEmpty);
  });

  testWidgets('Смена УК закрывает вставку и убирает значения', (tester) async {
    final api = _Api();
    await _mount(tester, api);
    await _tap(tester, 'Баланс');
    await _tap(tester, 'Вставить таблицу');
    await _enter(tester, 'csv', '1150;900');
    await _mount(tester, _Api(name: 'Другой пример'));
    expect(find.text('Другой пример'), findsOneWidget);
    expect(find.text('1150;900'), findsNothing);
    expect(find.text('Вставить таблицу'), findsNothing);
  });

  testWidgets('Короткий экран и крупный шрифт, выбор года', (tester) async {
    final api = _Api();
    await _mount(tester, api, width: 320, scale: 2);
    await tester.tap(find.byTooltip('Отчётный год'));
    await tester.pumpAndSettle();
    await _tap(tester, '2026');
    expect(api.queries.last['year'], 2026);
    await _tap(tester, 'Баланс');
    expect(find.textContaining('0710001'), findsOneWidget);
    await _tap(tester, 'Вставить таблицу');
    expect(find.textContaining('Ключ строки   /   2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Явный перенос только сравнений из последнего подготовленного комплекта',
    (tester) async {
      final api = await _previous();
      await _mount(tester, api);
      const copy = 'Перенести сравнения из 2025 года';
      await _tap(tester, copy);
      expect(find.textContaining('подготовленная версия 2'), findsOneWidget);
      await _tap(tester, 'Отмена');
      expect(api.loadedIds, isEmpty);
      await _tap(tester, 'Баланс');
      await _enter(tester, 'amount-1150-0', '200');
      await _enter(tester, 'amount-1600-1', '0');
      await _tap(tester, 'Комплект');
      await tester.drag(find.byType(ListView), const Offset(0, -350));
      await tester.pumpAndSettle();
      await _tap(tester, 'Не указано');
      await _tap(tester, 'Да');
      await _tap(tester, copy);
      await _tap(tester, 'Перенести');
      expect(api.loadedIds, [101]);
      expect(find.textContaining('Пропущено заполненных — 1'), findsOneWidget);
      expect(api.posts, isEmpty);
      await _tap(tester, 'Проверить');
      final data = api.posts.single.$2;
      expect(data['fields'], {'name': api.name});
      expect(data['codes'], isEmpty);
      expect(data['refs'], isEmpty);
      expect(data['amounts'], {
        '1150': [200, 120, 85],
        '1600': [null, 0, null],
        '2120': [null, -42],
        '4500': [null, 0],
      });
    },
  );

  testWidgets(
    'Первый год исключает перенос, второй ограничивает одним сравнением',
    (tester) async {
      final api = await _previous();
      await _mount(tester, api);
      const copy = 'Перенести сравнения из 2025 года';
      await _enter(tester, 'first_start', '2026-01-03');
      expect(find.text(copy), findsNothing);
      await _enter(tester, 'first_start', '');
      await _enter(tester, 'prior_start', '2025-01-03');
      await _tap(tester, copy);
      await _tap(tester, 'Перенести');
      await _tap(tester, 'Проверить');
      expect(api.posts.single.$2['amounts']['1150'], [null, 120, null]);
    },
  );

  testWidgets('Смена версии или организации исключает перенос', (tester) async {
    final api = await _previous();
    await _mount(tester, api);
    const copy = 'Перенести сравнения из 2025 года';
    api.versions[101]!['report']['organization_id'] = 8;
    await _tap(tester, copy);
    await _tap(tester, 'Перенести');
    expect(
      find.textContaining('Не удалось прочитать комплект'),
      findsOneWidget,
    );
    await _tap(tester, 'Проверить');
    expect(api.posts.single.$2['amounts'], isEmpty);
    await _tap(tester, 'Комплект');
    api.versions[101]!['report']['organization_id'] = 7;
    api.history.insert(0, {...api.history[1], 'id': 104, 'version': 4});
    await _tap(tester, copy);
    await _tap(tester, 'Перенести');
    expect(find.textContaining('Данные не перенесены'), findsOneWidget);
  });

  testWidgets('Неподдерживаемые символы PDF предлагают XLSX', (tester) async {
    final api = _Api();
    await _mount(tester, api);
    await _tap(tester, 'Сохранить черновик');
    api.failure = 422;
    await _tap(tester, 'PDF');
    expect(find.textContaining('Шрифт PDF'), findsOneWidget);
    expect(find.textContaining('выгрузите XLSX'), findsOneWidget);
  });

  testWidgets(
    'Событие синхронизации обновляет чистую форму и историю на месте без цикла',
    (tester) async {
      final api = _Api()..publish(411);
      final sync = _FakeSync(api);
      await _mount(tester, api);
      await _tap(tester, 'Баланс');
      expect(find.text('411'), findsOneWidget);
      api.publish(422);
      sync.changed();
      await _flush(tester);
      expect(find.text('422'), findsOneWidget);
      expect(find.text('411'), findsNothing);
      expect(api.loadedIds.last, 101);
      await _tap(tester, 'История');
      api.publish(433);
      sync.changed();
      await _flush(tester);
      expect(find.textContaining('версия 3'), findsOneWidget);
      expect(find.textContaining('версия 2'), findsOneWidget);
      final reads = (api.queries.length, api.loadedIds.length);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect((api.queries.length, api.loadedIds.length), reads);
      expect(api.posts, isEmpty);
      expect(sync.writes, isEmpty);
    },
  );

  testWidgets(
    'Локальный черновик хранит ввод до валидации и восстанавливается по выбору',
    (tester) async {
      final api = _Api();
      final sync = _FakeSync(api);
      await _mount(tester, api);
      await _enter(tester, 'name', 'Местная редакция');
      await _tap(tester, 'Баланс');
      await _enter(tester, 'ref-1150', '2, 4.1');
      await _enter(tester, 'amount-1150-0', '17,');
      await _flush(tester);
      expect(sync.amount, '17,');
      expect(sync.local['refs']['1150'], '2, 4.1');
      expect(sync.local['fields']['name'], 'Местная редакция');
      expect(sync.persisted.keys, [_draftKey]);
      await _unmount(tester);
      await _mount(tester, api);
      expect(find.textContaining('Восстановить черновик'), findsOneWidget);
      expect(find.textContaining('Удалить черновик'), findsOneWidget);
      expect(find.text('Местная редакция'), findsNothing);
      expect(sync.deletes, isEmpty);
      await _tapContaining(tester, 'Восстановить черновик');
      expect(find.text('Местная редакция'), findsOneWidget);
      await _tap(tester, 'Баланс');
      expect(find.text('17,'), findsOneWidget);
      expect(find.text('2, 4.1'), findsOneWidget);
      expect(api.posts, isEmpty);
    },
  );

  testWidgets(
    'Без сети доступны локальные правки без отправки, проверки и скачивания',
    (tester) async {
      final api = _Api()..publish(501);
      final sync = _FakeSync(api);
      await _mount(tester, api);
      sync.signal(offline: true);
      await _flush(tester);
      expect(find.textContaining('Без сети'), findsWidgets);
      await _tap(tester, 'Баланс');
      await _enter(tester, 'amount-1150-0', '512');
      await _tapContaining(tester, 'Сохранить на устройстве');
      await _flush(tester);
      expect(sync.amount, '512');
      await _attempt(tester, 'Сохранить черновик');
      await _attempt(tester, 'Проверить');
      await _tap(tester, 'История');
      expect(find.textContaining('версия 1'), findsOneWidget);
      await _attempt(tester, 'PDF');
      await _attempt(tester, 'XLSX');
      sync.signal(offline: false);
      await _flush(tester);
      expect(api.posts, isEmpty);
      expect(api.downloads, isEmpty);
      expect(sync.amount, '512');
    },
  );

  testWidgets(
    'Чужая версия при редактировании сигнализирует о конфликте и сохраняет ввод',
    (tester) async {
      final api = _Api()..publish(611);
      final sync = _FakeSync(api);
      await _mount(tester, api);
      await _tap(tester, 'Баланс');
      await _enter(tester, 'amount-1150-0', '622');
      api.publish(633);
      sync.changed();
      await _flush(tester);
      expect(find.textContaining('На сервере новая версия'), findsWidgets);
      expect(find.textContaining('Сверить версии'), findsOneWidget);
      expect(find.text('622'), findsOneWidget);
      expect(find.text('633'), findsNothing);
      expect(sync.amount, '622');
      expect(sync.persisted[_draftKey]!['base_id'], 100);
      expect(api.posts, isEmpty);
    },
  );

  testWidgets(
    'Ошибка записи не затирает прошлый снимок и сохраняет ввод до повторной попытки',
    (tester) async {
      final api = _Api();
      final sync = _FakeSync(api)..offline = true;
      await _mount(tester, api);
      await _tap(tester, 'Баланс');
      await _enter(tester, 'amount-1150-0', '711');
      await _flush(tester);
      final good = jsonEncode(sync.persisted[_draftKey]);
      expect(sync.amount, '711');
      sync.failWrites = true;
      await _enter(tester, 'amount-1150-0', '722');
      await _flush(tester);
      expect(
        find.textContaining('Не удалось сохранить черновик'),
        findsWidgets,
      );
      expect(find.text('722'), findsOneWidget);
      expect(jsonEncode(sync.persisted[_draftKey]), good);
      sync.failWrites = false;
      await _tapContaining(tester, 'Сохранить на устройстве');
      await _flush(tester);
      expect(sync.amount, '722');
      expect(sync.deletes, isEmpty);
      expect(api.posts, isEmpty);
    },
  );

  testWidgets('Отзыв прав и другая УК не открывают и не затирают черновик', (
    tester,
  ) async {
    final api = _Api();
    final sync = _FakeSync(api);
    await _mount(tester, api);
    await _enter(tester, 'name', 'Только первая УК');
    await _flush(tester);
    final good = jsonEncode(sync.persisted[_draftKey]);
    expect(sync.local['fields']['name'], 'Только первая УК');
    sync.signal(denied: true);
    await _flush(tester);
    expect(find.text('Только первая УК'), findsNothing);
    expect(find.textContaining('Восстановить черновик'), findsNothing);
    await _unmount(tester);
    final reader = _Api();
    final readOnly = _FakeSync(reader, storage: sync.persisted);
    await _mount(tester, reader, manage: false);
    expect(find.textContaining('Восстановить черновик'), findsNothing);
    expect(find.textContaining('Удалить черновик'), findsNothing);
    expect(find.text('Только первая УК'), findsNothing);
    expect(readOnly.writes, isEmpty);
    expect(readOnly.deletes, isEmpty);
    await _unmount(tester);
    final other = _Api(organizationId: 8, name: 'Вторая УК');
    final next = _FakeSync(other, storage: sync.persisted);
    await _mount(tester, other);
    expect(find.textContaining('Восстановить черновик'), findsNothing);
    expect(find.text('Только первая УК'), findsNothing);
    await _enter(tester, 'name', 'Черновик другой УК');
    await _flush(tester);
    expect(
      next.persisted['ui/annual/8/2025']!['local']['fields']['name'],
      'Черновик другой УК',
    );
    expect(jsonEncode(next.persisted[_draftKey]), good);
    expect(next.reads, isNot(contains(_draftKey)));
  });

  testWidgets(
    'После закрытия импорта видна версия из события, пришедшего поверх формы',
    (tester) async {
      final api = _Api()..publish(811);
      final sync = _FakeSync(api);
      await _mount(tester, api);
      await _tap(tester, 'Баланс');
      await _tap(tester, 'Вставить таблицу');
      await _enter(tester, 'csv', '1150;822');
      api.publish(833);
      sync.changed();
      await _flush(tester);
      expect(find.text('1150;822'), findsOneWidget);
      await tester.pageBack();
      await _flush(tester);
      expect(find.text('833'), findsOneWidget);
      expect(find.text('811'), findsNothing);
      expect(api.posts, isEmpty);
      expect(sync.writes, isEmpty);
    },
  );

  testWidgets(
    'Восстановление и явная сверка по ячейкам меняют базу только после решения',
    (tester) async {
      final api = _Api()..publish(411);
      final sync = _FakeSync(api);
      await _mount(tester, api);
      await _tap(tester, 'Баланс');
      await _enter(tester, 'amount-1150-0', '412');
      await _enter(tester, 'amount-1150-2', '41');
      await _unmount(tester);
      api.publish(413);
      api.versions[101]!['report']['amounts']['1150'][1] = 87;
      await _mount(tester, api);
      await _tap(tester, 'Восстановить черновик');
      await _tap(tester, 'Баланс');
      await _tap(tester, 'Сверить версии');
      expect(find.text('Осталось выбрать — 1'), findsOneWidget);
      await _tap(tester, 'Отмена');
      expect(sync.persisted[_draftKey]!['base_id'], 100);
      expect(find.text('412'), findsOneWidget);
      await _tap(tester, 'Сверить версии');
      await _tap(tester, 'Моя правка');
      await _tap(tester, 'Объединить');
      expect(sync.persisted[_draftKey]!['base_id'], 101);
      expect(sync.local['amounts']['1150'], ['412', '87', '41']);
      expect(api.posts, isEmpty);
      await _tap(tester, 'Сохранить черновик');
      expect(api.posts.single.$2['base_id'], 101);
      expect(api.posts.single.$2['amounts']['1150'], [412, 87, 41]);
      expect(sync.persisted, isEmpty);
      expect(sync.deletes, [_draftKey]);
    },
  );

  testWidgets(
    'Если GET последней версии отсутствует в кэше, незавершённый ввод доступен',
    (tester) async {
      final api = _Api()..publish(1);
      final sync = _FakeSync(api);
      await _mount(tester, api);
      await _enter(tester, 'name', 'Офлайн ввод');
      await _unmount(tester);
      api.missingSnapshot = true;
      sync.offline = true;
      await _mount(tester, api);
      await _tap(tester, 'Восстановить черновик');
      expect(find.text('Офлайн ввод'), findsOneWidget);
      await _enter(tester, 'name', 'Вторая правка');
      expect(sync.local['fields']['name'], 'Вторая правка');
      expect(sync.persisted[_draftKey]!['base_id'], 100);
      expect(api.posts, isEmpty);
    },
  );

  testWidgets(
    'События во время проверки объединяются и догоняют результат без потери ввода',
    (tester) async {
      final api = _Api()..publish(111);
      final sync = _FakeSync(api);
      await _mount(tester, api);
      await _tap(tester, 'Баланс');
      await _enter(tester, 'amount-1150-0', '222');
      api.posting = Completer<void>();
      await tester.tap(find.text('Проверить'));
      await tester.pump();
      api.publish(333);
      sync.changed();
      sync.changed();
      await tester.pump();
      expect(api.queries.length, 1);
      api.posting!.complete();
      await _flush(tester);
      expect(api.queries.length, 2);
      expect(find.textContaining('На сервере новая версия'), findsOneWidget);
      expect(sync.amount, '222');
      expect(sync.deletes, isEmpty);
    },
  );

  testWidgets(
    'Удаление локальной версии требует подтверждения и не меняет сервер',
    (tester) async {
      final api = _Api();
      final sync = _FakeSync(api);
      await _mount(tester, api);
      await _enter(tester, 'name', 'Локальный ввод');
      await _unmount(tester);
      await _mount(tester, api);
      await _tap(tester, 'Удалить черновик');
      await _tap(tester, 'Отмена');
      expect(sync.deletes, isEmpty);
      await _tap(tester, 'Удалить черновик');
      await tester.tap(find.text('Удалить черновик').last);
      await _flush(tester);
      expect(sync.deletes, [_draftKey]);
      expect(api.posts, isEmpty);
    },
  );
}
