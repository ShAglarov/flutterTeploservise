import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/telemetry_models.dart';
import 'package:teploservice_flutter/providers/boiler_digital_twin_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/telemetry_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() =>
      const PermissionSnapshot(isLoaded: true, permissions: {PermissionKey.boilerHouseRead: true});
}

class _Socket extends Fake implements RealtimeService {
  final frames = StreamController<Map<String, dynamic>>.broadcast();
  @override
  Stream<Map<String, dynamic>> get onBoilerTelemetry => frames.stream;
  @override
  Stream<Map<String, dynamic>> get onBoilerTelemetryAlert => const Stream.empty();
}

Future<void> until(bool Function() condition) async {
  final deadline = Stopwatch()..start();
  while (!condition()) {
    if (deadline.elapsed > const Duration(seconds: 3)) fail('Telemetry update timed out');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

Map<String, dynamic> frame(int minute, {int boiler = 8, int? alerts, String source = 'iot_push'}) =>
    {
      'boiler_house_id': boiler,
      'source': source,
      'is_online': true,
      'measured_at': DateTime.utc(2026, 1, 1, 12, minute).toIso8601String(),
      'supply_temp_c': 70.0 + minute,
      'overall_status': 'normal',
      'active_alerts_count': ?alerts,
    };

void main() {
  late AppDatabase db;
  late Dio dio;
  late TelemetryService service;
  late _Socket socket;
  late bool offline;
  final connection = Provider((ref) => offline);
  late FutureOr<Object> Function(String) reply;
  late OfflineCacheStore store;
  final twin = boilerDigitalTwinProvider(8);

  Map<String, dynamic> snapshot(int minute, {int alerts = 4}) => {
    'boiler_house_id': 8,
    'boiler_house_address': 'test',
    'config': {'boiler_house_id': 8},
    'latest': frame(minute),
    'active_events': [
      for (var i = 0; i < alerts; i++) {'id': i + 1, 'boiler_house_id': 8},
    ],
  };

  ProviderContainer open({bool summary = true, bool detail = true}) {
    final app = ProviderContainer(
      overrides: [
        telemetryServiceProvider.overrideWithValue(service),
        realtimeServiceProvider.overrideWithValue(socket),
        isOfflineProvider.overrideWith((ref) => ref.watch(connection)),
      ],
    );
    if (summary) app.listen(telemetryOverviewProvider, (_, _) {});
    if (detail) app.listen(twin, (_, _) {});
    return app;
  }

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({});
    await TenantService.setOrganization(1);
    socket = _Socket();
    offline = false;
    store = OfflineCacheStore(db);
    dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'));
    dio.interceptors.add(OfflineCacheInterceptor(() => store, () => offline));
    reply = (path) => path == '/telemetry/overview' ? [frame(1, alerts: 4)] : snapshot(1);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) async {
          final body = request.path == '/telemetry/scenarios'
              ? {'scenarios': []}
              : await reply(request.path);
          handler.resolve(Response(requestOptions: request, data: body, statusCode: 200), true);
        },
      ),
    );
    service = TelemetryService(dio, db);
    await OfflineCacheStore(db).putRecords(OfflineCollections.telemetryLatest, [
      OfflineRecord('8', frame(1, alerts: 4), parentId: 8),
    ]);
    await db.customStatement('CREATE TEMP TABLE writes (id INTEGER)');
    for (final op in ['INSERT', 'UPDATE']) {
      await db.customStatement(
        'CREATE TEMP TRIGGER count_$op AFTER $op ON boiler_telemetry_latest_local '
        'BEGIN INSERT INTO writes VALUES (NEW.boiler_house_id); END',
      );
    }
  });

  tearDown(() async {
    await socket.frames.close();
    dio.close();
    await db.close();
    await TenantService.clear();
  });

  Future<int> writes() async => (await db.customSelect('SELECT * FROM writes').get()).length;

  test('Drift keeps the newest real reading once and inherits bootstrap alerts', () async {
    final live = BoilerTelemetryLatestModel.fromJson(frame(4));
    await Future.wait([service.cacheLatestLocally(live), service.cacheLatestLocally(live)]);
    await service.cacheLatestLocally(
      BoilerTelemetryLatestModel.fromJson(frame(2)),
      activeAlertsCount: 1,
    );
    await service.cacheLatestLocally(
      BoilerTelemetryLatestModel.fromJson(frame(9, source: 'simulator')),
    );
    final cached = (await service.getCachedOverview()).single;
    expect(cached.supplyTempC, 74);
    expect(cached.activeAlertsCount, 4);
    expect(cached.isOnline, isFalse);
    expect(await writes(), 1);
  });

  for (final view in ['overview', 'twin', 'both']) {
    test(
      '$view: duplicate WS, late HTTP and practice frames survive offline reopen correctly',
      () async {
        final summary = view != 'twin';
        final detail = view != 'overview';
        final app = open(summary: summary, detail: detail);
        await until(
          () =>
              (!summary || app.read(telemetryOverviewProvider)[8]?.isOnline == true) &&
              (!detail || app.read(twin).twin?.latest?.isOnline == true),
        );
        final started = Completer<void>();
        final late = Completer<Object>();
        reply = (_) {
          if (!started.isCompleted) started.complete();
          return late.future;
        };
        final pending = detail
            ? app.read(twin.notifier).refresh(scenarios: false)
            : app.read(telemetryOverviewProvider.notifier).refresh();
        await started.future.timeout(const Duration(seconds: 3));
        final reading = frame(6);
        socket.frames
          ..add(reading)
          ..add(reading);
        await until(
          () =>
              (!summary || app.read(telemetryOverviewProvider)[8]?.supplyTempC == 76) &&
              (!detail || app.read(twin).twin?.latest?.supplyTempC == 76),
        );
        late.complete(detail ? snapshot(2, alerts: 1) : [frame(2, alerts: 1)]);
        await pending;
        if (summary) {
          expect(app.read(telemetryOverviewProvider)[8]?.supplyTempC, 76);
          expect(app.read(telemetryOverviewProvider)[8]?.activeAlertsCount, 4);
        }
        if (detail) {
          expect(app.read(twin).twin?.latest?.supplyTempC, 76);
          expect(app.read(twin).twin?.activeEvents, hasLength(1));
        }
        reply = (path) => path == '/telemetry/overview' ? [frame(2)] : snapshot(2);
        socket.frames
          ..add(frame(10, source: 'simulator'))
          ..add({...frame(11), 'organization_id': 2})
          ..add({...frame(12), 'measured_at': 'bad'});
        await pumpEventQueue(times: 50);
        if (summary) await app.read(telemetryOverviewProvider.notifier).refresh();
        app.dispose();
        expect(await writes(), 1);
        expect((await db.select(db.boilerTelemetryLatestLocal).get()).single.source, 'iot_push');
        offline = true;
        final reopened = open();
        addTearDown(reopened.dispose);
        await until(
          () =>
              !reopened.read(twin).isLoading && reopened.read(telemetryOverviewProvider).isNotEmpty,
        );
        final stored = reopened.read(telemetryOverviewProvider)[8]!;
        expect(stored.isOnline, isFalse);
        expect(stored.activeAlertsCount, 4);
        expect(stored.supplyTempC, 76);
        expect(reopened.read(twin).twin!.latest!.supplyTempC, 76);
        expect(reopened.read(twin).twin!.latest!.isOnline, isFalse);
      },
    );
  }

  test('HTTP overview, duplicate twin and newer bootstrap share a monotonic snapshot', () async {
    reply = (path) =>
        path == '/telemetry/overview' ? [frame(4, alerts: 3)] : snapshot(4, alerts: 3);
    expect((await service.fetchOverview()).single.supplyTempC, 74);
    expect(await writes(), 1);
    await service.fetchDigitalTwin(8);
    expect(await writes(), 1);
    await store.putRecords(OfflineCollections.telemetryLatest, [
      OfflineRecord('8', frame(7, alerts: 2), parentId: 8),
    ]);
    expect((await service.fetchDigitalTwin(8)).latest!.supplyTempC, 77);
    expect((await service.fetchOverview()).single.activeAlertsCount, 2);
    expect(await writes(), 1);
    await service.cacheLatestLocally(BoilerTelemetryLatestModel.fromJson(frame(8)));
    await service.clearCachedLatest(8, through: DateTime.utc(2026, 1, 1, 12, 7));
    expect((await service.getCachedOverview()).single.activeAlertsCount, 2);
    expect((await service.getCachedLatest(8))!.supplyTempC, 78);
  });

  test('Details for the same measurement survive a compact poll and a zero alert count', () async {
    reply = (path) => path == '/telemetry/overview'
        ? [frame(4, alerts: 3)]
        : {
            ...snapshot(4, alerts: 3),
            'latest': {...frame(4), 'supply_pressure_kgf': 3.5},
          };
    await service.fetchOverview();
    await service.fetchDigitalTwin(8);
    await service.fetchDigitalTwin(8);
    await service.fetchOverview();
    expect(await writes(), 2);
    await service.cacheLatestLocally(
      BoilerTelemetryLatestModel.fromJson(frame(4)),
      activeAlertsCount: 0,
    );
    expect((await service.getCachedOverview()).single.activeAlertsCount, 0);
    expect((await service.getCachedLatest(8))!.supplyPressureKgf, 3.5);
    expect(await writes(), 3);
  });

  test('Disconnect during initial GET stops loading and discards late WS and HTTP', () async {
    final slow = Completer<Object>();
    final started = Completer<void>();
    reply = (_) {
      if (!started.isCompleted) started.complete();
      return slow.future;
    };
    final app = open(summary: false);
    addTearDown(app.dispose);
    await started.future.timeout(const Duration(seconds: 3));
    offline = true;
    app.invalidate(connection);
    await app.pump();
    socket.frames.add(frame(8));
    slow.complete(snapshot(9));
    await pumpEventQueue(times: 50);
    expect(app.read(twin).isLoading, isFalse);
    expect(app.read(twin).twin!.latest!.supplyTempC, 71);
    expect(app.read(twin).twin!.latest!.isOnline, isFalse);
    expect(await writes(), 0);
  });

  test('An empty background twin response cannot remove a newer measurement', () async {
    final device = DeviceIdService(SecureStorageService());
    final ws = RealtimeService(SecureStorageService(), device);
    final app = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        dioProvider.overrideWithValue(dio),
        telemetryServiceProvider.overrideWithValue(service),
        permissionStateProvider.overrideWith(_Permissions.new),
      ],
    );
    addTearDown(app.dispose);
    addTearDown(ws.dispose);
    final sync = DataSyncService(
      app.read(Provider<Ref>((ref) => ref)),
      app.read(syncRepositoryProvider),
      ws,
      device,
    );
    addTearDown(sync.dispose);
    await service.cacheLatestLocally(BoilerTelemetryLatestModel.fromJson(frame(3)));
    final response = Completer<Object>();
    final started = Completer<void>();
    reply = (path) {
      if (path == '/sync/status') return {'last_action_id': 55, 'bootstrap_ids': true};
      expect(path, '/boiler-houses/8/digital-twin');
      started.complete();
      return response.future;
    };
    final pending = sync.applyCommittedScopes({'telemetry_config'}, recovery: false);
    await started.future.timeout(const Duration(seconds: 3));
    await service.cacheLatestLocally(BoilerTelemetryLatestModel.fromJson(frame(6)));
    response.complete(snapshot(3)..remove('latest'));
    await pending;
    expect((await service.getCachedLatest(8))!.supplyTempC, 76);
  });

  test('A later request wins even when the discarded response claims a newer timestamp', () async {
    final app = open(summary: false);
    addTearDown(app.dispose);
    await until(() => !app.read(twin).isLoading);
    final slow = Completer<Object>();
    final started = Completer<void>();
    reply = (_) {
      if (!started.isCompleted) {
        started.complete();
        return slow.future;
      }
      return snapshot(5);
    };
    final notifier = app.read(twin.notifier);
    final first = notifier.refresh(scenarios: false);
    await started.future.timeout(const Duration(seconds: 3));
    await notifier.refresh(scenarios: false);
    slow.complete(snapshot(9));
    await first;
    expect(app.read(twin).twin!.latest!.supplyTempC, 75);
    expect((await service.getCachedLatest(8))!.supplyTempC, 75);
    offline = true;
    expect((await service.fetchDigitalTwin(8)).latest!.supplyTempC, 75);
    expect(await writes(), 1);
  });

  test(
    'Changing tenant cancels pending HTTP and mismatched boiler responses are rejected',
    () async {
      reply = (_) => {...snapshot(5), 'latest': frame(5, boiler: 9)};
      await expectLater(service.fetchDigitalTwin(8), throwsFormatException);
      final slow = Completer<Object>();
      final started = Completer<void>();
      reply = (_) {
        started.complete();
        return slow.future;
      };
      final pending = service.fetchOverview();
      await started.future.timeout(const Duration(seconds: 3));
      await TenantService.setOrganization(2);
      slow.complete([frame(6)]);
      await expectLater(pending, throwsStateError);
      expect(await writes(), 0);
    },
  );
}
