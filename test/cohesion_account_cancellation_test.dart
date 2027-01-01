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
import 'package:teploservice_flutter/services/management_company_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/widgets/sync_center_sheet.dart';
import 'offline/fake_adapter.dart';

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    permissions: {
      PermissionKey.accountRead: true,
      PermissionKey.accountDelete: true,
    },
    isLoaded: true,
  );

  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

class _Offline extends ServerReachabilityNotifier {
  _Offline() : super(() async => false);

  @override
  ServerReachability build() => ServerReachability.unreachable;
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
  late int temp;
  late PendingChangeDb original;
  const post = '/api/v1/accounts/';
  const created = FakeReply(201, {
    'id': 321,
    'created_at': '2026-03-15T17:10:05.123456+03:00',
    'location_id': 10,
    'account_number': '777',
    'fio': 'Тестовый абонент',
  });

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = SyncRepository(db);
    store = OfflineCacheStore(db);
    accounts = OfflineAccounts(repo, store);
    server = FakeAdapter()..on('POST', post, (_) => created);
    dio = fakeDio(server);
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
    temp = await accounts.create(
      AccountCreate(
        locationId: 10,
        accountNumber: '777',
        fio: 'Тестовый абонент',
      ),
    );
    original = (await accounts.creationSnapshot(temp))!;
  });

  tearDown(() async {
    worker.dispose();
    await db.close();
  });

  Future<void> expectRetained(PendingChangeDb row) async {
    expect(await repo.getPendingChangeById(row.id), row);
    expect(await store.getRecord('account', '$temp'), isNotNull);
    expect(
      SyncRepository.decodePayload(row)[SyncRepository.idempotencyField],
      SyncRepository.decodePayload(original)[SyncRepository.idempotencyField],
    );
  }

  test(
    'Правка после открытия диалога требует повторного подтверждения',
    () async {
      await accounts.update(temp, AccountUpdate(fio: 'Исправлено'));
      expect(
        await accounts.delete(temp, expectedCreation: original),
        AccountDeleteResult.changed,
      );
      expect(await repo.cancelPendingChange(original), isFalse);
      final edited = (await repo.getPendingChanges()).single;
      await expectRetained(edited);
      expect((await store.getRecord('account', '$temp'))?['fio'], 'Исправлено');
      expect(await repo.cancelPendingChange(edited), isTrue);
      expect(await repo.claimPending(edited.id, DateTime.now()), isNull);
      expect(await store.getRecord('account', '$temp'), isNull);
      await expectLater(
        accounts.update(temp, AccountUpdate(fio: 'Поздно')),
        throwsStateError,
      );
      expect(await repo.getPendingChanges(), isEmpty);
    },
  );

  for (final legacy in [false, true]) {
    test(
      'Повтор после сбоя не открывает отмену или слияние, старая очередь = $legacy',
      () async {
        if (!legacy) await repo.claimPending(original.id, DateTime.now());
        await repo.updatePendingStatus(
          original.id,
          'failed',
          attemptedAt: DateTime.now(),
        );
        expect(
          await accounts.delete(temp),
          AccountDeleteResult.awaitingConfirmation,
        );
        expect(await repo.retryPendingChange(original.id), isTrue);
        final retry = (await repo.getPendingChanges()).single;
        expect(retry.lastAttemptAt, isNull);
        expect(
          SyncRepository.decodePayload(retry),
          contains(SyncRepository.firstAttemptField),
        );
        expect(await repo.cancelPendingChange(retry), isFalse);
        expect(
          await accounts.delete(temp),
          AccountDeleteResult.awaitingConfirmation,
        );
        await accounts.update(temp, AccountUpdate(fio: 'Позже'));
        await expectRetained(retry);
        expect((await repo.getPendingChanges()).last.actionType, 'update');
      },
    );
  }

  test('Не оставляем связанные операции без ЛС в обеих очередях', () async {
    await repo.enqueueChange(
      entityType: 'account',
      entityId: temp,
      actionType: 'update',
      payload: {'fio': 'Правка'},
    );
    expect(await accounts.delete(temp), AccountDeleteResult.hasDependents);
    await expectRetained(original);
    expect(
      await repo.cancelPendingChange((await repo.getPendingChanges()).last),
      isTrue,
    );

    await repo.enqueueChange(
      entityType: 'incident',
      entityId: 7,
      actionType: 'update',
      payload: {'account_id': temp},
    );
    expect(await accounts.delete(temp), AccountDeleteResult.hasDependents);
    expect(
      await repo.cancelPendingChange((await repo.getPendingChanges()).last),
      isTrue,
    );

    final outbox = OfflineOutboxRepository(db);
    Future<OfflineOutboxDb> add(Map<String, dynamic> body) => outbox.enqueue(
      organizationId: 1,
      userId: 2,
      operationType: 'mutation:benefit',
      title: 'Льгота',
      endpoint: '/benefits/',
      docId: SyncRepository.newTempId(),
      payload: {'body': body, 'projection': body, 'create': true},
    );
    final dependent = await add({'account_id': '$temp'});
    await add({'note': '$temp', 'amount': temp});
    expect(await accounts.delete(temp), AccountDeleteResult.hasDependents);
    expect(await repo.cancelPendingChange(original), isFalse);
    await expectRetained(original);
    await outbox.deleteItem(dependent.id);
    expect(await accounts.delete(temp), AccountDeleteResult.cancelled);
    expect(await db.select(db.offlineOutbox).get(), hasLength(1));
  });

  test('Ошибка удаления из очереди откатывает и удаление кэша', () async {
    await db.customStatement('''
      CREATE TEMP TRIGGER reject_cancel BEFORE DELETE ON pending_changes
      BEGIN SELECT RAISE(ABORT, 'reject_cancel'); END;
    ''');
    await expectLater(
      accounts.delete(temp),
      throwsA(predicate((e) => '$e'.contains('reject_cancel'))),
    );
    await expectRetained(original);
  });

  Future<_Permissions> open(
    WidgetTester t, {
    Widget home = const AccountsListScreen(),
    double width = 1024,
  }) async {
    t.view.physicalSize = Size(width, 1024);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final permissions = _Permissions();
    final listDio = fakeDio(server)
      ..interceptors.add(OfflineCacheInterceptor(() => store, () => true));
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          dioProvider.overrideWithValue(listDio),
          syncRepositoryProvider.overrideWithValue(repo),
          offlineCacheStoreProvider.overrideWithValue(store),
          permissionStateProvider.overrideWith(() => permissions),
          isOfflineProvider.overrideWithValue(true),
          canReadOfflineProvider.overrideWithValue(false),
          canEditOfflineProvider.overrideWithValue(true),
          serverReachabilityProvider.overrideWith(_Offline.new),
          outboxActorScopeProvider.overrideWithValue(
            const OutboxActorScope(organizationId: 1, userId: 2),
          ),
          syncActivityProvider.overrideWith((_) => worker.activity),
          outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
        ],
        child: MaterialApp(home: home),
      ),
    );
    await t.pumpAndSettle();
    return permissions;
  }

  Future<void> swipe(WidgetTester t, int id) async {
    final row = find.byKey(ValueKey('acc_$id'));
    await t.drag(row, const Offset(-880, 0));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  }

  Future<void> confirm(
    WidgetTester t, {
    String label = 'Отменить создание',
  }) async {
    await t.tap(find.widgetWithText(FilledButton, label));
    await t.pumpAndSettle();
    expect(find.text('Лицевой счёт удалён'), findsNothing);
  }

  Future<void> sendOne(WidgetTester t) async {
    final sync = worker.syncNow();
    await t.pumpAndSettle();
    expect(await sync, 1);
  }

  testWidgets('ЛС на узком экране можно удалить через меню только с подтверждением', (t) async {
    await open(t, width: 340);
    await sendOne(t);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Действия с Л/С 777'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('delete_account_321')));
    await t.pumpAndSettle();
    expect(find.text('Удалить лицевой счёт?'), findsOneWidget);
    expect(await repo.getPendingChanges(), isEmpty);
    await t.tap(find.text('Отмена'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('acc_321')), findsOneWidget);
    expect(await repo.getPendingChanges(), isEmpty);
    await t.tap(find.byTooltip('Действия с Л/С 777'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('delete_account_321')));
    await t.pumpAndSettle();
    await confirm(t, label: 'Удалить');
    final deletion = (await repo.getPendingChanges()).single;
    expect(deletion.entityId, 321);
    expect(deletion.actionType, 'delete');
  });

  testWidgets('Отзыв права при открытом меню ЛС блокирует отмену создания', (t) async {
    final permissions = await open(t, width: 340);
    await t.tap(find.byTooltip('Действия с Л/С 777'));
    await t.pumpAndSettle();
    permissions.revoke();
    await t.pumpAndSettle();
    final pending = find.byKey(Key('delete_account_$temp'));
    if (pending.evaluate().isNotEmpty) {
      await t.tap(pending);
      await t.pumpAndSettle();
    }
    expect(find.byType(AlertDialog), findsNothing);
    await expectRetained(original);
  });

  testWidgets('Отмена до захвата удаляет запись и команду без POST', (t) async {
    await open(t);
    await swipe(t, temp);
    await confirm(t);
    expect(find.text(AccountDeleteResult.cancelled.message), findsOneWidget);
    expect(find.byKey(ValueKey('acc_$temp')), findsNothing);
    expect(await store.getRecords('account'), isEmpty);
    expect(await repo.getPendingChanges(), isEmpty);
    expect(await worker.syncNow(), 0);
    expect(server.calls, isEmpty);
  });

  testWidgets('Отзыв права при открытом диалоге сохраняет ЛС', (t) async {
    final permissions = await open(t);
    await swipe(t, temp);
    permissions.revoke();
    await t.pumpAndSettle();
    await confirm(t);
    expect(find.text('Нет права на удаление лицевых счетов'), findsOneWidget);
    await expectRetained(original);
  });

  testWidgets('Новая правка видна до повторного подтверждения отмены', (
    t,
  ) async {
    await open(t);
    await swipe(t, temp);
    await accounts.update(temp, AccountUpdate(fio: 'Исправлено'));
    await confirm(t);
    expect(find.text(AccountDeleteResult.changed.message), findsOneWidget);
    expect(find.text('Исправлено'), findsOneWidget);
    final edited = (await repo.getPendingChanges()).single;
    await expectRetained(edited);
    await swipe(t, temp);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('Исправлено'),
      ),
      findsOneWidget,
    );
    await confirm(t);
    expect(await store.getRecords('account'), isEmpty);
    expect(await repo.getPendingChanges(), isEmpty);
  });

  testWidgets('Смена хранилища при открытом диалоге сбрасывает подтверждение', (
    t,
  ) async {
    await open(t);
    await swipe(t, temp);
    final container = ProviderScope.containerOf(
      t.element(find.byType(AccountsListScreen)),
      listen: false,
    );
    container.invalidate(offlineAccountsProvider);
    await t.pumpAndSettle();
    await confirm(t);
    expect(find.text(AccountDeleteResult.cancelled.message), findsNothing);
    await expectRetained(original);
  });

  for (final timing in ['201 в пути', 'ответ потерян', 'ID уже заменён']) {
    testWidgets('Открытая отмена при синхронизации, $timing', (t) async {
      await open(t);
      await swipe(t, temp);
      final hold = Completer<void>();
      if (timing == '201 в пути') {
        dio.interceptors.add(
          InterceptorsWrapper(
            onResponse: (response, handler) async {
              await hold.future;
              handler.next(response);
            },
          ),
        );
      } else if (timing == 'ответ потерян') {
        server.on('POST', post, (_) => const FakeReply.offline());
      }
      final first = worker.syncNow();
      await t.pumpAndSettle();
      expect(server.calls, ['POST $post']);
      final pending = await repo.getPendingChangeById(original.id);
      if (timing == 'ID уже заменён') {
        expect(pending, isNull);
      } else {
        expect(
          pending?.syncStatus,
          timing == '201 в пути' ? 'syncing' : 'pending',
        );
      }
      await confirm(t);
      expect(find.text(AccountDeleteResult.cancelled.message), findsNothing);
      if (pending != null) {
        expect(
          find.text(AccountDeleteResult.awaitingConfirmation.message),
          findsOneWidget,
        );
        await expectRetained(pending);
      } else {
        expect(find.text(AccountDeleteResult.changed.message), findsOneWidget);
      }
      hold.complete();
      await t.pumpAndSettle();
      if (timing == 'ответ потерян') {
        expect(await first, 0);
        server.on('POST', post, (_) => created);
        await sendOne(t);
        expect(
          server.requests.last.headers['Idempotency-Key'],
          server.requests.first.headers['Idempotency-Key'],
        );
        expect(server.requests.last.data, server.requests.first.data);
        await t.pumpAndSettle();
      } else {
        expect(await first, 1);
      }
      expect(server.requests.every((r) => r.method == 'POST'), isTrue);
      expect((await store.getRecords('account')).single['id'], 321);
      expect(await repo.getPendingChanges(), isEmpty);
      expect(find.byKey(const ValueKey('acc_321')), findsOneWidget);
      expect(find.byKey(ValueKey('acc_$temp')), findsNothing);
      await swipe(t, 321);
      await confirm(t, label: 'Удалить');
      final deletion = (await repo.getPendingChanges()).single;
      expect(deletion.entityId, 321);
      expect(deletion.actionType, 'delete');
      server.on('DELETE', '/api/v1/accounts/321', (_) => const FakeReply(204));
      await sendOne(t);
      expect(server.requests.last.headers['If-Unmodified-Since'], '2026-03-15T17:10:05.123456+03:00');
      expect(server.calls.where((c) => c.startsWith('DELETE')), [
        'DELETE /api/v1/accounts/321',
      ]);
    });
  }

  for (final sheet in [false, true]) {
    testWidgets('Захват при открытой отмене из очереди, шторка = $sheet', (
      t,
    ) async {
      await open(
        t,
        home: sheet
            ? const Scaffold(body: SyncCenterSheet())
            : const SyncQueueScreen(),
      );
      if (sheet) {
        await t.tap(find.text('Удалить'));
      } else {
        await t.tap(find.byIcon(Icons.more_horiz_rounded));
        await t.pumpAndSettle();
        await t.tap(find.text('Удалить из очереди'));
      }
      await t.pumpAndSettle();
      await repo.claimPending(original.id, DateTime.now());
      final locked = (await repo.getPendingChangeById(original.id))!;
      expect(locked.syncStatus, 'syncing');
      await t.pumpAndSettle();
      await confirm(t, label: 'Удалить');
      await expectRetained(locked);
      expect(
        find.text(AccountDeleteResult.awaitingConfirmation.message),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(Duration.zero);
    });
  }
}
