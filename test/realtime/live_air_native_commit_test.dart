import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/connection_native.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';

void main() {
  late AppDatabase db;
  late SyncRepository repo;
  late Directory dir;

  BoilerHouseResponse boiler(int id) => BoilerHouseResponse(
    id: id,
    address: 'К$id',
    latitude: 42.9,
    longitude: 47.5,
    createdAt: '2026-01-01T10:00:00Z',
  );

  Future<List<int>> read() async =>
      (await db.select(db.boilerHouses).get()).map((b) => b.backendId).toList()
        ..sort();

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pulse_native_commit_');
    db = AppDatabase.forTesting(openNativeCache(File('${dir.path}/test.db')));
    repo = SyncRepository(db);
    await repo.upsertBoilerHouses([boiler(1), boiler(12)]);
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  test(
    'WAL map removes the boiler on commit without waiting for another insert',
    () async {
      final ready = Completer<void>();
      final removed = Completer<void>();
      final snapshots = <List<int>>[];
      final watch = repo.watchAllBoilerHouses().listen((boilers) {
        final ids = boilers.map((row) => row.id).toList()..sort();
        snapshots.add(ids);
        if (!ready.isCompleted) ready.complete();
        if (!ids.contains(12) && !removed.isCompleted) removed.complete();
      });
      try {
        await ready.future.timeout(const Duration(seconds: 3));
        final staged = Completer<void>();
        final commit = Completer<void>();
        const scope = 'boiler_house';
        final write = repo.applySnapshotIfCurrent(
          scope,
          repo.snapshotVersion(scope),
          () async {
            await repo.deleteBoilerHouseCascade(12);
            staged.complete();
            await commit.future;
          },
        );
        try {
          await staged.future.timeout(const Duration(seconds: 3));
          // A separate WAL reader sees the previous committed state here.
          expect(await read(), [1, 12]);
        } finally {
          commit.complete();
          expect(await write, isTrue);
        }
        expect(await read(), [1]);
        await removed.future.timeout(
          const Duration(seconds: 2),
          onTimeout: () {
            fail('Committed [1], live map still sees $snapshots');
          },
        );
        expect(snapshots, [
          [1, 12],
          [1],
        ]);
      } finally {
        await watch.cancel();
      }
    },
  );

  test(
    'WAL keeps rolled-back data private and publishes a nested commit once',
    () async {
      var published = 0;
      final updates = db
          .tableUpdates(TableUpdateQuery.onTable(db.boilerHouses))
          .listen((_) => published++);
      try {
        await expectLater(
          db.transaction(() async {
            await repo.deleteBoilerHouseCascade(12);
            expect(await read(), [1]);
            throw StateError('superseded');
          }),
          throwsStateError,
        );
        expect(await read(), [1, 12]);
        // Drift can invalidate the query even on rollback. The reader
        // must still see both rows and no change while the writer is busy.
        final beforeCommit = published;
        await db.transaction(() async {
          await expectLater(
            db.transaction(() async {
              await repo.deleteBoilerHouseCascade(1);
              throw StateError('keep first boiler');
            }, requireNew: true),
            throwsStateError,
          );
          await repo.deleteBoilerHouseCascade(12);
          expect(await read(), [1]);
          expect(published, beforeCommit);
        });
        expect(await read(), [1]);
        expect(published, beforeCommit + 1);
      } finally {
        await updates.cancel();
      }
    },
  );
}
