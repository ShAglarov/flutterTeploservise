import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/location_directory.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/request_priority.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/widgets/paged_house_list.dart';

import '../offline/fake_adapter.dart';
import '../support/action_rights.dart';

final _ref = Provider<Ref>((ref) => ref);

void main() {
  for (final mode in ['commit', 'priority', 'access', 'switch']) {
    testWidgets('Список домов при занятой Drift, $mode', (t) async {
      final early = mode == 'commit' || mode == 'priority';
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final store = OfflineCacheStore(db, organizationId: 5);
      final server = FakeAdapter();
      final dio = fakeDio(server)
        ..interceptors.add(OfflineCacheInterceptor(() => store, () => false));
      final container = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(db),
        dioProvider.overrideWithValue(dio),
        isOfflineProvider.overrideWithValue(false),
        offlineCacheStoreProvider.overrideWithValue(store),
        permissionStateProvider.overrideWith(
          () => ActionRights({PermissionKey.savedLocationRead}),
        ),
      ]);
      final gate = container.read(backgroundProcessGateProvider);
      final socket = RealtimeTransport(() => 5);
      dio.options.headers['Authorization'] = 'Bearer local';
      dio.httpClientAdapter = RealtimeAdapter(
        server, socket, priority: container.read(requestPriorityProvider),
      );
      final repo = container.read(syncRepositoryProvider);
      final device = DeviceIdService(SecureStorageService());
      final ws = RealtimeService(SecureStorageService(), device);
      final sync = DataSyncService(container.read(_ref), repo, ws, device);
      final bus = container.read(realtimeEventBusProvider);
      container.listen(boilerPageCountsProvider, (_, _) {});
      final local = <RealtimeDomainEvent>[];
      final sub = bus.onEntity('saved_location').listen(local.add);
      addTearDown(() async {
        await sub.cancel();
        sync.dispose();
        ws.dispose();
        socket.detach();
        container.dispose();
        dio.close();
        await db.close();
      });
      await repo.saveMapDirectory(
        const LocationDirectory(87862, {7: 3, 8: 87859}),
      );

      var address = 'Адрес до изменения';
      Map<String, Object> row(int id) => {
        'id': id,
        'boiler_house_id': 7,
        'name': id == 1 ? address : 'Дом $id',
        'latitude': 45.0,
        'longitude': 48.0,
        'created_at': '2026-01-01T00:00:00Z',
      };
      final pages = <String>[];
      final points = <String>[];
      socket.open(dio.options.baseUrl, (frame) {
        if (frame['type'] != 'query') return;
        final page = frame['path'] == '/api/v1/locations/';
        if (page) {
          pages.add(frame['query'] as String);
        } else {
          points.add(frame['path'] as String);
        }
        void reply() => socket.handle({
          'v': 3,
          'type': 'result',
          'request_id': frame['request_id'],
          'status': 200,
          'headers': {'content-type': 'application/json'},
          'body': jsonEncode(page ? [row(1), row(2), row(3)] : row(1)),
        });
        if (page && pages.length == 2) {
          Timer(const Duration(milliseconds: 25), reply);
        } else {
          reply();
        }
      });
      socket.handle({
        'v': 3,
        'type': 'ready',
        'rpc': true,
        'organization_id': 5,
        'user_id': 7,
      });
      server.on('GET', '/api/v1/locations/count', (_) => const FakeReply(200, {
        'count': 87862,
        'active_count': 87862,
        'boiler_counts': {'7': 3, '8': 87859},
        'supports_map_only': true,
      }));
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: CustomScrollView(
                slivers: [
                  PagedHouseList(
                    boilerHouseId: 7,
                    query: '',
                    itemBuilder: (_, house) => Text(house.name),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await t.pump(Duration.zero);
      await t.pumpAndSettle();
      expect(find.text(address), findsOneWidget);
      final acquired = Completer<void>();
      final release = Completer<void>();
      final writing = db.transaction(() {
        acquired.complete();
        return release.future;
      });
      await acquired.future;
      if (mode == 'switch') {
        gate.transitionTo(BackgroundProcessMode.transitioning);
      }
      address = 'Адрес после изменения';
      final scopes = {
        'saved_location',
        if (mode != 'priority') 'action_log',
        if (mode == 'access') 'user_location',
      };
      const ids = {'saved_location': {'1'}};
      final previous = store.version('/locations');
      var applied = false;
      final delivery = (mode == 'priority'
          ? sync.refreshPriority(scopes, ids, () => true)
          : sync.applyCommittedScopes(
              scopes,
              recovery: false,
              entityIds: ids,
              actionHead: 42,
              liveSession: () => true,
            )).whenComplete(() => applied = true);
      await t.pump();
      await t.pump(const Duration(milliseconds: 10));
      final stale = find.text('Адрес до изменения').evaluate().length;
      await t.pump(const Duration(milliseconds: 40));
      await t.pump(Duration.zero);
      final fenced = previous != store.version('/locations');
      final visible = find.text(address).evaluate().length;
      final count = container.read(boilerPageCountsProvider)[7];
      // Keep the write for another two seconds of virtual time. Neither
      // the local stream nor the replay cursor may get ahead of Drift.
      await t.pump(const Duration(seconds: 2));
      final localStarted = applied || local.isNotEmpty;
      final beforeRelease = pages.length;
      if (mode == 'switch') gate.transitionTo(BackgroundProcessMode.active);
      release.complete();
      await writing;
      for (var i = 0; i < 20 && !applied; i++) {
        await t.pump(const Duration(milliseconds: 5));
      }
      expect(applied, isTrue);
      await delivery;
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(fenced, isTrue);
      expect(localStarted, isFalse);
      expect(local, hasLength(1));
      expect(find.text(address), findsOneWidget);
      expect(find.text('Адрес до изменения'), findsNothing);
      expect(server.calls, isNot(contains('GET /api/v1/locations/')));
      expect(pages, hasLength(2));
      expect(points, ['/api/v1/locations/1']);
      expect(Uri.splitQueryString(pages.last)['boiler_house_id'], '7');
      expect(beforeRelease, early ? 2 : 1);
      if (early) {
        expect(stale, 0, reason: 'Нет доступа ко всем домам');
        expect(count, 3);
      }
      expect(visible, early ? 1 : 0);
    });
  }
}
