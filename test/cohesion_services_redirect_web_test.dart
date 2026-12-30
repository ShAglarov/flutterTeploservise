@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/pulse_http_web.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:web/web.dart' as web;

void main() {
  test(
    'browser probe uses anonymous Fetch and keeps legacy JSON fallback',
    () async {
      final original = globalContext['fetch'];
      addTearDown(() => globalContext['fetch'] = original);
      final requests = <web.Request>[];
      Future<web.Response> respond(String url, web.RequestInit options) async {
        final request = web.Request(url.toJS, options);
        requests.add(request);
        final legacy = url.endsWith('/health');
        final headers = web.Headers()..set('content-type', 'application/json');
        return web.Response(
          (legacy ? '{"status":"ok"}' : '{}').toJS,
          web.ResponseInit(status: legacy ? 200 : 404, headers: headers),
        );
      }

      globalContext['fetch'] =
          ((String url, web.RequestInit options) => respond(
            url,
            options,
          ).toJS).toJS;
      expect(await probeVpnServer('https://probe.invalid/api/v1'), isTrue);
      expect(requests.map((r) => Uri.parse(r.url).path), [
        '/api/v1/health/ping',
        '/health',
      ]);
      for (final request in requests) {
        expect(request.redirect, 'error');
        expect(request.credentials, 'omit');
        expect(request.headers.get('authorization'), isNull);
      }
    },
  );

  // With the loopback fixture running, /redirect/... and /post answer with
  // 302 and 307 to /target. /hits returns the target's request count.
  const port = int.fromEnvironment('PULSE_REDIRECT_TEST_PORT');
  if (port > 0) {
    test('Chrome never reaches a redirected GET or POST destination', () async {
      const host = 'http://127.0.0.1:$port';
      expect(
        (await ServerManagerNotifier.checkConnection('$host/direct')).$1,
        isTrue,
      );
      expect(
        (await ServerManagerNotifier.checkConnection('$host/redirect')).$1,
        isFalse,
      );
      final client = createPulseDio(
        BaseOptions(baseUrl: host, followRedirects: false),
      );
      addTearDown(client.close);
      await expectLater(
        client.post('/post', data: {'sample': true}),
        throwsA(isA<DioException>()),
      );
      expect((await client.get('/hits')).data, {'hits': 0});
    });
  }
}
