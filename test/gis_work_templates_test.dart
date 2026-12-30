import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/gis_service.dart';
import 'package:teploservice_flutter/utils/gis_work_values.dart';
import 'package:teploservice_flutter/utils/house_work_catalog.dart';
import 'package:teploservice_flutter/widgets/house_work_plans_screen.dart';
import 'package:teploservice_flutter/widgets/house_work_reports_screen.dart';
import 'package:teploservice_flutter/widgets/house_works_screen.dart';

const _catalog = [
  {'c': '1.', 't': 'Содержание', 'u': 'section', 'p': true},
  {'c': '1.2.', 't': 'Сети', 'u': 'group', 'p': true},
  {'c': '1.2.3.', 't': 'Проверка заземления', 'u': 'target', 'p': false},
  {'c': '1.2.4.', 't': 'Замена проводки', 'u': 'other', 'p': false},
  {'c': '3.', 't': 'Уборка двора', 'u': 'yard', 'p': false},
];

Dio _fake(
  List<RequestOptions> requests, {
  Map<String, dynamic>? item,
  bool withCatalog = false,
  Map<String, dynamic>? template,
}) {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (r, h) {
        requests.add(r);
        final data = <String, dynamic>{
          'template_months': [9, 10, 11, 12],
          'template_plan': ?template,
          'items': [
            if (withCatalog && r.path.endsWith('/house-works/catalog'))
              ..._catalog,
            if (item != null && !r.path.endsWith('catalog'))
              {
                'work_uuid': 'test',
                'code': '1.1.',
                'title': 'Проверка',
                ...item,
              },
          ],
        };
        h.resolve(Response(requestOptions: r, statusCode: 200, data: data));
      },
    ),
  );
  return dio;
}

Future<void> _open(WidgetTester tester, Widget screen, Dio dio) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [dioProvider.overrideWithValue(dio)],
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('Каталог сохраняет вложенность, UUID и исходный порядок после поиска', () {
    final catalog = HouseWorkCatalog.fromResponse({
      'items': _catalog.reversed.toList(),
    });
    final root = catalog.roots.last;
    expect(root.children.single.children.map((n) => n.uuid), [
      'other',
      'target',
    ]);
    for (final query in ['1.2.3', '  ЗАЗЕМЛ  ']) {
      final section = catalog.search(query).single;
      final group = section.children.single;
      final work = group.children.single;
      expect([section.uuid, group.uuid, work.uuid], [
        'section',
        'group',
        'target',
      ]);
      expect(work, same(root.children.single.children.last));
      expect(work.code, '1.2.3.');
      expect(catalog.search(' '), same(catalog.roots));
      expect(root.children.single.children, hasLength(2));
    }
    expect(catalog.search('нет такой работы'), isEmpty);
    expect(catalog.search('Сети').single.children.single.children, hasLength(2));
    expect(
      HouseWorkCatalog.fromResponse({'items': _catalog}, allowedUuids: {}).roots,
      isEmpty,
    );
  });

  for (final (label, screen) in [
    ('Перечень', const HouseWorksScreen(locationId: 7, houseName: 'Дом')),
    ('План', const HouseWorkPlansScreen(locationId: 7, houseName: 'Дом')),
    ('Отчёт', const HouseWorkReportsScreen(locationId: 7, houseName: 'Дом')),
  ]) {
    testWidgets('$label — поиск по коду и названию сохраняет выбор и UUID', (
      tester,
    ) async {
      final requests = <RequestOptions>[];
      await _open(tester, screen, _fake(requests, withCatalog: true));
      await tester.tap(find.byTooltip('Добавить работу'));
      await tester.pumpAndSettle();
      final sheet = find.byType(DraggableScrollableSheet).last;
      Finder inside(Finder target) =>
          find.descendant(of: sheet, matching: target);
      Finder text(String value) => inside(find.text(value));
      final search = inside(find.byType(TextField));
      final target = text('Проверка заземления');
      for (final query in ['1.2.3', 'ЗАЗЕМЛ']) {
        await tester.enterText(search, query);
        await tester.pumpAndSettle();
        final path = [text('Содержание'), text('Сети'), target];
        for (final row in path) {
          expect(row, findsOneWidget);
        }
        final positions = path.map((row) => tester.getTopLeft(row).dx).toList();
        expect(positions[0], lessThan(positions[1]));
        expect(positions[1], lessThan(positions[2]));
        expect(text('1.2.3.'), findsOneWidget);
        expect(text('Замена проводки'), findsNothing);
        expect(text('Уборка двора'), findsNothing);
      }
      await tester.tap(target);
      await tester.pumpAndSettle();
      await tester.tap(inside(find.byTooltip('Очистить')));
      await tester.pumpAndSettle();
      expect(text('Выбрано: 1'), findsOneWidget);
      expect(text('Уборка двора'), findsOneWidget);
      for (final title in ['Содержание', 'Сети']) {
        await tester.tap(text(title));
        await tester.pumpAndSettle();
      }
      expect(text('Замена проводки'), findsOneWidget);
      expect(
        find.descendant(
          of: find.ancestor(of: target, matching: find.byType(InkWell)).first,
          matching: find.byIcon(Icons.check_circle_rounded),
        ),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Проверка заземления'), findsOneWidget);
      if (screen is HouseWorkReportsScreen) {
        await tester.enterText(find.byType(TextField).at(2), '1');
        await tester.enterText(find.byType(TextField).at(3), '150');
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      final body = requests.singleWhere((r) => r.method == 'PUT').data;
      expect(body['items'].single['work_uuid'], 'target');
    });
  }

  testWidgets('В отчёте работа из плана сохраняет путь через разделы', (
    tester,
  ) async {
    await _open(
      tester,
      const HouseWorkReportsScreen(locationId: 7, houseName: 'Дом'),
      _fake([], withCatalog: true, template: {'target': {}}),
    );
    await tester.tap(find.byTooltip('Добавить работу'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1.2.3');
    await tester.pumpAndSettle();
    expect(find.text('Проверка заземления'), findsOneWidget);
    expect(find.text('Содержание'), findsOneWidget);
    expect(find.text('Сети'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Содержание');
    await tester.pumpAndSettle();
    expect(find.text('Проверка заземления'), findsOneWidget);
    expect(find.text('Замена проводки'), findsNothing);
  });

  test(
    'Ввод сохраняет дробную часть, повторный разделитель не удаляет цифры',
    () {
      for (final (number, raw) in [
        (GisWorkNumber.price, '12,5001'),
        (GisWorkNumber.volume, '0,125'),
        (GisWorkNumber.total, '15,01'),
      ]) {
        final editor = number.formatter;
        final valid = editor.formatEditUpdate(
          TextEditingValue.empty,
          TextEditingValue(text: raw),
        );
        expect(valid.text, raw.replaceAll(',', '.'));
        expect(
          editor.formatEditUpdate(valid, TextEditingValue(text: '$raw,1')),
          valid,
        );
        expect(
          editor.formatEditUpdate(valid, TextEditingValue(text: '${raw}1')),
          valid,
        );
        expect(number.valid('0'), isFalse);
      }
      expect(GisWorkNumber.factQuantity.valid('100'), isFalse);
      expect(GisWorkNumber.quantity.valid('9999'), isTrue);
    },
  );

  test('Период передаётся вместе с GUID и домом', () async {
    final requests = <RequestOptions>[];
    await GisService(
      _fake(requests),
    ).bindReportTemplate('period', 7, period: DateTime(2026, 11));
    expect(requests.single.data, {
      'reporting_period_guid': 'period',
      'location_id': 7,
      'year': 2026,
      'month': 11,
    });
  });

  testWidgets('В перечне 12,50 уходит на сервер как 12.5', (tester) async {
    final requests = <RequestOptions>[];
    await _open(
      tester,
      const HouseWorksScreen(locationId: 7, houseName: 'Дом'),
      _fake(requests, item: {'volume': 1, 'quantity': 1}),
    );
    await tester.tap(find.text('Проверка'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '12,50');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    final body = requests.singleWhere((r) => r.method == 'PUT').data;
    expect(body['items'][0]['price'], 12.5);
  });

  testWidgets('Количества недостаточно для сохранения факта', (tester) async {
    final requests = <RequestOptions>[];
    await _open(
      tester,
      const HouseWorkReportsScreen(locationId: 7, houseName: 'Дом'),
      _fake(requests, item: {}),
    );
    await tester.enterText(find.byType(TextField).at(2), '1');
    await tester.pumpAndSettle();
    expect(find.text('0 заполнены'), findsOneWidget);
    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    expect(requests.where((r) => r.method == 'PUT'), isEmpty);
    await tester.enterText(find.byType(TextField).at(3), '991,29');
    await tester.pumpAndSettle();
    expect(find.text('1 заполнены'), findsOneWidget);
  });

  testWidgets('Автозаполнение ограничено месяцами привязанного плана', (
    tester,
  ) async {
    final requests = <RequestOptions>[];
    await _open(
      tester,
      const HouseWorkPlansScreen(locationId: 7, houseName: 'Дом'),
      _fake(requests),
    );
    await tester.tap(find.byTooltip('Автозаполнение'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(requests.singleWhere((r) => r.method == 'POST').data['months'], [
      9,
      10,
      11,
      12,
    ]);
  });
}
