import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/gis_report_screen.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';

import 'management_registry_screen_test.dart' as app;
import 'offline/fake_adapter.dart';
import 'registry_gis_report_test.dart' as gis;

const _city = 'Махачкала';
const _unconfirmed = <String, dynamic>{
  'address': 'Ул. Абубакарова, 10',
  'location_id': 421,
  'house_id': 63,
  'gis_company_name': 'УК Нур Плюс',
  'gis_ogrn': '1220500005197',
  'gis_source': 'export',
  'gis_imported_on': '2026-12-21',
  'territory': _city,
  'status': 'gis_unconfirmed',
  'link_status': 'manual',
  'registry_status': 'unknown',
  'reason':
      'Запись в реестре лицензий завершена с 22.05.2026. Действующего назначения нет.',
};

RegistryData _house(
  int id,
  String status, {
  int company = 1,
  String territory = _city,
}) {
  final linked = status != 'absent' && status != 'unchecked';
  return {
    ...gis.house(id, gis.bases[id % 3], status, group: company),
    'house_id': id,
    'location_id': linked ? id + 100 : null,
    'territory': territory,
    'registry_status': 'confirmed',
    'link_status': linked ? 'manual' : 'unmatched',
    'start': '2026-03-17',
    if (status == 'unchecked') ...{
      'gis_date': null,
      'reason': 'Нет полной выгрузки МКД города',
    },
  };
}

final _rows = [
  _house(11, 'absent'),
  _house(12, 'absent'),
  _house(13, 'match'),
  _house(14, 'missing'),
  _house(15, 'mismatch'),
  _house(16, 'unchecked', company: 2, territory: 'Дербент'),
];

const _association = <String, dynamic>{
  'address': 'Ул. Примерная, 128в',
  'location_id': 516,
  'gis_only_association': true,
  'gis_company_name': 'ТСН «Пример»',
  'gis_ogrn': '1234567890123',
  'territory': _city,
  'link_status': 'unmatched',
  'status': 'unchecked',
};

Future<FakeAdapter> _open(
  WidgetTester t, {
  bool city = false,
  bool association = false,
  bool unconfirmed = false,
}) async {
  final api = app.fixture()
    ..on(
      'GET',
      '${app.prefix}/version',
      (_) => const FakeReply(200, {
        'revision': 8,
        'territories': [_city, 'Дербент'],
      }),
    )
    ..on(
      'GET',
      gis.prefix,
      (_) => FakeReply(200, {
        'date': '2026-12-26',
        'revision': 8,
        'registry_items': _rows,
        'items': [
          _house(13, 'match'),
          if (association) _association,
          if (unconfirmed) ...[
            _unconfirmed,
            {
              ..._unconfirmed,
              'territory': 'Дербент',
              'location_id': 422,
              'house_id': 64,
              'address': 'Ул. Береговая, 12',
              'gis_company_name': 'УК Берег',
            },
          ],
        ],
      }),
    );
  await app.mount(t, api, exportRegistry: true, exportData: true);
  if (city) {
    await gis.tap(t, find.byKey(const Key('registry-city')));
    await app.tap(t, _city);
  }
  await gis.tap(t, find.widgetWithText(TextButton, 'Сверка с ГИС ЖКХ').first);
  return api;
}

void main() {
  test(
    'УК из ГИС без назначения не попадает в другие результаты и задания',
    () {
      final rows = [_unconfirmed, _association, ..._rows];
      final selection = GisReportSelection(rows, status: 'gis_unconfirmed');
      expect(selection.shown, 1);
      expect(selection.counts['gis_unconfirmed'], 1);
      expect(selection.rows.single, _unconfirmed);
      expect(selection.groups.single.byGis, isTrue);
      expect(selection.groups.single.name, 'УК Нур Плюс');
      expect(selection.groups.single.unchecked, 0);
      for (final other in [
        'issues',
        'match',
        'unchecked',
        'unconfirmed',
        'needs_link',
        'needs_assignment',
        'gis_association',
      ]) {
        expect(
          GisReportSelection(rows, status: other).rows,
          isNot(contains(_unconfirmed)),
          reason: other,
        );
      }
      expect(
        GisReportSelection([_unconfirmed]).workCounts.values,
        everyElement(0),
      );
      final csv = utf8.decode(
        registryGisCsv((date: '2026-12-27', revision: 8, rows: selection.rows)),
      );
      expect(csv, contains('В ГИС указана УК без действующего основания'));
      expect(csv, contains('УК Нур Плюс'));
      expect(csv, contains('22.05.2026'));
      expect(csv, isNot(contains('не размещен')));
    },
  );

  testWidgets(
    'Из реестра открывается отбор УК без основания по городу с переходом между городами',
    (t) async {
      await _open(t, city: true, association: true, unconfirmed: true);
      t.view.physicalSize = const Size(320, 680);
      await t.pumpAndSettle();
      expect(
        find.text('УК в ГИС без действующего основания · 1'),
        findsOneWidget,
      );
      await gis.tap(t, find.byKey(const Key('gis-filter-gis_unconfirmed')));
      expect(
        find.textContaining('Полная выгрузка МКД загружена 21.12.2026'),
        findsOneWidget,
      );
      await gis.tap(t, find.byKey(const Key('gis-location-421')));
      expect(find.text('УК Нур Плюс'), findsWidgets);
      expect(
        find.text('В ГИС указана УК без действующего основания'),
        findsOneWidget,
      );
      expect(find.text(_unconfirmed['reason']), findsOneWidget);
      expect(find.text('По документам'), findsNothing);
      expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
      expect(find.text('ТСН «Пример»'), findsNothing);
      await t.scrollUntilVisible(
        find.byKey(const Key('gis-territory-$_city')),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await gis.tap(t, find.byKey(const Key('gis-territory-$_city')));
      await gis.tap(t, find.text('Дербент').last);
      await gis.tap(t, find.byKey(const Key('gis-location-422')));
      expect(find.text('УК Берег'), findsWidgets);
      expect(find.text('УК Нур Плюс'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  test(
    'Один дом в одной группе по назначенной УК и основанию, даже без карточки на карте',
    () {
      final all = GisReportSelection(_rows);
      expect(all.total, 6);
      expect(all.confirmed, 6);
      expect(all.checked, 5);
      expect(all.linked, 3);
      expect(all.workCounts['needs_assignment'], 0);
      expect(all.groups.first.issues, 4);
      expect(all.groups.first.matched, 1);
      expect(all.groups.last.unchecked, 1);
      expect(all.groups.first.name, 'УК 1');
      expect(all.counts['absent'], 2);
      final issues = GisReportSelection(_rows, status: 'issues');
      expect(issues.rows.map((h) => h['house_id']), [11, 12, 14, 15]);
      final subset = GisReportSelection(
        _rows,
        status: 'absent',
        basis: 'license_registry',
        query: '0500000001',
      );
      expect(subset.rows.single['house_id'], 11);
      final csv = utf8.decode(
        registryGisCsv((date: '2026-12-26', revision: 8, rows: subset.rows)),
      );
      for (final value in [
        'Нет дома в выгрузке',
        'не размещен в ГИС ЖКХ',
        '17.03.2026',
        _city,
        'Управление подтверждено',
      ]) {
        expect(csv, contains(value));
      }
      expect(csv, isNot(contains('Адрес не найден в реестре')));
      expect(csv, isNot(contains('Морской, 12')));
    },
  );

  testWidgets(
    'Отчёт наследует город и открывает дом из реестра без адреса на карте',
    (t) async {
      final api = await _open(t, city: true);
      t.view.physicalSize = const Size(1200, 1900);
      await t.pumpAndSettle();
      expect(find.text('По реестру УК'), findsOneWidget);
      expect(find.text('Проверено 5 из 5 МКД'), findsOneWidget);
      expect(find.text('Нет дома в выгрузке · 2'), findsOneWidget);
      expect(find.text('Нет УК · 1'), findsOneWidget);
      expect(find.text('Другая УК · 1'), findsOneWidget);
      expect(find.text('Расхождения с ГИС ЖКХ 4'), findsOneWidget);
      expect(find.byKey(const Key('gis-group-id-2')), findsNothing);
      expect(find.byKey(const Key('gis-export')), findsOneWidget);
      await gis.tap(t, find.byKey(const Key('gis-filter-absent')));
      await gis.tap(t, find.byKey(const Key('gis-group-id-1')));
      expect(find.byKey(const Key('gis-house-11')), findsOneWidget);
      expect(find.byKey(const Key('gis-house-12')), findsOneWidget);
      expect(find.text('Открыть на карте'), findsNothing);
      expect(find.text('не размещен в ГИС ЖКХ'), findsNWidgets(2));
      await gis.tap(t, find.byKey(const Key('gis-open-house-11')));
      expect(api.calls, contains('GET ${app.prefix}/houses/11'));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'При смене города нет ложной отметки. Карта остаётся отдельной выборкой',
    (t) async {
      final api = await _open(t);
      expect(find.text('Проверено 5 из 6 МКД'), findsOneWidget);
      await gis.tap(t, find.byKey(const Key('gis-territory-')));
      await gis.tap(t, find.text('Дербент').last);
      expect(find.text('Проверено 0 из 1 МКД'), findsOneWidget);
      await gis.tap(t, find.byKey(const Key('gis-group-id-2')));
      expect(find.text('Нет полной выгрузки МКД города'), findsOneWidget);
      expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
      await gis.tap(t, find.text('Дома на карте'));
      await gis.tap(t, find.text('Показать все города'));
      expect(find.text('Проверено 1 из 1 МКД'), findsOneWidget);
      await gis.tap(t, find.byKey(const Key('gis-group-id-1')));
      expect(find.byKey(const Key('gis-location-113')), findsOneWidget);
      expect(find.text('Открыть на карте'), findsOneWidget);
      expect(api.calls.where((v) => v == 'GET ${gis.prefix}'), hasLength(1));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('На узком экране доступны фильтры, причины и переход по адресу', (
    t,
  ) async {
    await _open(t);
    t.view.physicalSize = const Size(320, 680);
    await t.pumpAndSettle();
    await gis.tap(t, find.byKey(const Key('gis-filter-mismatch')));
    await gis.tap(t, find.byKey(const Key('gis-group-id-1')));
    await gis.tap(t, find.byKey(const Key('gis-house-15')));
    expect(find.text('Другая организация'), findsOneWidget);
    expect(find.text('Карточка дома в реестре'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'ТСН из ГИС видно на карте без назначения по лицензии и предупреждения',
    (t) async {
      final map = GisReportSelection([_association], status: 'gis_association');
      expect(map.rows.single, _association);
      expect(map.associations, 1);
      expect(map.workCounts.values, everyElement(0));
      expect(map.counts['issues'], 0);
      final csv = utf8.decode(
        registryGisCsv((date: '2026-12-26', revision: 8, rows: map.rows)),
      );
      expect(csv, contains('По данным ГИС ЖКХ'));
      expect(csv, isNot(contains('не размещен')));
      final confirmed = {..._house(5, 'match'), 'basis': 'association'};
      expect(
        GisReportSelection([
          confirmed,
          _association,
        ], basis: 'association').rows.single,
        confirmed,
      );
      await _open(t, association: true);
      t.view.physicalSize = const Size(320, 680);
      await t.pumpAndSettle();
      await gis.tap(t, find.text('Дома на карте'));
      await gis.tap(t, find.byKey(const Key('gis-filter-gis_association')));
      await gis.tap(t, find.text('ТСН «Пример»'));
      await gis.tap(t, find.byKey(const Key('gis-location-516')));
      expect(find.text('По данным ГИС ЖКХ'), findsOneWidget);
      expect(find.text('Ул. Примерная, 128в'), findsOneWidget);
      expect(find.text('ОГРН 1234567890123'), findsOneWidget);
      expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
      expect(find.textContaining('Сначала сопоставьте'), findsNothing);
      expect(find.text('Открыть на карте'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
