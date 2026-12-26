import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

const _prefix = fixture.prefix;
const _city = 'Каспийск';
const _other = 'Махачкала';
final _company = {
  ...fixture.company,
  'counts': {'total': 17, 'mine': 4},
};

Map<String, dynamic> _house(String city, int number) => {
  ...fixture.house,
  'id': number,
  'address': '$city, дом $number',
  'territory': city,
  'location_ids': const {1, 3, 11, 15}.contains(number) ? [number + 100] : [],
};

FakeAdapter _api({bool withCompetition = false}) => fixture.fixture()
  ..on(
    'GET',
    '$_prefix/version',
    (_) => const FakeReply(200, {
      'revision': 8,
      'territories': [_other, _city],
    }),
  )
  ..on('GET', '$_prefix/organizations', (request) {
    final city = request.queryParameters['territory'];
    return FakeReply(
      200,
      fixture.page({
        ..._company,
        'counts': {
          'total': 17,
          'mine': 4,
          if (city != null) 'territory': city == _city ? 13 : 4,
        },
      }),
    );
  })
  ..on('GET', '$_prefix/organizations/7', (_) => FakeReply(200, _company))
  ..on('GET', '$_prefix/houses/13', (_) => FakeReply(200, _house(_city, 13)))
  ..on('GET', '$_prefix/houses', (request) {
    final query = request.queryParameters;
    if (query['company_id'] != 7) {
      return FakeReply(200, fixture.page(_house(_city, 13)));
    }
    final String search = query['q'] ?? '';
    final houses =
        [
              if (query['territory'] != _other)
                for (int i = 1; i <= 13; i++)
                  {
                    ..._house(_city, i),
                    if (withCompetition && i == 2) ...{
                      'basis': 'competition',
                      'number': 'К-2',
                      'in_registry': false,
                    },
                  },
              if (query['territory'] != _city)
                for (int i = 14; i <= 17; i++) _house(_other, i),
            ]
            .where(
              (h) =>
                  (h['address'] as String).contains(search) &&
                  (query['mine'] != true ||
                      (h['location_ids'] as List).isNotEmpty) &&
                  (query['basis'] == null || query['basis'] == h['basis']) &&
                  (query['license_number'] == null ||
                      query['license_number'] == h['number']),
            )
            .toList();
    return FakeReply(200, {
      'items': houses.skip(query['offset']).take(query['limit']).toList(),
      'total': houses.length,
      'revision': 8,
    });
  });

Map<String, dynamic> _request(FakeAdapter api) => api.requests
    .lastWhere(
      (r) =>
          r.uri.path == '$_prefix/houses' &&
          r.queryParameters['company_id'] == 7,
    )
    .queryParameters;

Future<void> _select(WidgetTester t, String city) async {
  final selector = find.byKey(const ValueKey('registry-city'));
  await t.ensureVisible(selector);
  await t.pumpAndSettle();
  await t.tap(selector);
  await t.pumpAndSettle();
  await fixture.tap(t, city);
}

Future<void> _next(WidgetTester t) async {
  final button = find.byTooltip('Вперёд на страницу').last;
  await t.ensureVisible(button);
  await t.pumpAndSettle();
  await t.tap(button);
  await t.pumpAndSettle();
}

Future<void> _openCompany(WidgetTester t) async {
  final company = find.byTooltip('Открыть карточку организации');
  await t.ensureVisible(company);
  await t.pumpAndSettle();
  await t.tap(company);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Поиск по домам УК и моя карта сохраняются между вкладками, сброс оставляет город',
    (t) async {
      final api = _api();
      await fixture.mount(t, api, width: 390);
      await fixture.tap(t, 'Организации');
      await _select(t, _city);
      await fixture.tap(t, 'Учебная УК');
      expect(find.text('$_city · 13 домов'), findsOneWidget);

      final before = api.requests.length;
      await t.enterText(fixture.companyHouseSearch, 'дом');
      await t.pump(const Duration(milliseconds: 220));
      await t.enterText(fixture.companyHouseSearch, 'дом 1');
      await t.pump(const Duration(milliseconds: 349));
      expect(api.requests, hasLength(before));
      await t.pump(const Duration(milliseconds: 1));
      await t.pumpAndSettle();
      final search = api.requests.skip(before).single;
      expect(search.uri.path, '$_prefix/houses');
      expect(search.queryParameters, containsPair('company_id', 7));
      expect(search.queryParameters, containsPair('territory', _city));
      expect(search.queryParameters, containsPair('territory_exact', true));
      expect(search.queryParameters, containsPair('q', 'дом 1'));
      expect(find.text('$_city · 5 домов'), findsOneWidget);
      expect(find.text('$_city, дом 13'), findsOneWidget);
      expect(find.text('$_city, дом 3'), findsNothing);
      expect(find.text('$_other, дом 14'), findsNothing);

      await fixture.openCompanyHouseFilters(t);
      await fixture.tap(t, 'Только дома на моей карте');
      expect(_request(api), containsPair('mine', true));
      expect(_request(api), containsPair('q', 'дом 1'));
      expect(find.text('$_city · 2 дома'), findsOneWidget);
      expect(find.text('$_city, дом 11'), findsOneWidget);
      expect(find.text('$_city, дом 13'), findsNothing);

      await fixture.tap(t, 'Реквизиты');
      expect(fixture.companyHouseSearch, findsNothing);
      await fixture.tap(t, 'Дома');
      expect(
        t.widget<TextField>(fixture.companyHouseSearch).controller?.text,
        'дом 1',
      );
      expect(find.text('$_city · 2 дома'), findsOneWidget);
      expect(_request(api), containsPair('mine', true));
      expect(_request(api), containsPair('q', 'дом 1'));

      await fixture.tap(t, 'Сбросить условия');
      expect(
        t.widget<TextField>(fixture.companyHouseSearch).controller?.text,
        isEmpty,
      );
      expect(find.text('Сбросить условия'), findsNothing);
      expect(_request(api), containsPair('territory', _city));
      expect(_request(api), containsPair('territory_exact', true));
      expect(_request(api).containsKey('q'), isFalse);
      expect(_request(api).containsKey('mine'), isFalse);
      expect(find.text('$_city · 13 домов'), findsOneWidget);
      expect(find.text('$_city, дом 2'), findsOneWidget);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Выбор конкурса снимает номер лицензии, без чтения карты нет её фильтра',
    (t) async {
      final api = _api(withCompetition: true);
      await fixture.mount(t, api, width: 390, readHouses: false);
      await fixture.tap(t, 'Организации');
      await _select(t, _city);
      await fixture.tap(t, 'Учебная УК');
      await fixture.tap(t, 'Лицензии');
      await fixture.tap(t, 'Показать дома этой лицензии');
      expect(_request(api), containsPair('license_number', 'Л-100'));
      expect(find.text('$_city · 12 домов'), findsOneWidget);
      expect(find.text('$_city, дом 2'), findsNothing);
      expect(find.text('$_city, дом 1'), findsOneWidget);
      await fixture.openCompanyHouseFilters(t);
      expect(find.text('Только дома на моей карте'), findsNothing);
      await fixture.tap(t, 'Все основания');
      await fixture.tap(t, 'По результатам конкурса');
      expect(_request(api), containsPair('territory', _city));
      expect(_request(api), containsPair('territory_exact', true));
      expect(_request(api), containsPair('basis', 'competition'));
      expect(_request(api).containsKey('license_number'), isFalse);
      expect(_request(api).containsKey('mine'), isFalse);
      expect(find.text('Все лицензии'), findsOneWidget);
      expect(find.text('$_city · 1 дом'), findsOneWidget);
      expect(find.text('$_city, дом 2'), findsOneWidget);
      expect(find.text('$_city, дом 1'), findsNothing);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Мобильная УК сохраняет город в страницах, лицензиях и переходе к дому',
    (t) async {
      final api = _api();
      await fixture.mount(t, api, width: 320, readHouses: false);
      await fixture.tap(t, 'Организации');
      await _select(t, _city);
      expect(find.text('$_city · 13'), findsOneWidget);
      expect(find.text('Домов по республике · 17'), findsOneWidget);
      await fixture.tap(t, 'Учебная УК');
      expect(_request(api), containsPair('territory', _city));
      expect(_request(api), containsPair('territory_exact', true));
      expect(find.text('Дома в управлении'), findsOneWidget);
      expect(find.text('На моей карте'), findsNothing);
      expect(find.text('По всей республике'), findsOneWidget);
      expect(find.text('17 домов'), findsOneWidget);
      expect(find.text('$_city · 13 домов'), findsOneWidget);
      await fixture.tap(t, 'Лицензии');
      await fixture.tap(t, 'Показать дома этой лицензии');
      expect(_request(api), containsPair('license_number', 'Л-100'));
      await _next(t);
      expect(_request(api), containsPair('offset', 12));
      expect(_request(api), containsPair('territory', _city));
      expect(_request(api), containsPair('territory_exact', true));
      expect(_request(api), containsPair('license_number', 'Л-100'));
      expect(find.text('$_other, дом 14'), findsNothing);
      await fixture.tap(t, '$_city, дом 13');
      await _openCompany(t);
      expect(find.text('$_city · 13 домов'), findsOneWidget);
      expect(_request(api), containsPair('territory', _city));
      expect(
        api.requests
            .where((r) => r.uri.path == '$_prefix/organizations/7')
            .every((r) => !r.queryParameters.containsKey('territory')),
        isTrue,
      );
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'На ПК смена города при открытой УК возвращает к первой странице',
    (t) async {
      final api = _api();
      await fixture.mount(t, api);
      await _select(t, _city);
      await fixture.tap(t, 'Организации');
      expect(_request(api), containsPair('territory', _city));
      await _next(t);
      expect(_request(api), containsPair('offset', 12));
      await _select(t, _other);
      expect(_request(api), containsPair('territory', _other));
      expect(_request(api), containsPair('territory_exact', true));
      expect(_request(api), containsPair('offset', 0));
      expect(find.text('$_other · 4 дома'), findsOneWidget);
      expect(find.text('$_other, дом 14'), findsOneWidget);
      expect(find.text('$_city, дом 13'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Без выбора города адрес дома не ограничивает список УК', (
    t,
  ) async {
    final api = _api();
    await fixture.mount(t, api, width: 390);
    await fixture.tap(t, '$_city, дом 13');
    await _openCompany(t);
    expect(_request(api).containsKey('territory'), isFalse);
    expect(_request(api).containsKey('territory_exact'), isFalse);
    expect(find.text('Дома в управлении'), findsOneWidget);
    expect(find.text('Все города · 17 домов'), findsOneWidget);
    await _next(t);
    expect(find.text('$_other, дом 14'), findsOneWidget);
    expect(find.text('$_city, дом 13'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
