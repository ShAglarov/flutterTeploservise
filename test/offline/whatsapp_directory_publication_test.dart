import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/offline_cache_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/offline_whatsapp.dart';

import 'fake_adapter.dart';

const _directory = OfflineCollections.whatsappDirectory;

class _Probe extends OfflineCacheStore {
  _Probe(super.db);
  final rowsWritten = <int>[];
  final elapsed = <int>[];
  void Function()? onPublish;
  Future<void> Function()? beforeCleanup;

  @override
  Future<void> discardDirectory(String? retired) async {
    await beforeCleanup?.call();
    await super.discardDirectory(retired);
  }

  Future<int> _changes() async =>
      (await database.customSelect('SELECT total_changes() AS n').getSingle()).read<int>('n');

  @override
  Future<bool> saveIfCurrent(String path, Object token, Future<void> Function() save) async {
    if (path != '/whatsapp') return super.saveIfCurrent(path, token, save);
    final timer = Stopwatch();
    final saved = await super.saveIfCurrent(path, token, () async {
      final before = await _changes();
      timer.start();
      onPublish?.call();
      await save();
      rowsWritten.add(await _changes() - before);
    });
    elapsed.add(timer.elapsedMicroseconds);
    return saved;
  }
}

void main() {
  late AppDatabase db;
  late SyncRepository repo;
  late _Probe store;
  late Dio dio;
  late OfflineCacheService service;
  late FakeAdapter server;
  var allowed = true;
  var revision = 'a';
  var count = 0;
  Map<String, dynamic> info() => {'count': count, 'watermark': revision};
  Future<void> refresh() async {
    await service.refreshKnownCollections({_directory}, manifest: {_directory: info()});
  }

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = SyncRepository(db);
    store = _Probe(db);
    server = FakeAdapter();
    dio = fakeDio(server);
    allowed = true;
    revision = 'a';
    count = 0;
    service = OfflineCacheService(
      dio: dio,
      store: store,
      repository: repo,
      hasPermission: (_) => allowed,
      refreshProfile: () async {},
    );
    server.on('GET', '/api/v1/sync/bootstrap', (req) {
      final start = req.queryParameters['cursor'] as int;
      final end = (start + 1000).clamp(0, count);
      return FakeReply(200, {
        'section': _directory,
        'items': [
          for (int id = start + 1; id <= end; id++)
            {
              'id': id,
              'account_id': id,
              'account_number': 'test-$id',
              'location_id': 1,
              'location_name': 'test',
              'gis_policy_version': revision,
              'has_phone': true,
              'wa_opted_in': false,
              'debt_amount': '33.01',
            },
        ],
        'has_more': end < count,
        'next_cursor': end,
      });
    });
  });
  tearDown(() async {
    service.dispose();
    dio.close();
    await db.close();
  });

  test('directory commit does not rewrite the snapshot in front of an incident', () async {
    count = const int.fromEnvironment('DIRECTORY_BENCH_ROWS', defaultValue: 2001);
    for (final tag in ['a', 'b']) {
      revision = tag;
      final entered = Completer<void>();
      store.onPublish = entered.complete;
      final download = refresh();
      await Future.any([entered.future, download]);
      expect(entered.isCompleted, isTrue);
      final wait = Stopwatch()..start();
      await repo.transaction(() => repo.saveIncidentOffline(create: IncidentCreate(title: 'test')));
      wait.stop();
      await download;
      expect(await store.countServerRecords(_directory), count);
      expect(await store.matchesRevision(_directory, info()), isTrue);
      expect((await store.getRecord(_directory, '$count'))?['gis_policy_version'], tag);
      // ignore: avoid_print
      print(
        'directory $tag ($count): commit=${store.elapsed.last}us incident=${wait.elapsedMicroseconds}us writes=${store.rowsWritten.last}',
      );
    }
    expect(await repo.getPendingChanges(), hasLength(2));
    expect(store.rowsWritten, everyElement(lessThan(10)));
  }, timeout: const Timeout(Duration(minutes: 2)));

  Future<int> pages() async =>
      (await db.customSelect("SELECT COUNT(*) AS n FROM cached_records WHERE collection GLOB 'wa-pages:*'").getSingle())
          .read<int>('n');

  Future<void> legacy() async {
    await store.putRecords(_directory, [
      for (var id = 1; id <= 1501; id++) OfflineRecord('$id', {'id': id, 'legacy': true}),
    ]);
    await store.markWarmed(_directory);
    await store.saveRevision(_directory, {'count': 1501, 'watermark': 'old'});
  }

  test('legacy rows stay readable until the last page, then only the new version is visible', () async {
    await legacy();
    count = 1001;
    final entered = Completer<void>();
    final release = Completer<void>();
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) async {
          if (response.requestOptions.queryParameters['cursor'] == 1000) {
            entered.complete();
            await release.future;
          }
          handler.next(response);
        },
      ),
    );
    final active = refresh();
    try {
      await entered.future;
      expect(await pages(), 1);
      expect(await store.getRecords(_directory), hasLength(1501));
      expect((await store.getRecord(_directory, '1'))?['legacy'], isTrue);
      expect(await store.countServerRecords(_directory), 1501);
      await repo.saveIncidentOffline(create: IncidentCreate(title: 'during staging'));
    } finally {
      release.complete();
      await active;
    }
    expect(store.rowsWritten.single, lessThan(10));
    expect(await pages(), 2);
    final reopened = OfflineCacheStore(db);
    expect(await reopened.matchesRevision(_directory, info()), isTrue);
    expect(await reopened.getRecord(_directory, '1501'), isNull);
    expect(await reopened.getRecord(_directory, '@pages'), isNull);
    expect(await reopened.collectionSavedAt(_directory, recordId: '1001'), isNotNull);
    expect(await reopened.collectionSavedAt(_directory, recordId: '1501'), isNull);
    expect(await reopened.getRecords(_directory, parentId: count), isEmpty);
    final rows = await reopened.watchRecords(_directory).first;
    expect(rows.map((e) => e['id']), [for (var i = 1; i <= count; i++) i]);
    expect(rows.any((e) => e.containsKey('legacy')), isFalse);
    await refresh();
    expect(server.calls, hasLength(2));
    expect(
      (await db
              .customSelect("SELECT count(*) AS n FROM cached_records WHERE collection='whatsapp_directory'")
              .getSingle())
          .read<int>('n'),
      1,
    );
  });

  test('offline filters, totals, page boundary, sparse IDs and empty snapshot', () async {
    await store.markWarmed(OfflineCacheStore.warmSection(OfflineCollections.whatsappCampaign)!);
    await store.markWarmed(OfflineCacheStore.warmSection(OfflineCollections.whatsappDelivery)!);
    count = 1003;
    await refresh();
    final recipients =
        await OfflineWhatsapp.resolve(store, '/whatsapp/recipients', {'skip': '999', 'limit': '2'}) as Map;
    expect(recipients['total'], count);
    expect(recipients['total_debt'], 33109.03);
    expect((recipients['items'] as List).map((e) => e['id']), [1000, 1001]);
    final monthly = await OfflineWhatsapp.resolve(store, '/whatsapp/monthly-report', {'search': 'test-1002'}) as Map;
    expect(monthly['total'], 1);
    expect(monthly['not_sent_account_ids'], [1002]);
    server.on(
      'GET',
      '/api/v1/sync/bootstrap',
      (_) => FakeReply(200, {
        'section': _directory,
        'has_more': false,
        'items': [
          if (count > 0) ...[
            {'id': 8},
            {'id': 700000},
            {'id': 700009},
          ],
        ],
      }),
    );
    revision = 'sparse';
    count = 3;
    await refresh();
    expect(await store.getRecord(_directory, '9'), isNull);
    expect(await store.getRecord(_directory, '700000'), {'id': 700000});
    expect(await store.getRecord(_directory, '700010'), isNull);
    expect(await pages(), 1);
    revision = 'empty';
    count = 0;
    await refresh();
    expect(await store.matchesRevision(_directory, info()), isTrue);
    expect(await store.getRecords(_directory), isEmpty);
    expect(await store.warmedAt(_directory), isNotNull);
    expect(await pages(), 0);
  });

  test('lost rights at publication roll back the alias and purge all contact pages on revocation', () async {
    count = 1;
    await refresh();
    final previous = info();
    count = 1003;
    revision = 'b';
    store.onPublish = () => allowed = false;
    await expectLater(refresh(), throwsStateError);
    expect(await store.getRecord(_directory, '1'), isNull);
    expect(await store.matchesRevision(_directory, previous), isFalse);
    expect(await store.warmedAt(_directory), isNull);
    expect(await pages(), 0);
  });

  test('revocation while waiting for a page purges both current and private rows', () async {
    count = 1;
    await refresh();
    final entered = Completer<void>();
    final release = Completer<void>();
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) async {
          if (response.requestOptions.queryParameters['cursor'] == 1000) {
            entered.complete();
            await release.future;
          }
          handler.next(response);
        },
      ),
    );
    count = 1001;
    revision = 'revoked';
    final active = expectLater(refresh(), throwsStateError);
    try {
      await entered.future;
      expect(await pages(), 2);
      allowed = false;
      await store.purgeRevoked({_directory});
      expect(await pages(), 0);
    } finally {
      release.complete();
      await active;
    }
    expect(await store.installedProjections({_directory}, full: false), isEmpty);
    expect(await store.getRecords(_directory), isEmpty);
    expect(await pages(), 0);
  });

  test('revision write failure keeps previous data and removes the failed generation', () async {
    count = 10;
    await refresh();
    final previous = info();
    await db.customStatement(
      "CREATE TRIGGER reject_revision BEFORE INSERT ON cached_records "
      "WHEN NEW.collection = 'bootstrap_revisions' BEGIN SELECT RAISE(ABORT, 'full'); END",
    );
    count = 1001;
    revision = 'b';
    await expectLater(refresh(), throwsA(predicate((e) => e.toString().contains('full'))));
    expect(await store.matchesRevision(_directory, previous), isTrue);
    expect(await store.getRecord(_directory, '1001'), isNull);
    expect((await store.getRecord(_directory, '1'))?['gis_policy_version'], 'a');
    expect(await pages(), 1);
  });

  test('expired abandoned pages are pruned but a live offline snapshot survives', () async {
    count = 2;
    await refresh();
    final abandoned = OfflineCacheStore.directoryStage('abandoned');
    await store.stageDirectoryPage(abandoned, 99, [
      {'id': 99},
    ]);
    expect(await pages(), 2);
    await db.customStatement("UPDATE cached_records SET saved_at=0 WHERE collection GLOB 'wa-pages:*'");
    await store.pruneHttp();
    expect(await pages(), 1);
    expect(await store.matchesRevision(_directory, info()), isTrue);
    expect(await store.getRecords(_directory), hasLength(2));
    await store.invalidateRecords(_directory);
    expect(await store.getRecords(_directory), isEmpty);
    expect(await pages(), 0);
  });

  test('missing page is a cache miss, not an empty or partial recipients report', () async {
    count = 1001;
    await refresh();
    await store.markWarmed(OfflineCacheStore.warmSection(OfflineCollections.whatsappCampaign)!);
    await store.markWarmed(OfflineCacheStore.warmSection(OfflineCollections.whatsappDelivery)!);
    await db.customStatement("DELETE FROM cached_records WHERE collection GLOB 'wa-pages:*' AND parent_id = 1");
    expect(await store.matchesRevision(_directory, info()), isFalse);
    expect(await OfflineWhatsapp.resolve(store, '/whatsapp/recipients', {}), isNull);
    await refresh();
    expect(await store.matchesRevision(_directory, info()), isTrue);
    expect(await store.getRecords(_directory), hasLength(count));
    await store.ensureOwner(11);
    final other = OfflineCacheStore(db, organizationId: 7, identity: (user: 22, org: 7, suffix: '', folder: ''));
    expect(await other.getRecords(_directory), isEmpty);
    await store.ensureOwner(22);
    expect(await pages(), 0);
    expect(await store.getRecord(_directory, '1'), isNull);
  });

  test('an incident commits while old pages are retained after a successful switch', () async {
    count = 1001;
    await refresh();
    revision = 'new';
    count = 1;
    final entered = Completer<void>();
    final release = Completer<void>();
    store.beforeCleanup = () async {
      entered.complete();
      await release.future;
    };
    final active = refresh();
    try {
      await entered.future;
      expect(await pages(), 3);
      await repo
          .transaction(() => repo.saveIncidentOffline(create: IncidentCreate(title: 'test')))
          .timeout(const Duration(seconds: 2));
      expect(await repo.getPendingChanges(), hasLength(1));
      expect(await store.matchesRevision(_directory, info()), isTrue);
      expect(await store.getRecord(_directory, '1001'), isNull);
      expect((await store.getRecords(_directory)).single['gis_policy_version'], 'new');
    } finally {
      release.complete();
      await active;
    }
    expect(await pages(), 1);
  });

  test('announcement permission removal suppresses reuse of a matching revision', () async {
    count = 2;
    await refresh();
    allowed = false;
    await refresh();
    expect(server.calls, hasLength(1));
    expect(await pages(), 0);
    expect(await store.warmedAt(_directory), isNull);
  });

  test('cancelled final page cannot overwrite the previous snapshot', () async {
    count = 1;
    await refresh();
    final previous = info();
    count = 1001;
    revision = 'cancelled';
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) async {
          if (response.requestOptions.queryParameters['cursor'] == 1000) {
            await store.invalidateHttpPrefixes({'/whatsapp'});
          }
          handler.next(response);
        },
      ),
    );
    await expectLater(refresh(), throwsStateError);
    expect(await pages(), 1);
    expect(await store.matchesRevision(_directory, previous), isTrue);
    expect((await store.getRecord(_directory, '1'))?['gis_policy_version'], 'a');
  });
}
