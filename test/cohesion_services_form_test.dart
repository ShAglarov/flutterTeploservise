import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/screens/add_server_screen.dart';
import 'package:teploservice_flutter/services/server_manager.dart';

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

  testWidgets(
    'rename and probe keep the original http scheme and active session',
    (tester) async {
      var switches = 0;
      final manager = ServerManagerNotifier(
        read: (_) async => null,
        write: (_, _) async {},
        onServerSwitch: () async {
          switches++;
        },
      );
      addTearDown(manager.dispose);
      final entry = await manager.addServer(
        'A',
        'http://a.invalid:8080/nested',
      );
      final before = switches;
      String? checked;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [serverManagerProvider.overrideWithValue(manager)],
          child: MaterialApp(
            home: AddServerScreen(
              editingServer: entry,
              checkConnection: (url) async {
                checked = url;
                return (true, 'OK');
              },
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField).first, 'Новое имя');
      await tester.pump();
      for (final text in ['Проверить соединение', 'Сохранить изменения']) {
        final button = find.text(text);
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }
      expect(checked, entry.url);
      expect(manager.state.activeServer?.name, 'Новое имя');
      expect(manager.state.currentBaseUrl, entry.url);
      expect(switches, before);
    },
  );
}
