import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/annual/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Json = Map<String, dynamic>;

class _Api extends FinanceApi {
  _Api({this.name = 'Учебная УК'}) : super(Dio());

  final String name;
  final queries = <_Json>[];
  final posts = <(String, _Json)>[];
  final downloads = <String>[];
  final history = <_Json>[];
  final versions = <int, _Json>{};
  final loadedIds = <int>[];
  int startYear = 2025;
  int? failure;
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
      'organization_id': 7,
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
    if (failure != null) throw _failure(failure!);
    if (path == '/annual/check') {
      return {'issues': issues, 'suggested': suggested};
    }
    expect(path, '/annual/versions');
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
}
