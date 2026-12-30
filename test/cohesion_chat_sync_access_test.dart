import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/sync_service.dart';

import 'offline/fake_adapter.dart';

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot();

  void grant({
    bool incidents = true,
    bool comments = true,
    bool export = false,
  }) {
    state = PermissionSnapshot(
      isLoaded: true,
      permissions: {
        PermissionKey.incidentRead: incidents,
        PermissionKey.incidentCommentRead: comments,
        PermissionKey.dataExport: export,
      },
    );
  }

  Future<void> Function()? load;
  @override
  Future<void> ensureLoaded() async {
    if (!state.isLoaded) await load?.call();
  }
}

class _Device extends Fake implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => 'test';
}

class _Socket extends RealtimeService {
  _Socket(_Device device) : super(SecureStorageService(), device);
  final input = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  final ack = Completer<String?>();
  @override
  Stream<Map<String, dynamic>> get messages => input.stream;
  @override
  void ackMessage(String? msgId) => ack.complete(msgId);
}

class _Repo extends SyncRepository {
  _Repo(super.db);
  void Function()? afterWrite;

  @override
  Future<void> upsertComments(
    int incidentId,
    List<IncidentComment> comments,
  ) async {
    await super.upsertComments(incidentId, comments);
    afterWrite?.call();
  }
}

Map<String, dynamic> _message(int parent) => {
  'id': 100 + parent,
  'incident_id': parent,
  'text': 'Заявка $parent',
  'created_at': '2026-01-03T08:13:00Z',
  'user_id': 9,
};

Map<String, dynamic> _action({String type = 'incident_comment'}) => {
  'id': 50,
  'entity_type': type,
  'action_type': 'create',
  'entity_id': '101',
  'entity_data': _message(1),
};

void main() {
  late ProviderContainer container;
  late FakeAdapter server;
  late Dio dio;
  late _Repo repo;
  late _Rights rights;
  late _Socket socket;
  late _Device device;
  late DataSyncService sync;
  late List<RealtimeDomainEvent> events;

  setUp(() async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = _Repo(db);
    server = FakeAdapter();
    dio = fakeDio(server);
    device = _Device();
    socket = _Socket(device);
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        syncRepositoryProvider.overrideWithValue(repo),
        dioProvider.overrideWithValue(dio),
        realtimeServiceProvider.overrideWithValue(socket),
        deviceIdServiceProvider.overrideWithValue(device),
        offlineIdentityProvider.overrideWithBuild(
          (_, _) => (org: 10, user: 7, folder: 'test', suffix: '_u7'),
        ),
        permissionStateProvider.overrideWith(_Rights.new),
      ],
    );
    rights = container.read(permissionStateProvider.notifier) as _Rights;
    events = [];
    final subscription = container
        .read(realtimeEventBusProvider)
        .all
        .listen(events.add);
    sync = container.read(dataSyncServiceProvider);
    await sync.start();
    addTearDown(() async {
      await subscription.cancel();
      container.dispose();
      await socket.input.close();
      socket.dispose();
      dio.close();
      await db.close();
    });
  });

  Future<void> expectUnapplied() async {
    expect(await repo.watchComments(1).first, isEmpty);
    for (final key in [
      'realtime:row:incident_comment:101',
      'realtime:chat:1',
      SyncService.cursorKey,
      SyncService.replayKey,
    ]) {
      expect(await repo.getSyncCursor(key), isNull, reason: key);
    }
    expect(sync.lastWSActionLogId, 0);
    expect(container.read(unreadCountsProvider), isEmpty);
    expect(events, isEmpty);
  }

  test(
    'WS до загрузки прав повторяется без преждевременного ACK или курсора',
    () async {
      final event = {'type': 'action_sync', 'msg_id': 'a', 'data': _action()};
      final recovery = sync.recoveryRequests.first;
      socket.input.add(event);
      await recovery.timeout(const Duration(seconds: 3));
      expect(socket.ack.isCompleted, isFalse);
      await expectUnapplied();

      final ready = Completer<void>();
      rights.load = () async {
        await ready.future;
        rights.grant();
      };
      socket.input.add(event);
      ready.complete();
      expect(await socket.ack.future.timeout(const Duration(seconds: 3)), 'a');
      expect((await repo.watchComments(1).first).single.id, 101);
      expect(container.read(unreadCountsProvider), {1: 1});
      expect(await repo.getSyncCursor('realtime:row:incident_comment:101'), 50);
      expect(events.single.entityType, 'incident_comment');
    },
  );

  test(
    'Запрет чата не блокирует журнал, текст отсутствует и в событии инцидента',
    () async {
      rights.grant(comments: false);
      expect(await sync.processAction(_action(type: 'comment')), isTrue);
      await expectUnapplied();
      server.on(
        'GET',
        '/api/v1/sync/incremental',
        (_) => FakeReply(200, {
          'actions': [
            _action(),
            {
              'id': 51,
              'entity_type': 'incident',
              'action_type': 'update',
              'entity_id': '1',
              'entity_data': {
                'id': 1,
                'title': 'Заявка',
                'last_comment': _message(1),
              },
            },
          ],
          'next_sync_id': 51,
        }),
      );
      final reader = SyncService(dio, repo, sync, device, socket);
      addTearDown(reader.dispose);
      await reader.incrementalSync();
      expect(await repo.getSyncCursor(SyncService.replayKey), 51);
      final incident = await repo.watchIncidentById(1).first;
      expect(incident?.title, 'Заявка');
      expect(incident?.lastComment, isNull);
      expect(events.single.entityData, isNot(contains('last_comment')));
      expect(
        await repo.getSyncCursor('realtime:row:incident_comment:101'),
        isNull,
      );
      rights.grant();
      expect(await sync.processAction(_action()), isTrue);
      expect((await repo.watchIncidentById(1).first)?.lastComment?.id, 101);
    },
  );

  test(
    'Отзыв в транзакции WS откатывает сообщение, счётчик и маркер',
    () async {
      rights.grant();
      repo.afterWrite = () => rights.grant(incidents: false);
      expect(await sync.processAction(_action()), isFalse);
      await expectUnapplied();
      expect(await sync.processAction(_action()), isTrue);
      await expectUnapplied();

      rights.grant();
      repo.afterWrite = () => rights.grant(export: true);
      for (var n = 0; n < 2; n++) {
        expect(await sync.processAction(_action()), isTrue);
      }
      expect(await repo.getSyncCursor(SyncService.cursorKey), 50);
      expect(events, hasLength(1));
      expect(container.read(unreadCountsProvider), {1: 1});
    },
  );

  test(
    'Отзыв останавливает пакет GET и отбрасывает уже получаемые истории',
    () async {
      rights.grant();
      final pending = Completer<void>();
      final release = Completer<void>();
      var reads = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) async {
            final id = int.parse(request.path.split('/')[2]);
            if (++reads == 4) pending.complete();
            await release.future;
            handler.resolve(
              Response(
                requestOptions: request,
                data: [_message(id)],
                statusCode: 200,
              ),
            );
          },
        ),
      );
      Future<void> refresh() => sync.applyCommittedScopes(
        {'incident_comment'},
        recovery: true,
        entityIds: const {
          'incident': {'1', '2', '3', '4', '5'},
        },
        actionHead: 52,
      );
      final failed = expectLater(refresh(), throwsA(isA<SnapshotSuperseded>()));
      await pending.future.timeout(const Duration(seconds: 3));
      rights.grant(comments: false);
      release.complete();
      await failed;
      expect(reads, 4);
      await expectUnapplied();

      rights.grant();
      await refresh();
      expect(reads, 9);
      expect(await repo.getSyncCursor('realtime:chat:1'), 52);
      expect(await repo.chatHistoryCursor(1), 101);
      expect(await repo.chatHistoryCursor(5), 105);
    },
  );

  test(
    'Отзыв с немедленным возвратом во время записи GET оставляет предыдущую историю',
    () async {
      rights.grant();
      await repo.replaceChatHistory(1, [
        IncidentComment.fromJson({..._message(1), 'id': 67}),
      ]);
      server.on(
        'GET',
        '/api/v1/incidents/1/comments/',
        (_) => FakeReply(200, [_message(1)]),
      );
      repo.afterWrite = () {
        rights.grant(incidents: false);
        rights.grant();
      };
      await expectLater(
        sync.applyCommittedScopes({'comment'}, recovery: true, actionHead: 53),
        throwsA(isA<SnapshotSuperseded>()),
      );
      expect((await repo.watchComments(1).first).single.id, 67);
      expect(await repo.chatHistoryCursor(1), 67);
      expect(await repo.getSyncCursor('realtime:chat:1'), isNull);
    },
  );

  test(
    'При отказе до получения снимка не загружаем чат и не теряем локальный текст',
    () async {
      rights.grant(comments: false);
      final store = container.read(offlineCacheStoreProvider);
      await store.saveRevision('incident_comments', {
        'watermark': 'old',
        'count': 1,
      });
      await repo.replaceChatHistory(1, [IncidentComment.fromJson(_message(1))]);
      await repo.addCommentOffline(
        incidentId: 1,
        text: 'Ожидает отправки',
        userId: 7,
      );
      server.on(
        'GET',
        '/api/v1/sync/status',
        (_) => const FakeReply(200, {
          'last_action_id': 70,
          'sections': {
            'incident_comments': {'watermark': 'stale', 'count': 2},
          },
        }),
      );
      await sync.applyCommittedScopes(
        {'incident_comment'},
        recovery: true,
        entityIds: const {
          'incident': {'1'},
        },
      );
      expect(server.calls, ['GET /api/v1/sync/status']);
      final remaining = (await repo.watchComments(1).first).single;
      expect(remaining.id, isNegative);
      expect(remaining.text, 'Ожидает отправки');
      expect(await repo.getPendingChanges(), hasLength(1));
      expect(await repo.getSyncCursor('realtime:chat:1'), isNull);
      expect(
        await repo.getSyncCursor('realtime:scope:incident_comment'),
        isNull,
      );
      rights.grant();
      expect(await sync.processAction(_action()), isTrue);
      expect(await repo.watchComments(1).first, hasLength(2));
    },
  );

  test('При отзыве доступа поздний GET не попадает даже в HTTP-кэш', () async {
    rights.grant();
    final store = container.read(offlineCacheStoreProvider);
    dio.interceptors.add(OfflineCacheInterceptor(() => store, () => false));
    server.on('GET', '/api/v1/incidents/1/comments/', (_) {
      rights.grant(comments: false);
      rights.grant();
      return FakeReply(200, [_message(1)]);
    });
    await expectLater(
      sync.applyCommittedScopes(
        {'incident_comment'},
        recovery: true,
        entityIds: const {
          'incident': {'1'},
        },
        actionHead: 72,
      ),
      throwsA(isA<SnapshotSuperseded>()),
    );
    final key = OfflineCacheInterceptor.cacheKey(server.requests.single);
    expect(await store.getHttp(key), isNull);
    await expectUnapplied();
  });

  test(
    'Отзыв в /sync/bootstrap не публикует снимок, повтор после выдачи прав проходит',
    () async {
      rights.grant();
      final store = container.read(offlineCacheStoreProvider);
      await store.saveRevision('incident_comments', {
        'watermark': 'old',
        'count': 0,
      });
      server.on(
        'GET',
        '/api/v1/sync/status',
        (_) => const FakeReply(200, {
          'last_action_id': 62,
          'sections': {
            'incident_comments': {'watermark': 'new', 'count': 1},
          },
        }),
      );
      var revoke = true;
      server.on('GET', '/api/v1/sync/bootstrap', (request) {
        expect(request.queryParameters['section'], 'incident_comments');
        if (revoke) rights.grant(comments: false);
        return FakeReply(200, {
          'section': 'incident_comments',
          'items': [_message(1)],
          'has_more': false,
        });
      });
      Future<void> refresh() =>
          sync.applyCommittedScopes({'incident_comment'}, recovery: true);
      await expectLater(refresh(), throwsA(isA<StateError>()));
      await expectUnapplied();
      expect(
        await repo.getSyncCursor('realtime:scope:incident_comment'),
        isNull,
      );
      revoke = false;
      rights.grant();
      await refresh();
      expect((await repo.watchComments(1).first).single.id, 101);
      expect(await repo.getSyncCursor('realtime:scope:incident_comment'), 62);
    },
  );
}
