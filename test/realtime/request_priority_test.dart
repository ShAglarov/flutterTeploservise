import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/request_priority.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';

ResponseBody _json([int status = 200]) => ResponseBody.fromString(
  '{"ok":true}',
  status,
  headers: {
    'content-type': ['application/json'],
  },
);

class _Http implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  final held = <String, Completer<ResponseBody>>{};
  final bodies = <String, String>{};
  Completer<ResponseBody> hold(String path) =>
      held[path] = Completer<ResponseBody>();
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    calls.add(options);
    if (stream != null) {
      bodies[options.path] = utf8.decode(
        await stream.expand((chunk) => chunk).toList(),
      );
    }
    final gate = held[options.path];
    return gate == null ? _json() : await gate.future;
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  const base = 'https://local.invalid/api/v1';
  late Dio dio;
  late _Http http;
  late RealtimeTransport socket;
  late RequestPriority priority;
  late List<Frame> sent;
  late int owner;
  void open() {
    socket.open(base, sent.add);
    socket.handle({
      'type': 'ready',
      'v': 3,
      'rpc': true,
      'organization_id': 10,
      'user_id': 20,
    });
  }

  List<Frame> frames(String type) =>
      sent.where((f) => f['type'] == type).toList();
  void reply(Frame f, {int status = 200, bool unsupported = false}) =>
      socket.handle({
        'v': 3,
        'type': 'result',
        'request_id': f['request_id'],
        'status': status,
        if (unsupported) 'unsupported': true,
        'body': '{}',
        'headers': {'content-type': 'application/json'},
      });
  Future<void> waitFor(bool Function() done) async {
    for (var n = 0; n < 100 && !done(); n++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(done(), isTrue);
  }

  Future<void> flush() => pumpEventQueue(times: 30);
  final cancelled = throwsA(
    isA<DioException>().having(
      (e) => e.type,
      'cancel',
      DioExceptionType.cancel,
    ),
  );
  setUp(() {
    owner = 1;
    http = _Http();
    sent = [];
    socket = RealtimeTransport(() => 10);
    priority = RequestPriority();
    dio = Dio(
      BaseOptions(baseUrl: base, headers: {'Authorization': 'Bearer local'}),
    );
    dio.httpClientAdapter = RealtimeAdapter(
      http,
      socket,
      priority: priority,
      sessionKey: (_) => owner,
    );
  });
  tearDown(() {
    socket.detach();
    dio.close(force: true);
    priority.dispose();
  });

  test(
    'Два фоновых запроса по WS и HTTP не задерживают команды, следующие страницы ждут все ответы',
    () async {
      open();
      final increment = http.hold('/sync/incremental');
      final first = dio.get(
        '/sync/bootstrap',
        queryParameters: {'section': 'accounts'},
      );
      final second = dio.get(
        '/sync/incremental',
        options: Options(extra: {httpOnlyExtraKey: true}),
      );
      await waitFor(
        () => frames('query').length == 1 && http.calls.length == 1,
      );
      final next = runBackgroundReads(() => dio.get('/locations/'));
      final last = dio.get(
        '/payment-documents/',
        options: Options(extra: {backgroundReadExtraKey: true}),
      );
      final save = http.hold('/accounts/1');
      final writes = [
        dio.post(
          '/incidents/',
          data: {'name': 'new'},
          options: Options(headers: {'Idempotency-Key': 'incident-once'}),
        ),
        dio.put(
          '/accounts/1',
          data: {'name': 'edit'},
          options: Options(extra: {httpOnlyExtraKey: true}),
        ),
        runBackgroundReads(
          () => dio.patch('/payment-documents/2', data: {'value': 32}),
        ),
        dio.delete('/locations/3'),
      ];
      await waitFor(
        () => frames('command').length == 3 && http.calls.length == 2,
      );
      expect(http.calls.last.path, '/accounts/1');
      expect(
        frames('command').map((x) => x['method']),
        unorderedEquals(['POST', 'PATCH', 'DELETE']),
      );
      expect(
        frames(
          'command',
        ).firstWhere((f) => f['method'] == 'POST')['command_id'],
        'incident-once',
      );
      reply(frames('query').single);
      increment.complete(_json());
      await Future.wait([first, second]);
      for (final command in frames('command')) {
        reply(command);
      }
      await flush();
      expect(frames('query'), hasLength(1));
      final card = dio.get('/incidents/1');
      await waitFor(() => frames('query').length == 2);
      expect(frames('query').last['path'], '/api/v1/incidents/1');
      reply(frames('query').last);
      await card;
      save.complete(_json());
      await Future.wait(writes);
      await waitFor(() => frames('query').length == 4);
      final resumed = frames('query').skip(2);
      expect(resumed.map((f) => f['path']), [
        '/api/v1/locations/',
        '/api/v1/payment-documents/',
      ]);
      for (final page in resumed) {
        reply(page);
      }
      await Future.wait([next, last]);
      expect(http.calls, hasLength(2));
    },
  );

  test(
    '12 занятых RPC чтения оставляют 4 места для команд, отказ до отправки сохраняет тело и ключ',
    () async {
      open();
      final reads = [for (var i = 0; i < 12; i++) dio.get('/accounts/$i')];
      await waitFor(() => frames('query').length == 12);
      await dio.get('/accounts/12');
      expect(http.calls.single.path, '/accounts/12');
      final writes = [
        for (final path in [
          'locations',
          'incidents',
          'accounts',
          'payment-documents',
        ])
          dio.post(
            '/$path/',
            data: {'path': path},
            options: Options(headers: {'Idempotency-Key': 'key-$path'}),
          ),
      ];
      await waitFor(() => frames('command').length == 4);
      expect(http.calls, hasLength(1));
      final commands = frames('command');
      for (final frame in commands) {
        reply(frame, unsupported: frame['command_id'] == 'key-incidents');
      }
      await Future.wait(writes);
      expect(http.calls.last.path, '/incidents/');
      expect(http.calls.last.headers['Idempotency-Key'], 'key-incidents');
      expect(jsonDecode(http.bodies['/incidents/']!), {'path': 'incidents'});
      expect(http.calls, hasLength(2));
      for (final read in frames('query')) {
        reply(read);
      }
      await Future.wait(reads);
    },
  );

  test(
    'Отмена отложенной страницы и активной команды не оставляет занятых мест',
    () async {
      open();
      final editing = CancelToken();
      final page = CancelToken();
      final write = expectLater(
        dio.put('/incidents/9', data: {}, cancelToken: editing),
        cancelled,
      );
      await waitFor(() => frames('command').isNotEmpty);
      final cancelledRead = expectLater(
        runBackgroundReads(() => dio.get('/locations/', cancelToken: page)),
        cancelled,
      );
      final next = dio.get('/sync/bootstrap');
      await flush();
      expect(frames('query'), isEmpty);
      page.cancel();
      await cancelledRead;
      editing.cancel();
      await write;
      await waitFor(() => frames('query').length == 1);
      expect(frames('query').single['path'], '/api/v1/sync/bootstrap');
      reply(frames('query').single);
      await next;
      expect(http.calls, isEmpty);
    },
  );

  test(
    'Ошибка, сбой адаптера и отмена HTTP освобождают очередь даже при неотвечающем сервере',
    () async {
      for (final failure in ['cancel', 'http', 'transport']) {
        final token = CancelToken();
        final held = http.hold('/accounts/$failure');
        final write = expectLater(
          dio.delete('/accounts/$failure', cancelToken: token),
          failure == 'cancel' ? cancelled : throwsA(isA<DioException>()),
        );
        await waitFor(
          () => http.calls.lastOrNull?.path == '/accounts/$failure',
        );
        final read = runBackgroundReads(
          () => dio.get('/payment-documents/$failure'),
        );
        await flush();
        expect(http.calls.last.path, '/accounts/$failure');
        if (failure == 'cancel') {
          token.cancel();
        } else if (failure == 'http') {
          held.complete(_json(403));
        } else {
          held.completeError(StateError('adapter error'));
        }
        await write;
        await read.timeout(const Duration(seconds: 1));
        expect(http.calls.last.path, '/payment-documents/$failure');
        if (!held.isCompleted) held.complete(_json());
      }
    },
  );

  test(
    'Чужая страница не отправляется после смены сеанса во время ожидания',
    () async {
      final hold = http.hold('/accounts/');
      final write = dio.post('/accounts/');
      await waitFor(() => http.calls.isNotEmpty);
      final obsolete = expectLater(dio.get('/sync/incremental'), cancelled);
      await flush();
      owner++;
      hold.complete(_json());
      await write;
      await obsolete;
      expect(http.calls, hasLength(1));
      await dio.get('/sync/incremental');
      expect(http.calls, hasLength(2));
    },
  );

  test(
    'Применение live не ждёт себя. Точечное чтение проходит поверх зоны прогрева',
    () async {
      final release = Completer<void>();
      final started = Completer<void>();
      final live = runBackgroundReads(
        () => priority.runLive(() async {
          await priority.yieldToCommands();
          await dio.get('/sync/bootstrap', queryParameters: {'ids': 12});
          started.complete();
          await release.future;
        }),
      );
      await started.future.timeout(const Duration(seconds: 1));
      final page = runBackgroundReads(() => dio.get('/accounts/'));
      await runBackgroundReads(
        () => runForegroundReads(() => dio.get('/incidents/4')),
      );
      await dio.get('/sync/bootstrap', queryParameters: {'ids': '111,112'});
      expect(http.calls.map((r) => r.path), [
        '/sync/bootstrap',
        '/incidents/4',
        '/sync/bootstrap',
      ]);
      release.complete();
      await live;
      await page;
      expect(http.calls.last.path, '/accounts/');
    },
  );

  test(
    'HTTP-заголовки не освобождают приоритет до чтения ответа. Старые страницы завершатся штатно',
    () async {
      final blocked = StreamController<Uint8List>();
      final response = http.hold('/locations/1');
      final command = dio.put('/locations/1', data: {'name': 'update'});
      await waitFor(() => http.calls.isNotEmpty);
      response.complete(ResponseBody(blocked.stream, 200));
      await waitFor(() => blocked.hasListener);
      final page = dio.get('/sync/bootstrap');
      await flush();
      expect(http.calls, hasLength(1));
      blocked.add(Uint8List.fromList(utf8.encode('{}')));
      await blocked.close();
      await Future.wait([command, page]);
      expect(http.calls.last.path, '/sync/bootstrap');
    },
  );

  test(
    'Отмена страницы при двух занятых местах сразу снимает ожидание, освобождение не дублирует следующую',
    () async {
      final old = http.hold('/sync/incremental');
      final first = dio.get('/sync/incremental');
      final stop = CancelToken();
      final blocked = http.hold('/sync/bootstrap');
      final second = expectLater(
        dio.get('/sync/bootstrap', cancelToken: stop),
        cancelled,
      );
      await waitFor(() => http.calls.length == 2);
      final waiting = CancelToken();
      final dropped = expectLater(
        runBackgroundReads(() => dio.get('/locations/', cancelToken: waiting)),
        cancelled,
      );
      final third = runBackgroundReads(() => dio.get('/payment-documents/'));
      await flush();
      expect(http.calls, hasLength(2));
      waiting.cancel();
      await dropped;
      expect(http.calls, hasLength(2));
      stop.cancel();
      await second;
      await third.timeout(const Duration(seconds: 1));
      blocked.complete(_json());
      old.complete(_json());
      await first;
      await flush();
      expect(http.calls.map((r) => r.path), [
        '/sync/incremental',
        '/sync/bootstrap',
        '/payment-documents/',
      ]);
    },
  );

  testWidgets(
    'Длинная серия правок даёт один шаг фону за интервал, затем освобождает остальные',
    (tester) async {
      final held = Completer<void>();
      final live = priority.runLive(() => held.future);
      final started = <int>[];
      final tasks = [
        for (var i = 1; i <= 3; i++)
          priority.send(
            RequestOptions(path: '/sync/bootstrap'),
            null,
            () async {
              started.add(i);
            },
          ),
      ];
      await tester.pump(const Duration(seconds: 4));
      expect(started, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      expect(started, [1]);
      await tester.pump(const Duration(seconds: 5));
      expect(started, [1, 2]);
      held.complete();
      await tester.pump();
      await Future.wait([...tasks, live]);
      expect(started, [1, 2, 3]);
    },
  );

  test(
    'Завершение контейнера отменяет ожидание, не трогая выполняемую запись',
    () async {
      final hold = http.hold('/incidents/');
      final writing = dio.post('/incidents/');
      await waitFor(() => http.calls.isNotEmpty);
      final pending = expectLater(dio.get('/sync/incremental'), cancelled);
      await flush();
      priority.dispose();
      await pending;
      hold.complete(_json());
      await writing;
      expect(http.calls, hasLength(1));
    },
  );
}
