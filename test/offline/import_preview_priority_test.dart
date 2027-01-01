import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';

import 'fake_adapter.dart';

void main() {
  const xls = '/import/xls';
  const pd = '/payment-documents/';
  const scope = OutboxActorScope(organizationId: 7, userId: 9);
  late AppDatabase db;
  late Dio dio;
  late FakeAdapter server;
  late OfflineOutboxRepository queue;
  late OutboxSyncService worker;
  late List<String> sent;
  late Completer<void> check, write;
  late bool allowed;

  Future<void> waitFor(String path) async {
    for (var i = 0; i < 200 && !sent.contains(path); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(sent, contains(path));
  }

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    queue = OfflineOutboxRepository(db);
    server = FakeAdapter();
    dio = fakeDio(server);
    check = Completer<void>();
    write = Completer<void>();
    sent = [];
    allowed = true;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          sent.add(request.path);
          if (request.path == pd) {
            await write.future;
          } else {
            await check.future;
          }
          handler.next(request);
        },
      ),
    );
    for (final path in [xls, '/gis/import/accounts', pd]) {
      server.on(
        'POST',
        '/api/v1$path',
        (_) => const FakeReply(200, {'created': 0, 'id': 12}),
      );
    }
    worker = OutboxSyncService(
      repository: queue,
      dio: dio,
      actorScope: () => scope,
      isServerUnreachable: () => false,
      allowMutation: (_) => allowed,
    );
  });

  tearDown(() async {
    if (!check.isCompleted) check.complete();
    if (!write.isCompleted) write.complete();
    await worker.whenIdle;
    worker.dispose();
    dio.close();
    await db.close();
  });

  Future<OfflineOutboxDb> preview(
    String key, {
    String path = xls,
    String flag = 'true',
    bool duplicate = false,
    bool second = false,
    bool bank = false,
    bool conflictingQuery = false,
  }) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes([1], filename: 'a.xls'),
      if (bank) 'bank_account_id': '45',
      if (second) 'file2': MultipartFile.fromBytes([2], filename: 'b.xls'),
      'dry_run': flag,
      'period_date': '2026-01-01',
    });
    if (duplicate) form.fields.add(const MapEntry('dry_run', 'false'));
    return queue.enqueue(
      organizationId: 7,
      userId: 9,
      idempotencyKey: key,
      operationType: OutboxOperationType.fileImport,
      title: 'Проверка',
      endpoint: path,
      payload: {
        'permission': PermissionKey.accountImport,
        'query': {if (conflictingQuery) 'dry_run': false},
        'multipart': await queue.staging.stage(form, key),
      },
    );
  }

  Future<OfflineOutboxDb> document(int account) => queue.enqueue(
    organizationId: 7,
    userId: 9,
    operationType: OutboxOperationType.cashierCreateDocument,
    title: 'ПД',
    endpoint: pd,
    payload: {'account_id': account, 'period_date': '2027-01-01'},
  );

  test(
    'Долгая проверка XLS не задерживает новый ПД. Команды и сами проверки сохраняют порядок',
    () async {
      await preview('one');
      await preview('two');
      worker.start(syncImmediately: false);
      final run = worker.syncNow();
      await waitFor(xls);
      await document(4);
      await waitFor(pd);
      await document(7);
      expect(await worker.syncNow(), 0);
      expect(sent, [xls, pd]);
      write.complete();
      for (var i = 0; i < 200 && server.requests.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(sent, [xls, pd, pd]);
      expect(server.requests.map((r) => r.data['account_id']), [4, 7]);
      expect(
        server.requests.map((r) => r.headers['Idempotency-Key']).toSet(),
        hasLength(2),
      );
      var idle = false;
      final done = worker.whenIdle.then((_) {
        idle = true;
      });
      await pumpEventQueue();
      expect(idle, isFalse);
      check.complete();
      expect(await run, 4);
      await done;
      expect(idle, isTrue);
      expect(sent, [xls, pd, pd, xls]);
      expect(server.requests.skip(2).map((r) => r.headers['Idempotency-Key']), [
        'one',
        'two',
      ]);
      expect(await worker.syncNow(), 0);
    },
  );

  test(
    'Готовый ПД раньше предварительной проверки. Полномочия проверяются заново',
    () async {
      final file = await preview('one');
      await document(4);
      final run = worker.syncNow();
      await waitFor(pd);
      expect(sent, [pd]);
      allowed = false;
      write.complete();
      expect(await run, 1);
      expect(sent, [pd]);
      expect(
        (await queue.getById(file.id))?.status,
        OutboxStatus.failedNeedsReview,
      );
    },
  );

  test(
    'Изменение прав до адаптера оставляет проверку в очереди без передачи файла',
    () async {
      final row = await preview('one');
      final run = worker.syncNow();
      await waitFor(xls);
      allowed = false;
      check.complete();
      expect(await run, 0);
      expect(server.requests, isEmpty);
      expect((await queue.getById(row.id))?.status, OutboxStatus.pending);
      allowed = true;
      expect(await worker.syncNow(), 1);
      expect(server.requests.single.headers['Idempotency-Key'], 'one');
    },
  );

  test('Обрыв проверки не повторяет уже принятую команду', () async {
    final row = await preview('one');
    server.on('POST', '/api/v1$xls', (_) => const FakeReply.offline());
    worker.start(syncImmediately: false);
    final run = worker.syncNow();
    await waitFor(xls);
    await document(7);
    write.complete();
    await waitFor(pd);
    check.complete();
    expect(await run, 1);
    expect(worker.interruptedByNetwork, isTrue);
    expect((await queue.getById(row.id))?.status, OutboxStatus.pending);
    server.on(
      'POST',
      '/api/v1$xls',
      (_) => const FakeReply(200, {'created': 0}),
    );
    expect(await worker.syncNow(), 1);
    expect(sent, [xls, pd, xls]);
    expect(
      server.requests
          .where((r) => r.path == xls)
          .map((r) => r.headers['Idempotency-Key']),
      ['one', 'one'],
    );
  });

  for (final mode in [
    'other',
    'false',
    'duplicate',
    'query',
    'second',
    'bank',
  ]) {
    test('Не распараллеливать неподтверждённый просмотр $mode', () async {
      final path = mode == 'other' ? '/gis/import/accounts' : xls;
      await preview(
        'one',
        path: path,
        flag: mode == 'false' ? 'false' : 'true',
        duplicate: mode == 'duplicate',
        conflictingQuery: mode == 'query',
        second: mode == 'second',
        bank: mode == 'bank',
      );
      await document(4);
      final run = worker.syncNow();
      await waitFor(path);
      await pumpEventQueue();
      expect(sent, [path]);
      check.complete();
      write.complete();
      expect(await run, 2);
      expect(sent, [path, pd]);
    });
  }
}
