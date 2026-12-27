import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/gis_report_screen.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';

import 'offline/fake_adapter.dart';
import 'registry_gis_report_test.dart' as report;

const _association = <String, dynamic>{
  'location_id': 128,
  'address': 'Махачкала, улица Ирчи Казака, дом 128в',
  'territory': 'Махачкала',
  'link_status': 'unmatched',
  'status': 'unchecked',
  'reason': 'Нет подтверждённой привязки дома к реестру',
  'gis_only_association': true,
  'gis_company_name': 'ТСН «Звезда Востока»',
  'gis_ogrn': '1260500002036',
  'gis_number': 'OyB06801',
  'gis_source': 'export',
  'gis_imported_on': '2026-12-21',
  'gis_placement': 'placed',
  'gis_placement_source': 'export',
  'gis_placement_date': '2026-12-21',
  'can_set_gis_placement': true,
};

const _absent = <String, dynamic>{
  'location_id': 128,
  'address': 'Махачкала, улица Ирчи Казака, дом 128в',
  'territory': 'Махачкала',
  'link_status': 'unmatched',
  'status': 'absent',
  'gis_number': 'OyB06801',
  'gis_source': 'none',
  'gis_placement': 'absent',
  'gis_placement_source': 'manual',
  'gis_placement_date': '2026-12-27',
  'gis_placement_original': _association,
  'can_set_gis_placement': true,
};

Future<void> _select(
  WidgetTester t,
  String label, {
  String current = 'all',
}) async {
  await report.tap(t, find.byKey(Key('gis-placement-filter-$current')));
  await report.tap(t, find.text(label).last);
}

void main() {
  test('Статус дома независим от ответов о лицензии и об организации', () {
    final rows = <RegistryData>[
      _association,
      {
        ...report.house(1, 'competition', 'missing'),
        'gis_placement': 'placed',
        'can_set_gis_placement': true,
      },
      {
        ...report.house(2, 'temporary_order', 'mismatch'),
        'gis_placement': 'placed',
        'can_set_gis_placement': true,
      },
      {..._absent, 'location_id': 3},
      {
        'location_id': 4,
        'status': 'unchecked',
        'gis_placement': 'unknown',
        'can_set_gis_placement': true,
      },
      {..._association, 'can_set_gis_placement': false, 'location_id': 5},
      {..._association, 'location_id': null},
    ];
    List<int> ids(String filter) => [
      for (final item in GisReportSelection(rows, status: filter).rows)
        item['location_id'] as int,
    ];
    expect(ids('placement_placed'), unorderedEquals([1, 2, 128]));
    expect(ids('placement_absent'), [3]);
    expect(ids('placement_manual'), [3]);
    expect(ids('placement_unknown'), [4]);
    expect(ids('gis_missing'), [1]);
    expect(ids('gis_mismatch'), [2]);
    final association = GisReportSelection([_association]);
    expect(association.workCounts.values, everyElement(0));
    expect(association.counts['issues'], 0);
  });

  test('В CSV видны статус дома, источник, дата и исходное товарищество', () {
    final csv = utf8.decode(
      registryGisCsv((
        rows: [_association, _absent],
        date: '2026-12-27',
        revision: 1,
      )),
    );
    final lines = csv.trimRight().split('\r\n');
    expect(lines[0], contains('Размещение дома в ГИС ЖКХ'));
    expect(
      lines[1],
      endsWith('"Дом размещён в ГИС ЖКХ";"Выгрузка ГИС ЖКХ";"21.12.2026"'),
    );
    expect(lines[1], isNot(contains('привязк')));
    expect(lines[1], isNot(contains('Основание не подтверждено')));
    expect(lines[2], contains('ТСН «Звезда Востока»'));
    expect(
      lines[2],
      endsWith('"Дом не размещён в ГИС ЖКХ";"Уточнено вручную";"27.12.2026"'),
    );
  });

  test('Двойное уточнение не теряет исходную организацию в CSV', () {
    final csv = utf8.decode(
      registryGisCsv((
        rows: [
          {
            ..._absent,
            'gis_original': _association,
            'gis_placement_original': {
              'gis_source': 'manual',
              'manual_action': 'company',
              'gis_company_name': 'Другая организация',
            },
          },
        ],
        date: '2026-12-27',
        revision: 1,
      )),
    );
    expect(csv, contains('ТСН «Звезда Востока»'));
    expect(csv, contains('1260500002036'));
    expect(csv, isNot(contains('Нет исходных сведений')));
  });

  testWidgets(
    'На узком экране у ТСН отображается размещение без требований лицензии',
    (t) async {
      final api = await report.launch(t, [_association], width: 320);
      t.view.physicalSize = const Size(320, 680);
      await t.pumpAndSettle();
      await _select(t, 'Размещены · 1');
      await report.tap(t, find.byKey(const Key('gis-location-128')));
      expect(find.text('Дом размещён в ГИС ЖКХ'), findsOneWidget);
      expect(find.text('ТСН «Звезда Востока»'), findsWidgets);
      expect(find.textContaining('Подтверждённой привязки'), findsNothing);
      expect(find.textContaining('Нет подтверждённой привязки'), findsNothing);
      expect(find.textContaining('Основание не подтверждено'), findsNothing);
      expect(find.text('Сопоставить дом'), findsNothing);
      expect(find.text('Уточнить УК в ГИС'), findsNothing);
      expect(find.text('Изменить статус дома'), findsNothing);
      expect(api.requests.where((r) => r.method != 'GET'), isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Редактор отмечает дом и возвращает выгрузку без записи УК', (
    t,
  ) async {
    final rows = <RegistryData>[_association];
    final api = await report.launch(t, rows, width: 390, update: true);
    const route = '/api/v1/management-registry/locations/128/gis-placement';
    RegistryData? manual;
    RegistryData preview() => {
      'location_id': 128,
      'address': _association['address'],
      'token': manual == null ? 'v1' : 'v2',
      'manual': manual,
    };
    api
      ..on('GET', route, (_) => FakeReply(200, preview()))
      ..on('POST', route, (request) {
        manual = request.data['action'] == 'reset'
            ? null
            : {
                'action': request.data['action'],
                'created_at': '2026-12-27T13:00:00Z',
              };
        rows[0] = manual == null ? _association : _absent;
        return FakeReply(200, preview());
      });
    await _select(t, 'Размещены · 1');
    await report.tap(t, find.byKey(const Key('gis-placement-edit-128')));
    await report.tap(t, find.text('Дом не размещён'));
    await report.tap(t, find.text('Сохранить'));
    expect(find.text('Карточек · 0'), findsOneWidget);
    await _select(t, 'Не размещены · 1', current: 'placement_placed');
    expect(find.text('Дом не размещён в ГИС ЖКХ'), findsOneWidget);
    expect(find.byKey(const Key('gis-edit-128')), findsNothing);
    expect(find.byKey(const Key('gis-link-128')), findsNothing);
    await report.tap(t, find.byKey(const Key('gis-placement-edit-128')));
    await report.tap(t, find.text('По данным выгрузки'));
    await report.tap(t, find.text('Снять отметку'));
    await _select(t, 'Размещены · 1', current: 'placement_absent');
    expect(find.text('Дом размещён в ГИС ЖКХ'), findsOneWidget);
    expect(find.text('Изменить организацию'), findsOneWidget);
    final writes = api.requests.where((r) => r.method != 'GET').toList();
    expect(writes.map((r) => r.uri.path), [route, route]);
    expect(writes.map((r) => r.data), [
      {'action': 'absent', 'token': 'v1'},
      {'action': 'reset', 'token': 'v2'},
    ]);
    expect(t.takeException(), isNull);
  });
}
