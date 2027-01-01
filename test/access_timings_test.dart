import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/services/access_timings.dart';
import 'package:teploservice_flutter/widgets/access_timing_tile.dart';

class _Delayed extends AccessTimings {
  @override
  bool get hadDelay => true;
}

void main() {
  test('История ограничена и сбрасывается при выходе', () async {
    SharedPreferences.setMockInitialValues({'offline_legacy_server': 'other'});
    final scope = ProviderContainer();
    addTearDown(scope.dispose);
    final owner = scope.read(offlineIdentityProvider.notifier);
    await owner.activate(7);
    expect(scope.read(offlineIdentityProvider).user, 7);
    final first = scope.read(accessTimingsProvider);
    final pending = first.start(AccessStep.access);
    for (var i = 0; i < 21; i++) {
      first.start(AccessStep.profile)
        ..mark(AccessStep.owner)
        ..finish();
    }
    expect(first.snapshot(), hasLength(18));
    expect(first.snapshot().first, startsWith('#22 Профиль'));
    owner.clear();
    expect(scope.read(offlineIdentityProvider).user, isNull);
    final current = scope.read(accessTimingsProvider);
    pending.finish(AccessStep.deferred);
    expect(current.snapshot(), isEmpty);
    current.start(AccessStep.access).finish();
    await owner.activate(8);
    expect(scope.read(accessTimingsProvider).snapshot(), isEmpty);
    owner.clear();
  });

  testWidgets('Проверки на узком экране не начинают сетевые запросы', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final measurements = _Delayed();
    measurements.start(AccessStep.access)
      ..mark(AccessStep.expired)
      ..finish(AccessStep.deferred);
    measurements.start(AccessStep.store)
      ..mark(AccessStep.previous)
      ..mark(AccessStep.vault)
      ..finish();
    final previous = measurements.snapshot();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [accessTimingsProvider.overrideWithValue(measurements)],
        child: MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.7)),
              child: ListView(children: const [AccessTimingTile()]),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Время проверки доступа'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Истекло время'), findsOneWidget);
    expect(find.textContaining('Защищённое хранилище'), findsOneWidget);
    expect(measurements.snapshot(), previous);
    expect(tester.takeException(), isNull);
  });
}
