import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import '../offline/fake_adapter.dart';

const _post = '/api/v1/heating-network/batch-sync';
const _full = '/api/v1/heating-network/full';
const _base = '2027-01-01T10:00:00.000001Z';
const _ack = '2027-01-01T10:00:00.000002Z';
const _a = NetworkNodeModel(
  localUuid: 'a',
  nodeType: NetworkNodeType.heatChamber,
  latitude: 42,
  longitude: 47,
);
const _b = NetworkNodeModel(
  localUuid: 'b',
  nodeType: NetworkNodeType.junction,
  latitude: 42.001,
  longitude: 47,
);
const _pipe = PipeSegmentModel(
  localUuid: 'p',
  startNodeLocalUuid: 'a',
  endNodeLocalUuid: 'b',
  coordinates: [LatLng(42, 47), LatLng(42.001, 47)],
  calculatedLengthM: 111.2,
);

class _Device extends Fake implements DeviceIdService {
  String id = 'device-1';
  @override
  Future<String> getDeviceId() async => id;
}

String _key(RequestOptions request) => request.headers['Idempotency-Key'] as String;

/// Хранилище квитанций не принимает другое тело с использованным ключом.
class _Server extends FakeAdapter {
  final receipts = <String, Map<String, dynamic>>{};
  final accepted = <String, String>{};
  bool loseReply = false;
  bool reject = false;
  bool replay = false;
  bool cache = false;
  Future<void> Function()? onSnapshot;
  Future<void> Function()? onAck;
  List<RequestOptions> get posts => requests.where((r) => r.uri.path == _post).toList();
  _Server() {
    on('POST', _post, _write);
    on('GET', _full, (_) => FakeReply(200, receipts.values.last));
  }

  FakeReply _write(RequestOptions req) {
    final key = _key(req);
    final data = req.data as Map;
    if (reject || (accepted.containsKey(key) && accepted[key] != jsonEncode(data))) {
      return const FakeReply(422, {'detail': 'Тело изменилось'});
    }
    final duplicate = accepted.containsKey(key);
    req.extra['replay'] = duplicate || replay;
    if (!duplicate) {
      final stamp = receipts.isEmpty ? _ack : '2027-01-01T10:00:00.000003Z';
      final nodes = [
        for (final entry in data['nodes'])
          {...entry as Map, 'id': entry['local_uuid'] == 'a' ? 1 : 2, 'updated_at': stamp},
      ];
      final segments = [
        for (final entry in data['segments'])
          {...entry as Map, 'id': 42, 'start_node_id': 1, 'end_node_id': 2, 'updated_at': stamp},
      ];
      accepted[key] = jsonEncode(data);
      receipts[key] = {
        'node_id_map': {for (final n in nodes) n['local_uuid']: n['id']},
        'segment_id_map': {for (final s in segments) s['local_uuid']: s['id']},
        'nodes': nodes,
        'segments': segments,
      };
    }
    return loseReply ? const FakeReply.offline() : FakeReply(200, receipts[key]);
  }

  void bind(Dio dio) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) async {
          final request = response.requestOptions;
          if (request.uri.path == _post) {
            if (request.extra['replay'] == true) {
              response.headers.set('X-Idempotent-Replayed', 'true');
            }
            await onAck?.call();
          }
          if (request.uri.path == _full) {
            if (cache) response.extra[offlineCacheExtraKey] = true;
            await onSnapshot?.call();
          }
          handler.next(response);
        },
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late SyncRepository repo;
  late SyncWorker worker;
  late _Device device;
  late _Server server;
  late Dio dio;
  late DateTime clock;

  void open() {
    repo = SyncRepository(db);
    worker = SyncWorker(
      repository: repo,
      incidentService: IncidentService(dio, repo, device),
      boilerHouseService: BoilerHouseService(dio, repo),
      locationService: LocationService(dio, repo),
      mcService: ManagementCompanyService(dio),
      commentService: CommentService(dio),
      heatingNetworkService: HeatingNetworkService(dio, repo, device),
      cacheStore: OfflineCacheStore(db),
      dio: dio,
      isServerUnreachable: () => false,
      now: () => clock,
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await TenantService.setOrganization(11);
    db = AppDatabase.forTesting(NativeDatabase.memory());
    device = _Device();
    server = _Server();
    dio = fakeDio(server);
    server.bind(dio);
    clock = DateTime.utc(2027, 1, 1);
    open();
  });
  tearDown(() async {
    worker.dispose();
    dio.close(force: true);
    await db.close();
    await TenantService.setOrganization(null);
  });

  Future<void> seed() => repo.upsertServerNetworkGraph(
    [_a.copyWith(backendId: 1, updatedAt: _base), _b.copyWith(backendId: 2, updatedAt: _base)],
    [_pipe.copyWith(backendId: 42, startNodeId: 1, endNodeId: 2, updatedAt: _base)],
  );

  Future<void> edit(String text) async {
    final seg = (await repo.activeSegment('p'))!;
    await repo.saveLocalNetworkMutation(
      upsertSegments: [seg.copyWith(name: text)],
      expectedSegment: seg,
    );
  }

  void samePacket() {
    final posts = server.posts;
    expect(_key(posts[0]), _key(posts[1]));
    expect(jsonEncode(posts[0].data), jsonEncode(posts[1].data));
    expect(posts[1].headers['X-Device-Id'], 'device-1');
    expect(posts[1].data['device_id'], 'device-1');
    expect((posts[1].data as Map<String, dynamic>).keys.where((k) => k.startsWith('_')), isEmpty);
  }

  test(
    'Правка при потере контрольного GET переходит на новый ключ и версию своей записи',
    () async {
      await seed();
      await edit('Первая');
      server
        ..replay = true
        ..cache = true
        ..onSnapshot = () => edit('Вторая');
      expect(await worker.syncNow(), 0);
      expect((await repo.activeSegment('p'))!.name, 'Вторая');
      expect(await repo.getPendingChanges(), hasLength(2));
      server
        ..cache = false
        ..replay = false
        ..onSnapshot = null;
      expect(await worker.syncNow(), 2);
      final requests = server.posts;
      expect(requests, hasLength(3));
      samePacket();
      expect(_key(requests[2]), isNot(_key(requests.first)));
      expect(requests[1].data['segments'].single['name'], 'Первая');
      expect(requests[2].data['segments'].single['name'], 'Вторая');
      expect(requests[2].data['segments'].single['if_unmodified_since'], _ack);
      expect((await repo.activeSegment('p'))!.name, 'Вторая');
      expect(server.accepted, hasLength(2));
      expect(await repo.getPendingChanges(), isEmpty);
    },
  );

  test('После потери ответа и перезапуска старое создание отправляется без новых правок', () async {
    await repo.saveLocalNetworkMutation(
      upsertNodes: [_a, _b],
      upsertSegments: [_pipe.copyWith(name: 'Строим')],
    );
    server.loseReply = true;
    expect(await worker.syncNow(), 0);
    final task = (await repo.getPendingChanges()).single;
    await repo.updatePendingStatus(task.id, 'syncing');
    worker.dispose();
    open();
    await repo.resetStuckSyncing();
    device.id = 'device-2';
    await edit('Правка');
    await edit('Последняя');
    expect(await repo.getPendingChanges(), hasLength(2));
    server.loseReply = false;
    expect(await worker.syncNow(), 2);
    samePacket();
    final last = server.posts.last.data;
    expect(last['device_id'], 'device-2');
    expect(last['nodes'], isEmpty);
    expect(last['segments'].single['name'], 'Последняя');
    expect(last['segments'].single['if_unmodified_since'], _ack);
    expect((await repo.activeSegment('p'))!.backendId, 42);
    expect(await repo.getActiveNetworkNodes(), hasLength(2));
    expect(server.accepted, hasLength(2));
  });

  test('Удаление после потерянного ответа создания ждёт назначенных версий', () async {
    await repo.saveLocalNetworkMutation(upsertNodes: [_a, _b], upsertSegments: [_pipe]);
    server.loseReply = true;
    expect(await worker.syncNow(), 0);
    await repo.saveLocalNetworkMutation(deleteNodeUuids: ['a', 'b'], deleteSegmentUuids: ['p']);
    expect(await repo.activeSegment('p'), isNull);
    server.loseReply = false;
    expect(await worker.syncNow(), 2);
    samePacket();
    final last = server.posts.last.data;
    expect(last['deleted_node_versions'], {'a': _ack, 'b': _ack});
    expect(last['deleted_segment_versions'], {'p': _ack});
    expect(last['nodes'], isEmpty);
    expect(last['segments'], isEmpty);
    expect(await repo.getActiveNetworkNodes(), isEmpty);
    expect(await repo.getActivePipeSegments(), isEmpty);
  });

  test('После потери ответа удаления в старое тело не попадает новая труба', () async {
    await seed();
    await repo.saveLocalNetworkMutation(deleteSegmentUuids: ['p']);
    server.loseReply = true;
    expect(await worker.syncNow(), 0);
    await repo.saveLocalNetworkMutation(upsertSegments: [_pipe.copyWith(localUuid: 'p2')]);
    server.loseReply = false;
    expect(await worker.syncNow(), 2);
    samePacket();
    expect(server.posts[1].data['deleted_segment_versions'], {'p': _base});
    expect(server.posts[1].data['segments'], isEmpty);
    expect(server.posts[2].data['deleted_segment_uuids'], isEmpty);
    expect(server.posts[2].data['segments'].single['local_uuid'], 'p2');
    expect(await repo.activeSegment('p'), isNull);
  });

  test('Локальная отмена новой трубы и узла не попадает в чужой ожидающий пакет', () async {
    await seed();
    await edit('Первая');
    server.loseReply = true;
    expect(await worker.syncNow(), 0);
    await repo.saveLocalNetworkMutation(
      upsertNodes: [_b.copyWith(localUuid: 'c')],
      upsertSegments: [_pipe.copyWith(localUuid: 'pc', endNodeLocalUuid: 'c')],
    );
    await repo.saveLocalNetworkMutation(deleteNodeUuids: ['c'], deleteSegmentUuids: ['pc']);
    final graph = await repo.getPendingHeatingNetworkChanges();
    expect(graph.deletedNodeUuids, isEmpty);
    expect(graph.deletedSegmentUuids, isEmpty);
    server.loseReply = false;
    expect(await worker.syncNow(), 2);
    expect(server.posts, hasLength(2));
    samePacket();
  });

  test('Смена сеанса во время сверки не применяет прежний снимок', () async {
    await seed();
    await edit('Первая');
    server
      ..replay = true
      ..onSnapshot = () async {
        await TenantService.setOrganization(22);
        await TenantService.setOrganization(11);
      };
    expect(await worker.syncNow(), 0);
    expect((await repo.activeSegment('p'))!.syncStatus, 'pending');
    expect(await repo.getPendingChanges(), hasLength(1));
    server.onSnapshot = null;
    expect(await worker.syncNow(), 1);
    samePacket();
  });

  test('Смена организации при ответе и до повтора исключает передачу чужих данных', () async {
    await seed();
    await edit('Первая');
    server.onAck = () => TenantService.setOrganization(22);
    expect(await worker.syncNow(), 0);
    expect((await repo.activeSegment('p'))!.syncStatus, 'pending');
    final count = server.calls.length;
    await expectLater(edit('Чужая'), throwsA(isA<NetworkQueueSessionChanged>()));
    expect((await repo.activeSegment('p'))!.name, 'Первая');
    expect(await worker.syncNow(), 0);
    expect(server.calls, hasLength(count));
    await TenantService.setOrganization(11);
    server.onAck = null;
    expect(await worker.syncNow(), 1);
    samePacket();
  });

  test('После 422 новую карточку не отправляют вместо старой даже при ручном повторе', () async {
    await seed();
    await edit('Отклонена');
    server.reject = true;
    final id = (await repo.getPendingChanges()).single.id;
    expect(await worker.syncNow(), 0);
    expect((await repo.getPendingChangeById(id))!.syncStatus, 'failed');
    await edit('Исправлена');
    expect(await worker.syncNow(), 0);
    expect(server.posts, hasLength(1));
    expect(await repo.retryPendingChange(id), isTrue);
    expect(await worker.syncNow(), 0);
    samePacket();
    final failed = (await repo.getPendingChangeById(id))!;
    expect(await repo.cancelPendingChange(failed), isTrue);
    server.reject = false;
    expect(await worker.syncNow(), 1);
    expect(server.posts.last.data['segments'].single['name'], 'Исправлена');
    expect(_key(server.posts.last), isNot(_key(server.posts.first)));
  });

  test('Истечение срока повтора не создаёт дубликат после потери подтверждения', () async {
    await seed();
    await edit('Причина');
    server.loseReply = true;
    final id = (await repo.getPendingChanges()).single.id;
    expect(await worker.syncNow(), 0);
    clock = clock.add(const Duration(days: 7));
    server.loseReply = false;
    expect(await worker.syncNow(), 0);
    expect(server.posts, hasLength(1));
    expect((await repo.getPendingChangeById(id))!.syncStatus, 'conflict');
  });

  test('Повтор вложения после успешного подтверждения не записывает граф ещё раз', () async {
    await seed();
    await edit('Первая');
    await repo.queueNetworkPhotoUpload(
      targetType: 'pipe_segment',
      targetLocalUuid: 'p',
      targetBackendId: 42,
      bytes: Uint8List.fromList([1, 2]),
      fileName: 'sample.bin',
    );
    const path = '/api/v1/heating-network/segments/42/photos';
    server.on('POST', path, (_) => const FakeReply.offline());
    expect(await worker.syncNow(), 0);
    expect((await repo.activeSegment('p'))!.syncStatus, 'synced');
    await edit('Вторая');
    server.on(
      'POST',
      path,
      (_) => const FakeReply(200, {
        'id': 7,
        'target_type': 'pipe_segment',
        'pipe_segment_id': 42,
        'url': '/sample',
      }),
    );
    expect(await worker.syncNow(), 2);
    expect(server.posts, hasLength(2));
    expect(_key(server.posts.first), isNot(_key(server.posts.last)));
    expect(await repo.getPendingNetworkPhotos(), isEmpty);
  });
}
