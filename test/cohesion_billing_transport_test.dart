import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/services/billing_creation.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/offline_mutation_router.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/write_receipt.dart';
import 'package:teploservice_flutter/utils/network_errors.dart';

import 'offline/fake_adapter.dart';

class _DelayedBody extends RealtimeAdapter {
  _DelayedBody(super.http, super.socket, this.onRead);

  final void Function(RequestOptions) onRead;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final stream = requestStream?.asyncMap((chunk) async {
      await Future<void>.delayed(Duration.zero);
      onRead(options);
      return chunk;
    });
    return super.fetch(options, stream, cancelFuture);
  }
}

void main() {
  const scope = OutboxActorScope(organizationId: 7, userId: 4);
  late AppDatabase db;
  late OfflineOutboxRepository repo;
  late FakeAdapter http;
  late Dio dio;
  late OutboxSyncService worker;
  late bool allowed;
  late bool queue;
  late List<Frame> sent;
  RequestOptions? request;

  Future<List<OfflineOutboxDb>> pending() => repo.getUnsyncedForOrganization(
    scope.organizationId,
    userId: scope.userId,
  );

  Future<void> create() => postBillingCreation(
    dio,
    '/tariffs/',
    data: {'service': 'heating', 'rate': 6},
    permitted: () => allowed,
  );

  void connect({
    bool revokeOnBody = false,
    bool revokeOnRefusal = false,
    bool dropResult = false,
  }) {
    final socket = RealtimeTransport(() => scope.organizationId);
    addTearDown(socket.detach);
    dio.httpClientAdapter = _DelayedBody(http, socket, (options) {
      request = options;
      if (revokeOnBody) allowed = false;
    });
    socket.open(dio.options.baseUrl, (frame) {
      if (frame['type'] != 'command') return;
      sent.add(frame);
      scheduleMicrotask(() {
        if (dropResult) {
          socket.detach();
          return;
        }
        if (revokeOnRefusal) allowed = false;
        socket.handle({
          'v': 3,
          'type': 'result',
          'request_id': frame['request_id'],
          'unsupported': true,
        });
      });
    });
    socket.handle({
      'v': 3,
      'type': 'ready',
      'rpc': true,
      'organization_id': scope.organizationId,
      'user_id': scope.userId,
    });
  }

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = OfflineOutboxRepository(db);
    final cache = OfflineCacheStore(db);
    allowed = true;
    queue = true;
    request = null;
    sent = [];
    http = FakeAdapter()
      ..on('POST', '/api/v1/tariffs/', (_) => const FakeReply(201, {'id': 42}));
    dio = fakeDio(http);
    dio.options.headers['Authorization'] = 'Bearer test';
    dio.interceptors.addAll([
      OfflineMutationInterceptor(
        repository: () => repo,
        cache: () => cache,
        actor: () => scope,
        offline: () => false,
        canEdit: () => queue,
        hasPermission: (_) => allowed,
        preferQueue: true,
      ),
      WriteReceiptInterceptor(
        repository: () => repo,
        actor: () => scope,
        online: () => true,
        allowReplay: () => queue,
      ),
    ]);
    worker = OutboxSyncService(
      repository: repo,
      dio: dio,
      actorScope: () => scope,
      isServerUnreachable: () => false,
      allowMutation: (_) => allowed,
    );
  });

  tearDown(() async {
    worker.dispose();
    await worker.whenIdle;
    dio.close();
    await db.close();
  });

  for (final body in [true, false]) {
    final point = body ? 'во время чтения JSON' : 'после unsupported';
    test('Очередь — отзыв $point не запускает срок повтора', () async {
      await create();
      final original = (await pending()).single;
      connect(revokeOnBody: body, revokeOnRefusal: !body);
      expect(await worker.syncNow(), 0);
      expect(allowed, isFalse);
      expect(request, isNotNull);
      expect(request!.extra[wsCommandSentKey], isNull);
      expect(sent, hasLength(body ? 0 : 1));
      expect(http.requests, isEmpty);
      final held = (await pending()).single;
      expect(held.status, OutboxStatus.pending);
      expect(held.retryCount, original.retryCount);
      expect(held.idempotencyKey, original.idempotencyKey);
      expect(
        OfflineOutboxRepository.decodePayload(held),
        isNot(contains('_first_attempt_at')),
      );

      allowed = true;
      connect();
      expect(await worker.syncNow(), 1);
      expect(
        http.requests.single.headers['Idempotency-Key'],
        original.idempotencyKey,
      );
      expect(await pending(), isEmpty);
    });

    test('Прямой POST — отзыв $point не оставляет квитанции', () async {
      queue = false;
      connect(revokeOnBody: body, revokeOnRefusal: !body);
      await expectLater(create(), throwsA(predicate(deliveryPaused)));
      expect(allowed, isFalse);
      expect(request!.extra[wsCommandSentKey], isNull);
      expect(sent, hasLength(body ? 0 : 1));
      expect(http.requests, isEmpty);
      expect(await pending(), isEmpty);
    });
  }

  test(
    'Неизвестный исход WS сохраняет время даже после локальной отмены повтора',
    () async {
      await create();
      connect(dropResult: true);
      expect(await worker.syncNow(), 0);
      expect(request!.extra[wsCommandSentKey], isTrue);
      expect(sent, hasLength(1));
      expect(http.requests, isEmpty);
      final initial = (await pending()).single;
      final started = OfflineOutboxRepository.decodePayload(
        initial,
      )['_first_attempt_at'];
      expect(started, isA<String>());

      connect(revokeOnRefusal: true);
      expect(await worker.syncNow(), 0);
      expect(allowed, isFalse);
      expect(http.requests, isEmpty);
      expect(sent.map((frame) => frame['command_id']), [
        initial.idempotencyKey,
        initial.idempotencyKey,
      ]);
      final held = (await pending()).single;
      expect(held.status, OutboxStatus.pending);
      expect(held.retryCount, initial.retryCount);
      expect(
        OfflineOutboxRepository.decodePayload(held)['_first_attempt_at'],
        started,
      );
    },
  );

  test(
    'Прямой POST — потеря ответа WS оставляет квитанцию без повторной отправки',
    () async {
      queue = false;
      connect(dropResult: true);
      await expectLater(create(), throwsA(isA<DioException>()));
      expect(request!.extra[wsCommandSentKey], isTrue);
      expect(sent, hasLength(1));
      expect(http.requests, isEmpty);
      final ticket = (await pending()).single;
      expect(ticket.operationType, OutboxOperationType.foreground);
      expect(ticket.status, OutboxStatus.pending);
    },
  );
}
