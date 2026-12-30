import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:teploservice_flutter/models/legal_case_models.dart';
import 'package:teploservice_flutter/services/legal_case_service.dart';
import 'package:teploservice_flutter/services/offline_blob_store.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/sync_service.dart';

class _StubDeviceIdService extends DeviceIdService {
  _StubDeviceIdService() : super(SecureStorageService());

  @override
  Future<String> getDeviceId() async => 'legal-sync-test-device';
}

final _testRefProvider = Provider<Ref>((ref) => ref);

const _casePath = '/legal-cases/account/42';
const _filePath = '$_casePath/decision-file';
const _a = {
  'account_id': 42, 'cycle_number': 1, 'has_decision_file': true,
  'decision_file_original_name': 'решение.pdf',
  'decision_file_uploaded_at': '2026-04-04T12:17:30.000001Z',
};
final _b = {..._a, 'decision_file_uploaded_at': '2026-04-04T12:17:30.000002Z'};

class _Files implements HttpClientAdapter {
  int value = 1;
  final started = Completer<void>();
  Completer<void>? hold;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture,
  ) async {
    if (options.path == _casePath) {
      return ResponseBody.fromString(jsonEncode(_a), 200, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });
    }
    final content = options.path == _filePath ? value : 9;
    if (hold != null) {
      started.complete();
      await hold!.future;
    }
    return ResponseBody.fromBytes([content], 200, headers: {
      Headers.contentTypeHeader: ['application/pdf'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        deviceIdServiceProvider.overrideWithValue(_StubDeviceIdService()),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  group('Версия файла решения', () {
    late Dio dio;
    late DataSyncService sync;
    late RealtimeService realtime;
    late OfflineCacheStore store;
    late OfflineBlobStore blobs;
    late _Files adapter;
    late LegalCaseService service;
    late bool offline, readable;
    final a = LegalCaseSummary.fromJson(_a);
    final b = LegalCaseSummary.fromJson(_b);
    final missing = throwsA(isA<DioException>().having(
      (e) => e.message, 'сообщение', contains('Актуальной копии'),
    ));

    setUp(() {
      store = container.read(offlineCacheStoreProvider);
      blobs = OfflineBlobStore(db);
      final device = _StubDeviceIdService();
      realtime = RealtimeService(SecureStorageService(), device);
      sync = DataSyncService(
        container.read(_testRefProvider), container.read(syncRepositoryProvider), realtime, device,
      );
      offline = false;
      readable = true;
      adapter = _Files();
      dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))
        ..httpClientAdapter = adapter
        ..interceptors.add(OfflineCacheInterceptor(
          () => store, () => offline, canRead: (_) => readable,
        ));
      service = LegalCaseService(dio);
    });

    tearDown(() {
      dio.close();
      sync.dispose();
      realtime.dispose();
    });

    Future<void> change(int id, Map<String, dynamic>? card) async {
      expect(await sync.processAction({
        'id': id, 'entity_type': 'legal_case', 'entity_id': '7',
        'action_type': card == null ? 'delete' : 'update',
        'parent_id': 42, 'parent_type': 'account', 'organization_id': 1,
        'entity_data': ?card,
      }), isTrue);
    }

    Future<Uint8List> read(LegalCaseSummary summary, {bool inline = false}) async =>
        (await service.downloadDecisionFile(42, summary: summary, inline: inline)).bytes;

    test('замена с тем же именем и поздний GET не возвращают старые байты ни в одном варианте', () async {
      final card = await service.getAccountLegalCase(42);
      for (final inline in [true, false]) {
        expect(await read(card.summary, inline: inline), [1]);
      }
      final archive = await service.downloadEventArchivedDecisionFile(88, accountId: 42);
      expect(archive.bytes, [9]);
      await blobs.put('outbox:test:0', Uint8List.fromList([8]), pinned: true);
      adapter.hold = Completer<void>();
      final late = expectLater(read(a, inline: true), missing);
      await adapter.started.future;
      await change(1, _b);
      adapter.hold!.complete();
      await late;
      adapter.hold = null;
      offline = true;
      for (final inline in [true, false]) {
        expect(await blobs.get(a.decisionVersion!.key('test.invalid', inline: inline)), isNull);
        await expectLater(read(a, inline: inline), missing);
        await expectLater(read(b, inline: inline), missing);
      }
      expect((await blobs.get('outbox:test:0'))!.bytes, [8]);
      expect((await service.downloadEventArchivedDecisionFile(88, accountId: 42)).bytes, [9]);
      adapter.value = 2;
      for (final inline in [true, false]) {
        offline = false;
        expect(await read(b, inline: inline), [2]);
        offline = true;
        expect(await read(b, inline: inline), [2]);
        if (inline) await expectLater(read(b), missing);
      }
      await change(2, {..._b, 'recovery_status': 'recovered_auto'});
      expect(await read(b), [2]);
      readable = false;
      await expectLater(read(b), throwsA(isA<DioException>()));
    });

    test('смена цикла и удаление решения или всего дела убирают только активный файл', () async {
      await change(1, _a);
      expect(await read(a), [1]);
      final next = {..._a, 'cycle_number': 2};
      await change(2, next);
      final cycle = LegalCaseSummary.fromJson(next);
      offline = true;
      await expectLater(read(a), missing);
      await expectLater(read(cycle), missing);
      expect(await blobs.get(a.decisionVersion!.key('test.invalid', inline: false)), isNull);
      offline = false;
      expect(await read(cycle), [1]);
      await change(3, {...next, 'has_decision_file': false});
      offline = true;
      await expectLater(read(cycle), missing);
      await change(4, _b);
      offline = false;
      expect(await read(b), [1]);
      await change(5, null);
      offline = true;
      await expectLater(read(b), missing);
      expect(await blobs.get(b.decisionVersion!.key('test.invalid', inline: false)), isNull);
    });

    test('снимок без WS и старый ключ без версии не подменяют новое решение', () async {
      await change(1, _a);
      expect(await read(a), [1]);
      await store.putRecords('stage:test', [OfflineRecord('42', _b, parentId: 42)]);
      await store.publishStaged('stage:test', OfflineCollections.legalCase, {});
      final options = RequestOptions(path: _filePath, baseUrl: dio.options.baseUrl);
      await blobs.put('http:${OfflineCacheInterceptor.cacheKey(options)}', Uint8List.fromList([7]));
      offline = true;
      await expectLater(read(a), missing);
      await expectLater(read(b), missing);
      await expectLater(service.downloadDecisionFile(42), missing);
      await expectLater(read(LegalCaseSummary.fromJson({..._b, 'account_id': 43})), missing);
      offline = false;
      adapter.value = 2;
      expect(await read(b), [2]);
      offline = true;
      expect(await read(b), [2]);
    });

    test('поздний GET не пересекает границу базы даже при совпадении версий', () async {
      await change(1, _a);
      adapter.hold = Completer<void>();
      final late = expectLater(read(a), missing);
      await adapter.started.future;
      await db.close();
      db = AppDatabase.forTesting(NativeDatabase.memory());
      store = OfflineCacheStore(db);
      await store.putRecords(OfflineCollections.legalCase, [
        const OfflineRecord('42', _a, parentId: 42),
      ]);
      adapter.hold!.complete();
      await late;
      final key = a.decisionVersion!.key('test.invalid', inline: false);
      expect(await OfflineBlobStore(db).get(key), isNull);
    });

    test('при отзыве права в полёте ответ не выдаётся и не сохраняется', () async {
      await change(1, _a);
      adapter.hold = Completer<void>();
      final late = expectLater(read(a), throwsA(isA<DioException>()));
      await adapter.started.future;
      readable = false;
      adapter.hold!.complete();
      await late;
      expect(await blobs.get(a.decisionVersion!.key('test.invalid', inline: false)), isNull);
    });
  });

  test(
    'DataSyncService handles legal_case WS events: updates CachedRecords, merges into account, invalidates 7 HTTP prefixes, publishes typed event',
    () async {
      final bus = container.read(realtimeEventBusProvider);
      final cacheStore = container.read(offlineCacheStoreProvider);
      final repo = container.read(syncRepositoryProvider);
      final stubDevice = _StubDeviceIdService();
      final rt = RealtimeService(SecureStorageService(), stubDevice);
      final dataSync = DataSyncService(
        container.read(_testRefProvider),
        repo,
        rt,
        stubDevice,
      );

      // Прогреваем кэш аккаунта и все 7 связанных HTTP-эндпоинтов
      await cacheStore.putRecords(OfflineCollections.account, [
        const OfflineRecord('42', {
          'id': 42,
          'account_number': '100042',
          'fio': 'Магомедов Запир Гамидович',
          'has_court_decision': false,
        }),
      ]);

      const httpPaths = [
        '/legal-cases/',
        '/activity-monitor/',
        '/accounts/',
        '/payment-documents/',
        '/residents/',
        '/debt-notices/',
        '/action-logs/',
      ];
      for (final p in httpPaths) {
        await cacheStore.putHttp('GET:$p', p, '{"cached":true}', 200);
        expect(await cacheStore.getHttp('GET:$p'), isNotNull);
      }

      final events = <RealtimeDomainEvent>[];
      final sub = bus.all.listen(events.add);

      // 1) Событие: выставлено активное судебное решение
      await dataSync.processAction({
        'id': 9101,
        'entity_type': 'legal_case',
        'action_type': 'update',
        'entity_id': '7',
        'parent_type': 'account',
        'parent_id': 42,
        'organization_id': 1,
        'entity_data': {
          'id': 7,
          'account_id': 42,
          'cycle_number': 1,
          'stage': 'court_decision',
          'has_court_decision': true,
          'recovery_status': 'unrecovered',
          'is_active_court_decision': true,
          'is_recovered': false,
          'updated_at': '2026-12-04T11:00:00Z',
        },
      });
      await Future<void>.delayed(Duration.zero);

      expect(await repo.getSyncCursor(SyncService.cursorKey), 9101);

      final cachedLegal = await cacheStore.getRecord(
        OfflineCollections.legalCase,
        '42',
      );
      expect(cachedLegal, isNotNull);
      expect(cachedLegal!['stage'], 'court_decision');
      expect(cachedLegal['is_active_court_decision'], isTrue);

      final cachedAcc = await cacheStore.getRecord(
        OfflineCollections.account,
        '42',
      );
      expect(cachedAcc, isNotNull);
      expect(cachedAcc!['has_court_decision'], isTrue);
      expect(
        (cachedAcc['legal_case'] as Map<String, dynamic>)['stage'],
        'court_decision',
      );

      for (final p in httpPaths) {
        expect(
          await cacheStore.getHttp('GET:$p'),
          isNull,
          reason: 'HTTP cache prefix $p must be invalidated on legal_case event',
        );
      }

      expect(events.length, 1);
      expect(events.single.entityType, 'legal_case');
      expect(events.single.parentType, 'account');
      expect(events.single.parentId, 42);

      // 2) Событие: авто-взыскание после полной оплаты долга -> has_court_decision снимается
      await dataSync.processAction({
        'id': 9102,
        'entity_type': 'legal_case',
        'action_type': 'update',
        'entity_id': '7',
        'parent_type': 'account',
        'parent_id': 42,
        'organization_id': 1,
        'entity_data': {
          'id': 7,
          'account_id': 42,
          'cycle_number': 1,
          'stage': 'court_decision',
          'has_court_decision': true,
          'recovery_status': 'recovered_auto',
          'is_active_court_decision': false,
          'is_recovered': true,
          'updated_at': '2026-12-04T11:05:00Z',
        },
      });
      await Future<void>.delayed(Duration.zero);

      final updatedAcc = await cacheStore.getRecord(
        OfflineCollections.account,
        '42',
      );
      expect(updatedAcc!['has_court_decision'], isFalse);
      expect(
        (updatedAcc['legal_case'] as Map<String, dynamic>)['recovery_status'],
        'recovered_auto',
      );
      expect(events.length, 2);

      await sub.cancel();
      dataSync.dispose();
      rt.dispose();
    },
  );
}
