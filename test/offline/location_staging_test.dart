import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/connection_native.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/location_directory.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/offline_cache_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/request_priority.dart';

Map<String, dynamic> _house(int id, {String? name}) => {
  'id': id,
  'name': name ?? 'Дом $id',
  'latitude': 45.0,
  'longitude': 48.0,
  'created_at': '2026-01-01T00:00:00Z',
};

class _PausedStore extends OfflineCacheStore {
  _PausedStore(super.db);
  final loadingSecond = Completer<void>();
  final resume = Completer<void>();
  final pages = <String>[];

  @override
  Future<Map<String, dynamic>?> getRecord(String collection, String id) async {
    if (collection.startsWith('stage:')) {
      pages.add(id);
      if (id == '1' && !loadingSecond.isCompleted) {
        loadingSecond.complete();
        await resume.future;
      }
    }
    return super.getRecord(collection, id);
  }
}

void main() {
  group('memory', () => _stagingTests(native: false));
  group('native WAL', () => _stagingTests(native: true));
}

void _stagingTests({required bool native}) {
  Directory? root;
  late AppDatabase db;
  late SyncRepository repo;
  late _PausedStore store;
  late OfflineCacheService service;
  late RequestPriority priority;
  late Dio dio;
  final offsets = <int>[];

  Future<String?> name(int id) async => (await (db.select(
    db.savedLocations,
  )..where((t) => t.backendId.equals(id))).getSingleOrNull())?.name;

  Future<void> cleanStage() async {
    expect(
      // TEMP is private to the writer connection.
      await db.transaction(
        () => db
            .customSelect(
              "SELECT name FROM sqlite_temp_master WHERE name LIKE 'houses_%'",
            )
            .get(),
      ),
      isEmpty,
    );
    expect(
      await db
          .customSelect(
            "SELECT 1 FROM cached_records WHERE collection LIKE 'stage:%'",
          )
          .get(),
      isEmpty,
    );
  }

  setUp(() async {
    if (native) root = await Directory.systemTemp.createTemp('pulse_staging_');
    db = AppDatabase.forTesting(
      native
          ? openNativeCache(File('${root!.path}/staging.db'))
          : NativeDatabase.memory(),
    );
    repo = SyncRepository(db);
    store = _PausedStore(db);
    priority = RequestPriority();
    await repo.saveMapDirectory(const LocationDirectory(1, {}));
    await repo.upsertSavedLocations([
      SavedLocationResponse.fromJson(_house(1, name: 'Старый')),
    ]);
    offsets.clear();
    dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (r, handler) {
            Object data;
            if (r.path == '/locations/count') {
              data = {
                'revision': 'one',
                'count': 501,
                'ids': 125751,
                'supports_delta': true,
              };
            } else {
              expect(r.path, '/locations/');
              final offset = r.queryParameters['skip'] as int;
              offsets.add(offset);
              data = [
                for (var i = offset + 1; i <= 501 && i <= offset + 500; i++)
                  _house(i),
              ];
            }
            handler.resolve(
              Response(requestOptions: r, data: data, statusCode: 200),
            );
          },
        ),
      );
    service = OfflineCacheService(
      dio: dio,
      repository: repo,
      store: store,
      priority: priority,
      hasPermission: (_) => true,
      refreshProfile: () async {},
    );
  });

  tearDown(() async {
    service.dispose();
    priority.dispose();
    dio.close();
    await db.close();
    await root?.delete(recursive: true);
  });

  test(
    'Запись инцидента доступна между подготовленными страницами без частичной публикации домов',
    () async {
      final visible = <int>[];
      final first = Completer<void>();
      final last = Completer<void>();
      final sub = db.select(db.savedLocations).watch().listen((rows) {
        visible.add(rows.length);
        if (!first.isCompleted) first.complete();
        if (rows.length == 501 && !last.isCompleted) last.complete();
      });
      addTearDown(sub.cancel);
      await first.future;
      final install = service.warmLocations();
      await store.loadingSecond.future.timeout(const Duration(seconds: 5));
      final write = repo.transaction(() async {
        await repo.enqueueChange(
          entityType: 'incident',
          entityId: -7,
          actionType: 'create',
          payload: {},
        );
        return (await name(1), await name(500));
      });
      try {
        expect(await write.timeout(const Duration(seconds: 1)), (
          'Старый',
          null,
        ));
      } finally {
        store.resume.complete();
        await install;
        await write;
      }
      expect(await name(1), 'Дом 1');
      expect(await name(501), 'Дом 501');
      expect(await repo.pendingIds('incident'), {-7});
      expect(offsets, [0, 500]);
      expect(store.pages, ['0', '1']);
      expect(
        (await store.getRecord(
          'offline_location_snapshots',
          'directory-v1',
        ))?['revision'],
        'one',
      );
      await last.future.timeout(const Duration(seconds: 1));
      expect(visible, [1, 501]);
      await cleanStage();
    },
  );

  test(
    'Долгая команда не заставляет заново загружать страницы и не блокирует фоновую установку',
    () async {
      final install = service.warmLocations();
      await store.loadingSecond.future.timeout(const Duration(seconds: 5));
      final release = Completer<void>();
      final live = priority.runLive(() => release.future);
      store.resume.complete();
      try {
        await install.timeout(const Duration(seconds: 2));
        expect(await name(501), 'Дом 501');
        expect(offsets, [0, 500]);
        expect(store.pages, ['0', '1']);
        await cleanStage();
      } finally {
        release.complete();
        await live;
      }
    },
  );

  test(
    'Более ранняя установка не откатывает уже опубликованный справочник',
    () async {
      final first = service.warmLocations();
      await store.loadingSecond.future.timeout(const Duration(seconds: 5));
      final stale = expectLater(first, throwsA(isA<SnapshotSuperseded>()));
      try {
        await service.warmLocations();
        expect(await name(501), 'Дом 501');
        await repo.upsertSavedLocations([
          SavedLocationResponse.fromJson(_house(501, name: 'Уже обновлён')),
        ]);
      } finally {
        store.resume.complete();
      }
      await stale;
      expect(await name(501), 'Уже обновлён');
      expect(
        (await store.getRecord(
          'offline_location_snapshots',
          'directory-v1',
        ))?['revision'],
        'one',
      );
      await cleanStage();
    },
  );

  for (final reason in ['отмене', 'правке дома', 'новом инциденте']) {
    test('При $reason сохраняются местные данные и прежняя версия', () async {
      if (reason == 'новом инциденте') {
        await repo.upsertSavedLocations([
          SavedLocationResponse.fromJson(_house(777)),
        ]);
      }
      final install = service.warmLocations();
      await store.loadingSecond.future.timeout(const Duration(seconds: 5));
      final failed = expectLater(install, throwsA(isA<SnapshotSuperseded>()));
      try {
        if (reason == 'правке дома') {
          await repo.saveLocationEditOffline(
            local: SavedLocationResponse.fromJson(_house(1, name: 'Правка')),
            payload: {'name': 'Правка'},
            baseVersion: '1',
          );
        } else if (reason == 'новом инциденте') {
          await db.customStatement(
            'INSERT INTO affected_houses(incident_id,saved_location_id) VALUES (-7,777)',
          );
        } else {
          service.cancel();
        }
      } finally {
        store.resume.complete();
      }
      await failed;
      expect(await name(1), reason == 'правке дома' ? 'Правка' : 'Старый');
      expect(await name(501), isNull);
      if (reason == 'правке дома') {
        expect(await repo.pendingIds('saved_location'), {1});
      }
      if (reason == 'новом инциденте') {
        expect(await name(777), 'Дом 777');
        expect((await db.select(db.affectedHouses).getSingle()).incidentId, -7);
      }
      expect(
        await store.getRecord('offline_location_snapshots', 'directory-v1'),
        isNull,
      );
      await cleanStage();
    });
  }

  test(
    'Изменения во время подготовки сохраняют локальные поля, очередь и снимки дома',
    () async {
      await db.customStatement(
        'UPDATE saved_locations SET tariff=77 WHERE backend_id=1',
      );
      final localId = (await db.select(db.savedLocations).getSingle()).id;
      await repo.upsertSavedLocations([
        SavedLocationResponse.fromJson(_house(2, name: 'Локальный')),
      ]);
      await db.customStatement(
        "INSERT INTO house_photos(backend_id,id,house_id,file_name,created_at,sha256) VALUES "
        "(-7,'local',1,'local',0,''),(8,'old',1,'old',0,''),(9,'protected',2,'protected',0,'')",
      );
      final installed = await repo.applyLocationPagesIfCurrent(
        0,
        2,
        (i) async {
          if (i == 1) {
            await repo.enqueueChange(
              entityType: 'saved_location',
              entityId: 2,
              actionType: 'update',
              payload: {},
            );
          }
          return (
            items: [
              SavedLocationResponse.fromJson({
                ..._house(i + 1),
                'photos': [
                  {'id': 100 + i, 'url': 'local/$i.jpg'},
                ],
                'additional_data': {'building_height_m': 20},
                'updated_at': '2026-03-04T00:00:00Z',
              }),
            ],
            deleted: <int>[],
          );
        },
        () async {},
        delta: false,
      );
      expect(installed, isTrue);
      final house = await (db.select(
        db.savedLocations,
      )..where((t) => t.backendId.equals(1))).getSingle();
      expect(house.id, localId);
      expect(house.tariff, 77);
      expect(house.name, 'Дом 1');
      expect(house.updatedAt?.toUtc(), DateTime.utc(2026, 3, 4));
      expect(house.additionalDataJson, '{"building_height_m":20}');
      expect(await name(2), 'Локальный');
      expect(
        (await db.select(db.housePhotos).get()).map((p) => p.backendId),
        unorderedEquals([-7, 9, 100]),
      );
      await cleanStage();
    },
  );

  test(
    'Ошибка после слияния дельты откатывает дома, фотографии и удаления',
    () async {
      await db.customStatement(
        "INSERT INTO house_photos(backend_id,id,house_id,file_name,created_at,sha256) VALUES (9,'old',1,'old',0,'')",
      );
      final result = repo.applyLocationPagesIfCurrent(
        0,
        2,
        (i) async => (
          items: [if (i == 1) SavedLocationResponse.fromJson(_house(2))],
          deleted: [if (i == 0) 1],
        ),
        () async {
          expect(await name(1), isNull);
          expect(await name(2), 'Дом 2');
          throw const FormatException('bad manifest');
        },
        delta: true,
      );
      await expectLater(result, throwsFormatException);
      expect(await name(1), 'Старый');
      expect(await name(2), isNull);
      expect((await db.select(db.housePhotos).getSingle()).backendId, 9);
      await cleanStage();
    },
  );
}
