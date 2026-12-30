import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/screens/add_server_screen.dart';

void main() {
  testWidgets('editing A → B → A discards a late green check in the form', (
    tester,
  ) async {
    final early = Completer<(bool, String)>();
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AddServerScreen(
            checkConnection: (url) async {
              expect(url, 'a.invalid');
              if (++attempts == 1) return early.future;
              return (false, 'Нет ответа нового сервера');
            },
          ),
        ),
      ),
    );
    final field = find.byType(TextField).last;
    Future<void> enter(String value) async {
      await tester.enterText(field, value);
      await tester.pump();
    }

    Future<void> verify() async {
      final button = find.text('Проверить соединение');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
    }

    await enter('a.invalid');
    await verify();
    await enter('b.invalid');
    await enter('a.invalid');
    await verify();
    early.complete((true, 'Старый успех'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Старый успех'), findsNothing);
    expect(find.text('Нет ответа нового сервера'), findsOneWidget);
  });
}
