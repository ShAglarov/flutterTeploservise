import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/whatsapp_draft_editor.dart';
import 'package:teploservice_flutter/services/whatsapp_drafts.dart';

class _Drafts extends Fake implements WhatsappDrafts {}

void main() {
  for (final (width, height, keyboard, scale) in [
    (320.0, 568.0, 285.0, 1.4),
    (568.0, 320.0, 160.0, 1.0),
    (320.0, 568.0, 0.0, 2.0),
  ]) {
    testWidgets(
      'Черновик при $width × $height, клавиатуре $keyboard и масштабе $scale',
      (tester) async {
        final owner = _Drafts();
        final size = Size(width, height);
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              whatsappDraftsProvider.overrideWithValue(owner),
              isOfflineProvider.overrideWith((_) => false),
            ],
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  size: size,
                  viewInsets: EdgeInsets.only(bottom: keyboard),
                  textScaler: TextScaler.linear(scale),
                ),
                child: child!,
              ),
              home: WhatsappDraftEditor(
                owner: owner,
                initial: const (title: 'Проверка', message: 'Замена котла'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final action in ['text', 'review', 'save', 'delete']) {
          final field = find.byKey(Key('wa_draft_$action'));
          await tester.ensureVisible(field);
          await tester.pumpAndSettle();
          expect(field.hitTestable(), findsOneWidget, reason: action);
        }
        await tester.tap(find.byKey(const Key('wa_draft_delete')));
        await tester.pumpAndSettle();
        expect(find.text('Удалить черновик?'), findsOneWidget);
        final cancel = find.descendant(
          of: find.byType(Dialog).last,
          matching: find.text('Отмена'),
        );
        await tester.ensureVisible(cancel);
        await tester.pumpAndSettle();
        await tester.tap(cancel);
        await tester.pumpAndSettle();
        expect(find.text('Удалить черновик?'), findsNothing);
        expect(find.text('Замена котла'), findsOneWidget);
      },
    );
  }
  testWidgets('Появление клавиатуры не прерывает ввод в черновике', (
    tester,
  ) async {
    final owner = _Drafts();
    tester.view.physicalSize = const Size(680, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          whatsappDraftsProvider.overrideWithValue(owner),
          isOfflineProvider.overrideWith((_) => false),
        ],
        child: MaterialApp(
          home: WhatsappDraftEditor(
            owner: owner,
            initial: const (title: 'Тема', message: 'Текст'),
          ),
        ),
      ),
    );
    final message = find.byKey(const Key('wa_draft_text'));
    await tester.enterText(message, 'Меняем текст');
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    final editor = tester.widget<EditableText>(
      find.descendant(of: message, matching: find.byType(EditableText)),
    );
    expect(editor.focusNode.hasFocus, isTrue);
    expect(editor.controller.text, 'Меняем текст');
    await tester.testTextInput.receiveAction(TextInputAction.newline);
    await tester.pumpAndSettle();
  });
}
