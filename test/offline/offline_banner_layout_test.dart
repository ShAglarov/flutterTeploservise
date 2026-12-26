import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/widgets/offline_guard.dart';

void main() {
  testWidgets('Индикатор сети не перекрывает заголовок и сохраняет черновик',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final offline = ValueNotifier(false);
    addTearDown(offline.dispose);
    await tester.pumpWidget(
      ValueListenableBuilder<bool>(
        valueListenable: offline,
        builder: (_, value, _) => ProviderScope(
          overrides: [isOfflineProvider.overrideWithValue(value)],
          child: MaterialApp(
            home: OfflineGuard(
              child: Scaffold(
                appBar: AppBar(title: const Text('Журнал действий')),
                body: const TextField(),
              ),
            ),
          ),
        ),
      ),
    );
    final field = find.byType(TextField);
    final original = tester.element(field);
    await tester.enterText(field, 'Черновик');
    offline.value = true;
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    final banner = find.byKey(const ValueKey('offline_guard_banner'));
    expect(tester.getBottomLeft(banner).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('Журнал действий')).dy));
    expect(tester.element(field), same(original));
    offline.value = false;
    await tester.pumpAndSettle();
    expect(banner, findsNothing);
    expect(tester.element(field), same(original));
    expect(find.text('Черновик'), findsOneWidget);
  });
}
