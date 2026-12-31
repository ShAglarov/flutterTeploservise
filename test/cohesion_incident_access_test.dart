import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/activity_providers.dart';
import 'package:teploservice_flutter/providers/chat_providers.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/incident_identity.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/incident_chat_screen.dart';
import 'package:teploservice_flutter/screens/incident_detail_screen.dart';
import 'package:teploservice_flutter/screens/incident_list_screen.dart';
import 'package:teploservice_flutter/screens/sync_queue_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/offline_write.dart';
import 'package:teploservice_flutter/widgets/incident_detail/chat_attachment.dart';
import 'package:teploservice_flutter/widgets/incident_detail/chat_player.dart';
import 'package:teploservice_flutter/widgets/incident_detail/incident_chat_card.dart';
import 'package:teploservice_flutter/widgets/private_document_viewer.dart';
import 'package:teploservice_flutter/widgets/sync_center_sheet.dart';
import 'package:video_player/video_player.dart';

import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';

import 'offline/fake_adapter.dart';

class _Player extends Fake implements VideoPlayerController {
  final ready = Completer<void>();
  bool disposed = false;

  @override
  Future<void> initialize() => ready.future;

  @override
  Future<void> dispose() async => disposed = true;
}

class _Schedule extends Fake implements IncidentScheduleManager {}

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.incidentRead: true,
      PermissionKey.incidentCommentRead: true,
      PermissionKey.incidentCommentCreate: true,
    },
  );

  void change({
    bool read = true,
    bool chat = true,
    bool loaded = true,
    bool post = false,
    bool create = false,
  }) {
    state = PermissionSnapshot(
      isLoaded: loaded,
      permissions: {
        PermissionKey.incidentRead: read,
        PermissionKey.incidentCommentRead: chat,
        PermissionKey.incidentCommentCreate: post,
        PermissionKey.incidentCreate: create,
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late SyncRepository repo;
  late OfflineOutboxRepository queue;
  late FakeAdapter server;
  late ProviderContainer container;
  late _Rights rights;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = SyncRepository(db);
    queue = OfflineOutboxRepository(db);
    server = FakeAdapter();
    final dio = fakeDio(server);
    // These tests isolate the per-command decision from the network and
    // profile preflight covered by cohesion_queue_authorization_test.
    final gate = BackgroundProcessGate(initialMode: BackgroundProcessMode.active);
    addTearDown(gate.dispose);
    container = ProviderContainer(
      overrides: [
        queueAuthorizationProvider.overrideWithValue(QueueAuthorization(
          gate: gate,
          isCurrent: () => true,
          verified: () => true,
          refresh: () async => true,
        )),
        databaseProvider.overrideWithValue(db),
        syncRepositoryProvider.overrideWithValue(repo),
        offlineOutboxRepositoryProvider.overrideWithValue(queue),
        dioProvider.overrideWithValue(dio),
        offlineIdentityProvider.overrideWithBuild(
          (_, _) => (org: 10, user: 7, suffix: '_test', folder: 'test'),
        ),
        outboxActorScopeProvider.overrideWithValue(
          const OutboxActorScope(organizationId: 10, userId: 7),
        ),
        isOfflineProvider.overrideWithValue(true),
        effectiveConnectionStatusProvider.overrideWithValue(
          ConnectionStatus.offline,
        ),
        canEditOfflineProvider.overrideWithValue(true),
        canReadOfflineProvider.overrideWithValue(false),
        syncActivityProvider.overrideWith((_) => const Stream.empty()),
        outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
        currentUserIdProvider.overrideWithValue(7),
        currentUserProvider.overrideWithValue(const AsyncLoading()),
        usersMapProvider.overrideWithValue(const AsyncData({})),
        currentOrganizationFunctionProvider.overrideWithBuild(
          (_, _) => OrganizationFunction.uk,
        ),
        permissionStateProvider.overrideWith(_Rights.new),
        incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
        incidentActivityFeedProvider(
          88,
        ).overrideWithBuild((_, _) async => const []),
      ],
    );
    rights = container.read(permissionStateProvider.notifier) as _Rights;
    addTearDown(() async {
      container.dispose();
      dio.close();
      await db.close();
    });
  });

  test(
    'Неизвестные права откладывают обе очереди, отзыв сохраняет обе команды',
    () async {
      final text = incidentChatProvider(-55);
      final file = incidentChatProvider(88);
      container.listen(text, (_, _) {});
      container.listen(file, (_, _) {});
      final bytes = Uint8List.fromList([1, 4, 9]);
      expect(
        await container.read(text.notifier).sendComment('Текст'),
        WriteOutcome.queued,
      );
      expect(
        await container
            .read(file.notifier)
            .sendComment(
              'Акт',
              attachmentBytes: bytes,
              attachmentName: 'акт.pdf',
            ),
        WriteOutcome.queued,
      );
      final pending = (await repo.getPendingChanges()).single;
      final original = SyncRepository.decodePayload(pending);
      final row = (await queue.getUnsyncedForOrganization(
        10,
        userId: 7,
      )).single;
      final worker = container.read(syncWorkerProvider);
      final sender = container.read(outboxSyncServiceProvider);
      rights.change(loaded: false, post: true);
      expect(await worker.syncNow(), 0);
      expect(await sender.syncNow(), 0);
      expect((await repo.getPendingChanges()).single, pending);
      expect((await queue.getById(row.id))!.status, OutboxStatus.pending);
      expect((await queue.getById(row.id))!.retryCount, 0);
      await repo.resolveTemporaryId('incident', -55, 55);
      rights.change();
      expect(await worker.syncNow(), 0);
      expect(await sender.syncNow(), 0);
      expect(server.requests.where((r) => r.method == 'POST'), isEmpty);
      final failed = (await repo.getPendingChangeById(pending.id))!;
      expect(failed.syncStatus, 'failed');
      expect(failed.entityId, 55);
      expect(
        SyncRepository.decodePayload(failed),
        containsPair('text', 'Текст'),
      );
      for (final field in [
        'temp_comment_id',
        SyncRepository.idempotencyField,
      ]) {
        expect(original[field], isNotNull);
        expect(SyncRepository.decodePayload(failed)[field], original[field]);
      }
      expect(
        (await repo.watchComments(55).first).single.id,
        original['temp_comment_id'],
      );
      final held = (await queue.getById(row.id))!;
      expect(held.status, OutboxStatus.failedNeedsReview);
      expect(held.idempotencyKey, row.idempotencyKey);
      expect(OfflineOutboxRepository.decodePayload(held)['text'], 'Акт');
      expect(
        (await queue.blobs.get('chat:${row.idempotencyKey}'))?.bytes,
        bytes,
      );
      await expectLater(
        container.read(file.notifier).sendComment('Ещё'),
        throwsStateError,
      );
    },
  );

  test('Разрешение автора сессии не даёт отправить чужую команду', () async {
    await repo.addCommentOffline(
      incidentId: 55,
      text: 'Чужой текст',
      userId: 8,
      organizationId: 10,
    );
    final pending = (await repo.getPendingChanges()).single;
    final row = await queue.enqueue(
      organizationId: 10,
      userId: 7,
      docId: 55,
      operationType: OutboxOperationType.incidentChatMessage,
      title: 'Чат',
      endpoint: '/incidents/55/comments/',
      payload: {'incident_id': 55, 'text': 'Чужая реплика', 'user_id': 8},
    );
    expect(await container.read(syncWorkerProvider).syncNow(), 0);
    expect(await container.read(outboxSyncServiceProvider).syncNow(), 0);
    expect(server.requests, isEmpty);
    expect((await repo.getPendingChangeById(pending.id))!.syncStatus, 'failed');
    expect(
      (await queue.getById(row.id))!.status,
      OutboxStatus.failedNeedsReview,
    );
  });

  test(
    'Карта снимает слой и его подписку, при возврате права читает Drift',
    () async {
      await repo.upsertIncidents([IncidentResponse(id: 88, title: 'Порыв')]);
      final first = Completer<void>();
      final second = Completer<void>();
      container.listen(mapDataProvider, (_, next) {
        if (next.incidents.length == 1 && !first.isCompleted) first.complete();
        if (next.incidents.length == 2 && !second.isCompleted) {
          second.complete();
        }
      });
      await first.future;
      rights.change(chat: false);
      expect(container.read(mapDataProvider).incidents.single.id, 88);
      rights.change(read: false);
      expect(container.read(mapDataProvider).incidents, isEmpty);
      await repo.upsertIncidents([IncidentResponse(id: 89, title: 'Нет воды')]);
      expect(container.read(mapDataProvider).incidents, isEmpty);
      rights.change(chat: false);
      await second.future;
      expect(
        container.read(mapDataProvider).incidents.map((i) => i.id),
        unorderedEquals([88, 89]),
      );
    },
  );

  for (final sheet in [false, true]) {
    testWidgets(
      'Скрытие сообщений и имён файлов даже при открытом подтверждении, sheet=$sheet',
      (tester) async {
        tester.view.physicalSize = const Size(1060, 1700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final item = await queue.enqueue(
          organizationId: 10,
          userId: 7,
          docId: 88,
          operationType: OutboxOperationType.incidentChatMessage,
          title: 'Чат #88: 📎 секрет.pdf',
          endpoint: '/incidents/88/comments/with-attachment',
          payload: {
            'incident_id': 88,
            'attachment_name': 'секрет.pdf',
            '_server_conflict': {'detail': 'Не принят секрет.pdf'},
          },
        );
        await queue.markFailedNeedsReview(
          item.id,
          retryCount: 0,
          lastErrorRu: 'Ошибка секрет.pdf',
        );
        await repo.addCommentOffline(
          incidentId: 88,
          text: 'Частная реплика',
          userId: 7,
          organizationId: 10,
        );
        await repo.enqueueChange(
          entityType: 'incident',
          entityId: 88,
          actionType: 'comment',
          payload: {'text': 'Старый формат'},
        );
        final change = (await repo.getPendingChanges()).singleWhere(
          (c) => c.entityType == 'incident_comment',
        );
        await repo.updatePendingStatus(
          change.id,
          'failed',
          lastError: 'Ошибка частной реплики',
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: sheet
                  ? const Scaffold(body: SyncCenterSheet())
                  : const SyncQueueScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        Finder secret(String text) =>
            find.textContaining(text, skipOffstage: false);
        expect(secret('Частная реплика'), findsOneWidget);
        expect(secret('Старый формат'), findsOneWidget);
        expect(secret('секрет.pdf'), findsWidgets);
        await tester.tap(
          sheet
              ? find.byKey(Key('outbox_delete_${item.id}'))
              : find.byTooltip('Удалить из очереди').first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Удалить сообщение из очереди?'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: secret('секрет.pdf'),
          ),
          findsOneWidget,
        );
        rights.change(chat: false);
        await tester.pumpAndSettle();
        expect(secret('секрет.pdf'), findsNothing);
        expect(secret('Частная реплика'), findsNothing);
        expect(secret('Ошибка частной реплики'), findsNothing);
        expect(secret('Старый формат'), findsNothing);
        await tester.tap(find.text('Отмена'));
        await tester.pumpAndSettle();
        expect(find.text('Сообщение чата скрыто'), findsOneWidget);
        rights.change();
        await tester.pumpAndSettle();
        expect(secret('Частная реплика'), findsOneWidget);
        if (!sheet) {
          await tester.tap(find.byTooltip('Сравнить').first);
          await tester.pumpAndSettle();
          expect(secret('Не принят секрет.pdf'), findsOneWidget);
          rights.change(loaded: false);
          await tester.pumpAndSettle();
          expect(secret('секрет.pdf'), findsNothing);
          await tester.tap(find.text('Закрыть'));
          rights.change();
          await tester.pumpAndSettle();
          await tester.tap(find.byIcon(Icons.more_horiz_rounded).first);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Удалить из очереди'));
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: secret('Частная реплика'),
            ),
            findsOneWidget,
          );
        }
        rights.change(read: false);
        await tester.pumpAndSettle();
        expect(secret('Частная реплика'), findsNothing);
        expect(secret('секрет.pdf'), findsNothing);
        expect((await queue.getById(item.id))!.payloadJson, item.payloadJson);
        expect(
          SyncRepository.decodePayload(
            (await repo.getPendingChangeById(change.id))!,
          )['text'],
          'Частная реплика',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  }

  testWidgets(
    'Отзыв права закрывает уже открытое вложение с локальными байтами',
    (tester) async {
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=',
      );
      await queue.blobs.put(
        'chat:preview',
        bytes,
        name: 'фото.png',
        pinned: true,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 220,
                height: 160,
                child: ChatAttachment(
                  comment: IncidentComment(
                    id: -7,
                    incidentId: 88,
                    text: '',
                    createdAt: '2026-01-01',
                    attachmentName: 'фото.png',
                    attachmentContentType: 'image/png',
                    clientMessageId: 'preview',
                  ),
                  color: Colors.black,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat_attachment_-7')));
      await tester.pumpAndSettle();
      expect(find.byType(PrivateDocumentViewerScreen), findsOneWidget);
      rights.change(chat: false);
      await tester.pumpAndSettle();
      expect(
        find.byType(PrivateDocumentViewerScreen, skipOffstage: false),
        findsNothing,
      );
      expect(find.text('фото.png', skipOffstage: false), findsNothing);
      expect((await queue.blobs.get('chat:preview'))?.bytes, bytes);
    },
  );

  testWidgets(
    'Отзыв чтения завершает показ плеера, освобождает копию и запрещает экспорт',
    (tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold()),
        ),
      );
      final player = _Player();
      var released = false;
      final result = showChatPlayer(
        tester.element(find.byType(Scaffold)),
        bytes: Uint8List(3),
        name: 'audio.mp3',
        mime: 'audio/mpeg',
        video: false,
        active: () => true,
        createSource: (_, _, _) async => (
          player: player,
          release: () async {
            released = true;
          },
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Аудиосообщение'), findsOneWidget);
      rights.change(read: false);
      await tester.pumpAndSettle();
      expect(find.text('Аудиосообщение'), findsNothing);
      expect(await result, isFalse);
      expect(player.disposed, isTrue);
      expect(released, isTrue);
      player.ready.complete();
      await tester.pump();
    },
  );

  testWidgets('2.06 Карточка и полный чат переходят на 500, удаление закрывает карточку', (tester) async {
    final nav = GlobalKey<NavigatorState>();
    late int temp;
    late PendingChangeDb change;
    final rows = <int?>[];
    await tester.runAsync(() async {
      temp = await repo.saveIncidentOffline(create: IncidentCreate(title: 'Порыв'));
      change = (await repo.getPendingChanges()).single;
      container.listen(singleIncidentProvider(temp), (_, value) {
        if (value.asData == null) return;
        rows.add(value.asData!.value?.id);
      });
      container.listen(allIncidentsProvider, (_, _) {});
      container.listen(mapDataProvider, (_, _) {});
      for (final id in [temp, 500]) {
        container.listen(incidentChatProvider(id), (_, _) {});
        await container.read(incidentChatProvider(id).future);
      }
      expect((await container.read(singleIncidentProvider(temp).future))?.id, temp);
      expect((await container.read(allIncidentsProvider.future)).single.id, temp);
    });
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(navigatorKey: nav, home: const Scaffold(body: Text('Карта'))),
    ));
    Future<void> open(Widget screen) async {
      nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => screen));
      await tester.pumpAndSettle();
    }

    await open(const IncidentListScreen());
    await open(IncidentDetailScreen(incidentId: temp));
    expect(tester.widget<IncidentChatCard>(find.byType(IncidentChatCard)).incidentId, temp);
    await open(IncidentChatScreen(incidentId: temp));
    expect(find.textContaining('Инцидент #$temp'), findsOneWidget);
    await tester.runAsync(() async {
      final response = IncidentResponse(id: 500, title: 'Порыв');
      await repo.upsertIncidents([response]);
      await repo.acknowledgeIncident(change, response);
      await repo.upsertIncidents([response]);
    });
    // Alternate real Drift callbacks and fake Flutter frames. Rebuilding the
    // observed provider subscribes to a second asynchronous database query.
    Future<void> settleDatabase(bool Function() ready) async {
      for (var frame = 0; frame < 50 && !ready(); frame++) {
        // A real query here can queue behind a read whose completion is in
        // the fake frame queue. Yield to Drift without blocking the next pump.
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
    }

    await settleDatabase(() => container.read(resolvedIncidentIdProvider(temp)) == 500 &&
        rows.last == 500 &&
        find.textContaining('Инцидент #500').evaluate().isNotEmpty);
    expect(container.read(resolvedIncidentIdProvider(temp)), 500);
    expect(find.byType(IncidentChatScreen), findsOneWidget);
    expect(find.textContaining('Инцидент #500'), findsOneWidget, reason: 'rows=$rows');
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.byType(IncidentDetailScreen), findsOneWidget);
    expect(tester.widget<IncidentChatCard>(find.byType(IncidentChatCard)).incidentId, 500);
    expect(rows.last, 500);
    expect(rows, isNot(contains(null)));
    await tester.runAsync(() async {
      await repo.deleteIncident(500);
    });
    await settleDatabase(() => rows.last == null);
    expect(rows.last, isNull);
    expect(find.byType(IncidentDetailScreen), findsNothing);
    expect(find.byType(IncidentListScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Отзыв прав при открытых журнале, карточке и чате с данными Drift',
    (tester) async {
      final nav = GlobalKey<NavigatorState>();
      final chat = incidentChatProvider(88);
      final card = singleIncidentProvider(88);
      await tester.runAsync(() async {
        await repo.upsertIncidents([IncidentResponse(id: 88, title: 'Порыв')]);
        await repo.saveConfirmedComment(
          IncidentComment(
            id: 33,
            incidentId: 88,
            text: 'Заявка принята',
            userId: 3,
            createdAt: '2026-12-14T09:30:00',
          ),
        );
        container.listen(chat, (_, _) {});
        container.listen(card, (_, _) {});
        container.listen(allIncidentsProvider, (_, _) {});
        expect(
          (await container.read(chat.future)).single.text,
          'Заявка принята',
        );
        expect((await container.read(card.future))?.id, 88);
        expect(
          (await container.read(
            allIncidentsProvider.future,
          )).single.lastComment?.id,
          33,
        );
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            navigatorKey: nav,
            home: const Scaffold(body: Text('Карта')),
          ),
        ),
      );
      Future<void> open(Widget screen) async {
        nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => screen));
        await tester.pumpAndSettle();
      }

      await open(const IncidentListScreen());
      expect(find.byKey(const Key('incident_card_88')), findsOneWidget);
      expect(find.byTooltip('Создать инцидент'), findsNothing);
      rights.change(create: true);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Создать инцидент'), findsWidgets);
      final stale = tester.widget<IconButton>(find.byWidgetPredicate(
        (w) => w is IconButton && w.tooltip == 'Создать инцидент',
      ).first).onPressed!;
      rights.change();
      stale();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Создать инцидент'), findsNothing);
      expect(find.byType(IncidentListScreen), findsOneWidget);
      expect(server.requests.where((r) => r.method == 'POST'), isEmpty);
      expect(await repo.getPendingChanges(), isEmpty);
      await open(const IncidentDetailScreen(incidentId: 88));
      expect(find.byType(IncidentChatCard), findsOneWidget);
      await open(const IncidentChatScreen(incidentId: 88));
      expect(
        find.textContaining('Заявка принята', findRichText: true),
        findsWidgets,
      );
      rights.change(chat: false);
      await tester.pumpAndSettle();
      expect(
        find.byType(IncidentChatScreen, skipOffstage: false),
        findsNothing,
      );
      expect(find.byType(IncidentDetailScreen), findsOneWidget);
      expect(find.byType(IncidentChatCard), findsNothing);
      expect(
        find.textContaining(
          'Заявка принята',
          findRichText: true,
          skipOffstage: false,
        ),
        findsNothing,
      );
      await tester.runAsync(() async {
        expect(await container.read(chat.future), isEmpty);
        expect(
          (await container.read(
            allIncidentsProvider.future,
          )).single.lastComment,
          isNull,
        );
      });
      container.read(unreadCountsProvider.notifier).incrementUnread(88);
      expect(container.read(unreadCountsProvider), isEmpty);
      rights.change(read: false);
      await tester.pumpAndSettle();
      expect(
        find.byType(IncidentDetailScreen, skipOffstage: false),
        findsNothing,
      );
      expect(
        find.byType(IncidentListScreen, skipOffstage: false),
        findsNothing,
      );
      expect(find.text('Карта'), findsOneWidget);
      await tester.runAsync(() async {
        expect(await container.read(card.future), isNull);
        expect(await container.read(allIncidentsProvider.future), isEmpty);
        expect(
          (await repo.watchComments(88).first).single.text,
          'Заявка принята',
        );
      });
    },
  );
}
