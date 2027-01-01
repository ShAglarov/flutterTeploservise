import 'dart:async';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/cached_tile_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/cashier_detail/cashier_operation_panel.dart';
import 'package:teploservice_flutter/screens/cashier_detail_screen.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/screens/settings_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/offline_cache_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/heating_network/network_legend_pill.dart';

import '../offline/fake_adapter.dart';
import '../support/action_rights.dart';

class _Device extends Fake implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => 'office';
}

class _Unread extends UnreadCountsNotifier {
  @override
  Map<int, int> build() => const {};
  @override
  Future<void> fetchAll() async {}
}

class _Users extends UsersNotifier {
  @override
  UsersState build() => UsersState();
}

class _Schedule extends Fake implements IncidentScheduleManager {}

const _directory = OfflineCollections.whatsappDirectory;
const _org = 4;
const _me = 9;
final _ref = Provider<Ref>((ref) => ref);
Map<String, dynamic> _user(int id, String surname) => {
  'id': id,
  'organization_id': _org,
  'role': 'OFFICE_WORKER',
  'username': 'employee$id',
  'last_name': surname,
  'email': 'u$id@example.invalid',
  'is_active': true,
  'created_at': '2026-01-01T10:00:00Z',
};

Future<void> _turn(WidgetTester t) async {
  await t.pump(Duration.zero);
  await t.pump(const Duration(milliseconds: 350));
  await t.pump(Duration.zero);
  await t.pump();
}

/// Настоящий вход v3, HTTP-адаптер в памяти. Ответ фоновой страницы
/// удерживается до проверки кадра, локальной проекции и подтверждения.
class _Client {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final transport = RealtimeTransport(() => _org, currentUser: () => _me);
  final outgoing = <Frame>[];
  final api = FakeAdapter();
  late final dio = fakeDio(api);
  final device = _Device();
  late final socket = RealtimeService(SecureStorageService(), device);
  late final ProviderContainer scope;
  late final ActionRights rights;
  late final SyncRepository repo = scope.read(syncRepositoryProvider);
  late final cache = scope.read(offlineCacheStoreProvider);
  late final warm = scope.read(offlineCacheServiceProvider);
  late final sync = DataSyncService(scope.read(_ref), repo, socket, device);
  final release = Completer<void>();
  bool waiting = false;
  int after = 0;

  _Client(Set<String> grants, {bool network = false, bool Function()? liveSession}) {
    SharedPreferences.setMockInitialValues({});
    rights = ActionRights({...grants, PermissionKey.announcementRead});
    scope = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        offlineIdentityProvider.overrideWithBuild(
          (_, _) => (user: _me, org: _org, suffix: '_qa', folder: 'qa'),
        ),
        currentOrganizationProvider.overrideWithBuild((_, _) => _org),
        currentOrganizationFunctionProvider.overrideWithBuild((_, _) => OrganizationFunction.rso),
        permissionStateProvider.overrideWith(() => rights),
        currentUserProvider.overrideWith((_) async => APIUserResponse.fromJson(_user(_me, 'Сотрудник'))),
        dioProvider.overrideWithValue(dio),
        deviceIdServiceProvider.overrideWithValue(device),
        realtimeServiceProvider.overrideWithValue(socket),
        realtimeTransportProvider.overrideWithValue(transport),
        isOfflineProvider.overrideWithValue(false),
        serverReachabilityProvider.overrideWithBuild((_, _) => ServerReachability.reachable),
        appUpdateVersionProvider.overrideWithValue(null),
        if (network) ...[
          usersWithPresenceProvider.overrideWith(_Users.new),
          usersMapProvider.overrideWithValue(const AsyncData({})),
          unreadCountsProvider.overrideWith(_Unread.new),
          resolvedMapTileSourceProvider.overrideWithValue(
            const MapTileConfig(urlTemplate: 'http://127.0.0.1:1/{z}/{x}/{y}.png'),
          ),
          incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
          pendingCountsProvider.overrideWith((ref) => Stream.value(const PendingCounts())),
          syncActivityProvider.overrideWith((ref) => Stream.value(const SyncActivity(isSyncing: false))),
        ],
        outboxActorScopeProvider.overrideWithValue(const OutboxActorScope(organizationId: _org, userId: _me)),
        outboxSummaryProvider.overrideWith((_) => Stream.value(const OutboxSummary())),
        outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
      ],
    );
    transport.bind(
      (scopes, {required recovery, required entityIds, required actionHead}) => sync.applyCommittedScopes(
        scopes,
        recovery: recovery,
        entityIds: entityIds,
        actionHead: actionHead,
        liveSession: liveSession,
      ),
    );
    transport.open(dio.options.baseUrl, outgoing.add);
    transport.handle({'type': 'ready', 'v': 3, 'replay': true, 'organization_id': _org, 'user_id': _me});
    api.on(
      'GET',
      '/api/v1/sync/status',
      (_) => const FakeReply(200, {
        'last_action_id': 100,
        'bootstrap_ids': true,
        'sections': {
          _directory: {'count': 1, 'watermark': 'one'},
        },
      }),
    );
    api.on(
      'GET',
      '/api/v1/sync/bootstrap',
      (req) => FakeReply(200, {
        'section': req.queryParameters['section'],
        'items': [
          {'id': 1},
        ],
        'has_more': false,
      }),
    );
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (r, h) async {
          if (r.requestOptions.queryParameters['section'] == _directory) {
            waiting = true;
            await release.future;
            waiting = false;
          }
          h.next(r);
        },
      ),
    );
    addTearDown(() async {
      if (!release.isCompleted) release.complete();
      transport.detach();
      sync.dispose();
      socket.dispose();
      scope.dispose();
      dio.close();
      await db.close();
    });
  }

  Future<void> start(WidgetTester tester, Widget view) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope,
        child: MaterialApp(home: view),
      ),
    );
    await _turn(tester);
    expect(outgoing.last['type'], 'resume');
    // Любой экран может открыться во время фоновой передачи контактов.
    warm.queueRecipientRefresh();
    await _turn(tester);
    expect(waiting, isTrue);
    expect(await cache.getRecord(_directory, '1'), isNull);
  }

  Future<void> change(WidgetTester tester, Map<String, List<String>> effects) async {
    expect(waiting, isTrue);
    transport.handle({
      'type': 'changes',
      'v': 3,
      'epoch': 'test',
      'organization_id': _org,
      'after': after,
      'through': after + 1,
      'head': after + 1,
      'effects': effects,
      'last_action_id': 101 + after,
      'bootstrap_ids': true,
    });
    await _turn(tester);
    expect(transport.diagnostics.issue, isNull, reason: '${api.calls}');
    expect(outgoing.last['applied_through'], ++after, reason: '${api.calls}');
    expect(waiting, isTrue);
  }

  Future<void> finish(WidgetTester tester) async {
    release.complete();
    await _turn(tester);
    expect(waiting, isFalse);
    expect(transport.diagnostics.acknowledged, after);
    if (!scope.read(permissionStateProvider).hasPermission(PermissionKey.announcementRead)) {
      expect(await cache.getRecord(_directory, '1'), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }
}

Map<String, dynamic> _graph(int revision) => {
  'nodes': [
    for (final n in [1, 2])
      {
        'id': n,
        'local_uuid': 'node-$n',
        'node_type': 'heat_chamber',
        'latitude': 42.984 + n * .001,
        'longitude': 47.504 + n * .001,
        'valves': [],
      },
  ],
  'segments': [
    if (revision > 0)
      {
        'id': 38,
        'local_uuid': 'seg-38',
        'start_node_id': 1,
        'end_node_id': 2,
        'start_node_local_uuid': 'node-1',
        'end_node_local_uuid': 'node-2',
        'name': 'Участок 38',
        'coordinates': [
          [42.985, 47.505],
          [42.9852, 47.505 + revision * .0002],
          [42.986, 47.506],
        ],
        'network_role': 'branch',
        'contour': 'heating',
        'pipe_count': 2,
        'dn_supply_mm': 150,
        'material': 'steel_welded',
        'insulation_type': 'ppu_pe',
        'laying_method': 'channel',
        'is_draft': false,
        'updated_at': '2026-01-01T10:00:0${revision}Z',
      },
  ],
};

Map<String, dynamic> _details(int paid) => {
  'id': 77,
  'account_id': 10,
  'account_number': 'Учебный-77',
  'period_date': '2026-09-01',
  'is_latest_period': true,
  'document_status': 'debt',
  'services': [
    {'key': 'heating', 'label': 'Отопление', 'charged': 1000, 'paid': paid, 'debt_end': 1000 - paid},
  ],
  'totals': {'charged': 1000, 'paid': paid, 'debt_end': 1000 - paid},
};

void main() {
  testWidgets('v3. Новая трасса, перенос точки и удаление на карте не ждут контактов', (tester) async {
    final c = _Client({PermissionKey.heatingNetworkRead}, network: true);
    final tiles = CachedTileProviderManager.instance.tileProvider as CachedTileProvider;
    final blank = InterceptorsWrapper(
      onRequest: (request, handler) {
        handler.resolve(
          Response<List<int>>(requestOptions: request, data: TileProvider.transparentImage, statusCode: 200),
        );
      },
    );
    tiles.dio.interceptors.add(blank);
    addTearDown(() => tiles.dio.interceptors.remove(blank));
    var revision = 0;
    c.api.on('GET', '/api/v1/heating-network/full', (_) => FakeReply(200, _graph(revision)));
    await c.start(tester, const MapScreen());
    final page = tester.state<MapScreenState>(find.byType(MapScreen));
    expect(find.byType(NetworkLegendPill), findsNothing);
    for (final next in [1, 2, 0, 3]) {
      revision = next;
      await c.change(tester, {
        'pipe_segment': ['38'],
      });
      final segments = await c.repo.getActivePipeSegments();
      final lines = tester
          .widgetList<PolylineLayer>(find.bySubtype<PolylineLayer>())
          .expand((w) => w.polylines);
      if (next == 0) {
        expect(segments, isEmpty);
        expect(lines, isEmpty);
        expect(find.byType(NetworkLegendPill), findsNothing);
      } else {
        final point = LatLng(42.9852, 47.505 + revision * .0002);
        expect(segments.single.coordinates[1], point);
        expect(c.scope.read(mapDataProvider).pipeSegments.single.backendId, 38);
        expect(lines.any((l) => l.points.contains(point)), isTrue);
        expect(tester.widget<NetworkLegendPill>(find.byType(NetworkLegendPill)).segmentsCount, 1);
      }
      expect(tester.state<MapScreenState>(find.byType(MapScreen)), same(page));
    }
    c.rights.change({});
    await c.change(tester, {
      'user_permission': ['$_me'],
    });
    expect(await c.repo.getActivePipeSegments(), isEmpty);
    expect(c.scope.read(mapDataProvider).pipeSegments, isEmpty);
    expect(find.bySubtype<PolylineLayer>(), findsNothing);
    expect(find.byType(NetworkLegendPill), findsNothing);
    await c.finish(tester);
  });

  testWidgets('v3. Открытый список видит создание и изменение пользователя, затем отзыв права', (
    tester,
  ) async {
    final c = _Client({PermissionKey.userRead, PermissionKey.userCreate});
    final me = _user(_me, 'Сотрудник');
    Map<String, dynamic>? created;
    c.api.on('GET', '/api/v1/users/', (_) => FakeReply(200, [me, ?created]));
    c.api.on(
      'GET',
      '/api/v1/users/22',
      (_) => created == null ? const FakeReply(404) : FakeReply(200, created),
    );
    await c.cache.putRecords('user', [OfflineRecord('$_me', me)]);
    await c.start(tester, const UserManagementScreen());
    expect(find.byTooltip('Создать пользователя'), findsOneWidget);
    expect(find.text('Новичок'), findsNothing);
    for (final name in ['Новичок', 'Изменённый']) {
      created = _user(22, name);
      await c.change(tester, {
        'user': ['22'],
      });
      expect(find.text(name), findsOneWidget);
      expect((await c.cache.getRecord('user', '22'))?['last_name'], name);
    }
    created = null;
    await c.change(tester, {
      'user': ['22'],
    });
    expect(find.text('Изменённый'), findsNothing);
    expect(await c.cache.getRecord('user', '22'), isNull);
    c.rights.change({PermissionKey.userRead});
    await c.change(tester, {
      'user_permission': ['$_me'],
    });
    expect(find.byTooltip('Создать пользователя'), findsNothing);
    expect(find.text('Сотрудник'), findsOneWidget);
    c.rights.change({});
    await c.change(tester, {
      'user_permission': ['$_me'],
    });
    expect(find.byTooltip('Создать пользователя'), findsNothing);
    expect(find.textContaining('права доступа'), findsOneWidget);
    expect(await c.cache.getRecord('user', '$_me'), isNull);
    await c.finish(tester);
  });

  testWidgets('v3. Долг в кассе не ждёт дома при восполнении пропущенных правок', (tester) async {
    final c = _Client({
      PermissionKey.savedLocationRead,
      PermissionKey.accountRead,
      PermissionKey.accountCreate,
    }, liveSession: () => true);
    var paid = 0;
    c.api.on('GET', '/api/v1/payment-documents/77/details', (_) => FakeReply(200, _details(paid)));
    c.api.on(
      'GET',
      '/api/v1/payment-documents/77/operations',
      (_) => const FakeReply(200, {'operations': []}),
    );
    c.api.on('GET', '/api/v1/import/xls-details/10', (_) => const FakeReply(200, []));
    c.api.on('GET', '/api/v1/payment-documents/77', (_) => FakeReply(200, _details(paid)));
    c.api.on(
      'GET',
      '/api/v1/payment-documents/',
      (_) => FakeReply(200, {
        'items': [_details(paid)],
      }),
    );
    await c.cache.putRecords('payment_document', [OfflineRecord('77', _details(paid), parentId: 10)]);
    await c.start(tester, const CashierDetailScreen(docId: 77));
    final debt = find.byKey(const Key('cashier_debt_badge_amount'));
    expect(tester.widget<Text>(debt).data, '1\u00a0000\u00a0₽');
    int reads() => c.api.calls.where((v) => v.endsWith('/77/details')).length;
    final before = reads();
    final waitForHouse = Completer<void>();
    var requested = false;
    c.api.on(
      'GET',
      '/api/v1/locations/42',
      (_) => const FakeReply(200, {
        'id': 42,
        'name': 'Учебный дом',
        'latitude': 42.98,
        'longitude': 47.50,
        'created_at': '2027-01-01T10:00:00Z',
      }),
    );
    c.dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (r, h) async {
          if (r.requestOptions.uri.path.endsWith('/locations/42')) {
            requested = true;
            await waitForHouse.future;
          }
          h.next(r);
        },
      ),
    );
    paid = 350;
    c.transport.handle({
      'type': 'changes',
      'v': 3,
      'epoch': 'test',
      'organization_id': _org,
      'after': 0,
      'through': 1,
      'head': 2,
      'recovery': true,
      'effects': {
        'saved_location': ['42'],
        'payment_document': ['77'],
        'cashier_operation': ['11'],
      },
      'last_action_id': 101,
      'bootstrap_ids': true,
    });
    try {
      await _turn(tester);
      expect(requested, isTrue);
      expect(c.outgoing.last['type'], 'resume');
      expect(tester.widget<Text>(debt).data, '650\u00a0₽');
    } finally {
      waitForHouse.complete();
      await _turn(tester);
    }
    expect(c.transport.diagnostics.issue, isNull);
    expect(c.outgoing.last['applied_through'], 1);
    expect(reads(), before + 1);
    c.after = 1;
    expect((await c.cache.getRecord('payment_document', '77'))?['totals']['paid'], 350);
    expect(tester.widget<Text>(debt).data, '650\u00a0₽');
    await c.finish(tester);
  });

  testWidgets('v3. Оплата немедленно меняет остаток в открытой кассе, отзыв скрывает суммы', (tester) async {
    final c = _Client({PermissionKey.accountRead, PermissionKey.accountCreate});
    var paid = 0;
    c.api.on('GET', '/api/v1/payment-documents/77/details', (_) => FakeReply(200, _details(paid)));
    c.api.on(
      'GET',
      '/api/v1/payment-documents/77/operations',
      (_) => const FakeReply(200, {'operations': []}),
    );
    c.api.on('GET', '/api/v1/import/xls-details/10', (_) => const FakeReply(200, []));
    c.api.on('GET', '/api/v1/payment-documents/77', (_) => FakeReply(200, _details(paid)));
    c.api.on(
      'GET',
      '/api/v1/payment-documents/',
      (_) => FakeReply(200, {
        'items': [_details(paid)],
      }),
    );
    await c.cache.putRecords('payment_document', [OfflineRecord('77', _details(paid), parentId: 10)]);
    await c.start(tester, const CashierDetailScreen(docId: 77));
    final debt = find.byKey(const Key('cashier_debt_badge_amount'));
    expect(tester.widget<Text>(debt).data, '1\u00a0000\u00a0₽');
    paid = 350;
    await c.change(tester, {
      'payment_document': ['77'],
      'cashier_operation': ['11'],
    });
    expect(tester.widget<Text>(debt).data, '650\u00a0₽');
    expect((await c.cache.getRecord('payment_document', '77'))?['totals']['paid'], 350);
    c.rights.change({PermissionKey.accountCreate});
    await c.change(tester, {
      'user_permission': ['$_me'],
    });
    expect(debt, findsNothing);
    expect(find.text('Нет доступа к платёжному документу.'), findsOneWidget);
    expect(find.byType(CashierOperationPanel), findsNothing);
    expect(await c.cache.getRecord('payment_document', '77'), isNull);
    await c.finish(tester);
  });

  testWidgets('Открытая панель оплаты закрывается при отзыве, запоздалый GET не заменяет свежий остаток', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = _Client({PermissionKey.accountCreate});
    final delayed = Completer<void>();
    var loads = 0;
    c.api.on('GET', '/api/v1/payment-documents/77/details', (_) => FakeReply(200, _details(100 * (++loads))));
    c.api.on('GET', '/api/v1/import/xls-details/10', (_) => const FakeReply(200, []));
    c.dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (r, h) async {
          if (r.requestOptions.path.endsWith('/77/details') && loads == 2) await delayed.future;
          h.next(r);
        },
      ),
    );
    await c.start(tester, const CashierDetailScreen(docId: 77));
    expect(loads, 0);
    expect(find.text('Нет доступа к платёжному документу.'), findsOneWidget);
    c.rights.change({PermissionKey.accountRead, PermissionKey.accountCreate});
    await _turn(tester);
    final debt = find.byKey(const Key('cashier_debt_badge_amount'));
    expect(tester.widget<Text>(debt).data, '900\u00a0₽');
    await tester.tap(find.text('Принять оплату'));
    await _turn(tester);
    expect(find.byType(CashierOperationPanel), findsOneWidget);
    await c.change(tester, {
      'payment_document': ['77'],
    });
    expect(loads, 2);
    c.rights.change({PermissionKey.accountCreate});
    await c.change(tester, {
      'user_permission': ['$_me'],
    });
    expect(loads, 2);
    expect(find.byType(CashierOperationPanel, skipOffstage: false), findsNothing);
    expect(debt, findsNothing);
    c.rights.change({PermissionKey.accountRead});
    await _turn(tester);
    expect(loads, 3);
    expect(tester.widget<Text>(debt).data, '700\u00a0₽');
    delayed.complete();
    await _turn(tester);
    expect(tester.widget<Text>(debt).data, '700\u00a0₽');
    expect(find.text('Принять оплату'), findsNothing);
    await c.finish(tester);
  });

  testWidgets('v3. Устаревший ответ прогрева списка сотрудников не возвращает предыдущую фамилию', (
    tester,
  ) async {
    final c = _Client({PermissionKey.userRead});
    final me = _user(_me, 'Сотрудник');
    var target = _user(22, 'Прежняя');
    c.api.on('GET', '/api/v1/sync/status', (_) => const FakeReply(200, {'sections': {}}));
    c.api.on('GET', '/api/v1/users/', (_) => FakeReply(200, [me, target]));
    c.api.on('GET', '/api/v1/users/22', (_) => FakeReply(200, target));
    await c.cache.putRecords('user', [OfflineRecord('$_me', me), OfflineRecord('22', target)]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c.scope,
        child: const MaterialApp(home: UserManagementScreen()),
      ),
    );
    await _turn(tester);
    expect(find.text('Прежняя'), findsOneWidget);
    c.dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (r, h) async {
          if (r.requestOptions.path == '/users/' && r.requestOptions.queryParameters['limit'] == 1000) {
            c.waiting = true;
            await c.release.future;
            c.waiting = false;
          }
          h.next(r);
        },
      ),
    );
    final warming = c.warm.warmCache(force: true);
    await _turn(tester);
    expect(c.warm.isRunning, isTrue);
    target = _user(22, 'Новая');
    await c.change(tester, {
      'user': ['22'],
    });
    expect(find.text('Новая'), findsOneWidget);
    expect((await c.cache.getRecord('user', '22'))?['last_name'], 'Новая');
    c.release.complete();
    await _turn(tester);
    await warming;
    expect(c.warm.isRunning, isFalse);
    expect(find.text('Новая'), findsOneWidget);
    expect((await c.cache.getRecord('user', '22'))?['last_name'], 'Новая');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
