import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/chat_providers.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/cashier_detail_screen.dart';
import 'package:teploservice_flutter/screens/incident_chat_screen.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/comment_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/incident_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/management_company_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/chat_resilience.dart';
import 'package:teploservice_flutter/utils/offline_write.dart';
import 'package:teploservice_flutter/widgets/connectivity_banner.dart';
import 'package:teploservice_flutter/widgets/incident_detail/incident_chat_card.dart';
import 'package:teploservice_flutter/widgets/sync_center_sheet.dart';

import 'fake_adapter.dart';

// Здесь восстанавливаем подтверждённую сессию вручную. Право отправки
// комментариев всё равно проверяется рабочим провайдером перед каждым POST.
QueueAuthorization _verifiedSession(bool Function() connected) {
  final gate = BackgroundProcessGate(initialMode: BackgroundProcessMode.active);
  addTearDown(gate.dispose);
  return QueueAuthorization(
    gate: gate, isCurrent: connected, verified: connected, refresh: () async => connected(),
  );
}

class _ChatPermissions extends PermissionStateNotifier {
  void setPosting(bool allowed) => state = state.copyWith(permissions: {
    ...state.permissions, PermissionKey.incidentCommentCreate: allowed,
  });

  void setLoaded(bool loaded) => state = state.copyWith(isLoaded: loaded);

  @override
  PermissionSnapshot build() => const PermissionSnapshot(
        isLoaded: true,
        permissions: {
          PermissionKey.incidentRead: true,
          PermissionKey.incidentCommentRead: true,
          PermissionKey.incidentCommentCreate: true,
        },
      );
}

/// Управляемый тестовый RealtimeService для проверки WS reconnect catch-up.
class _FakeRealtimeService extends RealtimeService {
  final _testReconnectCtrl = StreamController<void>.broadcast();
  int connectCalls = 0;

  _FakeRealtimeService()
      : super(SecureStorageService(), DeviceIdService(SecureStorageService()));

  @override
  Stream<void> get onReconnect => _testReconnectCtrl.stream;

  @override
  Future<void> connect() async {
    connectCalls++;
  }

  void triggerReconnect() {
    _testReconnectCtrl.add(null);
  }

  Future<void> closeTestStreams() async {
    await _testReconnectCtrl.close();
  }
}

/// Имитируем открытый экран, пропустивший сигналы об изменении таблиц.
class _SilentChatRepository extends SyncRepository {
  _SilentChatRepository(super.db);

  @override
  Stream<void> get chatChanges => const Stream.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // =========================================================================
  // 1. Офлайн-чат инцидента: текст + вложение -> outbox -> отправка 1 раз + дедуп
  // =========================================================================
  group('Resilient Incident Chat (offline outbox, attachments, drafts, WS catch-up)', () {
    late AppDatabase db;
    late SyncRepository syncRepo;
    late OfflineOutboxRepository outboxRepo;
    late Directory tempRoot;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = AppDatabase.forTesting(NativeDatabase.memory());
      syncRepo = SyncRepository(db);
      outboxRepo = OfflineOutboxRepository(db);
      tempRoot = await Directory.systemTemp.createTemp('teplo_chat_resilience_');
    });

    tearDown(() async {
      await db.close();
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('Вложения чата ограничены 20 МБ и поддерживаемыми форматами', () {
      for (final name in ['photo.heic', 'VIDEO.MP4', 'voice.wav', 'voice.ogg', 'акт.pdf']) {
        checkChatAttachment(name, 20 * 1024 * 1024);
      }
      expect(() => checkChatAttachment('video.mp4', 20 * 1024 * 1024 + 1), throwsFormatException);
      expect(() => checkChatAttachment('voice.wav', 0), throwsFormatException);
      expect(() => checkChatAttachment('photo.jpg.exe', 42), throwsFormatException);
    });

    for (final (name, mime) in [
      ('котёл.jpg', 'image/jpeg'), ('лифт.mp4', 'video/mp4'),
      ('voice.wav', 'audio/wav'), ('наряд.pdf', 'application/pdf'),
    ]) {
      test('Вложение $name из памяти хранится до подтверждения и уходит с тем же ключом', () async {
        final adapter = FakeAdapter();
        final dio = fakeDio(adapter);
        final realtime = _FakeRealtimeService();
        addTearDown(realtime.closeTestStreams);
        const actor = OutboxActorScope(organizationId: 10, userId: 7);
        var online = false;
        final container = ProviderContainer(overrides: [
          queueAuthorizationProvider.overrideWithValue(_verifiedSession(() => online)),
          offlineIdentityProvider.overrideWithBuild(
            (_, _) => (org: 10, user: 7, suffix: '_test', folder: 'test'),
          ),
          databaseProvider.overrideWithValue(db),
          dioProvider.overrideWithValue(dio),
          realtimeServiceProvider.overrideWithValue(realtime),
          isOfflineProvider.overrideWithValue(true),
          effectiveConnectionStatusProvider.overrideWithValue(ConnectionStatus.offline),
          canEditOfflineProvider.overrideWithValue(true),
          permissionStateProvider.overrideWith(_ChatPermissions.new),
          outboxActorScopeProvider.overrideWithValue(actor),
          currentUserIdProvider.overrideWithValue(7),
        ]);
        addTearDown(container.dispose);
        final sub = container.listen(incidentChatProvider(77), (_, _) {});
        addTearDown(sub.close);
        final bytes = Uint8List.fromList([1, 2, 3, 4]);
        final sent = await container.read(incidentChatProvider(77).notifier)
            .sendComment('Котельная', attachmentBytes: bytes, attachmentName: name);
        expect(sent, WriteOutcome.queued);
        final row = (await outboxRepo.getUnsyncedForOrganization(10,userId:7)).single;
        final key = 'chat:${row.idempotencyKey}';
        expect((await outboxRepo.blobs.get(key))?.bytes, bytes);
        adapter.on('POST','/api/v1/incidents/77/comments/with-attachment', (req) {
          final form = req.data as FormData;
          expect(form.files.single.value.filename, name);
          expect(form.files.single.value.length, bytes.length);
          expect(req.headers['Idempotency-Key'], row.idempotencyKey);
          return FakeReply(201, {
            'id': 903, 'incident_id':77, 'text':'Котельная', 'user_id':7,
            'created_at':'2026-11-24T12:00:00Z', 'client_message_id':row.idempotencyKey,
            'attachment_url':'/api/v1/incidents/77/comments/903/attachment',
            'attachment_name':name, 'attachment_content_type':mime,
          });
        });
        final service = container.read(outboxSyncServiceProvider);
        final rights = container.read(permissionStateProvider.notifier) as _ChatPermissions;
        expect(await service.syncNow(), 0);
        online = true;
        rights.setLoaded(false);
        expect(await service.syncNow(), 0);
        expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);
        expect((await outboxRepo.blobs.get(key))?.bytes, bytes);
        rights.setLoaded(true);
        expect(await service.syncNow(), 1);
        expect(await outboxRepo.blobs.get(key), isNull);
        expect(await service.syncNow(), 0);
      });
    }

    test('текст и вложение без сети: постоянная копия, outbox, отправка 1 раз, дедуп и удаление копии',
        () async {
      final sourceFile = File('${tempRoot.path}/camera_tmp_photo.jpg');
      await sourceFile.writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
      final permDir = Directory('${tempRoot.path}/permanent_chat');

      final adapter = FakeAdapter();
      final sentKeys = <String>[];
      var textPosts = 0;
      var attachmentPosts = 0;

      adapter.on('GET', '/api/v1/incidents/77/comments/', (_) => const FakeReply(200, []));
      adapter.on('POST', '/api/v1/incidents/77/comments/', (req) {
        textPosts++;
        final key = req.headers['Idempotency-Key']?.toString() ?? '';
        sentKeys.add(key);
        final body = req.data as Map;
        return FakeReply(200, {
          'id': 901,
          'incident_id': 77,
          'text': body['text'],
          'client_message_id': body['client_message_id'],
          'user_id': 7,
          'sender_name': 'Иванов',
          'created_at': '2026-11-24T12:00:00Z',
        });
      });
      adapter.on('POST', '/api/v1/incidents/77/comments/with-attachment', (req) {
        attachmentPosts++;
        final key = req.headers['Idempotency-Key']?.toString() ?? '';
        sentKeys.add(key);
        final fd = req.data as FormData;
        String textVal = '';
        String? clientId;
        for (final f in fd.fields) {
          if (f.key == 'text') textVal = f.value;
          if (f.key == 'client_message_id') clientId = f.value;
        }
        return FakeReply(200, {
          'id': 902,
          'incident_id': 77,
          'text': textVal.isEmpty ? '📎 leak.jpg' : textVal,
          'client_message_id': clientId,
          'attachment_url': '/api/v1/incidents/77/comments/902/attachment',
          'attachment_name': 'leak.jpg',
          'attachment_size': 7,
          'attachment_content_type': 'image/jpeg',
          'user_id': 7,
          'sender_name': 'Иванов',
          'created_at': '2026-11-24T12:01:00Z',
        });
      });

      final dio = fakeDio(adapter);
      final fakeRealtime = _FakeRealtimeService();
      addTearDown(fakeRealtime.closeTestStreams);

      var online = false;
      final container = ProviderContainer(
        overrides: [
          queueAuthorizationProvider.overrideWithValue(_verifiedSession(() => online)),
          offlineIdentityProvider.overrideWithBuild(
            (_, _) => (org: 10, user: 7, suffix: '_test', folder: 'test'),
          ),
          databaseProvider.overrideWithValue(db),
          dioProvider.overrideWithValue(dio),
          realtimeServiceProvider.overrideWithValue(fakeRealtime),
          isOfflineProvider.overrideWithValue(true),
          effectiveConnectionStatusProvider.overrideWithValue(ConnectionStatus.offline),
          canEditOfflineProvider.overrideWithValue(true),
          permissionStateProvider.overrideWith(_ChatPermissions.new),
          outboxActorScopeProvider.overrideWithValue(
            const OutboxActorScope(organizationId: 10, userId: 7),
          ),
          currentUserIdProvider.overrideWithValue(7),
        ],
      );
      addTearDown(container.dispose);

      // Подписываемся на стрим чата
      final emissions = <List<IncidentComment>>[];
      final sub = container.listen(incidentChatProvider(77), (_, next) {
        if (next.hasValue) emissions.add(next.value!);
      }, fireImmediately: true);
      addTearDown(sub.close);

      final notifier = container.read(incidentChatProvider(77).notifier);

      // 1. Отправляем текст без сети
      final out1 = await notifier.sendComment('Перекрыли стояк');
      expect(out1, WriteOutcome.queued);

      // 2. Отправляем фото + подпись без сети
      final out2 = await notifier.sendComment(
        'Фото трубы',
        attachmentPath: sourceFile.path,
        attachmentName: 'leak.jpg',
        permanentAttachmentsDir: permDir,
      );
      expect(out2, WriteOutcome.queued);

      // Даже если исходный временный файл камеры удалила ОС — наша постоянная копия жива!
      await sourceFile.delete();

      final queued = await outboxRepo.getUnsyncedForOrganization(10, userId: 7);
      expect(queued, hasLength(2));
      final permCopyPath =
          OfflineOutboxRepository.decodePayload(queued[1])['local_file_path'] as String;
      expect(await File(permCopyPath).exists(), isTrue);

      // Проверяем Optimistic UI: оба сообщения видны со статусом pending (🕒)
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(emissions.last, hasLength(2));
      expect(emissions.last.every((m) => m.isPendingLocal), isTrue);
      expect(emissions.last[1].attachmentName, 'leak.jpg');

      // 3. Связь вернулась → OutboxSyncService отправляет обе записи ровно 1 раз
      online = true;
      final syncService = container.read(outboxSyncServiceProvider);
      final synced = await syncService.syncNow();
      expect(synced, 2);
      expect(textPosts, 1);
      expect(attachmentPosts, 1);
      expect(sentKeys[0], queued[0].idempotencyKey);
      expect(sentKeys[1], queued[1].idempotencyKey);

      // Локальная постоянная копия вложения удалена после успешной доставки
      expect(await File(permCopyPath).exists(), isFalse);

      // В Drift ровно 2 серверных комментария, без дублей, без pending-пузырей!
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final finalMsgs = emissions.last;
      expect(finalMsgs, hasLength(2));
      expect(finalMsgs.map((m) => m.id).toList(), [901, 902]);
      expect(finalMsgs.every((m) => !m.isPendingLocal), isTrue);
      expect(finalMsgs.any((m) => m.isFailedLocal || m.canCorrectLocalText), isFalse);
      expect(finalMsgs[1].attachmentUrl, '/api/v1/incidents/77/comments/902/attachment');
      // Ручное чтение и переход pending → syncing не меняют вид ленты.
      final snapshots = emissions.map((messages) =>
          messages.map((m) => (m.id, m.isPendingLocal, m.isFailedLocal)).toList()).toList();
      for (var i = 1; i < snapshots.length; i++) {
        expect(snapshots[i], isNot(equals(snapshots[i - 1])));
      }
    });

    test('Подтверждённое сообщение остаётся в очереди до записи ответа в SQLite', () async {
      final row = await outboxRepo.enqueue(
        organizationId: 10, userId: 7, docId: 88,
        operationType: OutboxOperationType.incidentChatMessage,
        title: 'Чат', endpoint: '/incidents/88/comments/',
        payload: {'incident_id': 88, 'text': 'Аууу'},
      );
      final adapter = FakeAdapter();
      adapter.on('POST', '/api/v1/incidents/88/comments/', (req) => FakeReply(200, {
        'id': 8, 'incident_id': 88, 'text': 'Аууу', 'user_id': 7,
        'created_at': '2026-12-28T12:10:01Z',
        'client_message_id': req.data['client_message_id'],
      }));
      final sender = OutboxSyncService(
        commentAccess: (user, org) => user == 7 && org == 10,
        repository: outboxRepo,
        dio: fakeDio(adapter),
        actorScope: () => const OutboxActorScope(organizationId: 10, userId: 7),
        isServerUnreachable: () => false,
        syncRepository: syncRepo,
      );
      addTearDown(sender.dispose);
      await db.customStatement(
        "CREATE TRIGGER reject_comment BEFORE INSERT ON incident_comments BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      );
      expect(await sender.syncNow(), 0);
      expect((await outboxRepo.getById(row.id))!.status, OutboxStatus.pending);
      expect(await syncRepo.watchComments(88).first, isEmpty);
      await db.customStatement('DROP TRIGGER reject_comment');
      expect(await sender.syncNow(), 1);
      expect((await outboxRepo.getById(row.id))!.status, OutboxStatus.synced);
      expect((await syncRepo.watchComments(88).first).single.id, 8);
      expect(adapter.requests, hasLength(2));
      for (final request in adapter.requests) {
        expect(request.headers['Idempotency-Key'], row.idempotencyKey);
        expect(request.data['client_message_id'], row.idempotencyKey);
      }
    });

    for (final silent in [false, true]) {
      test('Чат без эха WebSocket показывает пять отправок поверх семи старых, пропуск сигналов = $silent', () async {
        if (silent) syncRepo = _SilentChatRepository(db);
        const actor = OutboxActorScope(organizationId: 10, userId: 7);
        final old = List.generate(7, (i) => IncidentComment(
          id: i + 1, incidentId: 88, text: 'Строка $i',
          createdAt: '2026-12-28T12:01:0${i}Z', userId: 7,
        ));
        await syncRepo.upsertComments(88, old);
        await syncRepo.saveChatSyncedAt(88, DateTime.now());
        final adapter = FakeAdapter();
        const path = '/api/v1/incidents/88/comments/';
        var posted = 0;
        adapter.on('GET', path, (_) => const FakeReply(200, []));
        adapter.on('POST', path, (req) => FakeReply(200, {
          'id': 8 + posted++, 'incident_id': 88, 'text': req.data['text'],
          'user_id': 7, 'client_message_id': req.data['client_message_id'],
          'created_at': '2026-12-28T12:10:0${posted}Z',
        }));
        final dio = fakeDio(adapter);
        final realtime = _FakeRealtimeService();
        addTearDown(realtime.closeTestStreams);
        final container = ProviderContainer.test(overrides: [
          queueAuthorizationProvider.overrideWithValue(_verifiedSession(() => true)),
          offlineIdentityProvider.overrideWithBuild(
            (_, _) => (org: 10, user: 7, suffix: '_test', folder: 'test'),
          ),
          databaseProvider.overrideWithValue(db),
          syncRepositoryProvider.overrideWithValue(syncRepo),
          dioProvider.overrideWithValue(dio),
          realtimeServiceProvider.overrideWithValue(realtime),
          isOfflineProvider.overrideWithValue(false),
          effectiveConnectionStatusProvider.overrideWithValue(ConnectionStatus.online),
          canEditOfflineProvider.overrideWithValue(true),
          permissionStateProvider.overrideWith(_ChatPermissions.new),
          outboxActorScopeProvider.overrideWithValue(actor),
          currentUserIdProvider.overrideWithValue(7),
        ]);
        final chat = incidentChatProvider(88);
        final seen = <int>[];
        final card = container.listen(chat, (_, next) {
          if (next.hasValue) seen.add(next.requireValue.length);
        });
        final sender = container.read(outboxSyncServiceProvider);
        expect(await container.read(chat.future), hasLength(7));
        final notifier = container.read(chat.notifier);
        final oldVersion = syncRepo.snapshotVersion('incident_comment');
        for (var i = 0; i < 5; i++) {
          if (i == 3) {
            container.listen(chat, (_, _) {});
            card.pause();
          }
          await notifier.sendComment('Аууу');
          expect(await sender.syncNow(), 1);
          await pumpEventQueue();
          final visible = container.read(chat).requireValue;
          expect(visible.map((row) => row.id), List.generate(i + 8, (j) => j + 1));
          expect(visible.last.text, 'Аууу');
          expect(visible.last.isPendingLocal, isFalse);
        }
        card.resume();
        await pumpEventQueue();
        expect(posted, 5);
        expect(seen.last, 12);
        expect(seen, orderedEquals([...seen]..sort()));
        // Ответ на GET, начатый до отправки, не должен убрать новые сообщения.
        final installed = await syncRepo.applySnapshotIfCurrent(
          'incident_comment', oldVersion, () => syncRepo.replaceChatHistory(88, old),
        );
        expect(installed, isFalse);
        expect(await syncRepo.watchComments(88).first, hasLength(12));
        // Превью уже знает id=12, но внутри кэша пропущен комментарий.
        final all = await syncRepo.watchComments(88).first;
        await syncRepo.deleteComment(9);
        adapter.on('GET', path, (req) => FakeReply(200, [
          for (final row in all) row.toJson(),
        ]));
        expect(await notifier.catchUp(forceFull: true), 12);
        await pumpEventQueue();
        expect(adapter.requests.last.queryParameters.containsKey('after_id'), isFalse);
        expect(container.read(chat).requireValue, hasLength(12));
        expect(await syncRepo.watchComments(88).first, hasLength(12));
      });
    }

    test('Первая история догружается после POST, следующий POST не скрывает пропущенный ответ', () async {
      IncidentComment message(int id) => IncidentComment(
        id: id, incidentId: 88, text: 'Строка $id', createdAt: '2026-12-28T12:01:00Z',
      );
      final realtime = _FakeRealtimeService();
      addTearDown(realtime.closeTestStreams);
      final cursors = <int?>[];
      final ready = Completer<void>();
      final dio = fakeDio(FakeAdapter());
      dio.interceptors.add(InterceptorsWrapper(onRequest: (req, handler) async {
        if (req.path != '/incidents/88/comments/') return handler.next(req);
        cursors.add(req.queryParameters['after_id'] as int?);
        if (cursors.length == 1) {
          await syncRepo.saveConfirmedComment(message(2));
        }
        handler.resolve(Response(requestOptions: req, statusCode: 200, data: [
          if (cursors.length <= 2) message(1).toJson(),
          if (cursors.length == 2) message(2).toJson(),
          if (cursors.length > 2) ...[message(3).toJson(), message(4).toJson()],
        ]));
      }));
      final container = ProviderContainer.test(overrides: [
        permissionStateProvider.overrideWith(_ChatPermissions.new),
        databaseProvider.overrideWithValue(db),
        syncRepositoryProvider.overrideWithValue(syncRepo),
        dioProvider.overrideWithValue(dio),
        realtimeServiceProvider.overrideWithValue(realtime),
        isOfflineProvider.overrideWithValue(false),
        effectiveConnectionStatusProvider.overrideWithValue(ConnectionStatus.online),
        outboxActorScopeProvider.overrideWithValue(
          const OutboxActorScope(organizationId: 10, userId: 7),
        ),
      ]);
      final chat = incidentChatProvider(88);
      container.listen(chat, (_, next) {
        if (!ready.isCompleted && next.value?.length == 2) ready.complete();
      });
      await ready.future.timeout(const Duration(seconds: 5));
      expect(cursors, [null, null]);
      await syncRepo.saveConfirmedComment(message(4));
      expect(await syncRepo.chatHistoryCursor(88), 2);
      final before = {
        for (final scope in ['incident', 'incident_comment']) scope: syncRepo.snapshotVersion(scope),
      };
      expect(await container.read(chat.notifier).catchUp(), 2);
      expect(cursors, [null, null, 2]);
      expect(await syncRepo.chatHistoryCursor(88), 4);
      for (final version in before.entries) {
        expect(await syncRepo.applySnapshotIfCurrent(
          version.key, version.value, () => syncRepo.replaceChatHistory(88, [message(1)]),
        ), isFalse);
      }
      expect((await syncRepo.watchComments(88).first).map((c) => c.id), [1, 2, 3, 4]);
      await syncRepo.deleteIncident(88);
      expect(await syncRepo.getChatSyncedAt(88), isNull);
      expect(await syncRepo.chatHistoryCursor(88), isNull);
    });

    test('Комментарий к офлайн-инциденту не пропадает при сбое замены временного ID', () async {
      IncidentComment message(int id) => IncidentComment(
        id: id, incidentId: 88, userId: 7, text: 'Комментарий', createdAt: '2026-12-28T12:01:00Z',
      );
      await syncRepo.upsertComments(88, [message(-1)]);
      final version = syncRepo.snapshotVersion('incident_comment:88');
      await db.customStatement(
        "CREATE TRIGGER reject_reply BEFORE INSERT ON incident_comments BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      );
      await expectLater(syncRepo.replaceOfflineComment(-1, message(8)), throwsA(anything));
      expect((await syncRepo.watchComments(88).first).single.id, -1);
      expect(await syncRepo.localCommentAuthor(-1), 7);
      await db.customStatement('DROP TRIGGER reject_reply');
      await syncRepo.replaceOfflineComment(-1, message(8));
      expect((await syncRepo.watchComments(88).first).single.id, 8);
      expect(syncRepo.snapshotVersion('incident_comment:88'), greaterThan(version));
    });

    test('При появлении очереди строки с одинаковым временем не переставляются', () async {
      final row = await outboxRepo.enqueue(
        organizationId: 10, userId: 7, docId: 88,
        operationType: OutboxOperationType.incidentChatMessage,
        title: 'Чат', endpoint: '/incidents/88/comments/',
        payload: {'incident_id': 88, 'text': 'Следующее сообщение'},
      );
      final comments = List.generate(34, (i) => IncidentComment(
        id: i + 1, incidentId: 88, text: 'Строка $i',
        createdAt: row.clientCreatedAt.subtract(const Duration(minutes: 1)).toIso8601String(),
      ));
      final merged = IncidentChat.mergeServerAndOutboxComments(
        incidentId: 88, serverComments: comments, pendingOutbox: [row],
      );
      expect(merged.map((c) => c.id), [...comments.map((c) => c.id), -row.id]);
    });

    test('Две отправки подряд сохраняют порядок при отстающих часах телефона', () async {
      final time = DateTime.utc(2026, 12, 28, 12);
      Future<OfflineOutboxDb> queue(String text, int seconds) => outboxRepo.enqueue(
        organizationId: 10, userId: 7, docId: 88,
        operationType: OutboxOperationType.incidentChatMessage,
        title: 'Чат', endpoint: '/incidents/88/comments/',
        payload: {'incident_id': 88, 'text': text},
        clientCreatedAt: time.add(Duration(seconds: seconds)),
      );
      IncidentComment sent(int id, String text, int seconds, [OfflineOutboxDb? local]) =>
          IncidentComment(
            id: id, incidentId: 88, text: text, userId: 7,
            createdAt: time.add(Duration(seconds: seconds)).toIso8601String(),
            clientMessageId: local?.idempotencyKey,
          );
      final failed = await queue('Ошибка', -30);
      await outboxRepo.markFailedNeedsReview(failed.id, retryCount: 1, lastErrorRu: 'Ошибка');
      final delayed = await queue('Повтор', -20);
      await outboxRepo.markPendingRetry(delayed.id, retryCount: 1, lastErrorRu: 'Нет сети');
      final first = await queue('А', 0);
      final second = await queue('Б', 0);
      await outboxRepo.markSyncing(first.id);
      final pending = await outboxRepo.activeChatItems(
        organizationId: 10, userId: 7, incidentId: 88,
      ).get();
      final comments = [sent(1, 'Начало', -60), sent(2, 'До отправки', 1)];
      void check() {
        final rows = IncidentChat.mergeServerAndOutboxComments(
          incidentId: 88, serverComments: comments, pendingOutbox: pending,
        );
        expect(rows.map((c) => c.text), ['Начало', 'Ошибка', 'Повтор', 'До отправки', 'А', 'Б']);
      }
      check();
      comments.add(sent(3, 'А', 2, first));
      check();
      comments.add(sent(4, 'Б', 3, second));
      check();
    });

    test('Подтверждение без client_message_id сохраняет ключ, чужой ключ отклоняется', () async {
      final adapter = FakeAdapter();
      final sender = OutboxSyncService(
        commentAccess: (user, org) => user == 7 && org == 10,
        repository: outboxRepo, dio: fakeDio(adapter), syncRepository: syncRepo,
        actorScope: () => const OutboxActorScope(organizationId: 10, userId: 7),
        isServerUnreachable: () => false,
      );
      addTearDown(sender.dispose);
      for (var id = 1; id <= 3; id++) {
        final row = await outboxRepo.enqueue(
          organizationId: 10, userId: 7, docId: 88,
          operationType: OutboxOperationType.incidentChatMessage,
          title: 'Чат', endpoint: '/incidents/88/comments/',
          payload: {'incident_id': 88, 'text': 'Аууу'},
        );
        adapter.on('POST', '/api/v1/incidents/88/comments/', (_) => FakeReply(200, {
          'id': id, 'incident_id': 88, 'user_id': 7, 'text': 'Аууу',
          'created_at': '2026-12-28T12:10:01Z',
          if (id == 2) 'client_message_id': null,
          if (id == 3) 'client_message_id': 'other',
        }));
        final accepted = id != 3;
        expect(await sender.syncNow(), accepted ? 1 : 0);
        final saved = await syncRepo.commentsForIncident(88).get();
        if (accepted) {
          expect(saved.last.clientMessageId, row.idempotencyKey);
        } else {
          expect(saved, hasLength(2));
          expect((await outboxRepo.getById(row.id))!.status, isNot(OutboxStatus.synced));
        }
        // Между чтением очереди и истории успело прийти подтверждение.
        final merged = IncidentChat.mergeServerAndOutboxComments(
          incidentId: 88, serverComments: saved, pendingOutbox: [row],
        );
        expect(merged, hasLength(id));
        expect(merged.last.isPendingLocal, !accepted);
      }
    });

    test('реконнект WebSocket подтягивает пропущенные сообщения через GET ?after_id=maxId',
        () async {
      await syncRepo.upsertComments(88, [
        IncidentComment(
          id: 10,
          incidentId: 88,
          text: 'До обрыва',
          createdAt: '2026-11-24T10:00:00Z',
          userId: 1,
        ),
      ]);

      // Полная история ранее открытого чата уже была получена. Одна
      // запись last_comment из списка инцидентов не образует такой курсор.
      await syncRepo.saveChatSyncedAt(88, DateTime.utc(2026, 11, 24, 10));
      final adapter = FakeAdapter();
      final capturedAfterIds = <dynamic>[];
      adapter.on('GET', '/api/v1/incidents/88/comments/', (req) {
        capturedAfterIds.add(req.queryParameters['after_id']);
        if (req.queryParameters['after_id'] == 10) {
          return const FakeReply(200, [
            {
              'id': 11,
              'incident_id': 88,
              'text': 'Пропущенное сообщение коллеги',
              'created_at': '2026-11-24T10:02:00Z',
              'user_id': 2,
              'sender_name': 'Мастер',
            },
          ]);
        }
        return const FakeReply(200, []);
      });

      final fakeRealtime = _FakeRealtimeService();
      addTearDown(fakeRealtime.closeTestStreams);

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          dioProvider.overrideWithValue(fakeDio(adapter)),
          realtimeServiceProvider.overrideWithValue(fakeRealtime),
          permissionStateProvider.overrideWith(_ChatPermissions.new),
          isOfflineProvider.overrideWithValue(false),
          effectiveConnectionStatusProvider.overrideWithValue(ConnectionStatus.online),
          outboxActorScopeProvider.overrideWithValue(
            const OutboxActorScope(organizationId: 10, userId: 7),
          ),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(incidentChatProvider(88), (_, _) {}, fireImmediately: true);
      addTearDown(sub.close);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Имитируем возврат WebSocket после обрыва
      fakeRealtime.triggerReconnect();
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(capturedAfterIds, contains(10));
      final stored = await syncRepo.watchComments(88).first;
      expect(stored.map((c) => c.id), [10, 11]);
      expect(stored.last.text, 'Пропущенное сообщение коллеги');
    });

    ProviderContainer chatSession(FakeAdapter server) {
      final rt = _FakeRealtimeService();
      addTearDown(rt.closeTestStreams);
      return ProviderContainer.test(overrides: [
        queueAuthorizationProvider.overrideWithValue(_verifiedSession(() => true)),
        offlineIdentityProvider.overrideWithBuild(
          (_, _) => (org: 10, user: 7, suffix: '_test', folder: 'test'),
        ),
        databaseProvider.overrideWithValue(db),
        syncRepositoryProvider.overrideWithValue(syncRepo),
        dioProvider.overrideWithValue(fakeDio(server)),
        realtimeServiceProvider.overrideWithValue(rt),
        isOfflineProvider.overrideWithValue(true),
        effectiveConnectionStatusProvider.overrideWithValue(ConnectionStatus.offline),
        outboxActorScopeProvider.overrideWithValue(
          const OutboxActorScope(organizationId: 10, userId: 7),
        ),
        currentUserIdProvider.overrideWithValue(7),
        canEditOfflineProvider.overrideWithValue(true),
        permissionStateProvider.overrideWith(_ChatPermissions.new),
      ]);
    }

    testWidgets('Текст временного инцидента после 422 меняет статус в обоих чатах и центре', (tester) async {
      final server = FakeAdapter();
      var attempts = 0;
      server.on('POST', '/api/v1/incidents/55/comments/', (request) {
        attempts++;
        return attempts == 1
            ? const FakeReply(422, {'detail': 'Отклонено'})
            : const FakeReply(201, {
                'id': 77, 'incident_id': 55, 'text': 'Уточнение',
                'user_id': 7, 'created_at': '2026-12-29T10:00:00Z',
              });
      });
      final container = chatSession(server);
      Future<void> open(Widget child) async {
        await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: MaterialApp(home: Scaffold(body: child)),
        ));
        await tester.pumpAndSettle();
      }
      try {
        final temporary = incidentChatProvider(-55);
        container.listen(temporary, (_, _) {});
        expect(await container.read(temporary.notifier).sendComment('Уточнение'), WriteOutcome.queued);
        final original = (await syncRepo.getPendingChanges()).single;
        final key = SyncRepository.decodePayload(original)[SyncRepository.idempotencyField];
        await syncRepo.resolveTemporaryId('incident', -55, 55);
        final chat = incidentChatProvider(55);
        container.listen(chat, (_, _) {});
        await open(const IncidentChatScreen(incidentId: 55));
        expect(find.byKey(const Key('chat_pending_clock_icon')), findsOneWidget);
        int? submitted;
        unawaited(container.read(syncWorkerProvider).syncNow().then((n) { submitted = n; }));
        await tester.pumpAndSettle();
        expect(attempts, 1);
        expect(submitted, 0);
        await tester.pumpAndSettle();
        expect((await syncRepo.getPendingChangeById(original.id))!.syncStatus, 'failed');
        final refused = container.read(chat).requireValue.single;
        expect(refused.clientMessageId, key);
        expect(refused.canCorrectLocalText, isTrue);
        expect(find.text('Исправить'), findsOneWidget);
        expect(find.byKey(const Key('chat_pending_clock_icon')), findsNothing);
        expect(find.byKey(const Key('chat_failed_error_icon')), findsOneWidget);
        expect(find.text('Повторить'), findsOneWidget);
        await open(const SyncCenterSheet());
        expect(find.text('Сервер отклонил'), findsOneWidget);
        expect(find.text('Уточнение'), findsOneWidget);
        await open(const SingleChildScrollView(child: IncidentChatCard(incidentId: 55)));
        expect(find.text('Уточнение'), findsOneWidget);
        expect(find.text('Повторить'), findsOneWidget);
        expect(find.byKey(const Key('chat_card_failed_error_icon')), findsOneWidget);
        expect(find.text('Исправить'), findsOneWidget);
        await tester.ensureVisible(find.text('Повторить'));
        await tester.tap(find.text('Повторить'));
        await tester.pumpAndSettle();
        expect(attempts, 2);
        expect(server.requests.where((r) => r.path.contains('/comments/'))
            .map((r) => r.headers['Idempotency-Key']), [key, key]);
        expect(await outboxRepo.getUnsyncedForOrganization(10, userId: 7), isEmpty);
        expect((await syncRepo.commentsForIncident(55).get()).single.id, 77);
        expect((await syncRepo.commentsForIncident(55).get()).single.clientMessageId, key);
        expect(find.text('Исправить'), findsNothing);
        expect(find.text('Повторить'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      } finally {
        container.dispose();
        await tester.pump(Duration.zero);
      }
    });

    testWidgets('Вложение без эха сервера заменяет ожидание одной репликой в каждом чате', (tester) async {
      final server = FakeAdapter();
      server.on('POST', '/api/v1/incidents/55/comments/with-attachment', (request) {
        return FakeReply(201, {
          'id': 87, 'incident_id': 55, 'text': 'Акт осмотра',
          'user_id': 7, 'created_at': '2026-12-29T10:00:00Z',
          'client_message_id': request.headers['Idempotency-Key'],
          'attachment_url': '/api/v1/incidents/55/comments/87/attachment',
          'attachment_name': 'акт.pdf', 'attachment_content_type': 'application/pdf',
        });
      });
      final container = chatSession(server);
      try {
        final temporary = incidentChatProvider(-55);
        container.listen(temporary, (_, _) {});
        await container.read(temporary.notifier).sendComment(
          'Акт осмотра',
          attachmentBytes: Uint8List.fromList([1, 2, 3]),
          attachmentName: 'акт.pdf',
        );
        final original = (await outboxRepo.getUnsyncedForOrganization(10, userId: 7)).single;
        expect(original.docId, -55);
        await syncRepo.resolveTemporaryId('incident', -55, 55);
        final mapped = (await outboxRepo.getById(original.id))!;
        expect(mapped.docId, 55);
        expect(mapped.idempotencyKey, original.idempotencyKey);
        expect(OfflineOutboxRepository.decodePayload(mapped)['incident_id'], 55);
        expect(await syncRepo.getPendingChanges(), isEmpty);
        final chat = incidentChatProvider(55);
        container.listen(chat, (_, _) {});
        await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: Row(children: [
            Expanded(child: IncidentChatScreen(incidentId: 55)),
            Expanded(child: SingleChildScrollView(child: IncidentChatCard(incidentId: 55))),
          ]))),
        ));
        await tester.pumpAndSettle();
        for (final view in [IncidentChatScreen, IncidentChatCard]) {
          expect(find.descendant(of: find.byType(view), matching: find.text('Акт осмотра')), findsOneWidget);
        }
        expect(find.byKey(const Key('chat_pending_clock_icon')), findsNWidgets(2));
        int? submitted;
        unawaited(container.read(outboxSyncServiceProvider).syncNow().then((n) { submitted = n; }));
        await tester.pumpAndSettle();
        expect(server.requests.where((r) => r.method == 'POST' && r.path.endsWith('with-attachment')),
            hasLength(1));
        expect(submitted, 1);
        expect(server.requests.singleWhere((r) => r.path.endsWith('with-attachment'))
            .headers['Idempotency-Key'], original.idempotencyKey);
        await tester.pumpAndSettle();
        expect(container.read(chat).requireValue.single.id, 87);
        expect((await syncRepo.commentsForIncident(55).get()).single.id, 87);
        for (final view in [IncidentChatScreen, IncidentChatCard]) {
          expect(find.descendant(of: find.byType(view), matching: find.text('Акт осмотра')), findsOneWidget);
        }
        expect(find.byKey(const Key('chat_pending_clock_icon')), findsNothing);
        expect(await outboxRepo.getUnsyncedForOrganization(10, userId: 7), isEmpty);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        container.dispose();
        await tester.pump(Duration.zero);
      }
    });

    test('Удаление и повтор учитывают очередь, автора, инцидент и отзыв права', () async {
      final server = FakeAdapter();
      final container = chatSession(server);
      await syncRepo.addCommentOffline(incidentId: 55, text: 'Текст', userId: 7, organizationId: 10);
      final change = (await syncRepo.getPendingChanges()).single;
      final temp = SyncRepository.decodePayload(change)['temp_comment_id'] as int;
      await syncRepo.updatePendingStatus(change.id, 'failed');
      final outbox = await outboxRepo.enqueue(
        organizationId: 10, userId: 7, docId: 55,
        operationType: OutboxOperationType.incidentChatMessage,
        title: 'Другой текст', endpoint: '/incidents/55/comments/',
        payload: {'incident_id': 55, 'text': 'Другой текст', 'user_id': 7},
      );
      expect(change.id, outbox.id);
      await outboxRepo.markFailedNeedsReview(outbox.id, retryCount: 1, lastErrorRu: 'Ошибка');
      final chat = incidentChatProvider(55);
      container.listen(chat, (_, _) {});
      final notifier = container.read(chat.notifier);
      final failed = (await container.read(chat.future)).singleWhere((c) => c.id == temp);
      expect(failed.localPendingChangeId, change.id);
      expect(failed.canCorrectLocalText, isFalse);
      expect(failed.localOutboxId, isNull);
      final wrongChat = incidentChatProvider(56);
      container.listen(wrongChat, (_, _) {});
      await expectLater(container.read(wrongChat.notifier).retryPendingMessage(outbox.id), throwsStateError);
      await container.read(wrongChat.notifier).deleteComment(temp, pendingChangeId: change.id);
      expect(await syncRepo.getPendingChangeById(change.id), isNotNull);
      final rights = container.read(permissionStateProvider.notifier) as _ChatPermissions;
      rights.setPosting(false);
      await expectLater(notifier.retryLocalMessage(failed), throwsStateError);
      await expectLater(notifier.deleteComment(temp, pendingChangeId: change.id), throwsStateError);
      await expectLater(notifier.retryPendingMessage(outbox.id), throwsStateError);
      await expectLater(notifier.deletePendingMessage(outbox.id), throwsStateError);
      rights.setPosting(true);
      await syncRepo.updatePendingStatus(change.id, 'syncing');
      await notifier.deleteComment(temp, pendingChangeId: change.id);
      expect((await syncRepo.watchComments(55).first).single.id, temp);
      await syncRepo.updatePendingStatus(change.id, 'failed');
      await notifier.deleteComment(temp, pendingChangeId: change.id);
      expect(await syncRepo.getPendingChangeById(change.id), isNull);
      expect(await syncRepo.watchComments(55).first, isEmpty);
      expect((await outboxRepo.getById(outbox.id))?.status, OutboxStatus.failedNeedsReview);
      await notifier.deletePendingMessage(outbox.id);
      expect(await outboxRepo.getById(outbox.id), isNull);
      await syncRepo.addCommentOffline(incidentId: 55, text: 'Чужой', userId: 8, organizationId: 10);
      final foreign = (await syncRepo.getPendingChanges()).single;
      final another = SyncRepository.decodePayload(foreign)['temp_comment_id'] as int;
      await expectLater(notifier.deleteComment(another, pendingChangeId: foreign.id), throwsStateError);
      expect(await syncRepo.getPendingChangeById(foreign.id), isNotNull);
      expect(server.requests.where((r) => r.method == 'POST' && r.path.contains('/comments/')), isEmpty);
    });

    test('ChatDraftStorage сохраняет и очищает черновик по (orgId, incidentId)', () async {
      await ChatDraftStorage.save(organizationId: 10, incidentId: 55, text: 'Недописанный текст');
      expect(
        await ChatDraftStorage.load(organizationId: 10, incidentId: 55),
        'Недописанный текст',
      );
      // Другая организация не видит чужой черновик
      expect(await ChatDraftStorage.load(organizationId: 20, incidentId: 55), '');

      await ChatDraftStorage.clear(organizationId: 10, incidentId: 55);
      expect(await ChatDraftStorage.load(organizationId: 10, incidentId: 55), '');
    });

    testWidgets('IncidentChatScreen показывает 🕒 для pending и ❗ + Повторить/Удалить для failed',
        (tester) async {
      await outboxRepo.enqueue(
        organizationId: 10,
        userId: 7,
        idempotencyKey: 'chat-ui-pending-1',
        operationType: OutboxOperationType.incidentChatMessage,
        title: 'Чат #55: Ждёт связи',
        endpoint: '/incidents/55/comments/',
        payload: {'incident_id': 55, 'text': 'Ждёт связи', 'user_id': 7},
        docId: 55,
      );
      final failedRow = await outboxRepo.enqueue(
        organizationId: 10,
        userId: 7,
        idempotencyKey: 'chat-ui-failed-2',
        operationType: OutboxOperationType.incidentChatMessage,
        title: 'Чат #55: Битый файл',
        endpoint: '/incidents/55/comments/',
        payload: {'incident_id': 55, 'text': 'Битый файл', 'user_id': 7},
        docId: 55,
      );
      await outboxRepo.markFailedNeedsReview(
        failedRow.id,
        retryCount: 1,
        lastErrorRu: 'Недопустимый формат файла',
      );

      final adapter = FakeAdapter();
      adapter.on('GET', '/api/v1/incidents/55/comments/', (_) => const FakeReply.offline());
      final fakeRealtime = _FakeRealtimeService();
      addTearDown(fakeRealtime.closeTestStreams);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            dioProvider.overrideWithValue(fakeDio(adapter)),
            realtimeServiceProvider.overrideWithValue(fakeRealtime),
            isOfflineProvider.overrideWithValue(true),
            effectiveConnectionStatusProvider.overrideWithValue(ConnectionStatus.offline),
            outboxActorScopeProvider.overrideWithValue(
              const OutboxActorScope(organizationId: 10, userId: 7),
            ),
            currentUserIdProvider.overrideWithValue(7),
            permissionStateProvider.overrideWith(_ChatPermissions.new),
          ],
          child: const MaterialApp(home: IncidentChatScreen(incidentId: 55)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ждёт связи'), findsOneWidget);
      expect(find.byKey(const Key('chat_pending_clock_icon')), findsOneWidget);
      expect(find.text('Битый файл'), findsOneWidget);
      expect(find.byKey(const Key('chat_failed_error_icon')), findsOneWidget);
      expect(find.byKey(Key('chat_retry_${failedRow.id}')), findsOneWidget);
      expect(find.byKey(Key('chat_delete_${failedRow.id}')), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });
  });

  // =========================================================================
  // 2. Единый счётчик и SyncCenterSheet (касса + чат + старое догоняющее сохранение)
  // =========================================================================
  group('Unified Sync: ConnectivityBanner + SyncCenterSheet + SyncWorker Idempotency-Key', () {
    late AppDatabase db;
    late SyncRepository syncRepo;
    late OfflineOutboxRepository outboxRepo;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      syncRepo = SyncRepository(db);
      outboxRepo = OfflineOutboxRepository(db);
    });

    tearDown(() => db.close());

    test('SyncWorker передаёт стабильный Idempotency-Key на PUT и DELETE', () async {
      await syncRepo.enqueueChange(
        entityType: 'incident',
        entityId: 15,
        actionType: 'update',
        payload: {'title': 'Обновлённый инцидент'},
      );
      await syncRepo.enqueueChange(
        entityType: 'incident',
        entityId: 16,
        baseVersion: '2027-01-01T10:00:00.123456Z',
        actionType: 'delete',
        payload: const {},
      );

      final adapter = FakeAdapter();
      final capturedKeys = <String, String?>{};
      adapter.on('PUT', '/api/v1/incidents/15', (req) {
        capturedKeys['PUT'] = req.headers['Idempotency-Key']?.toString();
        return const FakeReply(200, {'id': 15, 'title': 'Обновлённый инцидент'});
      });
      adapter.on('DELETE', '/api/v1/incidents/16', (req) {
        expect(req.headers['If-Unmodified-Since'], '2027-01-01T10:00:00.123456Z');
        capturedKeys['DELETE'] = req.headers['Idempotency-Key']?.toString();
        return const FakeReply(204, null);
      });

      final dio = fakeDio(adapter);
      final worker = SyncWorker(
        repository: syncRepo,
        incidentService: IncidentService(dio, syncRepo, DeviceIdService(SecureStorageService())),
        boilerHouseService: BoilerHouseService(dio, syncRepo),
        locationService: LocationService(dio, syncRepo),
        mcService: ManagementCompanyService(dio),
        commentService: CommentService(dio),
        cacheStore: OfflineCacheStore(db),
        dio: dio,
        isServerUnreachable: () => false,
      );

      final sent = await worker.syncNow();
      expect(sent, 2);
      expect(adapter.requests.where((r) => ['PUT','DELETE'].contains(r.method))
          .every((r) => r.headers['X-Offline-Write'] == '1'), isTrue);
      expect(capturedKeys['PUT'], isNotNull);
      expect(capturedKeys['PUT']!.isNotEmpty, isTrue);
      expect(capturedKeys['DELETE'], isNotNull);
      expect(capturedKeys['DELETE']!.isNotEmpty, isTrue);
    });

    testWidgets('Отправка чата онлайн не сдвигает экран, повтор и ошибка видны',
        (tester) async {
      final activity = StreamController<OutboxSyncActivity>.broadcast();
      addTearDown(activity.close);
      final heights = <double>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            outboxActorScopeProvider.overrideWithValue(
              const OutboxActorScope(organizationId: 10, userId: 7),
            ),
            effectiveConnectionStatusProvider.overrideWithValue(ConnectionStatus.online),
            isOfflineProvider.overrideWithValue(false),
            syncActivityProvider.overrideWith((_) => const Stream<SyncActivity>.empty()),
            outboxSyncActivityProvider.overrideWith((_) => activity.stream),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: ConnectivityBanner(
                  includeTopPadding: true,
                  onHeightChanged: heights.add,
                ),
              ),
            ),
          ),
        ),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ConnectivityBanner)),
        listen: false,
      );

      Future<OfflineOutboxDb> enqueueChat() => outboxRepo.enqueue(
            organizationId: 10,
            userId: 7,
            operationType: OutboxOperationType.incidentChatMessage,
            title: 'Чат #12',
            endpoint: '/incidents/12/comments/',
            payload: {'incident_id': 12, 'text': 'В работе'},
            docId: 12,
          );

      Future<void> expectQuiet({int pending = 0, int syncing = 0}) async {
        await tester.pumpAndSettle();
        final summary = container.read(outboxSummaryProvider).requireValue;
        expect(summary.pending, pending);
        expect(summary.syncing, syncing);
        expect(heights, everyElement(0.0));
        expect(find.textContaining('Связь восстановлена'), findsNothing);
      }

      await expectQuiet();
      // События сервиса и снимки Drift приходят в разном порядке.
      const start = OutboxSyncActivity(isSyncing: true);
      const done = OutboxSyncActivity(lastSyncedCount: 1);
      for (final serviceFirst in [true, false]) {
        if (serviceFirst) {
          activity.add(start);
          await expectQuiet();
        }
        final message = await enqueueChat();
        await expectQuiet(pending: 1);
        await outboxRepo.markSyncing(message.id);
        await expectQuiet(syncing: 1);
        activity.add(serviceFirst ? done : start);
        await expectQuiet(syncing: 1);
        await outboxRepo.markSynced(message.id);
        await expectQuiet();
        if (!serviceFirst) {
          activity.add(done);
          await expectQuiet();
        }
      }

      final retry = await enqueueChat();
      await expectQuiet(pending: 1);
      await outboxRepo.markPendingRetry(
        retry.id,
        retryCount: 0,
        lastErrorRu: 'Сервер временно недоступен',
      );
      await tester.pumpAndSettle();
      expect(find.text('Ожидают отправки: 1'), findsOneWidget);
      expect(heights.last, greaterThan(0));
      await outboxRepo.markFailedNeedsReview(
        retry.id,
        retryCount: 1,
        lastErrorRu: 'Сервер отклонил сообщение',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('banner_failed_chip')), findsOneWidget);
      expect(find.text('Ошибка отправки: 1'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });

    testWidgets('ConnectivityBanner и SyncCenterSheet суммируют кассу + чат + pending_changes',
        (tester) async {
      tester.view.physicalSize = const Size(900, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // 1) Касса (offline_outbox)
      await outboxRepo.enqueue(
        organizationId: 10,
        userId: 7,
        idempotencyKey: 'tx-unified-cash-1',
        operationType: OutboxOperationType.cashierPayment,
        title: 'Оплата · 1 200 ₽ · л/с 555',
        endpoint: '/payment-documents/5/pay',
        payload: {'paid_heating': 1200.0},
        docId: 5,
        amount: 1200.0,
      );
      // 2) Чат (offline_outbox)
      await outboxRepo.enqueue(
        organizationId: 10,
        userId: 7,
        idempotencyKey: 'tx-unified-chat-2',
        operationType: OutboxOperationType.incidentChatMessage,
        title: 'Чат #12: Выехали на объект',
        endpoint: '/incidents/12/comments/',
        payload: {'incident_id': 12, 'text': 'Выехали на объект'},
        docId: 12,
      );
      // 3) Старая очередь «догоняющее сохранение» (pending_changes)
      await syncRepo.enqueueChange(
        entityType: 'incident',
        entityId: 12,
        actionType: 'update',
        payload: {'title': 'Правка аварии №12'},
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            outboxActorScopeProvider.overrideWithValue(
              const OutboxActorScope(organizationId: 10, userId: 7),
            ),
            canEditOfflineProvider.overrideWithValue(true),
            permissionStateProvider.overrideWith(_ChatPermissions.new),
            effectiveConnectionStatusProvider.overrideWithValue(ConnectionStatus.offline),
            isOfflineProvider.overrideWithValue(true),
            syncActivityProvider.overrideWith(
              (_) => const Stream<SyncActivity>.empty(),
            ),
            outboxSyncActivityProvider.overrideWith(
              (_) => const Stream<OutboxSyncActivity>.empty(),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  ConnectivityBanner(),
                  Expanded(child: SizedBox()),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // В баннере единый счётчик: 1 касса + 1 чат + 1 правка = 3!
      expect(find.text('В очереди: 3'), findsOneWidget);

      // Клик по чипу открывает единый SyncCenterSheet со ВСЕМИ 3 записями
      await tester.tap(find.byKey(const Key('banner_queue_chip')));
      await tester.pumpAndSettle();

      expect(find.byType(SyncCenterSheet), findsOneWidget);
      expect(find.text('В очереди: 3 · касса 1200 ₽'), findsOneWidget);
      expect(find.text('Оплата · 1 200 ₽ · л/с 555'), findsOneWidget);
      expect(find.text('Чат #12: Выехали на объект'), findsOneWidget);
      expect(find.text('Правка аварии №12'), findsOneWidget);
      expect(find.byKey(const Key('sync_center_send_all_btn')), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });
  });

  // =========================================================================
  // 3. Касса: оптимистичный остаток долга + локальная отмена pending-платежа
  // =========================================================================
  group('Cashier Optimistic Debt & Local Cancel of Pending Outbox Payment', () {
    late AppDatabase db;
    late OfflineOutboxRepository outboxRepo;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      outboxRepo = OfflineOutboxRepository(db);
    });

    tearDown(() => db.close());

    testWidgets('показывает остаток с пометкой очереди и отменяет pending локально без /undo',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final pendingOp = await outboxRepo.enqueue(
        organizationId: 10,
        userId: 7,
        idempotencyKey: 'tx-cancel-local-001',
        operationType: OutboxOperationType.cashierPayment,
        title: 'Оплата · 1 500 ₽ · л/с 12345',
        endpoint: '/payment-documents/42/pay',
        payload: {'paid_heating': 1500.0},
        docId: 42,
        amount: 1500.0,
        accountNumber: '12345',
      );

      final adapter = FakeAdapter();
      adapter.on('GET', '/api/v1/payment-documents/42/details', (_) => const FakeReply(200, {
            'id': 42,
            'account_id': 100,
            'fio': 'Петров Пётр',
            'account_number': '12345',
            'address': 'ул. Ленина, д. 1, кв. 5',
            'period_date': '2026-11-01',
            'services': [
              {
                'key': 'heating',
                'label': 'Отопление',
                'debt_start': 2000.0,
                'charged': 0.0,
                'paid': 0.0,
                'recalc': 0.0,
                'debt_end': 2000.0,
              }
            ],
            'totals': {
              'debt_start': 2000.0,
              'charged': 0.0,
              'paid': 0.0,
              'recalc': 0.0,
              'debt_end': 2000.0,
            },
            'period_history': [],
            'ledger': [],
          }));
      adapter.on('GET', '/api/v1/import/xls-details/100', (_) => const FakeReply(200, []));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            offlineCacheStoreProvider.overrideWithValue(OfflineCacheStore(db, organizationId: 10)),
            dioProvider.overrideWithValue(fakeDio(adapter)),
            outboxActorScopeProvider.overrideWithValue(
              const OutboxActorScope(organizationId: 10, userId: 7),
            ),
            permissionStateProvider.overrideWithBuild(
              (_, _) => const PermissionSnapshot(isLoaded: true, permissions: {PermissionKey.accountRead: true}),
            ),
            outboxSyncActivityProvider.overrideWith(
              (_) => const Stream<OutboxSyncActivity>.empty(),
            ),
          ],
          child: const MaterialApp(home: CashierDetailScreen(docId: 42)),
        ),
      );
      await tester.pumpAndSettle();

      // Остаток долга визуально уменьшен: 2000 - 1500 = 500 ₽ + явная пометка!
      expect(find.byKey(const Key('cashier_debt_badge_amount')), findsOneWidget);
      expect(
        (tester.widget<Text>(find.byKey(const Key('cashier_debt_badge_amount')))).data,
        '500\u00A0₽',
      );
      expect(find.byKey(const Key('cashier_debt_pending_note')), findsOneWidget);
      expect(
        (tester.widget<Text>(find.byKey(const Key('cashier_debt_pending_note')))).data,
        '(с учётом 1\u00A0500\u00A0₽ в очереди отправки)',
      );

      // Нажимаем «Отменить» на карточке pending-платежа → локальное удаление БЕЗ /undo!
      await tester.tap(find.byKey(Key('cancel_pending_outbox_${pendingOp.id}')));
      await tester.pumpAndSettle();
      final confirm = find.byKey(const Key('confirm_cancel_local_outbox_btn'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
      await tester.tap(confirm);
      await tester.pumpAndSettle();

      // Очередь пуста, долг вернулся к 2000 ₽, и ни одного POST /undo не ушло!
      expect(await outboxRepo.getUnsyncedForOrganization(10, userId: 7), isEmpty);
      expect(adapter.calls.where((c) => c.contains('undo')), isEmpty);
      expect(
        (tester.widget<Text>(find.byKey(const Key('cashier_debt_badge_amount')))).data,
        '2\u00A0000\u00A0₽',
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });
  });
}
