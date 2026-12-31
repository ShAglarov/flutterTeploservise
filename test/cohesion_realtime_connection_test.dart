import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/utils/constants.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _Storage extends SecureStorageService {
  String? access = 'test';
  String? refresh = 'test-refresh';
  int writes = 0;
  Completer<void>? clearing;

  @override
  Future<String?> getAccessToken() async => access;

  @override
  Future<String?> getRefreshToken() async => refresh;

  @override
  Future<void> saveAccessToken(String token) async {
    writes++;
    access = token;
  }

  @override
  Future<void> saveRefreshToken(String token) async {
    writes++;
    refresh = token;
  }

  @override
  Future<void> clearAuthData() async {
    await clearing?.future;
    access = refresh = null;
  }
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
  late _Storage storage;
  late Dio refresh;
  late Dio tickets;
  late List<_Socket> spawned;
  late List<Duration> limits;
  late List<bool> states;

  setUp(() {
    final oldBase = AppConstants.baseUrl;
    final oldSocket = AppConstants.wsBaseUrl;
    AppConstants.baseUrl = 'https://one.invalid/api/v1';
    AppConstants.wsBaseUrl = 'wss://one.invalid/api/v1/sync/ws';
    addTearDown(() {
      AppConstants.baseUrl = oldBase;
      AppConstants.wsBaseUrl = oldSocket;
    });
    spawned = [];
    limits = [];
    states = [];
    storage = _Storage();
    refresh = Dio(BaseOptions(baseUrl: AppConstants.baseUrl));
    session = TokenRefreshCoordinator(storage, refreshDio: refresh);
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
    refresh.close();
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

  testWidgets(
    'mobile: a silent socket is replaced even while the journal stays open',
    (tester) async {
      unawaited(service.connect());
      await tester.pump(Duration.zero);
      final socket = spawned.single;
      socket.handshake.complete();
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(seconds: 15));
      expect(socket.sink.frames.where((f) => f['type'] == 'ping'), hasLength(1));
      socket.incoming.add(jsonEncode({'type': 'pong'}));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(seconds: 15));
      expect(spawned, hasLength(1));
      expect(socket.sink.frames.where((f) => f['type'] == 'ping'), hasLength(2));
      await tester.pump(const Duration(seconds: 15));
      expect(spawned, hasLength(1));
      expect(socket.sink.frames.where((f) => f['type'] == 'ping'), hasLength(3));
      await tester.pump(const Duration(seconds: 4, milliseconds: 100));
      await tester.pump(Duration.zero);
      expect(spawned, hasLength(2));
      expect(socket.sink.closes, 1);
      spawned.last.handshake.complete();
      await tester.pump(Duration.zero);
      expect(service.isConnected, isTrue);
      service.disconnect();
    },
    variant: TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS, TargetPlatform.android}),
    skip: kIsWeb,
  );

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

  testWidgets('$platform: rejection interrupts ready before storage clears', (tester) async {
    var finished = false;
    unawaited(service.connect().then((_) => finished = true));
    await tester.pump(Duration.zero);
    final old = spawned.single;
    storage.clearing = Completer<void>();
    final rejection = session.rejectSession(session.generation);
    expect(session.active, isFalse);
    expect(old.sink.closes, 1);
    await tester.pump(Duration.zero);
    expect(finished, isTrue);
    old.handshake.complete();
    unawaited(service.connect());
    unawaited(service.reconnectNow());
    await tester.pump(const Duration(seconds: 20));
    expect(old.sink.frames, isEmpty);
    expect(states, isNot(contains(true)));
    expect(spawned, hasLength(1));
    storage.clearing!.complete();
    expect(await rejection, isTrue);
  });

  testWidgets('$platform: a new login owns the socket despite a late ready error', (tester) async {
    unawaited(service.connect());
    await tester.pump(Duration.zero);
    final old = spawned.single;
    session.activateSession();
    unawaited(service.connect());
    await tester.pump(Duration.zero);
    expect(spawned, hasLength(2));
    spawned.last.handshake.complete();
    await tester.pump(Duration.zero);
    old.handshake.completeError(StateError('old upgrade failed'));
    await tester.pump(const Duration(seconds: 20));
    expect(spawned, hasLength(2));
    expect(old.sink.closes, 1);
    expect(spawned.last.sink.closes, 0);
    expect(states, [false, true]);
    service.disconnect();
  });

  testWidgets('$platform: a delayed ticket cannot authorize a different server', (tester) async {
    final release = Completer<void>();
    var started = false;
    tickets.interceptors.insert(
      0,
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          started = true;
          await release.future;
          handler.next(request);
        },
      ),
    );
    final attempt = service.connect();
    await tester.pump(Duration.zero);
    expect(started, isTrue);
    AppConstants.baseUrl = 'https://two.invalid/api/v1';
    AppConstants.wsBaseUrl = 'wss://two.invalid/api/v1/sync/ws';
    release.complete();
    await tester.pump(Duration.zero);
    await attempt;
    expect(spawned, isEmpty);
    expect(states, isNot(contains(true)));
  });

  testWidgets('$platform: force_logout from a stale address cannot revoke the current login', (
    tester,
  ) async {
    final logouts = <String>[];
    service.onForceLogout.listen(logouts.add);
    unawaited(service.connect());
    await tester.pump(Duration.zero);
    final old = spawned.single;
    old.handshake.complete();
    await tester.pump(Duration.zero);
    final generation = session.generation;
    AppConstants.wsBaseUrl = 'wss://two.invalid/api/v1/sync/ws';
    old.incoming.add(jsonEncode({'type': 'force_logout', 'msg_id': 'stale'}));
    await tester.pump(const Duration(seconds: 20));
    expect(logouts, isEmpty);
    expect(session.generation, generation);
    expect(session.active, isTrue);
    expect(old.sink.closes, 1);
    expect(old.sink.frames.where((frame) => frame['type'] == 'ack'), isEmpty);
    expect(spawned, hasLength(1));
  });

  for (final phase in ['ready', 'timeout', 'backoff']) {
    testWidgets('$platform: address change during $phase cancels only the old attempt', (
      tester,
    ) async {
      unawaited(service.connect());
      await tester.pump(Duration.zero);
      final old = spawned.single;
      if (phase == 'backoff') {
        old.handshake.completeError(StateError('upgrade failed'));
        await tester.pump(Duration.zero);
      }
      if (phase == 'ready') {
        AppConstants.baseUrl = 'https://two.invalid/api/v1';
        old.handshake.complete();
      } else {
        AppConstants.wsBaseUrl = 'wss://two.invalid/api/v1/sync/ws';
      }
      await tester.pump(const Duration(seconds: 20));
      expect(old.sink.frames, isEmpty);
      expect(old.sink.closes, 1);
      expect(states, isNot(contains(true)));
      expect(spawned, hasLength(1));
      expect(session.active, isTrue);
      unawaited(service.connect());
      await tester.pump(Duration.zero);
      expect(spawned, hasLength(2));
      spawned.last.handshake.complete();
      await tester.pump(Duration.zero);
      expect(service.isConnected, isTrue);
      service.disconnect();
    });
  }

  testWidgets('$platform: force_logout invalidates an HTTP 401 refresh before its late 200', (
    tester,
  ) async {
    unawaited(service.connect());
    await tester.pump(Duration.zero);
    final socket = spawned.single;
    socket.handshake.complete();
    await tester.pump(Duration.zero);
    final delayed = Completer<void>();
    var refreshing = false;
    refresh.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          refreshing = true;
          await delayed.future;
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: {'access_token': 'late', 'refresh_token': 'late-refresh'},
            ),
          );
        },
      ),
    );
    final bus = RealtimeEventBus();
    final http = Dio(BaseOptions(baseUrl: AppConstants.baseUrl));
    addTearDown(() {
      http.close();
      bus.dispose();
    });
    var sends = 0;
    http.interceptors.add(
      AuthInterceptor(storage, bus, _Device(storage), refreshCoordinator: session, retryDio: http),
    );
    http.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          if (++sends > 1) {
            handler.resolve(Response(requestOptions: request, statusCode: 200));
            return;
          }
          handler.reject(
            DioException.badResponse(
              statusCode: 401,
              requestOptions: request,
              response: Response(requestOptions: request, statusCode: 401),
            ),
            true,
          );
        },
      ),
    );
    final pending = expectLater(
      http.get('/read'),
      throwsA(isA<DioException>().having((e) => e.type, 'type', DioExceptionType.cancel)),
    );
    await tester.pump(Duration.zero);
    expect(refreshing, isTrue);
    final generation = session.generation;
    bool? activeOnLogout;
    service.onForceLogout.listen((_) {
      activeOnLogout = session.active;
      unawaited(storage.clearAuthData());
    });
    socket.incoming.add(jsonEncode({'type': 'force_logout', 'msg_id': 'stop'}));
    await tester.pump(Duration.zero);
    delayed.complete();
    await tester.pump(Duration.zero);
    await pending;
    expect(activeOnLogout, isFalse);
    expect(session.generation, generation + 1);
    expect(storage.access, isNull);
    expect(storage.writes, 0);
    expect(storage.refresh, isNull);
    expect(sends, 1);
    expect(spawned, hasLength(1));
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
      expect(session.active, isFalse);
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
