import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';

import '../offline/fake_adapter.dart';
import '../support/action_rights.dart';

const _path = '/api/v1/heating-network/full';
const _network = PermissionKey.heatingNetworkRead;
const _houses = PermissionKey.savedLocationRead;

class _Reach extends ServerReachabilityNotifier {
  @override
  ServerReachability build() => ServerReachability.unreachable;
  void set(ServerReachability value) => state = value;
}

Map<String, dynamic> _graph({bool empty = false}) => {
  'nodes': [
    for (final n in [1, 2])
      {
        'id': n,
        'local_uuid': 'node-$n',
        'node_type': 'heat_chamber',
        'latitude': 42.98 + n * .001,
        'longitude': 47.50 + n * .001,
        'valves': [],
      },
  ],
  'segments': [
    if (!empty)
      {
        'id': 42,
        'local_uuid': 'pipe-42',
        'start_node_id': 1,
        'end_node_id': 2,
        'start_node_local_uuid': 'node-1',
        'end_node_local_uuid': 'node-2',
        'name': 'Учебный участок',
        'coordinates': [
          [42.981, 47.501],
          [42.982, 47.502],
        ],
        'network_role': 'branch',
        'contour': 'heating',
        'pipe_count': 2,
        'dn_supply_mm': 150,
        'material': 'steel_welded',
        'insulation_type': 'ppu_pe',
        'laying_method': 'channel',
        'is_draft': false,
        'updated_at': '2027-01-01T10:00:00Z',
      },
  ],
};

Future<void> _turn(WidgetTester t) async {
  await t.pump(Duration.zero);
  await t.pump(const Duration(milliseconds: 300));
  await t.pump(Duration.zero);
  await t.pump();
}

void main() {
  for (final mode in [
    'network only',
    'houses installed',
    'late grant',
    'empty graph',
    'existing graph',
    'slow server',
    'revoked',
    'disposed',
  ]) {
    testWidgets('Сеть на открытой карте после офлайна, $mode', (t) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final api = FakeAdapter();
      final dio = fakeDio(api);
      addTearDown(dio.close);
      final slow = mode == 'slow server';
      final reach = _Reach();
      var offline = mode != 'empty graph' && mode != 'existing graph';
      var empty = mode == 'empty graph';
      final rights = ActionRights({
        if (mode != 'late grant') _network,
        if (mode == 'houses installed') _houses,
      });
      final scope = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          offlineIdentityProvider.overrideWithBuild(
            (_, _) => (org: 16, user: 7, suffix: '_q7', folder: 'q7'),
          ),
          if (slow) ...[
            noNetworkInterfaceProvider.overrideWithValue(false),
            serverReachabilityProvider.overrideWith(() => reach),
          ] else
            isOfflineProvider.overrideWith((_) => offline),
          permissionStateProvider.overrideWith(() => rights),
          dioProvider.overrideWithValue(dio),
        ],
      );
      addTearDown(scope.dispose);
      final repo = scope.read(syncRepositoryProvider);
      if (mode == 'houses installed') {
        await SnapshotLoader<int>(
          repo,
          'saved_location',
        ).run(fetch: (_) async => 1, install: (_) async {});
      }
      api.on('GET', _path, (_) => FakeReply(200, _graph(empty: empty)));
      final sub = scope.listen(mapDataProvider, (_, _) {});
      await _turn(t);
      final map = scope.read(mapDataProvider.notifier);
      expect(
        scope.read(mapDataProvider).pipeSegments,
        hasLength(mode == 'existing graph' ? 1 : 0),
      );
      expect(api.calls, offline ? [] : ['GET $_path']);
      if (!offline) {
        offline = true;
        scope.invalidate(isOfflineProvider);
        await _turn(t);
      }
      if (mode == 'revoked') rights.change({});
      if (mode == 'disposed') {
        sub.close();
        scope.invalidate(mapDataProvider);
        await _turn(t);
      }
      empty = false;
      if (slow) {
        reach.set(ServerReachability.reconnecting);
        await _turn(t);
        expect(api.calls, isEmpty);
        reach.set(ServerReachability.reachable);
      } else {
        offline = false;
        scope.invalidate(isOfflineProvider);
      }
      await _turn(t);
      if (mode == 'revoked' || mode == 'disposed') {
        expect(api.calls, isEmpty);
        return;
      }
      if (mode == 'late grant') {
        expect(api.calls, isEmpty);
        rights.change({_network});
        await _turn(t);
      }
      expect(
        api.calls,
        List.filled(mode == 'empty graph' ? 2 : 1, 'GET $_path'),
      );
      expect(scope.read(mapDataProvider.notifier), same(map));
      expect((await repo.getActivePipeSegments()).single.backendId, 42);
      expect(scope.read(mapDataProvider).pipeSegments.single.backendId, 42);
      expect(scope.read(mapDataProvider).error, isNull);
      scope.invalidate(isOfflineProvider);
      await _turn(t);
      await t.pump(const Duration(seconds: 8));
      expect(scope.read(mapDataProvider).error, isNull);
      expect(api.calls.length, mode == 'empty graph' ? 2 : 1);
    });
  }

  for (final delayed in [false, true]) {
    testWidgets(
      'Отзыв чтения скрывает сеть до синхронизации, ответ в пути=$delayed',
      (t) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final api = FakeAdapter();
        final dio = fakeDio(api);
        addTearDown(dio.close);
        final gate = Completer<void>();
        dio.interceptors.add(
          InterceptorsWrapper(
            onResponse: (response, handler) async {
              if (delayed) await gate.future;
              handler.next(response);
            },
          ),
        );
        final rights = ActionRights({_network});
        final scope = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            offlineIdentityProvider.overrideWithBuild(
              (_, _) => (org: 16, user: 7, suffix: '_q7', folder: 'q7'),
            ),
            isOfflineProvider.overrideWith((_) => false),
            permissionStateProvider.overrideWith(() => rights),
            dioProvider.overrideWithValue(dio),
          ],
        );
        addTearDown(scope.dispose);
        final repo = scope.read(syncRepositoryProvider);
        api.on(
          'GET',
          _path,
          (_) => FakeReply(200, _graph(empty: gate.isCompleted)),
        );
        scope.listen(mapDataProvider, (_, _) {});
        await _turn(t);
        expect(api.calls, ['GET $_path']);
        expect(
          scope.read(mapDataProvider).pipeSegments,
          hasLength(delayed ? 0 : 1),
        );
        rights.change({});
        gate.complete();
        await _turn(t);
        expect(api.calls, ['GET $_path']);
        expect(scope.read(mapDataProvider).pipeSegments, isEmpty);
        expect(scope.read(mapDataProvider).networkNodes, isEmpty);
        expect(scope.read(mapDataProvider).connectedLocationIds, isEmpty);
        expect(scope.read(filteredMapDataProvider).pipeSegments, isEmpty);
        expect(repo.hasInstalledSnapshot('heating_network'), isFalse);
        expect(scope.read(mapDataProvider).error, isNull);
        if (delayed) expect(await repo.getActivePipeSegments(), isEmpty);
        rights.change({_network});
        await _turn(t);
        expect(api.calls, ['GET $_path', 'GET $_path']);
        expect(scope.read(mapDataProvider).pipeSegments, isEmpty);
        expect(scope.read(mapDataProvider).networkNodes, hasLength(2));
        await t.pump(const Duration(seconds: 8));
        expect(scope.read(mapDataProvider).error, isNull);
        expect(api.calls, hasLength(2));
      },
    );
  }
}
