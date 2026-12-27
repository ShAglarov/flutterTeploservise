import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/gis_manual_dialog.dart';
import 'package:teploservice_flutter/management_registry/house_management.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'offline/fake_adapter.dart';
import 'registry_map_test.dart' show expandHouseManagement;

const _root = '/api/v1/management-registry';
const _route = '$_root/locations/29/gis-manual';
const _search = '$_root/organizations';
const _address = 'г. Махачкала, мкр. Оазис, ул. Красноярская, 29';
const _official = 'ООО «Стандарт Сервис»';
const _old = 'ООО «Прежняя управляющая организация»';
const _note = 'В другой записи есть УК. Кадастровые номера различаются.';
const RegistryData _row = {
  'token': 'v1',
  'location_id': 29,
  'address': _address,
  'gis_number': 'оРЕ03155',
  'basis': 'license_registry',
  'company_id': 33,
  'company_name': _official,
  'company_inn': '0500000999',
  'gis_source': 'export',
  'gis_imported_at': '2026-12-21',
  'gis_status': 'missing',
  'other_record_note': _note,
};
const RegistryData _manual = {
  'action': 'company',
  'company_id': 44,
  'company_name': _old,
  'company_inn': '0500000888',
  'company_ogrn': '1000000000888',
  'created_at': '2026-12-21T22:17:45Z',
};

class _Rights extends PermissionStateNotifier {
  _Rights(this.allow);
  final bool allow;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationRead: true,
      PermissionKey.managementCompanyRead: true,
      PermissionKey.savedLocationUpdate: allow,
    },
  );

  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

void main() {
  late FakeAdapter api;
  late RegistryData preview;
  late _Rights rights;
  late ProviderContainer scope;
  bool? result;

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  Future<void> open(
    WidgetTester t, {
    RegistryData data = _row,
    bool allow = true,
    bool offline = false,
    Size size = const Size(540, 780),
    double scale = 1,
  }) async {
    preview = data;
    result = null;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    rights = _Rights(allow);
    api = FakeAdapter()
      ..on('GET', _route, (_) => FakeReply(200, preview))
      ..on('POST', _route, (_) => const FakeReply(200, {'ok': true}))
      ..on(
        'GET',
        _search,
        (_) => const FakeReply(200, {
          'total': 3,
          'items': [
            {
              'id': 42,
              'name': 'ООО «Прежняя управляющая организация №1»',
              'inn': '0500000881',
            },
            {
              'id': 44,
              'name': _old,
              'inn': '0500000888',
              'ogrn': '1000000000888',
            },
            {
              'id': 45,
              'name': 'ООО «Прежняя управляющая организация №2»',
              'inn': '0500000882',
            },
          ],
        }),
      );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(fakeDio(api)),
          permissionStateProvider.overrideWith(() => rights),
          isOfflineProvider.overrideWithValue(offline),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await showGisManualDialog(context, 29);
                  },
                  child: const Text('Открыть'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    scope = ProviderScope.containerOf(
      t.element(find.text('Открыть')),
      listen: false,
    );
    await tap(t, find.text('Открыть'));
  }

  testWidgets(
    'Красноярская, 29 · сведения ГИС отдельно от назначения, запись только после подтверждения',
    (t) async {
      await open(t);
      for (final text in [
        _address,
        'ГИС № оРЕ03155',
        'По документам · Реестр лицензий',
        'Выгрузка ГИС ЖКХ · 21.12.2026',
        'УК не указана',
        _note,
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      await tap(t, find.text('Указана УК из документов'));
      expect(find.text('Сведения об УК совпадут.'), findsOneWidget);
      expect(find.textContaining('даже после новой выгрузки'), findsOneWidget);
      expect(find.textContaining('только вашей организации'), findsOneWidget);
      expect(api.calls, ['GET $_route']);
      await tap(t, find.byTooltip('Назад'));
      await tap(t, find.text('Указана УК из документов'));
      await tap(t, find.text('Сохранить'));
      expect(result, isTrue);
      expect(api.calls, ['GET $_route', 'POST $_route']);
      expect(api.requests.last.data, {
        'token': 'v1',
        'action': 'company',
        'company_id': 33,
      });
    },
  );

  testWidgets(
    '320 px · после смены УК можно найти прежнюю без изменения назначения',
    (t) async {
      await open(
        t,
        size: const Size(320, 568),
        scale: 1.15,
        data: {..._row, 'basis': 'competition'},
      );
      await tap(t, find.text('Выбрать другую УК'));
      await t.enterText(find.byType(TextField), 'Пре');
      await t.pump(const Duration(milliseconds: 100));
      await t.enterText(find.byType(TextField), 'Прежняя');
      await t.pump(const Duration(milliseconds: 360));
      await t.pumpAndSettle();
      expect(api.calls, ['GET $_route', 'GET $_search']);
      expect(api.requests.last.queryParameters['q'], 'Прежняя');
      expect(find.textContaining('ИНН 0500000888'), findsOneWidget);
      await tap(t, find.text(_old));
      expect(find.text(_old), findsOneWidget);
      expect(find.text(_official), findsOneWidget);
      expect(find.textContaining('В ГИС указана другая УК'), findsOneWidget);
      expect(find.textContaining('По результатам конкурса'), findsOneWidget);
      await tap(t, find.text('Сохранить'));
      expect(result, isTrue);
      expect(api.requests.last.data, {
        'token': 'v1',
        'action': 'company',
        'company_id': 44,
      });
    },
  );

  testWidgets('Пустое поле в ГИС можно подтвердить вручную для пары записей', (
    t,
  ) async {
    await open(
      t,
      data: {
        ..._row,
        'manual': _manual,
        'basis': 'temporary_order',
        'peer_gis_number': 'АБВ05120',
        'peer_gis_company_name': 'ООО «Город»',
      },
    );
    expect(find.textContaining('Временное управление'), findsOneWidget);
    expect(find.text('Вторая запись ГИС № АБВ05120'), findsOneWidget);
    expect(find.text('ООО «Город»'), findsOneWidget);
    expect(find.text(_old), findsOneWidget);
    expect(find.textContaining('22.12.2026 · 01:17 мск'), findsOneWidget);
    await tap(t, find.text('В ГИС не указана УК'));
    expect(find.textContaining('обеих записей'), findsOneWidget);
    await tap(t, find.text('Сохранить'));
    expect(api.requests.last.data, {'token': 'v1', 'action': 'missing'});
    expect(result, isTrue);
  });

  testWidgets('Снятие уточнения возвращает выгрузку, включая отсутствие дома', (
    t,
  ) async {
    await open(
      t,
      size: const Size(320, 480),
      data: {
        ..._row,
        'manual': {'action': 'missing'},
        'gis_status': 'absent',
      },
    );
    await tap(t, find.text('Вернуть данные выгрузки'));
    expect(find.text('В выгрузке дом не найден'), findsOneWidget);
    expect(api.calls, ['GET $_route']);
    await tap(t, find.text('Снять уточнение'));
    expect(api.requests.last.data, {'token': 'v1', 'action': 'reset'});
    expect(result, isTrue);
  });

  testWidgets('Архив и отсутствие действующего назначения', (t) async {
    await open(t, data: {..._row, 'company_name': null, 'company_id': null});
    expect(find.text('Указана УК из документов'), findsNothing);
    api.on(
      'GET',
      _search,
      (_) => const FakeReply(200, {
        'total': 2,
        'items': [
          {'id': 9, 'name': 'Архивная УК', 'archived': true},
          {'id': 10, 'name': 'Дубль', 'archived': true, 'merged_into': 9},
        ],
      }),
    );
    await tap(t, find.text('Выбрать УК'));
    await tap(t, find.text('Искать в архиве'));
    await t.enterText(find.byType(TextField), 'Архив');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(api.requests.last.queryParameters['status'], 'archived');
    expect(
      t.widget<ListTile>(find.widgetWithText(ListTile, 'Дубль')).enabled,
      isFalse,
    );
    await tap(t, find.text('Архивная УК'));
    expect(find.textContaining('требует отдельной проверки'), findsOneWidget);
    await tap(t, find.byTooltip('Закрыть'));
    expect(result, isFalse);
    expect(api.calls, ['GET $_route', 'GET $_search']);
  });

  testWidgets('409 требует перечитать данные и повторить выбор', (t) async {
    await open(t);
    await tap(t, find.text('Указана УК из документов'));
    api.on('POST', _route, (_) => const FakeReply(409));
    await tap(t, find.text('Сохранить'));
    expect(find.textContaining('Данные изменились'), findsOneWidget);
    expect(find.text('Сохранить'), findsNothing);
    preview = {..._row, 'token': 'v2', 'company_name': _old, 'company_id': 44};
    await tap(t, find.text('Обновить данные'));
    expect(find.text(_official), findsNothing);
    api.on('POST', _route, (_) => const FakeReply(200, {}));
    await tap(t, find.text('Указана УК из документов'));
    await tap(t, find.text('Сохранить'));
    expect(api.requests.last.data, {
      'token': 'v2',
      'action': 'company',
      'company_id': 44,
    });
  });

  testWidgets('Поиск с клавиатурой, повтор после ошибки и следующая страница', (
    t,
  ) async {
    await open(t, size: const Size(320, 480));
    await tap(t, find.text('Выбрать другую УК'));
    t.view.viewInsets = const FakeViewPadding(bottom: 260);
    api.on('GET', _search, (_) => const FakeReply(502));
    await t.enterText(find.byType(TextField), '0500000');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    api.on(
      'GET',
      _search,
      (req) => FakeReply(200, {
        'total': 2,
        'items': [
          if (req.queryParameters['offset'] == 0)
            {'id': 33, 'name': _official, 'inn': '0500000999'}
          else
            {'id': 44, 'name': _old, 'inn': '0500000888'},
        ],
      }),
    );
    await tap(t, find.text('Повторить поиск'));
    await tap(t, find.text('Показать ещё'));
    expect(api.requests.last.queryParameters['offset'], 1);
    expect(find.text(_old), findsOneWidget);
    expect(find.text(_official), findsOneWidget);
    expect(api.calls.where((v) => v.startsWith('POST')), isEmpty);
  });

  testWidgets('Сведения чужого дома не отображаются и не отправляются', (
    t,
  ) async {
    await open(t, data: {..._row, 'location_id': 30});
    expect(find.text(_address), findsNothing);
    expect(find.text('Обновить данные'), findsOneWidget);
    expect(api.calls, ['GET $_route']);
  });

  for (final mode in ['offline', 'read']) {
    testWidgets('$mode · нет доступа к записи и её просмотру', (t) async {
      await open(t, allow: mode != 'read', offline: mode == 'offline');
      expect(result, isFalse);
      expect(api.calls, isEmpty);
    });
  }

  for (final mode in ['tenant', 'revoke']) {
    testWidgets('$mode · старое окно не отправляет изменения', (t) async {
      await open(t);
      await tap(t, find.text('В ГИС не указана УК'));
      if (mode == 'tenant') {
        scope.read(currentOrganizationProvider.notifier).set(99);
      } else {
        rights.revoke();
      }
      await t.pumpAndSettle();
      expect(find.text('Сохранить'), findsNothing);
      expect(find.text(_address), findsNothing);
      expect(api.calls, ['GET $_route']);
    });
  }

  testWidgets(
    'Карточка и поиск учитывают источник и смену УК. Просмотр не даёт прав на изменение',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 680);
      addTearDown(t.view.reset);
      final location = SavedLocationResponse(
        id: 29,
        name: _address,
        latitude: 42,
        longitude: 47,
        createdAt: '2026-01-01T10:00:00Z',
        gisHouseKind: 'MKD',
      );
      for (final status in [
        'missing',
        'match',
        'mismatch',
        'viewer',
        'offline',
      ]) {
        final missing = status == 'missing';
        final different = status == 'mismatch';
        final canEdit = status != 'viewer' && status != 'offline';
        final map = RegistryMapSnapshot({
          'date': '2026-12-27',
          'revision': 2,
          'items': [
            {
              'location_id': 29,
              'id': 5,
              'company_id': 7,
              'company_name': _official,
              'basis': 'competition',
              'gis': {
                'location_id': 29,
                'status': missing || different ? status : 'match',
                'gis_source': 'manual',
                'manual_action': missing ? 'missing' : 'company',
                'gis_date': '2026-12-27',
                'company_name': _official,
                'gis_company_name': missing
                    ? ''
                    : different
                    ? _old
                    : _official,
              },
            },
          ],
        }, cached: status == 'offline');
        expect(map.discrepancy(29), missing || different);
        await t.pumpWidget(
          ProviderScope(
            key: ValueKey(status),
            overrides: [
              registryMapProvider.overrideWithValue(map),
              registryAccessProvider.overrideWith(
                (ref) async => RegistryAccess.fromJson({}),
              ),
              isOfflineProvider.overrideWithValue(status == 'offline'),
              permissionStateProvider.overrideWith(
                () => _Rights(status != 'viewer'),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(child: HouseManagement(location)),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await expandHouseManagement(t);
        expect(
          find.text('Уточнено вручную в вашей организации'),
          findsOneWidget,
        );
        expect(find.text('Проверено 27.12.2026'), findsOneWidget);
        expect(
          find.text('Изменить уточнение'),
          canEdit ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('В ГИС не указана УК'),
          missing ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('В ГИС указана другая УК'),
          different ? findsOneWidget : findsNothing,
        );
        expect(
          find.textContaining(_old),
          different ? findsOneWidget : findsNothing,
        );
        expect(find.text('Дата выгрузки не указана'), findsNothing);
        expect(t.takeException(), isNull);
      }
    },
  );

  const candidate = {
    ..._row,
    'other_record_kind': 'candidate',
    'other_company_id': 44,
    'other_gis_number': 'Mpp03319',
    'other_gis_name': _old,
    'other_gis_ogrn': '1000000000888',
  };
  const peerChoice = 'Указана та же УК, что в записи № Mpp03319';
  testWidgets(
    'Похожая запись · выбор УК требует сохранения только на исходной карточке',
    (t) async {
      await open(t, data: candidate, size: const Size(320, 568), scale: 1.3);
      await tap(t, find.text(peerChoice));
      expect(api.calls, ['GET $_route']);
      expect(find.textContaining('и в записи № оРЕ03155'), findsOneWidget);
      expect(find.textContaining('В ГИС указана другая УК'), findsOneWidget);
      await tap(t, find.text('Сохранить'));
      expect(api.calls, ['GET $_route', 'POST $_route']);
      expect(api.requests.last.data, {
        'token': 'v1',
        'action': 'company',
        'company_id': 44,
      });
    },
  );
  for (final (label, change) in <(String, RegistryData)>[
    ('другой район', {'other_record_kind': 'conflict'}),
    ('компания уже предложена', {'other_company_id': 33}),
    ('нет однозначной компании', {'other_company_id': null}),
  ]) {
    testWidgets('Нет быстрого выбора УК · $label', (t) async {
      await open(t, data: {...candidate, ...change});
      expect(find.text(peerChoice), findsNothing);
      expect(find.text(_note), findsOneWidget);
      await tap(t, find.byTooltip('Закрыть'));
      expect(api.calls, ['GET $_route']);
    });
  }
}
