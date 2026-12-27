import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/gis_report_screen.dart';
import 'package:teploservice_flutter/management_registry/house_management.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/management_registry/registry_map_filter.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';
import 'registry_map_test.dart' show expandHouseManagement, house;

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
  String? note,
  String basis = 'competition',
  bool offline = false,
  bool expand = true,
  Widget? management,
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
        'note': ?note,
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
            child: SingleChildScrollView(
              child: management ?? HouseManagement(house),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  if (expand) await expandHouseManagement(t);
  expect(t.takeException(), isNull);
  return snapshot;
}

void main() {
  testWidgets('Сверка остаётся открытой только для текущего дома', (t) async {
    final selected = ValueNotifier(house);
    addTearDown(selected.dispose);
    await _card(
      t,
      {'status': 'match'},
      management: ValueListenableBuilder(
        valueListenable: selected,
        builder: (_, location, _) => HouseManagement(location),
      ),
    );
    expect(find.text('УО совпадает с ГИС ЖКХ'), findsOneWidget);
    selected.value = SavedLocationResponse.fromJson({
      ...house.toJson(),
      'name': 'Мира, 19а',
    });
    await t.pumpAndSettle();
    expect(find.text('УО совпадает с ГИС ЖКХ'), findsOneWidget);
    selected.value = SavedLocationResponse.fromJson({
      ...house.toJson(),
      'id': house.id + 1,
    });
    await t.pumpAndSettle();
    expect(find.byTooltip('Показать подробности управления'), findsOneWidget);
    expect(find.text('Связать с домом'), findsNothing);
    await expandHouseManagement(t);
    expect(find.text('Связать с домом'), findsOneWidget);
  });

  testWidgets('В форме редактирования действия видны сразу', (t) async {
    await _card(
      t,
      {'status': 'match'},
      expand: false,
      management: HouseManagement(house, collapsible: false),
    );
    expect(find.byKey(const Key('house-management-toggle')), findsNothing);
    expect(find.text('УО совпадает с ГИС ЖКХ'), findsOneWidget);
    expect(find.text('Изменить привязку'), findsOneWidget);
  });

  testWidgets(
    'УК в другой записи ГИС видна на карте и в реестре до подтверждения',
    (t) async {
      final row = {
        'address': house.name,
        'location_id': house.id,
        'house_id': 11,
        'status': 'unchecked',
        'link_status': 'matched',
        'registry_status': 'confirmed',
        'possible_gis_match': true,
        'gis_number': 'Xyx06488',
        'possible_gis_number': 'OBa03354',
        'possible_gis_name': _gis,
        'possible_gis_address': 'ул. Мира, 19',
        'possible_location_id': 43,
        'can_confirm_same_house': true,
        'reason': 'Проверьте запись без микрорайона.',
      };
      final snapshot = await _card(t, row);
      expect(snapshot.discrepancy(house.id), isFalse);
      expect(snapshot.company(house), _expected);
      expect(find.text('УК найдена в другой записи ГИС ЖКХ'), findsOneWidget);
      expect(find.text(_gis), findsOneWidget);
      expect(find.text('Сравнить записи'), findsOneWidget);
      expect(find.text('Проверить привязку'), findsNothing);
      expect(find.text(_flag), findsNothing);
      await _card(t, row, offline: true);
      expect(find.text('Сравнить записи'), findsNothing);
      final api = fixture.fixture()
        ..on(
          'GET',
          '${fixture.prefix}/houses/11',
          (_) => FakeReply(200, {
            ...fixture.house,
            'gis': [row],
          }),
        );
      await fixture.mount(t, api, width: 360, houseId: 11);
      expect(find.text('УК найдена в другой записи ГИС ЖКХ'), findsOneWidget);
      expect(find.textContaining('OBa03354'), findsOneWidget);
      expect(find.textContaining('Xyx06488'), findsOneWidget);
      expect(find.text(_flag), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  const observation = {
    'gis_source': 'export',
    'gis_company_name': _gis,
    'status': 'gis_unconfirmed',
    'registry_status': 'unknown',
    'link_status': 'matched',
    'reason':
        'Запись в реестре лицензий завершена с 12.02.2026. Нет назначения по лицензии, конкурсу или временному управлению.',
  };
  testWidgets(
    'На карте УК из ГИС после исключения видна отдельно от действующих назначений',
    (t) async {
      final snapshot = await _card(
        t,
        observation,
        assigned: false,
        note: 'Текущее управление не подтверждено.',
      );
      expect(find.text('По выгрузке ГИС ЖКХ'), findsOneWidget);
      expect(find.text(_gis), findsOneWidget);
      expect(
        find.text('В ГИС указана УК без действующего основания'),
        findsOneWidget,
      );
      expect(find.text(observation['reason']!), findsOneWidget);
      expect(find.text('Адрес сопоставлен'), findsOneWidget);
      expect(find.text('Текущее управление не подтверждено.'), findsNothing);
      expect(find.text('Связать с домом'), findsNothing);
      expect(find.text(_flag), findsNothing);
      expect(snapshot.company(house), isNull);
      expect(snapshot.discrepancy(house.id), isFalse);
      expect(snapshot.gisUnconfirmed(house.id), isTrue);
      expect(
        registryCompanyLabel(house, snapshot),
        contains('$_gis · по ГИС ЖКХ, в реестре нет действующего основания'),
      );
      expect(
        const RegistryPointFilter(
          gisUnconfirmed: true,
        ).accepts(house.id, snapshot),
        isTrue,
      );
      expect(
        const RegistryPointFilter(
          discrepancies: true,
        ).accepts(house.id, snapshot),
        isFalse,
      );
    },
  );

  testWidgets(
    'Карточка реестра показывает УК только как сведения ГИС после исключения',
    (t) async {
      final api = fixture.fixture()
        ..on(
          'GET',
          '${fixture.prefix}/houses/11',
          (_) => FakeReply(200, {
            ...fixture.house,
            'company_id': null,
            'company_name': null,
            'basis': null,
            'status': 'unknown',
            'in_registry': false,
            'gis': [observation],
          }),
        );
      await fixture.mount(t, api, width: 360, houseId: 11);
      expect(find.text(gisUnconfirmedLabel), findsOneWidget);
      expect(find.text(observation['reason']!), findsOneWidget);
      expect(find.text('УО в ГИС ЖКХ'), findsOneWidget);
      expect(find.text('УО по документам'), findsNothing);
      expect(find.text(_flag), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Сопоставленный дом без назначения сохраняет УО из ГИС', (
    t,
  ) async {
    final snapshot = await _card(
      t,
      {
        'status': 'unchecked',
        'gis_source': 'export',
        'gis_company_name': _gis,
        'link_status': 'matched',
        'registry_status': 'unknown',
        'reason':
            'Адрес сопоставлен. В реестре нет действующего назначения на сегодня.',
      },
      assigned: false,
      note:
          'Запись в реестре лицензий завершена с 01.01.2026. Текущее управление не подтверждено.',
    );
    expect(
      find.text('Запись в реестре лицензий завершена с 01.01.2026.'),
      findsOneWidget,
    );
    expect(find.text('По выгрузке ГИС ЖКХ'), findsOneWidget);
    expect(find.text(_gis), findsOneWidget);
    expect(find.text('Адрес сопоставлен'), findsOneWidget);
    expect(
      find.text('В реестре нет действующего назначения на сегодня.'),
      findsOneWidget,
    );
    expect(find.textContaining('не подтверждено'), findsNothing);
    expect(find.text('Связать с домом'), findsNothing);
    expect(find.text(_flag), findsNothing);
    expect(snapshot.discrepancy(house.id), isFalse);
  });

  testWidgets('Сопоставление сохраняет сведения о будущем назначении', (
    t,
  ) async {
    const reason =
        'На сегодня нет действующего назначения. В реестре есть будущий период';
    await _card(t, {
      'status': 'unchecked',
      'link_status': 'manual',
      'registry_status': 'unknown',
      'reason': reason,
    }, assigned: false);
    expect(find.text('Адрес сопоставлен вручную'), findsOneWidget);
    expect(find.text(reason), findsOneWidget);
    expect(find.text(_flag), findsNothing);
  });

  testWidgets(
    'После ручного подтверждения двух карточек доступна отмена связи',
    (t) async {
      await _card(t, {
        'status': 'unchecked',
        'registry_status': 'confirmed',
        'link_status': 'manual',
        'same_house_confirmed': true,
        'candidate_gis_number': 'Xyx06488',
        'candidate_location_id': 77,
      });
      expect(find.text('Две карточки одного дома'), findsOneWidget);
      expect(
        find.textContaining('Вторая карточка · ГИС № Xyx06488'),
        findsOneWidget,
      );
      expect(find.text('Проверить или снять связь'), findsOneWidget);
      expect(find.text('Похожий адрес в реестре'), findsNothing);
      expect(find.text(_expected), findsOneWidget);
      expect(find.text(_flag), findsNothing);
    },
  );

  testWidgets(
    'При совпадении УК другая карточка показывает источник сведений ГИС',
    (t) async {
      const reason =
          'Две карточки одного дома. УК указана в записи ГИС № Xyx06488.';
      await _card(t, {
        'status': 'match',
        'gis_company_name': _expected,
        'registry_status': 'confirmed',
        'link_status': 'matched',
        'reason': reason,
      });
      expect(find.text(reason), findsOneWidget);
      expect(find.text('Проверить или снять связь'), findsNothing);
      expect(find.text(_flag), findsNothing);
    },
  );

  testWidgets(
    'Карта не предлагает повторную проверку подтверждённого дома и УК',
    (t) async {
      await _card(t, {
        'location_id': house.id,
        'house_id': 11,
        'link_status': 'matched',
        'registry_status': 'confirmed',
        'status': 'match',
        'gis_company_name': _expected,
        'candidate_house_id': 11,
        'candidate_location_id': 77,
      });
      expect(find.text('УО совпадает с ГИС ЖКХ'), findsOneWidget);
      expect(find.text('Изменить привязку'), findsOneWidget);
      expect(find.text('Проверить привязку'), findsNothing);
      expect(find.text('Нужно проверить привязку'), findsNothing);
      expect(find.text('Похожий адрес в реестре'), findsNothing);
      expect(find.textContaining('назначение не подтверждено'), findsNothing);
    },
  );

  testWidgets(
    'Карта показывает совпадение ОГРН без переноса назначения с другой карточки',
    (t) async {
      const reason = 'Та же УК подтверждена в карточке ГИС № oPE03155.';
      const company = 'ООО УК "СТАНДАРТ СЕРВИС"';
      final snapshot = await _card(
        t,
        {
          'location_id': house.id,
          'gis_number': 'Mpp03319',
          'gis_source': 'export',
          'gis_company_name': company,
          'gis_ogrn': '1190571004800',
          'link_status': 'unmatched',
          'status': 'unchecked',
          'company_review': {'gis_number': 'oPE03155', 'house_id': 11},
          'reason': reason,
        },
        linked: false,
        assigned: false,
      );
      expect(snapshot.company(house), isNull);
      expect(snapshot.gisCompanyFallback(house), company);
      expect(snapshot.gisUnconfirmed(house.id), isFalse);
      expect(find.text('ОГРН совпадает с реестром'), findsOneWidget);
      expect(find.text(reason), findsOneWidget);
      expect(find.text(company), findsOneWidget);
      expect(find.text('ОГРН в ГИС ЖКХ — 1190571004800'), findsOneWidget);
      expect(find.text('Открыть дом в реестре'), findsOneWidget);
      expect(find.text('Настройки связи'), findsOneWidget);
      expect(find.text('Уточнить УК в ГИС'), findsNothing);
      expect(find.text('Похожий адрес в реестре'), findsNothing);
      expect(find.text('Нужно проверить привязку'), findsNothing);
      expect(find.text('Проверить привязку'), findsNothing);
      expect(find.text('Связать с домом'), findsNothing);
      expect(find.textContaining('не подтверждено'), findsNothing);
      expect(find.text('Размещен в ГИС ЖКХ'), findsNothing);
      expect(find.text('УО совпадает с ГИС ЖКХ'), findsNothing);
    },
  );

  testWidgets('Стрелка раскрывает и скрывает сверку и действия по дому', (
    t,
  ) async {
    const reason = 'Коды ФИАС дома различаются.';
    await _card(
      t,
      {
        'status': 'unchecked',
        'gis_source': 'export',
        'gis_company_name': _gis,
        'gis_placement': 'placed',
        'gis_placement_source': 'export',
        'gis_ogrn': '1190571004800',
        'link_status': 'conflict',
        'reason': reason,
        'candidate_house_id': 11,
        'candidate_location_id': 77,
        'candidate_company_name': _expected,
        'candidate_address': 'мкр. Оазис, ул. Красноярская, 37',
        'candidate_gis_number': 'Xyx06488',
        'candidate_basis': 'license_registry',
        'candidate_number': '05-777',
      },
      linked: false,
      assigned: false,
      expand: false,
    );
    void expectSummary() {
      expect(find.text(_gis), findsOneWidget);
      expect(find.byTooltip('Скопировать название УК'), findsOneWidget);
      expect(find.text('Дом размещён в ГИС ЖКХ'), findsOneWidget);
      expect(find.byTooltip('Показать подробности управления'), findsOneWidget);
      expect(find.text('Нужно проверить привязку'), findsNothing);
      expect(find.text(reason), findsNothing);
      expect(find.text('Похожий адрес в реестре'), findsNothing);
      expect(find.textContaining('1190571004800'), findsNothing);
      expect(find.text('Уточнить УК в ГИС'), findsNothing);
      expect(find.text(_report), findsNothing);
      expect(find.text('Проверить привязку'), findsNothing);
      expect(find.text('Открыть реестр'), findsNothing);
    }

    expectSummary();
    final size = t.getSize(find.byType(HouseManagement));
    await expandHouseManagement(t);
    expect(find.text('Нужно проверить привязку'), findsOneWidget);
    expect(find.textContaining('1190571004800'), findsOneWidget);
    expect(find.text('Уточнить УК в ГИС'), findsOneWidget);
    expect(find.text(_report), findsOneWidget);
    expect(find.text('Открыть реестр'), findsOneWidget);
    expect(find.text(reason), findsOneWidget);
    expect(find.text(_gis), findsOneWidget);
    expect(find.text('Проверить привязку'), findsOneWidget);
    expect(find.text('Похожий адрес в реестре'), findsOneWidget);
    expect(find.text('По этому адресу управляет $_expected'), findsOneWidget);
    expect(find.text('Лицензия № 05-777'), findsOneWidget);
    expect(find.text('Открыть дом в реестре'), findsOneWidget);
    expect(find.text('ГИС № Xyx06488'), findsOneWidget);
    expect(find.text('Назначить УО'), findsNothing);
    expect(find.text('Связать с домом'), findsNothing);
    expect(find.textContaining('Свяжите дом'), findsNothing);
    expect(find.text(_flag), findsNothing);
    await t.tap(find.byTooltip('Скрыть подробности управления'));
    await t.pumpAndSettle();
    expectSummary();
    expect(t.getSize(find.byType(HouseManagement)), size);
    expect(t.takeException(), isNull);
  });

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
        expect(
          find.text(_flag),
          entry.key == 'absent' ? findsOneWidget : findsNothing,
        );
        if (issue) {
          expect(
            find.text(snapshot.discrepancyLabel(house.id)!),
            findsOneWidget,
          );
        }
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

  testWidgets(
    'На карте спорный адрес не становится назначением, вторая запись показывает источник',
    (t) async {
      const note =
          'В записи № Mpp03319 есть УК «Юг». Кадастровые номера различаются.';
      const row = <String, dynamic>{
        'status': 'missing',
        'gis_missing': true,
        'gis_source': 'export',
        'gis_number': 'oPE03155',
        'other_record_kind': 'candidate',
        'other_record_note': note,
      };
      final pending = await _card(t, row);
      expect(pending.discrepancyLabel(house.id), isNull);
      expect(find.text(pending.gisRecordLabel(house.id)!), findsOneWidget);
      expect(find.text(note), findsOneWidget);
      expect(find.text('В ГИС не указана УК'), findsNothing);
      final identified = await _card(t, {
        ...row,
        'status': 'match',
        'gis_company_name': _expected,
        'other_record_kind': 'identified',
        'other_record_note': 'Использована УК из записи № Mpp03319.',
      });
      expect(identified.discrepancy(house.id), isFalse);
      expect(find.text('УК найдена во второй записи дома'), findsOneWidget);
      expect(find.textContaining('Mpp03319'), findsOneWidget);
    },
  );
}
