import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/mobile_push_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';

class _Storage extends Fake implements SecureStorageService {}

class _Identity extends OfflineIdentityNotifier {
  @override
  OfflineIdentity build() => (user: 3, org: 10, suffix: '', folder: 'test');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const native = MethodChannel('pulse/notifications');
  const apns = MethodChannel('pulse/apns');
  const taps = MethodChannel('pulse/notification_opens');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(native, (call) async {
      calls.add(call);
      return null;
    });
  });
  tearDown(() {
    for (final channel in [native, apns, taps]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'iOS принимает отдельный сигнал показа, а переход только по нажатию',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      messenger.setMockMethodCallHandler(apns, (_) async => null);
      messenger.setMockMethodCallHandler(taps, (_) async => null);
      final auth = TokenRefreshCoordinator(_Storage());
      final container = ProviderContainer(
        overrides: [
          offlineIdentityProvider.overrideWith(_Identity.new),
          tokenRefreshCoordinatorProvider.overrideWithValue(auth),
        ],
      );
      addTearDown(container.dispose);
      final service = container.read(mobilePushServiceProvider);
      final opens = <Map<String, dynamic>>[];
      final ids = <int>[];
      final tap = service.notificationOpens.listen(opens.add);
      final signal = service.foregroundIncidentIds.listen(ids.add);
      addTearDown(tap.cancel);
      addTearDown(signal.cancel);
      service.start();
      int audience() =>
          calls.lastWhere((c) => c.method == 'session').arguments['generation']
              as int;
      final first = audience();
      final data = {
        'generation': first,
        'user': 3,
        'organization_id': 10,
        'incident_id': 42,
        'type': 'incident_updated',
        'event_id': 'event',
        'message_id': 'apns-1',
      };
      Future<void> send([Map<String, dynamic> changes = const {}]) async {
        await messenger.handlePlatformMessage(
          native.name,
          native.codec.encodeMethodCall(
            MethodCall('foregroundIncident', {...data, ...changes}),
          ),
          (_) {},
        );
        await Future<void>.delayed(Duration.zero);
      }

      await send();
      service.start();
      expect(audience(), first);
      await send({'message_id': 'apns-2'});
      await send({'type': 'incident_resolved'});
      expect(ids, [42, 42]);
      expect(opens, isEmpty);
      expect(calls.map((c) => c.method), ['session', 'session']);
      await messenger.handlePlatformMessage(
        taps.name,
        taps.codec.encodeSuccessEnvelope({
          'incident_id': 42,
          'type': 'incident_resolved',
        }),
        (_) {},
      );
      await Future<void>.delayed(Duration.zero);
      expect(opens.single['incident_id'], 42);
      expect(ids, [42, 42]);

      for (final invalid in [
        {'user': 4},
        {'organization_id': 9},
        {'generation': null},
        {'type': 'new_comment'},
        {'incident_id': 0},
      ]) {
        await send({'incident_id': 43, ...invalid});
      }
      signal.pause();
      await send({'incident_id': 49});
      auth.invalidateSession();
      await send({'incident_id': 44});
      auth.activateSession();
      await send({'incident_id': 45});
      service.start();
      final next = audience();
      expect(next, isNot(first));
      signal.resume();
      await send({'incident_id': 46});
      for (var copy = 0; copy < 2; copy++) {
        await send({'incident_id': 47, 'generation': next, 'event_id': ''});
      }
      service.cancel();
      await send({'incident_id': 48, 'generation': next});
      expect(ids, [42, 42, 47]);
      expect(opens, hasLength(1));
    },
  );

  group('Android', () {
    const user = (user: 3, organization: 10, generation: 1);
    MobilePushSession? current;
    late MobilePushService service;
    late StreamSubscription<int> signal;
    final ids = <int>[];
    final opens = <Map<String, dynamic>>[];
    setUp(() {
      current = user;
      ids.clear();
      opens.clear();
      final dio = Dio();
      addTearDown(dio.close);
      service = MobilePushService(
        dio,
        () async => 'test',
        () => const Stream.empty(),
        session: () => current,
      );
      signal = service.foregroundIncidentIds.listen(ids.add);
      final tap = service.notificationOpens.listen(opens.add);
      addTearDown(signal.cancel);
      addTearDown(tap.cancel);
      addTearDown(service.cancel);
      service.start();
    });

    void show(String messageId, [Map<String, dynamic> changes = const {}]) {
      service.showAndroidForeground(
        RemoteMessage(
          messageId: messageId,
          data: {
            'type': 'incident_created',
            'recipient_ids': '[3,8]',
            'action_user_id': '5',
            'organization_id': '10',
            'incident_id': '42',
            ...changes,
          },
          notification: const RemoteNotification(
            title: 'Заголовок',
            body: 'Текст',
          ),
        ),
      );
    }

    test(
      'Сохраняет системный показ, разные события одного инцидента и отсекает повторы',
      () async {
        show('one');
        show('one');
        show('two', {'type': 'incident_updated', 'event_id': 'change'});
        show('three', {'type': 'incident_resolved', 'event_id': 'change'});
        show('four', {'type': 'incident_updated', 'event_id': 'change'});
        show('one');
        show('five', {'type': 'incident_updated', 'event_id': 'later'});
        await Future<void>.delayed(Duration.zero);
        expect(ids, [42, 42, 42, 42]);
        expect(opens, isEmpty);
        expect(calls.first.method, 'show');
        expect(calls.first.arguments, {
          'id': 'one',
          'title': 'Заголовок',
          'body': 'Текст',
        });
        expect(calls.map((call) => call.arguments['id']), [
          'one',
          'two',
          'three',
          'four',
          'one',
          'five',
        ]);
      },
    );

    test(
      'Чужие, ошибочные и посторонние уведомления не обновляют инцидент',
      () async {
        for (final (index, invalid) in <Map<String, dynamic>>[
          {'recipient_ids': '[4]'},
          {'recipient_ids': 'broken'},
          {'recipient_ids': null},
          {'organization_id': '11'},
          {'organization_id': null},
          {'action_user_id': '3'},
          {'type': 'new_comment'},
          {'type': 'unrelated'},
          {'incident_id': '-1'},
          {'incident_id': '4.2'},
        ].indexed) {
          show('bad-$index', invalid);
        }
        await Future<void>.delayed(Duration.zero);
        expect(ids, isEmpty);
        expect(opens, isEmpty);
        expect(calls.map((call) => call.arguments['id']), [
          'bad-6',
          'bad-7',
          'bad-8',
          'bad-9',
        ]);
      },
    );

    test(
      'Смена пользователя, организации или сеанса отбрасывает уже принятый сигнал',
      () async {
        show('received');
        current = (user: 3, organization: 11, generation: 1);
        await Future<void>.delayed(Duration.zero);
        show('wrong-org', {'organization_id': '11'});
        current = (user: 8, organization: 10, generation: 1);
        show('other');
        current = (user: 3, organization: 10, generation: 2);
        show('expired');
        service.start();
        signal.pause();
        show('paused');
        service.cancel();
        service.start();
        signal.resume();
        show('current', {'incident_id': '55'});
        await Future<void>.delayed(Duration.zero);
        expect(ids, [55]);
        expect(opens, isEmpty);
      },
    );
  });
}
