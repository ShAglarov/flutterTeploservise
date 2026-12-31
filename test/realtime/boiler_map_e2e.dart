// Started by tests/test_flutter_boiler_realtime.py against private PostgreSQL.
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/connection_native.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/cached_tile_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/constants.dart';
import 'package:teploservice_flutter/widgets/boiler_house/boiler_3d_map_layer.dart';

import '../offline/fake_adapter.dart';
import 'peer_device_database.dart';

class _LoopbackBinding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

class _Device extends DeviceIdService {
  _Device(super.storage, this.id);
  final String id;

  @override
  Future<String> getDeviceId() async => id;

  @override
  Future<DeviceInfoData> getDeviceInfo() async => DeviceInfoData(
    deviceType: id == 'reader' ? 'Phone' : 'Desktop',
    deviceOs: id == 'reader' ? 'iOS' : 'Windows',
    deviceModel: 'Test',
    deviceModelId: id,
  );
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

// Credentials never cross between the two WebSocket ticket requests.
class _Storage extends SecureStorageService {
  _Storage(this._token);
  final String _token;

  @override
  Future<String?> getAccessToken() async => _token;
}

void main() {
  final binding = _LoopbackBinding();
  testWidgets('Два сотрудника РСО. Открытая карта получает изменения котельной по WebSocket', (tester) async {
    final env = Platform.environment;
    final port = int.parse(env['TEPLO_TEST_PORT']!);
    final org = int.parse(env['TEPLO_TEST_ORG']!);
    final user = int.parse(env['TEPLO_TEST_USER']!);
    AppConstants.baseUrl = 'http://127.0.0.1:$port/api/v1';
    AppConstants.wsBaseUrl = 'ws://127.0.0.1:$port/api/v1/sync/ws';
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await TenantService.setOrganization(org, organizationFunction: OrganizationFunction.rso);
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
      (_) async => null,
    );
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (_) async => 0,
    );
    final tiles = CachedTileProviderManager.instance.tileProvider as CachedTileProvider;
    final blank = InterceptorsWrapper(onRequest: (req, handler) {
      handler.resolve(Response<List<int>>(
        requestOptions: req, data: TileProvider.transparentImage, statusCode: 200,
      ));
    });
    tiles.dio.interceptors.add(blank);
    addTearDown(() => tiles.dio.interceptors.remove(blank));

    Dio client(String device) => Dio(BaseOptions(
      baseUrl: AppConstants.baseUrl,
      headers: {'Authorization': 'Bearer ${env['TEPLO_TEST_${device.toUpperCase()}']!}'},
      queryParameters: {'device_id': device},
    ));
    final reader = client('reader');
    final writer = client('writer');
    final grants = (await reader.get('/permissions/me')).data as Map;
    expect(grants['user_id'], user);
    expect(grants['role'], 'OFFICE_WORKER');
    expect(grants['permissions']['boiler_house.read'], isTrue);
    expect(grants['permissions']['boiler_house.delete'], isFalse);

    final storage = _Storage(env['TEPLO_TEST_READER']!);
    final device = _Device(storage, 'reader');
    final transport = RealtimeTransport(() => org);
    final service = RealtimeService(storage, device, transport: transport);
    reader.httpClientAdapter = RealtimeAdapter(reader.httpClientAdapter, transport);
    // Match the native reader. A shared in-memory connection hides early
    // notifications from a savepoint before the outer transaction commits.
    final cacheDirectory = await Directory.systemTemp.createTemp('pulse_boiler_map_');
    addTearDown(() => cacheDirectory.delete(recursive: true));
    final db = AppDatabase.forTesting(openNativeCache(File('${cacheDirectory.path}/reader.db')));

    final writerStorage = _Storage(env['TEPLO_TEST_WRITER']!);
    final writerDevice = _Device(writerStorage, 'writer');
    final commands = RealtimeTransport(() => org);
    final sender = RealtimeService(writerStorage, writerDevice, transport: commands);
    final writerDb = PeerDeviceDatabase();
    final boilers = BoilerHouseService(writer, SyncRepository(writerDb), writerDevice);
    // A command must actually use WebSocket RPC. No fallback can mutate data.
    final fallback = FakeAdapter();
    writer.httpClientAdapter = RealtimeAdapter(fallback, commands);
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(reader),
        databaseProvider.overrideWithValue(db),
        realtimeTransportProvider.overrideWithValue(transport),
        realtimeServiceProvider.overrideWithValue(service),
        secureStorageServiceProvider.overrideWithValue(storage),
        deviceIdServiceProvider.overrideWithValue(device),
        currentUserIdProvider.overrideWithValue(user),
        offlineIdentityProvider.overrideWithBuild((_, _) => (org: org, user: user, folder: 'reader', suffix: '_reader')),
        permissionStateProvider.overrideWithBuild((_, _) => PermissionSnapshot(
          isLoaded: true,
          permissions: Map<String, bool>.from(grants['permissions'] as Map),
          version: grants['version'] as int,
        )),
        isOfflineProvider.overrideWithValue(false),
        serverReachabilityProvider.overrideWithBuild((_, _) => ServerReachability.reachable),
        resolvedMapTileSourceProvider.overrideWithValue(
          MapTileConfig(urlTemplate: 'http://127.0.0.1:$port/tiles/{z}/{x}/{y}.png'),
        ),
        appUpdateVersionProvider.overrideWithValue(null),
        unreadCountsProvider.overrideWith(_Unread.new),
        usersWithPresenceProvider.overrideWith(_Users.new),
        usersMapProvider.overrideWithValue(const AsyncData({})),
        incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
        pendingCountsProvider.overrideWith((ref) => Stream.value(const PendingCounts())),
        syncActivityProvider.overrideWith((ref) => Stream.value(const SyncActivity(isSyncing: false))),
      ],
    );
    final cache = container.read(offlineCacheStoreProvider);
    final sync = container.read(dataSyncServiceProvider);
    reader.interceptors.add(OfflineCacheInterceptor(() => cache, () => !service.isConnected));
    final liveChanges = <Set<String>?>[];
    transport.bind((scopes, {required recovery, required entityIds, required actionHead}) async {
      await sync.applyCommittedScopes(scopes, recovery: recovery, entityIds: entityIds, actionHead: actionHead);
      if (scopes.contains('boiler_house') && !recovery) {
        liveChanges.add(entityIds['boiler_house']);
      }
    });
    final frames = <String, int>{};
    Future<void> waitFor(String stage, bool Function() displayed) async {
      final deadline = Stopwatch()..start();
      while (!displayed()) {
        if (deadline.elapsed > const Duration(seconds: 5)) {
          fail('$stage: live=$liveChanges, status=${transport.diagnostics.phase}, '
              'issue=${transport.diagnostics.issue}');
        }
        await tester.pump(const Duration(milliseconds: 12));
      }
    }

    try {
      await sync.start();
      await Future.wait([service.connect(), sender.connect()]);
      // A new organisation has employee changes, but no boilers yet.
      await waitFor('Восстановление', () => transport.diagnostics.acknowledged > 0);
      await waitFor('Командный канал', () => commands.canRoute(Uri.parse(AppConstants.baseUrl)));
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MapScreen()),
      ));
      final page = tester.state<MapScreenState>(find.byType(MapScreen));
      await waitFor('Карта', () => !container.read(mapDataProvider).isLoading &&
          find.text('Список котельных пока пуст').evaluate().isNotEmpty);
      expect(container.read(mapDataProvider).error, isNull);
      const first = 'Учебная, 11';
      const second = 'Учебная, 17';
      final layer = find.byType(Boiler3DBuildingLayer);
      final controller = MapController.of(tester.element(layer));
      controller.move(const LatLng(42.982, 47.4903), 18);
      await tester.pump();
      late BoilerHouseResponse created;
      Offset? lastRoof;
      Future<void> measure(
        String action, String? address, double? longitude, Future<void> Function() command,
      ) async {
        final index = liveChanges.length;
        final started = Stopwatch()..start();
        // Keep pumping while the author waits for the command reply. A frame
        // can reach the recipient before the author receives confirmation.
        Future<void> render() async {
          await waitFor(action, () {
            final rows = container.read(mapDataProvider).boilerHouses;
            final scene = tester.state<Boiler3DBuildingLayerState>(layer);
            if (lastRoof != null && scene.hitTestBuilding(lastRoof!) != null) return false;
            if (address == null) {
              return rows.isEmpty && find.text(second).evaluate().isEmpty &&
                  find.text('Список котельных пока пуст').evaluate().isNotEmpty;
            }
            if (rows.length != 1 || rows.single.address != address ||
                rows.single.longitude != longitude ||
                find.text(address).hitTestable().evaluate().isEmpty) {
              return false;
            }
            final roof = computeBoiler3DScreenGeometry(
              boilerHouse: rows.single, camera: controller.camera,
            ).roofCenter;
            final hit = scene.hitTestBuilding(roof)?.boilerHouse;
            if (hit?.address != address || hit?.id != rows.single.id) return false;
            lastRoof = roof;
            return true;
          });
          frames[action] = DateTime.now().microsecondsSinceEpoch;
          started.stop();
        }

        await Future.wait([command(), render()]);
        stdout.writeln('Boiler $action: command to office map ${started.elapsedMilliseconds} ms');
        await waitFor('Подтверждённое событие $action', () => liveChanges.length > index);
        expect(liveChanges[index], contains('${created.id}'));
        final cached = await db.select(db.boilerHouses).get();
        if (address == null) {
          expect(cached, isEmpty);
        } else {
          expect(cached.single.backendId, created.id);
          expect(cached.single.name, address);
          expect(cached.single.longitude, longitude);
        }
        expect(tester.state<MapScreenState>(find.byType(MapScreen)), same(page));
        expect(fallback.calls, isEmpty);
        expect(sender.isConnected && service.isConnected && transport.replayActive, isTrue);
        expect(started.elapsed, lessThan(const Duration(seconds: 5)));
      }

      await measure('create', first, 47.49, () async {
        created = await boilers.createBoilerHouse(BoilerHouseCreate(
          address: first, latitude: 42.982, longitude: 47.49, totalBoilersCount: 1,
        ));
      });
      await measure('update', second, 47.4906, () async {
        await boilers.updateBoilerHouse(created.id, BoilerHouseUpdate(
          address: second, latitude: 42.982, longitude: 47.4906, totalBoilersCount: 1,
        ), ifUnmodifiedSince: created.updatedAt ?? created.createdAt);
      });
      expect(find.text(first), findsNothing);
      await measure('delete', null, null, () => boilers.deleteBoilerHouse(created.id));
      await File(env['TEPLO_TEST_FRAMES']!).writeAsString(jsonEncode(frames));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      service.dispose();
      sender.dispose();
      container.dispose();
      reader.close();
      writer.close();
      await writerDb.close();
      await db.close();
    }
  });
}
