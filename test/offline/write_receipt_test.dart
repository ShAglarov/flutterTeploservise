import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/services/billing_creation.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/cashier_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/offline_mutation_router.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/write_receipt.dart';
import 'package:teploservice_flutter/utils/delivery_retry.dart';
import 'fake_adapter.dart';

void main() {
  const scope = OutboxActorScope(organizationId: 7, userId: 4);
  late AppDatabase db;
  late OfflineOutboxRepository repo;
  late FakeAdapter server;
  late Dio dio;
  late OutboxSyncService worker;
  late bool mayQueue;

  Future<List<OfflineOutboxDb>> pending() =>
      repo.getUnsyncedForOrganization(7, userId: 4);

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = OfflineOutboxRepository(db);
    server = FakeAdapter();
    mayQueue = false;
    dio = fakeDio(server);
    dio.interceptors.addAll([
      OfflineMutationInterceptor(
        repository: () => repo,
        cache: () => OfflineCacheStore(db),
        actor: () => scope,
        offline: () => false,
        canEdit: () => mayQueue,
        hasPermission: (_) => true,
        preferQueue: true,
      ),
      WriteReceiptInterceptor(
        repository: () => repo,
        actor: () => scope,
        online: () => true,
        allowReplay: () => mayQueue,
      ),
    ]);
    worker = OutboxSyncService(
      repository: repo,
      dio: dio,
      actorScope: () => scope,
      isServerUnreachable: () => false,
      canReplay: () => mayQueue,
      probeServer: () async => true,
    );
  });

  tearDown(() async {
    worker.dispose();
    await worker.whenIdle;
    dio.close();
    await db.close();
  });

  const version = '2026-06-07T08:09:10.123456+03:00';
  test('Нулевая дробь времени ЛС и ПД не разрешает затереть правки той же секунды', () async {
    const time = '2026-03-01T04:05:06';
    server.on('DELETE', '/api/v1/accounts/9', (_) => const FakeReply(204));
    server.on('DELETE', '/api/v1/payment-documents/9', (_) => const FakeReply(204));
    for (final zone in ['', 'Z', '+03:00', '-05:00']) {
      await LocationService(dio, SyncRepository(db)).deleteAccount(9, ifUnmodifiedSince: '$time$zone');
      expect(server.requests.last.headers['If-Unmodified-Since'], '$time.000000$zone');
      await CashierService(dio).deleteDocument(9, ifUnmodifiedSince: '$time$zone');
      expect(server.requests.last.headers['If-Unmodified-Since'], '$time.000000$zone');
    }
    expect(await pending(), isEmpty);
  });

  for (final route in ['boiler-houses', 'locations', 'incidents']) {
    for (final legacy in [true, false]) {
      test('Квитанция DELETE $route после разрыва, старая очередь=$legacy', () async {
        mayQueue = true;
        server.on('DELETE', '/api/v1/$route/9', (_) => const FakeReply.offline());
        await expectLater(dio.delete('/$route/9', options: Options(
          headers: {if (!legacy) 'If-Unmodified-Since': version},
        )), throwsA(isA<DioException>()));
        final row = (await pending()).single;
        server.on('GET', '/api/v1/sync/write-receipt', (_) => const FakeReply(200, {'state': 'unknown'}));
        server.on('DELETE', '/api/v1/$route/9', (_) => const FakeReply(204));
        expect(await worker.syncNow(), legacy ? 0 : 1);
        final requests = server.requests.where((r) => r.method == 'DELETE');
        expect(requests, hasLength(legacy ? 1 : 2));
        if (!legacy) {
          expect(requests.last.headers['If-Unmodified-Since'], version);
          expect(requests.last.headers['Idempotency-Key'], row.idempotencyKey);
        }
      });
    }
  }

  test('Потерянный ответ DELETE ЛС сохраняет версию и ключ без второй очереди', () async {
    mayQueue = true;
    server.on('DELETE', '/api/v1/accounts/9', (_) => const FakeReply.offline());
    await expectLater(
      LocationService(dio, SyncRepository(db)).deleteAccount(9, ifUnmodifiedSince: version),
      throwsA(isA<DioException>()),
    );
    final row = (await pending()).single;
    expect(row.operationType, OutboxOperationType.foreground);
    expect(jsonDecode(row.payloadJson)['version'], version);
    server.on('GET', '/api/v1/sync/write-receipt', (_) => const FakeReply(200, {'state': 'unknown'}));
    server.on('DELETE', '/api/v1/accounts/9', (_) => const FakeReply(204));
    expect(await worker.syncNow(), 1);
    final requests = server.requests.where((r) => r.method == 'DELETE');
    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(request.headers['Idempotency-Key'], row.idempotencyKey);
      expect(request.headers['If-Unmodified-Since'], version);
    }
    expect(await pending(), isEmpty);
  });

  test('У удаления ПД после обрыва проверяется только квитанция', () async {
    mayQueue = true;
    server.on('DELETE', '/api/v1/payment-documents/9', (_) => const FakeReply.offline());
    await expectLater(CashierService(dio).deleteDocument(9, ifUnmodifiedSince: version),
        throwsA(isA<DioException>()));
    expect(server.requests.single.headers['If-Unmodified-Since'], version);
    expect(jsonDecode((await pending()).single.payloadJson)['replay'], isNull);
    server.on('GET', '/api/v1/sync/write-receipt', (_) => const FakeReply(200, {'state': 'unknown'}));
    expect(await worker.syncNow(), 0);
    expect(server.calls, ['DELETE /api/v1/payment-documents/9', 'GET /api/v1/sync/write-receipt']);
    expect((await pending()).single.status, OutboxStatus.failedNeedsReview);
  });

  test('Старая квитанция ЛС без версии не даёт разрешения на повтор DELETE', () async {
    mayQueue = true;
    await repo.reserveForeground(
      scope: scope, key: 'reserved-account-9', method: 'DELETE', path: '/accounts/9',
      payload: {'endpoint': 'DELETE /api/v1/accounts/9', 'replay': true},
    );
    worker.start(syncImmediately: false);
    server.on('GET', '/api/v1/sync/write-receipt', (_) => const FakeReply(200, {'state': 'unknown'}));
    expect(await worker.syncNow(), 0);
    expect(server.calls, ['GET /api/v1/sync/write-receipt']);
    expect((await pending()).single.status, OutboxStatus.failedNeedsReview);
  });

  test('После отзыва права удаление ЛС не повторяется даже с валидной версией', () async {
    mayQueue = true;
    final guarded = OutboxSyncService(
      repository: repo,
      dio: dio,
      actorScope: () => scope,
      isServerUnreachable: () => false,
      canReplay: () => true,
      allowMutation: (_) => false,
    );
    addTearDown(guarded.dispose);
    server.on('DELETE', '/api/v1/accounts/9', (_) => const FakeReply.offline());
    await expectLater(
      LocationService(dio, SyncRepository(db)).deleteAccount(9, ifUnmodifiedSince: version),
      throwsA(isA<DioException>()),
    );
    server.on('GET', '/api/v1/sync/write-receipt', (_) => const FakeReply(200, {'state': 'unknown'}));
    expect(await guarded.syncNow(), 0);
    expect(server.calls, ['DELETE /api/v1/accounts/9', 'GET /api/v1/sync/write-receipt']);
    expect((await pending()).single.status, OutboxStatus.failedNeedsReview);
  });

  test('Удаление без версии не проходит даже через прямой Dio', () async {
    mayQueue = true;
    for (final target in ['/accounts/9', '/payment-documents/9']) {
      await expectLater(dio.delete(target), throwsA(isA<DioException>().having(
          (e) => e.response?.statusCode, 'status', 409)));
    }
    expect(await pending(), isEmpty);
    expect(server.calls, isEmpty);
  });

  test('Отзыв после резерва тарифа отменяет отправку и снимает квитанцию', () async {
    var permitted = true;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) async {
      expect(await pending(), hasLength(1));
      permitted = false;
      handler.next(options);
    }));
    await expectLater(postBillingCreation(
      dio, '/tariffs/', data: {'rate': 6}, permitted: () => permitted,
    ), throwsA(isA<DioException>()));
    expect(permitted, isFalse);
    expect(await pending(), isEmpty);
    expect(server.calls, isEmpty);
  });

  test('Касса: после аварийного выхода проверяется только квитанция', () async {
    await repo.reserveForeground(
      scope: scope,
      key: 'reserved-12',
      method: 'POST',
      path: '/payment-documents/12/pay',
      payload: {'endpoint': 'POST /api/v1/payment-documents/12/pay'},
    );
    expect((await pending()).single.status, OutboxStatus.syncing);
    expect((await pending()).single.title, contains('Платёжный документ №12'));
    worker.start(syncImmediately: false);
    server.on('GET', '/api/v1/sync/write-receipt', (options) {
      expect(options.headers['X-Command-Key'], 'reserved-12');
      return const FakeReply(200, {'state': 'confirmed'});
    });
    expect(await worker.syncPending(), 1);
    expect(await pending(), isEmpty);
    expect(server.calls, ['GET /api/v1/sync/write-receipt']);
  });

  test(
    'Прямой ответ или отказ снимает резерв, пароли и черновики не сохраняются',
    () async {
      server.on(
        'PUT',
        '/api/v1/accounts/9',
        (_) => const FakeReply(200, {'id': 9}),
      );
      await dio.put('/accounts/9', data: {'name': 'test'});
      expect(server.requests.last.headers['Idempotency-Key'], isNotEmpty);
      expect(await pending(), isEmpty);
      server.on('PUT', '/api/v1/accounts/9', (_) => const FakeReply(403));
      await expectLater(dio.put('/accounts/9'), throwsA(isA<DioException>()));
      expect(await pending(), isEmpty);
      await expectLater(
        dio.post('/auth/login', data: {'password': 'example'}),
        throwsA(isA<DioException>()),
      );
      expect(server.requests.last.headers['Idempotency-Key'], isNull);
    },
  );

  test(
    'Без прав офлайн не сохраняем тело и не отправляем изменение без подтверждения',
    () async {
      server.on('PUT', '/api/v1/incidents/5', (_) => const FakeReply(504));
      await expectLater(
        dio.put('/incidents/5', data: {'title': 'private'}),
        throwsA(isA<DioException>()),
      );
      final row = (await pending()).single;
      expect(row.payloadJson, isNot(contains('private')));
      server.on(
        'GET',
        '/api/v1/sync/write-receipt',
        (_) => const FakeReply(200, {'state': 'unknown'}),
      );
      expect(await worker.syncNow(), 0);
      expect(server.calls.length, 2);
      expect((await pending()).single.status, OutboxStatus.failedNeedsReview);
    },
  );

  test(
    'Повтор записи дома после разрыва сохраняет ключ, тело и исходную версию',
    () async {
      mayQueue = true;
      server.on('PUT', '/api/v1/locations/1', (_) => const FakeReply.offline());
      await expectLater(
        dio.put(
          '/locations/1',
          data: {'name': 'A'},
          options: Options(headers: {'If-Unmodified-Since': 'v1'}),
        ),
        throwsA(isA<DioException>()),
      );
      final row = (await pending()).single;
      expect(jsonDecode(row.payloadJson)['replay'], isTrue);
      server.on(
        'GET',
        '/api/v1/sync/write-receipt',
        (_) => const FakeReply(200, {'state': 'unknown'}),
      );
      server.on('PUT', '/api/v1/locations/1', (r) {
        expect(r.headers['Idempotency-Key'], row.idempotencyKey);
        expect(r.headers['If-Unmodified-Since'], 'v1');
        expect(r.data, {'name': 'A'});
        return const FakeReply(200, {'id': 1});
      });
      expect(await worker.syncNow(), 1);
      expect(await pending(), isEmpty);
    },
  );

  test(
    'Новая транзакция будит очередь. Проекция заменяется реальным ID',
    () async {
      mayQueue = true;
      worker.start(syncImmediately: false);
      final done = worker.activity.firstWhere((e) => e.lastSyncedCount == 1);
      server.on(
        'POST',
        '/api/v1/subsidies/',
        (_) => const FakeReply(201, {'id': 6, 'account_id': 3}),
      );
      final result = await dio.post(
        '/subsidies/',
        data: {'account_id': 3, 'amount': 5},
      );
      expect(result.extra[offlineQueuedExtraKey], true);
      await done.timeout(const Duration(seconds: 5));
      expect(server.calls, ['POST /api/v1/subsidies/']);
      expect(await pending(), isEmpty);
      expect(
        (await OfflineCacheStore(db).getRecords('subsidy')).single['id'],
        6,
      );
    },
  );

  test('Один 504 не задерживает платёж другого документа', () async {
    for (final doc in [1, 1, 2]) {
      await repo.enqueue(
        organizationId: 7,
        userId: 4,
        operationType: OutboxOperationType.cashierPayment,
        title: 'Касса',
        docId: doc,
        endpoint: '/payment-documents/$doc/pay',
        payload: {'_cashier_version': 'v1', 'amount': 100},
      );
    }
    server.on(
      'POST',
      '/api/v1/payment-documents/1/pay',
      (_) => const FakeReply(504),
    );
    server.on(
      'POST',
      '/api/v1/payment-documents/2/pay',
      (_) => const FakeReply(200, {}),
    );
    expect(await worker.syncPending(), 1);
    expect((await pending()).map((r) => r.docId), [1, 1]);
    expect(server.calls.length, 2);
  });

  test('После отзыва прав возможна только сверка результата', () async {
    mayQueue = true;
    server.on('PUT', '/api/v1/locations/1', (_) => const FakeReply.offline());
    await expectLater(dio.put('/locations/1', data: {'name': 'A'}), throwsA(isA<DioException>()));
    mayQueue = false;
    server.on('GET', '/api/v1/sync/write-receipt',
        (_) => const FakeReply(200, {'state': 'unknown'}));
    expect(await worker.syncNow(), 0);
    expect(server.calls.length, 2);
    expect((await pending()).single.status, OutboxStatus.failedNeedsReview);
  });

  test('Просроченный ключ создания не допускает повтор даже из общей очереди', () async {
    await repo.enqueue(
      organizationId: 7, userId: 4, title: 'Субсидия',
      operationType: 'mutation:subsidy', endpoint: '/subsidies/',
      payload: {
        'create': true,
        'body': {'amount': 10},
        '_first_attempt_at': DateTime.now().toUtc().subtract(const Duration(days: 9)).toIso8601String(),
      },
    );
    expect(await worker.syncNow(), 0);
    final row = (await pending()).single;
    expect(row.lastErrorRu, expiredReplayMessage);
    expect(await repo.retryItem(row.id), isFalse);
    expect((await repo.retryAllFailed(organizationId: 7, userId: 4)).skippedConflicts, 1);
    expect(server.calls, isEmpty);
  });

  test('Занятый ключ не является конфликтом правок', () {
    final opts = RequestOptions(path: '/incidents/1');
    DioException conflict(bool busy) => DioException(
      requestOptions: opts,
      response: Response(
        requestOptions: opts,
        statusCode: 409,
        headers: Headers.fromMap({
          if (busy) 'Retry-After': ['7'],
        }),
      ),
    );
    expect(retryAfter(conflict(true)), const Duration(seconds: 7));
    expect(retryAfter(conflict(false)), isNull);
  });
}
