import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/finance/advances/assist_links.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/reconnect_sync.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_cache_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/sync_center_sheet.dart';

import 'offline/fake_adapter.dart';

class _Online extends ServerReachabilityNotifier {
  @override
  ServerReachability build() => ServerReachability.reachable;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Один допуск на два запроса, позднее подтверждение старого поколения бесполезно',
    () async {
      final gate = BackgroundProcessGate(
        initialMode: BackgroundProcessMode.active,
      );
      addTearDown(gate.dispose);
      final check = Completer<bool>();
      var count = 0;
      final access = QueueAuthorization(
        gate: gate,
        isCurrent: () => true,
        verified: () => true,
        refresh: () {
          count++;
          return check.future;
        },
      );
      final old = access.authorize();
      expect(access.authorize(), same(old));
      expect(count, 1);
      gate.transitionTo(BackgroundProcessMode.offline);
      expect(await access.authorize(), isFalse);
      gate.transitionTo(BackgroundProcessMode.active);
      check.complete(true);
      expect(await old, isFalse);
      expect(access.canSend, isFalse);
      expect(await access.authorize(), isTrue);
      expect(count, 2);
      gate.transitionTo(BackgroundProcessMode.transitioning);
      expect(access.canSend, isFalse);
      expect(await access.authorize(), isFalse);
      expect(count, 2);
    },
  );

  testWidgets(
    'Автопроверка в центре объясняет задержку без повторной отправки',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final repo = SyncRepository(db);
      final server = FakeAdapter();
      final gate = BackgroundProcessGate(
        initialMode: BackgroundProcessMode.active,
      );
      final checked = Completer<bool>();
      var checks = 0;
      final access = QueueAuthorization(
        gate: gate,
        isCurrent: () => true,
        verified: () => checked.isCompleted,
        refresh: () async {
          checks++;
          return checked.future;
        },
      );
      await repo.saveIncidentOffline(
        create: IncidentCreate(title: 'Ожидает проверки'),
      );
      final automatic = access.authorize(force: true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            syncRepositoryProvider.overrideWithValue(repo),
            dioProvider.overrideWithValue(fakeDio(server)),
            queueAuthorizationProvider.overrideWithValue(access),
            isOfflineProvider.overrideWithValue(false),
            outboxActorScopeProvider.overrideWithValue(
              const OutboxActorScope(organizationId: 10, userId: 7),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: SyncCenterSheet())),
        ),
      );
      await tester.pumpAndSettle();
      final pending = find.text('Проверяем профиль и права…');
      final send = find.byKey(const Key('sync_center_send_all_btn'));
      expect(pending, findsOneWidget);
      expect(tester.widget<FilledButton>(send).onPressed, isNull);
      await tester.pump(const Duration(seconds: 45));
      expect(await automatic, isFalse);
      await tester.pumpAndSettle();
      expect(pending, findsNothing);
      expect(find.textContaining('Не удалось подтвердить профиль или права'), findsOneWidget);
      expect(checks, 1);
      checked.complete(true);
      expect(await access.authorize(force: true), isTrue);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(send).onPressed, isNotNull);
      expect(find.text('Повторить проверку'), findsNothing);
      expect(checks, 2);
      expect(server.calls, isEmpty);
      expect((await repo.getPendingChanges()).single.retryCount ?? 0, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      gate.dispose();
      await db.close();
    },
  );

  testWidgets(
    'Центр объясняет остановку отправки и проверяет доступ без отправки записей',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final repo = SyncRepository(db);
      final server = FakeAdapter();
      final gate = BackgroundProcessGate(
        initialMode: BackgroundProcessMode.active,
      );
      var verified = false;
      var checks = 0;
      final access = QueueAuthorization(
        gate: gate,
        isCurrent: () => true,
        verified: () => verified,
        refresh: () async {
          checks++;
          return verified;
        },
      );
      await repo.saveIncidentOffline(
        create: IncidentCreate(title: 'Ожидает проверки'),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            syncRepositoryProvider.overrideWithValue(repo),
            dioProvider.overrideWithValue(fakeDio(server)),
            queueAuthorizationProvider.overrideWithValue(access),
            isOfflineProvider.overrideWithValue(false),
            outboxActorScopeProvider.overrideWithValue(
              const OutboxActorScope(organizationId: 10, userId: 7),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: SyncCenterSheet())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sync_center_send_all_btn')));
      await tester.pumpAndSettle();
      final warning = find.textContaining(
        'Не удалось подтвердить профиль или права',
      );
      expect(warning, findsOneWidget);
      final attempts = checks;
      expect(attempts, greaterThan(0));
      verified = true;
      final button = find.text('Повторить проверку');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(checks, attempts + 1);
      expect(access.canSend, isTrue);
      expect(warning, findsNothing);
      expect(server.calls, isEmpty);
      expect((await repo.getPendingChanges()).single.retryCount ?? 0, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      gate.dispose();
      await db.close();
    },
  );

  group('Очереди с реальной проверкой профиля и снимка', () {
    late ProviderContainer container;
    late AppDatabase db;
    late FakeAdapter server;
    late SyncRepository repo;
    late OfflineOutboxRepository outbox;
    late SyncWorker worker;
    late OutboxSyncService sender;
    late BackgroundProcessGate gate;
    late QueueAuthorization access;

    APIUserResponse profile({int id = 7, int? org = 10}) => APIUserResponse(
      id: id,
      username: 'test',
      email: 'test@test.invalid',
      createdAt: '2026-01-01',
      role: UserRole.dispatcher,
      organizationId: org,
      canEditOffline: true,
    );
    const profilePath = '/api/v1/users/me';
    const rightsPath = '/api/v1/permissions/me';
    const incidentPath = '/api/v1/incidents/';
    const chatPath = '/api/v1/incidents/75/comments/';

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'offline_legacy_server': 'other',
      });
      FlutterSecureStorage.setMockInitialValues({});
      await TenantService.setOrganization(10);
      await UserCacheService.saveUser(profile());
      db = AppDatabase.forTesting(NativeDatabase.memory());
      server = FakeAdapter();
      final dio = fakeDio(server);
      addTearDown(dio.close);
      container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          databaseProvider.overrideWithValue(db),
          dioProvider.overrideWithValue(dio),
          serverReachabilityProvider.overrideWith(_Online.new),
          isOfflineProvider.overrideWithValue(false),
          outboxActorScopeProvider.overrideWithValue(
            const OutboxActorScope(organizationId: 10, userId: 7),
          ),
        ],
      );
      await container.read(offlineIdentityProvider.notifier).activate(7);
      await container
          .read(permissionStateProvider.notifier)
          .restoreSnapshot(
            const PermissionSnapshot(
              version: 3,
              isLoaded: true,
              permissions: {'incident.create': true, PermissionKey.incidentCommentCreate: true},
            ),
          );
      gate = container.read(backgroundProcessGateProvider);
      access = container.read(queueAuthorizationProvider);
      repo = container.read(syncRepositoryProvider);
      outbox = container.read(offlineOutboxRepositoryProvider);
      worker = container.read(syncWorkerProvider);
      sender = container.read(outboxSyncServiceProvider);
      server.on('GET', profilePath, (_) => FakeReply(200, profile().toJson()));
      server.on(
        'GET',
        rightsPath,
        (_) => const FakeReply(200, {
          'version': 3,
          'permissions': {'incident.create': true, PermissionKey.incidentCommentCreate: true},
        }),
      );
      server.on(
        'POST',
        incidentPath,
        (_) => const FakeReply(201, {'id': 75, 'title': 'Проверка'}),
      );
      server.on(
        'POST',
        chatPath,
        (request) => FakeReply(200, {
          'id': 81,
          'incident_id': 75,
          'text': 'Проверка',
          'user_id': 7,
          'created_at': '2026-12-28T12:10:01Z',
          'client_message_id': request.data['client_message_id'],
        }),
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
      await UserCacheService.clear();
      await TenantService.clear();
    });

    test('403 подотчёта не блокирует отправку правки дома', () async {
      const location = '/api/v1/locations/17';
      const advances = '/api/v1/finance/advances';
      final storage = container.read(secureStorageServiceProvider);
      await storage.saveAccessToken('test-token');
      await storage.saveDeviceId('test-device');
      final events = container.read(realtimeEventBusProvider);
      final dio = container.read(dioProvider);
      dio.interceptors.add(
        AuthInterceptor(
          storage,
          events,
          container.read(deviceIdServiceProvider),
          refreshDio: dio,
          retryDio: dio,
        ),
      );
      server.on(
        'GET',
        rightsPath,
        (_) => const FakeReply(200, {
          'version': 4,
          'permissions': {
            PermissionKey.savedLocationRead: true,
            PermissionKey.savedLocationUpdate: true,
            // В снимке ещё есть доступ, но сам раздел уже отвечает 403.
            // Без права запрос меню не выполняется и отказ не проверяется.
            PermissionKey.advanceBuy: true,
          },
        }),
      );
      server.on(
        'GET',
        advances,
        (_) => const FakeReply(403, {
          'detail': 'Нет доступа к этому разделу подотчёта',
        }),
      );
      expect(await access.authorize(), isTrue);
      gate.transitionTo(BackgroundProcessMode.offline);
      final original = SavedLocationResponse(
        id: 17,
        name: 'Мира, 17',
        latitude: 42.98,
        longitude: 47.5,
        createdAt: '2026-01-01T00:00:00Z',
        updatedAt: '2026-03-01T00:00:00Z',
      );
      await repo.upsertSavedLocations([original]);
      final payload = SavedLocationUpdate(
        additionalData: const {'notes': 'Правка дома'},
      ).toJson();
      final edited = SavedLocationResponse.fromJson({
        ...original.toJson(),
        ...payload,
      });
      await repo.saveLocationEditOffline(
        local: edited,
        payload: payload,
        baseVersion: original.updatedAt,
      );
      server.on(
        'PUT',
        location,
        (_) => FakeReply(200, {
          ...edited.toJson(),
          'updated_at': '2026-03-02T00:00:00Z',
        }),
      );
      expect(await repo.getPendingChanges(), hasLength(1));
      gate.transitionTo(BackgroundProcessMode.active);
      expect(await access.authorize(force: true), isTrue);
      final notice = events.permissionNotice;
      expect(await container.read(advanceMenuProvider.future), isEmpty);
      expect(server.calls, contains('GET $advances'));
      expect(events.permissionNotice, same(notice));
      expect(access.canSend, isTrue);
      expect(
        await syncAfterReconnect(
          worker: worker,
          sender: sender,
          isCurrent: () => access.canSend,
        ),
        1,
        reason: server.calls.toString(),
      );
      expect(server.calls.where((p) => p == 'PUT $location'), hasLength(1));
      expect(await repo.getPendingChanges(), isEmpty);
    });

    test(
      'Кэш или профиль другого сотрудника и организации не открывает отправку',
      () async {
        server.on('GET', profilePath, (_) => const FakeReply.offline());
        expect(await access.authorize(), isFalse);
        expect(container.read(currentUserProvider).requireValue.id, 7);
        for (final other in [
          profile(org: null),
          profile(org: 12),
          profile(id: 8),
        ]) {
          server.on('GET', profilePath, (_) => FakeReply(200, other.toJson()));
          expect(await access.authorize(), isFalse);
        }
        server.on(
          'GET',
          profilePath,
          (_) => FakeReply(200, profile().toJson()),
        );
        expect(await access.authorize(), isTrue);
        expect(access.canSend, isTrue);
        container.read(offlineIdentityProvider.notifier).clear();
        expect(access.canSend, isFalse);
      },
    );

    test(
      'Кэш прав не разрешает даже ручной повтор. После проверки родитель уходит раньше чата',
      () async {
        final temp = await repo.saveIncidentOffline(
          create: IncidentCreate(title: 'Проверка'),
        );
        final message = await outbox.enqueue(
          organizationId: 10,
          userId: 7,
          docId: temp,
          operationType: OutboxOperationType.incidentChatMessage,
          title: 'Чат',
          endpoint: '/incidents/$temp/comments/',
          payload: {'incident_id': temp, 'text': 'Проверка'},
        );
        final success = server.routes['GET $rightsPath']!;
        server.on('GET', rightsPath, (_) => const FakeReply(503, {}));
        worker.start();
        sender.start();
        await Future.wait([worker.whenIdle, sender.whenIdle]);
        expect(await Future.wait([worker.syncNow(), sender.syncNow()]), [0, 0]);
        expect(container.read(permissionCheckProvider), PermissionCheck.failed);
        expect(container.read(permissionStateProvider).isLoaded, isTrue);
        expect(server.calls.where((path) => path.startsWith('POST')), isEmpty);
        final parent = (await repo.getPendingChanges()).single;
        expect(parent.retryCount ?? 0, 0);
        expect(parent.syncStatus, 'pending');
        final pending = (await outbox.getById(message.id))!;
        expect(pending.status, OutboxStatus.pending);
        expect(pending.retryCount, 0);
        server.on('GET', rightsPath, success);
        expect(await access.authorize(), isTrue);
        expect(
          await syncAfterReconnect(
            worker: worker,
            sender: sender,
            isCurrent: () => access.canSend,
          ),
          2,
        );
        expect(await Future.wait([sender.syncNow(), worker.syncNow()]), [0, 0]);
        expect(server.calls.where((path) => path.startsWith('POST')), [
          'POST $incidentPath',
          'POST $chatPath',
        ]);
        expect(await repo.getPendingChanges(), isEmpty);
        expect((await outbox.getById(message.id))?.status, OutboxStatus.synced);
      },
    );

    test(
      'Отзыв только права комментария при ожидании токена блокирует POST',
      () async {
        final dio = container.read(dioProvider);
        expect(await access.authorize(), isTrue);
        final rights = container.read(permissionStateProvider.notifier);
        const key = PermissionKey.incidentCommentCreate;
        rights.applyDelta({key: true}, null, 4);
        final fetchingToken = Completer<void>();
        final token = Completer<void>();
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) async {
              if (!fetchingToken.isCompleted) fetchingToken.complete();
              await token.future;
              handler.next(request);
            },
          ),
        );
        final post = guardDelivery(
          dio,
          access,
          () => dio.post('/incidents/75/comments/'),
          permission: () =>
              container.read(permissionStateProvider).hasPermission(key),
        );
        await fetchingToken.future;
        rights.applyDelta({key: false}, null, 5);
        expect(access.canSend, isTrue);
        token.complete();
        await expectLater(post, throwsA(predicate<Object>(deliveryPaused)));
        await expectLater(
          guardDelivery(
            dio,
            null,
            () => dio.post('/incidents/75/comments/'),
            permission: () => null,
          ),
          throwsA(predicate<Object>(deliveryPaused)),
        );
        expect(server.calls.where((call) => call.startsWith('POST')), isEmpty);
      },
    );

    for (final authCancel in [true, false]) {
      test(
        'Отзыв перед HTTP оставляет обе записи без новых попыток, отмена авторизацией $authCancel',
        () async {
          await repo.saveIncidentOffline(
            create: IncidentCreate(title: 'Проверка'),
          );
          final message = await outbox.enqueue(
            organizationId: 10,
            userId: 7,
            docId: 75,
            operationType: OutboxOperationType.incidentChatMessage,
            title: 'Чат',
            endpoint: '/incidents/75/comments/',
            payload: {'incident_id': 75, 'text': 'Проверка'},
          );
          var pauses = 0;
          container
              .read(dioProvider)
              .interceptors
              .add(
                InterceptorsWrapper(
                  onRequest: (request, handler) {
                    if (request.method == 'POST') {
                      pauses++;
                      gate.transitionTo(BackgroundProcessMode.offline);
                      if (authCancel) {
                        handler.reject(
                          DioException.requestCancelled(
                            requestOptions: request,
                            reason: 'Сессия изменена',
                            stackTrace: StackTrace.current,
                          ),
                        );
                        return;
                      }
                    }
                    handler.next(request);
                  },
                ),
              );
          expect(await worker.syncNow(), 0);
          gate.transitionTo(BackgroundProcessMode.active);
          expect(await sender.syncNow(), 0);
          expect(pauses, 2);
          expect(
            server.calls.where((call) => call.startsWith('POST')),
            isEmpty,
          );
          expect((await repo.getPendingChanges()).single.retryCount ?? 0, 0);
          final item = (await outbox.getById(message.id))!;
          expect(item.status, OutboxStatus.pending);
          expect(item.retryCount, 0);
        },
      );
    }

    test(
      'Потеря доступа останавливает уже запущенный проход до второй записи',
      () async {
        await repo.saveIncidentOffline(create: IncidentCreate(title: 'Первый'));
        await repo.saveIncidentOffline(create: IncidentCreate(title: 'Второй'));
        server.on('POST', incidentPath, (_) {
          gate.transitionTo(BackgroundProcessMode.transitioning);
          return const FakeReply(201, {'id': 75, 'title': 'Первый'});
        });
        expect(await worker.syncNow(), 1);
        expect(await worker.syncNow(), 0);
        expect((await repo.getPendingChanges()).single.retryCount ?? 0, 0);
        expect(
          server.calls.where((call) => call.startsWith('POST')),
          hasLength(1),
        );
      },
    );
  });
}
