import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';

void main() {
  late HttpServer server;
  late String origin;
  late String api;
  late List<HttpRequest> requests;
  late void Function(HttpRequest request) respond;

  void reply(HttpRequest request, int status, String body) {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(body);
    unawaited(request.response.close());
  }

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    origin = 'http://127.0.0.1:${server.port}';
    api = '$origin/api/v1';
    requests = [];
    respond = (request) => reply(request, 200, '{"ok":true}');
    server.listen((request) {
      requests.add(request);
      respond(request);
    });
  });

  tearDown(() => server.close(force: true));

  test('selected server, no credentials and a fresh socket per check', () async {
    expect(await probeVpnServer('$api/'), isTrue);
    expect(await probeVpnServer(api), isTrue);
    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(request.method, 'GET');
      expect(request.uri.path, '/api/v1/health/ping');
      expect(request.headers.value('authorization'), isNull);
      expect(request.headers.value('cookie'), isNull);
    }
    expect(requests.map((r) => r.connectionInfo?.remotePort).toSet(), hasLength(2));
  });

  test('404 alone enables the legacy health endpoint on the same host', () async {
    respond = (request) {
      if (request.uri.path == '/health') {
        reply(request, 200, '{"status":"ok"}');
      } else {
        reply(request, 404, '{}');
      }
    };
    expect(await probeVpnServer(api), isTrue);
    expect(requests.map((r) => r.uri.path), ['/api/v1/health/ping', '/health']);
    respond = (request) => reply(request, 503, '{"ok":true}');
    expect(await probeVpnServer(api), isFalse);
    expect(requests, hasLength(3));
  });

  test('rejects sign-in HTML and false health responses', () async {
    respond = (request) {
      request.response
        ..headers.contentType = ContentType.html
        ..write('<html>Wi-Fi</html>');
      unawaited(request.response.close());
    };
    expect(await probeVpnServer(api), isFalse);
    respond = (request) => reply(request, 200, '{"ok":false}');
    expect(await probeVpnServer(api), isFalse);
    respond = (request) => reply(request, 200, '{"ok":"true"}');
    expect(await probeVpnServer(api), isFalse);
  });

  test('does not follow a redirect to another server', () async {
    final other = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => other.close(force: true));
    var otherHits = 0;
    other.listen((request) {
      otherHits++;
      reply(request, 200, '{"ok":true}');
    });
    respond = (request) {
      request.response.headers.set(
        HttpHeaders.locationHeader,
        'http://127.0.0.1:${other.port}/health',
      );
      reply(request, 302, '{}');
    };
    expect(await probeVpnServer(api), isFalse);
    expect(otherHits, 0);
  });

  test('rejects credentials, query, fragments and unsupported URLs locally', () async {
    for (final url in [
      '$api?key=private',
      '$api#fragment',
      api.replaceFirst('://', '://user:pass@'),
      api.replaceFirst('http:', 'file:'),
      '/api/v1',
      '',
    ]) {
      expect(await probeVpnServer(url), isFalse);
    }
    expect(requests, isEmpty);
  });

  test('a stalled server times out and a new check can recover', () async {
    respond = (request) {};
    expect(
      await probeVpnServer(api, timeout: const Duration(milliseconds: 200)),
      isFalse,
    );
    respond = (request) => reply(request, 200, '{"ok":true}');
    expect(await probeVpnServer(api), isTrue);
  });
}
