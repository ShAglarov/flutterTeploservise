import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_mutation_router.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';

const _actor = OutboxActorScope(organizationId: 10, userId: 7);

class _Server implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final bodies = <List<int>>[];
  int status = 409;
  bool retryAfter = true;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    bodies.add(await requestStream!.expand((bytes) => bytes).toList());
    final first = requests.length == 1;
    final data = options.data;
    final fields = data is FormData ? Map.fromEntries(data.fields) : data as Map;
    return ResponseBody.fromString(
      jsonEncode(
        first
            ? {'detail': 'busy'}
            : {
                'id': 100 + requests.length,
                'incident_id': int.parse(options.path.split('/')[2]),
                'text': fields['text'],
                'user_id': 7,
                'created_at': '2026-12-28T15:00:00Z',
                'client_message_id': fields['client_message_id'],
              },
      ),
      first ? status : 201,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        if (first && retryAfter) 'retry-after': ['60'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory dir;
  late AppDatabase db;
  late OfflineOutboxRepository repo;
  late SyncRepository history;
  late Dio dio;
  late _Server server;
  late OutboxSyncService sender;
  late DateTime now;
  var offline = false;
  final dioWaits = <Duration>[];

  void open() {
    db = AppDatabase.forTesting(NativeDatabase(File('${dir.path}/queue.sqlite')));
    repo = OfflineOutboxRepository(db, clock: () => now);
    history = SyncRepository(db);
    dio = Dio(BaseOptions(baseUrl: 'https://test.local/api/v1'));
    dio.httpClientAdapter = server;
    dio.interceptors.add(
      RetryInterceptor(dio: dio, delayFn: (duration) async => dioWaits.add(duration)),
    );
    sender = OutboxSyncService(
      commentAccess: (_, _) => true,
      repository: repo,
      syncRepository: history,
      dio: dio,
      actorScope: () => _actor,
      isServerUnreachable: () => offline,
    );
  }

  Future<void> close() async {
    sender.dispose();
    dio.close();
    await db.close();
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pulse-chat-retry-');
    server = _Server();
    now = DateTime.utc(2026, 12, 28, 12, 0, 0, 750);
    offline = false;
    dioWaits.clear();
    open();
  });

  tearDown(() async {
    await close();
    await dir.delete(recursive: true);
  });

  Future<OfflineOutboxDb> enqueue(
    String key, {
    int incident = 77,
    File? file,
    bool blob = false,
  }) async {
    final attachment = file != null || blob;
    if (blob) {
      await repo.blobs.put(
        'chat:$key',
        Uint8List.fromList(utf8.encode('copy-data')),
        name: 'copy.pdf',
        pinned: true,
      );
    }
    return repo.enqueue(
      organizationId: _actor.organizationId,
      userId: _actor.userId,
      operationType: OutboxOperationType.incidentChatMessage,
      title: 'Чат',
      docId: incident,
      idempotencyKey: key,
      endpoint: '/incidents/$incident/comments/${attachment ? 'with-attachment' : ''}',
      payload: {
        'text': 'Сообщение',
        'incident_id': incident,
        'client_message_id': 'message-$key',
        if (file != null) 'local_file_path': file.path,
        if (blob) 'attachment_blob': 'chat:$key',
        if (attachment) 'attachment_name': 'copy.pdf',
      },
    );
  }

  for (final status in [409, 503]) {
    for (final kind in ['text', 'file', 'blob']) {
      test('$kind $status honours 60s across restart, reconnect and syncNow', () async {
        server.status = status;
        final file = kind == 'file'
            ? await File('${dir.path}/copy.pdf').writeAsString('copy-data')
            : null;
        final row = await enqueue('command', file: file, blob: kind == 'blob');
        expect(await sender.syncPending(), 0);
        expect(server.requests, hasLength(1));
        expect(dioWaits, isEmpty);
        final deferred = (await repo.getById(row.id))!;
        expect(deferred.status, OutboxStatus.pending);
        expect(deferred.retryCount, 1);
        // Drift's DateTime column stores seconds. The command keeps the
        // sub-second part, which is checked at 59.999s below.
        expect(deferred.nextRetryAt!.toUtc(), DateTime.utc(2026, 12, 28, 12, 1));
        expect(await repo.transaction(() => repo.claimChat(row)), isFalse);
        expect(await sender.syncNow(), 0);
        await close();
        now = now.add(const Duration(seconds: 59));
        offline = true;
        open();
        sender.start(syncImmediately: false);
        expect(await sender.syncPending(), 0);
        offline = false;
        expect(await sender.syncPending(), 0);
        expect(await sender.syncNow(), 0);
        now = now.add(const Duration(milliseconds: 999));
        expect(await sender.syncNow(), 0);
        expect(server.requests, hasLength(1));
        expect(await history.commentsForIncident(77).get(), isEmpty);
        if (file != null) expect(await file.exists(), isTrue);
        if (kind == 'blob') {
          expect(await repo.blobs.get('chat:command'), isNotNull);
        }

        now = now.add(const Duration(milliseconds: 1));
        expect(await sender.syncNow(), 1);
        expect(await sender.syncNow(), 0);
        expect(server.requests, hasLength(2));
        for (final request in server.requests) {
          expect(request.method, 'POST');
          expect(request.headers['Idempotency-Key'], 'command');
          expect(request.headers['X-Offline-Write'], '1');
          expect(request.extra[retrySkipExtraKey], isTrue);
          expect(request.extra[offlineReplayExtraKey], isTrue);
          final data = request.data;
          final fields = data is FormData ? Map.fromEntries(data.fields) : data as Map;
          expect(fields, {'text': 'Сообщение', 'client_message_id': 'message-command'});
        }
        expect(server.requests.first.extra[offlineBypassExtraKey], isNot(true));
        expect(server.requests.last.extra[offlineBypassExtraKey], isTrue);
        if (kind != 'text') {
          expect(server.requests.first.data, isNot(same(server.requests.last.data)));
          for (final bytes in server.bodies) {
            expect(utf8.decode(bytes), contains('copy-data'));
          }
        }
        final saved = (await history.commentsForIncident(77).get()).single;
        expect(saved.clientMessageId, 'message-command');
        expect(await repo.getUnsyncedForOrganization(10, userId: 7), isEmpty);
        if (file != null) expect(await file.exists(), isFalse);
        if (kind == 'blob') {
          expect(await repo.blobs.get('chat:command'), isNull);
        }
      });
    }
  }

  test('a server pause preserves FIFO within the incident only', () async {
    await enqueue('first');
    await enqueue('second');
    await enqueue('other', incident: 88);
    expect(await sender.syncPending(), 1);
    expect(await sender.syncNow(), 0);
    expect(server.requests.map((r) => r.headers['Idempotency-Key']), ['first', 'other']);
    now = now.add(const Duration(seconds: 60));
    expect(await sender.syncPending(), 2);
    expect(server.requests.map((r) => r.headers['Idempotency-Key']), [
      'first',
      'other',
      'first',
      'second',
    ]);
  });

  test('ordinary 409 remains for review, without an automatic retry', () async {
    server.retryAfter = false;
    final row = await enqueue('ordinary');
    expect(await sender.syncNow(), 0);
    now = now.add(const Duration(hours: 1));
    expect(await sender.syncNow(), 0);
    expect(server.requests, hasLength(1));
    expect((await repo.getById(row.id))!.status, OutboxStatus.failedNeedsReview);
  });

  test('a failed local commit keeps the attachment and allows manual retry', () async {
    final row = await enqueue('local', blob: true);
    expect(await sender.syncNow(), 0);
    now = now.add(const Duration(seconds: 60));
    await db.customStatement(
      "CREATE TRIGGER reject_comment BEFORE INSERT ON incident_comments "
      "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
    );
    expect(await sender.syncNow(), 0);
    expect(server.requests, hasLength(2));
    expect((await repo.getById(row.id))!.status, OutboxStatus.pending);
    expect(await repo.blobs.get('chat:local'), isNotNull);
    expect(await history.commentsForIncident(77).get(), isEmpty);
    await db.customStatement('DROP TRIGGER reject_comment');
    expect(await sender.syncNow(), 1);
    expect(server.requests, hasLength(3));
    expect(await repo.blobs.get('chat:local'), isNull);
    expect(await history.commentsForIncident(77).get(), hasLength(1));
  });

  test('a chat command over RPC respects Retry-After without an HTTP replay', () async {
    final transport = RealtimeTransport(() => _actor.organizationId);
    addTearDown(transport.detach);
    dio.options.headers['Authorization'] = 'Bearer test';
    dio.httpClientAdapter = RealtimeAdapter(server, transport);
    final commands = <Frame>[];
    transport.open(dio.options.baseUrl, (frame) {
      if (frame['type'] != 'command') return;
      commands.add(frame);
      transport.handle({
        'v': 3,
        'type': 'result',
        'request_id': frame['request_id'],
        'status': commands.length == 1 ? 409 : 201,
        'headers': {'content-type': 'application/json', 'retry-after': '60'},
        'body': jsonEncode({
          'id': 42,
          'incident_id': 77,
          'user_id': 7,
          'created_at': '2026-12-28T15:00:00Z',
          ...jsonDecode(frame['body'] as String) as Map,
        }),
      });
    });
    transport.handle({
      'v': 3,
      'type': 'ready',
      'rpc': true,
      'organization_id': _actor.organizationId,
      'user_id': _actor.userId,
    });
    await enqueue('socket');
    expect(await sender.syncNow(), 0);
    now = now.add(const Duration(seconds: 59));
    expect(await sender.syncNow(), 0);
    expect(commands, hasLength(1));
    now = now.add(const Duration(seconds: 1));
    expect(await sender.syncNow(), 1);
    expect(commands, hasLength(2));
    for (final command in commands) {
      expect(command['command_id'], 'socket');
      expect(command['x-offline-write'], '1');
      expect(jsonDecode(command['body'])['client_message_id'], 'message-socket');
    }
    expect(server.requests, isEmpty);
    expect(dioWaits, isEmpty);
    expect(await history.commentsForIncident(77).get(), hasLength(1));
  });
}
