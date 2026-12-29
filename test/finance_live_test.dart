import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_live.dart';

class _Polls {
  final calls = <(String?, int)>[];
  final events = <String>[];
  final pending = <Completer<dynamic>>[];

  late final live = FinanceLive(
    fetch: (since, wait) {
      calls.add((since, wait));
      final response = Completer<dynamic>();
      pending.add(response);
      return response.future;
    },
    onChanged: () => events.add('changed'),
    onConnection: (online) => events.add(online ? 'online' : 'offline'),
    onDenied: () => events.add('denied'),
  );

  void answer(String revision, {bool changed = false}) {
    pending.removeAt(0).complete({'revision': revision, 'changed': changed});
  }

  void error(int status, {String? after}) {
    final request = RequestOptions(path: '/finance/changes');
    pending
        .removeAt(0)
        .completeError(
          DioException(
            requestOptions: request,
            response: Response<void>(
              requestOptions: request,
              statusCode: status,
              headers: Headers.fromMap({
                if (after != null) 'retry-after': [after],
              }),
            ),
          ),
        );
  }
}

void main() {
  testWidgets(
    'One cursor per session, no overlapping waits or immediate loop',
    (tester) async {
      final p = _Polls();
      p.live
        ..start()
        ..start();
      await tester.pump(const Duration(seconds: 40));
      expect(p.calls, [(null, 0)]);
      p.answer('first');
      await tester.pump();
      expect(p.events, ['online']);
      await tester.pump(const Duration(milliseconds: 300));
      expect(p.calls, hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      expect(p.calls.last, ('first', 20));
      p.answer('opaque+/=', changed: true);
      await tester.pump();
      expect(p.events, ['online', 'changed']);
      await tester.pump(const Duration(seconds: 1));
      expect(p.calls.last, ('opaque+/=', 20));
      p.answer('opaque+/=');
      await tester.pump();
      expect(p.events, ['online', 'changed']);
      p.live.close();
      await tester.pump(const Duration(minutes: 1));
      expect(p.calls, hasLength(3));
    },
  );

  testWidgets(
    'Offline startup and reconnection reload even an unchanged revision',
    (tester) async {
      final p = _Polls();
      p.live
        ..setOffline(true)
        ..start()
        ..setOffline(true);
      await tester.pump(const Duration(minutes: 1));
      expect(p.calls, isEmpty);
      p.live.setOffline(false);
      expect(p.calls.single, (null, 0));
      p.answer('cached');
      await tester.pump();
      expect(p.events, ['offline', 'online', 'changed']);
      p.live
        ..setOffline(true)
        ..setOffline(false)
        ..setOffline(false);
      expect(p.calls.last, ('cached', 0));
      p.answer('cached');
      await tester.pump();
      expect(p.events, [
        'offline',
        'online',
        'changed',
        'offline',
        'online',
        'changed',
      ]);
      p.live.close();
    },
  );

  testWidgets('Old replies after loss of network do not move the cursor', (
    tester,
  ) async {
    final p = _Polls();
    p.live.start();
    p.answer('A');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    p.live
      ..setOffline(true)
      ..setOffline(false);
    expect(p.calls, hasLength(2));
    p.answer('obsolete', changed: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(p.events, ['online', 'offline']);
    expect(p.calls.last, ('A', 0));
    p.answer('B', changed: true);
    await tester.pump();
    expect(p.events, ['online', 'offline', 'online', 'changed']);
    p.live.close();
  });

  testWidgets(
    'Background suppresses calls and stale errors, resume catches up once',
    (tester) async {
      final lifecycle = tester.binding.handleAppLifecycleStateChanged;
      final p = _Polls();
      p.live.start();
      p.answer('v1');
      await tester.pump();
      lifecycle(AppLifecycleState.inactive);
      await tester.pump(const Duration(seconds: 1));
      expect(p.calls.last, ('v1', 20));
      lifecycle(AppLifecycleState.hidden);
      lifecycle(AppLifecycleState.paused);
      p.error(403);
      await tester.pump();
      await tester.pump(const Duration(minutes: 5));
      expect(p.calls, hasLength(2));
      expect(p.events, ['online']);
      lifecycle(AppLifecycleState.hidden);
      lifecycle(AppLifecycleState.inactive);
      lifecycle(AppLifecycleState.resumed);
      expect(p.calls.last, ('v1', 0));
      p.answer('v1');
      await tester.pump();
      expect(p.events, ['online', 'changed']);
      p.live.close();
      lifecycle(AppLifecycleState.paused);
      lifecycle(AppLifecycleState.resumed);
      expect(p.calls, hasLength(3));
    },
  );

  testWidgets('Backoff survives malformed replies and respects Retry-After', (
    tester,
  ) async {
    final p = _Polls();
    p.live.start();
    p.pending.removeAt(0).complete({'revision': '', 'changed': 'false'});
    await tester.pump();
    expect(p.events, ['offline']);
    await tester.pump(const Duration(milliseconds: 900));
    expect(p.calls, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    p.error(503);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1800));
    expect(p.calls, hasLength(2));
    await tester.pump(const Duration(seconds: 2));
    p.error(429, after: '25');
    await tester.pump();
    await tester.pump(const Duration(seconds: 24));
    expect(p.calls, hasLength(3));
    await tester.pump(const Duration(seconds: 4));
    expect(p.calls, hasLength(4));
    p.answer('v1');
    await tester.pump();
    expect(p.events, ['offline', 'online', 'changed']);
    p.live.close();
  });

  testWidgets(
    'Pre-upgrade server does not cause a retry storm or revoke access',
    (tester) async {
      final p = _Polls();
      p.live.start();
      p.error(404);
      await tester.pump();
      await tester.pump(const Duration(seconds: 59));
      expect(p.calls, hasLength(1));
      expect(p.events, ['online']);
      await tester.pump(const Duration(seconds: 17));
      expect(p.calls, hasLength(2));
      p.answer('new-server');
      await tester.pump();
      expect(p.events, ['online', 'changed']);
      p.live.close();
    },
  );

  testWidgets(
    'A legacy server stays online and reloads once per reconnection',
    (tester) async {
      final p = _Polls();
      p.live.start();
      p.answer('initial');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      p.error(404);
      await tester.pump();
      expect(p.events, ['online']);
      p.live
        ..setOffline(true)
        ..setOffline(false);
      expect(p.calls.last, (null, 0));
      p.error(404);
      await tester.pump();
      expect(p.events, ['online', 'offline', 'online', 'changed']);
      await tester.pump(const Duration(seconds: 76));
      p.error(404);
      await tester.pump();
      expect(p.events, ['online', 'offline', 'online', 'changed']);
      p.live.close();
    },
  );

  for (final code in [401, 403]) {
    testWidgets('Access denied ($code) permanently ends this session', (
      tester,
    ) async {
      final p = _Polls();
      p.live.start();
      p.error(code);
      await tester.pump();
      p.live
        ..setOffline(true)
        ..setOffline(false)
        ..start();
      await tester.pump(const Duration(minutes: 10));
      expect(p.events, ['denied']);
      expect(p.calls, hasLength(1));
      p.live.close();
    });
  }

  testWidgets('Closing a session ignores its late success and denial', (
    tester,
  ) async {
    for (final denial in [true, false]) {
      final p = _Polls();
      p.live
        ..start()
        ..close()
        ..close();
      if (denial) {
        p.error(403);
      } else {
        p.answer('late', changed: true);
      }
      await tester.pump();
      await tester.pump(const Duration(minutes: 2));
      expect(p.events, isEmpty);
      expect(p.calls, hasLength(1));
    }
  });
}
