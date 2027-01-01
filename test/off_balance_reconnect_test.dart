import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/off_balance_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';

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

void main() {
  for (final signal in [
    'online',
    'socket',
    'both',
    'disposed',
    'revoked',
    'offline',
  ]) {
    testWidgets('Снятые с баланса. Пропущен возврат дома, $signal', (
      tester,
    ) async {
      final socket = _Socket();
      addTearDown(socket.reconnect.close);
      final server = FakeAdapter();
      final dio = fakeDio(server);
      addTearDown(dio.close);
      var archived = true;
      server.on(
        'GET',
        '/api/v1/locations/off-balance/summary',
        (request) => FakeReply(200, {
          'houses': [
            if (archived)
              {
                'name': 'Учебный дом',
                'id': 123,
                'is_off_balance': true,
                'off_balance_manual': true,
              },
          ],
        }),
      );
      final container = ProviderContainer(
        overrides: [
          realtimeServiceProvider.overrideWithValue(socket),
          dioProvider.overrideWithValue(dio),
          permissionStateProvider.overrideWith(_Rights.new),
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
        offline.setOffline(true);
        await tester.pumpAndSettle();
        expect(find.text('Вернуть на баланс'), findsNothing);
      }
      archived = false;
      expect(server.calls, hasLength(1));
      if (signal == 'disposed') {
        await tester.pumpWidget(const SizedBox.shrink());
      }
      if (signal != 'offline') offline.setOffline(false);
      if (signal != 'online') socket.reconnect.add(null);
      await tester.pump();
      if (signal == 'revoked') {
        (container.read(permissionStateProvider.notifier) as _Rights).revoke();
      }
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      if (signal == 'disposed') {
        expect(server.calls, hasLength(1));
        expect(socket.reconnect.hasListener, isFalse);
      } else if (signal == 'revoked' || signal == 'offline') {
        expect(server.calls, hasLength(1));
        expect(find.text('Вернуть на баланс'), findsNothing);
      } else {
        expect(find.text('Нет снятых с баланса домов'), findsOneWidget);
        expect(find.text('Учебный дом'), findsNothing);
        expect(find.text('Вернуть на баланс'), findsNothing);
        expect(server.calls, hasLength(2));
        expect(server.requests.last.extra[offlineBypassExtraKey], true);
      }
    });
  }
}
