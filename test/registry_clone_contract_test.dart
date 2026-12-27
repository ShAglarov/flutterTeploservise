// flutter test --no-pub --dart-define=REGISTRY_CLONE_FIXTURE=/private/file.json test/registry_clone_contract_test.dart
// The fixture is a local, de-identified /changes capture, never a server URL.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/house_management.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/widgets/house_detail/house_info_card.dart';

import 'registry_map_test.dart' show expandHouseManagement;

const _path = String.fromEnvironment('REGISTRY_CLONE_FIXTURE');
const _licenseNote = 'Дом находится в реестре лицензий Республики Дагестан';
const _warning = 'не размещен в ГИС ЖКХ';

class _ReadOnly extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.managementCompanyRead: true,
      PermissionKey.savedLocationRead: true,
    },
  );
}

// Exercise duplicate local IDs across tenant scopes and independent GIS results.
// The DOCX can update a display name without assigning a new company to a house.
RegistryData _synthetic() {
  RegistryData snapshot(int version, int lid, String result) {
    final name = version == 2 ? 'Учебная организация' : 'Учебная УО';
    return {
      'date': '2026-12-26',
      'revision': version,
      'cursor': '$version-$result',
      'unchanged': false,
      'items': [
        if (version > 0)
          {
            'location_id': lid,
            'id': 41,
            'revision': version,
            'match': 'matched',
            'company_id': 7,
            'company_name': name,
            'status': 'confirmed',
            'basis': 'license_registry',
            'number': 'Л-100',
            'license_number': 'Л-100',
            'start': '2026-02-01',
            'end': null,
            'in_registry': true,
            'note': '$name. $_licenseNote.',
            'gis': {
              'location_id': lid,
              'house_id': 41,
              'status': result,
              'gis_date': '2026-12-08',
              'gis_company_name': result == 'match'
                  ? 'Учебная УО'
                  : result == 'mismatch'
                  ? 'Другая УО'
                  : '',
              'reason': result == 'missing'
                  ? 'Нет данных об УО в выгрузке'
                  : 'Разные организации',
            },
          },
      ],
    };
  }

  return {
    'maps': [
      for (final (lid, result) in [
        (12, 'match'),
        (12, 'mismatch'),
        (31, 'missing'),
      ])
        {
          'location_id': lid,
          'before': snapshot(0, lid, result),
          'license': snapshot(1, lid, result),
          'word': snapshot(2, lid, result),
        },
    ],
  };
}

RegistryData _fixture() {
  if (_path.isEmpty) return _synthetic();
  try {
    return jsonDecode(File(_path).readAsStringSync()) as RegistryData;
  } on FileSystemException {
    throw StateError(
      'Не удалось прочитать локальный файл REGISTRY_CLONE_FIXTURE.',
    );
  } on FormatException {
    throw const FormatException(
      'REGISTRY_CLONE_FIXTURE не содержит корректный JSON.',
    );
  }
}

// Explicit whitelist: only regional facts must agree. No address, local GIS or
// organization-specific metadata participates in comparisons between tenants.
RegistryData _assignment(RegistryData? row) => {
  for (final field in const [
    'id',
    'company_id',
    'status',
    'basis',
    'number',
    'document_date',
    'start',
    'end',
    'in_registry',
    'license_number',
  ])
    field: row?[field],
};

void main() {
  testWidgets(
    _path.isEmpty
        ? 'Контракт /changes · 3 учебные карты, Excel и Word'
        : 'Контракт /changes · обезличенные снимки копии до импорта, после Excel и Word',
    (t) async {
      final maps = (_fixture()['maps'] as List).cast<RegistryData>();
      expect(maps, isNotEmpty);
      final shared = <(String, int), RegistryData>{};
      int licensed = 0;
      for (final (index, map) in maps.indexed) {
        final lid = map['location_id'] as int;
        final localNote = 'Локальная заметка организации ${index + 1}';
        final oldName = 'Локальная УО ${index + 1}';
        final loc = SavedLocationResponse.fromJson({
          'id': lid,
          'name': 'Учебный адрес',
          'latitude': 0.0,
          'longitude': 0.0,
          'created_at': '2026-01-01T10:00:00Z',
          'gis_house_kind': 'MKD',
          'management_company_name': oldName,
          'additional_data': {'notes': localNote},
        });
        final original = jsonEncode(loc.toJson());
        RegistryData? saved, license;
        for (final phase in const ['before', 'license', 'word']) {
          final stamp = 'Карта ${index + 1} · $phase';
          final data = map[phase] as RegistryData;
          final snapshot = await loadRegistryChanges(saved, (_) async => data);
          expect(
            snapshot['unchanged'],
            isNot(true),
            reason: '$stamp · нужен полный снимок',
          );
          final projection = RegistryMapSnapshot(snapshot);
          if (saved != null) {
            expect(
              projection.revision,
              greaterThanOrEqualTo(saved['revision'] as int),
              reason: stamp,
            );
          }
          saved = snapshot;
          final rows = (data['items'] as List).cast<RegistryData>();
          expect(
            rows.every((item) => item['location_id'] == lid),
            isTrue,
            reason: '$stamp · посторонняя строка',
          );
          expect(
            rows.length,
            lessThanOrEqualTo(1),
            reason: '$stamp · повтор локального дома',
          );
          final row = rows.singleOrNull;
          final hid = row?['id'] as int?;
          expect(projection.byLocation.length, rows.length, reason: stamp);
          expect(projection.byLocation[lid]?['id'], hid, reason: stamp);
          final name = projection.revision == 0
              ? oldName
              : row?['company_name'] as String?;
          expect(projection.company(loc), name, reason: stamp);
          if (phase == 'license') {
            license = _assignment(row);
            if (row?['in_registry'] == true &&
                row?['basis'] == 'license_registry' &&
                hid != null) {
              expect(row?['company_id'], isA<int>(), reason: stamp);
              expect((name ?? '').trim(), isNotEmpty, reason: stamp);
              licensed++;
            }
          }
          if (phase == 'word') {
            expect(
              _assignment(row),
              license,
              reason: '$stamp · сводка не меняет назначение дома',
            );
          }
          if (hid != null) {
            final facts = {..._assignment(row), 'company_name': name};
            expect(
              shared.putIfAbsent((phase, hid), () => facts),
              facts,
              reason: '$stamp · общее управление',
            );
          }

          final gis = row?['gis'] as RegistryData?;
          if (gis?['location_id'] != null) {
            expect(gis!['location_id'], lid, reason: stamp);
          }
          if (gis?['house_id'] != null) {
            expect(gis!['house_id'], hid, reason: stamp);
          }
          final mismatch = const {
            'absent',
            'missing',
            'mismatch',
          }.contains(gis?['status']);
          expect(projection.discrepancy(lid), mismatch, reason: stamp);
          await t.pumpWidget(
            ProviderScope(
              key: ValueKey((index, phase)),
              overrides: [
                registryMapProvider.overrideWithValue(projection),
                permissionStateProvider.overrideWith(_ReadOnly.new),
                registryAccessProvider.overrideWith(
                  (_) async => RegistryAccess.fromJson({}),
                ),
                registryServiceProvider.overrideWith(
                  (_) => throw StateError('Этот тест не обращается к API'),
                ),
                isOfflineProvider.overrideWithValue(false),
              ],
              child: MaterialApp(
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: HouseInfoCard(
                      location: loc,
                      management: HouseManagement(loc),
                    ),
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          if (row != null) await expandHouseManagement(t);
          expect(t.takeException(), isNull, reason: stamp);
          expect(find.text(localNote), findsOneWidget, reason: stamp);
          expect(
            jsonEncode(loc.toJson()) == original,
            isTrue,
            reason: '$stamp · локальная карточка изменилась',
          );
          expect(
            find.text(oldName),
            projection.revision == 0 ? findsOneWidget : findsNothing,
            reason: stamp,
          );
          if (name != null && name.trim().isNotEmpty) {
            expect(find.text(name.trim()), findsOneWidget, reason: stamp);
          } else if (hid != null) {
            expect(find.text('Не подтверждена'), findsOneWidget, reason: stamp);
          }
          final title = const {
            'license_registry': 'Реестр лицензий',
            'competition': 'Конкурс',
            'temporary_order': 'Временное управление',
          }[row?['basis']];
          if (title != null) {
            expect(find.text(title), findsOneWidget, reason: stamp);
          }
          expect(
            find.textContaining(_licenseNote),
            row?['in_registry'] == true ? findsOneWidget : findsNothing,
            reason: stamp,
          );
          expect(
            find.text(_warning),
            gis?['status'] == 'absent' ? findsOneWidget : findsNothing,
            reason: stamp,
          );
          if (mismatch) {
            expect(
              find.text(projection.discrepancyLabel(lid)!),
              findsOneWidget,
              reason: stamp,
            );
          }
          expect(
            find.text('УО совпадает с ГИС ЖКХ'),
            gis?['status'] == 'match' ? findsOneWidget : findsNothing,
            reason: stamp,
          );
          if (mismatch && (gis?['reason'] as String? ?? '').isNotEmpty) {
            expect(
              find.text(gis!['reason'] as String),
              findsOneWidget,
              reason: stamp,
            );
          }
          if (gis?['gis_date'] != null) {
            final day = gis!['gis_date']
                .toString()
                .split('T')
                .first
                .split('-')
                .reversed
                .join('.');
            expect(
              find.text('Выгрузка на $day'),
              findsOneWidget,
              reason: stamp,
            );
          }
          expect(find.text('Изменить управление'), findsNothing, reason: stamp);
          expect(find.text('Связать с домом'), findsNothing, reason: stamp);
          expect(find.text('Проверить привязку'), findsNothing, reason: stamp);
          if (index > 0) {
            expect(
              find.text('Локальная заметка организации $index'),
              findsNothing,
              reason: stamp,
            );
          }
        }
      }
      expect(
        licensed,
        greaterThan(0),
        reason:
            'Нужен хотя бы один подтверждённый лицензированный дом после Excel.',
      );
      debugPrint(
        'Проверено карт: ${maps.length}, снимков: ${3 * maps.length}, лицензированных назначений после Excel: $licensed.',
      );
    },
  );
}
