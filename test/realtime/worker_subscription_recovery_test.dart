import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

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
  Future<void> get ready => Future.value();
  @override
  Stream<String> get stream => incoming.stream;
  @override
  late final _Sink sink = _Sink(incoming);
  void send(Frame frame) => incoming.add(jsonEncode(frame));
  List<Frame> frames(String type) =>
      sink.sent.where((e) => e['type'] == type).toList();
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
