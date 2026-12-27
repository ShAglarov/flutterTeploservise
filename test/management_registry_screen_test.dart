import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/management_registry/management_registry_screen.dart';
import 'package:teploservice_flutter/management_registry/registry_service.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';

import 'offline/fake_adapter.dart';

class _Network extends Notifier<bool> {
  @override
  bool build() => false;
  void offline(bool value) => state = value;
}

final _disconnected = NotifierProvider<_Network, bool>(_Network.new);

class _MemoryStore extends SecureStorageService {
  @override
  Future<AddressMatcherApiCredentials> getAddressMatcherCredentials() async =>
      const AddressMatcherApiCredentials();
  @override
  Future<bool> getAiDataConsent(String provider) async => false;
}

class _Permissions extends PermissionStateNotifier {
  final bool readHouses;
  final bool exportData, exportRegistry;
  _Permissions(this.readHouses, this.exportData, this.exportRegistry);
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.managementCompanyRead: true,
      PermissionKey.savedLocationRead: readHouses,
      PermissionKey.dataExport: exportData,
      PermissionKey.managementCompanyExport: exportRegistry,
    },
  );
}

const prefix = '/api/v1/management-registry';
const operator = [
  'gji',
  'admin',
  'publish',
  'originals',
  'curate',
  'revert',
  'details',
];
const note = 'Дом находится в реестре лицензий Республики Дагестан.';
const extractUrl = 'https://gji.example.org/extract/11';
const house = {
  'id': 11,
  'address': 'ул. Лазурная, 14',
  'territory': 'Дербент',
  'company_id': 7,
  'company_name': 'Учебная УК',
  'start': '2026-03-17',
  'end': '2027-01-01',
  'status': 'confirmed',
  'basis': 'license_registry',
  'number': 'Л-100',
  'document_date': '2026-03-10',
  'note': note,
  'revision': 8,
  'in_registry': true,
  'location_ids': [5],
  'history': [
    {
      'company_name': 'Ранее',
      'basis': 'competition',
      'start': '2026-01-01',
      'end': '2026-03-17',
    },
  ],
  'gis': [
    {
      'location_id': 5,
      'gis_inn': '0000000000',
      'gis_date': '2026-12-01',
      'gis_imported_on': '2026-12-02',
      'gis_company_name': 'Другая УК',
      'gis_source': 'snapshot',
      'status': 'mismatch',
      'reason': 'В ГИС указана иная УО.',
    },
  ],
};
const company = {
  'id': 7,
  'name': 'Учебная УК',
  'inn': '0000000000',
  'counts': {'total': 1, 'mine': 1},
  'licenses': [
    {'number': 'Л-100'},
  ],
  'revision': 8,
};
const batch = {
  'id': 2,
  'filename': 'Пример.xlsx',
  'status': 'review',
  'source': 'gji',
  'as_of': '2026-12-08',
  'stats': {
    'issues': 1,
    'houses': 5,
    'sheets': {'Лист': 2},
  },
  'changes': [
    {
      'label': 'Улица',
      'action': 'new',
      'kind': 'house',
      'after': {'address': 'Улица'},
    },
  ],
  'issues': [
    {'message': 'Проверить адрес', 'row': 14},
  ],
  'revision': 8,
};
RegistryData page(RegistryData row) => {
  'items': [row],
  'total': 1,
  'revision': 8,
};
FakeAdapter fixture({
  List<String> roles = const [],
  List<String> areas = const [],
}) => FakeAdapter()
  ..on(
    'GET',
    '$prefix/me',
    (_) => FakeReply(200, {
      'can_write': roles.isNotEmpty,
      'actions': roles,
      'territories': areas,
      'version': 3,
    }),
  )
  ..on(
    'GET',
    '$prefix/version',
    (_) => const FakeReply(200, {
      'revision': 8,
      'sources': {'gji': '2026-12-08'},
    }),
  )
  ..on('GET', '$prefix/houses', (_) => FakeReply(200, page(house)))
  ..on('GET', '$prefix/houses/11', (_) => const FakeReply(200, house))
  ..on('GET', '$prefix/organizations', (_) => FakeReply(200, page(company)))
  ..on('GET', '$prefix/organizations/7', (_) => const FakeReply(200, company))
  ..on('GET', '$prefix/imports', (_) => FakeReply(200, page(batch)))
  ..on('GET', '$prefix/imports/2/preview', (_) => const FakeReply(200, batch))
  ..on(
    'GET',
    '$prefix/imports/2/rows',
    (_) => FakeReply(
      200,
      page({
        'sheet': 'Лист',
        'row': 5,
        'values': {'A': 'Исходный текст'},
      }),
    ),
  )
  ..on(
    'POST',
    '$prefix/imports/2/publish',
    (_) => const FakeReply(200, {'revision': 9}),
  )
  ..on(
    'POST',
    '$prefix/houses/11/decisions',
    (r) => FakeReply(200, {...house, 'preview': r.data['preview'] == true}),
  );

Future<void> mount(
  WidgetTester t,
  FakeAdapter fake, {
  int? houseId,
  bool edit = false,
  double width = 1200,
  bool offline = false,
  bool readHouses = true,
  bool exportData = false,
  bool exportRegistry = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, width < 500 ? 640 : 920);
  addTearDown(t.view.reset);
  final dio = fakeDio(fake);
  addTearDown(dio.close);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        secureStorageServiceProvider.overrideWithValue(_MemoryStore()),
        isOfflineProvider.overrideWith(
          (ref) => offline || ref.watch(_disconnected),
        ),
        permissionStateProvider.overrideWith(
          () => _Permissions(readHouses, exportData, exportRegistry),
        ),
      ],
      child: MaterialApp(
        home: ManagementRegistryScreen(houseId: houseId, editInitially: edit),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, String label) async {
  final button = find.text(label).last;
  await t.ensureVisible(button);
  await t.pumpAndSettle();
  await t.tap(button);
  await t.pumpAndSettle();
}

Finder get companyHouseSearch =>
    find.byKey(const ValueKey('company-house-search'));

Future<void> openCompanyHouseFilters(WidgetTester t) async {
  expect(companyHouseSearch, findsOneWidget);
  final filters = find.byTooltip('Фильтры домов');
  await t.ensureVisible(filters);
  await t.pumpAndSettle();
  await t.tap(filters);
  await t.pumpAndSettle();
}

void main() {
  ProviderContainer scope(WidgetTester t) => ProviderScope.containerOf(
    t.element(find.byType(ManagementRegistryScreen)),
  );
  Future<void> remote(WidgetTester t, String entity) async {
    scope(t)
        .read(realtimeEventBusProvider)
        .publishForRemoteReaders(
          RealtimeDomainEvent(
            entityType: entity,
            action: RealtimeAction.reload,
            rawAction: 'reload',
            receivedAt: DateTime.now(),
          ),
        );
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
  }

  testWidgets('Публикация с другого устройства обновляет открытую карточку', (
    t,
  ) async {
    final api = fixture();
    await mount(t, api, houseId: 11);
    api.on(
      'GET',
      '$prefix/version',
      (_) => const FakeReply(200, {'revision': 9}),
    );
    api.on(
      'GET',
      '$prefix/houses/11',
      (_) => FakeReply(200, {
        ...house,
        'revision': 9,
        'company_name': 'Новая УО',
        'note': 'Новая запись',
      }),
    );
    await remote(t, 'management_company');
    expect(find.text('Новая запись'), findsOneWidget);
    expect(find.text(note), findsNothing);
  });
  testWidgets(
    'После загрузки ГИС снимается отметка без изменения общей версии',
    (t) async {
      final api = fixture();
      await mount(t, api, houseId: 11);
      expect(find.text('В ГИС указана другая УК'), findsOneWidget);
      expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
      expect(
        find.textContaining('выгрузкой ГИС ЖКХ на 01.12.2026'),
        findsOneWidget,
      );
      expect(find.text('Другая УК'), findsOneWidget);
      api.on(
        'GET',
        '$prefix/houses/11',
        (_) => FakeReply(200, {
          ...house,
          'gis': [
            {'status': 'match', 'gis_date': '2026-12-08'},
          ],
        }),
      );
      await remote(t, 'saved_location');
      expect(find.text('УО совпадает с ГИС ЖКХ'), findsOneWidget);
      expect(find.text('В ГИС указана другая УК'), findsNothing);
      expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
      expect(
        find.textContaining('выгрузкой ГИС ЖКХ на 08.12.2026'),
        findsOneWidget,
      );
    },
  );
  testWidgets('Смена дня на сервере обновляет дом даже без новой версии', (
    t,
  ) async {
    final api = fixture()
      ..on(
        'GET',
        '$prefix/version',
        (_) => const FakeReply(200, {'revision': 8, 'date': '2026-12-31'}),
      );
    await mount(t, api, houseId: 11);
    api.on(
      'GET',
      '$prefix/version',
      (_) => const FakeReply(200, {'revision': 8, 'date': '2027-01-01'}),
    );
    api.on(
      'GET',
      '$prefix/houses/11',
      (_) => const FakeReply(200, {
        'id': 11,
        'address': 'ул. Лазурная, 14',
        'revision': 8,
        'status': 'unknown',
        'note': 'Срок завершён',
      }),
    );
    await t.pump(const Duration(seconds: 46));
    await t.pumpAndSettle();
    expect(find.text('Срок завершён'), findsOneWidget);
    expect(find.text(note), findsNothing);
  });
  testWidgets(
    'Реестр запрашивает актуальные права и данные при возвращении связи',
    (t) async {
      final api = fixture(roles: operator);
      await mount(t, api, houseId: 11);
      final network = scope(t).read(_disconnected.notifier);
      network.offline(true);
      await t.pumpAndSettle();
      expect(find.text('Для работы с реестром нужна связь'), findsOneWidget);
      final requests = api.requests.length;
      await t.pump(const Duration(seconds: 46));
      await t.pumpAndSettle();
      expect(api.requests, hasLength(requests));
      api.on(
        'GET',
        '$prefix/me',
        (_) => const FakeReply(200, {
          'can_write': false,
          'actions': [],
          'version': 3,
        }),
      );
      api.on(
        'GET',
        '$prefix/houses/11',
        (_) => FakeReply(200, {...house, 'note': 'После переподключения'}),
      );
      network.offline(false);
      await t.pumpAndSettle();
      expect(find.text('После переподключения'), findsOneWidget);
      expect(find.text('Изменить управление'), findsNothing);
    },
  );
  testWidgets(
    'У территориального оператора в загрузках только файлы администрации',
    (t) async {
      await mount(t, fixture(roles: operator, areas: ['Дербент']));
      await tap(t, 'Загрузки');
      await tap(t, 'Загрузить файл');
      expect(find.text('Конкурсы и постановления · XLSX'), findsOneWidget);
      expect(find.textContaining('Реестр лицензий ГЖИ'), findsNothing);
      expect(find.textContaining('Реестр организаций ГЖИ'), findsNothing);
    },
  );
  testWidgets('Форма решения блокируется при истечении допуска той же версии', (
    t,
  ) async {
    final api = fixture(roles: operator);
    await mount(t, api, houseId: 11, edit: true);
    api.on(
      'GET',
      '$prefix/me',
      (_) => const FakeReply(200, {
        'can_write': false,
        'actions': [],
        'version': 3,
      }),
    );
    scope(t).invalidate(registryAccessProvider);
    await t.pumpAndSettle();
    expect(find.text('Сеанс изменён'), findsOneWidget);
    expect(find.text('Проверить'), findsNothing);
  });
  testWidgets('Отчёт ГИС требует права на дома', (t) async {
    await mount(t, fixture(), readHouses: false);
    expect(find.text('Сверка с ГИС ЖКХ'), findsNothing);
  });
  testWidgets('Отчёт ГИС доступен читателю реестра с правом на дома', (
    t,
  ) async {
    await mount(t, fixture());
    expect(find.widgetWithText(TextButton, 'Сверка с ГИС ЖКХ'), findsOneWidget);
  });
  testWidgets('Сначала предпроверка отката, затем явное подтверждение', (
    t,
  ) async {
    final api = fixture(roles: operator)
      ..on(
        'GET',
        '$prefix/imports/2/preview',
        (_) => FakeReply(200, {...batch, 'status': 'published', 'revision': 7}),
      )
      ..on(
        'POST',
        '$prefix/releases/7/revert',
        (_) => const FakeReply(200, {
          'revision': 8,
          'stats': {'company': 2},
          'warnings': ['Проверить адреса'],
        }),
      );
    await mount(t, api);
    await tap(t, 'Загрузки');
    await tap(t, 'Проверить отмену выпуска');
    await t.enterText(find.byType(TextFormField).last, 'Ошибочный документ');
    await tap(t, 'Проверить');
    final calls = api.requests.where((r) => r.method == 'POST');
    expect(calls.single.data['preview'], isTrue);
    expect(find.text('Проверить адреса'), findsOneWidget);
    await tap(t, 'Подтвердить');
    expect(calls.last.data['preview'], isFalse);
    expect(calls.last.data['revision'], 8);
    expect(calls.last.data['grant_version'], 3);
  });
  testWidgets(
    'Отдельное подтверждение закрытия вопроса без публикации назначения',
    (t) async {
      final api = fixture(roles: operator)
        ..on(
          'GET',
          '$prefix/issues',
          (_) => FakeReply(
            200,
            page({
              'id': 16,
              'source': 'docx',
              'row': 30,
              'message': 'Проверить итог',
              'details': {'inn': '0000000000'},
            }),
          ),
        )
        ..on(
          'POST',
          '$prefix/issues/16/resolve',
          (_) => const FakeReply(200, {'revision': 9}),
        );
      await mount(t, api);
      await tap(t, 'На проверке');
      await tap(t, 'Закрыть с пояснением');
      await t.enterText(find.byType(TextFormField).last, 'Итог проверен');
      await tap(t, 'Проверить');
      await tap(t, 'Подтвердить');
      expect(api.requests.singleWhere((r) => r.method == 'POST').data, {
        'reason': 'Итог проверен',
        'revision': 8,
        'grant_version': 3,
      });
    },
  );
  test(
    'Веб-клиент ждёт расчёт реестра без изменения тайм-аута обычных запросов',
    () async {
      final api = fixture(roles: operator)
        ..on(
          'GET',
          '$prefix/imports/8/preview',
          (_) => const FakeReply(200, batch),
        )
        ..on('GET', '$prefix/changes', (_) => const FakeReply(200, {}))
        ..on('GET', '$prefix/gis-report', (_) => const FakeReply(200, {}))
        ..on('GET', '$prefix/houses/111', (_) => const FakeReply(200, {}))
        ..on(
          'POST',
          '$prefix/imports/8/confirm-addresses',
          (_) => const FakeReply(200, batch),
        );
      const normal = Duration(seconds: 12);
      const heavy = kIsWeb ? Duration(minutes: 3) : normal;
      final dio = fakeDio(api)..options.connectTimeout = normal;
      addTearDown(dio.close);
      final service = RegistryService(dio);
      final access = RegistryAccess.fromJson(await service.get('/me'));
      expect(api.requests.last.connectTimeout, normal);
      for (final route in [
        '/imports/8/preview',
        '/changes',
        '/gis-report',
        '/houses/111',
      ]) {
        await service.get(route);
        expect(api.requests.last.connectTimeout, heavy);
      }
      await service.submit('/imports/8/confirm-addresses', {}, access);
      expect(api.requests.last.connectTimeout, heavy);
      expect(api.requests.last.extra[retrySkipExtraKey], isTrue);
      expect(dio.options.connectTimeout, normal);
    },
  );
  test(
    'Загрузка отправляет файл и версию допуска отдельной командой',
    () async {
      final api = fixture(roles: operator)
        ..on('POST', '$prefix/imports', (_) => const FakeReply(200, batch));
      final dio = fakeDio(api);
      addTearDown(dio.close);
      final service = RegistryService(dio);
      final rights = RegistryAccess.fromJson(await service.get('/me'));
      await service.submit(
        '/imports',
        {'source': 'gji', 'as_of': '2026-12-08', 'full': false},
        rights,
        file: MultipartFile.fromBytes([1, 2], filename: 'Пример.xlsx'),
      );
      final req = api.requests.last;
      final body = req.data as FormData;
      expect(body.files.single.value.filename, 'Пример.xlsx');
      expect(Map.fromEntries(body.fields), {
        'source': 'gji',
        'as_of': '2026-12-08',
        'full': 'false',
        'grant_version': '3',
      });
      expect(req.headers['Idempotency-Key'], isNotEmpty);
      expect(req.extra[retrySkipExtraKey], isTrue);
    },
  );
  testWidgets(
    'Читатель видит основание и только свою сверку ГИС, без кнопок записи',
    (t) async {
      final fake = fixture();
      await mount(t, fake);
      expect(find.text(note), findsOneWidget);
      expect(find.text('В ГИС указана другая УК'), findsOneWidget);
      expect(find.text('не размещен в ГИС ЖКХ'), findsNothing);
      expect(find.text('В ГИС указана иная УО.'), findsOneWidget);
      expect(find.text('Изменить управление'), findsNothing);
      expect(find.text('Загрузки'), findsNothing);
      expect(find.textContaining('31.12.2026'), findsWidgets);
      expect(
        fake.requests.every(
          (r) =>
              r.extra[offlineNoStoreExtraKey] == true &&
              r.extra[offlineSkipFallbackExtraKey] == true,
        ),
        isTrue,
      );
      await tap(t, 'Организации');
      expect(companyHouseSearch, findsOneWidget);
      expect(find.byTooltip('Добавить УО'), findsNothing);
      await tap(t, 'Лицензии');
      expect(find.text('№ Л-100'), findsOneWidget);
      await tap(t, 'Реквизиты');
      expect(find.byTooltip('Изменить реквизиты'), findsNothing);
      expect(find.text('Изменить реквизиты'), findsNothing);
      expect(find.text('Архив и дубликаты'), findsNothing);
      expect(find.text('Строки из загруженных файлов'), findsNothing);
      expect(fake.requests.every((r) => r.method == 'GET'), isTrue);
    },
  );
  testWidgets('Мобильная карточка, возврат к поиску без потери фильтра', (
    t,
  ) async {
    final fake = fixture();
    await mount(t, fake, width: 320);
    await t.enterText(find.byType(TextField), 'Лазурная');
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    expect(fake.requests.last.queryParameters['q'], 'Лазурная');
    await tap(t, 'ул. Лазурная, 14');
    expect(find.text(note), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Лазурная'), findsOneWidget);
  });
  testWidgets('Иная территория блокирует открытие редактора из карты', (
    t,
  ) async {
    await mount(
      t,
      fixture(roles: operator, areas: ['Каспийск']),
      houseId: 11,
      edit: true,
    );
    expect(find.text('Изменить управление'), findsNothing);
    expect(find.text('Проверить'), findsNothing);
  });
  testWidgets(
    'Ручное решение отправляется отдельной командой только после проверки',
    (t) async {
      final fake = fixture(roles: operator);
      await mount(t, fake, houseId: 11, edit: true);
      await t.enterText(find.byType(TextFormField).at(1), extractUrl);
      await t.enterText(
        find.byType(TextFormField).last,
        'Сверено с документом',
      );
      await tap(t, 'Проверить');
      final commands = fake.requests.where((r) => r.method == 'POST');
      expect(commands.single.data['preview'], true);
      await tap(t, 'Опубликовать');
      expect(commands, hasLength(2));
      final write = commands.last;
      expect(write.data['preview'], isNot(true));
      expect({...write.data as Map, 'preview': true}, commands.first.data);
      expect(write.uri.path, '$prefix/houses/11/decisions');
      expect(write.data['revision'], 8);
      expect(write.data['grant_version'], 3);
      expect(write.data['action'], 'assign');
      expect(write.data['document_url'], extractUrl);
      expect(write.data['company_id'], 7);
      expect(write.data['start'], '2026-03-17');
      expect(write.data['end'], '2027-01-01');
      expect(write.data.containsKey('additional_data'), false);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
  testWidgets('Отзыв права закрывает доступ из открытой формы', (t) async {
    final fake = fixture(roles: operator);
    await mount(t, fake, houseId: 11, edit: true);
    final container = ProviderScope.containerOf(
      t.element(find.byType(ManagementRegistryScreen)),
    );
    fake.on(
      'GET',
      '$prefix/me',
      (_) => const FakeReply(200, {
        'can_write': false,
        'actions': [],
        'version': 0,
      }),
    );
    container
        .read(realtimeEventBusProvider)
        .publish(
          RealtimeDomainEvent(
            entityType: 'user_permission',
            action: RealtimeAction.reload,
            rawAction: 'reload',
            receivedAt: DateTime.now(),
          ),
        );
    await t.pumpAndSettle();
    expect(find.text('Проверить'), findsNothing);
    expect(find.text('Изменить управление'), findsNothing);
    expect(fake.requests.any((r) => r.method == 'POST'), false);
  });
  testWidgets('Сверка выпуска, исходные строки, подтверждение публикации', (
    t,
  ) async {
    final fake = fixture(roles: operator);
    await mount(t, fake);
    await tap(t, 'Загрузки');
    await tap(t, 'Исходные строки');
    expect(find.text('Исходный текст'), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    await tap(t, 'Сравнить · 1');
    expect(find.text('Улица'), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    await tap(t, 'Опубликовать');
    expect(fake.requests.where((r) => r.method == 'POST'), isEmpty);
    await tap(t, 'Опубликовать');
    expect(fake.requests.singleWhere((r) => r.method == 'POST').data, {
      'revision': 8,
      'grant_version': 3,
    });
  });
  testWidgets(
    'ГЖИ без публикации может сверять, но не публиковать или получать оригиналы',
    (t) async {
      await mount(t, fixture(roles: ['gji']));
      await tap(t, 'Загрузки');
      expect(find.text('Загрузить файл'), findsOneWidget);
      expect(find.text('Исходные строки'), findsNothing);
      expect(find.text('Опубликовать'), findsNothing);
      await tap(t, 'Загрузить файл');
      expect(find.textContaining('до 32 МБ'), findsOneWidget);
      await tap(t, 'Отмена');
    },
  );
  test('Клиент завершает запросы при смене сеанса', () async {
    final fake = fixture();
    final dio = fakeDio(fake);
    addTearDown(dio.close);
    final api = RegistryService(dio);
    final access = RegistryAccess.fromJson(await api.get('/me'));
    api.close();
    await expectLater(
      api.submit('/imports/2/publish', {'revision': 8}, access),
      throwsStateError,
    );
    expect(fake.requests.where((r) => r.method == 'POST'), isEmpty);
  });
}
