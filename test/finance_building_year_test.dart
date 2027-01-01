import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/building_year/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/year_reports.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Map = Map<String, dynamic>;

class _Api extends FinanceApi {
  _Api({this.version = 0, this.choices = false, this.archived = false})
    : super(Dio());

  final int version;
  final bool choices;
  final bool archived;
  final calls = <String>[];
  _Map? saved;
  _Map? exportQuery;

  _Map _data(int year, int house, int selected, [_Map? form]) => {
    'house_id': house,
    'archived': archived,
    'year': year,
    'version': selected,
    'form':
        form ??
        {
          'address': 'Учебная, д. $house',
          'manager': 'УК Пример',
          'owners': <String, dynamic>{},
          'tenants': <String, dynamic>{},
          'maintenance': <dynamic>[],
          'repairs': <dynamic>[],
          'management': '245.00',
        },
    'versions': [
      for (int i = version > selected ? version : selected; i > 0; i--)
        {'version': i, 'actor_id': 7, 'created_at': '2026-03-20T00:00:00Z'},
    ],
    'checks': {
      'warnings': <String>[],
      'missing': ['Площадь помещений'],
      'maintenance': <String, dynamic>{},
      'payments': <String, dynamic>{},
      'costs': <dynamic>[],
    },
    'work_records': [
      {'month': 7, 'work_code': 'Ремонт крыши', 'fact_total_cost': '7000.00'},
    ],
  };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    calls.add(path);
    if (path == '/building-year/houses') {
      return {
        'year': archived ? 2028 : 2026,
        'houses': [
          {
            'id': 42,
            'name': 'Учебная, д. 42',
            'verified_kind': true,
            'archived': archived,
            if (archived) 'years': [2025],
          },
          if (choices)
            {'id': 64, 'name': 'Учебная, д. 64', 'verified_kind': false},
        ],
      };
    }
    final parts = path.split('/');
    return _data(
      int.parse(parts.last),
      int.parse(parts[2]),
      query?['version'] ?? version,
    );
  }

  @override
  Future<dynamic> put(String path, [Object? data]) async {
    calls.add('PUT $path');
    saved = jsonDecode(jsonEncode(data));
    return _data(2025, 42, 1, saved!['form']);
  }

  @override
  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) async {
    calls.add(path);
    exportQuery = query;
    // Не открывать системный диалог сохранения файла из теста.
    throw const FormatException();
  }
}

class _LargeDirectory extends _Api {
  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path != '/building-year/houses') return super.get(path, query: query);
    calls.add(path);
    return {
      'year': 2027,
      'houses': [
        for (var i = 1; i <= 10638; i++)
          {'id': i, 'name': 'Учебная аллея, д. $i', 'verified_kind': true},
        {
          'id': 10639,
          'name': 'Сосновый проезд, д. 4',
          'archived': true,
          'years': [2025],
        },
      ],
    };
  }
}

Future<void> _open(
  WidgetTester tester,
  _Api api, {
  List<String> rights = const [
    'finance.read',
    'finance.manage',
    'finance.export',
  ],
  double width = 670,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            permissions: {for (final k in rights) k: true},
            isLoaded: true,
          ),
        ),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const BuildingYearScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Первая загрузка 10638 адресов не строит все пункты и поиск выбирает последний',
    (t) async {
      final api = _LargeDirectory();
      await _open(t, api, width: 320, scale: 1.6, rights: ['finance.read']);
      expect(t.takeException(), isNull);
      for (final menu in t.widgetList<DropdownButton<int>>(
        find.byType(DropdownButton<int>),
      )) {
        expect(menu.items!.length, lessThan(50));
      }
      await _tap(t, 'Выберите адрес');
      final search = find.byKey(const ValueKey('year-find-house'));
      expect(search, findsOneWidget);
      await t.enterText(search, 'несуществующая 42');
      await t.pumpAndSettle();
      expect(find.text('Дома не найдены'), findsOneWidget);
      expect(api.calls, ['/building-year/houses']);
      await t.enterText(search, '  10638  АЛЛЕЯ ');
      await t.pumpAndSettle();
      await _tap(t, 'Учебная аллея, д. 10638');
      expect(api.calls, ['/building-year/houses', '/building-year/10638/2026']);
      expect(find.text('Сохранить версию'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Поиск дома не выбирает произвольный ID и сохраняет архивные годы',
    (t) async {
      final api = _LargeDirectory();
      await _open(t, api);
      await _tap(t, 'Выберите адрес');
      await t.enterText(
        find.byKey(const ValueKey('year-find-house')),
        'проезд',
      );
      await t.pumpAndSettle();
      await _tap(t, 'Архив · Сосновый проезд, д. 4');
      expect(api.calls.last, '/building-year/10639/2025');
      expect(find.textContaining('Дом в архиве'), findsOneWidget);
      expect(find.text('Сохранить версию'), findsNothing);
      await _tap(t, 'Архив · Сосновый проезд, д. 4');
      await t.tap(find.byTooltip('Закрыть поиск дома'));
      await t.pumpAndSettle();
      expect(api.calls.length, 2);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Каталог годовых форм можно прокрутить до МКД на iOS', (t) async {
    t.view.physicalSize = const Size(320, 620);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: ThemeData(platform: TargetPlatform.iOS),
          home: const YearReports(canManage: true, canExport: true),
          routes: {
            '/finance/building-year': (_) =>
                const Scaffold(body: Text('Открыт отчёт МКД')),
          },
        ),
      ),
    );
    final target = find.byKey(const ValueKey('year-building-year'));
    await t.scrollUntilVisible(
      target,
      230,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
    expect(find.text('Открыт отчёт МКД'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Смена адреса после поиска не затирает несохранённую сумму', (
    t,
  ) async {
    final api = _LargeDirectory();
    await _open(t, api);
    await _tap(t, 'Выберите адрес');
    await _tap(t, 'Учебная аллея, д. 1');
    await _tap(t, '3. Управление домом');
    await t.enterText(find.byType(TextFormField).first, '719,28');
    await t.pumpAndSettle();
    await _tap(t, 'Учебная аллея, д. 1');
    final search = find.byKey(const ValueKey('year-find-house'));
    await t.enterText(search, '10638');
    await t.pumpAndSettle();
    await _tap(t, 'Учебная аллея, д. 10638');
    await _tap(t, 'Продолжить ввод');
    expect(api.calls, ['/building-year/houses', '/building-year/1/2026']);
    expect(find.text('719,28'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Без чтения нет запросов даже у составителя', (tester) async {
    final api = _Api();
    await _open(tester, api, rights: ['finance.manage', 'finance.export']);
    expect(api.calls, isEmpty);
    expect(find.text('Нет доступа к финансовым отчётам.'), findsOneWidget);
  });

  testWidgets('Выбор дома и года только из доступных вариантов', (
    tester,
  ) async {
    final api = _Api(choices: true);
    await _open(tester, api, rights: ['finance.read']);
    expect(api.calls, ['/building-year/houses']);
    await tester.tap(find.byType(DropdownButton<int>).first);
    await tester.pumpAndSettle();
    await _tap(tester, 'Учебная, д. 64');
    expect(api.calls.last, '/building-year/64/2025');
    expect(find.textContaining('нет типа дома'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<int>).at(1));
    await tester.pumpAndSettle();
    await _tap(tester, '2026');
    expect(api.calls.last, '/building-year/64/2026');
    expect(find.text('Скачать PDF'), findsNothing);
    expect(find.text('Сохранить версию'), findsNothing);
  });

  testWidgets(
    'Ручные суммы и фиксации сохраняются в новой версии до выгрузки',
    (tester) async {
      final api = _Api();
      await _open(tester, api);
      expect(find.textContaining('пустых полей 1'), findsOneWidget);
      await _tap(tester, 'Фиксации работ дома · 1');
      await _tap(tester, 'В ремонт');
      await _tap(tester, 'Фиксации работ дома · 1');
      await _tap(tester, '3. Управление домом');
      await tester.enterText(find.byType(TextFormField).first, '3100,25');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Скачать PDF'),
            )
            .onPressed,
        isNull,
      );
      await _tap(tester, 'Сохранить версию');
      expect(api.calls.last, 'PUT /building-year/42/2025');
      expect(api.saved!['version'], 0);
      expect(api.saved!['form']['management'], '3100,25');
      expect(api.saved!['form']['repairs'].single['cost'], '7000.00');
      await _tap(tester, 'Скачать PDF');
      expect(api.calls.last, '/building-year/42/2025/export.pdf');
      expect(api.exportQuery, {'version': 1});
    },
  );

  testWidgets('Архивная версия доступна только для просмотра и экспорта', (
    tester,
  ) async {
    final api = _Api(version: 2);
    await _open(tester, api);
    await tester.tap(find.byType(DropdownButton<int>).last);
    await tester.pumpAndSettle();
    await _tap(tester, '№ 1 · 2026-03-20 · сотрудник № 7');
    expect(find.textContaining('архивная версия'), findsOneWidget);
    expect(find.text('Сохранить версию'), findsNothing);
    await _tap(tester, 'Скачать PDF');
    expect(api.exportQuery, {'version': 1});
  });

  testWidgets(
    'У выбывшего дома доступны только годы с версиями, включая последнюю без правки',
    (tester) async {
      final api = _Api(version: 2, archived: true);
      await _open(tester, api);
      expect(api.calls.last, '/building-year/42/2025');
      expect(find.textContaining('Дом в архиве'), findsOneWidget);
      expect(find.text('Сохранить версию'), findsNothing);
      expect(find.textContaining('Фиксации работ дома'), findsNothing);
      await _tap(tester, 'Скачать PDF');
      expect(api.exportQuery, {'version': 2});
    },
  );

  testWidgets('Узкий экран и увеличенный шрифт', (tester) async {
    await _open(tester, _Api(), width: 320, scale: 1.45);
    await tester.scrollUntilVisible(
      find.text('Дом и управляющая организация'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await _tap(tester, 'Дом и управляющая организация');
    expect(tester.takeException(), isNull);
  });
}
