import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

const prefix = fixture.prefix;
const exportTooltip = 'Выгрузить дома в Excel';
const difference = {
  'kind': 'fact',
  'action': 'updated',
  'label': 'Контрольный адрес',
  'before': {'company_name': 'Первая УК', 'end': '2027-01-01'},
  'after': {'company_name': 'Вторая УК', 'start': '2027-01-01'},
};
Map<String, dynamic> issue(
  int id, {
  bool assigned = false,
  bool mine = false,
  bool overlap = false,
  String category = 'Адрес',
}) => {
  'id': id,
  'source': 'gji',
  'territory': 'Дербент',
  'category': category,
  'assigned': assigned,
  'mine': mine,
  'details': {'overlap': overlap},
  'message': 'Замечание $id',
  'address': 'Учебный адрес $id',
  'row': id + 10,
};

class _Books extends FakeAdapter {
  String type = RegistryService.xlsxType;
  List<int> bytes = [80, 75, 3, 4, 0, 0];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromBytes(
      bytes,
      200,
      headers: {
        Headers.contentTypeHeader: [type],
      },
    );
  }
}

FakeAdapter _history() => fixture.fixture(roles: fixture.operator)
  // Keep the subscriptions button from retrying a synthetic 404 while
  // the test inspects the exact sequence of requests to /diff.
  ..on(
    'GET',
    '$prefix/subscriptions',
    (_) => const FakeReply(200, {'due_today': 0}),
  )
  ..on('GET', '$prefix/deadlines', (_) => const FakeReply(200, {'total': 0}))
  ..on(
    'GET',
    '$prefix/releases',
    (_) => FakeReply(200, {
      'items': [
        for (var i = 3; i > 0; i--)
          {
            'revision': i,
            'source': 'gji',
            'created_at': '2026-03-1$i',
            'stats': {'fact': i},
          },
      ],
      'total': 3,
    }),
  )
  ..on(
    'GET',
    '$prefix/diff',
    (r) => FakeReply(200, {
      'before': r.queryParameters['before'],
      'after': r.queryParameters['after'],
      'items': [difference],
      'total': 51,
    }),
  );

void main() {
  test(
    'Книга принимается только от XLSX-эндпоинта с типом и сигнатурой файла',
    () async {
      final api = _Books();
      final dio = fakeDio(api);
      addTearDown(dio.close);
      final service = RegistryService(dio);
      final bytes = await service.exportHouses({
        'limit': 40,
        'offset': 40,
        'sort': 'end',
        'as_of': '2026-12-08',
      });
      final request = api.requests.single;
      expect(request.uri.path, '$prefix/houses/export');
      expect(request.queryParameters, {'sort': 'end', 'as_of': '2026-12-08'});
      expect(request.extra[offlineNoStoreExtraKey], true);
      expect(bytes, api.bytes);
      api.type = 'text/plain';
      await expectLater(service.exportHouses({}), throwsFormatException);
      api.type = RegistryService.xlsxType;
      api.bytes = [65, 66, 67, 68];
      await expectLater(service.exportHouses({}), throwsFormatException);
    },
  );

  for (final flag in [true, false]) {
    testWidgets('Отдельное разрешение экспорта не открывает XLSX · $flag', (
      t,
    ) async {
      await fixture.mount(
        t,
        fixture.fixture(),
        exportData: flag,
        exportRegistry: !flag,
      );
      expect(find.byTooltip(exportTooltip), findsNothing);
    });
  }

  testWidgets('Выгрузка XLSX получает поиск, дату и отбор по всем страницам', (
    t,
  ) async {
    final api = fixture.fixture()
      ..on(
        'GET',
        '$prefix/version',
        (_) => const FakeReply(200, {
          'revision': 8,
          'territory_options': [
            {'name': 'Каспийск', 'kind': 'city', 'count': 3},
          ],
        }),
      )
      ..on(
        'GET',
        '$prefix/houses/export',
        (_) => const FakeReply(200, {'invalid': 'не Excel'}),
      );
    await fixture.mount(t, api, exportData: true, exportRegistry: true);
    await t.enterText(find.byType(TextField), 'Дербент');
    await t.pump(const Duration(milliseconds: 450));
    await t.pumpAndSettle();
    await fixture.tap(t, 'Все города');
    await fixture.tap(t, 'Каспийск');
    await t.tap(find.byTooltip('Фильтры'));
    await t.pumpAndSettle();
    await fixture.tap(t, 'Все состояния');
    await fixture.tap(t, 'Запланировано управление');
    await fixture.tap(t, 'По адресу');
    await fixture.tap(t, 'По окончанию срока');
    await fixture.tap(t, 'На моей карте');
    await fixture.tap(t, 'Применить');
    await t.tap(find.byTooltip('Показать на дату'));
    await t.pumpAndSettle();
    final today = DateTime.now().toUtc().add(const Duration(hours: 3));
    final day = today.day == 15 ? 16 : 15;
    await fixture.tap(t, '$day');
    await fixture.tap(t, 'OK');
    final asOf = DateTime.utc(
      today.year,
      today.month,
      day,
    ).toIso8601String().substring(0, 10);
    final filters = {
      'sort': 'end',
      'territory': 'Каспийск',
      'territory_exact': true,
      'status': 'future',
      'mine': true,
      'q': 'Дербент',
      'as_of': asOf,
    };
    final list = api.requests.lastWhere((r) => r.uri.path == '$prefix/houses');
    expect(list.queryParameters, {...filters, 'limit': 40, 'offset': 0});
    await t.tap(find.byTooltip(exportTooltip));
    await t.pumpAndSettle();
    expect(api.requests.where((r) => r.uri.path.endsWith('/export')), isEmpty);
    await fixture.tap(t, 'Выгрузить');
    expect(
      api.requests
          .lastWhere((r) => r.uri.path.endsWith('/export'))
          .queryParameters,
      filters,
    );
    expect(find.text('Сервер не вернул книгу Excel.'), findsOneWidget);
  });

  testWidgets('Форма и источник организации отделены от фильтров домов', (
    t,
  ) async {
    final api = fixture.fixture()
      ..on(
        'GET',
        '$prefix/organizations/7',
        (_) => FakeReply(200, {
          ...fixture.company,
          'legal_form': 'ТСЖ',
          'dates': {'docx': '2026-03-19'},
          'summaries': [
            {
              'total': 5,
              'matched_total': 3,
              'difference': -2,
              'as_of': '2026-03-19',
              'territory': 'Дербент',
            },
          ],
        }),
      );
    await fixture.mount(t, api);
    await fixture.tap(t, 'Организации');
    await t.tap(find.byTooltip('Фильтры'));
    await t.pumpAndSettle();
    await fixture.tap(t, 'Все состояния');
    await fixture.tap(t, 'Только в Word');
    await t.enterText(find.byType(TextFormField).last, 'ТСЖ');
    await fixture.tap(t, 'Применить');
    final list = api.requests.lastWhere(
      (r) => r.uri.path == '$prefix/organizations',
    );
    expect(list.queryParameters['status'], 'word_only');
    expect(list.queryParameters['legal_form'], 'ТСЖ');
    expect(find.text('Правовая форма'), findsNothing);
    await fixture.tap(t, 'Реквизиты');
    expect(find.text('Правовая форма'), findsOneWidget);
    expect(find.text('19.03.2026'), findsOneWidget);
    expect(find.text('-2'), findsNothing);
    await fixture.tap(t, 'Сводка реестра организаций');
    expect(find.text('-2'), findsOneWidget);
    await t.tap(find.text('Дома').first);
    await t.pumpAndSettle();
    final query = api.requests
        .lastWhere(
          (r) =>
              r.uri.path == '$prefix/houses' &&
              !r.queryParameters.containsKey('company_id'),
        )
        .queryParameters;
    expect(query.containsKey('legal_form'), isFalse);
    expect(query.containsKey('status'), isFalse);
  });

  testWidgets(
    'История выбирает две версии и показывает поиск, страницы, значения и даты',
    (t) async {
      final api = _history();
      await fixture.mount(t, api);
      await fixture.tap(t, 'История версий');
      await t.tap(find.byKey(const ValueKey('before-1')));
      await t.pumpAndSettle();
      await fixture.tap(t, 'Сравнить версии 1 и 3');
      expect(api.requests.last.queryParameters, {
        'before': 1,
        'after': 3,
        'limit': 50,
        'offset': 0,
      });
      await fixture.tap(t, 'Контрольный адрес');
      expect(find.text('31.12.2026'), findsOneWidget);
      expect(find.text('Первая УК'), findsOneWidget);
      expect(find.text('Вторая УК'), findsOneWidget);
      await t.tap(find.byTooltip('Вперёд на страницу').last);
      await t.pumpAndSettle();
      expect(api.requests.last.queryParameters['offset'], 50);
      await t.enterText(find.byType(TextField).last, 'УК');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(api.requests.last.queryParameters['offset'], 0);
      expect(api.requests.last.queryParameters['q'], 'УК');
    },
  );

  testWidgets('Опубликованную загрузку можно сравнить с предыдущей версией', (
    t,
  ) async {
    final api = _history()
      ..on(
        'GET',
        '$prefix/imports/2/preview',
        (_) => FakeReply(200, {
          ...fixture.batch,
          'status': 'published',
          'revision': 1,
        }),
      );
    await fixture.mount(t, api);
    await fixture.tap(t, 'Загрузки');
    await fixture.tap(t, 'Сравнить с предыдущей');
    expect(api.requests.last.queryParameters, {
      'before': 0,
      'after': 1,
      'limit': 50,
      'offset': 0,
    });
  });

  testWidgets('Куратор принимает и освобождает вопрос без назначения УК', (
    t,
  ) async {
    var mine = false;
    final api = fixture.fixture(roles: ['publish', 'curate'])
      ..on(
        'GET',
        '$prefix/issues',
        (_) =>
            FakeReply(200, fixture.page(issue(12, mine: mine, assigned: mine))),
      )
      ..on('POST', '$prefix/issues/12/claim', (r) {
        mine = r.data['claim'];
        return const FakeReply(200, {'revision': 9});
      });
    await fixture.mount(t, api);
    await fixture.tap(t, 'На проверке');
    await fixture.tap(t, 'Взять в работу');
    expect(api.requests.singleWhere((r) => r.method == 'POST').data, {
      'claim': true,
      'revision': 8,
      'grant_version': 3,
    });
    await fixture.tap(t, 'Освободить');
    expect(
      api.requests.lastWhere((r) => r.method == 'POST').data['claim'],
      false,
    );
    expect(
      api.requests.where((r) => r.uri.path.contains('decisions')),
      isEmpty,
    );
  });

  testWidgets(
    'Коллективное закрытие требует однородной группы и подтверждения всех строк',
    (t) async {
      final api = fixture.fixture(roles: fixture.operator)
        ..on(
          'GET',
          '$prefix/issues',
          (_) => FakeReply(200, {
            'revision': 8,
            'total': 5,
            'items': [
              issue(1),
              issue(2),
              issue(3, category: 'Компания'),
              issue(4, overlap: true),
              issue(5, assigned: true),
            ],
          }),
        )
        ..on(
          'POST',
          '$prefix/issues/resolve-group',
          (_) => const FakeReply(200, {'revision': 9}),
        );
      await fixture.mount(t, api);
      await fixture.tap(t, 'На проверке');
      expect(find.byType(Checkbox), findsNothing);
      await t.tap(find.byTooltip('Выбрать несколько'));
      await t.pumpAndSettle();
      expect(find.byType(Checkbox), findsNWidgets(3));
      await t.tap(find.byTooltip('Выбрать замечание № 1'));
      await t.pumpAndSettle();
      expect(t.widget<Checkbox>(find.byType(Checkbox).last).onChanged, isNull);
      await t.tap(find.byTooltip('Выбрать замечание № 2'));
      await t.pumpAndSettle();
      await fixture.tap(t, 'Закрыть выбранные');
      await t.enterText(
        find.byType(TextFormField).last,
        'Проверено по выписке',
      );
      await fixture.tap(t, 'Проверить');
      expect(find.textContaining('строка 11'), findsWidgets);
      expect(find.textContaining('строка 12'), findsWidgets);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      await fixture.tap(t, 'Подтвердить');
      final write = api.requests.singleWhere((r) => r.method == 'POST');
      expect(write.uri.path, '$prefix/issues/resolve-group');
      expect(write.data, {
        'revision': 8,
        'grant_version': 3,
        'ids': [1, 2],
        'reason': 'Проверено по выписке',
      });
    },
  );

  testWidgets(
    'Без публикации недоступны назначение куратора и закрытие группы',
    (t) async {
      final api = fixture.fixture(roles: ['curate'])
        ..on(
          'GET',
          '$prefix/issues',
          (_) => FakeReply(200, fixture.page(issue(1))),
        );
      await fixture.mount(t, api);
      await fixture.tap(t, 'На проверке');
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Взять в работу'), findsNothing);
      expect(find.text('Закрыть с пояснением'), findsNothing);
    },
  );
}
