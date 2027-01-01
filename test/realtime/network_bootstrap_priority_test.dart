import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/request_priority.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';

import '../offline/fake_adapter.dart';
import '../support/action_rights.dart';

final _ref = Provider<Ref>((ref) => ref);
const _accounts = OfflineCollections.account;
const _changes = {
  'network_node': {'1', '2'},
  'pipe_segment': {'38'},
};

// One page has two handoffs: before downloading it and before publishing.
// Deliver the event at the latter, without a timer or pausing the writer.
class _Handoff extends RequestPriority {
  int checks = 0;
  late void Function() incoming;

  @override
  Future<void> yieldToCommands({Duration? maxWait}) {
    if (++checks == 2) incoming();
    return super.yieldToCommands(maxWait: maxWait);
  }
}

class _Store extends OfflineCacheStore {
  _Store(super.db) : super(organizationId: 5);
  final order = <String>[];

  @override
  Future<bool> saveIfCurrent(
    String path,
    Object token,
    Future<void> Function() save,
  ) {
    if (path == '/accounts') order.add('accounts');
    return super.saveIfCurrent(path, token, save);
  }
}

void main() {
  for (final source in [
    'changes',
    'priority',
    'changes + log',
    'opening map',
    'queued',
    'replay',
  ]) {
    test('Первая труба и публикация снимка ЛС, $source', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final store = _Store(db);
      await store.ensureOwner(77);
      final priority = _Handoff();
      addTearDown(priority.dispose);
      final server = FakeAdapter();
      final dio = fakeDio(server);
      addTearDown(dio.close);
      dio.interceptors.add(OfflineCacheInterceptor(() => store, () => false));
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          dioProvider.overrideWithValue(dio),
          isOfflineProvider.overrideWithValue(false),
          requestPriorityProvider.overrideWithValue(priority),
          offlineCacheStoreProvider.overrideWithValue(store),
          permissionStateProvider.overrideWith(
            () => ActionRights({
              PermissionKey.heatingNetworkRead,
              PermissionKey.accountRead,
            }),
          ),
        ],
      );
      addTearDown(container.dispose);
      final repo = container.read(syncRepositoryProvider);
      final device = DeviceIdService(SecureStorageService());
      final ws = RealtimeService(SecureStorageService(), device);
      addTearDown(ws.dispose);
      final sync = DataSyncService(container.read(_ref), repo, ws, device);
      addTearDown(sync.dispose);
      final cache = OfflineCacheService(
        dio: dio,
        store: store,
        priority: priority,
        repository: repo,
        hasPermission: (_) => true,
        refreshProfile: () async {},
      );
      addTearDown(cache.dispose);
      server.on(
        'GET',
        '/api/v1/sync/bootstrap',
        (_) => FakeReply(200, {
          'section': 'accounts',
          'items': [
            for (int i = 1; i <= 1000; i++) {'id': i, 'location_id': 140},
          ],
          'next_cursor': 1000,
          'has_more': false,
        }),
      );
      server.on(
        'GET',
        '/api/v1/heating-network/full',
        (_) => FakeReply(200, _graph()),
      );
      final finishMap = source == 'opening map' ? repo.beginMapLoad() : null;
      late Future<void> delivery;
      Future<void> deliver() async {
        final scopes = {
          ..._changes.keys,
          if (source == 'changes + log') 'action_log',
        };
        if (source == 'priority') {
          await sync.refreshPriority(scopes, _changes, () => true);
        } else {
          // A preceding page must not be held up by a priority reservation
          // taken on behalf of the next page, which is waiting on it.
          final previous = source == 'queued'
              ? sync.applyCommittedScopes(
                  {'action_log'},
                  recovery: false,
                  actionHead: 42,
                )
              : null;
          final current = sync.applyCommittedScopes(
            scopes,
            recovery: source == 'replay',
            entityIds: _changes,
            actionHead: 43,
            liveSession: () => true,
          );
          await Future.wait([?previous, current]);
        }
        store.order.add('network');
      }

      priority.incoming = () => delivery = deliver();
      try {
        await cache.refreshKnownCollections(
          {_accounts},
          installed: {_accounts},
          manifest: {
            'accounts': {'watermark': 'new', 'count': 1000},
          },
        );
      } finally {
        finishMap?.call();
      }
      await delivery;
      expect((await repo.getActivePipeSegments()).single.backendId, 38);
      expect(await store.countServerRecords(_accounts), 1000);
      expect(server.calls, [
        'GET /api/v1/sync/bootstrap',
        'GET /api/v1/heating-network/full',
      ]);
      expect(
        store.order,
        const {'opening map', 'queued', 'replay'}.contains(source)
            ? ['accounts', 'network']
            : ['network', 'accounts'],
      );
    });
  }
}

Map<String, dynamic> _graph() {
  const date = '2026-01-01T10:00:01Z';
  return {
    'nodes': [
      for (final n in [1, 2])
        {
          'id': n,
          'local_uuid': 'node-$n',
          'node_type': n == 1 ? 'boiler_house' : 'building_entry',
          'name': 'Узел $n',
          'boiler_house_id': 14,
          if (n == 2) 'location_id': 140,
          'latitude': 42 + n / 1000,
          'longitude': 47 + n / 1000,
          'valves': [],
          'updated_at': date,
        },
    ],
    'segments': [
      {
        'id': 38,
        'local_uuid': 'pipe-38',
        'boiler_house_id': 14,
        'start_node_id': 1,
        'end_node_id': 2,
        'start_node_local_uuid': 'node-1',
        'end_node_local_uuid': 'node-2',
        'name': 'Участок',
        'coordinates': [
          [42.001, 47.001],
          [42.002, 47.002],
        ],
        'calculated_length_m': 134.0,
        'network_role': 'branch',
        'contour': 'heating',
        'pipe_count': 2,
        'dn_supply_mm': 150,
        'material': 'steel_welded',
        'insulation_type': 'ppu_pe',
        'laying_method': 'channelless',
        'is_draft': false,
        'updated_at': date,
      },
    ],
  };
}
