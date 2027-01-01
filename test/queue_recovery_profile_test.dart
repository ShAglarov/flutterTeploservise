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
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/sync_queue_screen.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/offline_auth_vault_service.dart';
import 'package:teploservice_flutter/services/offline_cache_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/reconnect_sync.dart';
import 'package:teploservice_flutter/services/request_priority.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_cache_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';

import 'offline/fake_adapter.dart';

class _Online extends ServerReachabilityNotifier {
  @override
  ServerReachability build() => ServerReachability.reachable;
}

class _NoSocket extends UsersNotifier {
  @override
  UsersState build() => const UsersState(isLoading: false);
}

const _profile = '/api/v1/users/me';
const _permissions = '/api/v1/permissions/me';
const _house = '/api/v1/locations/17';
const _payment = '/api/v1/payment-documents/42/pay';
const _grants = {
  PermissionKey.savedLocationRead: true,
  PermissionKey.savedLocationUpdate: true,
  PermissionKey.accountRead: true,
  PermissionKey.accountCreate: true,
  'heating_network.read': false,
  'heating_network.write': false,
};

class _HoldCache extends PermissionService {
  _HoldCache(super.dio);
  Completer<void>? active;
  @override
  Future<void> saveToCache(PermissionSnapshot snapshot) async {
    final cache = active;
    if (cache != null) await cache.future;
    await super.saveToCache(snapshot);
  }
}

enum _DuringClaim { refresh, reconnect, twice, busy, lazyProfile, deniedProfile }

class _ClaimRace extends OfflineOutboxRepository {
  _ClaimRace(this.q, this.scenario) : super(q.db);

  final _Queues q;
  final _DuringClaim scenario;
  final _warmZone = Zone.current;
  int attempts = 0;
  int claims = 0;

  @override
  Future<T> transaction<T>(Future<T> Function() body) async {
    attempts++;
    if (scenario == _DuringClaim.busy ||
        (scenario != _DuringClaim.twice && attempts > 1) ||
        attempts > 2) {
      return super.transaction(body);
    }
    final release = q.holdFirst(_profile);
    if (scenario == _DuringClaim.lazyProfile || scenario == _DuringClaim.deniedProfile) {
      if (scenario == _DuringClaim.deniedProfile) {
        q.server.on('GET', _profile, (_) => const FakeReply(403));
      }
      // Статус пришёл перед захватом. До перепроверки доступа ни один
      // слушатель не потребовал новый профиль. Ответ приходит после COMMIT.
      await q.db.customStatement("DELETE FROM sync_metadata WHERE sync_key = 'offline_owner'");
      try {
        return await super.transaction(() {
          _warmZone.run(() => q.container.invalidate(currentUserProvider));
          return body();
        });
      } finally {
        release.complete();
        final result = _warmZone.run(() => q.container.read(currentUserProvider.future));
        if (scenario == _DuringClaim.deniedProfile) {
          await expectLater(result, throwsA(isA<DioException>()));
        } else {
          await result;
        }
      }
    }
    // Прогрев работает независимо от зоны guardDelivery кассовой записи.
    final profile = _warmZone.run(
      () => q.container.refresh(currentUserProvider.future),
    );
    try {
      return await super.transaction(body);
    } finally {
      // Во время проверки внутри транзакции доступ закрыт. К моменту,
      // когда вызывающий код получает результат, профиль уже подтверждён.
      release.complete();
      await profile;
    }
  }

  @override
  Future<bool> claim(int id) async {
    claims++;
    if (scenario == _DuringClaim.busy && attempts == 1) return false;
    return super.claim(id);
  }
}

class _Queues {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final server = FakeAdapter();
  final storage = <String, String>{};
  late final dio = fakeDio(server);
  late ProviderContainer container;
  bool offline = false;
  final profile = APIUserResponse(
    id: 7,
    username: 'operator',
    email: 'test@test.invalid',
    createdAt: '2026-01-01',
    role: UserRole.dispatcher,
    organizationId: 10,
    canEditOffline: true,
  );
  final original = SavedLocationResponse(
    id: 17,
    name: 'Учебный дом 17',
    latitude: 42,
    longitude: 47,
    createdAt: '2026-01-01T00:00:00Z',
    updatedAt: '2026-10-10T00:00:00Z',
  );
  BackgroundProcessGate get gate =>
      container.read(backgroundProcessGateProvider);
  SyncWorker get worker => container.read(syncWorkerProvider);
  OutboxSyncService get sender => container.read(outboxSyncServiceProvider);
  QueueAuthorization get access => container.read(queueAuthorizationProvider);
  SyncRepository get repo => container.read(syncRepositoryProvider);
  OfflineOutboxRepository get outbox =>
      container.read(offlineOutboxRepositoryProvider);
  int calls(String path) =>
      server.requests.where((r) => r.uri.path == path).length;

  Future<void> start() async {
    SharedPreferences.setMockInitialValues({'offline_legacy_server': 'other'});
    FlutterSecureStorage.setMockInitialValues({});
    await TenantService.setOrganization(10);
    await UserCacheService.saveUser(profile);
    server.on('GET', _profile, (_) => FakeReply(200, profile.toJson()));
    server.on(
      'GET',
      _permissions,
      (_) => const FakeReply(200, {'version': 3, 'permissions': _grants}),
    );
    server.on(
      'PUT',
      _house,
      (r) => FakeReply(200, {
        ...original.toJson(),
        'name': r.data['name'],
        'updated_at': '2027-01-01T00:00:00Z',
      }),
    );
    server.on('POST', _payment, (_) => const FakeReply(200, {'id': 42}));
    await openSession();
    await repo.upsertSavedLocations([original]);
    await repo.saveLocationEditOffline(
      local: SavedLocationResponse.fromJson({
        ...original.toJson(),
        'name': 'Правка дома 17',
      }),
      payload: {'name': 'Правка дома 17'},
      baseVersion: original.updatedAt,
    );
    await outbox.enqueue(
      organizationId: 10,
      userId: 7,
      docId: 42,
      operationType: OutboxOperationType.cashierPayment,
      title: 'Учебный платёж',
      amount: 100,
      endpoint: '/payment-documents/42/pay',
      payload: {'paid_heating': 100},
      idempotencyKey: 'training-payment',
    );
  }

  Future<void> openSession({PermissionService? permissions}) async {
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        databaseProvider.overrideWithValue(db),
        if (permissions != null)
          permissionServiceProvider.overrideWithValue(permissions),
        offlineAuthVaultProvider.overrideWith(
          (_) => OfflineAuthVaultService(
            read: (key) async => storage[key],
            write: (key, value) async => storage[key] = value,
            delete: (key) async => storage.remove(key),
          ),
        ),
        dioProvider.overrideWithValue(dio),
        serverReachabilityProvider.overrideWith(_Online.new),
        isOfflineProvider.overrideWith((_) => offline),
        canReadOfflineProvider.overrideWithValue(false),
        usersWithPresenceProvider.overrideWith(_NoSocket.new),
      ],
    );
    await container.read(offlineIdentityProvider.notifier).activate(7);
    await container
        .read(permissionStateProvider.notifier)
        .restoreSnapshot(
          const PermissionSnapshot(
            version: 3,
            isLoaded: true,
            permissions: _grants,
          ),
        );
    await container.read(currentUserProvider.future);
    expect(container.read(outboxActorScopeProvider).userId, profile.id);
    expect(container.read(canEditOfflineProvider), isTrue);
    server.requests.clear();
  }

  void network(bool connected) {
    offline = !connected;
    container.invalidate(isOfflineProvider);
    gate.transitionTo(
      connected ? BackgroundProcessMode.active : BackgroundProcessMode.offline,
    );
  }

  // The fake transport has delivered a successful response but its processing
  // is outstanding. A new request must not depend on the released response.
  Completer<void> holdFirst(String path) {
    final blocked = Completer<void>();
    var first = true;
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (r, handler) async {
          if (first && r.requestOptions.uri.path == path) {
            first = false;
            await blocked.future;
          }
          handler.next(r);
        },
      ),
    );
    return blocked;
  }

  void startWorkers() {
    worker.start();
    sender.start();
  }

  Future<void> showQueue(WidgetTester t) async {
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SyncQueueScreen()),
      ),
    );
    await _tick(t);
  }

  Future<void> reconnect() async {
    final version = gate.generation;
    if (!await access.authorizeRecovery()) return;
    await syncAfterReconnect(
      worker: worker,
      sender: sender,
      isCurrent: () => gate.isGenerationCurrent(version),
      authorization: access,
    );
  }

  void expectOnce() {
    expect(calls(_house), 1);
    expect(calls(_payment), 1);
    final put = server.requests.singleWhere((r) => r.uri.path == _house);
    expect(put.data['name'], 'Правка дома 17');
    expect(put.headers['If-Unmodified-Since'], original.updatedAt);
    expect(put.headers['Idempotency-Key'], isNotEmpty);
    final pay = server.requests.singleWhere((r) => r.uri.path == _payment);
    expect(pay.headers['Idempotency-Key'], 'training-payment');
    expect(container.read(currentProfileConfirmedProvider), isTrue);
    expect(container.read(permissionCheckProvider), PermissionCheck.confirmed);
  }

  Future<void> dispose() async {
    container.dispose();
    dio.close();
    await db.close();
    await UserCacheService.clear();
    await TenantService.clear();
  }
}

Future<void> _tick(WidgetTester t) async {
  // Drift and the profile cache are opened in setUp, outside FakeAsync.
  for (var i = 0; i < 25; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Queues q;
  setUp(() async {
    q = _Queues();
    await q.start();
  });
  tearDown(() => q.dispose());

  // В памяти лежит локальная правка дома и платёж в другой очереди.
  // Сервер отказал только в правке. Карта должна показать принятую
  // версию, а исходная команда должна остаться доступной для проверки.
  void refuseHouse(int code) {
    q.server.on(
      'PUT',
      _house,
      (_) => FakeReply(code, {'detail': 'Нет доступа к правке'}),
    );
    q.server.on('GET', _house, (_) => FakeReply(200, q.original.toJson()));
  }

  Future<String?> localHouse() async =>
      (await q.db.select(q.db.savedLocations).getSingle()).name;

  int houseReads() => q.server.requests
      .where((r) => r.method == 'GET' && r.uri.path == _house)
      .length;

  for (final code in [400, 403, 422]) {
    testWidgets(
      'Отказ в правке дома $code возвращает адрес, оплата проходит один раз',
      (t) async {
        refuseHouse(code);
        q.network(false);
        q.network(true);
        var done = false;
        q.reconnect().then((_) => done = true);
        await _tick(t);
        expect(done, isTrue);
        expect(q.calls(_payment), 1);
        expect(houseReads(), 1);
        await t.runAsync(() async {
          final failed = await q.db.select(q.db.pendingChanges).getSingle();
          expect(failed.syncStatus, 'failed');
          expect(
            SyncRepository.decodePayload(failed)['name'],
            'Правка дома 17',
          );
          expect(await localHouse(), q.original.name);
          expect(await q.repo.cancelPendingChange(failed), isTrue);
          expect(await localHouse(), q.original.name);
          expect(await q.db.select(q.db.pendingChanges).get(), isEmpty);
        });
        q.reconnect().ignore();
        await _tick(t);
        expect(q.calls(_house), 2);
        expect(q.calls(_payment), 1);
      },
    );
  }

  for (final read in [true, false]) {
    testWidgets(
      'После 403 очередь ждёт свежих прав перед чтением дома · чтение=$read',
      (t) async {
        refuseHouse(403);
        q.network(false);
        q.network(true);
        final permissions = q.container.read(permissionStateProvider.notifier);
        final hold = Completer<void>();
        // Как в AuthNotifier, проверку запускает подписчик шины, вне
        // контекста доставки PUT. На время проверки доставка закрыта.
        final bus = q.container.read(realtimeEventBusProvider);
        final events = bus.appEvents.listen((event) {
          if (event == AppEvent.permissionsStale) {
            permissions.verifyAfterDenial(bus.permissionNotice).ignore();
          }
        });
        addTearDown(events.cancel);
        var fired = false;
        q.dio.interceptors.add(
          InterceptorsWrapper(
            onError: (error, h) {
              if (error.requestOptions.uri.path == _house &&
                  error.requestOptions.method == 'PUT') {
                fired = true;
                q.server.on(
                  'GET',
                  _permissions,
                  (_) => FakeReply(200, {
                    'version': 4,
                    'permissions': {
                      ..._grants,
                      PermissionKey.savedLocationRead: read,
                      PermissionKey.savedLocationUpdate: false,
                    },
                  }),
                );
                bus.fireAppEvent(AppEvent.permissionsStale);
              }
              h.next(error);
            },
            onResponse: (r, h) async {
              if (fired && r.requestOptions.uri.path == _permissions) {
                await hold.future;
              }
              h.next(r);
            },
          ),
        );
        var done = false;
        q.reconnect().then((_) => done = true);
        await _tick(t);
        expect(fired, isTrue);
        expect(done, isFalse);
        expect(houseReads(), 0);
        expect(q.calls(_payment), 0);
        hold.complete();
        await _tick(t);
        expect(done, isTrue);
        expect(houseReads(), read ? 1 : 0);
        expect(q.calls(_payment), 1);
        await t.runAsync(() async {
          expect(await localHouse(), read ? q.original.name : 'Правка дома 17');
        });
      },
    );
  }

  for (final mode in [
    'новая правка',
    'другой пользователь',
    'другая организация',
    'отзыв чтения',
  ]) {
    testWidgets('Ответ после 403 не заменяет свежие данные · $mode', (t) async {
      refuseHouse(403);
      q.network(false);
      q.network(true);
      // PUT отклонён, ждём только успешный GET исходной карточки.
      final response = q.holdFirst(_house);
      var done = false;
      q.worker.syncPending().then((_) => done = true);
      await _tick(t);
      expect(houseReads(), 1);
      expect(done, isFalse);
      const nextName = 'Уточнение дома 17';
      await t.runAsync(() async {
        switch (mode) {
          case 'новая правка':
            await q.repo.saveLocationEditOffline(
              local: SavedLocationResponse.fromJson({
                ...q.original.toJson(),
                'name': nextName,
              }),
              payload: {'name': nextName, 'latitude': 42, 'longitude': 47},
              baseVersion: q.original.updatedAt,
            );
          case 'другой пользователь':
            await q.container
                .read(offlineIdentityProvider.notifier)
                .activate(8);
          case 'другая организация':
            await TenantService.setOrganization(11);
          case 'отзыв чтения':
            q.server.on(
              'GET',
              _permissions,
              (_) => FakeReply(200, {
                'version': 4,
                'permissions': {
                  ..._grants,
                  PermissionKey.savedLocationRead: false,
                  PermissionKey.savedLocationUpdate: false,
                },
              }),
            );
        }
      });
      if (mode == 'отзыв чтения') {
        final revoked = q.container
            .read(permissionStateProvider.notifier)
            .verifyAfterChange();
        await _tick(t);
        expect(await revoked, isTrue);
      }
      await _tick(t);
      response.complete();
      await _tick(t);
      expect(done, isTrue);
      expect(q.calls(_payment), 0);
      final next = mode == 'новая правка';
      await t.runAsync(() async {
        expect(await localHouse(), next ? nextName : 'Правка дома 17');
        final rows = await q.db.select(q.db.pendingChanges).get();
        expect(rows.where((r) => r.syncStatus == 'failed'), hasLength(1));
        if (next) {
          final pending = rows.singleWhere((r) => r.syncStatus == 'pending');
          expect(SyncRepository.decodePayload(pending)['name'], nextName);
          expect(
            await q.repo.cancelPendingChange(
              rows.singleWhere((r) => r.syncStatus == 'failed'),
            ),
            isTrue,
          );
        }
      });
      if (next) {
        q.server.on(
          'PUT',
          _house,
          (r) => FakeReply(200, {
            ...q.original.toJson(),
            'name': r.data['name'],
            'updated_at': '2027-01-02T00:00:00Z',
          }),
        );
        var sent = false;
        q.reconnect().then((_) => sent = true);
        await _tick(t);
        // После успешного PUT карта обновляет счётчик с задержкой 350 мс.
        await _tick(t);
        expect(sent, isTrue);
        final puts = q.server.requests
            .where((r) => r.method == 'PUT' && r.uri.path == _house)
            .toList();
        expect(puts, hasLength(2));
        expect(puts.last.data['name'], nextName);
        expect(puts.last.headers['If-Unmodified-Since'], q.original.updatedAt);
        expect(
          puts.last.headers['Idempotency-Key'],
          isNot(puts.first.headers['Idempotency-Key']),
        );
        expect(q.calls(_payment), 1);
        await t.runAsync(() async {
          expect(await localHouse(), nextName);
          expect(await q.db.select(q.db.pendingChanges).get(), isEmpty);
        });
      }
    });
  }

  for (final scenario in _DuringClaim.values) {
    testWidgets('Захват кассовой записи · ${scenario.name}', (t) async {
      final repo = _ClaimRace(q, scenario);
      final sender = OutboxSyncService(
        repository: repo,
        dio: q.dio,
        actorScope: () => q.container.read(outboxActorScopeProvider),
        isServerUnreachable: () => q.offline,
        authorization: q.access,
      );
      addTearDown(sender.dispose);
      final reconnect = scenario == _DuringClaim.reconnect;
      final synced = sender.syncPending(bypassOfflineCheck: reconnect);
      await _tick(t);
      final lazy = scenario == _DuringClaim.lazyProfile;
      final expected = scenario == _DuringClaim.refresh || reconnect || lazy ? 1 : 0;
      if (scenario == _DuringClaim.deniedProfile) {
        expect(q.calls(_profile), 2);
        expect(repo.attempts, 1);
        expect(repo.claims, 0);
      }
      if (lazy) {
        expect(q.calls(_profile), 2);
        expect(repo.claims, 1);
        final post = q.server.requests.singleWhere((r) => r.uri.path == _payment);
        expect(post.headers['Idempotency-Key'], 'training-payment');
        await t.runAsync(() async {
          final row = await q.db.customSelect(
            "SELECT last_action_id FROM sync_metadata WHERE sync_key = 'offline_owner'",
          ).getSingleOrNull();
          expect(row?.read<int>('last_action_id'), q.profile.id);
        });
      }
      expect(await synced, expected);
      expect(q.calls(_payment), expected);
      if (scenario == _DuringClaim.busy) expect(repo.attempts, 1);
      if (scenario == _DuringClaim.twice) expect(repo.attempts, 2);
    });
  }

  for (final scenario in [
    'успех',
    'блокировка',
    '403',
    'потеря сети',
    'смена владельца',
  ]) {
    testWidgets(
      'Профиль обновляется после чтения кассы по таймеру · $scenario',
      (t) async {
        final sender = q.sender..start(syncImmediately: false);
        Completer<void>? release;
        final activity = sender.activity.listen((event) {
          if (!event.isSyncing || release != null) return;
          // Список уже получен. Прогрев обновляет профиль до захвата строки.
          if (scenario == 'блокировка') {
            q.server.on(
              'GET',
              _profile,
              (_) =>
                  FakeReply(200, {...q.profile.toJson(), 'is_blocked': true}),
            );
          }
          if (scenario == '403') {
            q.server.on('GET', _profile, (_) => const FakeReply(403));
          }
          release = q.holdFirst(_profile);
          q.container.refresh(currentUserProvider.future).ignore();
        });
        try {
          await t.pump(const Duration(seconds: 30));
          await _tick(t);
          expect(release, isNotNull);
          expect(q.calls(_payment), 0);
          if (scenario == 'потеря сети') q.network(false);
          if (scenario == 'смена владельца') {
            q.container.read(offlineIdentityProvider.notifier).clear();
          }
          release!.complete();
          await _tick(t);
          if (scenario == 'смена владельца') {
            // Старая проверка больше не наблюдает профиль нового владельца.
            sender.stop();
            await t.pump(const Duration(seconds: 46));
            await _tick(t);
          }
          final expected = scenario == 'успех' ? 1 : 0;
          expect(q.calls(_payment), expected);
          if (expected == 1) {
            final sent = q.server.requests.singleWhere(
              (r) => r.uri.path == _payment,
            );
            expect(sent.headers['Idempotency-Key'], 'training-payment');
            await t.pump(const Duration(seconds: 30));
            await _tick(t);
            expect(q.calls(_payment), 1);
          }
        } finally {
          if (release?.isCompleted == false) release!.complete();
          unawaited(activity.cancel());
          sender.stop();
        }
      },
    );
  }

  for (final blocked in [false, true]) {
    testWidgets(
      'Очередь сама наблюдает повторно обновляемый профиль · блокировка=$blocked',
      (t) async {
        final c = q.container;
        q.network(false);
        q.network(true);
        // Экран получил исходный профиль и запустил обновление перед закрытием.
        late final ProviderSubscription<AsyncValue<APIUserResponse>> screen;
        screen = c.listen(currentUserProvider, (_, next) {
          if (next.isLoading || !next.hasValue) return;
          screen.close();
          scheduleMicrotask(
            () => c.refresh(currentUserProvider.future).ignore(),
          );
        });
        // WS требует свежий ответ во время второго GET. Без подписчика Riverpod
        // отменяет старую загрузку и не начинает следующую до нового чтения.
        q.dio.interceptors.add(
          InterceptorsWrapper(
            onResponse: (r, handler) {
              if (r.requestOptions.uri.path == _profile &&
                  q.calls(_profile) == 2) {
                if (blocked) {
                  q.server.on(
                    'GET',
                    _profile,
                    (_) => FakeReply(200, {
                      ...q.profile.toJson(),
                      'is_blocked': true,
                    }),
                  );
                }
                c.invalidate(currentUserProvider);
              }
              handler.next(r);
            },
          ),
        );
        var done = false;
        q.reconnect().then((_) => done = true);
        await _tick(t);
        expect(done, isTrue);
        expect(q.calls(_profile), 3);
        expect(q.calls(_permissions), 1);
        expect(q.access.canSend, !blocked);
        if (blocked) {
          expect(q.calls(_house), 0);
          expect(q.calls(_payment), 0);
        } else {
          q.expectOnce();
        }
        // Закончив проверку, очередь больше не удерживает подписку.
        c.invalidate(currentUserProvider);
        await _tick(t);
        expect(q.calls(_profile), 3);
      },
    );
  }

  for (final mode in ['профиль', 'права', 'отказ', 'новая сеть']) {
    testWidgets('Изменение в момент допуска очереди · $mode', (t) async {
      final c = q.container;
      final screen = c.listen(currentUserProvider, (_, _) {});
      q.network(false);
      q.network(true);
      var done = false;
      q.reconnect().then((_) => done = true);
      // Сигнал пришёл после успешной пары, перед последней сверкой допуска.
      c.read(currentUserProvider.future).then((_) {
        if (mode == 'профиль') {
          c.invalidate(currentUserProvider);
        } else {
          if (mode == 'отказ') {
            q.server.on('GET', _permissions, (_) => const FakeReply(403));
          }
          c.read(permissionStateProvider.notifier).verifyAfterChange().ignore();
          if (mode == 'новая сеть') {
            q.network(false);
            q.network(true);
          }
        }
      });
      await _tick(t);
      expect(done, isTrue);
      screen.close();
      if (mode == 'отказ' || mode == 'новая сеть') {
        expect(q.access.canSend, isFalse);
        expect(q.calls(_payment), 0);
        expect(q.calls(_house), 0);
      } else {
        q.expectOnce();
        expect(q.calls(_profile), mode == 'профиль' ? 2 : 1);
        expect(q.calls(_permissions), mode == 'права' ? 2 : 1);
      }
    });
  }

  testWidgets('Новая проверка прав делит исходный лимит допуска', (t) async {
    q.network(false);
    q.network(true);
    final first = q.holdFirst(_profile);
    var done = false;
    q.reconnect().then((_) => done = true);
    await _tick(t);
    final later = q.holdFirst(_permissions);
    final rights = q.container.read(permissionStateProvider.notifier);
    q.container.read(currentUserProvider.future).then((_) {
      rights.verifyAfterChange().ignore();
    });
    await t.pump(const Duration(seconds: 40));
    first.complete();
    await _tick(t);
    expect(done, isFalse);
    final other = rights.pendingVerification();
    expect(other, isNotNull);
    await t.pump(const Duration(seconds: 5));
    expect(done, isTrue);
    expect(rights.pendingVerification(), same(other));
    later.complete();
    await _tick(t);
    expect(q.access.canSend, isFalse);
    expect(q.calls(_house), 0);
    expect(q.calls(_payment), 0);
  });

  for (final deny in [false, true]) {
    testWidgets(
      'При возврате сети профиль догоняет новую проверку прав, отказ=$deny',
      (t) async {
        q.network(false);
        q.worker.start(syncImmediately: false);
        q.sender.start(syncImmediately: false);
        await _tick(t);
        final profile = q.holdFirst(_profile);
        q.network(true);
        var finished = false;
        q.reconnect().then((_) => finished = true);
        await _tick(t);
        expect(
          q.container.read(permissionCheckProvider),
          PermissionCheck.confirmed,
        );
        if (deny) {
          q.server.on('GET', _permissions, (_) => const FakeReply(403));
        }
        final rights = q.holdFirst(_permissions);
        final verifying = q.container
            .read(permissionStateProvider.notifier)
            .verifyFromServer();
        await _tick(t);
        profile.complete();
        await _tick(t);
        expect(q.calls(_house), 0);
        expect(q.calls(_payment), 0);
        rights.complete();
        await _tick(t);
        expect(await verifying, !deny);
        expect(finished, isTrue);
        expect(q.access.canSend, !deny);
        if (!deny) {
          q.expectOnce();
        } else {
          expect(q.calls(_house), 0);
          expect(q.calls(_payment), 0);
          expect(
            q.container.read(permissionStateProvider).permissions,
            isEmpty,
          );
        }
        expect(q.calls(_permissions), 2);
        expect(q.calls(_profile), 1);
        q.worker.stop();
        q.sender.stop();
      },
    );
  }

  for (final scenario in [
    'профиль',
    'блокировка',
    'права',
    'отказ',
    'нет сети',
    'тайм-аут',
  ]) {
    testWidgets(
      'Проверка очереди во время повторной загрузки профиля · $scenario',
      (t) async {
        q.network(false);
        final firstRights = q.holdFirst(_permissions);
        q.network(true);
        var finished = false;
        q.reconnect().then((_) => finished = true);
        await _tick(t);
        expect(q.container.read(currentProfileConfirmedProvider), isTrue);
        expect(q.calls(_profile), 1);

        // Запрос профиля от другого экрана начался, пока очередь ждала права.
        final profile = q.holdFirst(_profile);
        if (scenario == 'блокировка') {
          q.server.on(
            'GET',
            _profile,
            (_) => FakeReply(200, {...q.profile.toJson(), 'is_blocked': true}),
          );
        }
        final loading = q.container.refresh(currentUserProvider.future);
        await _tick(t);
        firstRights.complete();
        await _tick(t);
        expect(q.calls(_house), 0);
        expect(q.calls(_payment), 0);
        final laterRights = scenario == 'права' || scenario == 'отказ';
        if (laterRights) {
          if (scenario == 'отказ') {
            q.server.on('GET', _permissions, (_) => const FakeReply(403));
          }
          final next = q.holdFirst(_permissions);
          final checking = q.container
              .read(permissionStateProvider.notifier)
              .verifyFromServer();
          await _tick(t);
          profile.complete();
          await _tick(t);
          expect(q.calls(_house), 0);
          expect(q.calls(_payment), 0);
          next.complete();
          await _tick(t);
          expect(await checking, scenario == 'права');
        } else {
          if (scenario == 'нет сети') {
            q.network(false);
          }
          if (scenario == 'тайм-аут') {
            await t.pump(const Duration(seconds: 46));
            expect(finished, isTrue);
          }
          profile.complete();
          await _tick(t);
        }
        await loading;
        final allowed = scenario == 'профиль' || scenario == 'права';
        expect(finished, isTrue);
        expect(q.access.canSend, allowed);
        expect(q.calls(_profile), 2);
        expect(q.calls(_permissions), laterRights ? 2 : 1);
        if (allowed) {
          q.expectOnce();
        } else {
          expect(q.calls(_house), 0);
          expect(q.calls(_payment), 0);
        }
      },
    );
  }

  for (final scenario in [
    'профиль',
    'права',
    'отказ',
    'блокировка',
    'обрыв',
    'тайм-аут',
  ]) {
    testWidgets('Обновление доступа после допуска очереди · $scenario', (
      t,
    ) async {
      q.network(false);
      q.network(true);
      final house = q.holdFirst(_house);
      var finished = false;
      q.reconnect().then((_) => finished = true);
      await _tick(t);
      expect(q.access.canSend, isTrue);
      expect(q.calls(_house), 1);

      // После допуска, пока занята первая очередь, экран запрашивает
      // свежие данные. Платёж второй очереди должен дождаться ответа.
      final rights = scenario == 'права' || scenario == 'отказ';
      if (scenario == 'отказ') {
        q.server.on('GET', _permissions, (_) => const FakeReply(403));
      }
      if (scenario == 'блокировка') {
        q.server.on(
          'GET',
          _profile,
          (_) => FakeReply(200, {...q.profile.toJson(), 'is_blocked': true}),
        );
      }
      final held = q.holdFirst(rights ? _permissions : _profile);
      final Future<Object?> check = rights
          ? q.container
                .read(permissionStateProvider.notifier)
                .verifyFromServer()
          : q.container.refresh(currentUserProvider.future);
      await _tick(t);
      expect(q.access.canSend, isFalse);
      house.complete();
      await _tick(t);
      expect(q.calls(_payment), 0);
      if (scenario == 'обрыв') {
        q.network(false);
        q.network(true);
        await _tick(t);
        expect(finished, isTrue);
      }
      if (scenario == 'тайм-аут') {
        await t.pump(const Duration(seconds: 46));
        expect(finished, isTrue);
      }
      held.complete();
      await _tick(t);
      await check;
      expect(finished, isTrue);
      expect(q.calls(_profile), rights ? 1 : 2);
      expect(q.calls(_permissions), rights ? 2 : 1);
      expect(q.calls(_house), 1);
      if (scenario == 'профиль' || scenario == 'права') {
        q.expectOnce();
      } else {
        expect(q.calls(_payment), 0);
      }
    });
  }

  testWidgets(
    'Долгая проверка профиля не удерживает прогрев и не обходит допуск',
    (t) async {
      final priority = q.container.read(requestPriorityProvider);
      final profile = q.holdFirst(_profile);
      q.network(false);
      q.network(true);
      var completed = false;
      var background = false;
      final drain = prioritizeQueueRecovery(
        priority,
        q.reconnect,
      ).then((_) => completed = true);
      priority.yieldToCommands().then((_) => background = true);
      await t.pump(const Duration(milliseconds: 499));
      expect(background, isFalse);
      expect(completed, isFalse);
      expect(q.calls(_payment), 0);
      await t.pump(const Duration(milliseconds: 1));
      expect(background, isTrue);
      expect(completed, isFalse);
      expect(q.calls(_payment), 0);
      profile.complete();
      await _tick(t);
      expect(completed, isTrue);
      await drain;
      q.expectOnce();
    },
  );

  testWidgets('Восстановление не ждёт само себя, прогрев догоняет сразу', (
    t,
  ) async {
    final priority = q.container.read(requestPriorityProvider);
    final release = Completer<void>();
    var inside = false;
    var background = false;
    final drain = prioritizeQueueRecovery(priority, () async {
      await priority.yieldToCommands();
      inside = true;
      await release.future;
    });
    priority.yieldToCommands().then((_) => background = true);
    await t.pump();
    expect(inside, isTrue);
    expect(background, isFalse);
    release.complete();
    await t.pump();
    expect(background, isTrue);
    await drain;
  });

  testWidgets('Ошибка после окончания приоритета не теряется', (t) async {
    final priority = q.container.read(requestPriorityProvider);
    final request = Completer<void>();
    final done = expectLater(
      prioritizeQueueRecovery(priority, () => request.future),
      throwsStateError,
    );
    await t.pump(const Duration(seconds: 1));
    request.completeError(StateError('Ошибка проверки'));
    await t.pump();
    await done;
  });

  for (final scenario in [
    'профиль',
    'локальная БД',
    '403',
    'блокировка',
    'новая сеть',
    'второй тайм-аут',
  ]) {
    testWidgets(
      'Профиль не завершился к тайм-ауту восстановления · $scenario',
      (t) async {
        q.network(false);
        final blockedDb = scenario == 'локальная БД';
        final release = Completer<void>();
        final lock = q.db.transaction(() async {
          await q.db.customSelect('SELECT 1').getSingle();
          if (blockedDb) await release.future;
        });
        await _tick(t);
        final old = blockedDb ? null : q.holdFirst(_profile);
        q.network(true);
        var done = false;
        q.reconnect().then((_) => done = true);
        await _tick(t);
        expect(q.calls(_profile), 1);
        expect(
          q.container.read(permissionCheckProvider),
          PermissionCheck.confirmed,
        );
        expect(q.container.read(currentProfileConfirmedProvider), isFalse);
        if (scenario == '403') {
          q.server.on('GET', _permissions, (_) => const FakeReply(403));
        }
        if (scenario == 'блокировка') {
          q.server.on(
            'GET',
            _profile,
            (_) => FakeReply(200, {...q.profile.toJson(), 'is_blocked': true}),
          );
        }
        final again = scenario == 'второй тайм-аут'
            ? q.holdFirst(_permissions)
            : null;
        if (scenario == 'новая сеть') {
          q.network(false);
          q.network(true);
        }
        await t.pump(const Duration(seconds: 44));
        expect(q.calls(_profile), 1);
        expect(q.calls(_permissions), 1);
        expect(q.calls(_payment), 0);
        await t.pump(const Duration(seconds: 2));
        await _tick(t);
        if (again != null) {
          await t.pump(const Duration(seconds: 46));
          await _tick(t);
          expect(done, isTrue);
          again.complete();
        }
        if (blockedDb) expect(q.calls(_payment), 0);
        release.complete();
        old?.complete();
        await _tick(t);
        await lock;
        expect(done, isTrue);
        if (scenario == 'профиль' || blockedDb) {
          q.expectOnce();
        } else {
          expect(q.calls(_house), 0);
          expect(q.calls(_payment), 0);
        }
        final count = scenario == 'новая сеть' ? 1 : 2;
        expect(q.calls(_permissions), count);
        expect(q.calls(_profile), count);
      },
    );
  }

  for (final mode in [
    'разрешено',
    'отказ',
    'отзыв после тайм-аута',
    'другая сеть',
    'второй тайм-аут',
    'уже запущена',
  ]) {
    testWidgets('Долгая запись прав другого экрана · $mode', (t) async {
      final cache = _HoldCache(q.dio);
      await t.runAsync(() async {
        q.container.dispose();
        await q.openSession(permissions: cache);
      });
      q.network(false);
      q.network(true);
      final verifier = q.container.read(permissionStateProvider.notifier);
      final already = mode == 'уже запущена';
      final profile = already ? null : q.holdFirst(_profile);
      var finished = false;
      void recover() => q.reconnect().then((_) => finished = true);
      if (!already) {
        recover();
        await _tick(t);
        expect(
          q.container.read(permissionCheckProvider),
          PermissionCheck.confirmed,
        );
      }

      // Сигнал WS начинает свежий запрос до завершения загрузки профиля.
      final hold = cache.active = Completer<void>();
      if (mode == 'отказ') {
        q.server.on('GET', _permissions, (_) => const FakeReply(403));
      }
      final other = verifier.verifyAfterChange();
      await _tick(t);
      final joined = verifier.pendingVerification();
      expect(joined, isNotNull);
      if (already) recover();
      profile?.complete();
      await _tick(t);
      expect(q.container.read(currentProfileConfirmedProvider), isTrue);
      expect(
        q.container.read(permissionCheckProvider),
        PermissionCheck.checking,
      );
      final initialRequests = already ? 1 : 2;
      expect(q.calls(_permissions), initialRequests);
      await t.pump(const Duration(seconds: 45));
      await _tick(t);
      expect(verifier.pendingVerification(), same(joined));
      expect(q.calls(_house), 0);
      expect(q.calls(_payment), 0);

      if (mode == 'отзыв после тайм-аута') {
        q.server.on('GET', _permissions, (_) => const FakeReply(403));
      }
      if (mode == 'другая сеть') {
        q.network(false);
        q.network(true);
      }
      if (mode == 'второй тайм-аут') {
        await t.pump(const Duration(seconds: 46));
        await _tick(t);
        expect(finished, isTrue);
        expect(verifier.pendingVerification(), same(joined));
      }
      hold.complete();
      await _tick(t);
      expect(await other, mode != 'отказ' && mode != 'другая сеть');
      expect(finished, isTrue);
      final success = mode == 'разрешено' || already;
      final retry = success || mode == 'отзыв после тайм-аута';
      expect(q.calls(_permissions), initialRequests + (retry ? 1 : 0));
      expect(q.calls(_profile), retry ? 2 : 1);
      if (success) {
        q.expectOnce();
      } else {
        expect(q.access.canSend, isFalse);
        expect(q.calls(_house), 0);
        expect(q.calls(_payment), 0);
      }
    });
  }

  for (final mode in [
    'разрешено',
    'отказ',
    'смена сети',
    'отзыв',
    'ожидание профиля',
  ]) {
    testWidgets('Сохранение прав при восстановлении · $mode', (t) async {
      final cache = _HoldCache(q.dio);
      await t.runAsync(() async {
        q.container.dispose();
        await q.openSession(permissions: cache);
      });
      q.network(false);
      final hold = cache.active = Completer<void>();
      final profile = mode == 'ожидание профиля' ? q.holdFirst(_profile) : null;
      if (mode == 'отказ') {
        q.server.on('GET', _permissions, (_) => const FakeReply(403));
      }
      q.network(true);
      var done = false;
      q.reconnect().then((_) => done = true);
      await _tick(t);
      expect(q.calls(_permissions), 1);
      expect(
        q.container.read(permissionCheckProvider),
        PermissionCheck.checking,
      );
      if (mode == 'смена сети') {
        q.network(false);
        q.network(true);
      }
      if (mode == 'отзыв') {
        q.server.on('GET', _permissions, (_) => const FakeReply(403));
      }
      await t.pump(const Duration(seconds: 45));
      await _tick(t);
      expect(q.calls(_house), 0);
      expect(q.calls(_payment), 0);
      hold.complete();
      profile?.complete();
      await _tick(t);
      expect(done, isTrue);
      if (mode == 'разрешено' || mode == 'ожидание профиля') {
        q.expectOnce();
      } else {
        expect(q.calls(_house), 0);
        expect(q.calls(_payment), 0);
      }
      if (mode == 'разрешено') {
        final trace = q.access.timings!.snapshot().join('\n');
        expect(trace, contains('Истекло время'));
        expect(trace, contains('Подтверждено'));
        expect(trace, contains('Сохранение прав'));
        expect(trace, contains('Владелец базы'));
        expect(trace, isNot(contains('operator')));
        expect(trace, isNot(contains('/api/')));
      }
      final requests = mode == 'отказ' || mode == 'смена сети' ? 1 : 2;
      expect(q.calls(_profile), requests);
      expect(q.calls(_permissions), requests);
    });
  }

  for (final delayed in [_profile, _permissions]) {
    testWidgets(
      'Сеть вернулась до обработки $delayed: дом и платёж уходят один раз',
      (t) async {
        final old = q.holdFirst(delayed);
        q.startWorkers();
        await _tick(t);
        expect(q.calls(delayed), 1);
        expect(q.calls(_house), 0);
        expect(q.calls(_payment), 0);
        q.network(false);
        q.network(true);
        var finished = false;
        q.reconnect().then((_) => finished = true);
        await _tick(t);
        expect(finished, isTrue);
        expect(q.calls(delayed), 2);
        q.expectOnce();
        old.complete();
        await _tick(t);
        q.expectOnce();
        q.worker.stop();
        q.sender.stop();
      },
    );
  }

  testWidgets(
    'После истечения проверки новый допуск не использует зависшие права',
    (t) async {
      final old = q.holdFirst(_permissions);
      q.startWorkers();
      await _tick(t);
      expect(q.calls(_permissions), 1);
      await t.pump(const Duration(seconds: 46));
      expect(q.access.canSend, isFalse);
      expect(q.calls(_house), 0);
      expect(q.calls(_payment), 0);
      var done = false;
      q.reconnect().then((_) => done = true);
      await _tick(t);
      expect(q.calls(_permissions), 2);
      expect(done, isTrue);
      q.expectOnce();
      old.complete();
      await _tick(t);
      q.expectOnce();
      q.worker.stop();
      q.sender.stop();
    },
  );

  testWidgets('Поздний ответ с правами не отменяет последующий отказ', (
    t,
  ) async {
    final old = q.holdFirst(_permissions);
    final pending = q.access.authorize();
    await _tick(t);
    await t.pump(const Duration(seconds: 46));
    expect(await pending, isFalse);
    expect(q.container.read(permissionCheckProvider), PermissionCheck.failed);
    expect(q.container.read(permissionStateProvider).permissions, _grants);
    q.server.on('GET', _permissions, (_) => const FakeReply(403));
    final denied = q.access.authorize();
    await _tick(t);
    expect(q.calls(_permissions), 2);
    expect(await denied, isFalse);
    old.complete();
    await _tick(t);
    expect(q.container.read(permissionStateProvider).permissions, isEmpty);
    expect(q.container.read(permissionCheckProvider), PermissionCheck.failed);
    expect(q.access.canSend, isFalse);
    expect(q.calls(_house), 0);
    expect(q.calls(_payment), 0);
  });

  testWidgets('После сигнала об отказе тайм-аут не отменяет новую проверку', (
    t,
  ) async {
    final old = q.holdFirst(_permissions);
    final queued = q.access.authorize();
    await _tick(t);
    final fresh = q.holdFirst(_permissions);
    final verifier = q.container.read(permissionStateProvider.notifier);
    final latest = verifier.verifyAfterDenial(Object());
    await _tick(t);
    expect(q.calls(_permissions), 2);
    await t.pump(const Duration(seconds: 46));
    expect(await queued, isFalse);
    expect(q.container.read(permissionCheckProvider), PermissionCheck.checking);
    expect(verifier.verifyFromServer(), same(latest));
    old.complete();
    await _tick(t);
    expect(q.container.read(permissionCheckProvider), PermissionCheck.checking);
    fresh.complete();
    await _tick(t);
    expect(await latest, isTrue);
    expect(
      q.container.read(permissionCheckProvider),
      PermissionCheck.confirmed,
    );
    expect(q.access.canSend, isFalse);
    expect(q.calls(_house), 0);
    expect(q.calls(_payment), 0);
  });

  for (final delayed in [_permissions, _profile]) {
    testWidgets(
      'Ручная отправка сообщает о зависании $delayed и допускает повтор',
      (t) async {
        final old = q.holdFirst(delayed);
        await q.showQueue(t);
        final send = find.byTooltip('Отправить сейчас');
        await t.tap(send);
        await _tick(t);
        expect(find.text('Проверяем профиль и права…'), findsOneWidget);
        expect(send, findsNothing);
        expect(q.calls(_permissions), 1);
        await t.pump(const Duration(seconds: 46));
        await _tick(t);
        expect(
          find.textContaining('Не удалось подтвердить профиль или права'),
          findsOneWidget,
        );
        expect(q.calls(_house), 0);
        expect(q.calls(_payment), 0);
        expect(q.container.read(permissionStateProvider).permissions, _grants);
        await t.tap(send);
        await _tick(t);
        await _tick(t);
        expect(q.calls(_permissions), 2);
        expect(q.calls(_profile), 2);
        q.expectOnce();
        expect(find.text('Очередь отправки пуста'), findsOneWidget);
        old.complete();
        await _tick(t);
        q.expectOnce();
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Проверка после возврата сети зависла до отправки GET. Очереди проснутся сами',
    (t) async {
      final old = Completer<void>();
      var started = false;
      q.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (r, handler) async {
            if (!started && r.uri.path == _permissions) {
              started = true;
              await old.future;
            }
            handler.next(r);
          },
        ),
      );
      q.network(false);
      q.startWorkers();
      await _tick(t);
      expect(q.calls(_profile), 0);
      q.network(true);
      var finished = false;
      q.reconnect().then((_) => finished = true);
      await _tick(t);
      expect(started, isTrue);
      expect(q.calls(_permissions), 0);
      await t.pump(const Duration(seconds: 46));
      await _tick(t);
      expect(finished, isTrue);
      expect(q.calls(_house), 0);
      expect(q.calls(_payment), 0);
      await t.pump(const Duration(seconds: 15));
      await _tick(t);
      expect(q.calls(_permissions), 1);
      q.expectOnce();
      old.complete();
      await _tick(t);
      expect(q.calls(_permissions), 2);
      q.expectOnce();
      q.worker.stop();
      q.sender.stop();
    },
  );

  testWidgets('Задержка подтверждения платежа не вызывает вторую выплату', (
    t,
  ) async {
    final pending = q.holdFirst(_payment);
    await q.showQueue(t);
    final send = find.byTooltip('Отправить сейчас');
    await t.tap(send);
    await t.tap(send);
    await _tick(t);
    q.expectOnce();
    await t.pump(const Duration(seconds: 13));
    expect(find.textContaining('Сервер пока не ответил'), findsOneWidget);
    expect(send, findsNothing);
    q.network(false);
    await _tick(t);
    expect(find.textContaining('Нет связи с сервером'), findsOneWidget);
    q.network(true);
    var drained = false;
    q.reconnect().then((_) => drained = true);
    await _tick(t);
    expect(drained, isFalse);
    q.expectOnce();
    pending.complete();
    await _tick(t);
    await _tick(t);
    expect(drained, isTrue);
    q.expectOnce();
    expect(find.text('Очередь отправки пуста'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Правка карты, офлайн → онлайн и ручная отправка в ожидании проверки',
    (t) async {
      await t.runAsync(() async {
        final previous =
            (await q.outbox
                    .watchActiveItems(organizationId: 10, userId: 7)
                    .first)
                .single;
        await q.outbox.markSynced(previous.id);
        // До отправки перечитывание старой карты не перезаписывает правку.
        await q.repo.upsertSavedLocations([q.original]);
        final map = await q.repo.watchAllLocations(forMap: true).first;
        expect(map.single.name, 'Правка дома 17');
      });
      q.network(false);
      q.startWorkers();
      await q.showQueue(t);
      expect(find.text('Ждут связи: 1 изменение'), findsOneWidget);
      final old = q.holdFirst(_permissions);
      q.network(true);
      var stopped = false;
      q.reconnect().then((_) => stopped = true);
      await _tick(t);
      final send = find.byTooltip('Отправить сейчас');
      await t.tap(send);
      await _tick(t);
      expect(q.calls(_permissions), 1);
      expect(q.calls(_profile), 1);
      await t.pump(const Duration(seconds: 46));
      await _tick(t);
      expect(stopped, isTrue);
      expect(q.calls(_house), 0);
      expect(
        find.textContaining('Не удалось подтвердить профиль'),
        findsOneWidget,
      );
      await t.tap(send);
      await _tick(t);
      await _tick(t);
      expect(q.calls(_permissions), 2);
      expect(q.calls(_house), 1);
      expect(find.text('Очередь отправки пуста'), findsOneWidget);
      old.complete();
      await t.pump(const Duration(seconds: 125));
      await _tick(t);
      expect(q.calls(_house), 1);
      expect(q.calls(_payment), 0);
      final map = await t.runAsync(
        () => q.repo.watchAllLocations(forMap: true).first,
      );
      expect(map!.single.name, 'Правка дома 17');
      expect(q.container.read(permissionStateProvider).permissions, _grants);
      q.worker.stop();
      q.sender.stop();
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  test('Перезапуск восстанавливает обе начатые операции и ключи', () async {
    final edit = (await q.repo.getPendingChanges()).single;
    final payment =
        (await q.outbox.watchActiveItems(organizationId: 10, userId: 7).first)
            .single;
    final house = (await q.repo.watchAllLocations(forMap: true).first).single;
    expect(house.name, 'Правка дома 17');
    expect(await q.repo.claimPending(edit.id, DateTime.now()), isNotNull);
    expect(await q.outbox.claim(payment.id), isTrue);
    q.container.dispose();
    await q.openSession();
    q.startWorkers();
    await Future.wait([q.worker.whenIdle, q.sender.whenIdle]);
    q.expectOnce();
    await q.reconnect();
    q.expectOnce();
    expect(await q.repo.watchUnsyncedChanges().first, isEmpty);
    expect(
      await q.outbox.watchActiveItems(organizationId: 10, userId: 7).first,
      isEmpty,
    );
    final synced = (await q.repo.watchAllLocations(forMap: true).first).single;
    expect(synced.id, house.id);
    expect(synced.name, house.name);
  });

  Future<void> failedPointRead(int status) async {
    const version = {
      'revision': 'v1',
      'count': 1,
      'ids': 17,
      'supports_delta': true,
    };
    await OfflineCacheStore(q.db).putRecords('offline_location_snapshots', [
      const OfflineRecord('directory-v1', version),
    ]);
    q.server.on(
      'GET',
      '/api/v1/locations/count',
      (_) => const FakeReply(200, version),
    );
    refuseHouse(status);
    q.server.on('GET', _house, (_) => const FakeReply.offline());
    await q.reconnect();
    expect(houseReads(), 1);
    expect(q.calls(_payment), 1);
    final rejected = await q.db.select(q.db.pendingChanges).getSingle();
    expect(rejected.syncStatus, 'failed');
    final put = q.server.requests.singleWhere(
      (r) => r.method == 'PUT' && r.uri.path == _house,
    );
    expect(
      (put.data as Map).keys.where((key) => key.toString().startsWith('_')),
      isEmpty,
    );
    expect(await q.repo.cancelPendingChange(rejected), isTrue);
    q.server.on('GET', _house, (_) => FakeReply(200, q.original.toJson()));
  }

  for (final status in [400, 403, 422]) {
    test(
      'После отказа $status и потери GET проверка адреса переживает снятие команды и перезапуск',
      () async {
        await failedPointRead(status);
        q.container.dispose();
        await q.openSession();
        await q.reconnect();
        final cache = q.container.read(offlineCacheServiceProvider);
        expect(await cache.tryRefreshLocationDelta(), isTrue);
        await cache.warmLocations();
        expect(await localHouse(), q.original.name);
        expect(q.server.calls.where((k) => k == 'GET $_house'), hasLength(2));
        expect(q.server.calls.where((k) => k == 'PUT $_house'), hasLength(1));
        expect(
          q.server.calls.where((k) => k == 'POST $_payment'),
          hasLength(1),
        );
        expect(q.calls('/api/v1/locations/'), 0);
        expect(await q.db.select(q.db.pendingChanges).get(), isEmpty);
      },
    );
  }

  test(
    'Отмена неотправленной правки сразу возвращает адрес без сети',
    () async {
      q.network(false);
      final edit = (await q.repo.getPendingChanges()).single;
      expect(await q.repo.cancelPendingChange(edit), isTrue);
      expect(await localHouse(), q.original.name);
      expect(await q.repo.cancelPendingChange(edit), isFalse);
      q.network(true);
      await q.reconnect();
      expect(q.calls(_house), 0);
      expect(q.calls(_payment), 1);
    },
  );

  test(
    'Не устанавливаем более старую карточку и сохраняем необходимость сверки',
    () async {
      await failedPointRead(422);
      final cache = q.container.read(offlineCacheServiceProvider);
      q.server.on(
        'GET',
        _house,
        (_) => FakeReply(200, {
          ...q.original.toJson(),
          'name': 'Старое название',
          'updated_at': '2026-03-01T00:00:00Z',
        }),
      );
      await expectLater(
        cache.tryRefreshLocationDelta(),
        throwsA(isA<SnapshotSuperseded>()),
      );
      expect(await localHouse(), 'Правка дома 17');
      q.server.on('GET', _house, (_) => FakeReply(200, q.original.toJson()));
      expect(await cache.tryRefreshLocationDelta(), isTrue);
      expect(await localHouse(), q.original.name);
      expect(q.calls(_payment), 1);
    },
  );

  test('Ошибка одной карточки не блокирует проверку справочника', () async {
    await failedPointRead(403);
    final cache = q.container.read(offlineCacheServiceProvider);
    q.server.on('GET', _house, (_) => const FakeReply(503));
    expect(await cache.tryRefreshLocationDelta(), isTrue);
    expect(q.calls('/api/v1/locations/count'), 1);
    q.server.on('GET', _house, (_) => FakeReply(200, q.original.toJson()));
    await cache.warmLocations();
    expect(await localHouse(), q.original.name);
    expect(houseReads(), 3);
    expect(q.calls(_payment), 1);
  });

  test('Отмена старой правки не откатывает новый ввод', () async {
    final old = (await q.repo.getPendingChanges()).single;
    await q.repo.saveLocationEditOffline(
      local: SavedLocationResponse.fromJson({
        ...q.original.toJson(),
        'name': 'Свежий ввод',
      }),
      payload: {'name': 'Свежий ввод', 'latitude': 42, 'longitude': 47},
      baseVersion: q.original.updatedAt,
    );
    expect(await q.repo.cancelPendingChange(old), isTrue);
    expect(await localHouse(), 'Свежий ввод');
    await q.reconnect();
    expect(await localHouse(), 'Свежий ввод');
    expect(q.calls(_house), 1);
    expect(q.calls(_payment), 1);
  });

  for (final mode in [
    'новый ввод',
    'новая версия',
    'смена сотрудника',
    'смена организации',
    'отзыв чтения',
  ]) {
    test('Запоздалый повторный GET не меняет дом · $mode', () async {
      await failedPointRead(403);
      final received = Completer<void>();
      final release = Completer<void>();
      q.dio.interceptors.add(
        InterceptorsWrapper(
          onResponse: (response, h) async {
            if (response.requestOptions.uri.path == _house) {
              received.complete();
              await release.future;
            }
            h.next(response);
          },
        ),
      );
      final cache = q.container.read(offlineCacheServiceProvider);
      final result = cache.tryRefreshLocationDelta();
      await received.future.timeout(const Duration(seconds: 3));
      const newer = 'Новое название';
      final row = SavedLocationResponse.fromJson({
        ...q.original.toJson(),
        'name': newer,
        'updated_at': '2027-01-02T00:00:00Z',
      });
      try {
        switch (mode) {
          case 'новый ввод':
            await q.repo.saveLocationEditOffline(
              local: row,
              payload: {'name': newer},
              baseVersion: q.original.updatedAt,
            );
          case 'новая версия':
            await q.repo.upsertSavedLocations([row]);
          case 'смена сотрудника':
            await q.container
                .read(offlineIdentityProvider.notifier)
                .activate(8);
          case 'смена организации':
            await TenantService.setOrganization(11);
          case 'отзыв чтения':
            q.server.on(
              'GET',
              _permissions,
              (_) => FakeReply(200, {
                'version': 4,
                'permissions': {
                  ..._grants,
                  PermissionKey.savedLocationRead: false,
                },
              }),
            );
            expect(
              await q.container
                  .read(permissionStateProvider.notifier)
                  .verifyAfterChange(),
              isTrue,
            );
        }
      } finally {
        release.complete();
      }
      await expectLater(result, throwsA(isA<SnapshotSuperseded>()));
      expect(
        await localHouse(),
        mode.startsWith('нов') ? newer : 'Правка дома 17',
      );
      expect(q.calls(_payment), 1);
    });
  }
}
