import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/gis_report_screen.dart';
import 'package:teploservice_flutter/management_registry/map_navigation.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'offline/fake_adapter.dart';

const prefix = '/api/v1/management-registry/gis-report';
const bases = ['competition', 'temporary_order', 'license_registry'];
const statuses = ['missing', 'mismatch', 'match', 'unchecked'];

RegistryData house(int id, String basis, String status, {int group = 1}) => {
  'company_id': group,
  'company_name': 'УК $group',
  'expected_inn': '050000000$group',
  'location_id': id,
  'house_id': id + 100,
  'address': 'пр. Морской, $id',
  'basis': basis,
  'number': 'В-12',
  'gis_date': '2026-12-01',
  'gis_company_name': status == 'mismatch'
      ? 'Другая организация'
      : status == 'match'
      ? 'УК $group'
      : null,
  'gis_inn': status == 'mismatch' ? '0500000009' : null,
  'gis_ogrn': status == 'mismatch' ? '1000000000000' : null,
  'status': status,
};

class _Rights extends PermissionStateNotifier {
  _Rights(this.read, this.export, this.update, this.dataExport);
  final bool read, export, update, dataExport;
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationRead: read,
      PermissionKey.savedLocationUpdate: update,
      PermissionKey.managementCompanyRead: true,
      PermissionKey.managementCompanyExport: export,
      PermissionKey.dataExport: dataExport,
    },
  );
}

class _Locations extends Fake implements LocationService {
  @override
  Future<SavedLocationResponse> getSavedLocation(
    int id, {
    bool requireServer = false,
    bool Function()? isCurrent,
  }) async {
    expect(requireServer, isTrue);
    return SavedLocationResponse(
      id: id,
      name: 'Дом',
      latitude: 42,
      longitude: 47,
      createdAt: '2026-12-26',
    );
  }
}

class _Network extends Notifier<bool> {
  @override
  bool build() => false;
  void setOffline(bool v) => state = v;
}

final _offline = NotifierProvider<_Network, bool>(_Network.new);

Future<FakeAdapter> launch(
  WidgetTester t,
  List<RegistryData> rows, {
  bool read = true,
  bool export = true,
  bool dataExport = true,
  bool update = false,
  int width = 1024,
  RegistryMapTarget? target,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width.toDouble(), 940);
  addTearDown(t.view.reset);
  final api = FakeAdapter()
    ..on(
      'GET',
      prefix,
      (_) =>
          FakeReply(200, {'revision': 4, 'date': '2026-12-26', 'items': rows}),
    );
  final dio = fakeDio(api)..transformer = SyncTransformer();
  addTearDown(dio.close);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        isOfflineProvider.overrideWith((ref) => ref.watch(_offline)),
        permissionStateProvider.overrideWith(
          () => _Rights(read, export, update, dataExport),
        ),
        locationServiceProvider.overrideWithValue(_Locations()),
        registryMapTargetProvider.overrideWithValue(
          target ?? RegistryMapTarget(),
        ),
      ],
      child: const MaterialApp(home: RegistryGisReportScreen()),
    ),
  );
  await t.pumpAndSettle();
  return api;
}

Future<void> tap(WidgetTester t, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Объединённый дом можно найти по обоим номерам без второй строки',
    (t) async {
      final row = {
        ...house(29, bases[2], 'mismatch'),
        'address': 'Красноярская, 29',
        'merge_numbers': ['Mpp03319', 'oPE03155'],
        'merge_addresses': ['Красноярская, 29', 'мкр Оазис, Красноярская, 29'],
        'merge_source_number': 'oPE03155',
        'merge_primary_id': 30,
      };
      for (final query in ['Mpp03319', 'oPE03155', 'Оазис']) {
        final view = GisReportSelection([row], query: query);
        expect(view.shown, 1);
        expect(view.rows.single['location_id'], 29);
      }
      await launch(t, [row], update: true);
      await tap(t, find.byKey(const Key('gis-group-id-1')));
      expect(
        find.textContaining('Сверка и уточнения по записи № oPE03155'),
        findsOneWidget,
      );
      expect(find.text('Красноярская, 29'), findsOneWidget);
    },
  );

  const possible = <String, dynamic>{
    'address': 'Красноярская, 37, мкр. Оазис',
    'gis_number': 'Xyx06488',
    'location_id': 8,
    'house_id': 108,
    'company_id': 7,
    'company_name': 'УК Стандарт',
    'basis': 'license_registry',
    'registry_status': 'confirmed',
    'link_status': 'matched',
    'status': 'unchecked',
    'reason': 'В другой записи ГИС совпадает название УК.',
    'possible_gis_match': true,
    'possible_gis_name': 'ООО Стандарт',
    'possible_gis_ogrn': '1190571004800',
    'expected_ogrn': '1190571004800',
    'possible_gis_address': 'Красноярская, 37',
    'possible_gis_number': 'OBa03354',
    'possible_location_id': 9,
    'can_confirm_same_house': true,
  };
  test(
    'До подтверждения две записи не дают ложного зачёта или расхождения. CSV разделяет источники',
    () {
      final selection = GisReportSelection(
        [possible],
        status: 'possible_gis_match',
        query: 'OBa03354',
      );
      expect(selection.shown, 1);
      expect(selection.possible, 1);
      expect(selection.counts['issues'], 0);
      expect(selection.counts['match'], 0);
      expect(selection.counts['unchecked'], 1);
      expect(selection.confirmed, 1);
      expect(GisReportSelection([possible], query: '1190571004800').shown, 1);
      final csv = utf8.decode(
        registryGisCsv((rows: selection.rows, date: '2026-12-27', revision: 4)),
      );
      for (final text in [
        'Xyx06488',
        'OBa03354',
        'ООО Стандарт',
        '1190571004800',
        'Красноярская, 37',
        'УК найдена в другой записи ГИС ЖКХ',
      ]) {
        expect(csv, contains(text));
      }
      expect(csv, isNot(contains('не размещен в ГИС ЖКХ')));
    },
  );
  testWidgets(
    'Из карточки с действующей УК подтверждаем только вторую строку ГИС',
    (t) async {
      const root = '/api/v1/management-registry';
      final rows = <RegistryData>[possible];
      final api = await launch(t, rows, update: true, width: 360);
      int currentPeer = 25;
      api
        ..on(
          'GET',
          '$root/version',
          (_) => const FakeReply(200, {'revision': 4, 'date': '2026-12-27'}),
        )
        ..on(
          'GET',
          '$root/me',
          (_) => const FakeReply(200, {'can_write': false, 'actions': []}),
        )
        ..on(
          'GET',
          '$root/houses',
          (_) => FakeReply(200, {
            'revision': 4,
            'total': 1,
            'items': [
              {
                'id': 108,
                'address': possible['address'],
                'company_name': possible['company_name'],
                'status': 'confirmed',
                'basis': 'license_registry',
                'linked_location_id': currentPeer,
                'linked_gis_number': 'Xyx06488',
                'location_ids': [currentPeer],
                'can_confirm_same_house': true,
                'link_blocked_reason': 'Коды ФИАС разные.',
              },
            ],
          }),
        )
        ..on('POST', '$root/locations/9/registry-link', (_) {
          rows[0] = house(8, bases[2], 'match');
          return const FakeReply(200, {'house_id': 108, 'location_id': 9});
        });
      await tap(t, find.byKey(const Key('gis-filter-possible_gis_match')));
      await tap(t, find.text('Сравнить записи'));
      expect(find.text('Это один дом'), findsNothing);
      expect(find.textContaining('Сведения изменились'), findsOneWidget);
      expect(find.text('Снять связь'), findsNothing);
      await tap(t, find.byTooltip('Закрыть'));
      currentPeer = 8;
      await tap(t, find.text('Сравнить записи'));
      expect(
        api.requests
            .lastWhere((r) => r.uri.path == '$root/houses')
            .queryParameters['location_id'],
        9,
      );
      await tap(t, find.text('Это один дом'));
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      await tap(t, find.text('Связать дом'));
      final post = api.requests.singleWhere((r) => r.method == 'POST');
      expect(post.uri.path, '$root/locations/9/registry-link');
      expect(post.data['house_id'], 108);
      expect(post.data['confirm_same_house'], true);
      expect(
        api.calls.where((call) => call == 'GET $prefix').length,
        greaterThan(1),
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Читателю видны обе строки ГИС без кнопки подтверждения', (
    t,
  ) async {
    final api = await launch(t, [possible]);
    await tap(t, find.byKey(const Key('gis-filter-possible_gis_match')));
    expect(find.text('УК найдена в другой записи ГИС ЖКХ'), findsOneWidget);
    expect(find.textContaining('Xyx06488'), findsOneWidget);
    expect(find.textContaining('OBa03354'), findsOneWidget);
    expect(find.text('ООО Стандарт'), findsOneWidget);
    expect(
      find.text('ОГРН совпадает с реестром. Коды ФИАС разные.'),
      findsOneWidget,
    );
    expect(find.text('ОГРН 1190571004800'), findsWidgets);
    expect(
      find.text('В другой записи ГИС совпадает название УК.'),
      findsNothing,
    );
    expect(find.text('Сравнить записи'), findsNothing);
    expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
    expect(api.requests, hasLength(1));
  });
  testWidgets(
    'Отчёт не предлагает повторно проверять связь после подтверждения УК',
    (t) async {
      await launch(t, [
        {
          ...house(2, bases[2], 'match'),
          'link_status': 'matched',
          'registry_status': 'confirmed',
          'candidate_house_id': 102,
          'candidate_location_id': 77,
        },
      ], update: true);
      await tap(t, find.byKey(const Key('gis-toggle-houses')));
      expect(find.text('Изменить привязку'), findsOneWidget);
      expect(find.text('Проверить привязку'), findsNothing);
      expect(find.text('Нужно проверить привязку'), findsNothing);
      expect(find.text('Похожий адрес в реестре'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Совпадение ОГРН с проверенной карточкой не создаёт задачу или назначение',
    (t) async {
      const company = 'ООО УК "СТАНДАРТ СЕРВИС"';
      const reason = 'Та же УК подтверждена в карточке ГИС № oPE03155.';
      const rows = <RegistryData>[
        {
          'location_id': 42,
          'address': 'Махачкала, ул. Красноярская, 29',
          'gis_number': 'Mpp03319',
          'gis_source': 'export',
          'gis_company_name': company,
          'gis_ogrn': '1190571004800',
          'link_status': 'unmatched',
          'status': 'unchecked',
          'company_review': {'gis_number': 'oPE03155', 'house_id': 11},
          'reason': reason,
        },
      ];
      final view = GisReportSelection(rows);
      expect(view.shown, 1);
      expect(view.linked, 0);
      expect(view.confirmed, 0);
      expect(view.counts['match'], 0);
      expect(view.counts['unchecked'], 1);
      final csv = utf8.decode(
        registryGisCsv((rows: rows, date: '2026-12-27', revision: 6)),
      );
      expect(csv, contains('ОГРН совпадает с реестром'));
      expect(csv, contains(reason));
      expect(csv, isNot(contains('Сначала сопоставьте')));
      for (final filter in ['needs_link', 'unconfirmed', 'needs_assignment']) {
        expect(view.workCounts[filter], 0);
        expect(GisReportSelection(rows, status: filter).shown, 0);
      }
      await launch(t, rows, update: true);
      await tap(t, find.byKey(const Key('gis-toggle-houses')));
      final card = find.byKey(const Key('gis-location-42'));
      expect(
        find.descendant(of: card, matching: find.text(company)),
        findsOneWidget,
      );
      expect(find.text('ОГРН 1190571004800'), findsOneWidget);
      expect(find.text('ОГРН совпадает с реестром'), findsOneWidget);
      expect(find.text(reason), findsOneWidget);
      expect(find.text('Похожий адрес в реестре'), findsNothing);
      expect(find.text('Нужно проверить привязку'), findsNothing);
      expect(find.text('Проверить привязку'), findsNothing);
      expect(find.text('Сопоставить дом'), findsNothing);
      expect(find.textContaining('Сначала сопоставьте'), findsNothing);
      expect(find.text('По документам'), findsNothing);
      expect(find.text('Размещен в ГИС ЖКХ'), findsNothing);
      expect(find.text('УО совпадает с ГИС ЖКХ'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Отчёт отличает сопоставленный адрес без назначения от конфликта', (
    t,
  ) async {
    const reason = 'Коды ФИАС дома различаются.';
    await launch(t, [
      for (final id in [2, 3])
        {
          ...house(id, bases[2], 'unchecked'),
          'house_id': id == 2 ? null : 103,
          'company_id': null,
          'company_name': null,
          'basis': null,
          'gis_company_name': 'УК Нур Плюс',
          'link_status': id == 2 ? 'conflict' : 'manual',
          'registry_status': id == 2 ? null : 'unknown',
          'reason': id == 2
              ? reason
              : 'Адрес сопоставлен. В реестре нет действующего назначения на сегодня.',
        },
    ], update: true);
    await tap(t, find.byKey(const Key('gis-filter-needs_assignment')));
    expect(find.text('Адрес сопоставлен вручную'), findsOneWidget);
    expect(
      find.text('В реестре нет действующего назначения на сегодня.'),
      findsOneWidget,
    );
    expect(find.text('История управления'), findsOneWidget);
    expect(find.text('УК Нур Плюс'), findsWidgets);
    expect(find.text('По документам'), findsNothing);
    expect(find.textContaining('Сначала сопоставьте'), findsNothing);
    await tap(t, find.byKey(const Key('gis-filter-needs_link')));
    expect(find.text(reason), findsOneWidget);
    expect(find.text('Проверить привязку'), findsOneWidget);
    expect(find.textContaining('Сначала сопоставьте'), findsNothing);
    expect(find.text('По документам'), findsNothing);
    expect(t.takeException(), isNull);
  });

  test('Адрес, назначение УО и выгрузка ГИС проверяются независимо', () {
    final rows = [
      for (var i = 1; i <= 2114; i++)
        {
          ...house(i, bases[i % 3], 'unchecked'),
          'house_id': i <= 1124 ? i + 100 : null,
          'link_status': i <= 1124
              ? (i % 2 == 0 ? 'matched' : 'manual')
              : 'ambiguous',
          'registry_status': i <= 709
              ? 'confirmed'
              : i <= 1124
              ? ['conflict', 'unknown', 'basis_review'][i % 3]
              : null,
        },
    ];
    final view = GisReportSelection(rows);
    expect(view.total, 2114);
    expect(view.linked, 1124);
    expect(view.confirmed, 709);
    expect(view.checked, 0);
    expect(view.workCounts, {
      'needs_link': 990,
      'needs_assignment': 415,
      'unconfirmed': 1405,
    });
    for (final filter in view.workCounts.entries) {
      expect(GisReportSelection(rows, status: filter.key).shown, filter.value);
    }
    final csv = utf8.decode(
      registryGisCsv((
        rows: GisReportSelection(rows, status: 'needs_assignment').rows,
        date: '2026-12-26',
        revision: 4,
      )),
    );
    expect(csv, contains('Спорное назначение УО'));
    expect(csv, contains('Проверьте основание'));
    expect(csv, isNot(contains('Несколько похожих адресов')));
  });

  testWidgets(
    'Редактор карты открывает похожие дома и связывает из отчёта, отчёт пересчитывается',
    (t) async {
      const root = '/api/v1/management-registry';
      final rows = <RegistryData>[
        {
          ...house(2, bases[2], 'unchecked'),
          'house_id': null,
          'company_id': null,
          'company_name': null,
          'basis': null,
          'link_status': 'ambiguous',
          'registry_status': null,
          'reason': 'Найдены разные корпуса',
        },
        {
          ...house(3, bases[2], 'unchecked'),
          'link_status': 'manual',
          'registry_status': 'conflict',
        },
      ];
      final api = await launch(t, rows, update: true);
      api
        ..on(
          'GET',
          '$root/version',
          (_) => const FakeReply(200, {'revision': 4, 'date': '2026-12-26'}),
        )
        ..on(
          'GET',
          '$root/me',
          (_) => const FakeReply(200, {'can_write': false, 'actions': []}),
        )
        ..on(
          'GET',
          '$root/houses',
          (_) => const FakeReply(200, {
            'revision': 4,
            'items': [
              {
                'id': 102,
                'address': 'проспект Морской, 2',
                'match_reason': 'Совпадают улица и номер',
                'basis': 'competition',
              },
            ],
            'total': 1,
          }),
        )
        ..on('POST', '$root/locations/2/registry-link', (_) {
          rows[0] = {
            ...house(2, bases[2], 'missing'),
            'registry_status': 'confirmed',
            'link_status': 'manual',
          };
          return const FakeReply(200, {'location_id': 2});
        });
      expect(
        find.text('Адресов сопоставлено 1 · Управление подтверждено 0'),
        findsOneWidget,
      );
      await tap(t, find.byKey(const Key('gis-filter-needs_assignment')));
      expect(find.text('Проверить управление'), findsOneWidget);
      expect(find.byKey(const Key('gis-link-2')), findsNothing);
      await tap(t, find.byKey(const Key('gis-filter-needs_link')));
      expect(find.text('Найдены разные корпуса'), findsOneWidget);
      await tap(t, find.byKey(const Key('gis-link-2')));
      expect(find.textContaining('Совпадают улица и номер'), findsOneWidget);
      expect(
        api.requests
            .lastWhere((r) => r.uri.path == '$root/houses')
            .queryParameters['location_id'],
        2,
      );
      await tap(t, find.text('проспект Морской, 2'));
      await t.enterText(
        find.byType(TextFormField).last,
        'Сверены улица, номер и корпус',
      );
      await tap(t, find.text('Связать с домом'));
      final write = api.requests.singleWhere((r) => r.method == 'POST');
      expect(write.data, {
        'revision': 4,
        'reason': 'Сверены улица, номер и корпус',
        'house_id': 102,
      });
      expect(
        api.calls.where((call) => call == 'GET $prefix').length,
        greaterThan(1),
      );
      expect(
        find.text('Адресов сопоставлено 2 · Управление подтверждено 1'),
        findsOneWidget,
      );
      expect(find.text('Сопоставить дом · 0'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  test(
    'All bases use the same discrepancy rules and group by expected company',
    () {
      int id = 0;
      final rows = [
        for (final basis in bases)
          for (final status in statuses) house(++id, basis, status),
        house(++id, bases[2], 'mismatch', group: 2),
      ];
      final report = GisReportSelection(rows, status: 'issues');
      expect(report.total, 13);
      expect(report.checked, 10);
      expect(report.counts, {
        'issues': 7,
        'missing': 3,
        'mismatch': 4,
        'match': 3,
        'unchecked': 3,
      });
      expect(report.groups.map((g) => g.name), ['УК 1', 'УК 2']);
      expect(report.groups.first.total, 12);
      expect(report.groups.first.missing, 3);
      expect(report.groups.first.mismatch, 3);
      expect(report.shown, 7);
      for (final basis in bases) {
        final choice = GisReportSelection(
          rows,
          basis: basis,
          status: 'issues',
          query: '0500000001',
        );
        expect(choice.rows.map((r) => r['status']).toSet(), {
          'missing',
          'mismatch',
        });
        expect(choice.shown, 2);
      }
      expect(GisReportSelection(rows, query: 'другая организация').shown, 4);
      expect(GisReportSelection(rows, query: 'морской 13').shown, 1);
      expect(GisReportSelection(rows, status: 'unchecked').shown, 3);
    },
  );

  test(
    'Russian CSV keeps filtered addresses, dates and neutralizes spreadsheet formulas',
    () {
      final rows = [
        {
          ...house(78, bases[1], 'mismatch'),
          'company_name': '\t=BAD(1)',
          'address': 'Дом; «Тест» "А"',
          'gis_company_name': '\u200B+SUM(A1)',
          'reason': '@строка\nвторая',
          'number': '-123',
        },
        house(19, bases[0], 'match'),
      ];
      final subset = GisReportSelection(rows, status: 'issues').rows;
      final bytes = registryGisCsv((
        rows: subset,
        date: '2026-12-22',
        revision: 4,
      ));
      expect(bytes.take(3), [239, 187, 191]);
      final text = utf8.decode(bytes);
      expect(text.split('\r\n'), hasLength(3));
      for (final part in [
        "'=BAD(1)",
        "'\u200B+SUM(A1)",
        "'@строка вторая",
        "'-123",
        'Дом; «Тест» ""А""',
        'Временное управление',
        'В ГИС указана другая УК',
        '01.12.2026',
        '22.12.2026',
        '1000000000000',
      ]) {
        expect(text, contains(part));
      }
      expect(text, isNot(contains('Морской, 19')));
      expect(text, isNot(contains('не размещен в ГИС ЖКХ')));
    },
  );

  testWidgets(
    'A reader sees discrepancies with details and can open their own house on the map',
    (t) async {
      int? opened;
      final target = RegistryMapTarget()
        ..show = (h) {
          opened = h.id;
          return true;
        };
      final rows = [
        house(7, bases[0], 'missing'),
        house(8, bases[1], 'mismatch'),
        house(9, bases[2], 'match'),
      ];
      final api = await launch(t, rows, target: target);
      expect(api.calls, ['GET $prefix']);
      expect(find.text('Проверено 3 из 3 МКД'), findsOneWidget);
      expect(find.byKey(const Key('gis-export')), findsOneWidget);
      await tap(t, find.byKey(const Key('gis-filter-mismatch')));
      await tap(t, find.byKey(const Key('gis-group-id-1')));
      expect(find.text('пр. Морской, 7'), findsNothing);
      expect(find.text('пр. Морской, 8'), findsOneWidget);
      expect(find.text('Другая организация'), findsOneWidget);
      expect(find.text('В ГИС указана другая УК'), findsOneWidget);
      expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
      expect(find.text('ИНН 0500000009'), findsOneWidget);
      expect(find.text('Временное управление · № В-12'), findsOneWidget);
      expect(find.byKey(const Key('gis-link-8')), findsNothing);
      await tap(t, find.text('Открыть на карте'));
      expect(opened, 8);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Compact display, local search and manual refresh remove stale warnings',
    (t) async {
      final rows = [
        house(7, bases[0], 'missing'),
        house(8, bases[1], 'mismatch', group: 2),
      ];
      await launch(t, rows, export: false, width: 320);
      expect(find.byKey(const Key('gis-export')), findsNothing);
      await t.enterText(find.byType(TextField).first, 'УК 1');
      await t.pumpAndSettle();
      await tap(t, find.byKey(const Key('gis-group-id-1')));
      expect(find.text('пр. Морской, 7'), findsOneWidget);
      expect(
        find.text('В ГИС ЖКХ не указана управляющая организация'),
        findsOneWidget,
      );
      expect(find.text('пр. Морской, 8'), findsNothing);
      rows[0] = house(7, bases[0], 'match');
      await t.tap(find.byTooltip('Обновить сверку'));
      await t.pumpAndSettle();
      expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('No house rights means no report or export request', (t) async {
    final api = await launch(t, [house(1, bases[0], 'missing')], read: false);
    expect(api.calls, isEmpty);
    expect(find.byKey(const Key('gis-export')), findsNothing);
    expect(find.textContaining('Нужны права'), findsOneWidget);
  });

  testWidgets(
    'Пропущенное событие ГИС восстанавливается после подключения без смены версии',
    (t) async {
      final api = await launch(t, [house(1, bases[0], 'missing')]);
      final scope = ProviderScope.containerOf(
        t.element(find.byType(RegistryGisReportScreen)),
      );
      final network = scope.read(_offline.notifier);
      expect(find.text('Расхождения с ГИС ЖКХ 1'), findsOneWidget);
      network.setOffline(true);
      await t.pumpAndSettle();
      expect(find.textContaining('Нет связи.'), findsOneWidget);
      expect(find.byKey(const Key('gis-export')), findsNothing);
      final requests = api.requests.length;
      await t.pump(const Duration(minutes: 6));
      expect(api.requests, hasLength(requests));
      api.on(
        'GET',
        prefix,
        (_) => FakeReply(200, {
          'revision': 4,
          'date': '2026-12-26',
          'items': [house(1, bases[0], 'match')],
        }),
      );
      network.setOffline(false);
      await t.pumpAndSettle();
      expect(api.requests, hasLength(requests + 1));
      expect(find.textContaining('Нет связи.'), findsNothing);
      expect(find.text('Расхождения с ГИС ЖКХ 1'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('gis-filter-match')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      api.on(
        'GET',
        prefix,
        (_) => FakeReply(200, {
          'revision': 4,
          'date': '2026-12-26',
          'items': [house(1, bases[0], 'mismatch')],
        }),
      );
      await t.pump(const Duration(minutes: 5));
      await t.pumpAndSettle();
      expect(api.requests, hasLength(requests + 2));
      expect(find.text('Другая УО 1'), findsOneWidget);
    },
  );

  testWidgets('Экспорт ГИС требует отдельного права на выгрузку данных', (
    t,
  ) async {
    await launch(t, [house(1, bases[0], 'missing')], dataExport: false);
    expect(find.byKey(const Key('gis-export')), findsNothing);
  });
}
