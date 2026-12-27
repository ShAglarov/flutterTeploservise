import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/house_management.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

import 'offline/fake_adapter.dart';
import 'registry_map_test.dart' show expandHouseManagement;

const _address =
    '367030, Республика Дагестан, город Махачкала, улица Ирчи Казака, дом 128в';
const _association = 'ТСН "ЗВЕЗДА ВОСТОКА"';
const _placed = 'Дом размещён в ГИС ЖКХ';
const _absent = 'Дом не размещён в ГИС ЖКХ';
const RegistryData _export = {
  'location_id': 128,
  'address': _address,
  'gis_number': 'ОуВ06801',
  'gis_source': 'export',
  'gis_imported_on': '2026-12-21',
  'gis_placement': 'placed',
  'gis_placement_source': 'export',
  'gis_placement_date': '2026-12-21',
  'can_set_gis_placement': true,
};
const RegistryData _tsn = {
  ..._export,
  'gis_only_association': true,
  'gis_company_name': _association,
  'gis_ogrn': '1260500002036',
  'link_status': 'unmatched',
  'status': 'unchecked',
  'reason': 'Нет подтверждённой привязки дома к реестру',
};
const RegistryData _manualAbsent = {
  'location_id': 128,
  'address': _address,
  'gis_number': 'ОуВ06801',
  'gis_source': 'none',
  'gis_company_name': '',
  'gis_placement': 'absent',
  'gis_placement_source': 'manual',
  'gis_placement_date': '2026-12-27',
  'gis_placement_original': _tsn,
  'can_set_gis_placement': true,
  'link_status': 'unmatched',
  'status': 'absent',
};

class _Rights extends PermissionStateNotifier {
  _Rights(this.write);
  final bool write;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.managementCompanyRead: true,
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: write,
    },
  );
}

Future<RegistryMapSnapshot> _card(
  WidgetTester tester,
  RegistryData gis, {
  bool write = true,
  bool offline = false,
  FakeAdapter? api,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 568);
  addTearDown(tester.view.reset);
  final location = SavedLocationResponse(
    id: 128,
    name: _address,
    gisHouseKind: 'MKD',
    latitude: 42,
    longitude: 47,
    createdAt: '2026-12-21T00:00:00Z',
  );
  final snapshot = RegistryMapSnapshot({
    'date': '2026-12-27',
    'revision': 3,
    'items': [
      {
        'location_id': 128,
        'gis': gis,
        if (gis['company_id'] != null) ...{
          'id': 42,
          'company_id': gis['company_id'],
          'company_name': gis['company_name'],
          'basis': 'competition',
        },
      },
    ],
  }, cached: offline);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (api != null) dioProvider.overrideWithValue(fakeDio(api)),
        registryMapProvider.overrideWithValue(snapshot),
        registryAccessProvider.overrideWith(
          (ref) async => RegistryAccess.fromJson({}),
        ),
        isOfflineProvider.overrideWithValue(offline),
        permissionStateProvider.overrideWith(() => _Rights(write)),
      ],
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.25)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: HouseManagement(location),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(find.byType(HouseManagement), findsOneWidget);
  expect(find.text('Размещен в ГИС ЖКХ'), findsNothing);
  expect(find.text('Дом указан в выгрузке ГИС ЖКХ'), findsNothing);
  expect(find.text('Размещение дома не проверено'), findsNothing);
  return snapshot;
}

void _noLicensePrompt() {
  for (final fragment in [
    'привязк',
    'сопоставлен',
    'Связать с домом',
    'Реестр лицензий',
    'Назначить УО',
    'Сверка не выполнена',
    'Уточнить УК в ГИС',
    'нет действующего основания',
  ]) {
    expect(find.textContaining(fragment), findsNothing, reason: fragment);
  }
}

void main() {
  testWidgets(
    'Ирчи Казака, 128в · ТСН по выгрузке, без предупреждений о лицензии',
    (tester) async {
      final snapshot = await _card(tester, _tsn);
      expect(snapshot.discrepancy(128), isFalse);
      expect(snapshot.gisUnconfirmed(128), isFalse);
      expect(find.text(_placed), findsOneWidget);
      expect(find.text(_absent), findsNothing);
      expect(find.text(_association), findsOneWidget);
      expect(find.byKey(const Key('house-management-toggle')), findsNothing);
      expect(find.text('Выгрузка ГИС ЖКХ · 21.12.2026'), findsOneWidget);
      expect(find.text('Изменить статус дома'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
      expect(find.byIcon(Icons.cancel_outlined), findsNothing);
      _noLicensePrompt();
      await tester.ensureVisible(find.text('Сведения об организации'));
      await tester.tap(find.text('Сведения об организации'));
      await tester.pumpAndSettle();
      expect(find.text('ОГРН 1260500002036'), findsOneWidget);
      expect(find.text('Изменить организацию'), findsOneWidget);
      expect(find.text(_placed), findsOneWidget);
      _noLicensePrompt();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Тот же дом вручную отмечен отсутствующим, ТСН остаётся в прежних сведениях',
    (tester) async {
      final snapshot = await _card(tester, _manualAbsent);
      expect(snapshot.discrepancy(128), isTrue);
      expect(find.text(_absent), findsOneWidget);
      expect(find.text(_placed), findsNothing);
      expect(find.text('Уточнено вручную · 27.12.2026'), findsOneWidget);
      expect(find.textContaining(_association), findsOneWidget);
      expect(find.text('По прежним сведениям ГИС ЖКХ'), findsOneWidget);
      expect(find.text('Не указана'), findsNothing);
      expect(find.text('Изменить статус дома'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(find.byIcon(Icons.cancel_outlined), findsOneWidget);
      _noLicensePrompt();
    },
  );

  testWidgets(
    'Из карточки открывается проверка наличия дома отдельно от выбора УК',
    (tester) async {
      const route = '/api/v1/management-registry/locations/128/gis-placement';
      final api = FakeAdapter()
        ..on(
          'GET',
          route,
          (_) => const FakeReply(200, {
            'location_id': 128,
            'address': _address,
            'token': 'v1',
            'gis_number': 'ОуВ06801',
            'manual': null,
          }),
        );
      await _card(tester, _tsn, api: api);
      await tester.ensureVisible(find.text('Изменить статус дома'));
      await tester.tap(find.text('Изменить статус дома'));
      await tester.pumpAndSettle();
      expect(find.text(_address), findsOneWidget);
      expect(find.text('Дом размещён'), findsOneWidget);
      expect(find.text('Дом не размещён'), findsOneWidget);
      expect(find.text('Выбрать другую УК'), findsNothing);
      await tester.tap(find.byTooltip('Закрыть'));
      await tester.pumpAndSettle();
      expect(api.calls, ['GET $route']);
      expect(find.text(_placed), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final status in ['missing', 'mismatch', 'match']) {
    testWidgets('$status · статус дома не зависит от заполнения УК', (
      tester,
    ) async {
      final snapshot = await _card(tester, {
        ..._export,
        'house_id': 42,
        'company_id': 7,
        'company_name': 'ООО «Новая УК»',
        'link_status': 'matched',
        'registry_status': 'confirmed',
        'status': status,
        'gis_company_name': switch (status) {
          'match' => 'ООО «Новая УК»',
          'mismatch' => 'ООО «Другая УК»',
          _ => '',
        },
        'gis_missing': status == 'missing',
      });
      expect(snapshot.discrepancy(128), status != 'match');
      expect(find.text(_placed), findsOneWidget);
      expect(find.text(_absent), findsNothing);
      expect(find.text('Изменить статус дома'), findsOneWidget);
      final comparison = find.text(
        gisIssueLabels[status] ?? 'Организация совпадает с документами',
      );
      expect(comparison, findsNothing);
      expect(find.byTooltip('Показать подробности управления'), findsOneWidget);
      await expandHouseManagement(tester);
      expect(comparison, findsOneWidget);
      expect(find.text(_placed), findsOneWidget);
      expect(find.text('Изменить статус дома'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final offline in [true, false]) {
    testWidgets(
      'Только просмотр при offline=$offline · виден статус без редактирования',
      (tester) async {
        await _card(tester, _tsn, write: offline, offline: offline);
        expect(find.text(_placed), findsOneWidget);
        expect(find.text('Изменить статус дома'), findsNothing);
        _noLicensePrompt();
      },
    );
  }
}
