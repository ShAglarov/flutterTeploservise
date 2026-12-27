import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/appeal_brief.dart';
import 'package:teploservice_flutter/widgets/incident_card.dart';
import 'package:teploservice_flutter/widgets/incident_detail/appeal_brief_button.dart';
import 'package:teploservice_flutter/widgets/incident_detail/incident_description_card.dart';

import 'incident_ai_verification_fixture.dart';

const problem = 'Лифт не работает';
const note = 'Мастер назначен';
const letter =
    'Добрый день! Прошу принять меры, потому что в нашем доме лифт останавливается между этажами и двери не открываются, хотя заявка принята ещё в прошлую пятницу. '
    'Пожилым соседям приходится подниматься пешком. Сообщите дату ремонта.';
const brief =
    'Лифт останавливается между этажами, двери не открываются. '
    'Заявка уже принята, но пожилым жильцам по-прежнему приходится идти пешком. '
    'Просят отремонтировать лифт и сообщить дату завершения работ.';
const payload = {
  'gis_summary': brief,
  'gis_topic': 'Обслуживание дома',
  'gis_brief_source': 'pulse',
  'updated_at': '2026-12-24T11:03:00.111111Z',
  'description': note,
};

IncidentResponse item({
  String? text = letter,
  String source = 'local',
  String? summary = problem,
}) => IncidentResponse(
  id: 21,
  gisAppealGuid: 'test-21',
  gisText: text,
  gisSummary: summary,
  gisBriefSource: source,
  description: note,
);

class _Repository extends Fake implements SyncRepository {
  final current = ValueNotifier(item());
  int saved = 0;
  @override
  Future<bool> applyAppealBrief(
    IncidentResponse previous,
    GeneratedAppealBrief result,
  ) async {
    saved++;
    current.value = item(summary: result.summary, source: 'pulse');
    return true;
  }
}

void main() {
  test(
    'Старые копии с разметкой и обрезки не становятся сутью или заметкой',
    () {
      for (final candidate in [
        letter,
        letter.substring(0, letter.indexOf('.') + 1),
        letter.substring(0, 155),
        '${letter.substring(0, 190)}…',
        '${letter.substring(13, 181)}...',
        letter.replaceFirst('Добрый день! Прошу', 'Просит'),
      ]) {
        final result = appealBrief(
          isAppeal: true,
          description: candidate,
          summary: candidate,
          original: '<div>${letter.replaceFirst(' ', '&nbsp;')}</div>',
          source: 'local',
        );
        expect(result.label, 'Краткая суть пока недоступна');
        expect(result.summary, isEmpty);
        expect(result.note, isEmpty);
      }
      final old = appealBrief(
        isAppeal: true,
        description: letter,
        original: '<div>$letter</div>',
      );
      expect(old.note, isEmpty);
      expect(
        appealBrief(isAppeal: true, description: note, original: letter).note,
        note,
      );
      expect(
        appealBrief(
          isAppeal: true,
          summary: problem,
          original: problem,
        ).summary,
        problem,
      );
      expect(
        appealBrief(
          isAppeal: true,
          summary: brief,
          original: letter,
          source: 'local',
        ).label,
        'Из текста обращения',
      );
      expect(
        appealBrief(
          isAppeal: true,
          summary: brief,
          original: letter,
          source: 'pending',
        ).label,
        'Pulse AI уточняет',
      );
    },
  );

  testWidgets(
    'Пока суть готовится, оригинал отдельно, ручная заметка доступна',
    (tester) async {
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IncidentDescriptionCard(
              description: note,
              original: letter,
              source: 'pending',
              summary: letter,
              onOpenOriginal: () => opened = true,
            ),
          ),
        ),
      );
      expect(find.text('Суть готовится'), findsOneWidget);
      expect(find.text(letter), findsNothing);
      expect(find.text(note), findsOneWidget);
      expect(find.byTooltip('Копировать суть обращения'), findsNothing);
      await tester.tap(find.text('Открыть исходный текст'));
      expect(opened, isTrue);
    },
  );

  testWidgets('Три предложения целиком и раздельное копирование при 320 px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add(call.arguments['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: IncidentDescriptionCard(
              original: letter,
              summary: brief,
              description: note,
              source: 'pulse',
            ),
          ),
        ),
      ),
    );
    expect(tester.widget<EditableText>(find.text(brief)).maxLines, isNull);
    await tester.tap(find.byTooltip('Копировать суть обращения'));
    await tester.tap(find.byTooltip('Копировать заметку сотрудника'));
    expect(copied, [brief, note]);
    for (final summary in [letter, brief]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: IncidentCard(
                title: 'Обращение',
                statusText: 'В работе',
                location: '',
                timestamp: '',
                isStatusActive: false,
                affectedPopulationCount: 0,
                gisAppeal: item(summary: summary),
              ),
            ),
          ),
        ),
      );
      expect(find.text(letter), findsNothing);
      expect(find.text('Заметка · $note'), findsOneWidget);
      if (summary == brief) {
        expect(tester.widget<Text>(find.text(brief)).maxLines, isNull);
      }
    }
    expect(tester.takeException(), isNull);
  });

  late Dio dio;
  late _Repository repo;
  late List<RequestOptions> requests;
  late Completer<Map<String, dynamic>> response;

  setUp(() {
    repo = _Repository();
    requests = [];
    response = Completer();
    dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            requests.add(options);
            final data = options.path.endsWith('/ai-verification')
                ? fakeGoogleFrame
                : await response.future;
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: data,
              ),
            );
          },
        ),
      );
  });

  tearDown(() {
    dio.close(force: true);
    repo.current.dispose();
  });

  Future<void> open(
    WidgetTester tester, {
    bool offline = false,
    bool read = true,
    bool update = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          syncRepositoryProvider.overrideWithValue(repo),
          currentOrganizationProvider.overrideWithBuild((_, _) => 1),
          isOfflineProvider.overrideWithValue(offline),
          permissionStateProvider.overrideWithBuild(
            (_, _) => PermissionSnapshot(
              isLoaded: true,
              permissions: {
                PermissionKey.incidentRead: read,
                PermissionKey.incidentUpdate: update,
              },
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ValueListenableBuilder<IncidentResponse>(
                valueListenable: repo.current,
                builder: (_, incident, _) => IncidentDescriptionCard(
                  description: incident.description,
                  summary: incident.gisSummary,
                  original: incident.gisText,
                  source: incident.gisBriefSource,
                  action: AppealBriefButton(incident: incident),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.tap(find.text('Сформировать с Pulse AI'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Google AI'), findsOneWidget);
    expect(requests, isEmpty);
    await tester.tap(find.text('Сформировать'));
    await pumpVerificationUntil(tester, () => requests.isNotEmpty);
  }

  for (final denied in [
    'read',
    'update',
    'text',
    'offline',
    'pending',
    'processing',
  ]) {
    testWidgets('Нет запроса без условия $denied', (tester) async {
      if (denied == 'text') repo.current.value = item(text: '  ');
      if (denied == 'pending' || denied == 'processing') {
        repo.current.value = item(source: denied);
      }
      await open(
        tester,
        offline: denied == 'offline',
        read: denied != 'read',
        update: denied != 'update',
      );
      if (denied == 'offline') {
        expect(find.textContaining('нужен интернет'), findsOneWidget);
        await tester.tap(find.text('Сформировать с Pulse AI'));
        await tester.pumpAndSettle();
      }
      expect(find.byType(AlertDialog), findsNothing);
      if (denied == 'pending' || denied == 'processing') {
        expect(find.text('Pulse AI уточняет'), findsOneWidget);
      }
      expect(
        find.text('Сформировать с Pulse AI'),
        denied == 'offline' ? findsOneWidget : findsNothing,
      );
      expect(requests, isEmpty);
    });
  }

  testWidgets('Авторазбор блокирует ручной запрос только на время обработки', (
    tester,
  ) async {
    repo.current.value = item(source: 'pending');
    await open(tester);
    for (final source in ['pending', 'processing']) {
      repo.current.value = item(source: source);
      await tester.pumpAndSettle();
      expect(find.text('Pulse AI уточняет'), findsOneWidget);
      expect(find.text(problem), findsOneWidget);
      expect(find.text('Суть готовится'), findsNothing);
      expect(find.text('Сформировать с Pulse AI'), findsNothing);
    }
    repo.current.value = item(source: 'pulse', summary: brief);
    await tester.pumpAndSettle();
    expect(find.text('Обновить с Pulse AI'), findsOneWidget);
    expect(find.text('Суть готовится'), findsNothing);
    expect(find.text('Pulse AI уточняет'), findsNothing);
    expect(find.text(brief), findsOneWidget);
    expect(requests, isEmpty);
  });

  testWidgets(
    'Ручной запрос без авторазбора, проверка Google, обновление один раз',
    (tester) async {
      await open(tester);
      await tester.tap(find.text('Сформировать с Pulse AI'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(requests, isEmpty);
      await submit(tester);
      final post = requests.single;
      expect(post.path, '/incidents/21/ai/brief');
      expect(post.method, 'POST');
      expect(post.data, isNull);
      expect(post.headers['X-AI-Wait'], 'manual');
      expect(post.headers['X-AI-Verification'], isNotEmpty);
      expect(post.headers['Cache-Control'], 'no-store');
      expect(post.extra[httpOnlyExtraKey], isTrue);
      expect(post.extra[skipAuthReplayExtraKey], isTrue);
      expect(post.extra[retrySkipExtraKey], isTrue);
      expect(post.extra[offlineBypassExtraKey], isTrue);
      expect(post.extra[offlineSkipFallbackExtraKey], isTrue);
      expect(post.extra[offlineNoStoreExtraKey], isTrue);
      expect(post.receiveTimeout, const Duration(seconds: 165));
      await tester.pump(const Duration(seconds: 1));
      await pumpVerificationUntil(
        tester,
        () => find
            .byKey(const Key('incident_ai_verification_image'))
            .evaluate()
            .isNotEmpty,
      );
      expect(requests.last.path, '/incidents/21/ai-verification');
      expect(
        requests.last.data['request_id'],
        post.headers['X-AI-Verification'],
      );
      await tester.tap(find.text('Готовим суть…'));
      expect(requests.where((r) => r.path.endsWith('/ai/brief')), hasLength(1));
      response.complete(payload);
      await pumpVerificationUntil(
        tester,
        () => find.text('Готовим суть…').evaluate().isEmpty,
      );
      await tester.pumpAndSettle();
      expect(find.text('Обновить с Pulse AI'), findsOneWidget);
      expect(find.text(brief), findsOneWidget);
      expect(repo.saved, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Ошибка в потоке оставляет старую суть без повторов', (
    tester,
  ) async {
    await open(tester);
    await submit(tester);
    response.complete({
      'ai_error_status': 503,
      'detail': 'Сервис временно выключен для этой организации.',
    });
    await pumpVerificationUntil(
      tester,
      () => find.text('Готовим суть…').evaluate().isEmpty,
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Сервис временно выключен для этой организации.'),
      findsOneWidget,
    );
    expect(find.text(problem), findsOneWidget);
    expect(requests, hasLength(1));
    expect(repo.saved, 0);
  });

  testWidgets('После смены организации результат не попадает в карточку', (
    tester,
  ) async {
    await open(tester);
    await submit(tester);
    ProviderScope.containerOf(
      tester.element(find.byType(AppealBriefButton)),
      listen: false,
    ).read(currentOrganizationProvider.notifier).set(2);
    await tester.pump();
    expect(requests.single.cancelToken!.isCancelled, isTrue);
    response.complete(payload);
    await tester.pumpAndSettle();
    expect(repo.saved, 0);
    expect(find.text(brief), findsNothing);
  });
}
