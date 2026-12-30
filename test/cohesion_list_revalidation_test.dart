import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/announcement_publications.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/announcements_management_screen.dart';
import 'package:teploservice_flutter/screens/extra_services_screen.dart';
import 'package:teploservice_flutter/screens/tariffs_screen.dart';
import 'package:teploservice_flutter/screens/whatsapp_broadcast_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/gis_executor_service.dart';
import 'package:teploservice_flutter/services/list_revalidation.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';

import 'offline/fake_adapter.dart';

Map<String, dynamic> _tariff(int rate) => {
  'id': 1,
  'rate': rate,
  'is_active': true,
  'service': 'maintenance',
  'unit': 'per_sqm',
  'location_name': 'Дом',
  'effective_from': '2026-01-01',
};

class _Server {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  late final store = OfflineCacheStore(db);
  final adapter = FakeAdapter();
  late final dio = fakeDio(adapter);
  final release = Completer<void>();
  int saved = 0;
  final processed = Completer<void>();
  bool allowed = true;
  int session = 1;
  final bus = RealtimeEventBus();

  Future<void> warm(
    String collection,
    String section,
    Map<String, dynamic> row,
  ) async {
    addTearDown(db.close);
    addTearDown(dio.close);
    addTearDown(bus.dispose);
    await store.putRecords(collection, [
      OfflineRecord(
        '1',
        row,
        parentId: OfflineCacheStore.parentFor(collection, row),
      ),
    ]);
    await store.markWarmed(section);
    await store.markWarmed('all');
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) async {
          if (response.requestOptions.extra[offlineSkipFallbackExtraKey] ==
              true) {
            await release.future;
          }
          handler.next(response);
        },
      ),
    );
    dio.interceptors.add(
      OfflineCacheInterceptor(
        () => store,
        () => false,
        requireListOwner: true,
        sessionKey: () => session,
        canRead: (_) => allowed,
        revalidate: (request) async {
          try {
            await dio.fetch<dynamic>(request);
          } finally {
            saved++;
            if (!processed.isCompleted) processed.complete();
          }
        },
      ),
    );
  }

  Future<void> open(WidgetTester t, Widget page) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          dioProvider.overrideWithValue(dio),
          realtimeEventBusProvider.overrideWithValue(bus),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              isLoaded: true,
              permissions: {
                PermissionKey.announcementRead: true,
                PermissionKey.scopeAllObjects: true,
              },
            ),
          ),
          offlineIdentityProvider.overrideWithBuild(
            (_, _) => (org: 7, user: 3, suffix: 't', folder: 't'),
          ),
          announcementPublicationsProvider.overrideWith((_) => []),
          isOfflineProvider.overrideWithValue(false),
        ],
        child: MaterialApp(home: page),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> finish([WidgetTester? t]) async {
    release.complete();
    if (t != null) {
      await t.pumpAndSettle();
    } else {
      await processed.future.timeout(const Duration(seconds: 3));
    }
    expect(saved, greaterThan(0));
  }
}

void main() {
  testWidgets('Тариф 42 сменяется на 49 на открытом экране за один GET', (
    t,
  ) async {
    final s = _Server();
    await s.warm(OfflineCollections.tariff, 'tariffs', _tariff(42));
    s.adapter
      ..on('GET', '/api/v1/tariffs/', (_) => FakeReply(200, [_tariff(49)]))
      ..on(
        'GET',
        '/api/v1/extra-services/',
        (_) => const FakeReply(200, {'items': []}),
      );
    await s.open(t, const TariffsScreen());
    expect(find.textContaining('42'), findsOneWidget);
    await s.finish(t);
    expect(
      (await s.store.getRecord(OfflineCollections.tariff, '1'))?['rate'],
      49,
    );
    expect(s.adapter.calls.where((c) => c.endsWith('/tariffs/')), hasLength(1));
    expect(find.textContaining('49'), findsOneWidget);
    expect(find.textContaining('42'), findsNothing);
  });

  testWidgets('Обновляется открытый справочник допуслуг', (t) async {
    final s = _Server();
    Map<String, dynamic> item(String label) => {
      'id': 1,
      'code': 'parking',
      'name': label,
      'is_active': true,
      'unit': 'fixed',
    };
    await s.warm(OfflineCollections.extraService, 'tariffs', item('Место 42'));
    s.adapter
      ..on(
        'GET',
        '/api/v1/extra-services/',
        (_) => FakeReply(200, {
          'items': [item('Место 49')],
          'total': 1,
        }),
      )
      ..on(
        'GET',
        '/api/v1/extra-services/portal-catalog',
        (_) => const FakeReply(200, {'items': []}),
      );
    await s.open(t, const ExtraServicesScreen());
    expect(find.text('Место 42'), findsOneWidget);
    await s.finish(t);
    expect(find.text('Место 49'), findsOneWidget);
    expect(find.text('Место 42'), findsNothing);
    expect(
      s.adapter.calls.where((c) => c.endsWith('/extra-services/')),
      hasLength(1),
    );
  });

  testWidgets('Обновляются объявления текущей вкладки', (t) async {
    final s = _Server();
    Map<String, dynamic> item(String title) => {
      'id': 1,
      'title': title,
      'target_type': 'all',
      'status': 'active',
      'body': 'Описание',
    };
    await s.warm(
      OfflineCollections.residentAnnouncement,
      'announcements',
      item('Заголовок 42'),
    );
    s.adapter.on(
      'GET',
      '/api/v1/announcements',
      (_) => FakeReply(200, {
        'items': [item('Заголовок 49')],
      }),
    );
    await s.open(t, const AnnouncementsManagementScreen());
    expect(find.text('Заголовок 42'), findsOneWidget);
    await s.finish(t);
    expect(find.text('Заголовок 49'), findsOneWidget);
    expect(find.text('Заголовок 42'), findsNothing);
    expect(
      s.adapter.calls.where((c) => c.endsWith('/announcements')),
      hasLength(1),
    );
  });

  testWidgets('Вход в рассылки во время первого GET не дублирует его', (
    t,
  ) async {
    final s = _Server();
    Map<String, dynamic> item(String title) => {
      'id': 1,
      'title': title,
      'status': title.endsWith('42') ? 'queued' : 'completed',
      'total_count': 1,
    };
    await s.warm(
      OfflineCollections.whatsappCampaign,
      'whatsapp_campaigns',
      item('Кампания 42'),
    );
    s.adapter
      ..on('GET', '/api/v1/locations/', (_) => const FakeReply(200, []))
      ..on('GET', '/api/v1/boiler-houses/', (_) => const FakeReply(200, []))
      ..on(
        'GET',
        '/api/v1/whatsapp/session/status',
        (_) => const FakeReply(200, {'org_id': '7', 'status': 'ready'}),
      )
      ..on(
        'GET',
        '/api/v1/whatsapp/bot/settings',
        (_) => const FakeReply(200, {}),
      )
      ..on(
        'GET',
        '/api/v1/whatsapp/recipients',
        (_) => const FakeReply(200, {'items': [], 'total': 0}),
      )
      ..on(
        'GET',
        '/api/v1/whatsapp/campaigns',
        (_) => FakeReply(200, {
          'items': [item('Кампания 49')],
        }),
      );
    await s.open(t, const WhatsappBroadcastScreen());
    await t.tap(find.text('Рассылки · 1'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 4));
    expect(find.text('Кампания 42'), findsOneWidget);
    await s.finish(t);
    expect(find.text('Кампания 49'), findsOneWidget);
    expect(find.text('Кампания 42'), findsNothing);
    expect(
      s.adapter.calls.where((c) => c.endsWith('/campaigns')),
      hasLength(1),
    );
    await t.pumpWidget(const SizedBox.shrink());
  });

  for (final change in [
    'filter',
    'session',
    'permission',
    'event',
    'snapshot',
    'disposed',
    'offline',
    'malformed',
  ]) {
    testWidgets('Поздний ответ не заменяет список: $change', (t) async {
      final s = _Server();
      await s.warm(OfflineCollections.tariff, 'tariffs', _tariff(42));
      s.adapter
        ..on(
          'GET',
          '/api/v1/tariffs/',
          (r) => change == 'offline'
              ? const FakeReply.offline()
              : change == 'malformed'
              ? const FakeReply(200, {'unexpected': true})
              : FakeReply(200, [
                  _tariff(r.queryParameters['active_only'] == false ? 55 : 49),
                ]),
        )
        ..on(
          'GET',
          '/api/v1/extra-services/',
          (_) => const FakeReply(200, {'items': []}),
        );
      await s.open(t, const TariffsScreen());
      expect(find.textContaining('42'), findsOneWidget);
      switch (change) {
        case 'filter':
          await t.tap(find.byTooltip('Показать неактивные'));
        case 'session':
          s.session++;
        case 'permission':
          s.allowed = false;
        case 'event':
          s.bus.publish(
            RealtimeDomainEvent(
              entityType: 'tariff',
              entityId: '1',
              entityIdInt: 1,
              action: RealtimeAction.update,
              rawAction: 'update',
              entityData: _tariff(55),
              receivedAt: DateTime.now(),
            ),
          );
        case 'snapshot':
          await s.store.invalidateHttpByPathPrefix('/tariffs');
        case 'disposed':
          await t.pumpWidget(const SizedBox.shrink());
      }
      await t.pumpAndSettle();
      await s.finish(t);
      expect(find.textContaining('49'), findsNothing);
      if (change != 'disposed') {
        expect(
          find.textContaining(
            ['filter', 'event'].contains(change) ? '55' : '42',
          ),
          findsOneWidget,
        );
      }
      expect(
        (await s.store.getRecord(OfflineCollections.tariff, '1'))?['rate'],
        change == 'filter' ? 55 : 42,
      );
    });
  }

  test(
    'Отложенная подписка /accounts получает единственный ответ с тем же query',
    () async {
      final s = _Server();
      await s.warm(OfflineCollections.account, 'accounts', {
        'id': 1,
        'location_id': 9,
        'fio': 'До',
      });
      s.adapter.on(
        'GET',
        '/api/v1/accounts/',
        (r) => const FakeReply(200, [
          {'id': 1, 'location_id': 9, 'fio': 'После'},
        ]),
      );
      final read = ListRevalidation();
      final initial = await s.dio.get(
        '/accounts/',
        queryParameters: {'limit': 100, 'skip': 0, 'location_id': 9},
        options: read.options(
          Options(headers: {'X-Test': 'header'}, extra: {'test': 'extra'}),
        ),
      );
      expect(initial.extra[offlineCacheExtraKey], isTrue);
      expect(initial.data.single['fio'], 'До');
      await s.finish();
      final delivered = <String>[];
      read.listen((r) => delivered.add(r.data.single['fio'] as String));
      read.listen((r) => delivered.add('duplicate'));
      expect(delivered, ['После']);
      final request = s.adapter.requests.single;
      expect(request.headers['X-Test'], 'header');
      expect(request.extra['test'], 'extra');
      expect(request.queryParameters['location_id'], 9);
    },
  );

  for (final change in [
    'permission',
    'session',
    'cancel',
    'snapshot',
    'query',
    'server',
  ]) {
    test('Буфер не отдаёт старый ответ при изменении $change', () async {
      final s = _Server();
      await s.warm(OfflineCollections.tariff, 'tariffs', _tariff(42));
      s.adapter.on('GET', '/api/v1/tariffs/', (r) {
        if (change == 'query') r.queryParameters['active_only'] = false;
        if (change == 'server') r.baseUrl = 'https://other.invalid/api/v1';
        return FakeReply(200, [_tariff(49)]);
      });
      final read = ListRevalidation();
      final initial = await s.dio.get(
        '/tariffs/',
        queryParameters: {'active_only': true},
        options: read.options(),
      );
      expect(initial.data.single['rate'], 42);
      await s.finish();
      switch (change) {
        case 'permission':
          s.allowed = false;
        case 'session':
          s.session++;
        case 'cancel':
          read.cancel();
        case 'snapshot':
          await s.store.invalidateHttpByPathPrefix('/tariffs');
      }
      var deliveries = 0;
      read.listen((_) => deliveries++);
      expect(deliveries, 0);
      if (change == 'query' || change == 'server') {
        expect(
          (await s.store.getRecord(OfflineCollections.tariff, '1'))?['rate'],
          42,
        );
      }
    });
  }

  testWidgets(
    'Сохранены правка, удаление и новый тариф из очереди, остальные строки обновлены',
    (t) async {
      final s = _Server();
      final pending = {..._tariff(42), '_local_pending': true};
      await s.warm(OfflineCollections.tariff, 'tariffs', pending);
      await s.store.putRecords(OfflineCollections.tariff, [
        OfflineRecord('-3', {...pending, 'id': -3, 'rate': 44}),
      ]);
      for (final id in [1, 2, -3]) {
        await s.db
            .into(s.db.offlineOutbox)
            .insert(
              OfflineOutboxCompanion.insert(
                idempotencyKey: 'change-$id',
                operationType: 'mutation:tariff',
                title: 'Тариф',
                endpoint: '/tariffs/',
                payloadJson: '{}',
                docId: Value(id),
                clientCreatedAt: DateTime.now(),
                updatedAt: DateTime.now(),
              ),
            );
      }
      s.adapter
        ..on(
          'GET',
          '/api/v1/tariffs/',
          (_) => FakeReply(200, [
            _tariff(49),
            {..._tariff(50), 'id': 2},
            {..._tariff(51), 'id': 4},
          ]),
        )
        ..on(
          'GET',
          '/api/v1/extra-services/',
          (_) => const FakeReply(200, {'items': []}),
        );
      await s.open(t, const TariffsScreen());
      await s.finish(t);
      Future<void> checkPending() async {
        for (final rate in ['42', '44', '51']) {
          expect(find.textContaining(rate), findsOneWidget);
        }
        expect(find.textContaining('49'), findsNothing);
        expect(find.textContaining('50'), findsNothing);
        expect(
          (await s.store.getRecord(OfflineCollections.tariff, '1'))?['rate'],
          42,
        );
        expect(await s.store.getRecord(OfflineCollections.tariff, '2'), isNull);
        expect(
          (await s.store.getRecord(OfflineCollections.tariff, '4'))?['rate'],
          51,
        );
      }

      await checkPending();
      final reload = t
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await t.pumpAndSettle();
      await reload;
      expect(
        s.adapter.calls.where((c) => c.endsWith('/tariffs/')),
        hasLength(2),
      );
      await checkPending();
    },
  );

  testWidgets(
    'Исполнители ГИС обновляются один раз, ручной refresh запускает следующий GET',
    (t) async {
      final s = _Server();
      Map<String, dynamic> item(String name) => {
        'id': 1,
        'is_active': true,
        'full_name': name,
      };
      await s.warm(
        OfflineCollections.gisExecutor,
        'gis_executors',
        item('Исполнитель 42'),
      );
      s.adapter.on(
        'GET',
        '/api/v1/gis/executors',
        (_) => FakeReply(200, [
          item('Исполнитель ${s.adapter.calls.length == 1 ? 49 : 55}'),
        ]),
      );
      await s.open(
        t,
        Consumer(
          builder: (_, ref, _) => Text(
            ref.watch(gisExecutorsProvider).value?.single.fullName ?? '...',
          ),
        ),
      );
      expect(find.text('Исполнитель 42'), findsOneWidget);
      await s.finish(t);
      expect(find.text('Исполнитель 49'), findsOneWidget);
      expect(s.adapter.calls, hasLength(1));
      final app = ProviderScope.containerOf(
        t.element(find.text('Исполнитель 49')),
      );
      final refreshed = app.refresh(gisExecutorsProvider.future);
      await t.pumpAndSettle();
      await refreshed;
      expect(find.text('Исполнитель 55'), findsOneWidget);
      expect(s.adapter.calls, hasLength(2));
    },
  );

  test(
    'Без владельца, при поиске или догрузке онлайн сразу читается сервер',
    () async {
      final s = _Server();
      await s.warm(OfflineCollections.tariff, 'tariffs', _tariff(42));
      s.adapter.on(
        'GET',
        '/api/v1/tariffs/',
        (_) => FakeReply(200, [_tariff(49)]),
      );
      for (final q in <Map<String, dynamic>?>[
        null,
        {'q': 'tariff'},
        {'search': 'tariff'},
        {'skip': 100},
        {'skip': 0, 'offset': 100},
      ]) {
        final result = await s.dio.get(
          '/tariffs/',
          queryParameters: q,
          options: q == null ? null : ListRevalidation().options(),
        );
        expect(result.data.single['rate'], 49);
        expect(result.extra[offlineCacheExtraKey], isNull);
      }
      expect(s.adapter.calls, hasLength(5));
      expect(s.saved, 0);
    },
  );

  // Ещё шесть активных маршрутов. Остальные шесть подписчиков покрыты выше.
  for (final (path, collection, paged) in [
    ('/org-requisites', OfflineCollections.orgRequisites, false),
    ('/meters', OfflineCollections.meter, true),
    ('/residents', OfflineCollections.resident, false),
    ('/benefits', OfflineCollections.benefit, false),
    ('/debt-notices', OfflineCollections.debtNotice, false),
    ('/subsidies', OfflineCollections.subsidy, true),
  ]) {
    test(
      'Первая страница $path связывает локальную строку и свежий ответ',
      () async {
        final s = _Server();
        await s.warm(collection, OfflineCacheStore.warmSection(collection)!, {
          'id': 1,
          'name': 'До',
        });
        const rows = [
          {'id': 1, 'name': 'После'},
        ];
        s.adapter.on(
          'GET',
          '/api/v1$path/',
          (_) => FakeReply(200, paged ? {'items': rows, 'total': 1} : rows),
        );
        final owner = ListRevalidation();
        final initial = await s.dio.get('$path/', options: owner.options());
        String name(Response<dynamic> r) =>
            (paged ? r.data['items'] : r.data).single['name'] as String;
        final names = <String>[];
        owner.apply(initial, (r) => names.add(name(r)));
        expect(names, ['До']);
        await s.finish();
        expect(names, ['До', 'После']);
        expect(s.adapter.calls, hasLength(1));
      },
    );
  }

  test('Шесть корней без получателя не запускают фоновый GET', () async {
    final s = _Server();
    await s.warm(OfflineCollections.meterReading, 'meter_readings', {'id': 1});
    await s.store.putRecords(OfflineCollections.legalCase, [
      const OfflineRecord('1', {'account_id': 1}),
    ]);
    for (final path in [
      '/meter-readings',
      '/legal-cases',
      '/house-documents',
      '/house-works',
      '/work-plans',
      '/work-reports',
    ]) {
      s.adapter.on('GET', '/api/v1$path', (_) => const FakeReply(200, []));
      final response = await s.dio.get(path);
      expect(response.extra[offlineCacheExtraKey], isNull, reason: path);
    }
    expect(s.adapter.calls, hasLength(6));
    expect(s.saved, 0);
  });
}
