import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _Storage extends SecureStorageService {
  @override
  Future<String?> getAccessToken() async => 'test';
}

class _Device extends DeviceIdService {
  _Device(super.storage);

  @override
  Future<String> getDeviceId() async => 'test-device';

  @override
  Future<DeviceInfoData> getDeviceInfo() async => const DeviceInfoData(
    deviceType: 'test',
    deviceOs: 'test',
    deviceModel: 'test',
    deviceModelId: 'test',
  );
}

class _Sink extends Fake implements WebSocketSink {
  final frames = <Frame>[];
  int closes = 0;
  bool failAck = false;
  final closing = Completer<void>();

  @override
  void add(dynamic data) {
    if (closes > 0) throw StateError('closed');
    final frame = jsonDecode(data as String) as Frame;
    frames.add(frame);
    if (failAck && frame['type'] == 'ack') throw StateError('write failed');
  }

  @override
  Future<void> close([int? closeCode, String? closeReason]) {
    closes++;
    return closing.future;
  }
}

class _Socket extends Fake implements WebSocketChannel {
  final handshake = Completer<void>();
  final incoming = StreamController<String>();

  @override
  Future<void> get ready => handshake.future;
  @override
  Stream<String> get stream => incoming.stream;
  @override
  final _Sink sink = _Sink();
}

void main() {
  const platform = kIsWeb ? 'Web' : 'IO';
  late RealtimeService service;
  late TokenRefreshCoordinator session;
  late Dio tickets;
  late List<_Socket> spawned;
  late List<Duration> limits;
  late List<bool> states;

  setUp(() {
    spawned = [];
    limits = [];
    states = [];
    final storage = _Storage();
    session = TokenRefreshCoordinator(storage);
    tickets = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(requestOptions: request, statusCode: 200, data: {'ticket': 'test-ticket'}),
            );
          },
        ),
      );
    service = RealtimeService(
      storage,
      _Device(storage),
      transport: RealtimeTransport(() => 11),
      refreshCoordinator: session,
      ticketDio: tickets,
      connector: (uri, {required connectionTimeout}) {
        limits.add(connectionTimeout);
        final socket = _Socket();
        spawned.add(socket);
        return socket;
      },
    );
    service.connectionState.listen(states.add);
  });

  tearDown(() {
    service.dispose();
    tickets.close();
  });

  testWidgets('$platform: stalled ready releases startup at 15s and reconnects', (tester) async {
    var startupContinued = false;
    unawaited(
      service.connect().then((_) {
        startupContinued = true;
      }),
    );
    await tester.pump(Duration.zero);
    final stale = spawned.single;
    expect(limits.single, const Duration(seconds: 15));
    await tester.pump(const Duration(milliseconds: 14999));
    expect(startupContinued, isFalse);
    expect(stale.sink.closes, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(startupContinued, isTrue);
    expect(stale.sink.closes, 1);
    expect(service.isConnected, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(spawned, hasLength(2));
    final current = spawned.last;
    current.handshake.complete();
    await tester.pump(Duration.zero);
    expect(service.isConnected, isTrue);
    stale.handshake.complete();
    stale.sink.closing.completeError(StateError('late close'));
    await tester.pump(Duration.zero);
    expect(stale.sink.frames, isEmpty);
    expect(current.sink.frames.where((f) => f['type'] == 'hello'), hasLength(1));
    expect(current.sink.closes, 0);
    expect(states, [false, true]);
    service.disconnect();
  });

  testWidgets('$platform: old ready cannot detach the next session', (tester) async {
    unawaited(service.connect());
    await tester.pump(Duration.zero);
    final stale = spawned.single;
    service.pauseForGate(BackgroundProcessMode.transitioning);
    session.activateSession();
    unawaited(service.connect());
    await tester.pump(Duration.zero);
    final current = spawned.last;
    current.handshake.complete();
    await tester.pump(Duration.zero);
    stale.handshake.complete();
    await tester.pump(const Duration(seconds: 18));
    expect(stale.sink.closes, 1);
    expect(stale.sink.frames, isEmpty);
    expect(current.sink.closes, 0);
    expect(states, [false, true]);
    expect(spawned, hasLength(2));
    service.disconnect();
  });

  for (final fail in [false, true]) {
    testWidgets('$platform: logout flushes ACK before closing, failure=$fail', (tester) async {
      final logouts = <String>[];
      service.onForceLogout.listen(logouts.add);
      unawaited(service.connect());
      await tester.pump(Duration.zero);
      final socket = spawned.single;
      socket.handshake.complete();
      await tester.pump(Duration.zero);
      socket.sink.failAck = fail;
      service.ackMessage('earlier');
      socket.incoming.add(
        jsonEncode({
          if (fail) 'v': 3,
          'type': 'force_logout',
          'msg_id': 'logout',
          'data': {'reason': 'blocked'},
        }),
      );
      await tester.pump(Duration.zero);
      expect(logouts, ['blocked']);
      expect(socket.sink.frames.where((f) => f['type'] == 'ack').single['msg_ids'], [
        'earlier',
        'logout',
      ]);
      expect(service.ackBatchesCount, fail ? 0 : 1);
      expect(socket.sink.closes, 1);
      expect(service.isConnected, isFalse);
      unawaited(service.connect());
      unawaited(service.reconnectNow());
      await tester.pump(const Duration(minutes: 1));
      expect(spawned, hasLength(1));
      expect(states, [true, false]);
      session.activateSession();
      unawaited(service.connect());
      await tester.pump(Duration.zero);
      expect(spawned, hasLength(2));
      spawned.last.handshake.complete();
      await tester.pump(Duration.zero);
      expect(service.isConnected, isTrue);
      service.disconnect();
    });
  }
}
