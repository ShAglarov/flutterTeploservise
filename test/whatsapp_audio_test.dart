import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/models/whatsapp_broadcast_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/whatsapp_dialog_chat_sheet.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/whatsapp_broadcast_service.dart';
import 'package:teploservice_flutter/widgets/whatsapp_audio.dart';
import 'package:teploservice_flutter/widgets/whatsapp_groups_widgets.dart';

const _dialog = '/whatsapp/dialogs/17';
const _group = '/whatsapp/groups/7';
const _audio = '/messages/1/audio';
const _bytes = [5, 6, 7, 8];

class _Api implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Iterable<RequestOptions> get downloads =>
      requests.where((r) => r.path.endsWith('/audio'));
  bool archived = true;
  bool secondAudio = false;
  int status = 200;
  Completer<void>? wait;
  String? mime;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (options.path == '$_dialog$_audio' ||
        options.path == '$_group$_audio' ||
        options.path == '$_dialog/messages/2/audio') {
      await wait?.future;
      return ResponseBody.fromBytes(
        _bytes,
        status,
        headers: {
          Headers.contentTypeHeader: [
            mime ??
                (options.uri.query == 'audio=m4a' ? 'audio/mp4' : 'audio/ogg'),
          ],
        },
      );
    }
    final group = options.path == '$_group/messages';
    if (!group && options.path != _dialog) throw StateError('Unexpected URL');
    return ResponseBody.fromString(
      jsonEncode({
        if (group) 'group': {'id': 7, 'subject': 'Дом 1'} else 'id': 17,
        'messages': [
          {
            'id': 1,
            if (group) 'group_chat_id': 7,
            'text': '[Голосовое сообщение] Не работает лифт',
            if (archived) ...{
              'audio_url': '/api/v1${group ? _group : _dialog}$_audio',
              'audio_content_type': 'audio/ogg; codecs=opus',
              'audio_size': 4,
            },
          },
          {
            'id': 2,
            'text': '[Голосовое сообщение]',
            if (secondAudio) ...{
              'audio_url': '/api/v1$_dialog/messages/2/audio',
              'audio_content_type': 'audio/mpeg',
              'audio_size': 4,
            },
          },
          {'id': 3, 'text': 'Обычный текст'},
        ],
      }),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Player extends Fake implements AudioPlayer {
  final states = StreamController<PlayerState>.broadcast();
  bool disposed = false;
  bool needsGesture = false;
  @override
  Source? source;

  @override
  Stream<PlayerState> get onPlayerStateChanged => states.stream;
  @override
  Stream<Duration> get onPositionChanged => const Stream.empty();
  @override
  Stream<Duration> get onDurationChanged =>
      Stream.value(const Duration(seconds: 9));
  @override
  Future<void> setSource(Source source) async => this.source = source;
  @override
  Future<void> pause() async => states.add(PlayerState.paused);
  @override
  Future<void> resume() async {
    if (needsGesture) {
      needsGesture = false;
      throw StateError('NotAllowedError');
    }
    states.add(PlayerState.playing);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await states.close();
  }
}

Future<void> _settle(WidgetTester tester) async {
  if (kIsWeb) {
    for (var n = 0; n < 6; n++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
  await tester.pumpAndSettle();
}

void main() {
  late _Api api;
  late Dio dio;
  final players = <_Player>[];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    players.clear();
    api = _Api();
    dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))
      ..httpClientAdapter = api;
  });
  tearDown(() => dio.close(force: true));

  Future<void> open(
    WidgetTester tester, {
    bool group = false,
    bool offline = false,
    bool needsGesture = false,
  }) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          currentOrganizationProvider.overrideWithBuild((_, _) => 1),
          isOfflineProvider.overrideWithValue(offline),
          whatsappAudioPlayerFactory.overrideWithValue(() {
            final instance = _Player()..needsGesture = needsGesture;
            players.add(instance);
            return instance;
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: group
                ? WhatsappGroupActivitySheet(
                    group: WhatsappGroupChatItem.fromJson({
                      'id': 7,
                      'subject': 'Дом 1',
                    }),
                    canSend: false,
                  )
                : Consumer(
                    builder: (_, ref, _) => WhatsappDialogChatSheet(
                      ref: ref,
                      conversationId: 17,
                      canCreate: false,
                    ),
                  ),
          ),
        ),
      ),
    );
    await _settle(tester);
  }

  for (final group in [false, true]) {
    testWidgets(
      'Проигрывание, пауза, продолжение и окончание, группа = $group',
      (tester) async {
        await open(tester, group: group);
        expect(find.text('Прослушать'), findsOneWidget);
        expect(find.text('Запись недоступна'), findsOneWidget);
        expect(find.text('Не работает лифт'), findsOneWidget);
        expect(find.text('Обычный текст'), findsOneWidget);
        expect(find.textContaining('[Голосовое сообщение]'), findsNothing);
        expect(api.downloads, isEmpty);
        final button = find.byKey(
          Key('wa_audio_${group ? 'group' : 'dialog'}_1'),
        );
        await tester.tap(button);
        await _settle(tester);
        final download = api.downloads.single;
        expect(download.path, '${group ? _group : _dialog}$_audio');
        expect(download.followRedirects, isFalse);
        expect(download.method, 'GET');
        expect(download.extra[offlineBypassExtraKey], isTrue);
        expect(download.extra[offlineNoStoreExtraKey], isTrue);
        expect(download.extra[offlineSkipFallbackExtraKey], isTrue);
        expect(download.extra[httpOnlyExtraKey], isTrue);
        expect(download.headers['Cache-Control'], 'no-store');
        expect(players.single.source, isNotNull);
        if (!kIsWeb) {
          expect((players.single.source as BytesSource).bytes, _bytes);
        }
        expect(find.text('Пауза · 0:00 / 0:09'), findsOneWidget);
        await tester.tap(button);
        await _settle(tester);
        expect(find.text('Прослушать · 0:00 / 0:09'), findsOneWidget);
        await tester.tap(button);
        await _settle(tester);
        expect(api.downloads, hasLength(1));
        players.single.states.add(PlayerState.completed);
        await _settle(tester);
        expect(players.single.disposed, isTrue);
        expect(find.text('Прослушать'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Выбор следующей записи выключает предыдущую', (tester) async {
    api.secondAudio = true;
    await open(tester);
    await tester.tap(find.byKey(const Key('wa_audio_dialog_1')));
    await _settle(tester);
    api.mime = 'audio/mpeg';
    await tester.tap(find.byKey(const Key('wa_audio_dialog_2')));
    await _settle(tester);
    expect(api.downloads, hasLength(2));
    expect(players.first.disposed, isTrue);
    expect(players.last.disposed, isFalse);
    expect(find.textContaining('Пауза'), findsOneWidget);
  });

  if (kIsWeb) {
    testWidgets('После блокировки браузером повтор не скачивает звук заново', (
      tester,
    ) async {
      await open(tester, needsGesture: true);
      await tester.tap(find.text('Прослушать'));
      await _settle(tester);
      await tester.tap(find.textContaining('Нажмите для воспроизведения'));
      await _settle(tester);
      expect(find.textContaining('Пауза'), findsOneWidget);
      expect(players, hasLength(1));
      expect(api.downloads, hasLength(1));
    });
  }

  testWidgets('Тихое обновление добавляет запись к уже видимому сообщению', (
    tester,
  ) async {
    api.archived = false;
    await open(tester);
    expect(find.text('Прослушать'), findsNothing);
    api.archived = true;
    await tester.pump(const Duration(seconds: 5));
    await _settle(tester);
    expect(find.text('Прослушать'), findsOneWidget);
    expect(api.downloads, isEmpty);
  });

  testWidgets(
    'Ошибка и повтор не скрывают расшифровку, смена организации завершает воспроизведение',
    (tester) async {
      api.status = 404;
      await open(tester);
      final button = find.byKey(const Key('wa_audio_dialog_1'));
      await tester.tap(button);
      await _settle(tester);
      expect(find.textContaining('Повторить'), findsOneWidget);
      expect(find.text('Не работает лифт'), findsOneWidget);
      expect(players, isEmpty);
      api.status = 200;
      await tester.tap(button);
      await _settle(tester);
      expect(players.single.disposed, isFalse);
      final container = ProviderScope.containerOf(
        tester.element(button),
        listen: false,
      );
      container.read(currentOrganizationProvider.notifier).set(2);
      await _settle(tester);
      expect(players.single.disposed, isTrue);
      expect(find.text('Прослушать'), findsNothing);
      expect(api.downloads, hasLength(2));
    },
  );

  testWidgets('Выход из чата отменяет загрузку аудио', (tester) async {
    api.wait = Completer<void>();
    await open(tester);
    await tester.tap(find.text('Прослушать'));
    for (var n = 0; n < 6 && api.downloads.isEmpty; n++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Загрузка записи…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    api.wait!.complete();
    await _settle(tester);
    expect(api.downloads.single.cancelToken!.isCancelled, isTrue);
    expect(players, isEmpty);
  });

  testWidgets('Нет сети — только расшифровка и отметка о доступе', (
    tester,
  ) async {
    await open(tester, offline: true);
    expect(find.text('Для прослушивания нужен интернет'), findsOneWidget);
    expect(find.text('Не работает лифт'), findsOneWidget);
    expect(api.downloads, isEmpty);
  });

  test(
    'Только свой путь, допустимый размер и звуковой MIME, отдельное превью m4a',
    () async {
      final service = WhatsappBroadcastService(dio);
      Future<Uint8List> load({
        String url = '/api/v1$_dialog$_audio',
        bool m4a = false,
        int size = 4,
      }) => service.downloadAudio(
        group: false,
        chatId: 17,
        messageId: 1,
        audio: (url: url, mime: 'audio/ogg', size: size),
        m4a: m4a,
        cancelToken: CancelToken(),
      );
      for (final url in [
        'https://outside.invalid/api/v1$_dialog$_audio',
        '/api/v1$_group$_audio',
        '/api/v1$_dialog/messages/2/audio',
        '/api/v1$_dialog$_audio?other=true',
      ]) {
        await expectLater(load(url: url), throwsFormatException);
      }
      await expectLater(
        load(size: 20 * 1024 * 1024 + 1),
        throwsFormatException,
      );
      expect(api.downloads, isEmpty);
      expect(await load(m4a: true), _bytes);
      expect(api.downloads.single.uri.query, 'audio=m4a');
      await expectLater(load(size: 7), throwsFormatException);
      api.mime = 'text/html';
      await expectLater(load(), throwsFormatException);
    },
  );
}
