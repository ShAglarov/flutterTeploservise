import 'dart:async';

import 'package:dio/dio.dart' show InterceptorsWrapper;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/off_balance_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/request_priority.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'offline/fake_adapter.dart';

class _Socket extends Fake implements RealtimeService {
  final reconnect = StreamController<void>.broadcast();
  @override
  Stream<void> get onReconnect => reconnect.stream;
}

class _Rights extends PermissionStateNotifier {
  void revoke() => state = const PermissionSnapshot(isLoaded: true);

  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.savedLocationRead: true,
      PermissionKey.savedLocationUpdate: true,
      PermissionKey.accountRead: true,
    },
  );
}

class _Offline extends Notifier<bool> {
  @override
  bool build() => false;
  void setOffline(bool value) => state = value;
}

final _offline = NotifierProvider<_Offline, bool>(_Offline.new);

class _Reach extends ServerReachabilityNotifier {
  @override
  ServerReachability build() => ServerReachability.reachable;
  void set(ServerReachability value) => state = value;
}

void main() {
  for (final signal in [
    'online',
    'socket',
    'both',
    'disposed',
    'revoked',
    'offline',
    'slow reconnect',
    'session changed',
    'priority',
  ]) {
    testWidgets('Снятые с баланса. Пропущен возврат дома, $signal', (
      tester,
    ) async {
      final socket = _Socket();
      addTearDown(socket.reconnect.close);
      final server = FakeAdapter();
      final dio = fakeDio(server);
      addTearDown(dio.close);
      final reach = _Reach();
      final priority = RequestPriority();
      addTearDown(priority.dispose);
      final order = <String>[];
      // The publisher is a different task, outside the GET's live zone.
      final handoff = Zone.current.bindCallback(() {
        priority.yieldToCommands().then((_) => order.add('accounts'));
      });
      var ready = true;
      final slow = signal == 'slow reconnect' || signal == 'session changed';
      var session = 1;
      if (slow || signal == 'priority') {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final store = OfflineCacheStore(db, organizationId: 5);
        await store.ensureOwner(77);
        dio.interceptors.addAll([
          OfflineCacheInterceptor(() => store, () => false),
          InterceptorsWrapper(
            onResponse: (response, handler) {
              if (response.requestOptions.extra[offlineBypassExtraKey] ==
                  true) {
                order.add('archive');
              }
              handler.next(response);
            },
          ),
        ]);
      }
      var archived = true;
      server.on('GET', '/api/v1/locations/off-balance/summary', (request) {
        if (!ready) return const FakeReply.offline();
        if (signal == 'priority' && !archived) handoff();
        return FakeReply(200, {
          'houses': [
            if (archived)
              {
                'name': 'Учебный дом',
                'id': 123,
                'is_off_balance': true,
                'off_balance_manual': true,
              },
          ],
        });
      });
      final container = ProviderContainer(
        overrides: [
          realtimeServiceProvider.overrideWithValue(socket),
          requestPriorityProvider.overrideWithValue(priority),
          serverReachabilityProvider.overrideWith(() => reach),
          tenantSessionProvider.overrideWith((_) => session),
          dioProvider.overrideWithValue(dio),
          permissionStateProvider.overrideWith(_Rights.new),
          if (slow)
            noNetworkInterfaceProvider.overrideWithValue(false)
          else
            isOfflineProvider.overrideWith((ref) => ref.watch(_offline)),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: OffBalanceScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Учебный дом'), findsOneWidget);
      expect(find.text('Вернуть на баланс'), findsOneWidget);
      final offline = container.read(_offline.notifier);
      if (signal != 'socket') {
        if (slow) {
          ready = false;
          reach.set(ServerReachability.unreachable);
        } else {
          offline.setOffline(true);
        }
        await tester.pumpAndSettle();
        expect(find.text('Вернуть на баланс'), findsNothing);
      }
      archived = false;
      expect(server.calls, hasLength(1));
      if (signal == 'disposed') {
        await tester.pumpWidget(const SizedBox.shrink());
      }
      if (slow) {
        reach.set(ServerReachability.reconnecting);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(find.text('Вернуть на баланс'), findsNothing);
        expect(server.calls, hasLength(1));
        if (signal == 'session changed') {
          session++;
          container.invalidate(tenantSessionProvider);
          await tester.pumpAndSettle();
        }
        ready = true;
        reach.set(ServerReachability.reachable);
      } else {
        if (signal != 'offline') offline.setOffline(false);
        if (signal != 'online') socket.reconnect.add(null);
      }
      await tester.pump();
      if (signal == 'revoked') {
        (container.read(permissionStateProvider.notifier) as _Rights).revoke();
      }
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      if (signal == 'disposed') {
        expect(server.calls, hasLength(1));
        expect(socket.reconnect.hasListener, isFalse);
      } else if (signal == 'revoked' ||
          signal == 'offline' ||
          signal == 'session changed') {
        expect(server.calls, hasLength(1));
        expect(find.text('Вернуть на баланс'), findsNothing);
      } else {
        expect(find.text('Нет снятых с баланса домов'), findsOneWidget);
        expect(find.text('Учебный дом'), findsNothing);
        expect(find.text('Вернуть на баланс'), findsNothing);
        expect(server.calls, hasLength(2));
        expect(server.requests.last.extra[offlineBypassExtraKey], true);
        if (signal == 'priority') expect(order, ['archive', 'accounts']);
      }
    });
  }
}
