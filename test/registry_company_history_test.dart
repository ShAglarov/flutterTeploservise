import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/management_registry_screen.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

const _prefix = fixture.prefix;
const _addresses = [
  'Махачкала, ул. Садовая, 12',
  'Махачкала, ул. Морская, 3',
  'Махачкала, проспект Учебный, д. 27, корпус 3, строение 2, литер «А»',
];
const _id = 1003522;

String _month(int offset) =>
    DateTime.utc(2022, 11 + offset, 20).toIso8601String().substring(0, 10);

// 31 closed periods at each of three addresses, followed by one active
// period at the first address. The event order must not decide its status.
Map<String, dynamic> _event(int house, int period) => {
  'revision': 8,
  'source': 'gji',
  'created_at': '2026-12-26T19:55:00Z',
  'kind': 'fact',
  'action': 'added',
  'description': 'Управление домом',
  'house_id': _id + house,
  'address': _addresses[house],
  'territory': 'Махачкала',
  'basis': 'license_registry',
  'number': '05-121',
  'document_date': '2016-06-29',
  'as_of': '2026-12-08',
  'start': _month(period),
  // The licence of the second house ended before its nominal expiry.
  'end': period == 31 || (house == 1 && period == 30)
      ? null
      : _month(period + 1),
  'effective_end': period == 31 ? null : _month(period + 1),
  'period_status': period == 31 ? 'current' : 'ended',
};

FakeAdapter _api() => fixture.fixture()
  ..on(
    'GET',
    '$_prefix/organizations/7',
    (_) => FakeReply(200, {
      ...fixture.company,
      'history_as_of': '2026-12-27',
      'history': [
        {
          'revision': 8,
          'source': 'gji',
          'created_at': '2026-12-26T19:55:00Z',
          'kind': 'company',
          'action': 'updated',
          'name': 'Учебная УК',
          'description': 'Реквизиты УО',
        },
        for (var period = 0; period < 31; period++)
          for (var house = 0; house < _addresses.length; house++)
            _event(house, period),
        _event(0, 31),
      ],
    }),
  )
  ..on(
    'GET',
    '$_prefix/houses/$_id',
    (_) => FakeReply(200, {
      ...fixture.house,
      'id': _id,
      'address': _addresses.first,
      'territory': 'Махачкала',
    }),
  );

Future<void> _open(WidgetTester t, FakeAdapter api, double width) async {
  await fixture.mount(t, api, width: width, readHouses: false);
  await fixture.tap(t, 'Организации');
  await fixture.tap(t, 'Учебная УК');
  await fixture.tap(t, 'История');
}

void main() {
  testWidgets(
    '94 периода показывают три адреса, переход по адресу открывает один дом',
    (t) async {
      final api = _api();
      await _open(t, api, 702);
      for (final address in _addresses) {
        expect(find.text(address), findsOneWidget);
      }
      expect(find.text('Управляет'), findsOneWidget);
      expect(find.text('Завершено'), findsNWidgets(2));
      expect(find.text('Управление домом'), findsNothing);
      expect(find.textContaining('Карточка дома №'), findsNothing);
      expect(find.textContaining('$_id'), findsNothing);
      final details = api.calls.where(
        (path) => path.startsWith('GET $_prefix/houses/'),
      );
      expect(details, isEmpty);
      await fixture.tap(t, _addresses.first);
      expect(details, ['GET $_prefix/houses/$_id']);
      expect(find.text('Дом в реестре'), findsOneWidget);
      expect(find.text(_addresses.first), findsOneWidget);
      expect(find.text('Изменить управление'), findsNothing);
      expect(find.text('Моя карта'), findsNothing);
      expect(find.text('Сверка с ГИС ЖКХ'), findsNothing);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Фильтры считают дома, обновления реестра открываются отдельно', (
    t,
  ) async {
    final api = _api();
    await _open(t, api, 390);
    expect(find.text('Все · 3'), findsOneWidget);
    final before = api.requests.length;
    await fixture.tap(t, 'Управляет · 1');
    expect(find.text(_addresses.first), findsOneWidget);
    expect(find.text(_addresses[1]), findsNothing);
    expect(find.text(_addresses.last), findsNothing);
    await fixture.tap(t, 'Завершено · 2');
    expect(find.text(_addresses.first), findsNothing);
    expect(find.text(_addresses[1]), findsOneWidget);
    expect(find.text(_addresses.last), findsOneWidget);
    expect(api.requests, hasLength(before));
    expect(find.text('Что изменилось в реестре'), findsNothing);
    await fixture.tap(t, 'Обновления реестра');
    expect(find.text('Что изменилось в реестре'), findsOneWidget);
    expect(api.requests.every((r) => r.method == 'GET'), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'На 320 px поиск по истории фильтрует адреса локально и очищается',
    (t) async {
      final api = _api();
      await _open(t, api, 320);
      final before = api.requests.length;
      final search = find.byKey(const ValueKey('company-history-search'));
      await t.ensureVisible(search);
      await t.pumpAndSettle();
      await t.enterText(search, 'мОрСкАя');
      await t.pumpAndSettle();
      expect(find.text(_addresses[1]), findsOneWidget);
      expect(find.text(_addresses.first), findsNothing);
      expect(find.text('Управляет'), findsNothing);
      expect(find.text('Завершено'), findsOneWidget);
      expect(find.textContaining('19.06.2025'), findsWidgets);
      await t.enterText(search, 'Нет такой улицы');
      await t.pumpAndSettle();
      for (final address in _addresses) {
        expect(find.text(address), findsNothing);
      }
      final clear = find.byTooltip('Очистить поиск по истории');
      await t.ensureVisible(clear);
      await t.pumpAndSettle();
      await t.tap(clear);
      await t.pumpAndSettle();
      for (final address in _addresses) {
        expect(find.text(address), findsOneWidget);
      }
      expect(api.requests, hasLength(before));
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Без права чтения доступ по прямой ссылке к истории УК закрыт', (
    t,
  ) async {
    final api = _api();
    final dio = fakeDio(api);
    addTearDown(dio.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          isOfflineProvider.overrideWithValue(false),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(isLoaded: true, isAdmin: true),
          ),
        ],
        child: const MaterialApp(home: ManagementRegistryScreen(companyId: 7)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Доступ ограничен'), findsOneWidget);
    expect(find.text('История'), findsNothing);
    expect(api.requests, isEmpty);
    expect(t.takeException(), isNull);
  });
}
