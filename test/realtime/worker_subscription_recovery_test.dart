import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../offline/fake_adapter.dart';

const _ready = {
  'v': 3,
  'type': 'ready',
  'rpc': true,
  'replay': true,
  'head_supported': true,
  'organization_id': 10,
  'user_id': 20,
  'device_id': 'phone',
};
Frame _subscribed(String epoch, int head) => {
  'v': 3,
  'type': 'subscribed',
  'organization_id': 10,
  'user_id': 20,
  'epoch': epoch,
  'head': head,
};

class _Storage extends SecureStorageService {
  @override
  Future<String> getAccessToken() async => 'local';
}

class _Device extends DeviceIdService {
  _Device(super.storage);
  @override
  Future<String> getDeviceId() async => 'phone';
  @override
  Future<DeviceInfoData> getDeviceInfo() async => const DeviceInfoData(
    deviceType: 'Phone',
    deviceOs: 'iOS',
    deviceModel: 'Test',
    deviceModelId: 'phone',
  );
}

class _Sink extends Fake implements WebSocketSink {
  _Sink(this.incoming);
  final StreamController<String> incoming;
  final sent = <Frame>[];
  @override
  void add(dynamic value) {
    final frame = jsonDecode(value as String) as Frame;
    sent.add(frame);
    if (frame['type'] == 'ping') incoming.add(jsonEncode({'type': 'pong'}));
  }

  @override
  Future<void> close([int? code, String? reason]) => incoming.close();
}

class _Socket extends Fake implements WebSocketChannel {
  final incoming = StreamController<String>();
  @override
  int? closeCode;
  @override
  Future<void> get ready => Future.value();
  @override
  Stream<String> get stream => incoming.stream;
  @override
  late final _Sink sink = _Sink(incoming);
  void send(Frame frame) => incoming.add(jsonEncode(frame));
  List<Frame> frames(String type) =>
      sink.sent.where((e) => e['type'] == type).toList();
}

// Keep the real repository's point/version checks, without opening a database.
class _Db extends Fake implements AppDatabase {
  @override
  Future<T> transaction<T>(
    Future<T> Function() body, {
    bool requireNew = false,
  }) => body();
}

class _MapCopy extends SyncRepository {
  _MapCopy() : super(_Db(), isRsoOnly: false);
  final marks = <String, int>{};
  bool pending = false;
  var boiler = BoilerHouseResponse(
    id: 33,
    address: 'Учебная',
    latitude: 0,
    longitude: 0,
    createdAt: '2027-01-01',
    totalBoilersCount: 2,
  );

  @override
  Future<bool> protectsMapPoint(
    String scope,
    int id, {
    bool deleting = false,
  }) async => pending;

  @override
  Future<void> upsertBoilerHouses(
    List<BoilerHouseResponse> boilerHouses,
  ) async {
    boiler = boilerHouses.single;
  }

  @override
  Future<void> updateSyncCursor(String key, int actionId) async {
    marks[key] = actionId;
  }
}

class _Cache extends Fake implements OfflineCacheStore {
  final blocked = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> invalidateHttpPrefixes(
    Iterable<String> prefixes, {
    void Function()? onFenced,
    bool readHint = false,
  }) async {
    onFenced?.call();
  }

  @override
  Future<Set<String>> installedProjections(
    Set<String> scopes, {
    required bool full,
  }) async {
    if (!blocked.isCompleted) {
      blocked.complete();
      await release.future;
    }
    return {};
  }

  @override
  Future<Set<String>> knownCollections(Set<String> candidates) async => {};
}

class _Grants extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {PermissionKey.boilerHouseRead: true},
  );

  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

void main() {
  late RealtimeTransport transport;
  late RealtimeService service;
  late Dio tickets;
  late List<_Socket> sockets;
  late int user;
  late int org;
  late List<Set<String>> effects;
  Completer<void>? commit;
  const beat = Duration(seconds: 15);
  Future<void> connect(WidgetTester tester) async {
    final startup = service.connect();
    await tester.pump(Duration.zero);
    await startup;
  }

  final ios = TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS});

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    user = 20;
    org = 10;
    effects = [];
    sockets = [];
    commit = null;
    transport = RealtimeTransport(() => org, currentUser: () => user);
    transport.bind((
      scopes, {
      required recovery,
      required entityIds,
      required actionHead,
    }) async {
      effects.add(scopes);
      await commit?.future;
    });
    final storage = _Storage();
    tickets = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: {'ticket': 'local'},
              ),
            );
          },
        ),
      );
    service = RealtimeService(
      storage,
      _Device(storage),
      transport: transport,
      ticketDio: tickets,
      connector: (_, {required connectionTimeout}) {
        final socket = _Socket();
        sockets.add(socket);
        return socket;
      },
    );
  });
  tearDown(() {
    service.dispose();
    tickets.close();
  });

  group('Восстановление карты после 1012', () {
    late _MapCopy repo;
    late _Cache cache;
    late _Grants grants;
    late FakeAdapter server;
    late ProviderContainer container;
    late DataSyncService sync;
    late bool session;
    late List<String> remote;
    const path = '/api/v1/boiler-houses/33';
    const point = {
      'boiler_house': ['33'],
    };
    void startMap() {
      session = true;
      repo = _MapCopy();
      cache = _Cache();
      grants = _Grants();
      server = FakeAdapter()
        ..on(
          'GET',
          path,
          (_) => FakeReply(200, {
            ...repo.boiler.toJson(),
            'address': 'Учебная новая',
            'total_boilers_count': 3,
          }),
        );
      final dio = fakeDio(server);
      container = ProviderContainer(
        overrides: [
          permissionStateProvider.overrideWith(() => grants),
          offlineCacheStoreProvider.overrideWithValue(cache),
          boilerHouseServiceProvider.overrideWithValue(
            BoilerHouseService(dio, repo),
          ),
        ],
      );
      sync = DataSyncService(
        container.read(Provider<Ref>((ref) => ref)),
        repo,
        service,
        _Device(_Storage()),
      );
      remote = [];
      container
          .read(realtimeEventBusProvider)
          .remoteEvents
          .listen((e) => remote.add(e.entityType));
      transport.bind(
        (
          scopes, {
          required recovery,
          required entityIds,
          required actionHead,
        }) => sync.applyCommittedScopes(
          scopes,
          recovery: recovery,
          entityIds: entityIds,
          actionHead: actionHead,
          liveSession: () => session,
        ),
      );
    }

    void closeMap() {
      service.disconnect();
      sync.dispose();
      if (!cache.release.isCompleted) cache.release.complete();
      container.dispose();
    }

    Frame page(int after, int through, Frame changes) => {
      'v': 3,
      'type': 'changes',
      'organization_id': 10,
      'epoch': 'map',
      'after': after,
      'through': through,
      'head': through,
      'bootstrap_ids': true,
      'last_action_id': 80 + through,
      'effects': changes,
      'recovery': true,
    };

    Future<_Socket> restart(
      WidgetTester t,
      Frame effects, {
      bool priorPage = true,
    }) async {
      startMap();
      await connect(t);
      final old = sockets.single;
      old.send(_ready);
      await t.pump();
      old.send(page(0, 7, {}));
      await t.pump();
      expect(old.frames('applied').single['applied_through'], 7);
      if (priorPage) {
        old.send(
          page(7, 8, {
            'account': ['1'],
          }),
        );
        await t.pump();
        expect(cache.blocked.isCompleted, isTrue);
      }
      old.closeCode = 1012;
      await old.incoming.close();
      await t.pump(const Duration(seconds: 2));
      final fresh = sockets.last;
      expect(fresh, isNot(same(old)));
      fresh.send(_ready);
      await t.pump();
      expect(fresh.frames('resume').single['after'], 7);
      fresh.send(_subscribed('map', 9));
      fresh.send(
        page(7, 9, {
          'account': ['1'],
          ...effects,
        }),
      );
      await t.pump();
      expect(cache.blocked.isCompleted, isTrue);
      return fresh;
    }

    testWidgets(
      'Котельная обновляется до завершения старой страницы, ACK ждёт записи',
      (t) async {
        final fresh = await restart(t, point);
        await t.pump(const Duration(milliseconds: 200));
        expect(server.calls, ['GET $path']);
        expect(repo.boiler.address, 'Учебная новая');
        expect(repo.boiler.totalBoilersCount, 3);
        expect(remote, ['boiler_house']);
        expect(repo.marks, isEmpty);
        expect(fresh.frames('applied'), isEmpty);
        fresh.send(
          page(7, 9, {
            'account': ['1'],
            ...point,
          }),
        );
        await t.pump(const Duration(seconds: 130));
        expect(server.calls, hasLength(1));
        expect(fresh.frames('applied'), isEmpty);
        cache.release.complete();
        await t.pump(Duration.zero);
        expect(server.calls, ['GET $path', 'GET $path']);
        expect(repo.marks['realtime:row:boiler_house:33'], 89);
        expect(fresh.frames('applied').single['applied_through'], 9);
        expect(sockets.first.frames('applied').single['applied_through'], 7);
        closeMap();
      },
      variant: ios,
    );

    testWidgets('Подготовка самой страницы не задерживает чтение точки', (
      t,
    ) async {
      final fresh = await restart(t, point, priorPage: false);
      await t.pump(const Duration(milliseconds: 200));
      expect(repo.boiler.totalBoilersCount, 3);
      expect(repo.marks, isEmpty);
      expect(fresh.frames('applied'), isEmpty);
      cache.release.complete();
      await t.pump(Duration.zero);
      expect(server.calls, ['GET $path', 'GET $path']);
      expect(fresh.frames('applied').single['applied_through'], 9);
      closeMap();
    }, variant: ios);

    testWidgets('Быстрый повтор не дублирует чтение', (t) async {
      final fresh = await restart(t, point);
      cache.release.complete();
      await t.pump(const Duration(seconds: 1));
      expect(server.calls, ['GET $path']);
      expect(repo.boiler.totalBoilersCount, 3);
      expect(fresh.frames('applied').single['applied_through'], 9);
      closeMap();
    }, variant: ios);

    testWidgets('После ошибки раннего чтения запись остаётся в очереди', (
      t,
    ) async {
      final fresh = await restart(t, point);
      final ok = server.routes['GET $path']!;
      server.on('GET', path, (_) => const FakeReply(503));
      await t.pump(const Duration(milliseconds: 200));
      expect(server.calls, ['GET $path']);
      expect(repo.boiler.totalBoilersCount, 2);
      expect(repo.marks, isEmpty);
      expect(fresh.frames('applied'), isEmpty);
      server.on('GET', path, ok);
      cache.release.complete();
      await t.pump(Duration.zero);
      expect(repo.boiler.totalBoilersCount, 3);
      expect(fresh.frames('applied').single['applied_through'], 9);
      closeMap();
    }, variant: ios);

    for (final reason in [
      'нет прав',
      'изменение прав',
      'смена организации',
      'слишком много точек',
      'вся коллекция',
      'смена сессии',
      'локальная правка',
    ]) {
      testWidgets('Раннее чтение не подменяет данные — $reason', (t) async {
        final fresh = await restart(t, {
          ...point,
          if (reason == 'изменение прав') 'user_permission': null,
          if (reason == 'смена организации') 'organization': null,
          if (reason == 'слишком много точек')
            'boiler_house': List.generate(13, (i) => '${i + 1}'),
          if (reason == 'вся коллекция') 'boiler_house': null,
        });
        if (reason == 'нет прав') {
          container.read(permissionStateProvider);
          grants.revoke();
        }
        session = reason != 'смена сессии';
        repo.pending = reason == 'локальная правка';
        await t.pump(const Duration(milliseconds: 200));
        expect(server.calls, repo.pending ? ['GET $path'] : isEmpty);
        if (!repo.pending) expect(remote, isEmpty);
        expect(repo.boiler.totalBoilersCount, 2);
        expect(repo.marks, isEmpty);
        expect(fresh.frames('applied'), isEmpty);
        closeMap();
      }, variant: ios);
    }
  });

  testWidgets(
    'Потерянный hello, временно выключенный журнал и пропуск первой страницы домов и инцидентов',
    (t) async {
      await connect(t);
      final s = sockets.single;
      expect(s.frames('hello'), hasLength(1));
      await t.pump(beat);
      expect(s.frames('hello'), hasLength(2));
      s.send({..._ready, 'replay': false, 'head_supported': false});
      await t.pump();
      expect(transport.diagnostics.phase, ReplayPhase.disabled);
      expect(s.frames('resume'), isEmpty);
      for (var n = 0; n < 4; n++) {
        await t.pump(beat);
      }
      expect(s.frames('hello'), hasLength(3));
      s.send(_ready);
      s.send(_ready);
      await t.pump();
      expect(s.frames('resume').single['include_head'], true);
      expect(transport.replayActive, isFalse);
      expect(transport.diagnostics.phase, ReplayPhase.waiting);
      // RPC and pong still work while the server has missed the resume.
      await t.pump(beat);
      expect(s.frames('resume'), hasLength(2));
      s.send(_subscribed('journal', 2));
      await t.pump();
      expect(transport.diagnostics.phase, ReplayPhase.catchingUp);
      expect(s.frames('applied'), isEmpty);
      await t.pump(beat);
      expect(s.frames('resume'), hasLength(3));
      expect(s.frames('resume').last['after'], 0);
      expect(s.frames('resume').last['epoch'], '');
      commit = Completer<void>();
      s.send({
        'v': 3,
        'type': 'changes',
        'organization_id': 10,
        'epoch': 'journal',
        'after': 0,
        'through': 2,
        'head': 2,
        'effects': {
          'saved_location': ['111'],
          'incident': ['33'],
        },
      });
      await t.pump();
      expect(effects.single, {'incident', 'saved_location'});
      for (var n = 0; n < 5; n++) {
        await t.pump(beat);
      }
      expect(s.frames('resume'), hasLength(3));
      expect(s.frames('applied'), isEmpty);
      commit!.complete();
      await t.pump();
      expect(s.frames('applied').single['applied_through'], 2);
      expect(transport.replayActive, isTrue);
      for (var n = 0; n < 3; n++) {
        await t.pump(beat);
      }
      expect(s.frames('resume'), hasLength(3));
      await t.pump(beat);
      expect(s.frames('resume'), hasLength(4));
      expect(s.frames('resume').last['after'], 2);
      s.send(_subscribed('journal', 2));
      await t.pump();
      expect(transport.diagnostics.phase, ReplayPhase.subscribed);
      expect(sockets, hasLength(1));
      service.disconnect();
    },
    variant: ios,
  );

  testWidgets(
    'Живой pong без подписки обновляет сокет только один раз до подтверждения',
    (t) async {
      await connect(t);
      sockets.single.send(_ready);
      await t.pump();
      for (var n = 0; n < 3; n++) {
        await t.pump(beat);
      }
      await t.pump(const Duration(seconds: 2));
      expect(sockets, hasLength(2));
      final fresh = sockets.last;
      fresh.send(_ready);
      await t.pump();
      for (var n = 0; n < 10; n++) {
        await t.pump(beat);
      }
      expect(sockets, hasLength(2));
      expect(fresh.frames('resume').length, lessThanOrEqualTo(5));
      fresh.send(_subscribed('', 0));
      await t.pump();
      expect(transport.replayActive, isTrue);
      service.disconnect();
    },
    variant: ios,
  );

  testWidgets(
    'После короткого сна живая сессия заново читает голову. Чужой ready и чужое подтверждение игнорируются',
    (t) async {
      await connect(t);
      final s = sockets.single;
      s.send({..._ready, 'user_id': 21});
      s.send({..._ready, 'organization_id': 11});
      await t.pump();
      expect(s.frames('resume'), isEmpty);
      s.send(_ready);
      await t.pump();
      s.send({..._subscribed('', 0), 'user_id': 21});
      s.send({..._subscribed('', 0), 'organization_id': 11});
      await t.pump();
      expect(transport.replayActive, isFalse);
      await service.nudgedReconnect(reason: 'short_mobile_resume');
      expect(s.frames('resume'), hasLength(2));
      s.send(_subscribed('empty', 0));
      await t.pump();
      expect(transport.replayActive, isTrue);
      expect(transport.diagnostics.phase, ReplayPhase.subscribed);
      user = 21;
      expect(transport.replayActive, isFalse);
      await t.pump(beat);
      expect(s.frames('resume'), hasLength(2));
      service.disconnect();
      await connect(t);
      final fresh = sockets.last;
      fresh.send(_ready);
      fresh.send({..._ready, 'user_id': 21});
      await t.pump();
      expect(fresh.frames('resume').single['after'], 0);
      org = 11;
      fresh.send({..._subscribed('', 0), 'user_id': 21});
      await t.pump();
      expect(transport.replayActive, isFalse);
      service.disconnect();
    },
    variant: ios,
  );

  testWidgets(
    'Замена worker не обнуляет курсор, смена эпохи требует принятой локальной страницы',
    (t) async {
      await connect(t);
      final old = sockets.single;
      old.send(_ready);
      await t.pump();
      old.send({
        'v': 3,
        'type': 'changes',
        'organization_id': 10,
        'epoch': 'old',
        'after': 0,
        'through': 7,
        'head': 7,
        'effects': {
          'saved_location': ['111'],
        },
      });
      await t.pump();
      expect(old.frames('applied').single['applied_through'], 7);
      await old.incoming.close();
      await t.pump(const Duration(seconds: 2));
      final fresh = sockets.last;
      expect(fresh, isNot(same(old)));
      // Registration is delayed, but ordinary ping/pong is still live.
      await t.pump(beat);
      await t.pump(beat);
      expect(fresh.frames('hello'), hasLength(2));
      fresh.send(_ready);
      await t.pump();
      expect(fresh.frames('resume').single['epoch'], 'old');
      expect(fresh.frames('resume').single['after'], 7);
      fresh.send(_subscribed('new', 0));
      await t.pump();
      expect(transport.diagnostics.phase, ReplayPhase.catchingUp);
      await t.pump(beat);
      expect(fresh.frames('resume').last['after'], 7);
      expect(fresh.frames('applied'), isEmpty);
      fresh.send({
        'v': 3,
        'type': 'changes',
        'organization_id': 10,
        'epoch': 'new',
        'after': 7,
        'through': 0,
        'head': 0,
        'effects': {'system': null},
        'reset': true,
      });
      await t.pump();
      expect(effects.last, {'system'});
      expect(fresh.frames('applied').single['applied_through'], 0);
      expect(fresh.frames('applied').single['epoch'], 'new');
      service.disconnect();
    },
    variant: ios,
  );
  testWidgets(
    'Прежний сервер остаётся доступен, пока клиент восстанавливает подписку с низкой частотой',
    (t) async {
      await connect(t);
      final s = sockets.single;
      s.send({..._ready, 'head_supported': false});
      await t.pump();
      expect(transport.replayActive, isTrue);
      for (var n = 0; n < 8; n++) {
        await t.pump(beat);
      }
      expect(s.frames('resume'), hasLength(3));
      expect(s.frames('resume').last.containsKey('include_head'), isFalse);
      expect(sockets, hasLength(1));
      service.disconnect();
    },
    variant: ios,
  );
}
