import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';

void main() {
  group('Selected API owns the current probe', () {
    late ServerManagerNotifier manager;
    late ServerReachabilityNotifier monitor;
    late ProviderContainer container;
    late String id;
    late List<Completer<bool>> calls;

    setUp(() async {
      calls = [];
      manager = ServerManagerNotifier(
        read: (key) async => null,
        write: (key, value) async {},
        onServerSwitch: () async {},
      );
      id = (await manager.addServer('A', 'a.invalid')).id;
      container = ProviderContainer(
        overrides: [
          serverManagerProvider.overrideWithValue(manager),
          serverReachabilityProvider.overrideWith(
            () => ServerReachabilityNotifier(() {
              final pending = Completer<bool>();
              calls.add(pending);
              return pending.future;
            }),
          ),
        ],
      );
      monitor = container.read(serverReachabilityProvider.notifier);
    });

    tearDown(() {
      container.dispose();
      manager.dispose();
    });

    test(
      'late A and superseded B do not resolve login or banner for latest B',
      () async {
        monitor.recordSuccessFast();
        final old = monitor.probeNow();
        await manager.updateServer(id, url: 'b.invalid');
        expect(
          container.read(connectionStatusProvider),
          ConnectionStatus.reconnecting,
        );
        expect(calls, hasLength(2));
        final login = monitor.probeStartupFast();
        final latest = monitor.probeNow(force: true);
        expect(calls, hasLength(3));
        calls[0].complete(true);
        calls[1].complete(true);
        expect(await old, isFalse);
        await container.pump();
        expect(monitor.probeNow(), same(latest));
        calls.last.complete(false);
        expect(await login, isFalse);
        expect(await latest, isFalse);
        expect(
          container.read(connectionStatusProvider),
          ConnectionStatus.offline,
        );
        final recovery = monitor.probeNow(force: true);
        calls.last.complete(true);
        expect(await recovery, isTrue);
        expect(await monitor.probeStartupFast(), isTrue);
        expect(
          container.read(connectionStatusProvider),
          ConnectionStatus.online,
        );
      },
    );

    test(
      'A → B → A invalidates even the startup deadline and preserves last attempt',
      () async {
        final login = monitor.probeStartupFast(
          timeout: const Duration(milliseconds: 35),
        );
        await manager.updateServer(id, url: 'b.invalid');
        await manager.updateServer(id, url: 'a.invalid/');
        final last = monitor.probeNow();
        await manager.updateServer(id, url: 'https://a.invalid/api/v1/');
        expect(calls, hasLength(3));
        expect(await login, isFalse);
        calls[0].complete(true);
        calls[1].complete(false);
        await container.pump();
        expect(
          container.read(connectionStatusProvider),
          ConnectionStatus.reconnecting,
        );
        expect(monitor.probeNow(), same(last));
        calls[2].complete(true);
        expect(await last, isTrue);
      },
    );

    test('startup timeout of a shared request discards late success', () async {
      final normal = monitor.probeNow();
      expect(
        await monitor.probeStartupFast(
          timeout: const Duration(milliseconds: 20),
        ),
        isFalse,
      );
      expect(await normal, isFalse);
      final forced = monitor.probeNow(force: true);
      calls.first.complete(true);
      await container.pump();
      expect(
        container.read(connectionStatusProvider),
        ConnectionStatus.offline,
      );
      expect(monitor.probeNow(), same(forced));
      calls.last.complete(true);
      expect(await forced, isTrue);
    });
  });

  test(
    'server form checks normalized API readiness without following redirects',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final origin = 'http://127.0.0.1:${server.port}/';
      var code = 200;
      var html = false;
      final paths = <String>[];
      server.listen((request) {
        paths.add(request.uri.path);
        expect(request.headers.value(HttpHeaders.authorizationHeader), isNull);
        final fallback = request.uri.path == '/health';
        final response = request.response;
        response.statusCode = fallback ? 200 : code;
        if (code == 302) {
          response.headers.set(HttpHeaders.locationHeader, '/health');
        }
        response.headers.contentType = html
            ? ContentType.html
            : ContentType.json;
        response.write(
          html
              ? '<html>Sign in</html>'
              : fallback
              ? '{"status":"ok"}'
              : '{"ok":true}',
        );
        unawaited(response.close());
      });
      for (final (status, page, ok) in [
        (503, false, false),
        (302, false, false),
        (200, true, false),
        (200, false, true),
        (404, false, true),
      ]) {
        code = status;
        html = page;
        paths.clear();
        expect((await ServerManagerNotifier.checkConnection(origin)).$1, ok);
        expect(paths, ['/api/v1/health/ping', if (status == 404) '/health']);
      }
    },
  );
}
