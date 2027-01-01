import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/comment_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/heating_network_service.dart';
import 'package:teploservice_flutter/services/incident_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/management_company_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';

import '../offline/fake_adapter.dart';

const _initial = '2027-01-01T10:00:00.000001Z';
const _ack = '2027-01-01T10:00:00.000002Z';
const _latest = '2027-01-01T10:00:00.000003Z';
const _post = '/api/v1/heating-network/batch-sync';
const _get = '/api/v1/heating-network/full';

Map<String, dynamic> _node(String stamp, {int id = 1}) => {
  'id': id,
  'local_uuid': 'n$id',
  'node_type': 'heat_chamber',
  'latitude': 42 + id / 1000,
  'longitude': 47,
  'name': 'ТК $stamp',
  'updated_at': stamp,
};

Map<String, dynamic> _segment(String stamp) => {
  'id': 42,
  'local_uuid': 'pipe',
  'start_node_id': 1,
  'end_node_id': 2,
  'start_node_local_uuid': stamp == _ack ? null : 'n1',
  'end_node_local_uuid': stamp == _ack ? null : 'n2',
  'name': 'Участок $stamp',
  'coordinates': [
    [42.001, 47],
    [42.002, 47],
  ],
  'calculated_length_m': 111.2,
  'manual_length_m': null,
  'updated_at': stamp,
};

Map<String, dynamic> _full(String stamp) => {
  'nodes': [_node(stamp), _node(_initial, id: 2)],
  'segments': [_segment(stamp)],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late SyncRepository repo;
  late SyncWorker worker;
  late FakeAdapter server;
  late Dio dio;
  String? replayHeader;
  late bool offlineSnapshot;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = SyncRepository(db);
    await repo.upsertServerNetworkGraph(
      [
        NetworkNodeModel.fromJson(_node(_initial)),
        NetworkNodeModel.fromJson(_node(_initial, id: 2)),
      ],
      [PipeSegmentModel.fromJson(_segment(_initial))],
    );
    server = FakeAdapter();
    dio = fakeDio(server);
    offlineSnapshot = false;
    replayHeader = 'X-Idempotent-Replayed';
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) {
          if (response.requestOptions.method == 'POST' && replayHeader != null) {
            response.headers.set(replayHeader!, 'true');
          } else if (response.requestOptions.method == 'GET' && offlineSnapshot) {
            response.extra[offlineCacheExtraKey] = true;
          }
          handler.next(response);
        },
      ),
    );
    server.on('POST', _post, (request) {
      final nodeSent = (request.data['nodes'] as List).isNotEmpty;
      return FakeReply(200, {
        'node_id_map': {if (nodeSent) 'n1': 1},
        'segment_id_map': {'pipe': 42},
        'nodes': [if (nodeSent) _node(_ack)],
        'segments': [_segment(_ack)],
      });
    });
    server.on('GET', _get, (_) => FakeReply(200, _full(_latest)));
    worker = SyncWorker(
      repository: repo,
      incidentService: IncidentService(dio, repo, DeviceIdService(SecureStorageService())),
      boilerHouseService: BoilerHouseService(dio, repo),
      locationService: LocationService(dio, repo),
      mcService: ManagementCompanyService(dio),
      commentService: CommentService(dio),
      heatingNetworkService: HeatingNetworkService(dio, repo),
      cacheStore: OfflineCacheStore(db),
      dio: dio,
      isServerUnreachable: () => false,
    );
  });

  tearDown(() async {
    worker.dispose();
    dio.close(force: true);
    await db.close();
  });

  Future<void> queue({bool node = true}) async {
    await repo.saveLocalNetworkMutation(
      upsertNodes: [if (node) NetworkNodeModel.fromJson(_node(_ack))],
      upsertSegments: [
        PipeSegmentModel.fromJson({..._segment(_initial), 'name': 'Участок $_ack'}),
      ],
    );
  }

  Future<void> expectLatest() async {
    final pipe = (await repo.activeSegment('pipe'))!;
    expect(pipe.name, 'Участок $_latest');
    expect(pipe.syncStatus, 'synced');
    expect(pipe.updatedAt, _latest);
    final node = (await repo.getActiveNetworkNodes()).singleWhere((n) => n.backendId == 1);
    expect(node.name, 'ТК $_latest');
    expect(node.updatedAt, _latest);
    expect(await repo.getPendingChanges(), isEmpty);
  }

  test('Обычное подтверждение участка сохраняет связи без запроса графа', () async {
    replayHeader = null;
    await queue(node: false);
    expect(await worker.syncNow(), 1);
    final segment = (await repo.activeSegment('pipe'))!;
    expect(segment.startNodeLocalUuid, 'n1');
    expect(segment.endNodeLocalUuid, 'n2');
    expect(segment.manualLengthM, isNull);
    expect(segment.name, 'Участок $_ack');
    expect(server.calls, ['POST $_post']);
  });

  for (final header in ['X-Idempotent-Replayed', 'Idempotent-Replayed']) {
    test('$header не откатывает узел и участок после изменений другой сессии', () async {
      replayHeader = header;
      await queue();
      // Во время ожидания подтверждения обновление пропустит защищённые строки.
      await repo.upsertServerNetworkGraph(
        [
          NetworkNodeModel.fromJson(_node(_latest)),
          NetworkNodeModel.fromJson(_node(_initial, id: 2)),
        ],
        [PipeSegmentModel.fromJson(_segment(_latest))],
        reconcileMissing: true,
      );
      expect(await worker.syncNow(), 1);
      expect(server.calls, ['POST $_post', 'GET $_get']);
      await expectLatest();
    });
  }

  test('События во время POST и свежего GET приводят к одной записи и повтору чтения', () async {
    await queue();
    replayHeader = null;
    var reads = 0;
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) {
          if (response.requestOptions.method == 'POST' || reads == 1) {
            repo.invalidateSnapshot('heating_network');
          }
          handler.next(response);
        },
      ),
    );
    server.on('GET', _get, (_) => FakeReply(200, _full(++reads == 1 ? _initial : _latest)));
    expect(await worker.syncNow(), 1);
    expect(server.calls, ['POST $_post', 'GET $_get', 'GET $_get']);
    await expectLatest();
  });

  test('Удалённые в другой сессии объекты не возвращаются после повтора', () async {
    await queue();
    server.on('GET', _get, (_) => const FakeReply(200, {'nodes': [], 'segments': []}));
    expect(await worker.syncNow(), 1);
    expect(await repo.getActivePipeSegments(), isEmpty);
    expect(await repo.getActiveNetworkNodes(), isEmpty);
  });

  for (final failure in ['offline', 'cache', '404', '403']) {
    test('Отказ сверки $failure сохраняет ожидающую запись и её ключ до повтора', () async {
      await queue();
      final task = (await repo.getPendingChanges()).single;
      final key = SyncRepository.decodePayload(task)[SyncRepository.idempotencyField];
      expect(key, isNotEmpty);
      offlineSnapshot = failure == 'cache';
      server.on(
        'GET',
        _get,
        (_) => switch (failure) {
          'offline' => const FakeReply.offline(),
          'cache' => FakeReply(200, _full(_initial)),
          _ => FakeReply(int.parse(failure), {}),
        },
      );
      expect(await worker.syncNow(), 0);
      expect((await repo.getPendingChanges()).single.id, task.id);
      expect((await repo.activeSegment('pipe'))!.syncStatus, 'pending');
      offlineSnapshot = false;
      server.on('GET', _get, (_) => FakeReply(200, _full(_latest)));
      expect(await worker.syncNow(), 1);
      expect(await worker.syncNow(), 0);
      final posts = server.requests.where((r) => r.method == 'POST').toList();
      expect(posts.map((r) => r.headers['Idempotency-Key']), [key, key]);
      expect(posts.first.data, posts.last.data);
      expect(await repo.getActivePipeSegments(), hasLength(1));
      await expectLatest();
    });
  }

  test('Вторая локальная правка сохраняет введённое и версию своего подтверждения', () async {
    await queue();
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) async {
          if (response.requestOptions.method == 'GET') {
            final segment = (await repo.activeSegment('pipe'))!;
            await repo.saveLocalNetworkMutation(
              upsertSegments: [segment.copyWith(name: 'Ещё одна правка')],
            );
          }
          handler.next(response);
        },
      ),
    );
    expect(await worker.syncNow(), 1);
    final pipe = (await repo.activeSegment('pipe'))!;
    expect(pipe.name, 'Ещё одна правка');
    expect(pipe.syncStatus, 'pending');
    final task = (await repo.getPendingChanges()).single;
    expect(SyncRepository.decodePayload(task)['segment_versions'], {'pipe': _ack});
  });
}
