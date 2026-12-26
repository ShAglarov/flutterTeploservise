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
};

FakeAdapter _api() => fixture.fixture()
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
    final houses = [
      if (query['territory'] != _other)
        for (int i = 1; i <= 13; i++) _house(_city, i),
      if (query['territory'] != _city)
        for (int i = 14; i <= 17; i++) _house(_other, i),
    ];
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
      expect(find.text('К списку домов · $_city'), findsOneWidget);
      expect(find.text('На моей карте'), findsNothing);
      expect(find.text('По всей республике'), findsOneWidget);
      expect(find.text('Территория · $_city'), findsOneWidget);
      expect(find.text('$_city · домов по фильтру · 13'), findsOneWidget);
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
      expect(find.text('К списку домов · $_city'), findsOneWidget);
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
      expect(find.text('$_other · домов по фильтру · 4'), findsOneWidget);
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
    expect(find.text('К списку домов'), findsOneWidget);
    expect(find.text('Домов · 17'), findsOneWidget);
    await _next(t);
    expect(find.text('$_other, дом 14'), findsOneWidget);
    expect(find.text('$_city, дом 13'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
