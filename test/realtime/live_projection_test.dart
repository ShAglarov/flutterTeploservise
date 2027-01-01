import 'dart:async';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart' show APIUserResponse;
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/equipment_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/incident_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart' show httpOnlyExtraKey;
import 'package:teploservice_flutter/widgets/pending_conflict_dialog.dart';
import '../offline/fake_adapter.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_auth_vault_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/sync_service.dart';

final _ref = Provider<Ref>((ref) => ref);

class _Permissions extends PermissionStateNotifier {
  void incidentScope(bool value) {
    state = state.copyWith(permissions: {...state.permissions, PermissionKey.scopeAllIncidents: value});
  }

  void allowAccountEdit() {
    state = state.copyWith(permissions: {...state.permissions, PermissionKey.accountUpdate: true});
  }

  void accountAccess(bool value) {
    state = state.copyWith(
      permissions: {...state.permissions, PermissionKey.accountRead: value},
    );
  }

  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.accountRead: true,
      PermissionKey.incidentRead: true,
      PermissionKey.incidentCommentRead: true,
      PermissionKey.savedLocationRead: true,
      PermissionKey.boilerHouseRead: true,
    },
  );
}

class _Device extends DeviceIdService {
  _Device() : super(SecureStorageService());
  @override
  Future<String> getDeviceId() async => 'local-only';
}

class _Socket extends RealtimeService {
  _Socket(_Device device) : super(SecureStorageService(), device);
  final input = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  final permissions = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  final ackRequests = <String?>[];
  @override
  Stream<Map<String, dynamic>> get onPermissionUpdate => permissions.stream;
  @override
  Stream<Map<String, dynamic>> get messages => input.stream;
  @override
  void ackMessage(String? msgId) => ackRequests.add(msgId);
}

// Фиксируем точный порядок вызовов без ожидания таймера или сетевого соединения.
class _ProfileRepository extends SyncRepository {
  _ProfileRepository(AppDatabase db) : super(db);
  static final _transaction = Object();
  static bool get inside => Zone.current[_transaction] == true;

  @override
  Future<T> transaction<T>(Future<T> Function() body) => super.transaction(
    () => runZoned(body, zoneValues: {_transaction: true}),
  );
}

class _ObservedSync extends DataSyncService {
  _ObservedSync(super.ref, super.repo, super.ws, super.device);

  final applied = Completer<bool>();
  bool started = false;
  @override
  Future<bool> processAction(Map<String, dynamic> actionData) async {
    started = true;
    final result = await super.processAction(actionData);
    if (!applied.isCompleted) applied.complete(result);
    return result;
  }
}

Map<String, dynamic> account(int id, int house, {String action = 'update'}) => {
  'id': id,
  'entity_type': 'account',
  'entity_id': '7',
  'action_type': action,
  'entity_data': {'id': 7, 'location_id': house},
};

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late SyncRepository repo;
  late OfflineCacheStore cache;
  late _ObservedSync sync;
  late _Socket ws;
  late _Device device;
  late FakeAdapter server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    server = FakeAdapter();
    server.on(
      'GET',
      '/api/v1/sync/status',
      (_) => const FakeReply(200, {'last_action_id': 103}),
    );
    device = _Device();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        dioProvider.overrideWithValue(fakeDio(server)),
        deviceIdServiceProvider.overrideWithValue(device),
        permissionStateProvider.overrideWith(_Permissions.new),
        offlineAuthVaultProvider.overrideWithValue(OfflineAuthVaultService(
          read: (_) async => null, write: (_, _) async {}, delete: (_) async {},
        )),
      ],
    );
    repo = container.read(syncRepositoryProvider);
    cache = container.read(offlineCacheStoreProvider);
    ws = _Socket(device);
    sync = _ObservedSync(container.read(_ref), repo, ws, device);
  });

  tearDown(() async {
    sync.dispose();
    await ws.input.close();
    await ws.permissions.close();
    ws.dispose();
    container.dispose();
    await db.close();
  });

  Future<void> seedAccount() => cache.putRecords(OfflineCollections.account, [
    const OfflineRecord('7', {'id': 7, 'location_id': 10}, parentId: 10),
  ]);

  Future<dynamic> countAt(int house) => OfflineResolver.resolve(
    cache,
    '/accounts/count',
    {'location_id': house.toString()},
  );

  Future<int?> cursor() => repo.getSyncCursor(SyncService.cursorKey);

  // Все ответы приходят из локального перехватчика Dio без выхода в сеть.
  Future<void> replay(
    int nextId,
    List<Map<String, dynamic>> actions, {
    Future<void> Function()? whileLoading,
  }) async {
    final dio = Dio(BaseOptions(baseUrl: 'http://local.invalid'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          await whileLoading?.call();
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'actions': actions,
                'has_more': false,
                'next_sync_id': nextId,
              },
            ),
          );
        },
      ),
    );
    final reader = SyncService(dio, repo, sync, device, ws);
    try {
      await reader.incrementalSync().timeout(const Duration(seconds: 5));
    } finally {
      reader.dispose();
      dio.close(force: true);
    }
  }

  group('Профиль после фиксации событий', () {
    late ProviderContainer scope;
    late DataSyncService live;
    late List<bool> inTransaction;

    setUp(() {
      inTransaction = [];
      scope = ProviderContainer(
        overrides: [
          offlineCacheStoreProvider.overrideWithValue(cache),
          permissionStateProvider.overrideWith(_Permissions.new),
          currentUserProvider.overrideWith((_) async {
            inTransaction.add(_ProfileRepository.inside);
            return APIUserResponse.fromJson({
              'id': 7,
              'username': 'employee',
              'role': 'OFFICE_WORKER',
              'email': 'u7@example.invalid',
              'created_at': '2026-01-01T10:00:00Z',
            });
          }),
        ],
      );
      addTearDown(scope.dispose);
      live = DataSyncService(scope.read(_ref), _ProfileRepository(db), ws, device);
      addTearDown(live.dispose);
    });

    Future<bool> presence(int id, {int? actionId, String action = 'update'}) async {
      final result = await live.processAction({
        if (actionId != null) 'id': actionId,
        'entity_type': 'user',
        'entity_id': id,
        'action_type': action,
        'changes': {'is_online': true},
      });
      await scope.pump();
      return result;
    }

    test('Смена статуса сотрудника не передаёт профилю транзакцию Drift', () async {
      // Даже событие другого сотрудника может вызвать первое чтение.
      expect(await presence(8), isTrue);
      scope.listen(currentUserProvider, (_, _) {});
      await scope.read(currentUserProvider.future);
      expect(await presence(7), isTrue);
      await scope.read(currentUserProvider.future);
      expect(inTransaction, [false, false]);
    });

    test('Откат, повтор и аудит входа не запускают обновление профиля', () async {
      scope.listen(currentUserProvider, (_, _) {});
      await scope.read(currentUserProvider.future);
      inTransaction.clear();
      await db.customStatement(
        "CREATE TRIGGER reject_cursor BEFORE INSERT ON sync_metadata BEGIN SELECT RAISE(ABORT, 'retry'); END",
      );
      expect(await presence(7, actionId: 110), isFalse);
      expect(await cursor(), isNull);
      expect(inTransaction, isEmpty);
      await db.customStatement('DROP TRIGGER reject_cursor');
      expect(await presence(7, actionId: 110), isTrue);
      await scope.read(currentUserProvider.future);
      expect(await presence(7, actionId: 110), isTrue);
      expect(await presence(7, actionId: 111, action: 'login'), isTrue);
      expect(await presence(7, actionId: 112, action: 'logout'), isTrue);
      expect(await presence(8, actionId: 113), isTrue);
      expect(inTransaction, [false]);
    });

    test('Пакет обновлений профиля запускает одно чтение после выхода', () async {
      scope.listen(currentUserProvider, (_, _) {});
      await scope.read(currentUserProvider.future);
      inTransaction.clear();
      live.enterBatchMode();
      try {
        expect(await presence(7, actionId: 120), isTrue);
        expect(await presence(7, actionId: 121), isTrue);
        expect(inTransaction, isEmpty);
      } finally {
        live.exitBatchMode();
      }
      await scope.read(currentUserProvider.future);
      expect(inTransaction, [false]);
    });

    test('Проверка автора комментария при пустом профиле выполняется за пределами Drift', () async {
      expect(await live.processAction({
        'id': 122,
        'entity_type': 'incident_comment',
        'entity_id': '12',
        'action_type': 'create',
        'entity_data': {
          'id': 12,
          'incident_id': 45,
          'user_id': 7,
          'text': 'Сообщение',
          'created_at': '2026-12-01T10:05:00Z',
        },
      }), isTrue);
      await scope.pump();
      expect(inTransaction, [false]);
    });
  });

  test('D1. Перенос ЛС атомарно меняет JSON и индекс дома', () async {
    await seedAccount();
    expect(await sync.processAction(account(101, 20)), isTrue);
    expect(
      (await cache.getRecord(OfflineCollections.account, '7'))?['location_id'],
      20,
    );
    expect(await countAt(10), 0);
    expect(await countAt(20), 1);
  });

  test(
    'D2. Первый ЛС после прогрева пустой коллекции появляется в кэше',
    () async {
      await cache.markWarmed('accounts');
      expect(await countAt(10), 0);
      expect(
        await sync.processAction(account(101, 10, action: 'create')),
        isTrue,
      );
      expect(await countAt(10), 1);
      expect(await cursor(), 101);
    },
  );

  test(
    'D3. При сверке с пустым списком последний дом удаляется из Drift',
    () async {
      await repo.upsertSavedLocations([
        SavedLocationResponse(
          id: 10,
          name: 'Дом',
          latitude: 55.0,
          longitude: 37.0,
          createdAt: '2026-01-01T00:00:00Z',
        ),
      ]);
      await repo.reconcileSavedLocations(const []);
      expect(await db.select(db.savedLocations).get(), isEmpty);
    },
  );

  test('D4. Массовый повтор сохраняет конфликт и исходную версию', () async {
    const base = '2026-01-01T00:00:00Z';
    await repo.enqueueChange(
      entityType: 'account',
      entityId: 7,
      actionType: 'update',
      payload: {'location_id': 20},
      baseVersion: base,
    );
    final item = (await repo.getPendingChanges()).single;
    expect(
      SyncRepository.decodePayload(item)[SyncRepository.baseVersionField],
      base,
    );
    await repo.updatePendingStatus(item.id, 'conflict');
    await repo.retryAllFailed();
    expect(await repo.getPendingChanges(), isEmpty);
    final next = (await repo.getPendingChangeById(item.id))!;
    expect(next.syncStatus, 'conflict');
    expect(
      SyncRepository.decodePayload(next)[SyncRepository.baseVersionField],
      base,
    );
  });

  test('D5. Повтор неполного события снова возвращает false', () async {
    final event = account(101, 10)..remove('action_type');
    expect(await sync.processAction(event), isFalse);
    expect(await sync.processAction(event), isFalse);
    expect(await cursor(), isNull);
  });

  test('D6. HTTP-курсор останавливается на неполном событии', () async {
    await seedAccount();
    await replay(101, [account(101, 20)..remove('action_type')]);
    expect(
      (await cache.getRecord(OfflineCollections.account, '7'))?['location_id'],
      10,
    );
    expect(await cursor(), isNull);
  });

  test('D7. Поздняя HTTP-страница сохраняет курсор и более новый ЛС', () async {
    await seedAccount();
    await replay(
      101,
      [account(101, 20)],
      whileLoading: () async {
        await sync.processAction(account(102, 30));
      },
    );
    expect(sync.lastWSActionLogId, 102);
    expect(await cursor(), 102);
    expect(await repo.getSyncCursor(SyncService.replayKey), 101);
    expect(
      (await cache.getRecord(OfflineCollections.account, '7'))?['location_id'],
      30,
    );
  });

  test('D8. Запрос ACK поступает после применения события', () async {
    await seedAccount();
    await sync.start();
    ws.input.add({
      'type': 'action_sync',
      'msg_id': 'm1',
      'data': account(101, 20),
    });
    expect(ws.ackRequests, isEmpty);
    // Reserve ordering synchronously. ACK still waits for the Drift commit.
    expect(sync.started, isTrue);
    expect(
      await sync.applied.future.timeout(const Duration(seconds: 5)),
      isTrue,
    );
    expect(await cursor(), 101);
    expect(ws.ackRequests, ['m1']);
  });

  group('Неполная история инцидента при запуске', () {
    const path = '/api/v1/incidents/27';
    Map<String, dynamic> change(int sequence, Map<String, dynamic> data) => {
      'id': sequence,
      'entity_type': 'incident',
      'entity_id': '27',
      'action_type': sequence == 101 ? 'create' : 'update',
      'entity_data': data,
    };
    final create = change(101, {
      'id': 27, 'title': 'Старая карточка', 'status': 'open', 'boiler_house_id': null,
    });
    final edit = change(102, {
      'id': 27, 'title': null, 'status': "{'old': 'open', 'new': 'resolved'}", 'boiler_house_id': null,
    });
    const removed = {
      'id': 3101, 'entity_type': 'incident', 'entity_id': '27', 'action_type': 'delete',
    };

    test('архивное создание до следующей страницы удаления не создаёт активную карточку', () async {
      server.on('GET', path, (_) => const FakeReply(404));
      server.on('GET', '/api/v1/incidents/', (_) => const FakeReply(200, []));
      await container.read(incidentServiceProvider).getAllIncidents();
      expect(repo.hasInstalledSnapshot('incident'), isTrue);
      await replay(1001, [create, edit]);
      expect(await repo.watchAllIncidents().first, isEmpty);
      expect(await repo.getSyncCursor(SyncService.replayKey), 1001);
      expect(await repo.getSyncCursor('realtime:row:incident:27'), 102);
      expect(server.requests.last.extra[offlineNoStoreExtraKey], isTrue);
      final count = server.calls.length;
      await replay(3101, [edit, removed]);
      expect(await repo.watchAllIncidents().first, isEmpty);
      expect(server.calls, hasLength(count));
      expect(await cursor(), 3101);
    });

    test('при обрыве не откатывает статус, после возврата применяет полную карточку', () async {
      await repo.upsertIncidents([
        IncidentResponse.fromJson({'id': 27, 'title': 'Из базы', 'status': 'resolved'}),
      ]);
      server.on('GET', path, (_) => const FakeReply.offline());
      expect(await sync.processAction(edit), isFalse);
      expect(await cursor(), isNull);
      expect((await repo.watchIncidentById(27).first)?.status, IncidentStatus.resolved);
      server.on('GET', path, (_) => const FakeReply(200, {
        'id': 27, 'title': 'Получено', 'status': 'closed', 'created_at': '2026-01-01T10:00:00Z',
      }));
      expect(await sync.processAction(edit), isTrue);
      expect((await repo.watchIncidentById(27).first)?.status, IncidentStatus.closed);
      expect((await repo.watchIncidentById(27).first)?.title, 'Получено');
      expect(await cursor(), 102);
      expect(await sync.processAction(create), isTrue);
      expect(server.calls, ['GET $path', 'GET $path']);
    });

    test('один ID не подтверждает создание, несоответствие ответа не сдвигает курсор', () async {
      final stub = change(101, {'id': 27});
      for (final data in [{'id': 28, 'status': 'open'}, {'id': 27}]) {
        server.on('GET', path, (_) => FakeReply(200, data));
        expect(await sync.processAction(stub), isFalse);
        expect(await cursor(), isNull);
        expect(await repo.watchAllIncidents().first, isEmpty);
      }
      server.on('GET', path, (_) => const FakeReply(403));
      expect(await sync.processAction(stub), isTrue);
      expect(await cursor(), 101);
      expect(await repo.watchAllIncidents().first, isEmpty);
    });

    test('правка между запросом и ответом 404 сохраняется локально', () async {
      await repo.upsertIncidents([
        IncidentResponse.fromJson({'id': 27, 'title': 'Локальная версия', 'status': 'open'}),
      ]);
      container.read(dioProvider).interceptors.add(InterceptorsWrapper(
        onRequest: (options, handler) async {
          await repo.enqueueChange(
            entityType: 'incident', entityId: 27, actionType: 'update',
            payload: {'title': 'Локальная версия'},
          );
          handler.next(options);
        },
      ));
      server.on('GET', path, (_) => const FakeReply(404));
      expect(await sync.processAction(edit), isTrue);
      expect((await repo.watchIncidentById(27).first)?.title, 'Локальная версия');
      expect(await repo.pendingIds('incident'), {27});
      expect(await repo.getSyncCursor('realtime:row:incident:27'), isNull);
    });

    test('полная карточка без заголовка устанавливается без дополнительного запроса', () async {
      expect(await sync.processAction(change(101, {
        'id': 27, 'status': 'in_progress', 'title': null, 'created_at': '2026-01-01T10:00:00Z',
      })), isTrue);
      expect((await repo.watchIncidentById(27).first)?.status, IncidentStatus.inProgress);
      expect(server.calls, isEmpty);
    });

    test('удаление при повторе не стирает конфликт офлайн-редактирования', () async {
      await repo.upsertIncidents([
        IncidentResponse.fromJson({'id': 27, 'title': 'Локальная правка', 'status': 'open'}),
      ]);
      await repo.enqueueChange(
        entityType: 'incident', entityId: 27, actionType: 'update', payload: {'title': 'Локальная правка'},
      );
      final item = (await repo.getPendingChanges()).single;
      await repo.updatePendingStatus(item.id, 'conflict');
      server.on('GET', path, (_) => const FakeReply(404));
      await replay(3101, [edit, removed]);
      expect((await repo.watchIncidentById(27).first)?.title, 'Локальная правка');
      expect((await repo.getPendingChangeById(item.id))?.syncStatus, 'conflict');
      expect(await repo.getSyncCursor(SyncService.replayKey), 3101);
    });
  });

  test('D9. Ошибка разбора тела инцидента останавливает курсор', () async {
    await replay(101, [
      {
        'id': 101,
        'entity_type': 'incident',
        'entity_id': '5',
        'action_type': 'create',
        'entity_data': {
          'id': {'unexpected': true},
        },
      },
    ]);
    expect(await db.select(db.incidents).get(), isEmpty);
    expect(await cursor(), isNull);
  });

  test('Занятый архив не задерживает создание и правку инцидента по WS', () async {
    await cache.markWarmed('payment_documents');
    final started = Completer<void>();
    final release = Completer<void>();
    final dio = container.read(dioProvider);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) async {
      if (options.path == '/payment-documents/') {
        started.complete();
        await release.future;
      }
      handler.next(options);
    }));
    server.on('GET', '/api/v1/payment-documents/', (_) => const FakeReply(200, {'items': []}));
    await sync.start();
    void deliver(int id, String type, String action) {
      ws.input.add({
        'type': 'action_sync',
        'msg_id': 'm$id',
        'data': {
          'id': id,
          'action_type': action,
          'entity_type': type,
          'entity_id': type == 'incident' ? 5 : 0,
          if (type == 'incident') 'entity_data': {'id': 5, 'title': 'Версия $id'},
        },
      });
    }

    final bus = container.read(realtimeEventBusProvider);
    final documentsDone = bus.onEntity('payment_document').first;
    deliver(101, 'payment_document', 'reload');
    await started.future.timeout(const Duration(seconds: 3));
    try {
      final incidentDone = bus.onEntity('incident').take(2).toList();
      deliver(102, 'incident', 'create');
      deliver(103, 'incident', 'update');
      await incidentDone.timeout(const Duration(seconds: 3));
      expect((await repo.watchAllIncidents().first).single.title, 'Версия 103');
      expect(ws.ackRequests, ['m102', 'm103']);
      expect(await repo.getSyncCursor(SyncService.replayKey), 0);
    } finally {
      release.complete();
      await documentsDone.timeout(const Duration(seconds: 3));
    }
    expect(await cursor(), 103);
    expect(ws.ackRequests, ['m102', 'm103', 'm101']);
  });

  test('Маркер ГИС без v3 обновляет ЛС и сохраняет локальный архив', () async {
    await seedAccount();
    await cache.putRecords('payment_document', [
      const OfflineRecord('9', {
        'id': 9, 'account_id': 7, 'location_id': 10, 'account_number': ' ', 'ownership_share': '1/2',
      }, parentId: 7),
    ]);
    server.on('GET', '/api/v1/accounts/', (_) => const FakeReply(200, [
      {'id': 7, 'location_id': 10, 'phone': '123', 'account_number': 'ACC-7'},
    ]));
    await replay(101, [
      {
        'id': 101,
        'entity_type': 'account',
        'action_type': 'reload',
        'entity_id': 0,
        'changes': {'gis_appeal_import': true},
      },
    ]);
    expect((await cache.getRecord('account', '7'))?['phone'], '123');
    expect(await cache.getRecord('payment_document', '9'), isNotNull);
    expect(server.calls, ['GET /api/v1/sync/status', 'GET /api/v1/accounts/']);
  });

  test('Баннер перепроверяет статус по HTTP и не подтверждает события сокета', () async {
    final rights = container.read(permissionStateProvider.notifier) as _Permissions;
    final changes = <RealtimeDomainEvent>[];
    final sub = container.read(realtimeEventBusProvider).onEntity('incident').listen(changes.add);
    addTearDown(sub.cancel);
    await repo.upsertIncidents([IncidentResponse.fromJson({'id': 5, 'status': 'open'})]);
    server.on('GET', '/api/v1/incidents/5', (_) =>
        const FakeReply(200, {'id': 5, 'status': 'resolved'}));
    Future<void> refresh() => sync.refreshNotifiedIncident(5, current: () => true);
    await refresh();
    rights.incidentScope(true);
    await sync.refreshNotifiedIncident(5, current: () => false);
    await sync.refreshNotifiedIncident(-1, current: () => true);
    expect(server.calls, isEmpty);
    await Future.wait([refresh(), refresh()]);
    await Future<void>.delayed(Duration.zero);
    expect(server.calls, ['GET /api/v1/incidents/5']);
    final extras = server.requests.single.extra;
    expect(extras[httpOnlyExtraKey], isTrue);
    expect(extras[offlineNoStoreExtraKey], isTrue);
    expect(extras[offlineBypassExtraKey], isTrue);
    expect((await db.select(db.incidents).getSingle()).status, 'resolved');
    expect(changes.single.entityIdInt, 5);
    expect(await repo.getSyncCursor('realtime:row:incident:5'), isNull);
    expect(ws.ackRequests, isEmpty);
  });

  test('Завершение во время запроса о создании вызывает одну повторную сверку', () async {
    (container.read(permissionStateProvider.notifier) as _Permissions).incidentScope(true);
    Future<void> refresh() => sync.refreshNotifiedIncident(5, current: () => true);
    late final Future<void> closed;
    late final Future<void> repeated;
    server.on('GET', '/api/v1/incidents/5', (_) {
      if (server.calls.length == 1) {
        closed = refresh();
        repeated = refresh();
        return const FakeReply(200, {'id': 5, 'status': 'open'});
      }
      return const FakeReply(200, {'id': 5, 'status': 'resolved'});
    });
    await refresh();
    await Future.wait([closed, repeated]);
    expect(server.calls, ['GET /api/v1/incidents/5', 'GET /api/v1/incidents/5']);
    expect((await db.select(db.incidents).getSingle()).status, 'resolved');
    expect(ws.ackRequests, isEmpty);
  });

  test('Смена пользователя, отзыв прав и локальная правка при получении баннера', () async {
    final rights = container.read(permissionStateProvider.notifier) as _Permissions;
    rights.incidentScope(true);
    var same = true;
    final edits = <void Function()>[() => same = false, () => rights.incidentScope(false), () {}];
    server.on('GET', '/api/v1/incidents/5', (_) {
      edits.removeAt(0)();
      return const FakeReply(200, {'id': 5, 'status': 'resolved'});
    });
    Future<void> refresh() => sync.refreshNotifiedIncident(5, current: () => same);
    await refresh();
    same = true;
    await refresh();
    expect(await db.select(db.incidents).get(), isEmpty);
    rights.incidentScope(true);
    await repo.upsertIncidents([IncidentResponse.fromJson({'id': 5, 'status': 'open'})]);
    await repo.updateIncidentOffline(IncidentUpdate(id: 5, title: 'В работе'));
    await refresh();
    final saved = await db.select(db.incidents).getSingle();
    expect(saved.status, 'open');
    expect(saved.type, 'В работе');
    expect(await repo.pendingIds('incident'), contains(5));
  });

  test('Широкий пакет без ID обновляет журнал и документы только перенесённого ЛС', () async {
    await seedAccount();
    await cache.putRecords('payment_document', [
      for (final id in [7, 8])
        OfflineRecord('$id', {'id': id, 'account_id': id, 'location_id': 10}, parentId: id),
    ]);
    server.on('GET', '/api/v1/accounts/', (_) => const FakeReply(200, [
      {'id': 7, 'location_id': 10, 'phone': '123'},
      {'id': 8, 'location_id': 11},
    ]));
    server.on('GET', '/api/v1/incidents/', (_) => const FakeReply(200, [{'id': 42}]));
    server.on('GET', '/api/v1/payment-documents/', (_) => const FakeReply(200, {
      'items': [{'id': 8, 'account_id': 8, 'location_id': 11}],
    }));
    await sync.applyCommittedScopes({'account', 'incident'}, recovery: false);
    final requests = server.requests.where((r) => r.path == '/payment-documents/');
    expect(requests.single.queryParameters['account_id'], 8);
    expect((await cache.getRecord('payment_document', '7'))?['location_id'], 10);
    expect((await cache.getRecord('payment_document', '8'))?['location_id'], 11);
    expect((await db.select(db.incidents).getSingle()).backendId, 42);
  });

  test('Явное изменение ПД в общем пакете сохраняет сверку платёжного архива', () async {
    await cache.markWarmed('payment_documents');
    server.on('GET', '/api/v1/incidents/', (_) => const FakeReply(200, []));
    server.on('GET', '/api/v1/payment-documents/', (_) => const FakeReply(200, {
      'items': [{'id': 8, 'account_id': 8, 'total_paid': 17}],
    }));
    await sync.applyCommittedScopes({'account', 'incident', 'payment_document'}, recovery: true);
    expect((await cache.getRecord('payment_document', '8'))?['total_paid'], 17);
  });

  test('Адресное обновление прав не передаёт чужие данные в шину экранов', () async {
    await TenantService.setOrganization(10);
    addTearDown(TenantService.clear);
    await container.read(offlineIdentityProvider.notifier).activate(7);
    final events = <RealtimeDomainEvent>[];
    final sub = container.read(realtimeEventBusProvider).onEntity('user_permission').listen(events.add);
    addTearDown(sub.cancel);
    await sync.start();
    ws.permissions.add({'organization_id': 11, 'user_id': 7});
    ws.permissions.add({'organization_id': 10, 'user_id': 8});
    ws.permissions.add({'organization_id': 10, 'user_id': 7});
    container.read(tokenRefreshCoordinatorProvider).invalidateSession();
    ws.permissions.add({'organization_id': 10, 'user_id': 7});
    await Future<void>.delayed(Duration.zero);
    expect(events.single.organizationId, 10);
    expect(events.single.entityIdInt, 7);
  });

  void confirmPermissions() {
    final grants = container.read(permissionStateProvider).permissions;
    server.on('GET', '/api/v1/permissions/me', (_) => FakeReply(200, {
      'version': 1,
      'permissions': {...grants, PermissionKey.accountRead: false},
    }));
  }

  test('Событие v3 не обходит ожидающую смену прав из action_sync', () async {
    confirmPermissions();
    final started = Completer<void>();
    final release = Completer<void>();
    await cache.markWarmed('payment_documents');
    container.read(dioProvider).interceptors.add(InterceptorsWrapper(onRequest: (options, handler) async {
      if (options.path == '/payment-documents/') {
        started.complete();
        await release.future;
      }
      handler.next(options);
    }));
    server.on('GET', '/api/v1/payment-documents/', (_) => const FakeReply(200, {'items': []}));
    server.on('GET', '/api/v1/incidents/5', (_) => const FakeReply(200, {'id': 5}));
    final events = <String>[];
    final sub = container.read(realtimeEventBusProvider).all.listen((e) => events.add(e.entityType));
    addTearDown(sub.cancel);
    await sync.start();
    ws.input.add({
      'type': 'action_sync',
      'data': {'id': 101, 'entity_type': 'payment_document', 'entity_id': 0, 'action_type': 'reload'},
    });
    await started.future.timeout(const Duration(seconds: 3));
    ws.input.add({
      'type': 'action_sync',
      'data': {'id': 102, 'entity_type': 'user_permission', 'entity_id': 1, 'action_type': 'update'},
    });
    final applied = sync.applyCommittedScopes(
      {'incident'},
      entityIds: {'incident': {'5'}},
      actionHead: 102,
      recovery: false,
    );
    release.complete();
    await applied.timeout(const Duration(seconds: 3));
    await Future<void>.delayed(Duration.zero);
    expect(events, ['payment_document', 'user_permission', 'incident']);
    expect(server.calls.where((call) => call == 'GET /api/v1/permissions/me'), hasLength(1));
    expect(container.read(permissionCheckProvider), PermissionCheck.confirmed);
    expect(container.read(permissionStateProvider).version, 1);
    expect(container.read(permissionStateProvider).hasPermission(PermissionKey.accountRead), isFalse);
  });

  test('После отказа проверки прав v3 не применяет старый снимок до повтора', () async {
    server.on('GET', '/api/v1/permissions/me', (_) => const FakeReply(503));
    server.on('GET', '/api/v1/incidents/5', (_) => const FakeReply(200, {'id': 5}));
    final events = <String>[];
    final sub = container.read(realtimeEventBusProvider).all.listen((e) => events.add(e.entityType));
    addTearDown(sub.cancel);
    await sync.start();
    final message = {
      'msg_id': 'change',
      'type': 'action_sync',
      'data': {'id': 102, 'entity_type': 'user_permission', 'entity_id': 1, 'action_type': 'update'},
    };
    Future<void> applyIncident() => sync.applyCommittedScopes(
      {'incident'},
      entityIds: {'incident': {'5'}},
      actionHead: 102,
      recovery: false,
    );
    ws.input.add(message);
    await expectLater(applyIncident(), throwsStateError);
    expect(await sync.applied.future, isFalse);
    expect(container.read(permissionCheckProvider), PermissionCheck.failed);
    expect(ws.ackRequests, isEmpty);
    expect(events, isEmpty);
    expect(server.calls, isNot(contains('GET /api/v1/incidents/5')));
    expect(await repo.getSyncCursor('realtime:row:user_permission:1'), isNull);
    expect(await repo.getSyncCursor('realtime:row:incident:5'), isNull);

    confirmPermissions();
    ws.input.add(message);
    await applyIncident();
    await Future<void>.delayed(Duration.zero);
    expect(container.read(permissionCheckProvider), PermissionCheck.confirmed);
    expect(ws.ackRequests, ['change']);
    expect(events, ['user_permission', 'incident']);
    expect(await repo.getSyncCursor('realtime:row:user_permission:1'), 102);
  });

  test('Без повтора WS следующий пакет v3 требует свежего подтверждения один раз', () async {
    server.on('GET', '/api/v1/permissions/me', (_) => const FakeReply(503));
    expect(await sync.processAction({
      'id': 102, 'entity_type': 'user_permission', 'entity_id': 1, 'action_type': 'update',
    }), isFalse);
    confirmPermissions();
    for (final head in [103, 104]) {
      await sync.applyCommittedScopes({'action_log'}, actionHead: head, recovery: false);
    }
    expect(server.calls.where((call) => call == 'GET /api/v1/permissions/me'), hasLength(2));
    expect(container.read(permissionCheckProvider), PermissionCheck.confirmed);
    expect(container.read(permissionStateProvider).hasPermission(PermissionKey.accountRead), isFalse);
    expect(await repo.getSyncCursor('realtime:row:user_permission:1'), isNull);
  });

  test(
    'Удаление защищено от запоздалой страницы даже после смены исполнителя',
    () async {
      await seedAccount();
      expect(
        await sync.processAction(account(103, 10, action: 'delete')),
        isTrue,
      );
      final second = DataSyncService(container.read(_ref), repo, ws, device);
      addTearDown(second.dispose);
      expect(
        await second.processAction(account(101, 20, action: 'create')),
        isTrue,
      );
      expect(await cache.getRecord(OfflineCollections.account, '7'), isNull);
    },
  );

  test(
    'Ошибка WS запрашивает восстановление, повтор с тем же msg_id применяется',
    () async {
      await seedAccount();
      await sync.start();
      final missed = sync.recoveryRequests.first;
      ws.input.add({
        'type': 'action_sync',
        'msg_id': 'm2',
        'data': account(100, 10)..remove('action_type'),
      });
      await missed.timeout(const Duration(seconds: 3));
      expect(ws.ackRequests, isEmpty);
      ws.input.add({
        'type': 'action_sync',
        'msg_id': 'm2',
        'data': account(100, 20),
      });
      final done = sync.recoveryRequests.first;
      ws.input.add({'type': 'action_sync', 'msg_id': 'm3', 'data': {}});
      await done.timeout(const Duration(seconds: 3));
      expect(ws.ackRequests, ['m2']);
      expect(await countAt(20), 1);
    },
  );

  test('Проекция и версия откатываются при отказе записи в Drift', () async {
    await seedAccount();
    await db.customStatement(
      "CREATE TRIGGER reject_cursor BEFORE INSERT ON sync_metadata BEGIN SELECT RAISE(ABORT, 'retry'); END",
    );
    expect(await sync.processAction(account(101, 20)), isFalse);
    expect(await countAt(10), 1);
    await db.customStatement("DROP TRIGGER reject_cursor");
    expect(await sync.processAction(account(101, 20)), isTrue);
    expect(await countAt(20), 1);
  });

  test('Ответ GET до события не возвращает устаревшие данные в кэш', () async {
    await seedAccount();
    final token = cache.version('/accounts/7');
    await sync.processAction(account(102, 30));
    final written = await cache.saveIfCurrent(
      '/accounts/7',
      token,
      seedAccount,
    );
    expect(written, isFalse);
    expect(await countAt(30), 1);
  });
  test(
    'v3 обновляет только выбранный ЛС, затем публикует reload, опоздавшая v2 не откатывает',
    () async {
      await seedAccount();
      await cache.putHttp('docs', '/payment-documents/', '[]', 200);
      server.on(
        'GET',
        '/api/v1/accounts/7',
        (_) => const FakeReply(200, {'id': 7, 'location_id': 40}),
      );
      final signal = container.read(realtimeEventBusProvider).all.first;
      await sync.applyCommittedScopes(
        {'account'},
        recovery: false,
        entityIds: {
          'account': {'7'},
        },
      );
      final reload = await signal;
      expect(reload.entityType, 'account');
      expect(reload.affectedScopes, ['account']);
      expect(reload.isBulkReload, isTrue);
      expect(server.calls, [
        'GET /api/v1/sync/status',
        'GET /api/v1/accounts/7',
      ]);
      expect(await cache.getHttp('docs'), isNull);
      expect(await countAt(40), 1);
      await sync.processAction(account(102, 20));
      expect(await countAt(40), 1);
      await sync.processAction(account(104, 20));
      expect(await countAt(20), 1);
    },
  );

  test(
    'v3 не блокируется на недоступной карточке, но не подтверждает тайм-аут',
    () async {
      await seedAccount();
      await cache.markWarmed('accounts');
      server.on('GET', '/api/v1/accounts/7', (_) => const FakeReply(403));
      server.on(
        'GET',
        '/api/v1/accounts/8',
        (_) => const FakeReply(200, {'id': 8, 'location_id': 50}),
      );
      await sync.applyCommittedScopes(
        {'account'},
        recovery: true,
        entityIds: {
          'account': {'7', '8'},
        },
      );
      expect(await countAt(10), 0);
      expect(await countAt(50), 1);
      server.on('GET', '/api/v1/accounts/8', (_) => const FakeReply.offline());
      await expectLater(
        sync.applyCommittedScopes(
          {'account'},
          recovery: true,
          entityIds: {
            'account': {'8'},
          },
        ),
        throwsA(isA<DioException>()),
      );
      expect(await countAt(50), 1);
      server.on('GET', '/api/v1/accounts/8', (_) => const FakeReply(404));
      await sync.applyCommittedScopes(
        {'account'},
        recovery: true,
        entityIds: {
          'account': {'8'},
        },
      );
      expect(await countAt(50), 0);
    },
  );

  test(
    'v3 запрет чтения снимает локальную копию справочника без запроса',
    () async {
      await cache.putRecords('user', [
        const OfflineRecord('1', {'id': 1}),
      ]);
      await sync.applyCommittedScopes({'user'}, recovery: true);
      expect(server.calls, isNot(contains('GET /api/v1/users/')));
      expect(await cache.getRecord('user', '1'), isNull);
    },
  );

  test(
    'v3 удаление ПД восстанавливает предыдущий период для того же ЛС',
    () async {
      await cache.putRecords('payment_document', [
        const OfflineRecord('32', {'id': 32, 'account_id': 7}, parentId: 7),
        const OfflineRecord('33', {'id': 33, 'account_id': 8}, parentId: 8),
      ]);
      server.on(
        'GET',
        '/api/v1/payment-documents/32',
        (_) => const FakeReply(404),
      );
      server.on('GET', '/api/v1/payment-documents/', (request) {
        expect(request.queryParameters['account_id'], 7);
        expect(request.queryParameters['latest_only'], true);
        return const FakeReply(200, {
          'items': [
            {'id': 31, 'account_id': 7},
          ],
        });
      });
      await sync.applyCommittedScopes(
        {'payment_document', 'cashier_operation'},
        recovery: false,
        entityIds: {
          'payment_document': {'32'},
          'cashier_operation': {'99'},
        },
      );
      expect(await cache.getRecord('payment_document', '32'), isNull);
      expect(await cache.getRecord('payment_document', '33'), isNotNull);
      expect(await cache.getRecord('payment_document', '31'), isNotNull);
      expect(server.calls.where((call) => call.contains('/99')), isEmpty);
    },
  );

  test(
    'v3 прерванный прогрев не заменяет старые записи первой страницей',
    () async {
      await seedAccount();
      server.on('GET', '/api/v1/accounts/', (request) {
        if (request.queryParameters['skip'] != 0) return const FakeReply(503);
        return FakeReply(
          200,
          List.generate(1000, (index) => {'id': index + 1, 'location_id': 70}),
        );
      });
      await expectLater(
        sync.applyCommittedScopes({'account'}, recovery: true),
        throwsA(isA<DioException>()),
      );
      expect(await countAt(10), 1);
      expect(await countAt(70), 0);
      expect((await db.select(db.cachedRecords).get()).length, 1);
      server.on('GET', '/api/v1/accounts/', (_) => const FakeReply(200, []));
      await sync.applyCommittedScopes({'account'}, recovery: true);
      expect(await cache.hasCollection('account'), isTrue);
      expect(await countAt(10), 0);
    },
  );

  test(
    'v3 полная сверка оставляет временные объекты и неотправленные правки',
    () async {
      await seedAccount();
      await cache.putRecords('account', [
        const OfflineRecord('-1', {'id': -1, 'location_id': 10}, parentId: 10),
        const OfflineRecord('8', {'id': 8, 'location_id': 11}, parentId: 11),
      ]);
      await repo.enqueueChange(
        entityType: 'account',
        entityId: 7,
        actionType: 'update',
        payload: {'location_id': 10},
      );
      server.on(
        'GET',
        '/api/v1/accounts/',
        (_) => const FakeReply(200, [
          {'id': 7, 'location_id': 15},
        ]),
      );
      await sync.applyCommittedScopes({'system'}, recovery: true);
      expect(await countAt(10), 2);
      expect(await countAt(11), 0);
      expect(await countAt(15), 0);
      expect(await repo.getPendingChanges(), hasLength(1));
    },
  );

  test('Запоздалый GET не отменяет отправку в открытом чате', () async {
    final old = {
      'id': 7, 'incident_id': 88, 'text': 'До отправки',
      'created_at': '2026-12-28T12:01:00Z',
    };
    final sent = {...old, 'id': 8, 'text': 'Аууу'};
    await repo.replaceChatHistory(88, [IncidentComment.fromJson(old)]);
    var reads = 0;
    container.read(dioProvider).interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        if (options.path != '/incidents/88/comments/') return handler.next(options);
        if (++reads == 1) {
          await repo.saveConfirmedComment(IncidentComment.fromJson(sent));
        }
        handler.resolve(Response(
          requestOptions: options, statusCode: 200,
          data: [old, if (reads > 1) sent],
        ));
      },
    ));
    await sync.applyCommittedScopes({'incident_comment'}, recovery: true);
    expect(reads, 2);
    expect((await repo.watchComments(88).first).map((row) => row.id), [7, 8]);
  });

  test(
    'v3 снимок чата удаляет только серверные сообщения и защищён от старой страницы',
    () async {
      final comment = {
        'id': 10,
        'incident_id': 7,
        'text': 'старое',
        'created_at': '2026-01-01T12:12:12Z',
      };
      await repo.upsertComments(7, [
        IncidentComment.fromJson(comment),
        IncidentComment.fromJson({...comment, 'id': -1}),
      ]);
      await repo.saveChatSyncedAt(7, DateTime.now());
      server.on(
        'GET',
        '/api/v1/incidents/7/comments/',
        (_) => FakeReply(200, [
          {...comment, 'id': 12},
        ]),
      );
      await sync.applyCommittedScopes({'incident_comment'}, recovery: true);
      await sync.processAction({
        'id': 102,
        'entity_type': 'incident_comment',
        'entity_id': '10',
        'action_type': 'create',
        'entity_data': comment,
      });
      expect(
        (await db.select(db.incidentComments).get())
            .map((c) => c.backendId)
            .toSet(),
        {-1, 12},
      );
    },
  );

  test(
    'Инциденты загружаются до конца и сверяются после последней страницы',
    () async {
      server.on('GET', '/api/v1/incidents/', (request) {
        final skip = request.queryParameters['skip'] as int;
        return FakeReply(
          200,
          List.generate(skip == 0 ? 1000 : 1, (i) => {'id': skip + i + 1}),
        );
      });
      final rows = await container
          .read(incidentServiceProvider)
          .getAllIncidents();
      expect(rows, hasLength(1001));
      expect(server.calls, hasLength(2));
      expect(await db.select(db.incidents).get(), hasLength(1001));
    },
  );

  test(
    'Поздний одиночный GET и 404 не меняют более новый результат WS',
    () async {
      final dio = container.read(dioProvider);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            await sync.processAction({
              'id': 100,
              'entity_type': 'incident',
              'entity_id': '5',
              'action_type': 'update',
              'entity_data': {'id': 5, 'title': 'новее'},
            });
            handler.next(options);
          },
        ),
      );
      server.on('GET', '/api/v1/incidents/5', (_) => const FakeReply(404));
      await expectLater(
        container.read(incidentServiceProvider).getIncident(5),
        throwsA(isA<DioException>()),
      );
      expect((await db.select(db.incidents).get()).single.backendId, 5);
    },
  );

  testWidgets(
    'Конфликт сравнивается на экране и повторяется только с проверенной версией',
    (tester) async {
      (container.read(permissionStateProvider.notifier) as _Permissions).allowAccountEdit();
      const version = '2026-01-01T00:00:00.826534Z';
      final row = await tester.runAsync(() async {
        await repo.enqueueChange(
          entityType: 'account',
          entityId: 7,
          actionType: 'update',
          payload: {'fio': 'Моя фамилия', '_idem': 'old'},
          baseVersion: '2025-01-01T00:00:00Z',
        );
        final item = (await repo.getPendingChanges()).single;
        await repo.updatePendingStatus(item.id, 'conflict');
        expect(await repo.retryPendingChange(item.id), isFalse);
        return repo.getPendingChangeById(item.id);
      });
      server.on(
        'GET',
        '/api/v1/accounts/7',
        (_) => const FakeReply(200, {
          'id': 7,
          'fio': 'Текущая фамилия',
          'updated_at': version,
        }),
      );
      late Future<bool> result;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () {
                    result = retryWithConflictReview(context, ref, row!);
                  },
                  child: const Text('Сравнить'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Сравнить'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Текущая фамилия'), findsOneWidget);
      expect(find.textContaining('Моя фамилия'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(await result, isFalse);
      await tester.tap(find.text('Сравнить'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Применить мою правку'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        expect(await result, isTrue);
        final payload = SyncRepository.decodePayload(
          (await repo.getPendingChanges()).single,
        );
        expect(payload['_base'], version);
        expect(payload['_idem'], isNot('old'));
      });
    },
  );

  test(
    'v3 восстановление смены эпохи сбрасывает старые маркеры ActionLog',
    () async {
      await seedAccount();
      await sync.processAction(account(900, 80));
      server.on(
        'GET',
        '/api/v1/accounts/',
        (_) => const FakeReply(200, [
          {'id': 7, 'location_id': 10},
        ]),
      );
      await sync.applyCommittedScopes({'system'}, recovery: true);
      expect(await countAt(10), 1);
      expect(await cursor(), 103);
      expect(await repo.getSyncCursor(SyncService.replayKey), 103);
      await sync.processAction(account(104, 30));
      expect(await countAt(30), 1);
    },
  );

  test(
    'v3 снимок дома и котельной убирает последнюю фотографию после разрыва',
    () async {
      final row = {
        'id': 10,
        'address': 'Объект',
        'name': 'Дом',
        'latitude': 55.0,
        'longitude': 37.0,
        'created_at': '2026-01-01T00:00:00Z',
        'photos': <Map<String, dynamic>>[
          {'id': 26, 'url': 'a.jpg'},
        ],
      };
      for (final path in ['/api/v1/locations/10', '/api/v1/boiler-houses/10']) {
        server.on('GET', path, (_) => FakeReply(200, row));
      }
      Future<void> load() => sync.applyCommittedScopes(
        {
          'saved_location',
          'saved_location_photo',
          'boiler_house',
          'boiler_house_photo',
        },
        recovery: true,
        entityIds: {
          'saved_location': {'10'},
          'boiler_house': {'10'},
        },
      );
      await load();
      expect((await repo.watchHousePhotos(10).first).single.id, 26);
      expect((await repo.watchBoilerPhotos(10).first).single.id, 26);
      row['photos'] = <Map<String, dynamic>>[];
      await load();
      await sync.processAction({
        'id': 102,
        'entity_type': 'saved_location_photo',
        'entity_id': '26',
        'action_type': 'create',
        'entity_data': {'id': 26, 'url': 'a.jpg', 'entity_id': 10},
      });
      expect(await repo.watchHousePhotos(10).first, isEmpty);
      expect(await repo.watchBoilerPhotos(10).first, isEmpty);
    },
  );

  test('Кэш при ответе GET дома сохраняет локальный перенос ЛС', () async {
    await seedAccount();
    await repo.enqueueChange(
      entityType: 'account',
      entityId: 7,
      actionType: 'update',
      payload: {'location_id': 10},
    );
    await OfflineResolver.absorb(cache, '/accounts', {'location_id': '10'}, []);
    await OfflineResolver.absorb(cache, '/accounts/7', {}, {
      'id': 7,
      'location_id': 20,
    });
    expect(await countAt(10), 1);
    expect(await countAt(20), 0);
  });

  test(
    'Сводка оборудования не перезаписывает слоты с локальной правкой',
    () async {
      const local = BoilerEquipmentUnitModel(
        id: 51,
        localUuid: 'unit',
        boilerHouseId: 12,
        unitType: 'boiler',
        name: 'Моё',
      );
      const remote = BoilerEquipmentUnitModel(
        id: 51,
        localUuid: 'unit',
        boilerHouseId: 12,
        unitType: 'boiler',
        name: 'Чужое',
      );
      await repo.saveEquipmentUnitOffline(local);
      await repo.upsertBoilerHouseEquipmentSummary(
        const BoilerHouseEquipmentSummaryModel(
          boilerHouseId: 12,
          units: [remote],
        ),
      );
      await repo.deleteEquipmentUnitByBackendId(51);
      final unit = (await db.select(db.boilerEquipmentUnitsLocal).get()).single;
      expect(unit.name, 'Моё');
      expect(unit.syncStatus, 'pending');
    },
  );

  group('v3 восстановление финансовых данных после смены прав', () {
    const scopes = {'user_permission', 'action_log', 'network_node'};
    const docs = OfflineCollections.paymentDocument;
    const cash = OfflineCollections.cashierOperation;
    const docInfo = {'count': 1, 'watermark': 'docs-v1'};
    const cashInfo = {'count': 1, 'watermark': 'cash-v1'};
    const manifest = {'payment_documents': docInfo, 'cashier_operations': cashInfo};
    late int cashAmount;

    setUp(() async {
      // Прежняя версия сохраняла ПД без ревизии, а кассу уже через bootstrap.
      cashAmount = 10;
      await cache.putRecords(docs, [
        const OfflineRecord('9', {'id': 9, 'account_id': 7, 'total_paid': 10}, parentId: 7),
      ]);
      await cache.markWarmed('payment_documents_full');
      await cache.putRecords(cash, [
        const OfflineRecord('15', {'id': 15, 'payment_document_id': 9, 'amount': 10}, parentId: 9),
      ]);
      await cache.markWarmed('cashier_operations');
      await cache.saveRevision('cashier_operations', cashInfo);
      server.on('GET', '/api/v1/sync/status', (request) {
        expect(request.queryParameters['cursor_only'], isNull);
        final allowed = container.read(permissionStateProvider).hasPermission(PermissionKey.accountRead);
        return FakeReply(200, {'last_action_id': 103, 'bootstrap_ids': true, 'sections': allowed ? manifest : {}});
      });
      server.on('GET', '/api/v1/sync/bootstrap', (request) {
        final section = request.queryParameters['section'];
        expect(request.queryParameters['cursor'], 0);
        return FakeReply(200, {
          'section': section,
          'items': [
            if (section == 'payment_documents') {'id': 9, 'account_id': 7, 'total_paid': 25},
            if (section == 'cashier_operations') {'id': 15, 'payment_document_id': 9, 'amount': cashAmount},
          ],
          'has_more': false,
        });
      });
    });

    Iterable<Object?> downloads() =>
        server.requests.where((r) => r.path == '/sync/bootstrap').map((r) => r.queryParameters['section']);

    test('ПД без ревизии загружаются один раз, неизменная касса остаётся на устройстве', () async {
      await sync.applyCommittedScopes(scopes, recovery: true, actionHead: 103);
      expect(downloads(), ['payment_documents']);
      expect(server.calls, isNot(contains('GET /api/v1/payment-documents/')));
      expect(await cache.matchesRevision('payment_documents', docInfo), isTrue);
      expect((await cache.getRecord(docs, '9'))?['total_paid'], 25);
      expect((await cache.getRecord(cash, '15'))?['amount'], 10);
    });

    test('когда нет ни одной ревизии, запрашивается полный манифест даже с курсором', () async {
      await cache.purgeRevoked({cash});
      await sync.applyCommittedScopes(scopes, recovery: true, actionHead: 103);
      expect(downloads(), ['payment_documents']);
      expect(await cache.matchesRevision('payment_documents', docInfo), isTrue);
    });

    test('явное событие кассы обновляет операции даже при совпадении ревизии', () async {
      cashAmount = 25;
      await sync.applyCommittedScopes({...scopes, cash}, recovery: true, actionHead: 103);
      expect(downloads(), unorderedEquals(['payment_documents', 'cashier_operations']));
      expect((await cache.getRecord(cash, '15'))?['amount'], 25);
    });

    test('смена прав обновляет вложенные поля ПД даже при совпадении ревизии', () async {
      await cache.putRecords(docs, [
        const OfflineRecord('9', {
          'id': 9,
          'account_id': 7,
          'legal_case': {'id': 17},
        }, parentId: 7),
      ]);
      await cache.saveRevision('payment_documents', docInfo);
      await sync.applyCommittedScopes(scopes, recovery: true, actionHead: 103);
      expect(downloads(), ['payment_documents']);
      expect((await cache.getRecord(docs, '9'))!.containsKey('legal_case'), isFalse);
    });

    test('при отзыве доступа удаляются и полные архивы с совпадающими ревизиями', () async {
      await cache.saveRevision('payment_documents', docInfo);
      expect(await cache.matchesRevision('payment_documents', docInfo), isTrue);
      expect(await cache.matchesRevision('cashier_operations', cashInfo), isTrue);
      (container.read(permissionStateProvider.notifier) as _Permissions).accountAccess(false);
      await sync.applyCommittedScopes(scopes, recovery: true, actionHead: 103);
      expect(downloads(), isEmpty);
      expect(await cache.hasCollection(docs), isFalse);
      expect(await cache.hasCollection(cash), isFalse);
      expect(await cache.warmedAt('payment_documents_full'), isNull);
      expect(await cache.installedProjections({cash, docs}, full: false), isEmpty);
    });
  });

  test(
    'Смена прав очищает недоступные ЛС и повторно загружает их после возврата доступа',
    () async {
      await seedAccount();
      final permissions =
          container.read(permissionStateProvider.notifier) as _Permissions;
      permissions.accountAccess(false);
      await sync.applyCommittedScopes({'user_permission'}, recovery: false);
      expect(await cache.getRecord('account', '7'), isNull);
      expect(server.calls, isNot(contains('GET /api/v1/accounts/')));
      permissions.accountAccess(true);
      server.on(
        'GET',
        '/api/v1/accounts/',
        (_) => const FakeReply(200, [
          {'id': 7, 'location_id': 23},
        ]),
      );
      await sync.applyCommittedScopes({'user_permission'}, recovery: false);
      expect(await countAt(23), 1);
      await sync.applyCommittedScopes({'user_permission'}, recovery: false);
      expect(
        server.calls.where((c) => c == 'GET /api/v1/accounts/'),
        hasLength(1),
      );
    },
  );
}
