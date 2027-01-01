import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/off_balance_screen.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/utils/constants.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'offline/fake_adapter.dart';
import 'support/action_rights.dart';

class _Storage extends SecureStorageService {
  String access = 'old';
  @override
  Future<String?> getAccessToken() async => access;
  @override
  Future<String?> getRefreshToken() async => 'local-refresh';
  @override
  Future<void> saveAccessToken(String token) async {
    access = token;
  }

  @override
  Future<void> saveRefreshToken(String token) async {}
}

class _Device extends DeviceIdService {
  _Device(super.storage);
  @override
  Future<String> getDeviceId() async => 'fixture';
  @override
  Future<DeviceInfoData> getDeviceInfo() async => const DeviceInfoData(
    deviceType: 'fixture',
    deviceOs: 'fixture',
    deviceModel: 'fixture',
    deviceModelId: 'fixture',
  );
}

class _Sink extends Fake implements WebSocketSink {
  @override
  void add(dynamic value) {}
  @override
  Future<void> close([int? code, String? reason]) async {}
}

class _Socket extends Fake implements WebSocketChannel {
  final incoming = StreamController<String>.broadcast();
  @override
  Stream<String> get stream => incoming.stream;
  @override
  final sink = _Sink();
  @override
  Future<void> get ready =>
      Future<void>.delayed(const Duration(milliseconds: 30));
}

class _Reach extends ServerReachabilityNotifier {
  @override
  ServerReachability build() => ServerReachability.reachable;
  void publish(ServerReachability status) => state = status;
}

const _archive = '/locations/off-balance/summary';

void main() {
  for (final mode in ['401', '401 twice', 'late HTTP']) {
    testWidgets('Восстановление архива на открытой странице, $mode', (t) async {
      final clock = t.binding.clock;
      final base = AppConstants.baseUrl;
      final wsBase = AppConstants.wsBaseUrl;
      AppConstants.baseUrl = 'https://test.local/api/v1';
      AppConstants.wsBaseUrl = 'wss://test.local/api/v1/sync/ws';
      addTearDown(() {
        AppConstants.baseUrl = base;
        AppConstants.wsBaseUrl = wsBase;
      });
      final storage = _Storage();
      final api = FakeAdapter();
      final tickets = fakeDio(api);
      final refresh = fakeDio(api);
      final dio = fakeDio(api);
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final store = OfflineCacheStore(db, organizationId: 5);
      await store.ensureOwner(77);
      final reach = _Reach();
      final channels = <_Socket>[];
      final credentials = <String>[];
      final freshHeaders = <bool>[];
      int attempts = 0, rotations = 0, reads = 0, reconnects = 0;
      final first = Completer<void>();
      final manager = TokenRefreshCoordinator(storage, refreshDio: refresh);
      final service = RealtimeService(
        storage,
        _Device(storage),
        refreshCoordinator: manager,
        ticketDio: tickets,
        connector: (uri, {required connectionTimeout}) {
          credentials.add(uri.queryParameters['ticket'] ?? 'missing');
          return (channels..add(_Socket())).last;
        },
      );
      final scope = ProviderContainer(
        overrides: [
          noNetworkInterfaceProvider.overrideWithValue(false),
          serverReachabilityProvider.overrideWith(() => reach),
          permissionStateProvider.overrideWith(
            () => ActionRights({
              PermissionKey.savedLocationRead,
              PermissionKey.savedLocationUpdate,
            }),
          ),
          dioProvider.overrideWithValue(dio),
          realtimeServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(() async {
        if (!first.isCompleted) first.complete();
        scope.dispose();
        service.dispose();
        for (final channel in channels) {
          await channel.incoming.close();
        }
        tickets.close();
        refresh.close();
        dio.close();
      });
      final times = <String, int>{};
      var origin = clock.now();
      void mark(String name) =>
          times[name] = clock.now().difference(origin).inMilliseconds;
      final connection = service.connectionState.listen((active) {
        if (active && attempts > 1) {
          mark('connected');
          reach.publish(ServerReachability.reachable);
        }
      });
      addTearDown(connection.cancel);
      final reconnected = service.onReconnect.listen((_) {
        reconnects++;
      });
      addTearDown(reconnected.cancel);
      tickets.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) async {
            await Future<void>.delayed(const Duration(milliseconds: 40));
            handler.next(request);
          },
        ),
      );
      refresh.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) async {
            await Future<void>.delayed(const Duration(milliseconds: 60));
            handler.next(request);
          },
        ),
      );
      api.on('POST', '/api/v1/auth/ws-ticket', (r) {
        mark('ticket${++attempts}');
        if (attempts == 2 || attempts == 3 && mode == '401 twice') {
          return const FakeReply(401);
        }
        if (attempts > 1) {
          freshHeaders.add(r.headers['Authorization'] == 'Bearer fresh');
        }
        return FakeReply(200, {'ticket': 'ticket$attempts'});
      });
      api.on('POST', '/api/v1/auth/refresh', (_) {
        rotations++;
        mark('refresh');
        return const FakeReply(200, {
          'access_token': 'fresh',
          'refresh_token': 'new',
        });
      });
      final overlap = mode == 'late HTTP';
      api.on('GET', '/api/v1$_archive', (_) {
        mark('archive${++reads}');
        return FakeReply(200, {
          'houses': [
            if (reads == 1 || overlap && reads == 2)
              {
                'id': 1,
                'name': 'Учебный дом',
                'is_off_balance': true,
                'off_balance_manual': true,
              },
          ],
        });
      });
      dio.interceptors.addAll([
        InterceptorsWrapper(
          onResponse: (r, h) async {
            if (overlap && reads == 2) await first.future;
            h.next(r);
          },
        ),
        OfflineCacheInterceptor(
          () => store,
          () => scope.read(isOfflineProvider),
        ),
      ]);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: const MaterialApp(home: OffBalanceScreen()),
        ),
      );
      unawaited(service.connect());
      await t.pump(Duration.zero);
      await t.pump(const Duration(milliseconds: 100));
      await t.pumpAndSettle();
      expect(find.text('Учебный дом'), findsOneWidget);
      expect(service.isConnected, isTrue);
      final screen = t.state(find.byType(OffBalanceScreen));
      service.pauseForGate(BackgroundProcessMode.offline);
      reach.publish(ServerReachability.unreachable);
      await t.pump();
      expect(find.text('Вернуть на баланс'), findsNothing);
      origin = clock.now();
      times.clear();
      reach.publish(
        overlap
            ? ServerReachability.reachable
            : ServerReachability.reconnecting,
      );
      await t.pump();
      unawaited(service.connect());
      await t.pump(Duration.zero);
      await t.pump(const Duration(milliseconds: 150));
      expect(service.isConnected, isFalse);
      if (mode == '401 twice') {
        expect(credentials, ['ticket1']);
        await t.pump(const Duration(seconds: 3));
      } else {
        await t.pump(const Duration(milliseconds: 250));
      }
      await t.pumpAndSettle();
      debugPrint(
        'RECOVER $mode $times, channels=${channels.length}, auth=$freshHeaders',
      );
      expect(service.isConnected, isTrue);
      expect(reconnects, 1);
      expect(rotations, 1);
      expect(freshHeaders, [true]);
      expect(credentials, [
        'ticket1',
        mode == '401 twice' ? 'ticket4' : 'ticket3',
      ]);
      expect(reads, overlap ? 3 : 2);
      expect(t.state(find.byType(OffBalanceScreen)), same(screen));
      expect(find.text('Нет снятых с баланса домов'), findsOneWidget);
      first.complete();
      await t.pump(Duration.zero);
      await t.pumpAndSettle();
      expect(find.text('Учебный дом'), findsNothing);
      final key = OfflineCacheInterceptor.cacheKey(
        RequestOptions(baseUrl: dio.options.baseUrl, path: _archive),
      );
      expect(jsonDecode((await store.getHttp(key))!.body)['houses'], isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
      service.disconnect();
    });
  }
}
