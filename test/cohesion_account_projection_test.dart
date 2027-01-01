import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/repositories/offline_accounts.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/accounts_list_screen.dart';
import 'package:teploservice_flutter/screens/sync_queue_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/comment_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/incident_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/list_revalidation.dart';
import 'package:teploservice_flutter/services/management_company_service.dart';
import 'package:teploservice_flutter/screens/account_form_screen.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'offline/fake_adapter.dart';

class _Permissions extends PermissionStateNotifier {
  void revokeEdit() =>
      state = state.copyWith(permissions: {PermissionKey.accountRead: true});
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    permissions: {
      PermissionKey.accountRead: true,
      PermissionKey.accountUpdate: true,
    },
    isLoaded: true,
  );
}

class _Online extends ServerReachabilityNotifier {
  _Online() : super(() async => false);

  @override
  ServerReachability build() => ServerReachability.reachable;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late SyncRepository repo;
  late OfflineCacheStore store;
  late OfflineAccounts accounts;
  late FakeAdapter server;
  late Dio dio;
  late SyncWorker worker;
  const firstVersion = '2026-01-01T10:00:00.123456Z';
  const latestVersion = '2026-01-02T10:00:00.789123Z';
  const serverRow = {
    'id': 321,
    'location_id': 10,
    'account_number': '777',
    'fio': 'Первая версия',
    'created_at': firstVersion,
    'updated_at': firstVersion,
  };
  final remote = {
    ...serverRow,
    'fio': 'Версия сервера',
    'updated_at': latestVersion,
  };
  const post = '/api/v1/accounts/';
  const put = '/api/v1/accounts/321';
  const created = FakeReply(201, serverRow);
  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = SyncRepository(db);
    store = OfflineCacheStore(db, organizationId: 5);
    await store.ensureOwner(42);
    accounts = OfflineAccounts(repo, store);
    server = FakeAdapter()..on('POST', post, (_) => created);
    dio = fakeDio(server)..transformer = SyncTransformer();
    worker = SyncWorker(
      repository: repo,
      incidentService: IncidentService(
        dio,
        repo,
        DeviceIdService(SecureStorageService()),
      ),
      boilerHouseService: BoilerHouseService(dio, repo),
      locationService: LocationService(dio, repo),
      mcService: ManagementCompanyService(dio),
      commentService: CommentService(dio),
      cacheStore: store,
      dio: dio,
      isServerUnreachable: () => false,
      probeServer: () async => false,
    );
    await store.markWarmed('accounts');
    server.on('GET', post, (_) => const FakeReply(200, [serverRow]));
    server.on('GET', put, (_) => FakeReply(200, remote));
  });
  tearDown(() async {
    worker.dispose();
    dio.close();
    await db.close();
  });
  Future<int> create() => accounts.create(
    AccountCreate(
      locationId: 10,
      accountNumber: '777',
      fio: 'Первая версия',
      area: 48.5,
    ),
  );
  Future<void> seed() => store.putRecords('account', [
    const OfflineRecord('321', serverRow, parentId: 10),
  ]);
  Future<Map<String, dynamic>?> read() => store.getRecord('account', '321');

  test('DELETE ЛС хранит исходные микросекунды и ключ при обрыве связи', () async {
    await seed();
    const version = '2026-01-01T13:00:00.123456+03:00';
    expect(await accounts.delete(321, baseVersion: version), AccountDeleteResult.queued);
    final deletion = (await repo.getPendingChanges()).single;
    expect(SyncRepository.decodePayload(deletion)[SyncRepository.baseVersionField], version);
    server.on('DELETE', put, (_) => const FakeReply.offline());
    expect(await worker.syncNow(), 0);
    await repo.rebasePending('account', 321, latestVersion);
    server.on('DELETE', put, (_) => const FakeReply(204));
    expect(await worker.syncNow(), 1);
    expect(server.calls, ['DELETE $put', 'DELETE $put']);
    final headers = server.requests.map((r) => r.headers);
    expect(headers.map((h) => h['If-Unmodified-Since']), [version, version]);
    expect(headers.map((h) => h['X-Offline-Write']), ['1', '1']);
    expect(headers.first['Idempotency-Key'], isNotEmpty);
    expect(headers.first['Idempotency-Key'], headers.last['Idempotency-Key']);
    expect(await repo.getPendingChanges(), isEmpty);
  });

  for (final status in [409, 412, 403]) {
    test('Отказ $status в удалении ЛС возвращает карточку с сервера', () async {
      await seed();
      await accounts.delete(321, baseVersion: firstVersion);
      server.on('DELETE', put, (_) => FakeReply(status, {'detail': 'conflict'}));
      expect(await worker.syncNow(), 0);
      final blocked = (await repo.accountChanges(321).get()).single;
      expect(blocked.syncStatus, status == 403 ? 'failed' : 'conflict');
      expect(SyncRepository.decodePayload(blocked)[SyncRepository.baseVersionField], firstVersion);
      expect((await read())?['fio'], remote['fio']);
      final visible = (await accounts.mergePage([remote])).single;
      expect(visible['updated_at'], latestVersion);
      if (status != 403) {
        expect(visible[offlineAccountConflictField], blocked.id);
        expect(await repo.retryPendingChange(blocked.id, reviewedVersion: latestVersion), isFalse);
      }
      expect(await worker.syncNow(), 0);
      expect(server.calls, ['DELETE $put', 'GET $put']);
      expect(await repo.cancelPendingChange(blocked), isTrue);
      expect((await read())?['fio'], remote['fio']);
    });
  }

  test('После конфликта и сбоя GET серверная страница не теряет ЛС', () async {
    await seed();
    await accounts.delete(321, baseVersion: firstVersion);
    expect(await store.pendingAccountIds(), contains(321));
    server.on('DELETE', put, (_) => const FakeReply(409));
    server.on('GET', put, (_) => const FakeReply.offline());
    expect(await worker.syncNow(), 0);
    expect(await store.pendingAccountIds(), isNot(contains(321)));
    final visible = (await accounts.mergePage([remote])).single;
    expect(visible['fio'], remote['fio']);
    expect(visible[offlineAccountConflictField], isNotNull);
  });

  test('Старое удаление без версии требует проверки даже при наличии нового GET', () async {
    await seed();
    await repo.enqueueChange(entityType: 'account', entityId: 321, actionType: 'delete', payload: {});
    expect(await worker.syncNow(), 0);
    final blocked = (await repo.accountChanges(321).get()).single;
    expect(blocked.syncStatus, 'conflict');
    expect(server.calls, ['GET $put']);
    expect((await read())?['updated_at'], latestVersion);
    expect(await repo.retryPendingChange(blocked.id, reviewedVersion: latestVersion), isFalse);
    expect(await worker.syncNow(), 0);
    expect(server.calls, ['GET $put']);
  });

  test('Устаревшее подтверждение не уничтожает правку, начатую в другом окне', () async {
    await seed();
    await accounts.update(321, AccountUpdate(fio: 'Введено пользователем'));
    final edit = (await repo.getPendingChanges()).single;
    expect(await accounts.delete(321, baseVersion: firstVersion), AccountDeleteResult.hasDependents);
    expect((await repo.getPendingChanges()).single, edit);
    expect((await read())?['fio'], 'Введено пользователем');
  });

  test('Удаление ЛС без версии или после отзыва прав не отправляется', () async {
    expect(await accounts.delete(321), AccountDeleteResult.changed);
    expect(await repo.getPendingChanges(), isEmpty);
    final service = LocationService(dio, repo, permitted: (_) => false);
    await expectLater(service.deleteAccount(321, ifUnmodifiedSince: firstVersion),
        throwsA(isA<FormatException>()));
    expect(server.calls, isEmpty);
  });

  test(
    'Правка при POST и перенос зависимостей только текущего владельца',
    () async {
      final temp = await create();
      final received = Completer<void>();
      final hold = Completer<void>();
      dio.interceptors.add(
        InterceptorsWrapper(
          onResponse: (response, handler) async {
            if (response.requestOptions.method == 'POST') {
              received.complete();
              await hold.future;
            }
            handler.next(response);
          },
        ),
      );
      final outbox = OfflineOutboxRepository(db);
      Future<OfflineOutboxDb> add(int user, int org) => outbox.enqueue(
        organizationId: org,
        userId: user,
        operationType: 'mutation:benefit',
        title: 'Льгота',
        endpoint: '/accounts/$temp/benefits',
        docId: SyncRepository.newTempId(),
        payload: {
          'body': {'account_id': temp, 'amount': temp},
          'create': true,
        },
      );
      final own = await add(42, 5);
      final otherUser = await add(43, 5);
      final otherOrg = await add(42, 6);
      final stream = StreamIterator(accounts.watchChanges());
      addTearDown(stream.cancel);
      expect(await stream.moveNext(), isTrue);
      expect(stream.current, {temp});
      final sending = worker.syncPending();
      await received.future;
      expect(await accounts.resolveId(temp), temp);
      await accounts.update(temp, AccountUpdate(fio: 'Правка в пути'));
      hold.complete();
      expect(await sending, 1);
      expect(await accounts.resolveId(temp), 321);
      while (await stream.moveNext().timeout(const Duration(seconds: 5))) {
        if (stream.current.contains(321)) break;
      }
      expect(stream.current, {temp, 321});
      await stream.cancel();
      expect((await read())?['fio'], 'Правка в пути');
      expect((await read())?[offlinePendingField], isTrue);
      expect((await repo.getPendingChanges()).single.entityId, 321);
      expect(
        (await outbox.getById(own.id))!.endpoint,
        '/accounts/321/benefits',
      );
      final payload = OfflineOutboxRepository.decodePayload(
        (await outbox.getById(own.id))!,
      );
      expect(payload['body'], {'account_id': 321, 'amount': temp});
      for (final other in [otherUser, otherOrg]) {
        expect(await outbox.getById(other.id), other);
      }
      final foreign = OfflineCacheStore(
        db,
        organizationId: 5,
        identity: (org: 5, user: 43, suffix: '', folder: 'other'),
      );
      expect(await OfflineAccounts(repo, foreign).resolveId(temp), isNull);
      expect(await OfflineAccounts(repo, foreign).mergePage([]), isEmpty);
      expect(
        await OfflineAccounts(
          repo,
          OfflineCacheStore(db, organizationId: 6),
        ).resolveId(temp),
        isNull,
      );
      server.on(
        'PUT',
        put,
        (_) => FakeReply(200, {...remote, 'fio': 'Правка в пути'}),
      );
      expect(await worker.syncPending(), 1);
      expect(server.requests.last.headers['If-Unmodified-Since'], firstVersion);
      expect((await read())?.containsKey(offlinePendingField), isFalse);
    },
  );

  test(
    'Сбой между переносом ID и публикацией записи откатывает всю транзакцию',
    () async {
      final temp = await create();
      await db.customStatement("""
      CREATE TEMP TRIGGER reject_accept BEFORE INSERT ON cached_records
      WHEN NEW.collection='account' AND NEW.record_id='321'
      BEGIN SELECT RAISE(ABORT, 'reject_accept'); END;
    """);
      expect(await worker.syncPending(), 0);
      expect(await accounts.resolveId(temp), temp);
      expect(await read(), isNull);
      expect(await store.getRecord('account', '$temp'), isNotNull);
      expect((await repo.getPendingChanges()).single.entityId, temp);
      await db.customStatement('DROP TRIGGER reject_accept');
      expect(await worker.syncNow(), 1);
      expect(await accounts.resolveId(temp), 321);
      expect(
        server.requests.first.headers['Idempotency-Key'],
        server.requests.last.headers['Idempotency-Key'],
      );
    },
  );

  test(
    'Поля без места в POST и явная очистка доходят в отдельном PUT',
    () async {
      final temp = await create();
      await accounts.update(
        temp,
        AccountUpdate(
          fio: 'В создании',
          livingArea: 44,
          clearedFields: {'gis_els'},
        ),
      );
      server.on('PUT', put, (_) => FakeReply(200, remote));
      expect(await worker.syncPending(), 2);
      expect(server.requests.first.data['fio'], 'В создании');
      expect(server.requests.first.data, isNot(contains('living_area')));
      expect(server.requests.last.data, {'living_area': 44.0, 'gis_els': null});
      expect(server.requests.last.headers['If-Unmodified-Since'], firstVersion);
    },
  );

  test('Дом, изменённый поиск, повтор ID и ожидающее удаление', () async {
    await seed();
    await accounts.update(
      321,
      AccountUpdate(fio: 'Локальная версия', locationId: 11),
    );
    expect(await accounts.mergePage([serverRow], locationId: 10), isEmpty);
    expect(await accounts.mergePage([serverRow], search: 'Первая'), isEmpty);
    expect(
      (await accounts.mergePage(
        [serverRow, serverRow],
        locationId: 11,
        search: 'Локальная',
      )).single['fio'],
      'Локальная версия',
    );
    expect(
      (await accounts.mergePage([], search: 'Локальная')).single['id'],
      321,
    );
    await accounts.delete(321);
    expect(await accounts.mergePage([serverRow]), isEmpty);
  });

  test(
    'Отмена старшей правки восстанавливает только её поля, затем серверную версию',
    () async {
      await seed();
      await accounts.update(321, AccountUpdate(fio: 'Другая фамилия'));
      await accounts.update(321, AccountUpdate(address: 'Новый адрес'));
      final edits = await repo.getPendingChanges();
      await repo.cancelPendingChange(edits.first);
      expect((await read())?['fio'], 'Первая версия');
      expect((await read())?['address'], 'Новый адрес');
      expect((await read())?[offlinePendingField], isTrue);
      await repo.cancelPendingChange(edits.last);
      expect((await read())?['address'], isNull);
      expect((await read())?[offlinePendingField], isNull);
    },
  );
  test(
    'Правка во время PUT переживает ответ и получает новую версию',
    () async {
      await seed();
      await accounts.update(321, AccountUpdate(fio: 'Первая правка'));
      final received = Completer<void>();
      final hold = Completer<void>();
      server.on('PUT', put, (_) => FakeReply(200, remote));
      dio.interceptors.add(
        InterceptorsWrapper(
          onResponse: (response, handler) async {
            if (!received.isCompleted) {
              received.complete();
              await hold.future;
            }
            handler.next(response);
          },
        ),
      );
      final sending = worker.syncPending();
      await received.future;
      await accounts.update(321, AccountUpdate(fio: 'Последняя правка'));
      hold.complete();
      expect(await sending, 1);
      expect((await read())?['fio'], 'Последняя правка');
      expect((await read())?['updated_at'], latestVersion);
      expect((await read())?[offlinePendingField], isTrue);
      expect(await worker.syncPending(), 1);
      expect(
        server.requests.last.headers['If-Unmodified-Since'],
        latestVersion,
      );
      expect(server.requests.last.data['fio'], 'Последняя правка');
      expect(await repo.accountChanges().get(), isEmpty);
    },
  );

  test(
    'Строка без родителя и без соответствия ID не порождает потерянный PUT',
    () async {
      final temp = await create();
      final creation = (await accounts.creationSnapshot(temp))!;
      await repo.deletePendingChange(creation.id);
      expect(await store.getRecord('account', '$temp'), isNotNull);
      expect(await accounts.resolveId(temp), isNull);
      await expectLater(
        accounts.update(temp, AccountUpdate(fio: 'Поздно')),
        throwsStateError,
      );
      await expectLater(
        accounts.onlineTarget(temp, firstVersion),
        throwsStateError,
      );
      expect(await repo.getPendingChanges(), isEmpty);
      expect(server.calls, isEmpty);
    },
  );

  test(
    'Прямой PUT после POST получает серверное время, чужой владелец не получает ID',
    () async {
      final temp = await create();
      await expectLater(
        accounts.onlineTarget(temp, latestVersion),
        throwsStateError,
      );
      expect(await worker.syncNow(), 1);
      expect(await accounts.onlineTarget(temp, latestVersion), (
        id: 321,
        version: firstVersion,
      ));
      await store.ensureOwner(43);
      expect(await accounts.resolveId(temp), isNull);
    },
  );

  test(
    'POST без версии сохраняет новый ID и требует сверки перед PUT',
    () async {
      final temp = await create();
      await accounts.update(temp, AccountUpdate(livingArea: 42));
      server.on(
        'POST',
        post,
        (_) => const FakeReply(201, {'id': 321, 'location_id': 10}),
      );
      expect(await worker.syncNow(), 1);
      expect(await accounts.resolveId(temp), 321);
      final edit = (await repo.accountChanges(321).get()).single;
      expect(edit.syncStatus, 'conflict');
      expect((await read())?['living_area'], 42);
      expect(await worker.syncNow(), 0);
      expect(server.calls, ['POST $post']);
    },
  );

  Future<ProviderContainer> open(
    WidgetTester t, {
    Widget home = const AccountsListScreen(),
  }) async {
    t.view.physicalSize = const Size(1280, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        dioProvider.overrideWithValue(dio),
        syncRepositoryProvider.overrideWithValue(repo),
        offlineAccountsProvider.overrideWithValue(accounts),
        offlineCacheStoreProvider.overrideWithValue(store),
        permissionStateProvider.overrideWith(_Permissions.new),
        isOfflineProvider.overrideWithValue(false),
        canReadOfflineProvider.overrideWithValue(true),
        canEditOfflineProvider.overrideWithValue(true),
        serverReachabilityProvider.overrideWith(_Online.new),
        outboxActorScopeProvider.overrideWithValue(
          const OutboxActorScope(organizationId: 5, userId: 42),
        ),
        syncWorkerProvider.overrideWithValue(worker),
        syncActivityProvider.overrideWith((_) => worker.activity),
        outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
      ],
    );
    addTearDown(container.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: home),
      ),
    );
    await t.pumpAndSettle();
    return container;
  }

  for (final status in [409, 412]) {
    testWidgets(
      'Конфликт $status в списке и очереди сохраняет обе версии до решения',
      (t) async {
        await seed();
        await accounts.update(321, AccountUpdate(fio: 'Моя фамилия'));
        server.on(
          'PUT',
          put,
          (_) => FakeReply(status, {'detail': 'Другая версия'}),
        );
        final container = await open(t);
        expect(find.text('Моя фамилия'), findsOneWidget);
        final sent = worker.syncNow();
        await t.pumpAndSettle();
        expect(await sent, 0);
        expect(find.text('Моя фамилия'), findsOneWidget);
        expect(find.text('Конфликт · Сравнить правки'), findsOneWidget);
        expect(find.byTooltip('Ожидает синхронизации'), findsNothing);
        final conflict = (await repo.accountChanges(321).get()).single;
        expect(conflict.syncStatus, 'conflict');
        expect(await worker.syncNow(), 0);
        expect(await repo.retryPendingChange(conflict.id), isFalse);
        expect((await repo.retryAllFailed()).skippedConflicts, 1);
        expect(server.calls.where((c) => c == 'PUT $put'), hasLength(1));
        await t.tap(find.byKey(const Key('account_conflict_321')));
        await t.pumpAndSettle();
        expect(find.text('Сейчас на сервере — Версия сервера'), findsOneWidget);
        expect(find.text('Моя правка — Моя фамилия'), findsOneWidget);
        await t.tap(find.text('Отмена'));
        await t.pumpAndSettle();
        expect((await read())?['fio'], 'Моя фамилия');
        await t.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: SyncQueueScreen()),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Конфликт'), findsWidgets);
        await t.tap(find.byKey(const Key('sync_queue_compare_conflicts_btn')));
        await t.pumpAndSettle();
        expect(find.text('Сейчас на сервере — Версия сервера'), findsOneWidget);
        if (status == 409) {
          server.on(
            'PUT',
            put,
            (_) => FakeReply(200, {...remote, 'fio': 'Моя фамилия'}),
          );
          await t.tap(find.text('Применить мою правку'));
          await t.pumpAndSettle();
          expect(
            server.requests.last.headers['If-Unmodified-Since'],
            latestVersion,
          );
          expect(server.calls.where((c) => c == 'PUT $put'), hasLength(2));
          expect((await read())?['fio'], 'Моя фамилия');
        } else {
          (container.read(permissionStateProvider.notifier) as _Permissions)
              .revokeEdit();
          await t.pumpAndSettle();
          expect(
            t
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Применить мою правку'),
                )
                .onPressed,
            isNull,
          );
          await t.tap(find.text('Отмена'));
          await t.pumpAndSettle();
          expect(await repo.cancelPendingChange(conflict), isTrue);
          await t.pumpAndSettle();
          expect((await read())?['fio'], 'Версия сервера');
        }
        expect(await repo.accountChanges(321).get(), isEmpty);
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(Duration.zero);
      },
    );
  }

  testWidgets(
    'Событие и локальная правка при открытом списке не возвращают старое ФИО',
    (t) async {
      await seed();
      final container = await open(t);
      await accounts.update(321, AccountUpdate(fio: 'Локально'));
      await t.pumpAndSettle();
      expect(find.text('Локально'), findsOneWidget);
      container
          .read(realtimeEventBusProvider)
          .publish(
            RealtimeDomainEvent(
              entityType: 'account',
              action: RealtimeAction.update,
              rawAction: 'update',
              entityId: '321',
              entityData: remote,
              receivedAt: DateTime.now(),
            ),
          );
      await t.pumpAndSettle();
      expect(find.text('Локально'), findsOneWidget);
      expect(find.text('Версия сервера'), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(Duration.zero);
    },
  );

  testWidgets(
    'Фоновый GET обновляет страницу, сохраняя правки после подписки',
    (t) async {
      await seed();
      late RequestOptions request;
      late ListRevalidation refresh;
      server.on('GET', post, (options) {
        request = options;
        refresh = ListRevalidation.of(options)!..start(() => true);
        return const FakeReply(200, [serverRow]);
      });
      await open(t);
      expect(find.text('Первая версия'), findsOneWidget);
      await accounts.update(321, AccountUpdate(fio: 'Локальная версия'));
      await t.pumpAndSettle();
      refresh.publish(
        Response(
          requestOptions: request,
          data: [
            remote,
            {...serverRow, 'id': 322, 'fio': 'Новый сосед'},
          ],
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Локальная версия'), findsOneWidget);
      expect(find.text('Новый сосед'), findsOneWidget);
      expect(server.calls.where((c) => c == 'GET $post'), hasLength(1));
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(Duration.zero);
    },
  );

  testWidgets(
    'Смещение страницы независимо от локального создания и правки за страницей',
    (t) async {
      await seed();
      await accounts.update(321, AccountUpdate(fio: 'За страницей'));
      await create();
      server.on('GET', post, (options) {
        if (options.queryParameters['skip'] != null) {
          return const FakeReply(200, [serverRow]);
        }
        return FakeReply(
          200,
          List.generate(
            10000,
            (i) => {
              'id': i + 1000,
              'location_id': 10,
              'account_number': 'N$i',
              'fio': 'Абонент $i',
            },
          ),
        );
      });
      await open(t);
      await t.tap(find.byKey(const Key('accounts_load_more_top_btn')));
      await t.pumpAndSettle();
      expect(server.requests.last.queryParameters['skip'], 10000);
      expect(find.text('Найдено: 10002 из 10002'), findsOneWidget);
      expect(find.text('За страницей'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(Duration.zero);
    },
  );

  for (final cancelled in [false, true]) {
    testWidgets(
      'Форма с временным ID остаётся открытой до решения, отмена = $cancelled',
      (t) async {
        final temp = await create();
        server.on('GET', post, (_) => const FakeReply(200, []));
        await open(t);
        await t.tap(find.byKey(Key('edit_account_$temp')));
        await t.pumpAndSettle();
        await t.enterText(
          find.widgetWithText(TextFormField, 'Первая версия'),
          'Из открытой формы',
        );
        if (cancelled) {
          expect(await accounts.delete(temp), AccountDeleteResult.cancelled);
        } else {
          final sent = worker.syncNow();
          await t.pumpAndSettle();
          expect(await sent, 1);
        }
        // Все поля формы теперь смонтированы сразу, включая нижнюю кнопку.
        final save = find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Сохранить'),
        ).hitTestable();
        expect(save, findsOneWidget);
        await t.tap(save);
        await t.pumpAndSettle();
        if (cancelled) {
          expect(find.byType(AccountFormScreen), findsOneWidget);
          expect(find.text('Из открытой формы'), findsOneWidget);
          expect(
            find.text(AccountDeleteResult.changed.message),
            findsOneWidget,
          );
          expect(await repo.getPendingChanges(), isEmpty);
        } else {
          expect(find.byType(AccountFormScreen), findsNothing);
          expect((await repo.getPendingChanges()).single.entityId, 321);
          server.on(
            'PUT',
            put,
            (_) => FakeReply(200, {...remote, 'fio': 'Из открытой формы'}),
          );
          final sent = worker.syncNow();
          await t.pumpAndSettle();
          expect(await sent, 1);
          final updates = server.requests.where((r) => r.method == 'PUT');
          expect(updates.single.path, '/accounts/321');
          expect(updates.single.headers['If-Unmodified-Since'], firstVersion);
        }
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(Duration.zero);
      },
    );
  }
}
