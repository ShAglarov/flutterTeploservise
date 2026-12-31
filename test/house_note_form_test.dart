import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/heating_network_geometry.dart';
import 'package:teploservice_flutter/widgets/house_form_dialog.dart';

import 'offline/fake_adapter.dart';
import 'support/action_rights.dart' show ActionRights;

const _version = '2026-03-01T10:00:00Z';
const _next = '2026-03-01T10:03:00Z';
const _meta = {
  'notes': 'Старый текст',
  'address_source': 'ГАР',
  'management_contract': {'number': '12'},
};
const _house = {
  'id': 42,
  'name': 'Мира, 2',
  'latitude': 42.98,
  'longitude': 47.5,
  'created_at': _version,
  'updated_at': _version,
  'floors': 8,
  'additional_data': _meta,
  'photos': [
    {'id': 7, 'url': 'photo.jpg'},
  ],
  'accounts': [
    {'id': 4, 'account_number': '24', 'created_at': _version},
  ],
};

class _Mode extends CurrentOrganizationFunction {
  _Mode(this.mode);

  final OrganizationFunction mode;

  @override
  OrganizationFunction build() => mode;
}

class _Permissions extends PermissionStateNotifier {
  _Permissions(this.update);

  final bool update;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationCreate: true,
      PermissionKey.savedLocationUpdate: update,
      PermissionKey.savedLocationDelete: update,
      PermissionKey.savedLocationRead: true,
    },
  );
}

class _Repo extends Fake implements SyncRepository {
  SavedLocationResponse? local;
  Map<String, dynamic>? queued;

  @override
  Future<T> transaction<T>(Future<T> Function() body) => body();

  @override
  Future<void> upsertSavedLocations(
    List<SavedLocationResponse> locations,
  ) async {
    local = locations.single;
  }

  @override
  Future<void> saveLocationEditOffline({
    required SavedLocationResponse local,
    required Map<String, dynamic> payload,
    required String? baseVersion,
  }) async {
    this.local = local;
    queued = payload;
  }
}

void main() {
  final note = find.byKey(const ValueKey('house-note'));
  final clear = find.byTooltip('Очистить примечание');
  late FakeAdapter server;
  late _Repo repo;
  late RealtimeEventBus bus;

  Future<void> tapAndWaitForHttp(WidgetTester t, String label) async {
    await t.tap(find.text(label));
    // В Chrome ответ Dio даже с FakeAdapter проходит через очередь браузера.
    // pumpAndSettle сам прокручивает только тестовые часы.
    if (kIsWeb) {
      for (var frame = 0; frame < 8; frame++) {
        await t.pump(const Duration(milliseconds: 100));
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        if (!t.binding.hasScheduledFrame) break;
      }
    }
    await t.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester t, {
    bool create = false,
    bool update = true,
    ActionRights? rights,
    bool offline = false,
    OrganizationFunction mode = OrganizationFunction.uk,
    int? initialFloors,
    Map<String, dynamic>? footprint,
    Map<String, dynamic> initial = _house,
    void Function(FakeAdapter)? documents,
    PlatformFile? picked,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    repo = _Repo();
    bus = RealtimeEventBus();
    addTearDown(bus.dispose);
    server = FakeAdapter()
      ..on(
        'POST',
        '/api/v1/locations/',
        (req) => FakeReply(200, {..._house, ...req.data as Map}),
      )
      ..on(
        'PUT',
        '/api/v1/locations/42',
        (req) => FakeReply(200, {..._house, ...req.data as Map}),
      );
    documents?.call(server);
    final dio = fakeDio(server);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          if (picked != null) houseDocumentPickerProvider.overrideWithValue(() async => picked),
          usersProvider.overrideWithValue(const AsyncData([])),
          isOfflineProvider.overrideWithValue(offline),
          canEditOfflineProvider.overrideWithValue(offline),
          syncRepositoryProvider.overrideWithValue(repo),
          locationServiceProvider.overrideWithValue(
            LocationService(dio, repo, hasRso: mode.hasRso),
          ),
          permissionStateProvider.overrideWith(() => rights ?? _Permissions(update)),
          currentOrganizationFunctionProvider.overrideWith(() => _Mode(mode)),
          realtimeEventBusProvider.overrideWithValue(bus),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<SavedLocationResponse>(
                  context: context,
                  builder: (_) => HouseFormDialog(
                    position: const LatLng(42.98, 47.5),
                    boilerHouseId: 0,
                    initialFloors: initialFloors,
                    initialAdditionalData: footprint,
                    initialLocation: create
                        ? null
                        : SavedLocationResponse.fromJson(initial),
                  ),
                ),
                child: const Text('Открыть'),
              ),
            ),
          ),
        ),
      ),
    );
    await tapAndWaitForHttp(t, 'Открыть');
  }

  const files = '/api/v1/house-documents/by-location/42';
  testWidgets('3.07 Сбой чтения файлов не означает пустой список', (t) async {
    await open(t, documents: (api) {
      api.on('GET', files, (_) => const FakeReply.offline());
    });
    await t.tap(find.text('Файлы'));
    await t.pumpAndSettle();
    expect(find.text('Документов пока нет'), findsNothing);
    expect(find.text('Не удалось загрузить список документов'), findsOneWidget);
    server.on('GET', files, (_) => const FakeReply(200, []));
    await tapAndWaitForHttp(t, 'Обновить список');
    expect(server.calls.where((v) => v == 'GET $files'), hasLength(2));
    expect(server.requests.every((r) => r.method == 'GET'), isTrue);
    expect(find.text('Документов пока нет'), findsOneWidget);
  });

  testWidgets('3.07 После загрузки файла сбой чтения не приводит к повторному POST', (t) async {
    const upload = '/api/v1/house-documents/upload';
    await open(t,
      picked: PlatformFile(name: 'plan.pdf', size: 3, bytes: Uint8List.fromList([1, 2, 3])),
      documents: (api) {
        api.on('GET', files, (_) => const FakeReply(200, []));
        api.on('POST', upload, (_) => const FakeReply(201, {'id': 90}));
      },
    );
    await t.tap(find.text('Файлы'));
    await t.pumpAndSettle();
    server.on('GET', files, (_) => const FakeReply.offline());
    await tapAndWaitForHttp(t, 'Загрузить документ');
    await tapAndWaitForHttp(t, 'Загрузить');
    expect(find.text('Документ загружен'), findsWidgets);
    expect(find.text('Документов пока нет'), findsNothing);
    expect(find.textContaining('Не удалось обновить список документов'), findsOneWidget);
    server.on('GET', files, (_) => const FakeReply(200, [
      {'id': 90, 'title': 'plan.pdf'},
    ]));
    await tapAndWaitForHttp(t, 'Обновить список');
    expect(find.text('plan.pdf'), findsOneWidget);
    expect(server.calls.where((v) => v == 'GET $files'), hasLength(3));
    expect(server.calls.where((v) => v == 'POST $upload'), hasLength(1));
  });

  testWidgets('3.07 После удаления сбой чтения оставляет остальные файлы и повторяет только GET', (t) async {
    const deleted = '/api/v1/house-documents/71';
    await open(t, documents: (api) {
      api.on('GET', files, (_) => const FakeReply(200, [
        {'id': 71, 'title': 'Акт осмотра'},
        {'id': 72, 'title': 'Схема'},
      ]));
      api.on('DELETE', deleted, (_) => const FakeReply(200, {}));
    });
    await t.tap(find.text('Файлы (2)'));
    await t.pumpAndSettle();
    server.on('GET', files, (_) => const FakeReply.offline());
    await t.tap(find.byTooltip('Удалить документ').first);
    await t.pumpAndSettle();
    await tapAndWaitForHttp(t, 'Удалить');
    expect(find.text('Документ удалён'), findsWidgets);
    expect(find.text('Акт осмотра'), findsNothing);
    expect(find.text('Схема'), findsOneWidget);
    expect(find.textContaining('Не удалось обновить список документов'), findsOneWidget);
    server.on('GET', files, (_) => const FakeReply(200, []));
    await tapAndWaitForHttp(t, 'Обновить список');
    expect(find.text('Документов пока нет'), findsOneWidget);
    expect(server.calls.where((v) => v == 'GET $files'), hasLength(3));
    expect(server.calls.where((v) => v == 'DELETE $deleted'), hasLength(1));
    expect(server.requests.where((r) => r.method == 'POST'), isEmpty);
  });

  Future<void> save(WidgetTester t) async {
    await tapAndWaitForHttp(t, 'Сохранить');
    expect(find.byType(HouseFormDialog), findsNothing);
  }

  void incoming() => bus.publish(
    RealtimeDomainEvent.fromActionMap({
      'entity_type': 'saved_location',
      'entity_id': '42',
      'action_type': 'update',
      'updated_at': _next,
      'entity_data': {
        'additional_data': {
          ..._meta,
          'notes': 'Другой сотрудник',
          'address_source': 'ГИС',
        },
      },
    }),
  );

  for (final offline in [false, true]) {
    testWidgets('Характеристики дома на узком экране, без сети = $offline', (t) async {
      await open(t, offline: offline, initial: const {
        ..._house,
        'rooms': 64,
        'nonliving_count': 3,
        'total_area': 4350.5,
        'year_built': 1998,
      });
      t.view.physicalSize = const Size(320, 700);
      await t.pumpAndSettle();
      Future<void> change(String before, String after) async {
        final field = find.byWidgetPredicate(
          (w) => w is EditableText && w.controller.text == before,
        );
        await t.ensureVisible(field);
        await t.enterText(field, after);
        await t.pumpAndSettle();
      }

      await change('64', '65');
      await change('3', '4');
      await change('4350.5', '4351.25');
      await save(t);
      expect(repo.local?.rooms, 65);
      expect(repo.local?.nonlivingCount, 4);
      expect(repo.local?.totalArea, 4351.25);
      expect(repo.local?.yearBuilt, 1998);
      expect(repo.local?.floors, 8);
      final payload = offline ? repo.queued! : server.requests.last.data as Map;
      expect(payload['rooms'], 65);
      expect(payload['nonliving_count'], 4);
      expect(payload['total_area'], 4351.25);
    });
  }

  testWidgets('Новый дом с многострочным примечанием', (t) async {
    await open(t, create: true, update: false);
    expect(clear, findsNothing);
    await t.enterText(find.byType(TextFormField).first, 'Мира, 2');
    await t.enterText(note, '  Ключ у диспетчера\nПодъезд 2  ');
    await save(t);
    expect(server.calls, contains('POST /api/v1/locations/'));
    expect(repo.local?.additionalData, {
      'notes': 'Ключ у диспетчера\nПодъезд 2',
    });
  });

  testWidgets('Ошибка 400 видна в карточке, данные остаются для повтора', (
    t,
  ) async {
    await open(t, create: true, update: false);
    const reason = 'Проверьте полный адрес или код ФИАС.';
    server.on('POST', '/api/v1/locations/', (req) {
      final data = req.data as Map;
      return data['name'] == 'Мира'
          ? const FakeReply(400, {'detail': reason})
          : FakeReply(201, {..._house, ...data});
    });
    final address = find.byType(TextFormField).first;
    await t.enterText(address, 'Мира');
    await t.enterText(note, 'Ключ у диспетчера');
    await tapAndWaitForHttp(t, 'Сохранить');

    expect(find.text(reason).hitTestable(), findsOneWidget);
    expect(find.text('Сохранить без привязки'), findsNothing);
    expect(find.textContaining('DioException'), findsNothing);
    expect(repo.local, isNull);
    await t.tap(find.text('Вернуться к форме'));
    await t.pumpAndSettle();
    expect(find.text('Мира'), findsOneWidget);
    expect(find.text('Ключ у диспетчера'), findsOneWidget);
    await t.enterText(address, 'Мира, 2');
    await save(t);
    expect(repo.local?.name, 'Мира, 2');
    expect(repo.local?.additionalData?['notes'], 'Ключ у диспетчера');
  });

  const reason = 'Не найдена однозначная связь с действующей УК.';
  const unassigned = FakeReply(400, {
    'detail': {'code': 'location_unassigned', 'message': reason},
  });
  final address = find.byType(TextFormField).first;

  testWidgets('Без привязки повторяется только подтверждённое создание 3D-дома', (
    t,
  ) async {
    final footprint = {
      kBoilerBuildingPolygonKey: serializeBoilerBuildingPolygon(
        defaultBoilerBuildingFootprint(const LatLng(42.98, 47.5)),
      ),
      kBoilerBuildingHeightMKey: 10.5,
      'building_footprint_source': 'manual',
      'building_footprint_checked': true,
    };
    await open(t, create: true, update: false, footprint: footprint);
    server.on('POST', '/api/v1/locations/', (req) {
      if (req.uri.queryParameters['allow_unassigned'] != 'true') {
        return unassigned;
      }
      return FakeReply(201, {..._house, ...req.data as Map});
    });
    await t.enterText(address, 'Мира, 2');
    await t.enterText(note, 'Ключ у диспетчера');
    await tapAndWaitForHttp(t, 'Сохранить');
    expect(find.text(reason), findsOneWidget);
    final creates = server.requests.where((r) => r.method == 'POST');
    expect(creates.single.queryParameters, isNot(contains('allow_unassigned')));
    expect(repo.local, isNull);
    await tapAndWaitForHttp(t, 'Сохранить без привязки');
    expect(creates, hasLength(2));
    expect(creates.last.data, creates.first.data);
    expect(find.byType(HouseFormDialog), findsNothing);
    expect(repo.local?.additionalData, {...footprint, 'notes': 'Ключ у диспетчера'});
  });

  testWidgets('Уточнение адреса в РСО не отправляет повторный запрос', (
    t,
  ) async {
    await open(t, create: true, mode: OrganizationFunction.rso);
    t.view.physicalSize = const Size(320, 700);
    await t.pumpAndSettle();
    server.on('POST', '/api/v1/locations/', (_) => unassigned);
    await t.enterText(address, 'Мира, 2');
    await tapAndWaitForHttp(t, 'Сохранить');
    expect(find.textContaining('в раздел «Снятые с баланса»'), findsOneWidget);
    await t.tap(find.text('Уточнить адрес'));
    await t.pumpAndSettle();
    expect(find.text('Мира, 2').hitTestable(), findsOneWidget);
    expect(server.requests.where((r) => r.method == 'POST'), hasLength(1));
    expect(repo.local, isNull);
  });

  testWidgets('Неполный адрес и ноль этажей исправляются до отправки', (
    t,
  ) async {
    await open(t, create: true, initialFloors: 0);
    await t.enterText(address, '  ');
    await tapAndWaitForHttp(t, 'Сохранить');
    expect(find.text('Укажите название или адрес дома'), findsOneWidget);
    await t.enterText(address, ' Мира, 2 ');
    await tapAndWaitForHttp(t, 'Сохранить');
    expect(find.text('Минимум 1 этаж'), findsOneWidget);
    expect(server.calls, isNot(contains('POST /api/v1/locations/')));
    await t.enterText(find.widgetWithText(TextFormField, '0'), '');
    await save(t);
    expect(repo.local?.name, 'Мира, 2');
    expect(repo.local?.floors, isNull);
  });

  testWidgets('Координаты проверяются и принимают десятичную запятую', (
    t,
  ) async {
    await open(t, create: true);
    await t.enterText(address, 'Мира, 2');
    final latitude = find.widgetWithText(TextFormField, '42.980000000000');
    await t.ensureVisible(latitude);
    await t.enterText(latitude, '91');
    await tapAndWaitForHttp(t, 'Сохранить');
    expect(find.text('Укажите число от −90 до 90'), findsOneWidget);
    expect(server.calls, isNot(contains('POST /api/v1/locations/')));
    await t.enterText(find.widgetWithText(TextFormField, '91'), '42,99');
    await save(t);
    expect(repo.local?.latitude, 42.99);
  });

  testWidgets('При ошибке контура показана причина из списка ошибок', (
    t,
  ) async {
    await open(t, create: true);
    const reason = 'Контур здания вырожден или содержит пересечение стен';
    server.on(
      'POST',
      '/api/v1/locations/',
      (_) => const FakeReply(400, {
        'detail': 'Validation Error',
        'errors': [
          {'field': 'additional_data', 'message': 'Value error, $reason'},
        ],
      }),
    );
    await t.enterText(find.byType(TextFormField).first, 'Мира, 2');
    await tapAndWaitForHttp(t, 'Сохранить');
    expect(find.text(reason), findsOneWidget);
    expect(find.textContaining('Validation Error'), findsNothing);
    expect(find.textContaining('DioException'), findsNothing);
    expect(find.text('Сохранить без привязки'), findsNothing);
  });

  testWidgets('Можно править только примечание и отменить выход', (t) async {
    await open(t);
    expect(find.text('Старый текст'), findsOneWidget);
    expect(find.text('Есть изменения'), findsNothing);
    await t.enterText(note, 'Новый текст');
    await t.pumpAndSettle();
    expect(find.text('Есть изменения'), findsOneWidget);
    await t.tap(find.byTooltip('Закрыть'));
    await t.pumpAndSettle();
    await t.tap(find.text('Продолжить правку'));
    await t.pumpAndSettle();
    await save(t);
    expect(repo.local?.additionalData, {..._meta, 'notes': 'Новый текст'});
    expect(repo.local?.floors, 8);
    expect(repo.local?.name, _house['name']);
    expect(server.requests.last.headers['If-Unmodified-Since'], _version);
  });

  testWidgets('Очистка отправляет пустую строку только после сохранения', (
    t,
  ) async {
    await open(t);
    await t.tap(clear);
    await t.pumpAndSettle();
    expect(clear, findsNothing);
    expect(repo.local, isNull);
    await save(t);
    expect(repo.local?.additionalData, {..._meta, 'notes': ''});
  });

  testWidgets('Право создавать дома не даёт править существующий дом', (
    t,
  ) async {
    await open(t, update: false);
    expect(note, findsNothing);
    expect(clear, findsNothing);
    expect(find.text('Сохранить'), findsNothing);
    expect(find.text('Копировать из базы'), findsNothing);
    expect(server.calls.where((call) => call.startsWith('PUT')), isEmpty);
  });

  const edit = {PermissionKey.savedLocationRead, PermissionKey.savedLocationUpdate};

  for (final offline in [false, true]) {
    testWidgets('Старая кнопка после отзыва не отправляет PUT и не ставит в очередь, офлайн = $offline', (t) async {
      final rights = ActionRights(edit);
      await open(t, rights: rights, offline: offline);
      expect(find.text('Копировать из базы'), findsNothing);
      final save = t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Сохранить')).onPressed!;
      rights.change({PermissionKey.savedLocationRead}, admin: true);
      save();
      await t.pumpAndSettle();
      expect(find.text('Сохранить'), findsNothing);
      expect(server.requests.where((r) => r.method != 'GET'), isEmpty);
      expect(repo.queued, isNull);
    });
  }

  testWidgets('После отзыва удаления обновление адреса не переходит к слиянию домов', (t) async {
    final rights = ActionRights({...edit, PermissionKey.savedLocationDelete});
    await open(t, rights: rights, initial: {..._house, 'id': 87, 'name': 'Мира, 87'});
    server.on('GET', '/api/v1/locations/', (_) => const FakeReply(200, [_house]));
    server.on('PUT', '/api/v1/locations/42', (_) {
      rights.change(edit);
      return const FakeReply(200, _house);
    });
    await tapAndWaitForHttp(t, 'Копировать из базы');
    await t.tap(find.text('Мира, 2').last);
    await t.pumpAndSettle();
    await tapAndWaitForHttp(t, 'Сохранить');
    expect(server.requests.where((r) => r.method != 'GET'), isEmpty);
    expect(find.textContaining('Исходный дом № 87 будет удалён'), findsOneWidget);
    await tapAndWaitForHttp(t, 'Объединить');
    expect(server.calls, contains('PUT /api/v1/locations/42'));
    expect(server.calls, isNot(contains('POST /api/v1/locations/merge')));
  });

  testWidgets('Обновление с сервера подставляет нетронутое примечание', (
    t,
  ) async {
    await open(t);
    incoming();
    await t.pumpAndSettle();
    expect(find.text('Другой сотрудник'), findsOneWidget);
    expect(find.text('Есть изменения'), findsNothing);
    await save(t);
    expect(repo.local?.additionalData?['notes'], 'Другой сотрудник');
  });

  testWidgets('При одновременной правке можно выбрать текст с сервера', (
    t,
  ) async {
    await open(t);
    await t.tap(clear);
    incoming();
    await t.pumpAndSettle();
    expect(
      t
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Сохранить'))
          .onPressed,
      isNull,
    );
    await t.tap(find.text('Принять с сервера'));
    await t.pumpAndSettle();
    expect(find.text('Другой сотрудник'), findsOneWidget);
    await save(t);
    expect(repo.local?.additionalData?['notes'], 'Другой сотрудник');
    expect(server.requests.last.headers['If-Unmodified-Since'], _next);
  });

  testWidgets('При выборе из базы остаётся примечание выбранного дома', (
    t,
  ) async {
    await open(t, create: true);
    await t.enterText(note, 'Черновик для другого дома');
    server.on(
      'GET',
      '/api/v1/locations/',
      (_) => const FakeReply(200, [_house]),
    );
    await tapAndWaitForHttp(t, 'Копировать из базы');
    await t.tap(find.text('Мира, 2').last);
    await t.pumpAndSettle();
    expect(find.text('Старый текст'), findsOneWidget);
    await save(t);
    expect(server.calls, contains('PUT /api/v1/locations/42'));
    expect(repo.local?.additionalData, _meta);
  });

  testWidgets('При конфликте сохраняются выбранный текст и новые данные дома', (
    t,
  ) async {
    await open(t);
    await t.enterText(note, 'Мой текст');
    incoming();
    await t.pumpAndSettle();
    expect(find.text('Мой текст'), findsOneWidget);
    await t.tap(find.text('Оставить мой ввод'));
    await t.pumpAndSettle();
    await save(t);
    expect(repo.local?.additionalData, {
      ..._meta,
      'notes': 'Мой текст',
      'address_source': 'ГИС',
    });
    expect(server.requests.last.headers['If-Unmodified-Since'], _next);
  });

  testWidgets('Без сети остаются фотографии и ЛС, пробелы очищают текст', (
    t,
  ) async {
    await open(t, offline: true);
    await t.enterText(note, '  \n ');
    await save(t);
    expect(repo.local?.photos?.single.id, 7);
    expect(repo.local?.accounts?.single.id, 4);
    expect(repo.queued?['additional_data'], {..._meta, 'notes': ''});
    expect(server.calls.where((call) => call.startsWith('PUT')), isEmpty);
  });
}
