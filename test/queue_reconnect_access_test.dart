import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';

void main() {
  testWidgets('Потеря сети освобождает обе очереди от незавершённой проверки', (
    tester,
  ) async {
    final gate = BackgroundProcessGate(
      initialMode: BackgroundProcessMode.active,
    );
    addTearDown(gate.dispose);
    final first = Completer<bool>();
    final second = Completer<bool>();
    var calls = 0;
    final access = QueueAuthorization(
      gate: gate,
      isCurrent: () => true,
      verified: () => true,
      refresh: () => (++calls == 1 ? first : second).future,
    );
    bool? sent, other;
    access.authorize().then((value) => sent = value);
    access.authorize().then((value) => other = value);
    gate.transitionTo(BackgroundProcessMode.offline);
    gate.transitionTo(BackgroundProcessMode.active);
    final newCheck = access.authorize();
    await tester.pump();
    expect(sent, isFalse);
    expect(other, isFalse);
    expect(calls, 2);
    expect(access.authorize(), same(newCheck));
    second.complete(true);
    await tester.pump();
    expect(await newCheck, isTrue);
    first.complete(false);
    await tester.pump();
    expect(access.canSend, isTrue);
  });

  testWidgets(
    'Зависшая проверка не даёт разрешения, новый запрос не ждёт старый',
    (tester) async {
      final gate = BackgroundProcessGate(
        initialMode: BackgroundProcessMode.active,
      );
      addTearDown(gate.dispose);
      var calls = 0;
      final old = Completer<bool>();
      final access = QueueAuthorization(
        gate: gate,
        isCurrent: () => true,
        verified: () => true,
        refresh: () async {
          calls++;
          if (calls == 1) return old.future;
          return calls >= 3;
        },
      );
      bool? done;
      access.authorize().then((value) => done = value);
      await tester.pump(const Duration(seconds: 46));
      expect(done, isFalse);
      expect(access.canSend, isFalse);
      expect(await access.authorize(force: true), isFalse);
      old.complete(true);
      await tester.pump();
      expect(access.canSend, isFalse);
      expect(await access.authorize(), isTrue);
      expect(calls, 3);
    },
  );
}
