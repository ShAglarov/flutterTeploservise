import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/utils/offline_write.dart';
import 'package:teploservice_flutter/widgets/auto_dismiss_scaffold_messenger.dart';

Future<ScaffoldMessengerState> _start(
  WidgetTester t, {
  bool accessible = true,
}) async {
  t.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(accessibleNavigation: accessible);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final key = GlobalKey<ScaffoldMessengerState>();
  await t.pumpWidget(
    MaterialApp(
      builder: (_, child) =>
          AutoDismissScaffoldMessenger(key: key, child: child!),
      home: const Scaffold(body: Text('Карта')),
    ),
  );
  return key.currentState!;
}

void main() {
  testWidgets(
    'AX: статус локальной записи исчезает при переходах между экранами',
    (t) async {
      final messenger = await _start(t);
      final navigator = t.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Создать счёт')),
        ),
      );
      await t.pumpAndSettle();
      final form = t.element(find.text('Создать счёт'));
      Navigator.pop(form);
      final notice = ScaffoldMessenger.of(form).showSnackBar(
        const SnackBar(
          content: Text(offlineSavedMessage),
          backgroundColor: Colors.orange,
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Карта'), findsOneWidget);
      expect(find.textContaining('«Синхронизация и сеть»'), findsOneWidget);
      expect(
        find.textContaining('Ожидает подтверждения сервера'),
        findsNothing,
      );
      expect(
        find.byTooltip('Закрыть уведомление').hitTestable(),
        findsOneWidget,
      );
      final node = find.semantics
          .byLabel(offlineSavedMessage)
          .evaluate()
          .single;
      expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
      await t.pump(const Duration(seconds: 5));
      expect(find.text(offlineSavedMessage), findsOneWidget);
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Синхронизация и сеть')),
        ),
      );
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 7));
      await t.pumpAndSettle();
      expect(find.text(offlineSavedMessage), findsNothing);
      expect(await notice.closed, SnackBarClosedReason.timeout);
      navigator.pop();
      await t.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      final success = messenger.showSnackBar(
        const SnackBar(content: Text('Котельная успешно обновлена')),
      );
      await t.pumpAndSettle();
      expect(find.text('Котельная успешно обновлена'), findsOneWidget);
      await t.pump(const Duration(seconds: 12));
      await t.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(await success.closed, SnackBarClosedReason.timeout);
    },
  );

  testWidgets(
    'AX: включение во время показа даёт дочитать статус без зависания',
    (t) async {
      final messenger = await _start(t, accessible: false);
      final status = messenger.showSnackBar(
        const SnackBar(content: Text('Лицевой счёт создан')),
      );
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 2));
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 3));
      expect(find.text('Лицевой счёт создан'), findsOneWidget);
      expect(find.byTooltip('Закрыть уведомление'), findsOneWidget);
      await t.pump(const Duration(seconds: 7));
      await t.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(await status.closed, SnackBarClosedReason.timeout);
    },
  );

  testWidgets('AX: закреплённое сообщение остаётся до явного закрытия', (
    t,
  ) async {
    final messenger = await _start(t);
    final pinned = messenger.showSnackBar(
      const SnackBar(content: Text('Проверьте конфликт'), persist: true),
    );
    await t.pumpAndSettle();
    messenger.showSnackBar(const SnackBar(content: Text('Данные обновлены')));
    await t.pump(const Duration(seconds: 75));
    await t.pumpAndSettle();
    expect(find.text('Проверьте конфликт'), findsOneWidget);
    expect(find.text('Данные обновлены'), findsNothing);
    t.semantics.tap(find.semantics.byLabel('Закрыть уведомление'));
    await t.pumpAndSettle();
    expect(await pinned.closed, SnackBarClosedReason.dismiss);
    expect(find.text('Данные обновлены'), findsOneWidget);
    await t.pump(const Duration(seconds: 12));
    await t.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('AX: таймер заменённого статуса не скрывает ошибку с действием', (
    t,
  ) async {
    final messenger = await _start(t);
    final old = messenger.showSnackBar(
      const SnackBar(content: Text(offlineSavedMessage)),
    );
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 2));
    var retries = 0;
    final error = messenger.showSnackBar(
      SnackBar(
        content: const Text('Изменения не отправлены'),
        action: SnackBarAction(label: 'Повторить', onPressed: () => retries++),
      ),
    );
    await t.pumpAndSettle();
    expect(await old.closed, SnackBarClosedReason.remove);
    await t.pump(const Duration(seconds: 75));
    await t.pumpAndSettle();
    expect(find.text('Изменения не отправлены'), findsOneWidget);
    expect(find.semantics.byLabel('Закрыть уведомление'), findsOne);
    expect(retries, 0);
    t.semantics.tap(find.semantics.byLabel('Повторить'));
    await t.pumpAndSettle();
    expect(retries, 1);
    expect(await error.closed, SnackBarClosedReason.action);
    expect(find.byType(SnackBar), findsNothing);
  });
}
