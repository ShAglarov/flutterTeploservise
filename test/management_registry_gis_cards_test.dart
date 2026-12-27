import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/gis_report_screen.dart';
import 'package:teploservice_flutter/management_registry/house_management.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';
import 'registry_map_test.dart' show house;

const _flag = 'не размещен в ГИС ЖКХ';
const _gis = 'УК «Мир»';
const _expected = 'УК «Берег»';
const _report = 'Сверка по всем домам';

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.managementCompanyRead: true,
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: true,
    },
  );
}

Future<RegistryMapSnapshot> _card(
  WidgetTester t,
  RegistryData gis, {
  bool linked = true,
  bool assigned = true,
  String basis = 'competition',
  bool offline = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(320, 680);
  addTearDown(t.view.reset);
  final snapshot = RegistryMapSnapshot({
    'date': '2026-12-27',
    'revision': 7,
    'items': [
      {
        'location_id': house.id,
        if (linked) 'id': 11,
        if (assigned) ...{
          'company_id': 3,
          'company_name': _expected,
          'basis': basis,
        },
        'gis': gis,
      },
    ],
  });
  await t.pumpWidget(
    ProviderScope(
      key: ObjectKey(snapshot),
      overrides: [
        permissionStateProvider.overrideWith(_Permissions.new),
        registryMapProvider.overrideWithValue(snapshot),
        registryAccessProvider.overrideWith(
          (ref) async => RegistryAccess.fromJson({}),
        ),
        isOfflineProvider.overrideWithValue(offline),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(1.35)),
            child: SingleChildScrollView(child: HouseManagement(house)),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
  return snapshot;
}

void main() {
  testWidgets('ТСН из ГИС не требует лицензии или обязательной привязки', (
    t,
  ) async {
    const association = 'ТСН «Мир»';
    const reason =
        'Для ТСЖ, ТСН и кооперативов связь с реестром лицензий не требуется.';
    final snapshot = await _card(
      t,
      {
        'status': 'unchecked',
        'gis_source': 'export',
        'gis_company_name': association,
        'gis_only_association': true,
        'gis_imported_on': '2026-12-21',
        'reason': reason,
      },
      linked: false,
      assigned: false,
    );
    expect(find.text('По выгрузке ГИС ЖКХ'), findsOneWidget);
    expect(find.text(association), findsOneWidget);
    expect(find.text('Загружено 21.12.2026'), findsOneWidget);
    expect(find.text('Дата выгрузки не указана'), findsNothing);
    expect(find.text(reason), findsOneWidget);
    expect(find.textContaining('Объекты жилищного фонда'), findsOneWidget);
    expect(find.text('Связать с домом'), findsNothing);
    expect(find.textContaining('не подтверждено'), findsNothing);
    expect(find.text('Сверка не выполнена'), findsNothing);
    expect(find.text(_flag), findsNothing);
    expect(snapshot.discrepancy(house.id), isFalse);
    expect(snapshot.company(house), isNull);
  });

  testWidgets('Решение собственников участвует в обычной сверке', (t) async {
    await _card(t, {
      'status': 'match',
      'gis_company_name': _expected,
    }, basis: 'association');
    expect(find.text('Решение собственников'), findsOneWidget);
    expect(find.text('Размещен в ГИС ЖКХ'), findsOneWidget);
    expect(find.text('По выгрузке ГИС ЖКХ'), findsNothing);
  });

  testWidgets(
    'На карте без назначения видна УО из ГИС с источником и подсказкой для привязки',
    (t) async {
      for (final linked in [false, true]) {
        final snapshot = await _card(
          t,
          {
            'status': 'unchecked',
            'gis_source': 'legacy',
            'gis_company_name': _gis,
            'gis_imported_on': '2026-12-24',
            'reason': linked
                ? 'Нет действующего документа'
                : 'Адрес не сопоставлен',
          },
          linked: linked,
          assigned: false,
        );
        expect(find.text('По выгрузке ГИС ЖКХ'), findsOneWidget);
        expect(find.text(_gis), findsOneWidget);
        expect(find.text('Не указана'), findsNothing);
        expect(find.text(_flag), findsNothing);
        expect(find.text('Размещен в ГИС ЖКХ'), findsNothing);
        expect(
          find.text('Архивная выгрузка вашей организации'),
          findsOneWidget,
        );
        expect(find.text('Загружено 24.12.2026'), findsOneWidget);
        expect(
          find.textContaining('Управление по документам не подтверждено'),
          findsOneWidget,
        );
        expect(
          find.text('Связать с домом'),
          linked ? findsNothing : findsOneWidget,
        );
        expect(snapshot.company(house), isNull);
        expect(
          registryCompanyLabel(house, snapshot),
          '$_gis · по выгрузке ГИС ЖКХ',
        );
      }
    },
  );

  testWidgets(
    'Назначенная УК приоритетна, причины отсутствия размещения не смешиваются',
    (t) async {
      for (final entry in {
        'absent': 'Дома нет в выгрузке',
        'missing': 'Дом есть в выгрузке',
        'mismatch': 'отличается от указанной',
        'match': 'Размещен в ГИС ЖКХ',
        'unchecked': 'Адрес сопоставлен неоднозначно',
      }.entries) {
        final snapshot = await _card(t, {
          'status': entry.key,
          'gis_date': '2026-12-08',
          if (entry.key == 'mismatch') 'gis_company_name': _gis,
          if (entry.key == 'match') 'gis_company_name': _expected,
          if (entry.key == 'unchecked') 'reason': entry.value,
        });
        expect(find.text('Конкурс'), findsOneWidget);
        expect(find.text(_expected), findsOneWidget);
        expect(find.text('По выгрузке ГИС ЖКХ'), findsNothing);
        expect(registryCompanyLabel(house, snapshot), _expected);
        expect(find.textContaining(entry.value), findsOneWidget);
        expect(find.text('Выгрузка на 08.12.2026'), findsOneWidget);
        if (entry.key == 'mismatch') {
          expect(find.text('УО в ГИС ЖКХ — $_gis'), findsOneWidget);
        }
        final issue = !{'match', 'unchecked'}.contains(entry.key);
        expect(snapshot.discrepancy(house.id), issue);
        expect(find.text(_flag), issue ? findsOneWidget : findsNothing);
      }
    },
  );

  testWidgets(
    'Карточка реестра без местного объекта показывает результат в начале и открывает отчёт',
    (t) async {
      const row = {
        'house_id': 11,
        'status': 'absent',
        'address': 'Дербент, Лазурная, 14',
        'gis_imported_on': '2026-12-22',
        'reason': 'Этот адрес отсутствует в выгрузке по Дербенту.',
      };
      final api = fixture.fixture()
        ..on(
          'GET',
          '${fixture.prefix}/houses/11',
          (_) => FakeReply(200, {
            ...fixture.house,
            'location_ids': [],
            'gis': [row],
          }),
        )
        ..on(
          'GET',
          '${fixture.prefix}/gis-report',
          (_) => const FakeReply(200, {
            'revision': 8,
            'date': '2026-12-26',
            'items': [],
          }),
        );
      await fixture.mount(t, api, width: 360, houseId: 11);
      expect(find.text(_flag).hitTestable(), findsOneWidget);
      expect(find.text(row['reason'] as String), findsOneWidget);
      expect(find.text('Загружено 22.12.2026'), findsOneWidget);
      expect(find.text('УО по документам'), findsOneWidget);
      expect(find.text('Открыть на моей карте'), findsNothing);
      expect(find.text('Мой объект'), findsNothing);
      await fixture.tap(t, _report);
      expect(find.byType(RegistryGisReportScreen), findsOneWidget);
      expect(
        api.requests.where((r) => r.uri.path.endsWith('/gis-report')),
        hasLength(1),
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Без права чтения карты региональная карточка не раскрывает выгрузку',
    (t) async {
      await fixture.mount(t, fixture.fixture(), houseId: 11, readHouses: false);
      expect(find.text(_flag), findsNothing);
      expect(find.text(_report), findsNothing);
      expect(find.text('Другая УК'), findsNothing);
    },
  );

  testWidgets('В офлайне сверка читается без перехода к сетевому отчёту', (
    t,
  ) async {
    await _card(t, {'status': 'match'}, offline: true);
    expect(find.text('Размещен в ГИС ЖКХ'), findsOneWidget);
    expect(find.text(_report), findsNothing);
  });
}
