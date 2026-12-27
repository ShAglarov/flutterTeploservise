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
import 'package:teploservice_flutter/widgets/house_detail/house_info_card.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';
import 'registry_map_test.dart' show expandHouseManagement;

const prefix = fixture.prefix;
const assign = 'Назначить УО',
    add = 'Добавить УО',
    choose = 'Выбрать УО по названию или ИНН';
const address = 'Дербент, ул. Учебная, 34';
const house = {
  'id': 11,
  'territory': 'Дербент',
  'address': address,
  'status': 'unknown',
  'revision': 8,
};
const newCompany = {
  'id': 23,
  'name': 'Новая УО',
  'inn': '0000000000',
  'revision': 9,
};
const note = 'Местная заметка';

class _Permissions extends PermissionStateNotifier {
  _Permissions(this.link);
  final bool link;
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.managementCompanyRead: true,
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: link,
    },
  );
}

Future<void> tap(WidgetTester t, String label) => fixture.tap(t, label);

Future<FakeAdapter> card(
  WidgetTester t, {
  bool linked = true,
  bool update = false,
  List<String> roles = const ['admin', 'publish', 'details'],
  List<String> areas = const [],
  String status = 'unknown',
  bool cached = false,
  double width = 380,
  RegistryData assignment = const {},
}) async {
  final location = SavedLocationResponse.fromJson({
    'id': 5,
    'name': 'Моё название',
    'latitude': 0.0,
    'longitude': 0.0,
    'gis_house_kind': 'MKD',
    'created_at': '2026-03-01T10:00:00Z',
    'additional_data': {'notes': note},
  });
  final item = {...house, 'status': status, ...assignment};
  final snapshot = RegistryMapSnapshot({
    'date': '2026-12-26',
    'revision': 8,
    'items': [
      if (linked) {...item, 'location_id': 5},
    ],
  }, cached: cached);
  int revision = 8;
  final api = fixture.fixture(roles: roles, areas: areas)
    ..on(
      'GET',
      '$prefix/version',
      (_) => FakeReply(200, {'revision': revision}),
    )
    ..on('GET', '$prefix/houses', (_) => FakeReply(200, fixture.page(item)))
    ..on(
      'GET',
      '$prefix/houses/11',
      (_) => FakeReply(200, {...item, 'revision': revision}),
    )
    ..on(
      'POST',
      '$prefix/locations/5/registry-link',
      (_) => const FakeReply(200, {'location_id': 5}),
    )
    ..on('POST', '$prefix/organizations', (_) {
      revision = 9;
      return const FakeReply(200, newCompany);
    })
    ..on('POST', '$prefix/houses/11/decisions', (r) {
      final preview = r.data['preview'] == true;
      if (!preview) revision++;
      return FakeReply(200, {
        ...item,
        ...r.data,
        'revision': revision,
        'preview': preview,
        'company_name': 'Новая УО',
      });
    });
  final dio = fakeDio(api);
  addTearDown(dio.close);
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, width < 500 ? 714 : 840);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        registryMapProvider.overrideWithValue(snapshot),
        permissionStateProvider.overrideWith(() => _Permissions(update)),
        dioProvider.overrideWithValue(dio),
        isOfflineProvider.overrideWithValue(false),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HouseInfoCard(
              location: location,
              management: HouseManagement(location),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(find.text(note), findsOneWidget);
  await expandHouseManagement(t);
  return api;
}

Future<void> fillCompany(WidgetTester t) async {
  final form = find.descendant(
    of: find.byType(AlertDialog).last,
    matching: find.byType(TextFormField),
  );
  await t.enterText(form.first, 'Новая УО');
  await t.enterText(form.at(1), '0000000000');
  await t.enterText(form.last, 'УО проверена по ИНН');
  await tap(t, 'Проверить');
}

void main() {
  const order = {
    'company_id': 7,
    'company_name': 'Учебная УК',
    'status': 'confirmed',
    'basis': 'temporary_order',
    'issuer': 'Администрация города',
    'source': 'admin',
    'number': 'В-12',
    'document_date': '2024-03-10',
    'start': '2024-03-17',
    'end': null,
    'contract_end': '2024-03-22',
    'auto_renew': true,
    'prolonged': true,
    'fact_key': 'one',
    'can_correct': true,
  };
  const current = {
    ...order,
    'history': [order],
  };
  const term = 'Срок по постановлению включительно · 21.03.2024';
  testWidgets('Оператор ГЖИ выбирает протокол собственников без лицензии', (
    t,
  ) async {
    final api = await card(t, roles: ['gji', 'publish']);
    await tap(t, assign);
    await tap(t, 'Реестр лицензий');
    await tap(t, 'ТСЖ, ТСН или кооператив');
    expect(find.text('Номер лицензии'), findsNothing);
    expect(find.text('Номер протокола'), findsOneWidget);
    expect(find.text('Общее собрание собственников'), findsOneWidget);
    expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'Временное управление продолжается на карте, в реестре и в истории после срока акта',
    (t) async {
      await card(t, assignment: current, width: 320);
      expect(find.textContaining('до 21.03.2024 включительно'), findsOneWidget);
      expect(
        find.textContaining('пролонгировано до явного прекращения'),
        findsOneWidget,
      );
      await tap(t, 'Основание и история');
      expect(find.text('Пролонгировано'), findsOneWidget);
      expect(
        find.textContaining('пролонгировано до явного прекращения'),
        findsWidgets,
      );
      await tap(t, 'Изменить управление');
      await tap(t, 'Назначить управление');
      await tap(t, 'Сменить УО');
      expect(
        find.textContaining('Временное управление продолжается'),
        findsOneWidget,
      );
      expect(find.text('Оформить прекращение'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('В карточке один срок постановления и одна отметка продления', (
    t,
  ) async {
    await card(
      t,
      width: 320,
      assignment: {
        ...current,
        'note':
            'Учебная УК. Срок по постановлению до 21.03.2024 включительно. '
            'Временное управление продлено до выбора собственниками иного способа управления.',
      },
    );
    expect(find.textContaining('21.03.2024'), findsOneWidget);
    expect(
      find.textContaining('Временное управление продлено'),
      findsOneWidget,
    );
    expect(find.text(note), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  for (final extend in [true, false]) {
    testWidgets(
      'Продлённое управление использует срок документа для ${extend ? 'продления' : 'исправления'}',
      (t) async {
        final api = await card(t, assignment: current, width: 1200);
        await tap(t, 'Изменить управление');
        await tap(t, 'Назначить управление');
        await tap(t, extend ? 'Продлить' : 'Исправить ошибку');
        expect(find.text(term), findsOneWidget);
        expect(
          find.textContaining('управление продлевается автоматически'),
          findsOneWidget,
        );
        await t.enterText(
          find.byType(TextFormField).last,
          'Срок по постановлению подтверждён',
        );
        if (extend) {
          await tap(t, 'Проверить');
          expect(find.text('Укажите более поздний срок.'), findsOneWidget);
          expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
          await tap(t, term);
          await tap(t, '28');
          await tap(t, 'OK');
        } else {
          await t.enterText(find.byType(TextFormField).first, 'В-12а');
        }
        await tap(t, 'Проверить');
        final body = api.requests.singleWhere((r) => r.method == 'POST').data;
        expect(body['action'], extend ? 'extend' : 'correct');
        expect(body['target_key'], 'one');
        expect(body['preview'], isTrue);
        expect(body['end'], extend ? '2024-03-29' : '2024-03-22');
        expect(body['number'], extend ? 'В-12' : 'В-12а');
        for (final k in ['contract_end', 'prolonged', 'auto_renew']) {
          expect(body.containsKey(k), isFalse);
        }
      },
    );
  }
  testWidgets(
    'Прекращение возможно позже срока постановления и сохраняет действительную дату',
    (t) async {
      final api = await card(t, assignment: current, width: 1200);
      final today = DateTime.now()
          .toUtc()
          .add(const Duration(hours: 3))
          .toIso8601String()
          .substring(0, 10);
      final closed = {
        ...order,
        'auto_renew': false,
        'prolonged': false,
        'end': today,
        'termination': {
          'number': 'В-15',
          'issuer': 'Администрация',
          'document_date': today,
        },
      };
      api.on('POST', '$prefix/houses/11/decisions', (r) {
        final preview = r.data['preview'] == true;
        final result = {
          ...house,
          'history': [closed],
          'revision': preview ? 8 : 9,
          'preview': preview,
        };
        if (!preview) {
          api.on('GET', '$prefix/houses/11', (_) => FakeReply(200, result));
        }
        return FakeReply(200, result);
      });
      await tap(t, 'Изменить управление');
      await tap(t, 'Назначить управление');
      await tap(t, 'Завершить управление');
      expect(
        find.textContaining('позже срока по постановлению'),
        findsOneWidget,
      );
      await t.enterText(find.byType(TextFormField).first, 'В-15');
      await t.enterText(find.byType(TextFormField).at(1), 'Администрация');
      await t.enterText(
        find.byType(TextFormField).last,
        'Основание прекращено',
      );
      await tap(t, 'Дата акта о прекращении');
      await tap(t, 'OK');
      await tap(t, 'Первый день без управления');
      await tap(t, 'OK');
      await tap(t, 'Проверить');
      await tap(t, 'Опубликовать прекращение');
      final result = api.requests.lastWhere((r) => r.method == 'POST').data;
      expect(result['start'], today);
      expect(result['action'], 'terminate');
      expect(result['target_key'], 'one');
      expect(result.containsKey('end'), false);
      expect(find.text('Пролонгировано'), findsNothing);
      expect(find.text('Срок по постановлению'), findsOneWidget);
      expect(find.text('21.03.2024'), findsOneWidget);
      expect(find.textContaining('№ В-15'), findsWidgets);
    },
  );
  testWidgets(
    'Из карточки МКД оператор создаёт УО, затем отдельно назначает по конкурсу без правки карты',
    (t) async {
      final api = await card(t, width: 320);
      final writes = api.requests.where((r) => r.method == 'POST');
      await tap(t, assign);
      expect(find.text('По результатам конкурса'), findsOneWidget);
      await tap(t, choose);
      await tap(t, add);
      expect(find.textContaining('УО появится в общем'), findsOneWidget);
      await fillCompany(t);
      expect(writes, isEmpty);
      await tap(t, 'Подтвердить');
      expect(writes.single.uri.path, '$prefix/organizations');
      expect(writes.single.data, {
        'name': 'Новая УО',
        'inn': '0000000000',
        'reason': 'УО проверена по ИНН',
        'revision': 8,
        'grant_version': 3,
      });
      expect(find.text('Новая УО'), findsOneWidget);
      final fields = find.byType(TextFormField);
      await t.enterText(fields.first, 'К-15');
      await t.enterText(fields.at(1), 'Администрация города');
      await t.enterText(fields.last, 'Итоги конкурса');
      await tap(t, 'Дата документа');
      await tap(t, 'OK');
      await tap(t, 'Проверить');
      expect(writes, hasLength(2));
      expect(writes.last.data['preview'], isTrue);
      await tap(t, 'Опубликовать');
      expect(writes, hasLength(3));
      expect(writes.last.uri.path, '$prefix/houses/11/decisions');
      expect(writes.last.data['company_id'], 23);
      expect(writes.last.data['basis'], 'competition');
      expect(writes.last.data['revision'], 9);
      expect(writes.last.data['grant_version'], 3);
      expect(writes.last.data.toString(), isNot(contains(note)));
      expect(writes.last.data.toString(), isNot(contains('Моё название')));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Несвязанный МКД проходит явную локальную привязку перед выбором УО',
    (t) async {
      final api = await card(
        t,
        linked: false,
        update: true,
        roles: ['gji', 'publish'],
      );
      await tap(t, assign);
      expect(find.text('Добавить адрес в реестр'), findsOneWidget);
      expect(api.requests.last.queryParameters['location_id'], 5);
      await tap(t, address);
      expect(
        t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        true,
      );
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
      await t.enterText(find.byType(TextFormField), 'Адрес проверен');
      await tap(t, 'Связать с домом');
      final write = api.requests.singleWhere((r) => r.method == 'POST');
      expect(write.uri.path, '$prefix/locations/5/registry-link');
      expect(write.data, {
        'house_id': 11,
        'revision': 8,
        'reason': 'Адрес проверен',
      });
      expect(find.text('Номер лицензии'), findsOneWidget);
      await tap(t, choose);
      expect(find.text(add), findsNothing);
      expect(find.text('Учебная УК'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Без права правки карты разрешён поиск в реестре без сохранения связи',
    (t) async {
      final api = await card(t, linked: false);
      expect(find.text('Связать с домом'), findsNothing);
      expect(find.text(assign), findsNothing);
      expect(
        find.textContaining('право изменения локальной карточки'),
        findsOneWidget,
      );
      await tap(t, 'Найти дом в реестре');
      await tap(t, address);
      await tap(t, 'Изменить управление');
      expect(find.text(choose), findsOneWidget);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    },
  );

  for (final flag in [
    'без источника',
    'без публикации',
    'другая территория',
    'спор без куратора',
    'кэш',
  ]) {
    testWidgets('Из карточки назначение УО скрыто · $flag', (t) async {
      final api = await card(
        t,
        roles: [
          if (flag != 'без источника') 'admin',
          if (flag != 'без публикации') 'publish',
          'details',
        ],
        areas: flag == 'другая территория' ? ['Каспийск'] : [],
        status: flag == 'спор без куратора' ? 'conflict' : 'unknown',
        cached: flag == 'кэш',
      );
      expect(find.text(assign), findsNothing);
      expect(find.text('Изменить управление'), findsNothing);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    });
  }

  testWidgets(
    'Отзыв права при создании из карточки закрывает и УО, и назначение',
    (t) async {
      final api = await card(t, width: 1200);
      final scope = ProviderScope.containerOf(
        t.element(find.byType(HouseManagement)),
      );
      await tap(t, assign);
      await tap(t, choose);
      await tap(t, add);
      await fillCompany(t);
      expect(find.text('Подтвердить'), findsOneWidget);
      api.on(
        'GET',
        '$prefix/me',
        (_) => const FakeReply(200, {
          'can_write': false,
          'actions': [],
          'version': 4,
        }),
      );
      scope.invalidate(registryAccessProvider);
      await t.pumpAndSettle();
      expect(find.text('Подтвердить'), findsNothing);
      expect(find.text('Проверить'), findsNothing);
      expect(find.text('Сеанс изменён'), findsWidgets);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    },
  );

  testWidgets(
    'Региональный редактор без источника создаёт УО только в справочнике',
    (t) async {
      final api = fixture.fixture(roles: ['details', 'publish'])
        ..on(
          'POST',
          '$prefix/organizations',
          (_) => const FakeReply(200, newCompany),
        );
      await fixture.mount(t, api);
      expect(find.text('Изменить управление'), findsNothing);
      await tap(t, 'Организации');
      await tap(t, add);
      await fillCompany(t);
      await tap(t, 'Подтвердить');
      expect(
        api.requests.singleWhere((r) => r.method == 'POST').uri.path,
        '$prefix/organizations',
      );
    },
  );

  testWidgets(
    'Территориальный оператор может выбирать УО, создавать новую нельзя',
    (t) async {
      final api = await card(t, roles: fixture.operator, areas: ['Дербент']);
      await tap(t, assign);
      await tap(t, choose);
      expect(find.text(add), findsNothing);
      expect(find.text('Учебная УК'), findsOneWidget);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    },
  );
}
