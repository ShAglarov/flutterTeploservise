import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/cached_tile_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/utils/offline_write.dart';
import 'package:teploservice_flutter/widgets/boiler_house_form_dialog.dart';
import 'package:teploservice_flutter/widgets/house_form_dialog.dart';

import 'support/action_rights.dart';

const _address = 'Учебная котельная 42';
const _read = {PermissionKey.boilerHouseRead};
const _edit = {..._read, PermissionKey.boilerHouseUpdate};
const _delete = {..._read, PermissionKey.boilerHouseDelete};
const _all = {..._edit, PermissionKey.boilerHouseDelete};
final _house = SavedLocationResponse(
  id: 8,
  name: 'Учебная, 8',
  latitude: 42.986,
  longitude: 47.507,
  boilerHouseId: 42,
  createdAt: '2026-01-01',
);

class _Map extends MapData {
  @override
  MapDataState build() => MapDataState(
    locations: [
      if (ref.watch(permissionStateProvider).hasPermission(PermissionKey.savedLocationRead)) _house,
    ],
    boilerHouses: [
      BoilerHouseResponse(
        id: 42,
        address: _address,
        latitude: 42.985,
        longitude: 47.505,
        createdAt: '2026-01-01',
      ),
    ],
  );
}

class _Boilers extends Fake implements BoilerHouseService {
  final deleted = <int>[];
  String? saved;

  @override
  Future<BoilerHouseResponse> updateBoilerHouse(
    int id,
    BoilerHouseUpdate update, {
    String? ifUnmodifiedSince,
    String? idempotencyKey,
  }) async {
    saved = update.address;
    return BoilerHouseResponse(
      id: id,
      address: saved!,
      latitude: 42.985,
      longitude: 47.505,
      createdAt: '2026-01-01',
    );
  }

  @override
  Future<void> deleteBoilerHouse(int id, {String? idempotencyKey}) async => deleted.add(id);

  @override
  Future<List<PhotoInfo>> getBoilerHousePhotos(int boilerHouseId) async => [];
}

class _Unread extends UnreadCountsNotifier {
  @override
  Map<int, int> build() => const {};
  @override
  Future<void> fetchAll() async {}
}

class _Users extends UsersNotifier {
  @override
  UsersState build() => UsersState();
}

class _Schedule extends Fake implements IncidentScheduleManager {}

class _Locations extends Fake implements LocationService {
  String? saved;

  @override
  Future<SavedLocationResponse> updateSavedLocation(
    int id,
    SavedLocationUpdate update, {
    String? ifUnmodifiedSince,
    String? idempotencyKey,
  }) async {
    saved = update.name;
    return SavedLocationResponse.fromJson({..._house.toJson(), 'name': saved});
  }
}

class _Repository extends Fake implements SyncRepository {
  String? queued;

  @override
  Future<void> saveLocationEditOffline({
    required SavedLocationResponse local,
    required Map<String, dynamic> payload,
    required String? baseVersion,
  }) async {
    queued = local.name;
  }

  @override
  Future<void> enqueueChange({
    required String entityType,
    int? entityId,
    required String actionType,
    required Map<String, dynamic> payload,
    int? priority,
    String? baseVersion,
  }) async {
    queued = payload['name'] as String;
  }

  @override
  Future<void> upsertBoilerHouses(List<BoilerHouseResponse> boilerHouses) async {}
}

Future<_Boilers> _open(
  WidgetTester tester,
  ActionRights rights, {
  bool wide = true,
  bool offline = false,
  bool canEditOffline = false,
  _Locations? locations,
  _Repository? repo,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = wide ? const Size(1280, 900) : const Size(393, 808);
  addTearDown(tester.view.reset);
  final tiles = CachedTileProviderManager.instance.tileProvider as CachedTileProvider;
  final blank = InterceptorsWrapper(
    onRequest: (req, handler) => handler.resolve(
      Response<List<int>>(requestOptions: req, data: TileProvider.transparentImage, statusCode: 200),
    ),
  );
  tiles.dio.interceptors.add(blank);
  addTearDown(() => tiles.dio.interceptors.remove(blank));
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (req, handler) =>
            handler.resolve(Response(requestOptions: req, data: [], statusCode: 200)),
      ),
    );
  addTearDown(dio.close);
  final boilers = _Boilers();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        syncRepositoryProvider.overrideWithValue(repo ?? _Repository()),
        locationServiceProvider.overrideWithValue(locations ?? _Locations()),
        boilerHouseServiceProvider.overrideWithValue(boilers),
        serverReachabilityProvider.overrideWithBuild((_, _) => ServerReachability.unreachable),
        isOfflineProvider.overrideWithValue(offline),
        canEditOfflineProvider.overrideWithValue(canEditOffline),
        resolvedMapTileSourceProvider.overrideWithValue(
          const MapTileConfig(urlTemplate: 'https://example.invalid/{z}/{x}/{y}.png'),
        ),
        currentOrganizationFunctionProvider.overrideWithBuild((_, _) => OrganizationFunction.both),
        mapDataProvider.overrideWith(_Map.new),
        appUpdateVersionProvider.overrideWithValue(null),
        unreadCountsProvider.overrideWith(_Unread.new),
        permissionStateProvider.overrideWith(() => rights),
        usersWithPresenceProvider.overrideWith(_Users.new),
        usersMapProvider.overrideWithValue(const AsyncData({})),
        boilerPhotosProvider.overrideWith((ref, id) => Stream.value(const [])),
        housePhotosProvider.overrideWith((ref, id) => Stream.value(const [])),
        incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
        allIncidentsProvider.overrideWith((ref) => Stream.value(const <IncidentResponse>[])),
        pendingCountsProvider.overrideWith((ref) => Stream.value(const PendingCounts())),
        syncActivityProvider.overrideWith((ref) => Stream.value(const SyncActivity(isSyncing: false))),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme.copyWith(
          textTheme: AppTheme.lightTheme.textTheme.apply(fontFamily: 'Roboto'),
        ),
        home: const MapScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text(_address), findsOneWidget);
  return boilers;
}

Future<void> _menu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Действия'));
  await tester.pumpAndSettle();
  expect(find.text('Открыть дома'), findsOneWidget);
  expect(find.text('Показать на карте'), findsOneWidget);
}

Future<void> _rename(WidgetTester tester, String oldName, String name) async {
  final field = find.byWidgetPredicate((w) => w is EditableText && w.controller.text == oldName);
  await tester.enterText(field, name);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Сохранить'));
  await tester.pumpAndSettle();
}

Future<void> _onlyMessage(WidgetTester tester, String expected) async {
  expect(find.text(expected), findsOneWidget);
  // Диалог и карта используют один ScaffoldMessenger. Второе сообщение
  // показывается только после исчезновения первого.
  ScaffoldMessenger.of(tester.element(find.byType(MapScreen))).hideCurrentSnackBar();
  await tester.pumpAndSettle();
  expect(find.text('Дом успешно обновлен'), findsNothing);
  expect(find.text('Котельная успешно обновлена'), findsNothing);
  expect(find.byType(SnackBar), findsNothing);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Roboto')
          ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf')))
        .load();
  });

  testWidgets('Котельная на широкой карте. Читатель не видит правку и удаление', (tester) async {
    await _open(tester, ActionRights(_read));
    await _menu(tester);
    expect(find.text('Редактировать'), findsNothing);
    expect(find.text('Удалить'), findsNothing);
  });

  testWidgets('Свайп котельной на iPhone учитывает изменение прав', (tester) async {
    final rights = ActionRights({..._read, PermissionKey.incidentRead});
    await _open(tester, rights, wide: false);
    await tester.drag(find.text(_address), const Offset(-210, 0));
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('bh_42'));
    expect(find.descendant(of: row, matching: find.text('Инциденты')), findsOneWidget);
    expect(find.text('Удалить'), findsNothing);
    expect(find.text('Редакт.'), findsNothing);
    rights.change(_read);
    await tester.pumpAndSettle();
    expect(row, findsNothing);
    for (final (grants, action, forbidden) in [
      (_edit, 'Редакт.', 'Удалить'),
      (_delete, 'Удалить', 'Редакт.'),
    ]) {
      rights.change(grants);
      await tester.pumpAndSettle();
      await tester.drag(find.text(_address), const Offset(-210, 0));
      await tester.pumpAndSettle();
      expect(find.text(action), findsOneWidget);
      expect(find.text(forbidden), findsNothing);
      rights.change(_read);
      await tester.pumpAndSettle();
      expect(row, findsNothing);
    }
  });

  for (final action in ['Редактировать', 'Удалить']) {
    testWidgets('Открытое меню котельной. «$action» блокируется при отзыве права', (tester) async {
      final rights = ActionRights(_all);
      await _open(tester, rights);
      await _menu(tester);
      expect(find.text(action), findsOneWidget);
      rights.change(action == 'Удалить' ? _edit : _delete);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(find.byType(BoilerHouseFormDialog), findsNothing);
      expect(find.text('Удалить котельную?'), findsNothing);
      await _menu(tester);
      expect(find.text(action), findsNothing);
      expect(find.text(action == 'Удалить' ? 'Редактировать' : 'Удалить'), findsOneWidget);
    });
  }

  testWidgets('Подтверждение удаления котельной требует действующего права', (tester) async {
    final rights = ActionRights(_delete);
    final boilers = await _open(tester, rights);
    for (final revoke in [true, false]) {
      rights.change(_delete);
      await tester.pumpAndSettle();
      await _menu(tester);
      await tester.tap(find.text('Удалить'));
      await tester.pumpAndSettle();
      expect(find.text('Удалить котельную?'), findsOneWidget);
      if (revoke) rights.change(_read);
      await tester.tap(find.text('Удалить').last);
      await tester.pumpAndSettle();
      expect(boilers.deleted, revoke ? isEmpty : [42]);
    }
  });

  testWidgets('Редактор с правом изменения может открыть форму котельной', (tester) async {
    await _open(tester, ActionRights(_edit));
    await _menu(tester);
    await tester.tap(find.text('Редактировать'));
    await tester.pumpAndSettle();
    expect(find.byType(BoilerHouseFormDialog), findsOneWidget);
  });

  for (final queued in [true, false]) {
    final mode = queued ? 'очередь' : 'подтверждение сервера';
    testWidgets('Карта → котельная → карточка дома → правка онлайн. Только $mode', (tester) async {
      final repo = _Repository();
      final locations = _Locations();
      final rights = ActionRights({
        ..._read,
        PermissionKey.savedLocationRead,
        PermissionKey.savedLocationUpdate,
      });
      await _open(tester, rights, repo: repo, locations: locations, canEditOffline: queued);
      await tester.tap(find.text(_address));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(_house.name, findRichText: true).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Действия').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'Редактировать дом'));
      await tester.pumpAndSettle();
      expect(find.byType(HouseFormDialog), findsOneWidget);
      const name = 'Учебная, 8А';
      await _rename(tester, _house.name, name);
      expect(find.byType(HouseFormDialog), findsNothing);
      expect(repo.queued, queued ? name : null);
      expect(locations.saved, queued ? null : name);
      await _onlyMessage(tester, queued ? offlineSavedMessage : 'Дом успешно обновлен');
    });

    testWidgets('Правка котельной с карты. Только $mode', (tester) async {
      final repo = _Repository();
      final boilers = await _open(
        tester,
        ActionRights(_edit),
        repo: repo,
        offline: queued,
        canEditOffline: true,
      );
      await _menu(tester);
      await tester.tap(find.text('Редактировать'));
      await tester.pumpAndSettle();
      const name = 'Обновлённая котельная';
      await _rename(tester, _address, name);
      expect(find.byType(BoilerHouseFormDialog), findsNothing);
      expect(repo.queued, queued ? name : null);
      expect(boilers.saved, queued ? null : name);
      await _onlyMessage(
        tester,
        queued ? 'Сохранено локально. Синхронизация при восстановлении сети.' : 'Котельная успешно обновлена',
      );
    });
  }
}
