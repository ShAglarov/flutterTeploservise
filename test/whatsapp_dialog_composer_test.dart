import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/models/whatsapp_broadcast_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/whatsapp_dialog_chat_sheet.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/whatsapp_broadcast_service.dart';
import 'package:teploservice_flutter/services/whatsapp_drafts.dart';
import 'package:teploservice_flutter/widgets/whatsapp_groups_widgets.dart';

final _platforms = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.android,
  TargetPlatform.macOS,
  TargetPlatform.windows,
});

bool get _desktop =>
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.windows;

const _group = WhatsappGroupChatItem(
  id: 1,
  groupJid: '1@g.us',
  subject: 'Группа',
);
final _input = find.byKey(const Key('wa_dialog_reply_input'));
final _send = find.byKey(const Key('wa_dialog_reply_send_btn'));

WhatsappDialogItem _dialog([int count = 1]) => WhatsappDialogItem(
  id: 17,
  phone: '',
  canonicalPhone: '',
  state: 'bot_active',
  messages: List.generate(
    count,
    (i) => WhatsappDialogMessage(
      id: i + 1,
      text: 'Текст $i',
      direction: 'in',
      senderType: 'resident',
      deliveryStatus: 'received',
    ),
  ),
);

class _Api implements WhatsappBroadcastService {
  WhatsappDialogItem dialog = _dialog();
  Completer<WhatsappDialogItem>? initial;
  int groupSize = 0;
  bool failGroupRefresh = false;
  final sent = <String>[];
  final sending = Completer<void>();

  @override
  Future<WhatsappDialogItem> getDialogDetail(
    int conversationId, {
    WhatsappDialogItem? previousDialog,
  }) async {
    final request = initial;
    initial = null;
    return request == null ? dialog : await request.future;
  }

  @override
  Future<WhatsappDialogItem> replyDialog(
    int conversationId,
    String text,
  ) async {
    sent.add(text);
    await sending.future;
    return dialog = _dialog(2);
  }

  @override
  Future<WhatsappGroupActivity> getGroupActivity(
    int groupId, {
    int limit = 100,
  }) async {
    if (failGroupRefresh && sent.isNotEmpty) {
      throw TimeoutException('Нет связи');
    }
    return WhatsappGroupActivity(
      group: _group,
      messages: List.generate(
        groupSize,
        (i) => WhatsappGroupMessageItem(
          id: i + 1,
          groupChatId: groupId,
          direction: 'in',
          senderType: 'resident',
          text: 'Текст $i',
        ),
      ),
    );
  }

  @override
  Future<WhatsappGroupMessageItem> sendGroupMessage(
    int groupId,
    String text,
  ) async {
    sent.add(text);
    await sending.future;
    return WhatsappGroupMessageItem(
      id: groupSize + 1,
      deliveryStatus: 'sent',
      groupChatId: groupId,
      direction: 'out',
      senderType: 'operator',
      text: text,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _open(WidgetTester tester, _Api api, {bool group = false}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = _desktop
      ? const Size(1280, 780)
      : const Size(375, 812);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
  final waitingForHistory = api.initial != null;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        whatsappBroadcastServiceProvider.overrideWithValue(api),
        isOfflineProvider.overrideWithValue(false),
        currentOrganizationProvider.overrideWithBuild((_, _) => 7),
        whatsappDraftsProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        theme: ThemeData(platform: defaultTargetPlatform),
        home: Scaffold(
          resizeToAvoidBottomInset: false,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Consumer(
              builder: (_, ref, _) => group
                  ? const WhatsappGroupActivitySheet(
                      group: _group,
                      canSend: true,
                    )
                  : WhatsappDialogChatSheet(
                      ref: ref,
                      conversationId: 17,
                      canCreate: true,
                    ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  if (!waitingForHistory) {
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'Клавиша отправки удерживает фокус, блокирует дубли и смену состояния',
    (tester) async {
      final api = _Api();
      await _open(tester, api);
      await tester.enterText(_input, 'Аууу');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      expect(
        tester
            .widget<ActionChip>(find.widgetWithText(ActionChip, 'Пауза бота'))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.refresh_rounded),
            )
            .onPressed,
        isNull,
      );
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.enterText(_input, 'Продолжение');
      api.sending.complete();
      await tester.pumpAndSettle();
      expect(api.sent, ['Аууу']);
      expect(find.text('Продолжение'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
    },
    variant: _platforms,
  );

  testWidgets(
    'Запоздалая ошибка первичной загрузки не скрывает успешный ответ',
    (tester) async {
      final initial = Completer<WhatsappDialogItem>();
      final api = _Api()..initial = initial;
      await _open(tester, api);
      await tester.enterText(_input, 'Сообщение');
      await tester.tap(
        _send,
        kind: _desktop ? PointerDeviceKind.mouse : PointerDeviceKind.touch,
      );
      api.sending.complete();
      await tester.pump();
      await tester.pump();
      expect(tester.widget<TextField>(_input).controller!.text, isEmpty);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.text('Текст 1'), findsOneWidget);
      initial.completeError(Exception('Потеряно соединение'));
      await tester.pumpAndSettle();
      expect(find.text('Текст 1'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
    variant: _platforms,
  );

  testWidgets(
    'При открытии клавиатуры виден конец переписки, обновление сохраняет позицию чтения',
    (tester) async {
      final api = _Api()..dialog = _dialog(50);
      await _open(tester, api);
      final scroll = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      expect(scroll.position.extentAfter, lessThan(1));
      await tester.enterText(_input, 'Черновик');
      if (_desktop) {
        tester.view.physicalSize = const Size(960, 520);
      } else {
        tester.view.viewInsets = const FakeViewPadding(bottom: 330);
      }
      await tester.pumpAndSettle();
      expect(scroll.position.extentAfter, lessThan(1));
      expect(
        tester.getBottomLeft(_input).dy,
        lessThan(_desktop ? 520 : 812 - 330),
      );
      scroll.jumpTo(120);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Обновить'));
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(120, 1));
    },
    variant: _platforms,
  );

  testWidgets(
    'Подтверждение отправки в группу сохраняет следующий ответ даже с тем же текстом',
    (tester) async {
      final api = _Api();
      await _open(tester, api, group: true);
      final field = find.byType(TextField);
      await tester.enterText(field, 'Аууу');
      await tester.tap(
        find.byTooltip('Отправить в группу'),
        kind: _desktop ? PointerDeviceKind.mouse : PointerDeviceKind.touch,
      );
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(field, '');
      await tester.enterText(field, 'Аууу');
      api.sending.complete();
      await tester.pumpAndSettle();
      expect(api.sent, ['Аууу']);
      expect(tester.widget<TextField>(field).controller!.text, 'Аууу');
      expect(find.text('Отправлено в группу'), findsOneWidget);
    },
    variant: _platforms,
  );

  for (final group in [false, true]) {
    testWidgets(
      'Ошибка отправки ${group ? 'в группу' : 'в диалог'} видна над вводом, текст и фокус сохранены',
      (tester) async {
        final api = _Api();
        await _open(tester, api, group: group);
        final field = find.byType(TextField);
        await tester.enterText(field, 'Первая строка\nВторая строка');
        if (!_desktop) {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        }
        await tester.pumpAndSettle();
        await tester.tap(
          group ? find.byTooltip('Отправить в группу') : _send,
          kind: _desktop ? PointerDeviceKind.mouse : PointerDeviceKind.touch,
        );
        await tester.pump();
        api.sending.completeError(Exception('Нет связи'));
        await tester.pumpAndSettle();
        final error = find.textContaining(
          group ? 'Ошибка отправки в группу' : 'Не удалось отправить ответ',
        );
        expect(
          tester.getBottomLeft(error).dy,
          lessThanOrEqualTo(tester.getTopLeft(field).dy),
        );
        expect(
          tester.getBottomLeft(field).dy,
          lessThan(_desktop ? 780 : 568 - 280),
        );
        expect(
          tester.widget<TextField>(field).controller!.text,
          'Первая строка\nВторая строка',
        );
        expect(tester.testTextInput.isVisible, isTrue);
        expect(find.byType(SnackBar), findsNothing);
      },
      variant: _platforms,
    );
  }

  testWidgets(
    'В длинной истории группы видно подтверждение отправки даже после обрыва связи',
    (tester) async {
      final api = _Api()
        ..groupSize = 45
        ..failGroupRefresh = true;
      await _open(tester, api, group: true);
      final field = find.byType(TextField);
      await tester.enterText(field, 'Отправленный ответ');
      await tester.tap(find.byTooltip('Отправить в группу'));
      api.sending.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      final controller = tester
          .widget<ListView>(find.byType(ListView))
          .controller!;
      expect(controller.position.extentAfter, lessThan(1));
      expect(find.text('Отправлено в группу').hitTestable(), findsOneWidget);
      expect(find.text('Отправленный ответ').hitTestable(), findsOneWidget);
    },
    variant: _platforms,
  );
}
