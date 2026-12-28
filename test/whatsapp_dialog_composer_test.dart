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
    return dialog = _dialog(dialog.messages.length + 1);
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
    final destination = group ? 'группа' : 'личный диалог';
    final send = group ? find.byTooltip('Отправить в группу') : _send;

    ScrollPosition history(WidgetTester tester) => group
        ? tester.widget<ListView>(find.byType(ListView)).controller!.position
        : tester
              .widget<CustomScrollView>(find.byType(CustomScrollView))
              .controller!
              .position;

    Future<_Api> openHistory(WidgetTester tester) async {
      final api = _Api()
        ..dialog = _dialog(50)
        ..groupSize = 50;
      await _open(tester, api, group: group);
      expect(history(tester).extentAfter, lessThan(1));
      expect(find.text('Текст 49').hitTestable(), findsOneWidget);
      return api;
    }

    testWidgets(
      'Панель движется с клавиатурой без обратного скачка, $destination',
      (tester) async {
        final api = await openHistory(tester);
        tester.view.physicalSize = const Size(420, 912);
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        final start = tester.getRect(field);
        final center = tester.getCenter(send);
        await tester.tap(field);
        // Переходим через обе границы компактного режима и обратно.
        for (final inset in <double>[0, 100, 251, 316, 329, 335, 342, 348, 360, 352, 330, 270, 120, 0]) {
          tester.view.viewInsets = FakeViewPadding(bottom: inset);
          await tester.pump(const Duration(milliseconds: 16));
          final rect = tester.getRect(field);
          expect(rect.height, closeTo(start.height, 0.1));
          expect(rect.bottom + inset, closeTo(start.bottom, 0.1));
          expect(tester.getCenter(send).dy + inset, closeTo(center.dy, 0.1));
        }
        tester.view.viewInsets = const FakeViewPadding(bottom: 348);
        await tester.pumpAndSettle();
        final before = tester.getRect(field);
        await tester.enterText(field, 'Привет');
        await tester.tap(send);
        for (var i = 0; i < 24; i++) {
          if (i == 4) api.sending.complete();
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.getRect(field), before);
          expect(tester.testTextInput.isVisible, isTrue);
        }
        await tester.pumpAndSettle();
        expect(api.sent, ['Привет']);
        expect(tester.getRect(field), before);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'Касание истории скрывает клавиатуру и оставляет черновик, $destination',
      (tester) async {
        final api = await openHistory(tester);
        final field = find.byType(TextField);
        await tester.enterText(field, 'Черновик');
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue);
        await tester.tap(find.text('Текст 49'));
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isFalse);
        expect(tester.widget<TextField>(field).controller!.text, 'Черновик');
        expect(api.sent, isEmpty);
      },
      variant: TargetPlatformVariant.mobile(),
    );

    testWidgets(
      'Ответ из середины ленты виден с первого кадра, $destination',
      (tester) async {
        final api = await openHistory(tester);
        final scroll = history(tester);
        scroll.jumpTo(150);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Ответ с телефона');
        await tester.tap(send);
        await tester.pump();
        api.sending.complete();
        final latest = find.text(group ? 'Ответ с телефона' : 'Текст 50');
        Rect? first;
        for (var frame = 0; frame < 20; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          if (frame == 0 &&
              tester
                  .widget<TextField>(find.byType(TextField))
                  .controller!
                  .text
                  .isNotEmpty) {
            continue;
          }
          expect(latest.hitTestable(), findsOneWidget);
          expect(scroll.extentAfter, lessThan(1));
          expect(scroll.isScrollingNotifier.value, isFalse);
          first ??= tester.getRect(latest);
          expect(tester.getRect(latest), first);
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'Прокрутка во время отправки отменяет переход вниз, $destination',
      (tester) async {
        final api = await openHistory(tester);
        final scroll = history(tester);
        await tester.enterText(find.byType(TextField), 'Читаю переписку');
        await tester.tap(send);
        await tester.pump();
        scroll.jumpTo(200);
        await tester.pump();
        expect(scroll.extentAfter, greaterThan(120));
        api.sending.complete();
        await tester.pumpAndSettle();
        expect(scroll.pixels, closeTo(200, 1));
        expect(api.sent, ['Читаю переписку']);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    for (final sending in [false, true]) {
      testWidgets(
        'Плавное появление без повторного сдвига, $destination, ${sending ? "отправка" : "получение"}',
        (tester) async {
          final api = await openHistory(tester);
          final scroll = history(tester);
          final previous = find.text('Текст 49');
          if (sending) {
            await tester.enterText(find.byType(TextField), 'Ответ');
            await tester.pumpAndSettle();
            await tester.tap(send);
            await tester.pump();
          }
          final heights = <double>[tester.getTopLeft(previous).dy];
          if (sending) {
            api.sending.complete();
          } else {
            api.dialog = _dialog(51);
            api.groupSize = 51;
            await tester.tap(find.byTooltip('Обновить'));
          }
          for (var frame = 0; frame < 19; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
            heights.add(tester.getTopLeft(previous).dy);
            expect(scroll.isScrollingNotifier.value, isFalse);
            expect(scroll.extentAfter, lessThan(1));
          }
          expect(
            heights.toSet().length,
            greaterThan(4),
            reason: heights.toString(),
          );
          expect(heights.last, lessThan(heights.first));
          expect(heights.last, heights[16]);
          for (int i = 1; i < heights.length; i++) {
            expect(
              heights[i - 1] - heights[i],
              inInclusiveRange(-0.1, (heights.first - heights.last) * 0.45),
              reason: heights.toString(),
            );
          }
          expect(
            find.text(group && sending ? 'Ответ' : 'Текст 50').hitTestable(),
            findsOneWidget,
          );
          final end = scroll.maxScrollExtent;
          scroll.jumpTo(0);
          await tester.pumpAndSettle();
          scroll.jumpTo(end);
          await tester.pump();
          expect(tester.getTopLeft(previous).dy, closeTo(heights.last, 1));
          if (!sending) {
            await tester.tap(find.byTooltip('Обновить'));
            for (var frame = 0; frame < 5; frame++) {
              await tester.pump(const Duration(milliseconds: 16));
              expect(tester.getTopLeft(previous).dy, closeTo(heights.last, 1));
            }
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      );
    }

    testWidgets(
      'Ошибка и следующий ввод не сдвигают историю, $destination',
      (tester) async {
        final api = await openHistory(tester);
        final field = find.byType(TextField);
        await tester.enterText(field, 'Мой ответ');
        await tester.pumpAndSettle();
        final position = tester.getRect(find.text('Текст 49'));
        final editor = tester.getRect(field);
        await tester.tap(send);
        await tester.pump();
        api.sending.completeError(TimeoutException('Сервер не отвечает'));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.text('Текст 49')), position);
        expect(tester.getRect(field), editor);
        await tester.enterText(field, 'Мой второй ответ');
        await tester.pumpAndSettle();
        expect(tester.getRect(find.text('Текст 49')), position);
        expect(tester.getRect(field), editor);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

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
