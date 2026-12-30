import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/announcement_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/announcements_management_screen.dart';
import 'package:teploservice_flutter/services/announcement_service.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/offline_mutation_router.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';

import 'cohesion_announcement_houses.dart';
import 'offline/fake_adapter.dart';

const _actor = OutboxActorScope(organizationId: 7, userId: 9);
const _identity = (org: 7, user: 9, suffix: '_test', folder: 'test');
const _collection = OfflineCollections.residentAnnouncement;
const _path = '/api/v1/announcements';
const _title = 'Отключение воды';
const _reason = 'Дом исключён из списка обслуживания';
Map<String, dynamic> _fields({bool scheduled = false}) {
  final now = DateTime.now().toUtc();
  return {
    'title': _title,
    'body': 'Ремонт сети',
    'target_type': 'location',
    'target_location_ids': [11, 12],
    'starts_at': now.add(Duration(hours: scheduled ? 2 : -2)).toIso8601String(),
    'expires_at': now.add(const Duration(days: 2)).toIso8601String(),
    'is_active': true,
  };
}

class _Queue extends Fake implements OfflineOutboxRepository {
  OfflineOutboxDb? receipt;
  @override
  Future<OfflineOutboxDb?> getById(int id) async =>
      receipt?.id == id ? receipt : null;
}

class _Cache extends Fake implements OfflineCacheStore {
  Map<String, dynamic>? confirmed;
  @override
  Future<Map<String, dynamic>?> getRecord(String collection, String id) async =>
      collection == _collection && id == '57' ? confirmed : null;
}

OfflineOutboxDb _op(
  Map<String, dynamic> projection, {
  String status = OutboxStatus.pending,
  int user = 9,
  int org = 7,
}) => OfflineOutboxDb(
  id: 3,
  organizationId: org,
  userId: user,
  idempotencyKey: 'publication',
  operationType: 'mutation:$_collection',
  title: 'Объявление',
  endpoint: '/announcements',
  method: 'POST',
  payloadJson: jsonEncode({'create': true, 'projection': projection}),
  status: status,
  retryCount: 0,
  clientCreatedAt: DateTime.now(),
  updatedAt: DateTime.now(),
  docId: projection['id'] as int,
  lastErrorRu: status == OutboxStatus.failedNeedsReview ? _reason : null,
);

void main() {
  test(
    'Подписи локального объявления и время публикации определяются по данным',
    () {
      StaffAnnouncementItem item(Map<String, dynamic> data) =>
          StaffAnnouncementItem.fromJson({'id': -3, ...data});
      expect(item({}).targetSummary, 'Адресаты не указаны');
      expect(item({'target_type': 'all'}).targetSummary, 'Все дома');
      expect(
        item({
          'target_type': 'location',
          'target_location_ids': [11],
        }).targetSummary,
        'Дом №11',
      );
      expect(
        item({'target_type': 'account', 'target_account_id': 19}).targetSummary,
        'ЛС №19',
      );
      expect(
        item({..._fields(), 'target_summary': 'Все дома'}).targetSummary,
        '2 дома',
      );
      expect(
        item({
          ..._fields(scheduled: true),
          'status': 'created',
          'id': 42,
        }).status,
        'scheduled',
      );
      expect(
        item({..._fields(), 'status': 'scheduled', 'id': 42}).status,
        'active',
      );
      expect(item({..._fields(), 'is_active': false}).status, 'expired');
    },
  );

  test(
    'Ответ 200 при локальном изменении с положительным ID определяется по extra',
    () async {
      final api = FakeAdapter();
      final dio = fakeDio(api);
      addTearDown(dio.close);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'id': 72},
                extra: {offlineQueuedExtraKey: true},
              ),
            );
          },
        ),
      );
      final item = await AnnouncementService(
        dio,
      ).updateAnnouncement(72, _fields());
      expect(item.id, 72);
      expect(item.offlineQueued, true);
      expect(item.targetSummary, '2 дома');
      expect(api.requests, isEmpty);
    },
  );

  for (final scheduled in [false, true]) {
    test(
      'Локальные 201 и 200, обновление адресатов, замена номера при подтверждении, отложено $scheduled',
      () async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final queue = OfflineOutboxRepository(db);
        final cache = OfflineCacheStore(db);
        final api = FakeAdapter();
        final dio = fakeDio(api);
        addTearDown(dio.close);
        var offline = true;
        dio.interceptors.add(
          OfflineMutationInterceptor(
            repository: () => queue,
            cache: () => cache,
            actor: () => _actor,
            offline: () => offline,
            canEdit: () => true,
            hasPermission: (_) => true,
          ),
        );
        final worker = OutboxSyncService(
          repository: queue,
          dio: dio,
          actorScope: () => _actor,
          isServerUnreachable: () => offline,
        );
        addTearDown(worker.dispose);
        final svc = AnnouncementService(dio);
        final first = await svc.createAnnouncement(
          _fields(scheduled: scheduled),
        );
        expect(first.offlineQueued, true);
        expect(first.id, isNegative);
        expect(first.targetSummary, '2 дома');
        final active = await queue.getUnsyncedForOrganization(7, userId: 9);
        expect(active.single.docId, first.id);
        expect(api.requests, isEmpty);
        api.on(
          'POST',
          _path,
          (_) => const FakeReply(201, {'id': 57, 'status': 'created'}),
        );
        offline = false;
        expect(await worker.syncNow(), 1);
        expect((await queue.getById(active.single.id))?.docId, 57);
        expect(
          (await queue.getById(active.single.id))?.status,
          OutboxStatus.synced,
        );
        expect(await cache.getRecord(_collection, '${first.id}'), isNull);
        final confirmed = (await cache.getRecord(_collection, '57'))!;
        expect(confirmed['id'], 57);
        expect(confirmed['status'], scheduled ? 'scheduled' : 'active');
        expect(confirmed['_local_pending'], isNull);
        expect(
          StaffAnnouncementItem.fromJson(confirmed).targetSummary,
          '2 дома',
        );
        await cache.putRecords(_collection, [
          OfflineRecord('57', {
            ...confirmed,
            'target_summary': 'Старая подпись',
            'target_location_names': ['Мира, 11'],
          }),
        ]);
        offline = true;
        final edit = await svc.updateAnnouncement(57, {
          'target_type': 'account',
          'target_account_id': 41,
          'target_location_ids': null,
        });
        expect(edit.offlineQueued, true);
        expect(edit.targetSummary, 'ЛС №41');
        expect(edit.targetLocationNames, isEmpty);
        api.on(
          'PUT',
          '$_path/57',
          (_) => const FakeReply(422, {'detail': _reason}),
        );
        offline = false;
        expect(await worker.syncNow(), 0);
        final failed = (await queue.getUnsyncedForOrganization(
          7,
          userId: 9,
        )).single;
        expect(failed.status, OutboxStatus.failedNeedsReview);
        expect(failed.lastErrorRu, contains(_reason));
        expect(
          (await cache.getRecord(_collection, '57'))?['_local_pending'],
          true,
        );
      },
    );
  }

  testWidgets(
    'Редактор отличает локальный 201 от публикации, очередь показывает отказ и постоянный ID один раз',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1240, 1100);
      addTearDown(t.view.reset);
      final queue = _Queue();
      final cache = _Cache();
      final events = StreamController<List<OfflineOutboxDb>>();
      addTearDown(events.close);
      final api = FakeAdapter();
      final dio = fakeDio(api);
      addTearDown(dio.close);
      Map<String, dynamic>? posted;
      var serverVisible = false;
      late final Map<String, dynamic> projection;
      api.on(
        'GET',
        _path,
        (_) => FakeReply(200, {
          'items': [
            if (posted != null) projection,
            if (serverVisible) cache.confirmed,
          ],
        }),
      );
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.method == 'POST' && options.uri.path == _path) {
              posted = Map<String, dynamic>.from(options.data as Map);
              projection = {...posted!, 'id': -72, '_local_pending': true};
              events.add([_op(projection)]);
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 201,
                  data: {...posted!, 'id': -72},
                  extra: {offlineQueuedExtraKey: true},
                ),
              );
              return;
            }
            handler.next(options);
          },
        ),
      );
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(dio),
            locationServiceProvider.overrideWithValue(AnnouncementHouses()),
            offlineIdentityProvider.overrideWithBuild((_, _) => _identity),
            outboxActorScopeProvider.overrideWithValue(_actor),
            offlineOutboxRepositoryProvider.overrideWithValue(queue),
            offlineCacheStoreProvider.overrideWithValue(cache),
            outboxActiveItemsProvider.overrideWith((_) => events.stream),
            permissionStateProvider.overrideWithBuild(
              (_, _) => const PermissionSnapshot(
                isLoaded: true,
                permissions: {
                  PermissionKey.announcementRead: true,
                  PermissionKey.announcementCreate: true,
                  PermissionKey.announcementUpdate: true,
                },
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AnnouncementsManagementScreen(),
          ),
        ),
      );
      events.add([]);
      await t.pumpAndSettle();
      await t.tap(find.text('Создать'));
      await t.pumpAndSettle();
      await t.tap(find.text('Дома'));
      await t.pumpAndSettle();
      await t.tap(find.text('Выбрать дома...'));
      await t.pumpAndSettle();
      for (final id in [11, 12]) {
        await t.tap(find.text('Мира, $id'));
        await t.pumpAndSettle();
      }
      await t.tap(find.text('Выбрать (2)'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField).first, _title);
      await t.enterText(find.byType(TextFormField).last, 'Ремонт сети');
      await t.tap(find.text('Опубликовать').first);
      await t.pumpAndSettle();
      expect(posted?['target_type'], 'location');
      expect(posted?['target_location_ids'], [11, 12]);
      expect(
        find.text('Сохранено на устройстве. Ожидает подтверждения'),
        findsOneWidget,
      );
      expect(find.textContaining('опубликовано для жильцов'), findsNothing);
      expect(find.text('Ожидает подтверждения'), findsOneWidget);
      expect(find.text('2 дома'), findsOneWidget);
      expect(find.text(_title), findsOneWidget);
      expect(find.text('Редактировать'), findsNothing);
      events.add([
        _op(projection, status: OutboxStatus.failedNeedsReview),
        _op({
          ...projection,
          'id': -90,
          'title': 'Чужой пользователь',
        }, user: 15),
        _op({...projection, 'id': -91, 'title': 'Чужая организация'}, org: 5),
      ]);
      await t.pumpAndSettle();
      expect(find.text(_reason), findsOneWidget);
      expect(find.text('Требует проверки'), findsOneWidget);
      expect(find.textContaining('Чуж'), findsNothing);
      events.add([_op(projection, status: OutboxStatus.syncing)]);
      await t.pumpAndSettle();
      expect(find.text(_reason), findsNothing);
      cache.confirmed = {'id': 57, ..._fields()};
      queue.receipt = _op(cache.confirmed!, status: OutboxStatus.synced);
      events.add([]);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('announcement_-72')), findsNothing);
      expect(find.byKey(const ValueKey('announcement_57')), findsOneWidget);
      expect(find.textContaining('Опубликовано'), findsOneWidget);
      expect(find.text(_title), findsOneWidget);
      expect(find.text('Ожидает подтверждения'), findsNothing);
      serverVisible = true;
      final container = ProviderScope.containerOf(
        t.element(find.byType(AnnouncementsManagementScreen)),
        listen: false,
      );
      final before = api.calls.length;
      container
          .read(realtimeEventBusProvider)
          .publish(
            RealtimeDomainEvent(
              entityType: _collection,
              action: RealtimeAction.create,
              rawAction: 'create',
              entityIdInt: 57,
              receivedAt: DateTime.now(),
            ),
          );
      await t.pump();
      await t.pumpAndSettle();
      expect(api.calls.length, greaterThan(before));
      await t.pumpAndSettle();
      expect(find.text(_title), findsOneWidget);
      expect(find.text('2 дома'), findsOneWidget);
      expect(find.text('Редактировать'), findsOneWidget);
    },
  );
}
