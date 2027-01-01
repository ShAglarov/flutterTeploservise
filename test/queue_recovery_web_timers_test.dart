@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/pulse_http_web.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/request_priority.dart';

class _Local implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int status = 200;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    requests.add(options);
    if (body != null) await body.drain<void>();
    return ResponseBody.fromString(
      '{}',
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _url = 'https://local.invalid/api/v1';
const _payment = '/payment-documents/42/pay';
Options _replay() => Options(
  headers: {'Idempotency-Key': 'fixture-order', 'X-Offline-Write': '1'},
);

void main() {
  late _Local local;
  late Dio dio;
  late bool hidden;
  late RequestPriority priority;
  late RealtimeTransport socket;

  setUp(() {
    hidden = true;
    local = _Local();
    priority = RequestPriority();
    socket = RealtimeTransport(() => 11, currentUser: () => 7);
    dio = PulseWebDio(BaseOptions(baseUrl: _url), hidden: () => hidden)
      ..httpClientAdapter = RealtimeAdapter(local, socket, priority: priority);
  });
  tearDown(() {
    dio.close(force: true);
    priority.dispose();
    socket.detach();
  });

  // Count use of browser timers, independently of the test runner's flags.
  Future<int> timerCount(Future<void> Function() body) async {
    var count = 0;
    await runZoned(
      body,
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, delay, callback) {
          if (delay == Duration.zero) count++;
          return parent.createTimer(zone, delay, callback);
        },
      ),
    );
    return count;
  }

  test(
    'only hidden access reads and offline payments use ready events',
    () async {
      Future<int> read(String path) => timerCount(() => dio.get(path));
      Future<int> write(String path, [Options? opts]) =>
          timerCount(() => dio.post(path, options: opts));
      for (final path in ['/health/ping', '/permissions/me', '/users/me']) {
        expect(await read(path), 0);
      }
      for (final path in [_payment, '$_payment-auto']) {
        expect(await write(path, _replay()), 0);
      }
      expect(await write(_payment), greaterThan(0));
      expect(await read('/locations/count'), greaterThan(0));
      hidden = false;
      expect(await read('/users/me'), greaterThan(0));
      expect(await write(_payment, _replay()), greaterThan(0));
      expect(local.requests, hasLength(9));
    },
  );

  test(
    'a request follows visibility changes and releases its timer override',
    () async {
      hidden = false;
      late Zone requestZone;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requestZone = Zone.current;
            hidden = true;
            handler.next(options);
          },
        ),
      );
      final before = await timerCount(() => dio.get('/users/me'));
      expect(before, greaterThan(0));
      var lateEvent = false;
      await requestZone.run(() => Future<void>(() => lateEvent = true));
      expect(lateEvent, isTrue);
      expect(await timerCount(() => dio.get('/users/me')), 0);
    },
  );

  test(
    'cancellation, ticks, scheduling zone and positive deadlines are retained',
    () async {
      final key = Object();
      final events = <String>[];
      final delayed = <Duration>[];
      final periodic = <Duration>[];
      late Timer cancelled, delivered;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final owner = Zone.current;
            cancelled = Timer(Duration.zero, () => events.add('cancelled'))
              ..cancel();
            Timer(
              const Duration(seconds: 9),
              () => events.add('late'),
            ).cancel();
            Timer.periodic(
              const Duration(seconds: 30),
              (_) => events.add('periodic'),
            ).cancel();
            delivered = Timer(Duration.zero, () {
              events.add(
                identical(owner, Zone.current) && Zone.current[key] == 7
                    ? 'same'
                    : 'lost',
              );
              handler.next(options);
            });
            scheduleMicrotask(() => events.add('microtask'));
          },
        ),
      );
      await runZoned(
        () => dio.get('/users/me'),
        zoneValues: {key: 7},
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, callback) {
            if (duration > Duration.zero) delayed.add(duration);
            return parent.createTimer(zone, duration, callback);
          },
          createPeriodicTimer: (self, parent, zone, duration, callback) {
            periodic.add(duration);
            return parent.createPeriodicTimer(zone, duration, callback);
          },
        ),
      );
      expect(events, ['microtask', 'same']);
      expect(cancelled.isActive, isFalse);
      expect(cancelled.tick, 0);
      expect(delivered.isActive, isFalse);
      expect(delivered.tick, 1);
      expect(delayed, contains(const Duration(seconds: 9)));
      expect(periodic, [const Duration(seconds: 30)]);
    },
  );

  test(
    'a revoked owner between scheduling and dispatch stops the request',
    () async {
      final gate = BackgroundProcessGate(
        initialMode: BackgroundProcessMode.active,
      );
      addTearDown(gate.dispose);
      final access = QueueAuthorization(
        gate: gate,
        isCurrent: () => true,
        verified: () => true,
        refresh: () async => true,
      );
      expect(await access.authorize(), isTrue);
      // Schedule the continuation under the old owner, then switch the
      // generation before MessageChannel can deliver that specific event.
      var pending = false;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final next = Timer(Duration.zero, () => handler.next(options));
            pending = next.isActive;
            gate.transitionTo(BackgroundProcessMode.transitioning);
          },
        ),
      );
      final request = guardDelivery(
        dio,
        access,
        () => dio.post(_payment, options: _replay()),
      );
      await expectLater(request, throwsA(predicate<Object>(deliveryPaused)));
      expect(pending, isTrue);
      expect(local.requests, isEmpty);
    },
  );

  test('a cancelled payment does not reach either transport', () async {
    final token = CancelToken();
    final request = dio.post(_payment, options: _replay(), cancelToken: token);
    token.cancel();
    await expectLater(
      request,
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.cancel,
        ),
      ),
    );
    await dio.get('/health/ping');
    expect(local.requests.single.path, '/health/ping');
  });

  test('permission denial stops delivery and preserves the 403', () async {
    local.status = 403;
    final gate = BackgroundProcessGate(
      initialMode: BackgroundProcessMode.active,
    );
    addTearDown(gate.dispose);
    int? status;
    final access = QueueAuthorization(
      gate: gate,
      isCurrent: () => true,
      verified: () => true,
      refresh: () async {
        try {
          await dio.get('/permissions/me');
          return true;
        } on DioException catch (error) {
          status = error.response?.statusCode;
          rethrow;
        }
      },
    );
    if (await access.authorizeRecovery()) {
      await guardDelivery(
        dio,
        access,
        () => dio.post(_payment, options: _replay()),
      );
    }
    expect(status, 403);
    expect(access.canSend, isFalse);
    expect(local.requests.single.path, '/permissions/me');
  });

  test(
    'one WebSocket command keeps its key and the live priority zone',
    () async {
      final frames = <Frame>[];
      dio.options.headers['Authorization'] = 'Bearer fixture';
      socket.open(_url, (f) {
        if (f['type'] != 'command') return;
        frames.add(f);
        scheduleMicrotask(
          () => socket.handle({
            'type': 'result',
            'v': 3,
            'request_id': f['request_id'],
            'status': 200,
            'body': jsonEncode({'ok': true}),
            'headers': {'content-type': 'application/json'},
          }),
        );
      });
      socket.handle({
        'type': 'ready',
        'v': 3,
        'organization_id': 11,
        'user_id': 7,
        'rpc': true,
      });
      final key = Object();
      final values = <Object?>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (opts, h) async {
            values.add(Zone.current[key]);
            await priority.yieldToCommands();
            h.next(opts);
          },
        ),
      );
      final result = await runZoned(
        () => priority.runLive(
          () => guardDelivery(
            dio,
            null,
            () => dio.post(_payment, options: _replay(), data: {'amount': 1}),
            permission: () => true,
          ),
        ),
        zoneValues: {key: 7},
      ).timeout(const Duration(seconds: 3));
      expect(result.data, {'ok': true});
      expect(values, [7]);
      expect(frames.single['command_id'], 'fixture-order');
      expect(frames.single['x-offline-write'], '1');
      expect(local.requests, isEmpty);
    },
  );
}
