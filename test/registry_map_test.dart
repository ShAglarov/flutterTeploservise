import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/management_registry/house_management.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/widgets/house_detail/house_info_card.dart';

import 'offline/fake_adapter.dart';

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.managementCompanyRead: true,
      PermissionKey.savedLocationRead: true,
    },
  );
  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

class _Identity extends OfflineIdentityNotifier {
  @override
  OfflineIdentity build() => (user: 1, org: 4, suffix: 'u1', folder: 'org4');
  void switchTenant() =>
      state = (user: 2, org: 5, suffix: 'u2', folder: 'org5');
}

class _Store implements OfflineCacheStore {
  final saved = <String, RegistryData>{};
  @override
  Future<RegistryData?> getRecord(String collection, String id) async =>
      saved[id];

  @override
  Future<void> putRecords(
    String collection,
    List<OfflineRecord> records,
  ) async {
    for (final record in records) {
      saved[record.id] = record.json;
    }
  }

  @override
  Future<void> deleteRecord(String collection, String id) async {
    saved.remove(id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final house = SavedLocationResponse.fromJson({
  'id': 42,
  'name': 'Мира, 19',
  'latitude': 42.98,
  'longitude': 47.5,
  'created_at': '2026-03-01T10:00:00Z',
  'gis_house_kind': 'MKD',
  'additional_data': {'notes': 'Только в моей организации'},
  'management_company_name': 'Старая УК',
});

Future<void> expandHouseManagement(WidgetTester tester) async {
  final expanded = find.byTooltip('Скрыть подробности управления');
  if (expanded.evaluate().isNotEmpty) return;
  final toggle = find.byKey(const Key('house-management-toggle'));
  await tester.ensureVisible(toggle);
  await tester.pumpAndSettle();
  await tester.tap(toggle);
  await tester.pumpAndSettle();
  expect(expanded, findsOneWidget);
}

RegistryData _response(String status, {String company = 'УК Пример'}) => {
  'cursor': status,
  'date': '2026-12-26',
  'revision': 2,
  'unchanged': false,
  'items': [
    {
      'id': 201,
      'location_id': 42,
      'company_name': company,
      'basis': 'license_registry',
      'territory': 'Дербент',
      'note': '$company. Дом находится в реестре лицензий Республики Дагестан.',
      'gis': {
        'status': status,
        'reason': 'Проверка графы УО',
        'gis_date': '2026-12-08',
        if (status == 'mismatch') 'gis_company_name': 'УК Другая',
      },
    },
  ],
};

void main() {
  testWidgets(
    'Сверка в карточке МКД меняется без правки заметки на узком экране',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final status in ['missing', 'mismatch', 'match', 'unchecked']) {
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey(status),
            overrides: [
              registryMapProvider.overrideWithValue(
                RegistryMapSnapshot(_response(status)),
              ),
              registryAccessProvider.overrideWith(
                (ref) async => RegistryAccess.fromJson({}),
              ),
              isOfflineProvider.overrideWithValue(false),
              permissionStateProvider.overrideWith(_Permissions.new),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(1.35)),
                  child: SingleChildScrollView(
                    child: HouseInfoCard(
                      location: house,
                      management: HouseManagement(house),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Только в моей организации'), findsOneWidget);
        expect(find.text('УК Пример'), findsOneWidget);
        expect(find.text('Старая УК'), findsNothing);
        await expandHouseManagement(tester);
        expect(
          find.textContaining('Дом находится в реестре лицензий'),
          findsOneWidget,
        );
        expect(find.text('Изменить управление'), findsNothing);
        expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
        expect(
          find.text('В ГИС не указана УК'),
          status == 'missing' ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('В ГИС указана другая УК'),
          status == 'mismatch' ? findsOneWidget : findsNothing,
        );
        expect(
          find.textContaining('УК Другая'),
          status == 'mismatch' ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Сверка не выполнена'),
          status == 'unchecked' ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('УО совпадает с ГИС ЖКХ'),
          status == 'match' ? findsOneWidget : findsNothing,
        );
      }
    },
  );

  testWidgets(
    'Событие ГИС меняет результат при прежней ревизии, отзыв доступа и смена сессии изолируют кэш',
    (tester) async {
      final cache = _Store();
      final fake = FakeAdapter();
      final bus = RealtimeEventBus();
      var status = 'missing';
      const root = '/api/v1/management-registry';
      fake.on(
        'GET',
        '$root/version',
        (_) => const FakeReply(200, {'revision': 2}),
      );
      fake.on(
        'GET',
        '$root/changes',
        (request) => FakeReply(200, _response(status)),
      );
      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(fakeDio(fake)),
          realtimeEventBusProvider.overrideWithValue(bus),
          isOfflineProvider.overrideWithValue(false),
          offlineCacheStoreProvider.overrideWithValue(cache),
          offlineIdentityProvider.overrideWith(_Identity.new),
          permissionStateProvider.overrideWith(_Permissions.new),
        ],
      );

      container.read(currentOrganizationProvider.notifier).set(4);
      final sub = container.listen(registryMapProvider, (_, _) {});

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(sub.read()?.discrepancy(42), true, reason: fake.calls.toString());
      expect(cache.saved['org4']?['cursor'], 'missing');
      final prior = fake.requests.length;
      status = 'match';
      bus.publish(
        RealtimeDomainEvent(
          entityType: 'saved_location',
          action: RealtimeAction.update,
          rawAction: 'update',
          receivedAt: DateTime.now(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(sub.read()?.discrepancy(42), false);
      expect(
        fake.requests
            .skip(prior)
            .singleWhere((r) => r.path.endsWith('/changes'))
            .queryParameters['since'],
        'missing',
        reason: fake.calls.toString(),
      );
      expect(cache.saved['org4']?['cursor'], 'match');
      (container.read(offlineIdentityProvider.notifier) as _Identity)
          .switchTenant();
      expect(sub.read(), isNull);
      container.read(currentOrganizationProvider.notifier).set(5);
      expect(sub.read(), isNull);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(cache.saved.keys, containsAll(['org4', 'org5']));
      (container.read(permissionStateProvider.notifier) as _Permissions)
          .revoke();
      expect(sub.read(), isNull);
      sub.close();
      container.dispose();
      bus.dispose();
      await tester.pump();
    },
  );

  for (final scenario in [
    'новый снимок',
    'кэш',
    'повторный 503',
    'событие',
    'отзыв',
    'смена организации',
    '403',
  ]) {
    testWidgets('Восстановление карты после временной ошибки · $scenario', (
      tester,
    ) async {
      final cache = _Store();
      final cold = scenario == 'новый снимок';
      if (!cold) cache.saved['org4'] = _response('missing');
      final fake = FakeAdapter();
      final bus = RealtimeEventBus();
      const root = '/api/v1/management-registry';
      fake.on(
        'GET',
        '$root/version',
        (_) => const FakeReply(200, {'revision': 2}),
      );
      final cursors = <String?>[];
      fake.on('GET', '$root/changes', (request) {
        cursors.add(request.queryParameters['since'] as String?);
        if (scenario == '403') return const FakeReply(403);
        if (cursors.length == 1 || scenario == 'повторный 503') {
          return const FakeReply(503);
        }
        return FakeReply(200, _response('match'));
      });
      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(fakeDio(fake)),
          realtimeEventBusProvider.overrideWithValue(bus),
          isOfflineProvider.overrideWithValue(false),
          offlineCacheStoreProvider.overrideWithValue(cache),
          offlineIdentityProvider.overrideWith(_Identity.new),
          permissionStateProvider.overrideWith(_Permissions.new),
        ],
      );
      container.read(currentOrganizationProvider.notifier).set(4);
      final sub = container.listen(registryMapProvider, (_, _) {});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final since = cold ? null : 'missing';
      expect(cursors, [since]);
      if (scenario == '403' || cold) {
        expect(sub.read(), isNull);
        expect(cache.saved, isEmpty);
      } else {
        expect(sub.read()?.cached, isTrue);
        expect(cache.saved['org4']?['cursor'], 'missing');
      }

      if (scenario == 'отзыв') {
        (container.read(permissionStateProvider.notifier) as _Permissions)
            .revoke();
        await tester.pump();
      } else if (scenario == 'смена организации') {
        (container.read(offlineIdentityProvider.notifier) as _Identity)
            .switchTenant();
        await tester.pump();
      } else if (scenario == 'событие') {
        bus.publish(
          RealtimeDomainEvent.fromActionMap({
            'entity_type': 'system',
            'action_type': 'reload',
          }),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(cursors, [since, since]);
      }
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 30));
      if (const {'отзыв', 'смена организации', '403'}.contains(scenario)) {
        expect(cursors, [since]);
        expect(sub.read(), isNull);
      } else {
        expect(cursors, [since, since]);
        final stillUnavailable = scenario == 'повторный 503';
        expect(sub.read()?.cached, stillUnavailable);
        expect(
          cache.saved['org4']?['cursor'],
          stillUnavailable ? 'missing' : 'match',
        );
      }
      sub.close();
      container.dispose();
      bus.dispose();
      await tester.pump();
    });
  }

  testWidgets(
    'Офлайн виден последний снимок без кнопок записи и сетевых обращений',
    (tester) async {
      final cache = _Store()..saved['org4'] = _response('mismatch');
      final fake = FakeAdapter();
      final c = ProviderContainer(
        overrides: [
          offlineCacheStoreProvider.overrideWithValue(cache),
          dioProvider.overrideWithValue(fakeDio(fake)),
          offlineIdentityProvider.overrideWith(_Identity.new),
          isOfflineProvider.overrideWithValue(true),
          permissionStateProvider.overrideWith(_Permissions.new),
        ],
      );
      addTearDown(c.dispose);
      c.read(currentOrganizationProvider.notifier).set(4);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: HouseManagement(house)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expandHouseManagement(tester);
      expect(find.text('В ГИС указана другая УК'), findsOneWidget);
      expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
      expect(
        find.textContaining('Сохранённые данные на 26.12.2026'),
        findsOneWidget,
      );
      expect(find.text('Изменить управление'), findsNothing);
      expect(fake.calls, isEmpty);
    },
  );
}
