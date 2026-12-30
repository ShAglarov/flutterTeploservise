import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:dio/dio.dart' show InterceptorsWrapper, Response;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart'
    show OfflineOutboxDb;
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/activity_providers.dart';
import 'package:teploservice_flutter/providers/chat_providers.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/screens/incident_chat_screen.dart';
import 'package:teploservice_flutter/screens/incident_detail_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/comment_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/pulse_microphone.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/chat_resilience.dart';
import 'package:teploservice_flutter/utils/offline_write.dart';
import 'package:teploservice_flutter/widgets/incident_detail/chat_attachment_picker.dart';
import 'package:teploservice_flutter/widgets/incident_detail/incident_chat_card.dart';
import 'package:teploservice_flutter/widgets/incident_detail/whatsapp_delivery_badge.dart';
import 'package:universal_io/universal_io.dart' show Directory;

import 'offline/fake_adapter.dart';

class _Recorder extends Fake implements AudioRecorder {
  final stream = StreamController<Uint8List>();
  bool disposed = false;

  @override
  Future<bool> hasPermission({bool request = true}) async => true;

  @override
  Future<Stream<Uint8List>> startStream(RecordConfig config) async {
    stream.add(Uint8List.fromList([0, 1, 0, 2]));
    return stream.stream;
  }

  @override
  Future<String?> stop() async {
    await stream.close();
    return null;
  }

  @override
  Future<void> dispose() async => disposed = true;
}

class _Read extends UnreadCountsNotifier {
  final events = <int>[];
  @override
  Map<int, int> build() => {42: 1};
  @override
  Future<void> enterIncident(int id) async {
    events.add(id);
  }

  @override
  void leaveIncident(int id) {
    events.add(-id);
  }
}

class _Chat extends IncidentChat {
  _Chat(this.first);
  final List<IncidentComment> first;
  final stream = StreamController<List<IncidentComment>>();
  final retries = <int>[];
  final sent = <(String, String?, Uint8List?)>[];
  Completer<WriteOutcome>? sending;

  @override
  Future<WriteOutcome> sendComment(
    String text, {
    String? attachmentPath,
    Uint8List? attachmentBytes,
    String? attachmentName,
    Directory? permanentAttachmentsDir,
  }) async {
    sent.add((text, attachmentName, attachmentBytes));
    return sending?.future ?? WriteOutcome.sent;
  }

  @override
  Stream<List<IncidentComment>> build(int id) {
    ref.onDispose(stream.close);
    stream.add(first);
    return stream.stream;
  }

  @override
  Future<void> retryPendingMessage(int outboxId) async {
    retries.add(outboxId);
  }
}

const _file =
    'Акт обследования теплового пункта корпуса 15 с подписью управляющей компании.pdf';

IncidentComment _message(
  int i, {
  String? text,
  String? status,
  String? updatedAt,
  bool file = false,
}) => IncidentComment(
  id: i,
  incidentId: 42,
  text: text ?? 'Сообщение $i',
  userId: 7,
  createdAt: '2026-12-15T12:15:00Z',
  updatedAt: updatedAt,
  localOutboxStatus: status,
  localOutboxId: status == null ? null : 76 - i,
  attachmentName: file ? _file : null,
);

void main() {
  late _Recorder recorder;
  late _Read read;
  late _Chat chat;
  Future<void> open(
    WidgetTester tester,
    Size size,
    List<IncidentComment> messages, {
    bool detail = false,
    List<Map<String, Object>> deliveries = const [],
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    read = _Read();
    chat = _Chat(messages);
    // В Chrome поток ответа адаптера не завершается внутри pumpAndSettle.
    // Для чата достаточно готового списка документов соседнего блока.
    final dio = fakeDio(FakeAdapter());
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          if (request.method == 'GET' &&
              request.path == '/incidents/42/whatsapp/deliveries') {
            return handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: {'items': deliveries},
              ),
            );
          }
          if (request.method == 'GET' &&
              request.path == '/incidents/42/whatsapp') {
            return handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: const {
                  'enabled': true,
                  'can_manage': false,
                  'active_count': 1,
                  'participants': [],
                },
              ),
            );
          }
          if (request.method == 'GET' &&
              request.path == '/incidents/42/attachments') {
            return handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: const [],
              ),
            );
          }
          handler.next(request);
        },
      ),
    );
    addTearDown(dio.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          pulseRecorderFactory.overrideWithValue(() => recorder = _Recorder()),
          currentOrganizationProvider.overrideWithBuild((_, _) => 1),
          currentOrganizationFunctionProvider.overrideWithBuild(
            (_, _) => OrganizationFunction.uk,
          ),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              isLoaded: true,
              permissions: {
                PermissionKey.incidentRead: true,
                PermissionKey.incidentCommentRead: true,
                PermissionKey.incidentCommentCreate: true,
              },
            ),
          ),
          currentUserIdProvider.overrideWithValue(7),
          usersMapProvider.overrideWithValue(const AsyncData({})),
          singleIncidentProvider(42).overrideWith(
            (_) => Stream.value(
              IncidentResponse(
                id: 42,
                title: 'Проверка',
                description: 'Длинное описание проблемы. ' * 45,
              ),
            ),
          ),
          incidentActivityFeedProvider(
            42,
          ).overrideWithBuild((_, _) async => []),
          isOfflineProvider.overrideWithValue(false),
          chatFreshnessProvider(42).overrideWith((_) async => null),
          unreadCountsProvider.overrideWith(() => read),
          incidentChatProvider(42).overrideWith(() => chat),
        ],
        child: MaterialApp(
          home: detail
              ? const IncidentDetailScreen(incidentId: 42)
              : const IncidentChatScreen(incidentId: 42),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  ScrollPosition history(WidgetTester tester) =>
      tester.widget<ListView>(find.byType(ListView).first).controller!.position;

  // Координаты в самой истории отделяют раскрытие новой строки от
  // смещения её содержимого при подтверждении или смене статуса.
  Rect inHistory(WidgetTester tester, Finder finder) =>
      tester.getRect(finder).shift(Offset(0, history(tester).pixels));

  for (final (count, whatsapp) in [
    (0, false),
    (3, false),
    (4, false),
    (40, true),
  ]) {
    testWidgets(
      'Карточка сохраняет видимый ввод и позицию сообщения, история $count, WhatsApp $whatsapp',
      (tester) async {
        final rows = List.generate(count, (i) => _message(i + 1));
        final deliveries = <Map<String, int>>[
          if (whatsapp)
            for (var i = 1; i <= count; i++) {'comment_id': i, 'sent': 1},
        ];
        await open(
          tester,
          const Size(420, 912),
          rows,
          detail: true,
          deliveries: deliveries,
        );
        final card = find.byType(IncidentChatCard);
        final input = find.descendant(
          of: card,
          matching: find.byType(TextField),
        );
        final send = find.byKey(const Key('chat_card_send_btn'));
        final outer = Scrollable.of(tester.element(card)).position;
        outer.jumpTo(outer.maxScrollExtent);
        await tester.pumpAndSettle();
        await tester.tap(input);
        for (final height in [10.0, 100.0, 190.0, 300.0, 340.0, 345.0]) {
          tester.view.viewInsets = FakeViewPadding(bottom: height);
          await tester.pump(const Duration(milliseconds: 35));
        }
        await tester.pumpAndSettle();
        tester.testTextInput.enterText('Аууу');
        await tester.pumpAndSettle();
        final initial = tester.getRect(input);
        expect(send.hitTestable(), findsOneWidget);
        final result = chat.sending = Completer<WriteOutcome>();
        await tester.tap(send);
        final id = count + 1;
        final at = DateTime.parse('2026-12-15T12:15:22Z');
        final pending = OfflineOutboxDb(
          id: id,
          organizationId: 1,
          userId: 7,
          operationType: 'incident_chat_message',
          idempotencyKey: 'outbox-$id',
          endpoint: '/incidents/42/comments',
          method: 'POST',
          payloadJson: jsonEncode({'text': chat.sent.single.$1, 'user_id': 7}),
          title: 'Комментарий',
          status: 'pending',
          retryCount: 0,
          clientCreatedAt: at,
          updatedAt: at,
        );
        final ack = IncidentComment(
          id: id,
          text: 'Аууу',
          userId: 7,
          incidentId: 42,
          clientMessageId: pending.idempotencyKey,
          createdAt: at.toIso8601String(),
        );
        final sent = find.descendant(
          of: find.byType(ListView),
          matching: find.text('Аууу'),
        );
        final prev = find.text('Сообщение $count');
        Rect? firstBubble;
        Rect? firstPrev;
        for (var frame = 0; frame < 24; frame++) {
          if (frame == 2 || frame == 5 || frame == 10) {
            if (frame == 2) result.complete(WriteOutcome.queued);
            if (frame == 10 && whatsapp) {
              deliveries.add({'comment_id': id, 'sent': 1});
            }
            chat.stream.add(
              IncidentChat.mergeServerAndOutboxComments(
                incidentId: 42,
                serverComments: [...rows, if (frame == 10) ack],
                pendingOutbox: [
                  frame == 2 ? pending : pending.copyWith(status: 'syncing'),
                ],
              ),
            );
          }
          if (frame == 13) chat.stream.add([...rows, ack]);
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.getRect(input), initial, reason: 'Поле в кадре $frame');
          expect(send.hitTestable(), findsOneWidget);
          expect(tester.testTextInput.isVisible, isTrue);
          if (frame < 2) continue;
          expect(sent, findsOneWidget);
          firstBubble ??= inHistory(tester, sent);
          expect(
            inHistory(tester, sent),
            firstBubble,
            reason: 'Отправленное в кадре $frame',
          );
          if (count > 0) {
            firstPrev ??= inHistory(tester, prev);
            expect(
              inHistory(tester, prev),
              firstPrev,
              reason: 'Предыдущее в кадре $frame',
            );
          }
        }
        if (whatsapp) expect(find.text('WhatsApp · Отправлено'), findsWidgets);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets(
    'В полном чате ответ сервера и прочтения группы WhatsApp сохраняют геометрию первого кадра',
    (tester) async {
      final rows = List.generate(40, (i) => _message(i + 1));
      final deliveries = <Map<String, Object>>[];
      await open(tester, const Size(420, 912), rows, deliveries: deliveries);
      final input = find.byKey(const Key('chat_message_input'));
      await tester.enterText(input, 'Аууу');
      tester.view.viewInsets = const FakeViewPadding(bottom: 345);
      await tester.pumpAndSettle();
      final composer = tester.getRect(input);
      final result = chat.sending = Completer<WriteOutcome>();
      await tester.tap(find.byKey(const Key('chat_send_btn')));
      final pending = OfflineOutboxDb(
        id: 76,
        organizationId: 1,
        userId: 7,
        operationType: 'incident_chat_message',
        idempotencyKey: 'outbox-group',
        endpoint: '/incidents/42/comments',
        method: 'POST',
        payloadJson: jsonEncode({'text': chat.sent.single.$1, 'user_id': 7}),
        title: 'Комментарий',
        status: 'pending',
        retryCount: 0,
        clientCreatedAt: DateTime.utc(2026, 12, 15, 12, 16),
        updatedAt: DateTime.utc(2026, 12, 15, 12, 16),
      );
      final ack = IncidentComment(
        id: 41,
        incidentId: 42,
        userId: 7,
        text: 'Аууу',
        clientMessageId: pending.idempotencyKey,
        createdAt: pending.clientCreatedAt.toIso8601String(),
      );
      chat.stream.add(
        IncidentChat.mergeServerAndOutboxComments(
          incidentId: 42,
          serverComments: rows,
          pendingOutbox: [pending],
        ),
      );
      result.complete(WriteOutcome.queued);
      // Замеряем сразу при первой отрисовке очереди, до ответа API и анимаций.
      await tester.pump(const Duration(milliseconds: 16));
      final sent = find.descendant(
        of: find.byType(ListView),
        matching: find.text('Аууу'),
      );
      final previous = find.text(rows.last.text);
      final bubble = find
          .ancestor(of: sent, matching: find.byType(Container))
          .first;
      final firstBubble = inHistory(
        tester,
        find.byKey(const Key('chat_outbox_bubble_76')),
      );
      final firstText = inHistory(tester, sent);
      final firstPrevious = inHistory(tester, previous);
      void checkFrame(String phase) {
        expect(sent, findsOneWidget, reason: phase);
        expect(inHistory(tester, bubble), firstBubble, reason: phase);
        expect(inHistory(tester, sent), firstText, reason: phase);
        expect(inHistory(tester, previous), firstPrevious, reason: phase);
        expect(tester.getRect(input), composer, reason: phase);
        expect(tester.testTextInput.isVisible, isTrue, reason: phase);
        expect(history(tester).extentAfter, lessThan(1), reason: phase);
      }

      checkFrame('Локальная очередь');
      await tester.pump(const Duration(milliseconds: 16));
      checkFrame('Второй кадр');
      for (final (status, delivered, read) in [
        ('sent', 0, 0),
        ('sent', 6, 1),
        ('delivered', 7, 2),
        ('read', 7, 7),
      ]) {
        final progress = (total: 7, delivered: delivered, read: read);
        deliveries
          ..clear()
          ..add({
            'comment_id': ack.id,
            status: 1,
            'group_progress': {
              'total': 7,
              'delivered': delivered,
              'read': read,
            },
          });
        if (delivered == 0) {
          chat.stream.add([...rows, ack]);
          await tester.pump(const Duration(milliseconds: 16));
          expect(
            find.byKey(const Key('chat_pending_clock_icon')),
            findsNothing,
          );
        } else {
          // Следующий опрос статусов не перезагружает историю чата.
          await tester.pump(const Duration(seconds: 4));
        }
        checkFrame('Обновление $progress');
        for (var frame = 1; frame <= 20; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          checkFrame('$progress, кадр $frame');
        }
        final badge = find.descendant(
          of: bubble,
          matching: find.byType(WhatsappDeliveryBadge),
        );
        final summary = tester.widget<WhatsappDeliveryBadge>(badge).summary;
        expect(summary.groupProgress, progress);
        expect(summary.read, status == 'read' ? 1 : 0);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  test(
    'Превью m4a и оригинал загружаются отдельно и только с сервера приложения',
    () async {
      final adapter = FakeAdapter();
      final dio = fakeDio(adapter);
      addTearDown(dio.close);
      final service = CommentService(dio);
      const url = '/api/v1/incidents/42/comments/8/attachment';
      adapter.on('GET', url, (req) => const FakeReply(200, [0, 1]));
      await service.downloadAttachmentBytes(url, audioPreview: true);
      await service.downloadAttachmentBytes(url);
      expect(adapter.requests.first.uri.query, 'audio=m4a');
      expect(adapter.requests.last.uri.query, isEmpty);
      expect(adapter.requests.first.followRedirects, isFalse);
      await expectLater(
        service.downloadAttachmentBytes('https://outside.invalid$url'),
        throwsFormatException,
      );
      expect(adapter.requests, hasLength(2));
    },
  );

  testWidgets(
    'В длинном чате подтверждение сохраняет нижнюю границу при открытой клавиатуре',
    (tester) async {
      final rows = List.generate(40, (i) => _message(i + 1));
      await open(tester, const Size(420, 912), rows);
      final input = find.byKey(const Key('chat_message_input'));
      await tester.enterText(input, 'Аууу');
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pumpAndSettle();
      final position = tester.getRect(input);
      final scroll = history(tester);
      expect(scroll.extentAfter, lessThan(2));
      await tester.tap(find.byKey(const Key('chat_send_btn')));
      chat.stream.add([...rows, _message(-1, text: 'Аууу', status: 'pending')]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final middle = scroll.pixels;
      chat.stream.add([...rows, _message(41, text: 'Аууу')]);
      await tester.pumpAndSettle();
      expect(scroll.pixels, greaterThanOrEqualTo(middle));
      expect(scroll.extentAfter, lessThan(2));
      expect(find.text('Аууу').hitTestable(), findsOneWidget);
      expect(tester.getRect(input), position);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.byKey(const Key('chat_jump_to_latest_btn')), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  for (final detail in [false, true]) {
    testWidgets(
      'Касание сообщения и фона закрывает клавиатуру без потери черновика, карточка = $detail',
      (tester) async {
        await open(tester, const Size(420, 912), [_message(1, text: 'Привет')], detail: detail);
        final input = find.byType(TextField).last;
        final row = find.text('Привет');
        final history = find.byType(IncidentChatHistory);
        await tester.ensureVisible(input);
        await tester.enterText(input, 'Не отправлено');
        await tester.pumpAndSettle();
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isFalse);
        await tester.ensureVisible(input);
        await tester.tap(input);
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue);
        await tester.ensureVisible(history);
        await tester.pumpAndSettle();
        await tester.tapAt(tester.getCenter(history));
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isFalse);
        expect(tester.widget<TextField>(input).controller!.text, 'Не отправлено');
        expect(chat.sent, isEmpty);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.mobile(),
    );

    testWidgets(
      'Снимок без правок не расширяет пузыри после отправки, карточка = $detail',
      (tester) async {
        List<IncidentComment> messages(String? stamp) => [
          for (var i = 1; i <= 8; i++) _message(i, text: 'Т$i', updatedAt: stamp),
        ];
        await open(tester, const Size(420, 912), messages(null), detail: detail);
        final input = find.byType(TextField).last;
        await tester.ensureVisible(input);
        await tester.enterText(input, 'Ааа');
        tester.view.viewInsets = const FakeViewPadding(bottom: 345);
        await tester.pumpAndSettle();
        final send = find.byKey(Key(detail ? 'chat_card_send_btn' : 'chat_send_btn'));
        await tester.ensureVisible(send);
        await tester.pumpAndSettle();
        await tester.tap(send);
        final rows = [...messages(null), _message(9, text: 'Ааа')];
        chat.stream.add(rows);
        await tester.pumpAndSettle();
        final bubbles = [find.text('Т7'), find.text('Т8'), find.text('Ааа')];
        final positions = bubbles.map(tester.getRect).toList();
        // В старом bootstrap updated_at = created_at. Следующий GET вернёт null.
        for (final stamp in ['2026-12-15T15:15:00+03:00', '2026-12-15T12:15:00Z', null]) {
          chat.stream.add([...messages(stamp), _message(9, text: 'Ааа', updatedAt: stamp)]);
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(bubbles.map(tester.getRect), positions);
            expect(find.text('изм.'), findsNothing);
          }
        }
        chat.stream.add([...messages(null),
          _message(9, text: 'Да', updatedAt: '2026-12-15T12:15:01Z'),
        ]);
        await tester.pumpAndSettle();
        expect(find.text('изм.'), findsOneWidget);
        expect(find.text('Да'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'Новая строка плавно поднимает ленту один раз, карточка = $detail',
      (tester) async {
        final rows = List.generate(40, (i) => _message(i + 1));
        await open(tester, const Size(420, 912), rows, detail: detail);
        final send = find.byKey(
          Key(detail ? 'chat_card_send_btn' : 'chat_send_btn'),
        );
        final input = detail
            ? find.descendant(
                of: find.byType(IncidentChatCard),
                matching: find.byType(TextField),
              )
            : find.byKey(const Key('chat_message_input'));
        await tester.ensureVisible(send);
        await tester.enterText(input, 'Отправка 1');
        tester.view.viewInsets = const FakeViewPadding(bottom: 345);
        await tester.pumpAndSettle();
        await tester.ensureVisible(send);
        await tester.pumpAndSettle();
        final scroll = history(tester);
        final composer = tester.getRect(input);
        for (var n = 1; n <= 3; n++) {
          final caption = 'Отправка $n';
          if (n > 1) {
            await tester.enterText(input, caption);
            await tester.pump();
          }
          final prev = find.text(rows.last.text);
          final initial = tester.getRect(prev);
          await tester.tap(send);
          expect(chat.sent, hasLength(n));
          final pending = _message(-n, text: caption, status: 'pending');
          chat.stream.add([...rows, pending]);
          await tester.pump();
          await tester.pump();
          expect(scroll.extentAfter, lessThan(1));
          expect(scroll.isScrollingNotifier.value, isFalse);
          final bubble = inHistory(tester, find.text(caption));
          var previous = tester.getRect(prev);
          expect(previous.top, closeTo(initial.top, 0.1));
          var steps = 0;
          rows.add(_message(40 + n, text: caption));
          for (var frame = 0; frame < 20; frame++) {
            if (frame == n * 3) chat.stream.add([...rows]);
            // Два интервала в 50 мс воспроизводят пропуски на iPhone
            // в начале и в самой быстрой части движения ленты.
            final dropped = (n == 2 && frame == 1) || (n == 3 && frame == 3);
            await tester.pump(Duration(milliseconds: dropped ? 50 : 16));
            final visible = tester.getRect(prev);
            final delta = previous.top - visible.top;
            expect(delta, inInclusiveRange(-0.1, 16.0), reason: 'Кадр $frame');
            if (delta > 0.1) steps++;
            if (frame >= 12) expect(visible, previous);
            expect(visible.left, initial.left);
            previous = visible;
            expect(inHistory(tester, find.text(caption)), bubble);
            expect(tester.getRect(input), composer);
            expect(scroll.extentAfter, lessThan(1));
            expect(tester.testTextInput.isVisible, isTrue);
          }
          expect(steps, greaterThan(6));
          expect(initial.top - previous.top, greaterThan(45));
          expect(find.text(caption).hitTestable(), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  for (final next in ['', 'Тот же текст']) {
    testWidgets('Файл и текст из карточки отправляются в полном чате, следующий ввод «$next»', (tester) async {
      await open(tester, const Size(1280, 900), [_message(1)], detail: true);
      final card = find.byType(IncidentChatCard);
      Finder within(Finder target) => find.descendant(of: card, matching: target);
      final input = within(find.byType(TextField));
      await tester.enterText(input, 'Тот же текст');
      final bytes = Uint8List.fromList([7, 5, 2]);
      tester.widget<ChatAttachmentButton>(within(find.byType(ChatAttachmentButton))).onPicked!(
        PlatformFile(name: 'фото.jpg', size: bytes.length, bytes: bytes),
      );
      await tester.pumpAndSettle();
      await tester.tap(within(find.text('Открыть')));
      await tester.pumpAndSettle();
      final fullInput = find.byKey(const Key('chat_message_input'));
      expect(tester.widget<TextField>(fullInput).controller!.text, 'Тот же текст');
      expect(find.text('фото.jpg'), findsOneWidget);
      final result = chat.sending = Completer<WriteOutcome>();
      await tester.tap(find.byKey(const Key('chat_send_btn')));
      await tester.pump();
      expect(chat.sent.single.$1, 'Тот же текст');
      expect(chat.sent.single.$2, 'фото.jpg');
      expect(chat.sent.single.$3, bytes);
      if (next.isNotEmpty) await tester.enterText(fullInput, next);
      result.complete(WriteOutcome.queued);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, next);
      expect(find.text('фото.jpg'), findsNothing);
      expect(await ChatDraftStorage.load(organizationId: 1, incidentId: 42), next);
      expect(chat.sent, hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Ошибка не стирает ни исходный, ни новый текст', (tester) async {
    await open(tester, const Size(420, 912), [_message(1)]);
    final input = find.byKey(const Key('chat_message_input'));
    await tester.enterText(input, 'Первая');
    await tester.pump();
    final result = chat.sending = Completer<WriteOutcome>();
    await tester.tap(find.byKey(const Key('chat_send_btn')));
    await tester.pump();
    expect(chat.sent.single.$1, 'Первая');
    tester.testTextInput.enterText('Вторая');
    await tester.pump();
    result.completeError(const OfflineWriteNotPermitted());
    await tester.pumpAndSettle();
    final draft = tester.widget<TextField>(input).controller!;
    expect(draft.text, 'Первая\nВторая');
    expect(draft.selection.extentOffset, draft.text.length);
    expect(
      await ChatDraftStorage.load(organizationId: 1, incidentId: 42),
      draft.text,
    );
    expect(find.text(offlineNotPermittedMessage), findsOneWidget);
  });

  for (final detail in [false, true]) {
    testWidgets(
      'Отправка сохраняет клавиатуру и следующий черновик, карточка = $detail',
      (tester) async {
        final desktop = {
          TargetPlatform.windows,
          TargetPlatform.macOS,
          TargetPlatform.linux,
        }.contains(defaultTargetPlatform);
        final pointer = desktop
            ? PointerDeviceKind.mouse
            : PointerDeviceKind.touch;
        final size = desktop ? const Size(1280, 800) : const Size(420, 912);
        await open(tester, size, [
          for (var i = 1; i <= 5; i++) _message(i),
        ], detail: detail);
        final send = find.byKey(
          Key(detail ? 'chat_card_send_btn' : 'chat_send_btn'),
        );
        final input = detail
            ? find.descendant(
                of: find.byType(IncidentChatCard),
                matching: find.byType(TextField),
              )
            : find.byKey(const Key('chat_message_input'));
        await tester.ensureVisible(send);
        await tester.pumpAndSettle();
        await tester.enterText(input, 'Отправляю');
        if (!desktop) {
          tester.view.viewInsets = const FakeViewPadding(bottom: 340);
        }
        await tester.pumpAndSettle();
        await tester.ensureVisible(send);
        await tester.pumpAndSettle();
        final field = tester.widget<TextField>(input);
        final position = tester.getRect(input);
        expect(field.focusNode!.hasFocus, isTrue);
        final result = chat.sending = Completer<WriteOutcome>();
        await tester.tap(send, kind: pointer);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(chat.sent.single.$1, 'Отправляю');
        expect(field.controller!.text, isEmpty);
        expect(field.focusNode!.hasFocus, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        expect(tester.getRect(input), position);
        tester.testTextInput.enterText('Второе');
        await tester.pump();
        await tester.tap(send, kind: pointer);
        expect(chat.sent, hasLength(1));
        result.complete(WriteOutcome.queued);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(SnackBar), findsNothing);
        expect(tester.getRect(input), position);
        expect(field.focusNode!.hasFocus, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        expect(field.controller!.text, 'Второе');
        expect(
          await ChatDraftStorage.load(organizationId: 1, incidentId: 42),
          'Второе',
        );
        await tester.tap(send, kind: pointer);
        await tester.pumpAndSettle();
        expect(chat.sent.last.$1, 'Второе');
        expect(field.controller!.text, isEmpty);
        expect(tester.getRect(input), position);
        expect(find.byType(SnackBar), findsNothing);
        expect(tester.testTextInput.isVisible, isTrue);
        expect(
          await ChatDraftStorage.load(organizationId: 1, incidentId: 42),
          isEmpty,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.android,
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.linux,
      }),
    );

    testWidgets('Подтверждение не сдвигает сообщение, карточка = $detail', (
      tester,
    ) async {
      await open(tester, const Size(420, 912), [
        _message(-1, text: '?', status: 'pending'),
      ], detail: detail);
      if (detail) {
        await tester.ensureVisible(find.byType(IncidentChatCard));
        await tester.pumpAndSettle();
      }
      final before = tester.getRect(find.text('?'));
      chat.stream.add([_message(1, text: '?')]);
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('?')), before);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('Отправка и пересылка в WhatsApp, карточка = $detail', (
      tester,
    ) async {
      final deliveries = [
        {'comment_id': 1, 'sent': 1},
        {'comment_id': 2, 'read': 1, 'delivered': 2, 'failed': 1},
      ];
      await open(
        tester,
        const Size(320, 568),
        [
          _message(1),
          IncidentComment(
            id: 2,
            incidentId: 42,
            text: 'Вопрос',
            createdAt: '2026-12-15T12:15:00Z',
            senderName: 'WhatsApp · Группа дома',
            clientMessageId: 'wa:2',
          ),
        ],
        detail: detail,
        deliveries: deliveries,
      );
      if (detail) {
        await tester.ensureVisible(find.byType(IncidentChatCard));
        await tester.pumpAndSettle();
      }

      expect(find.text('WhatsApp · Отправлено'), findsOneWidget);
      // Квитанция приходит без изменения самого комментария и без перезахода.
      deliveries[0] = {'comment_id': 1, 'read': 1};
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(find.text('WhatsApp · Отправлено'), findsNothing);
      expect(find.text('WhatsApp · Прочитано'), findsOneWidget);
      final forwarded = find.text('WhatsApp · Прочитано 1/4');
      expect(forwarded, findsOneWidget);
      await tester.ensureVisible(forwarded);
      await tester.pumpAndSettle();
      await tester.tap(forwarded);
      await tester.pumpAndSettle();
      expect(find.text('Статус в WhatsApp'), findsOneWidget);
      expect(find.text('Доставлено'), findsOneWidget);
      expect(find.text('Прочитано'), findsOneWidget);
      expect(find.text('Ошибка отправки'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(AlertDialog), matching: find.text('2')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Вложение WhatsApp показывается один раз, карточка = $detail', (
      tester,
    ) async {
      await open(tester, const Size(320, 568), [
        for (final (id, name) in ['video.mp4', 'voice.ogg', 'акт.pdf'].indexed)
          IncidentComment(
            id: id + 1,
            incidentId: 42,
            text: id == 1
                ? '[Голосовое сообщение] Не работает лифт'
                : '📎 $name',
            createdAt: '2026-12-15T12:15:00Z',
            senderName: 'WhatsApp · Дом 27, кв. 14',
            clientMessageId: 'wa:$id',
            attachmentName: name,
          ),
      ], detail: detail);
      if (detail) {
        await tester.ensureVisible(find.byType(IncidentChatCard));
        await tester.pumpAndSettle();
      }
      expect(find.text('Не работает лифт'), findsOneWidget);
      expect(find.textContaining('📎 '), findsNothing);
      expect(find.byIcon(Icons.audio_file_rounded), findsOneWidget);
      expect(find.text('акт.pdf'), findsOneWidget);
      history(tester).jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.video_file_rounded), findsOneWidget);
      expect(find.textContaining('📎 '), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Голосовое отправляется только по нажатию, карточка = $detail',
      (tester) async {
        await open(tester, const Size(320, 568), [], detail: detail);
        final attach = find.byKey(
          Key(detail ? 'chat_card_attach_btn' : 'chat_attach_btn'),
        );
        await tester.ensureVisible(attach);
        await tester.pumpAndSettle();
        await tester.tap(attach);
        await tester.pumpAndSettle();
        expect(find.text('Видео из галереи'), findsOneWidget);
        final start = find.text('Записать голосовое сообщение');
        await tester.ensureVisible(start);
        await tester.pumpAndSettle();
        await tester.tap(start);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Остановить'));
        await tester.pumpAndSettle();
        expect(recorder.disposed, isTrue);
        expect(find.text('Голосовое сообщение'), findsOneWidget);
        expect(chat.sent, isEmpty);
        final send = find.byKey(
          Key(detail ? 'chat_card_send_btn' : 'chat_send_btn'),
        );
        await tester.ensureVisible(send);
        await tester.pumpAndSettle();
        await tester.tap(send);
        await tester.pumpAndSettle();
        final message = chat.sent.single;
        expect(message.$1, isEmpty);
        expect(message.$2, 'voice.wav');
        expect(message.$3!.take(4), 'RIFF'.codeUnits);
        expect(message.$3!.skip(44), [0, 1, 0, 2]);
        expect(find.text('Голосовое сообщение'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets('Входящие WhatsApp подписаны отдельно, карточка = $detail', (
      tester,
    ) async {
      const names = [
        'WhatsApp · Группа дома 27 · Житель дома 27, кв. 14',
        'WhatsApp · +79000000001',
      ];
      await open(tester, const Size(320, 568), [
        for (final (i, name) in names.indexed)
          IncidentComment(
            id: i + 1,
            incidentId: 42,
            text: 'Текст $i',
            createdAt: '2026-12-15T12:15:00Z',
            senderName: name,
            clientMessageId: 'wa:$i',
          ),
      ], detail: detail);
      if (detail) {
        await tester.ensureVisible(find.byType(IncidentChatCard));
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const Key('incident_whatsapp')), findsOneWidget);
      expect(find.byType(WhatsappDeliveryBadge), findsNothing);
      for (final name in names) {
        expect(tester.widget<Text>(find.text(name)).maxLines, isNull);
      }
      expect(find.text('жилец'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [const Size(320, 568), const Size(568, 300)]) {
    testWidgets('Вложение и список действий при $size', (tester) async {
      await open(tester, size, [_message(1, file: true)]);
      final file = tester.widget<Text>(find.text(_file));
      expect(file.maxLines, isNot(1));
      await tester.tap(find.byKey(const Key('chat_attach_btn')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final doc = find.text('Документ или файл');
      await tester.ensureVisible(doc);
      await tester.pumpAndSettle();
      expect(doc.hitTestable(), findsOneWidget);
    });
    testWidgets('Статус и повтор неотправленного сообщения при $size', (
      tester,
    ) async {
      await open(tester, size, [
        _message(-2, status: 'pending'),
        _message(-1, status: 'failed_needs_review'),
      ]);
      expect(find.byType(WhatsappDeliveryBadge), findsNothing);
      expect(tester.takeException(), isNull);
      final retry = find.byKey(const Key('chat_retry_77'));
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(chat.retries, [77]);
    });
    testWidgets(
      'Переписка осталась на месте и переход к длинному последнему сообщению при $size',
      (tester) async {
        final rows = List.generate(60, (i) => _message(i + 1));
        await open(tester, size, rows);
        final scroll = history(tester);
        scroll.jumpTo(120);
        await tester.pumpAndSettle();
        chat.stream.add(rows.sublist(0, 59));
        await tester.pumpAndSettle();
        expect(scroll.pixels, closeTo(120, 1));
        chat.stream.add([
          ...rows.sublist(0, 59),
          _message(61, text: 'Длинное сообщение ' * 100),
        ]);
        await tester.pumpAndSettle();
        expect(scroll.pixels, closeTo(120, 1));
        expect(find.text('Новые (1)'), findsOneWidget);
        await tester.tap(find.byKey(const Key('chat_jump_to_latest_btn')));
        await tester.pumpAndSettle();
        expect(scroll.extentAfter, lessThan(2));
        expect(
          find.byKey(const Key('chat_edit_btn_61')).hitTestable(),
          findsOneWidget,
        );
      },
    );
    testWidgets('Карточка отмечает прочтение при прокрутке к чату при $size', (
      tester,
    ) async {
      final rows = List.generate(45, (i) => _message(i + 1));
      await open(tester, size, rows, detail: true);
      expect(read.events, isEmpty);
      chat.stream.add([...rows, _message(46)]);
      await tester.pumpAndSettle();
      expect(read.events, isEmpty);
      await tester.ensureVisible(find.byType(IncidentChatCard));
      await tester.pumpAndSettle();
      expect(read.events, [42]);
      final scroll = history(tester);
      scroll.jumpTo(120);
      await tester.pumpAndSettle();
      chat.stream.add(rows);
      await tester.pumpAndSettle();
      expect(scroll.pixels, closeTo(120, 1));
      chat.stream.add([...rows, _message(47, file: true)]);
      await tester.pumpAndSettle();
      expect(scroll.pixels, closeTo(120, 1));
      final jump = find.text('Новые (1)');
      await tester.ensureVisible(jump);
      await tester.pumpAndSettle();
      await tester.tap(jump);
      await tester.pumpAndSettle();
      expect(scroll.extentAfter, lessThan(2));
      expect(tester.widget<Text>(find.text(_file)).maxLines, isNull);
      final outer = find
          .ancestor(
            of: find.byType(IncidentChatCard),
            matching: find.byType(SingleChildScrollView),
          )
          .first;
      tester.widget<SingleChildScrollView>(outer).controller!.jumpTo(0);
      await tester.pumpAndSettle();
      expect(read.events, [42, -42]);
    });
  }
}
