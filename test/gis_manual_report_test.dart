import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/gis_report_screen.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';

import 'offline/fake_adapter.dart';
import 'registry_gis_report_test.dart' as report;

const _city = 'Махачкала';
const _address = 'Ул. Красноярская, 29 · мкр Оазис';
const _blank = <String, dynamic>{
  'location_id': 29,
  'address': _address,
  'territory': _city,
  'status': 'missing',
  'gis_missing': true,
  'gis_source': 'export',
  'gis_number': 'oPE03155',
  'gis_imported_on': '2026-12-21',
  'registry_status': 'confirmed',
  'house_id': 113,
  'link_status': 'matched',
  'basis': 'license_registry',
  'company_id': 7,
  'company_name': 'УК Стандарт',
};

const _noAssignment = <String, dynamic>{
  'location_id': 30,
  'address': 'Ул. Другая, 30',
  'territory': _city,
  'status': 'unchecked',
  'link_status': 'unmatched',
  'gis_missing': true,
  'gis_source': 'export',
};

final _verified = <String, dynamic>{
  ..._blank,
  'status': 'match',
  'gis_source': 'manual',
  'manual_action': 'company',
  'gis_company_name': 'УК Стандарт',
  'gis_missing': false,
  'gis_date': '2026-12-27',
  'gis_original': _blank,
};

final _transferred = <String, dynamic>{
  ..._verified,
  'company_id': 8,
  'company_name': 'Новая УК',
  'basis': 'temporary_order',
  'manual_updated_export': true,
  'status': 'mismatch',
};

void main() {
  test(
    'Пустая графа УК отделена от отсутствия дома и неопределённой сверки',
    () {
      final rows = <RegistryData>[
        _blank,
        _noAssignment,
        {..._noAssignment, 'location_id': 31, 'gis_missing': false},
        {..._noAssignment, 'location_id': 32, 'status': 'absent'},
        {..._noAssignment, 'location_id': 33, 'gis_source': 'invalid'},
        {..._noAssignment, 'location_id': 34, 'gis_source': 'none'},
        {..._noAssignment, 'location_id': 35, 'possible_gis_match': true},
        {..._blank, 'location_id': null},
      ];
      final subset = GisReportSelection(rows, status: 'gis_missing');
      expect(subset.rows, unorderedEquals([_blank, _noAssignment]));
      expect(subset.counts['missing'], 2);
      expect(subset.counts['absent'], 1);
      expect(GisReportSelection(rows, status: 'missing').rows, hasLength(2));
      expect(
        GisReportSelection(rows, status: 'gis_missing', query: 'oPE03155').rows,
        [_blank],
      );
    },
  );

  test(
    'CSV сохраняет назначение, ручное уточнение, дату и исходные данные',
    () {
      final rows = <RegistryData>[
        _transferred,
        {
          ..._blank,
          'gis_source': 'manual',
          'manual_action': 'missing',
          'gis_original': {
            'gis_company_name': '=Исходная УК',
            'gis_imported_on': '2026-12-22',
            'status': 'match',
          },
        },
      ];
      expect(GisReportSelection(rows, status: 'gis_manual').shown, 2);
      expect(GisReportSelection(rows, status: 'gis_mismatch').rows, [
        _transferred,
      ]);
      final csv = utf8.decode(
        registryGisCsv((rows: rows, date: '2026-12-27', revision: 6)),
      );
      for (final part in [
        'Уточнено вручную',
        'УК Стандарт',
        'Новая УК',
        'УК не указана',
        'В ГИС указана другая УК',
        'Временное управление',
        'После уточнения загружены новые данные',
        '21.12.2026',
        '22.12.2026',
        '27.12.2026',
        "'=Исходная УК",
      ]) {
        expect(csv, contains(part));
      }
    },
  );

  testWidgets(
    'Из реестра видны все местные дома без УК, сохранены город и поиск',
    (t) async {
      final api = await report.launch(t, [_blank], width: 320);
      api.on(
        'GET',
        report.prefix,
        (_) => FakeReply(200, {
          'date': '2026-12-27',
          'revision': 8,
          'registry_items': [_blank],
          'items': [
            _blank,
            _noAssignment,
            {..._noAssignment, 'territory': 'Дербент', 'location_id': 31},
          ],
        }),
      );
      await report.tap(t, find.byTooltip('Обновить сверку'));
      expect(find.text('В ГИС не указана УК · 3'), findsOneWidget);
      await report.tap(t, find.byKey(const Key('gis-territory-')));
      await report.tap(t, find.text(_city).last);
      await report.tap(t, find.text('В ГИС не указана УК · 2'));
      expect(find.text('Карточек · 2'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'Красноярская');
      await t.pumpAndSettle();
      expect(find.text('В ГИС не указана УК · 1'), findsOneWidget);
      await report.tap(t, find.byKey(const Key('gis-location-29')));
      expect(find.byKey(const Key('gis-edit-29')), findsNothing);
      expect(find.text(_address), findsOneWidget);
      expect(find.byKey(const Key('gis-location-30')), findsNothing);
      await report.tap(t, find.byKey(const Key('gis-quick-reset')));
      expect(find.text('Проверено 1 из 1 МКД'), findsOneWidget);
      expect(find.byKey(const Key('gis-territory-$_city')), findsOneWidget);
      expect(api.requests.where((r) => r.method != 'GET'), isEmpty);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Уточнение убирает предупреждение и остаётся доступным в отчёте',
    (t) async {
      final rows = <RegistryData>[_blank];
      final api = await report.launch(t, rows, update: true);
      const route = '/api/v1/management-registry/locations/29/gis-manual';
      api
        ..on(
          'GET',
          route,
          (_) => const FakeReply(200, {..._blank, 'token': 'test-token'}),
        )
        ..on('POST', route, (request) {
          rows[0] = _verified;
          return const FakeReply(200, {'ok': true});
        });
      await report.tap(t, find.text('В ГИС не указана УК · 1'));
      await report.tap(t, find.byKey(const Key('gis-edit-29')));
      await report.tap(t, find.text('Указана УК из документов'));
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      await report.tap(t, find.text('Сохранить'));
      final write = api.requests.singleWhere((r) => r.method == 'POST');
      expect(write.uri.path, route);
      expect(write.data['company_id'], 7);
      expect(find.text('В ГИС не указана УК · 0'), findsOneWidget);
      await report.tap(t, find.text('Уточнено вручную · 1'));
      expect(find.text('Изменить уточнение'), findsOneWidget);
      expect(find.textContaining('Уточнено 27.12.2026'), findsOneWidget);
      expect(
        find.textContaining('В выгрузке от 21.12.2026 — УК не указана'),
        findsOneWidget,
      );
      expect(find.text('В ГИС не указана УК'), findsNothing);
      rows[0] = _transferred;
      await report.tap(t, find.byTooltip('Обновить сверку'));
      await report.tap(t, find.text('В ГИС другая УК · 1'));
      expect(find.text('В ГИС указана другая УК'), findsOneWidget);
      expect(find.text('По документам'), findsOneWidget);
      expect(find.text('Новая УК'), findsWidgets);
      expect(find.text('В ГИС ЖКХ · уточнено вручную'), findsOneWidget);
      expect(find.text('УК Стандарт'), findsOneWidget);
      expect(
        find.textContaining('После уточнения загружены новые данные'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );

  const pending = {
    ..._blank,
    'other_record_kind': 'candidate',
    'other_record_note':
        'В записи № Mpp03319 есть УК «Юг». Кадастровые номера различаются.',
    'other_gis_number': 'Mpp03319',
    'other_gis_name': 'УК «Юг»',
    'other_gis_address': 'Красноярская, 29',
  };
  test('Похожие адреса и подтверждённая вторая запись · поиск и выгрузка', () {
    final rows = <RegistryData>[
      pending,
      {...pending, 'location_id': 30, 'other_record_kind': 'conflict'},
      {
        ...pending,
        'location_id': 31,
        'other_record_kind': 'identified',
        'gis_company_name': 'УК «Юг»',
        'status': 'unchecked',
      },
      {
        ...pending,
        'location_id': 32,
        'gis_source': 'manual',
        'manual_action': 'missing',
      },
      {
        ...pending,
        'location_id': 33,
        'status': 'unchecked',
        'possible_gis_match': true,
      },
      {
        ..._noAssignment,
        'location_id': 34,
        'gis_company_name': 'Загруженное имя',
      },
    ];
    expect(
      GisReportSelection(rows, status: 'gis_missing').rows,
      unorderedEquals([rows[0], rows[1], rows[3]]),
    );
    for (final q in ['oPE03155', 'Mpp03319', 'Юг']) {
      expect(
        GisReportSelection(rows, status: 'gis_other_record', query: q).rows,
        unorderedEquals(rows.take(3)),
      );
    }
    final csv = utf8.decode(
      registryGisCsv((rows: rows, date: '2026-12-27', revision: 6)),
    );
    expect(csv, contains('Вторая запись дома в ГИС ЖКХ'));
    expect(csv, contains('Mpp03319'));
    expect(csv, contains('Кадастровые номера различаются.'));
  });
  testWidgets(
    '320 px · выборка УК в другой записи без автоматического изменения',
    (t) async {
      final api = await report.launch(
        t,
        [pending, _noAssignment],
        width: 320,
        update: true,
      );
      await report.tap(t, find.text('УК в другой записи · 1'));
      expect(find.text('Карточек · 1'), findsOneWidget);
      expect(find.text('УК у похожего дома · проверьте адрес'), findsOneWidget);
      expect(find.text('В ГИС не указана УК'), findsNothing);
      expect(
        find.textContaining('Кадастровые номера различаются.'),
        findsOneWidget,
      );
      expect(api.requests.where((r) => r.method != 'GET'), isEmpty);
      expect(t.takeException(), isNull);
    },
  );
}
