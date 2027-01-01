import 'dart:ui' show ViewFocusDirection, ViewFocusEvent, ViewFocusState;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/widgets/auto_dismiss_scaffold_messenger.dart';
import 'package:teploservice_flutter/widgets/operator_shortcuts.dart';
import 'package:teploservice_flutter/widgets/session_focus_scope.dart';

void main() {
  for (final direction in [
    ViewFocusDirection.forward,
    ViewFocusDirection.backward,
  ]) {
    testWidgets(
      'Смена сессии с открытым вводом и возвратом фокуса $direction',
      (t) async {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
        final oldKey = GlobalKey<NavigatorState>();
        final loginKey = GlobalKey<NavigatorState>();
        Widget app(bool signedIn) => MaterialApp(
          navigatorKey: signedIn ? oldKey : loginKey,
          builder: (_, child) {
            final content = signedIn
                ? OperatorShortcuts(openPalette: () {}, child: child!)
                : child!;
            return AutoDismissScaffoldMessenger(
              session: signedIn ? 1 : null,
              child: SessionFocusScope(child: content),
            );
          },
          home: Scaffold(
            body: signedIn
                ? const Text('Карта')
                : const Column(
                    children: [
                      TextField(key: Key('login')),
                      TextField(key: Key('password')),
                    ],
                  ),
          ),
        );

        await t.pumpWidget(app(true));
        showDialog<void>(
          context: t.element(find.text('Карта')),
          builder: (_) => const AlertDialog(content: TextField()),
        );
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField), 'Учебный дом');
        await t.pump();

        // В Web удаление активного поля может вернуть фокус в FlutterView
        // прямо во время dispose старого маршрута.
        var cleared = 0;
        final keyboard = TestTextInput(
          onCleared: () {
            cleared++;
            t.platformDispatcher.onViewFocusChange!.call(
              ViewFocusEvent(
                viewId: t.view.viewId,
                state: ViewFocusState.focused,
                direction: direction,
              ),
            );
          },
        );
        keyboard.register();
        try {
          await t.pumpWidget(app(false));
          await t.pumpAndSettle();
        } finally {
          t.testTextInput.register();
        }
        expect(cleared, greaterThan(0));
        expect(t.takeException(), isNull);
        expect(oldKey.currentState, isNull);
        expect(find.text('Учебный дом', skipOffstage: false), findsNothing);
        final login = find.byKey(const Key('login'));
        await t.enterText(login, 'operator');
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
        expect(
          t
              .widget<EditableText>(find.byType(EditableText).last)
              .focusNode
              .hasFocus,
          isTrue,
        );
      },
    );
  }
}
