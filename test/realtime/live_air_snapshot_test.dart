import 'dart:async';

import 'package:dio/dio.dart' show InterceptorsWrapper;
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/location_directory.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';

import '../offline/fake_adapter.dart';

final _ref = Provider<Ref>((ref) => ref);

class _Permissions extends PermissionStateNotifier {
  void revoke() => state = const PermissionSnapshot(isLoaded: true);

  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationRead: true,
      PermissionKey.boilerHouseRead: true,
      PermissionKey.equipmentRead: true,
    },
  );
}

const _house = 'saved_location';
const _boiler = 'boiler_house';
const _paths = {_house: '/api/v1/locations/21', _boiler: '/api/v1/boiler-houses/8'};
const _ids = {_house: 21, _boiler: 8};

Map<String, dynamic> _row(String type, String label) => {
  'id': _ids[type],
  if (type == _house) ...{'name': label, 'boiler_house_id': 8} else 'address': label,
  'latitude': 42.9,
  'longitude': 47.5,
  'created_at': '2026-01-01T10:00:00Z',
};

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late SyncRepository repo;
  late FakeAdapter server;
  late DataSyncService sync;
  late RealtimeService ws;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    server = FakeAdapter();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        isOfflineProvider.overrideWithValue(false),
        dioProvider.overrideWithValue(fakeDio(server)),
        permissionStateProvider.overrideWith(_Permissions.new),
      ],
    );
    final device = DeviceIdService(SecureStorageService());
    ws = RealtimeService(SecureStorageService(), device);
    repo = container.read(syncRepositoryProvider);
    sync = DataSyncService(container.read(_ref), repo, ws, device);
    await repo.saveMapDirectory(const LocationDirectory(87858, {}));
  });

  tearDown(() async {
    sync.dispose();
    ws.dispose();
    container.dispose();
    await db.close();
  });

  Future<void> apply(String type, int head) => sync.applyCommittedScopes(
    {type},
    entityIds: {
      type: {'${_ids[type]}'},
    },
    actionHead: head,
    recovery: false,
  );
  Future<void> priority(String type) => sync.refreshPriority(
    {type},
    {
      type: {'${_ids[type]}'},
    },
    () => true,
  );
  Future<List<String>> values(String type) async => type == _house
      ? (await repo.watchAllLocations(forMap: true).first).map((e) => e.name).toList()
      : (await repo.watchAllBoilerHouses().first).map((e) => e.address).toList();

  test('priority boiler removal does not restart the initial map-only directory', () async {
    final finish = repo.beginMapLoad();
    final entered = Completer<void>();
    final release = Completer<void>();
    final dio = container.read(dioProvider);
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) async {
          if (response.requestOptions.path == '/locations/' && !entered.isCompleted) {
            entered.complete();
            await release.future;
          }
          handler.next(response);
        },
      ),
    );
    server.on(
      'GET',
      '/api/v1/locations/count',
      (_) => const FakeReply(200, {
        'count': 87858,
        'active_count': 87858,
        'supports_map_only': true,
        'boiler_counts': {'8': 1},
      }),
    );
    server.on('GET', '/api/v1/locations/', (request) {
      expect(request.queryParameters['map_only'], isTrue);
      return FakeReply(200, [_row(_house, 'initial')]);
    });
    server.on('GET', _paths[_boiler]!, (_) => const FakeReply(404));
    final loading = LocationService(dio, repo).refreshMapLocations();
    try {
      await entered.future.timeout(const Duration(seconds: 2));
      await priority(_boiler).timeout(const Duration(seconds: 2));
      expect(await repo.getSyncCursor('realtime:row:boiler_house:8'), isNull);
    } finally {
      release.complete();
      await loading.whenComplete(finish);
    }
    await apply(_boiler, 44);
    expect((await repo.watchAllLocations(forMap: true).first).single.boilerHouseId, isNull);
    expect(await repo.getSyncCursor('realtime:row:boiler_house:8'), 44);
    expect(server.calls, [
      'GET /api/v1/locations/count',
      'GET /api/v1/locations/',
      'GET /api/v1/boiler-houses/8',
      'GET /api/v1/boiler-houses/8',
    ]);
  });

  test('ordered boiler delete still detaches the house if the map opens during its GET', () async {
    server.on('GET', _paths[_house]!, (_) => FakeReply(200, _row(_house, 'initial')));
    await apply(_house, 40);
    server.on('GET', _paths[_boiler]!, (_) => FakeReply(200, _row(_boiler, 'before')));
    await apply(_boiler, 41);
    server.on('GET', _paths[_boiler]!, (_) {
      if (server.calls.length == 3) repo.invalidateSnapshot(_boiler);
      return FakeReply(200, _row(_boiler, 'renamed'));
    });
    await apply(_boiler, 42);
    expect(await values(_boiler), ['renamed']);
    void Function()? finish;
    server.on('GET', _paths[_boiler]!, (_) {
      finish = repo.beginMapLoad();
      return const FakeReply(410);
    });
    try {
      await apply(_boiler, 43);
      expect(await values(_boiler), isEmpty);
      expect((await repo.watchAllLocations(forMap: true).first).single.boilerHouseId, isNull);
      expect(await repo.getSyncCursor('realtime:row:boiler_house:8'), 43);
    } finally {
      finish?.call();
    }
  });

  test('Deleting a boiler and its equipment together never leaves a pin after an invalidated response', () async {
    final path = _paths[_boiler]!;
    server.on('GET', path, (_) => FakeReply(200, _row(_boiler, 'K2')));
    await apply(_boiler, 41);
    expect(await values(_boiler), ['K2']);
    const effects = {
      'action_log': {'42'},
      'boiler_equipment_unit': {'7'},
      'boiler_house': {'8'},
      'equipment_boiler': {'8'},
    };
    await repo.updateSyncCursor('equipment:detail:7', 1);
    var requests = 0;
    server.on('GET', path, (_) {
      if (++requests == 1) repo.invalidateSnapshot(_boiler);
      return const FakeReply(404);
    });
    final update = repo.watchAllBoilerHouses().firstWhere((rows) => rows.isEmpty);
    await sync.applyCommittedScopes(effects.keys.toSet(), entityIds: effects, actionHead: 42, recovery: false);
    await update.timeout(const Duration(seconds: 2));
    expect(await values(_boiler), isEmpty);
    expect(requests, 2);
    expect(await repo.getSyncCursor('realtime:row:boiler_house:8'), 42);
    expect(
      server.calls,
      containsAll(['GET /api/v1/equipment/boiler-houses/8/summary', 'GET /api/v1/equipment/units/7']),
    );
  });

  test('Opening map cannot resurrect К6 from a full boiler page started before priority deletion', () async {
    final finish = repo.beginMapLoad();
    final entered = Completer<void>();
    final release = Completer<void>();
    final dio = container.read(dioProvider);
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) async {
          if (response.requestOptions.path == '/boiler-houses/' && !entered.isCompleted) {
            entered.complete();
            await release.future;
          }
          handler.next(response);
        },
      ),
    );
    final path = _paths[_boiler]!;
    const list = '/api/v1/boiler-houses/';
    final old = _row(_boiler, 'К6');
    server.on('GET', path, (_) => FakeReply(200, old));
    await priority(_boiler);
    expect(await values(_boiler), ['К6']);
    server.on('GET', list, (_) => FakeReply(200, [old]));
    final loading = container.read(boilerHouseServiceProvider).getAllBoilerHouses();
    try {
      await entered.future.timeout(const Duration(seconds: 2));
      server.on('GET', list, (_) => const FakeReply(200, []));
      server.on('GET', path, (_) => const FakeReply(404));
      await priority(_boiler);
      expect(await values(_boiler), isEmpty);
    } finally {
      release.complete();
      await loading.whenComplete(finish);
    }
    expect(await values(_boiler), isEmpty);
    expect(await loading, isEmpty);
  });

  test('Live map drops the renamed boiler after its last house, photos and equipment', () async {
    await db.customStatement('PRAGMA foreign_keys = ON');
    final visible = StreamController<List<String>>.broadcast();
    addTearDown(visible.close);
    final sub = container.listen(filteredMapDataProvider, (_, next) {
      visible.add([for (final item in next.boilerHouses) item.address]);
    }, fireImmediately: true);
    addTearDown(sub.close);

    Future<void> rendered(List<String> labels, Future<void> Function() change) async {
      final shown = visible.stream.firstWhere((rows) => listEquals(rows, labels));
      await change();
      await shown.timeout(const Duration(seconds: 2));
      expect(await values(_boiler), labels);
    }

    server.on('GET', _paths[_boiler]!, (_) => FakeReply(200, _row(_boiler, 'К5')));
    await rendered(['К5'], () => apply(_boiler, 40));
    server.on('GET', _paths[_house]!, (_) => FakeReply(200, _row(_house, 'Учебная')));
    await apply(_house, 41);
    server.on('GET', _paths[_house]!, (_) => const FakeReply(404));
    await apply(_house, 42);
    server.on('GET', _paths[_boiler]!, (_) => FakeReply(200, _row(_boiler, 'К6')));
    await rendered(['К6'], () => apply(_boiler, 43));

    await db
        .into(db.boilerPhotos)
        .insert(
          BoilerPhotosCompanion.insert(
            id: 'photo',
            fileName: 'photo.jpg',
            backendId: const Value(11),
            boilerHouseId: const Value(8),
          ),
        );
    await db
        .into(db.boilerEquipmentUnitsLocal)
        .insert(
          BoilerEquipmentUnitsLocalCompanion.insert(
            localUuid: 'boiler',
            name: 'Котёл',
            backendId: const Value(7),
            boilerHouseId: 8,
          ),
        );
    const effects = {
      'action_log': {'44'},
      'boiler_equipment_unit': {'7'},
      'boiler_house': {'8'},
      'equipment_boiler': {'8'},
    };
    server.on('GET', _paths[_boiler]!, (_) => const FakeReply(404));
    await rendered(
      [],
      () => sync.applyCommittedScopes(effects.keys.toSet(), entityIds: effects, actionHead: 44, recovery: false),
    );
    expect(await db.select(db.boilerPhotos).get(), isEmpty);
    expect(await db.select(db.boilerEquipmentUnitsLocal).get(), isEmpty);
    expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
  });

  for (final type in _ids.keys) {
    final path = _paths[type]!;
    final id = _ids[type]!;
    final cursor = 'realtime:row:$type:$id';
    final photos = 'realtime:photos:$type:$id';

    test('$type installs a fresh point before committing despite concurrent invalidation', () async {
      server.on('GET', path, (_) {
        final first = server.calls.length == 1;
        if (first) repo.invalidateSnapshot(type);
        return FakeReply(200, _row(type, first ? 'stale' : 'fresh'));
      });
      await apply(type, 41);
      expect(await values(type), ['fresh']);
      if (type == _house) {
        expect((await repo.watchAllLocations(forMap: true).first).single.boilerHouseId, 8);
      }
      expect(await repo.getSyncCursor(cursor), 41);
      expect(await repo.getSyncCursor(photos), 41);
      expect(server.calls, ['GET $path', 'GET $path']);
      expect(server.requests.every((r) => r.extra[offlineNoStoreExtraKey] == true), isTrue);
    });

    test('$type retries a discarded delete, older action cannot restore the point', () async {
      server.on('GET', path, (_) => FakeReply(200, _row(type, 'before')));
      await apply(type, 41);
      expect(await values(type), ['before']);
      server.on('GET', path, (_) {
        if (server.calls.length == 2) repo.invalidateSnapshot(type);
        return const FakeReply(404);
      });
      await apply(type, 43);
      expect(await values(type), isEmpty);
      expect(await repo.getSyncCursor(cursor), 43);
      expect(
        await sync.processAction({
          'id': 42,
          'entity_type': type,
          'entity_id': '$id',
          'action_type': 'update',
          'entity_data': _row(type, 'late'),
        }),
        isTrue,
      );
      expect(await values(type), isEmpty);
      expect(server.calls, List.filled(3, 'GET $path'));
    });

    test('$type cannot acknowledge a succession of stale GETs or hold the next event', () async {
      final events = <String>[];
      final sub = container.read(realtimeEventBusProvider).all.listen((e) => events.add(e.entityType));
      addTearDown(sub.cancel);
      server.on('GET', path, (_) {
        repo.invalidateSnapshot(type);
        return FakeReply(200, _row(type, 'discard'));
      });
      await expectLater(apply(type, 41), throwsA(isA<SnapshotSuperseded>()));
      expect(await repo.getSyncCursor(cursor), isNull);
      expect(await repo.getSyncCursor(photos), isNull);
      expect(await values(type), isEmpty);
      expect(events, isEmpty);
      expect(server.calls, List.filled(3, 'GET $path'));
      server.on('GET', path, (_) => FakeReply(200, _row(type, 'accepted')));
      await apply(type, 42).timeout(const Duration(seconds: 2));
      expect(await values(type), ['accepted']);
      expect(await repo.getSyncCursor(cursor), 42);
    });

    test('$type priority delete overtakes an old positive GET while the map opens', () async {
      final finish = repo.beginMapLoad();
      final entered = Completer<void>();
      final release = Completer<void>();
      final version = repo.snapshotVersion(type);
      container
          .read(dioProvider)
          .interceptors
          .add(
            InterceptorsWrapper(
              onResponse: (response, handler) async {
                if (!entered.isCompleted) {
                  entered.complete();
                  await release.future;
                }
                handler.next(response);
              },
            ),
          );
      server.on('GET', path, (_) => FakeReply(200, _row(type, 'old')));
      final first = priority(type);
      try {
        await entered.future.timeout(const Duration(seconds: 2));
        server.on('GET', path, (_) => const FakeReply(404));
        await priority(type).timeout(const Duration(seconds: 2));
      } finally {
        release.complete();
        finish();
        await first;
      }
      expect(await values(type), isEmpty);
      expect(await repo.getSyncCursor(cursor), isNull);
      expect(repo.snapshotVersion(type), version);
      expect(server.calls, ['GET $path', 'GET $path']);
    });

    test('$type a late 404 cannot delete a newer successful point during startup', () async {
      final finish = repo.beginMapLoad();
      final entered = Completer<void>();
      final release = Completer<void>();
      container
          .read(dioProvider)
          .interceptors
          .add(
            InterceptorsWrapper(
              onError: (error, handler) async {
                if (!entered.isCompleted) {
                  entered.complete();
                  await release.future;
                }
                handler.next(error);
              },
            ),
          );
      server.on('GET', path, (_) => const FakeReply(404));
      final first = priority(type);
      try {
        await entered.future.timeout(const Duration(seconds: 2));
        server.on('GET', path, (_) => FakeReply(200, _row(type, 'new')));
        await priority(type).timeout(const Duration(seconds: 2));
      } finally {
        release.complete();
        finish();
        await first;
      }
      expect(await values(type), ['new']);
      expect(await repo.getSyncCursor(cursor), isNull);
      expect(server.calls, ['GET $path', 'GET $path']);
    });

    test('$type permission loss discards the in-flight point without retrying', () async {
      server.on('GET', path, (_) {
        (container.read(permissionStateProvider.notifier) as _Permissions).revoke();
        return FakeReply(200, _row(type, 'revoked'));
      });
      await expectLater(apply(type, 41), throwsA(isA<SnapshotSuperseded>()));
      expect(await values(type), isEmpty);
      expect(await repo.getSyncCursor(cursor), isNull);
      expect(await repo.getSyncCursor(photos), isNull);
      expect(server.calls, ['GET $path']);
    });

    test('$type stale detail cannot undo a confirmed deletion', () async {
      final entered = Completer<void>();
      final release = Completer<void>();
      container
          .read(dioProvider)
          .interceptors
          .add(
            InterceptorsWrapper(
              onResponse: (response, handler) async {
                entered.complete();
                await release.future;
                handler.next(response);
              },
            ),
          );
      server.on('GET', path, (_) => FakeReply(200, _row(type, 'old')));
      final read = type == _house
          ? container.read(locationServiceProvider).getSavedLocation(id, requireServer: true)
          : container.read(boilerHouseServiceProvider).getBoilerHouse(id, requireServer: true);
      final rejected = expectLater(read, throwsA(isA<SnapshotSuperseded>()));
      try {
        await entered.future.timeout(const Duration(seconds: 2));
        if (type == _house) {
          await repo.deleteSavedLocation(id);
        } else {
          await repo.deleteBoilerHouseCascade(id);
        }
      } finally {
        release.complete();
      }
      await rejected;
      expect(await values(type), isEmpty);
    });

    test('$type preserves a local edit without writing a false point watermark', () async {
      server.on('GET', path, (_) => FakeReply(200, _row(type, 'local')));
      await apply(type, 41);
      await db
          .into(db.pendingChanges)
          .insert(
            PendingChangesCompanion.insert(
              actionType: 'update',
              entityType: type,
              entityId: Value(id),
              createdAt: DateTime.now(),
            ),
          );
      server.on('GET', path, (_) => FakeReply(200, _row(type, 'remote')));
      await apply(type, 42);
      server.on('GET', path, (_) => const FakeReply(404));
      await apply(type, 43);
      expect(
        await sync.processAction({'id': 43, 'entity_type': type, 'entity_id': '$id', 'action_type': 'delete'}),
        isTrue,
      );
      expect(await values(type), ['local']);
      expect(await repo.getSyncCursor(cursor), 41);
      expect(await repo.getSyncCursor(photos), 41);
    });
  }
}
