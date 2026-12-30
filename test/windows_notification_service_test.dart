import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/payment_push.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart'
    show httpOnlyExtraKey;
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/windows_notification_service.dart';
import 'package:teploservice_flutter/services/wns_push_service.dart';
import 'package:teploservice_flutter/widgets/windows_notification_banner.dart';

class _Storage extends SecureStorageService {
  @override
  Future<String?> getDeviceId() async => 'win-01';
}

const _desktop = MethodChannel('com.teploservice/desktop_notifications');
const _wns = MethodChannel('com.teploservice/wns');
const _rights = PermissionSnapshot(
  isLoaded: true,
  permissions: {'incident.read': true, 'incident_comment.read': true},
);

Map<String, dynamic> _event([Map<String, dynamic> data = const {}]) => {
  'type': 'desktop_notification',
  'target_device_id': 'win-01',
  'organization_id': 17,
  'recipient_ids': [8],
  'title': 'Диспетчер',
  'subtitle': 'Инцидент №55',
  'body': '<дом> & «квартира»',
  'data': <String, dynamic>{
    'event_id': 'incident-event-1',
    'incident_id': 55,
    'type': 'new_comment',
    'action_user_id': 3,
    'organization_id': 17,
    'recipient_ids': [8],
    ...data,
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late WindowsNotificationService service;
  late BackgroundProcessGate gate;
  late StreamController<Map<String, dynamic>> messages;
  late List<MethodCall> calls;
  late List<Map<String, dynamic>> opens;
  late List<CancelToken> registrations;
  late bool active, show, register;
  bool foreground = false;
  late Future<PermissionSnapshot> Function() permissions;
  int sounds() => calls.where((c) => c.method == 'playSound').length;
  List<Map> shown() => calls
      .where((c) => c.method == 'show')
      .map((c) => c.arguments as Map)
      .toList();
  void start([String profile = 'server_17_8', int org = 17, int user = 8]) =>
      service.start(
        session: (user: user, organization: org, generation: 1),
        profile: profile,
        current: () => active,
        isForeground: () => foreground,
        hasUk: () => true,
        gate: gate,
        messages: messages.stream,
        permissions: () => permissions(),
        onOpen: opens.add,
      );

  Future<void> callback(String method, String id) async {
    await messenger.handlePlatformMessage(
      _desktop.name,
      _desktop.codec.encodeMethodCall(MethodCall(method, id)),
      (_) {},
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    opens = [];
    registrations = [];
    active = show = register = true;
    foreground = false;
    permissions = () async => _rights;
    messages = StreamController.broadcast();
    gate = BackgroundProcessGate(initialMode: BackgroundProcessMode.active);
    service = WindowsNotificationService(
      register: (token) async {
        registrations.add(token);
        return register ? WindowsDelivery.live : null;
      },
    );
    messenger.setMockMethodCallHandler(_desktop, (call) async {
      calls.add(call);
      return switch (call.method) {
        'clear' => null,
        'setTray' => true,
        'playSound' => true,
        'show' => show,
        _ => throw MissingPluginException(),
      };
    });
  });
  tearDown(() {
    service.dispose();
    gate.dispose();
    messages.close();
    messenger.setMockMethodCallHandler(_desktop, null);
    messenger.setMockMethodCallHandler(_wns, null);
    debugDefaultTargetPlatformOverride = null;
  });

  const ticket = '0123456789abcdef0123456789abcdef';
  Map<String, dynamic> payment() => _event({
    'type': paymentPushType,
    'ticket': ticket,
    'event_id': 'payment-$ticket',
    'amount': 100,
  });

  testWidgets('Оплата в Windows не раскрывает данные и не дублирует тост', (
    tester,
  ) async {
    start();
    messages.add(payment());
    await tester.pump();
    expect(shown(), isEmpty);
    permissions = () async => const PermissionSnapshot(
      isLoaded: true,
      permissions: {'finance.cashier': true},
    );
    messages.add(payment());
    messages.add(payment());
    await tester.pump();
    expect(shown().single['title'], paymentPushTitle);
    expect(shown().single['body'], paymentPushBody);
    expect(shown().single.toString(), isNot(contains(ticket)));
    final id = shown().single['id'] as String;
    await callback('activated', id);
    await callback('activated', id);
    expect(opens.single, {
      'type': paymentPushType,
      'ticket': ticket,
      'event_id': 'payment-$ticket',
      'organization_id': 17,
      'recipient_ids': [8],
    });
    service.stop();
  });

  testWidgets(
    'Платёжный баннер администратора очищает текст и не открывает старый сеанс',
    (tester) async {
      foreground = true;
      permissions = () async =>
          const PermissionSnapshot(isLoaded: true, isAdmin: true);
      start();
      messages.add(payment());
      await tester.pump();
      final banner = service.banner.value!;
      expect(banner.body, paymentPushBody);
      expect(banner.title, paymentPushTitle);
      expect(shown(), isEmpty);
      active = false;
      banner.open!();
      expect(opens, isEmpty);
      service.stop();
    },
  );

  testWidgets(
    'В активном окне WhatsApp даёт один баннер, в фоне один системный тост',
    (tester) async {
      foreground = true;
      start();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            windowsNotificationServiceProvider.overrideWithValue(service),
          ],
          child: const MaterialApp(
            home: Stack(
              children: [
                Scaffold(body: Text('Чат инцидента')),
                Positioned.fill(child: WindowsNotificationBanner()),
              ],
            ),
          ),
        ),
      );
      messages.add(_event({'action_user_id': 8}));
      messages.add(_event({'organization_id': 2}));
      await tester.pump();
      expect(service.banner.value, isNull);
      expect(sounds(), 0);
      final incoming = _event({'action_user_id': 0});
      messages.add(incoming);
      messages.add(incoming);
      await tester.pumpAndSettle();
      expect(find.text('Диспетчер'), findsOneWidget);
      expect(shown(), isEmpty);
      expect(sounds(), 1);
      await tester.tap(find.text('Диспетчер'));
      await tester.pumpAndSettle();
      expect(opens.single['incident_id'], 55);
      expect(find.text('Диспетчер'), findsNothing);
      messages.add(_event({'event_id': 'next'}));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Закрыть уведомление'));
      await tester.pumpAndSettle();
      expect(service.banner.value, isNull);
      expect(opens, hasLength(1));
      foreground = false;
      messages.add(_event({'event_id': 'third'}));
      await tester.pumpAndSettle();
      expect(shown(), hasLength(1));
      expect(shown().single.containsKey('silent'), isFalse);
      expect(sounds(), 2);
      expect(service.banner.value, isNull);
      service.stop();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Проверка двух баннеров воспроизводит один сигнал', (
    tester,
  ) async {
    foreground = true;
    start();
    expect(await service.showTest(), isTrue);
    expect(sounds(), 1);
    expect(shown().single['silent'], isTrue);
    service.stop();
  });

  testWidgets(
    'Смена организации и сотрудника отменяет старые баннеры и звуки',
    (tester) async {
      foreground = true;
      final pending = Completer<PermissionSnapshot>();
      permissions = () => pending.future;
      start();
      messages.add(_event());
      await tester.pump();
      permissions = () async => _rights;
      start('server_22_8', 22);
      pending.complete(_rights);
      messages.add(_event());
      messages.add(_event({'organization_id': 22}));
      messages.add(_event()..['organization_id'] = 22);
      await tester.pump();
      expect(sounds(), 0);
      expect(service.banner.value, isNull);
      final current = _event({'organization_id': 22})..['organization_id'] = 22;
      messages.add(current);
      await tester.pump();
      final previous = service.banner.value!;
      expect(sounds(), 1);
      start('server_22_9', 22, 9);
      previous.open!();
      messages.add(current);
      await tester.pump();
      expect(opens, isEmpty);
      expect(service.banner.value, isNull);
      expect(sounds(), 1);
      service.stop();
    },
  );

  testWidgets(
    'Баннер Pulse независим от отказа Windows и очищается при смене аккаунта',
    (tester) async {
      foreground = true;
      start();
      messenger.setMockMethodCallHandler(_desktop, (call) async {
        if (call.method == 'show') {
          throw PlatformException(
            code: 'WINDOWS_NOTIFICATION',
            message: 'disabled_app',
          );
        }
        return true;
      });
      expect(await service.showTest(), isFalse);
      expect(service.failureReason, 'disabled_app');
      expect(service.banner.value?.title, 'Проверка в Pulse');
      await tester.pump(const Duration(seconds: 8));
      expect(service.banner.value, isNull);
      messages.add(_event());
      await tester.pump();
      final previous = service.banner.value!;
      start('other');
      expect(service.banner.value, isNull);
      expect(service.failureReason, isNull);
      previous.open!();
      expect(opens, isEmpty);
      service.stop();
    },
  );

  testWidgets(
    'Заявка, предупреждение и эскалация адресованы сотрудникам с разными правами',
    (tester) async {
      final resident = _event({
        'type': 'resident_registration_request',
        'resident_id': 43,
      });
      (resident['data'] as Map)
        ..remove('incident_id')
        ..remove('event_id');
      final alert = _event({
        'type': 'boiler_telemetry_alert',
        'event_id': 43,
        'boiler_house_id': 19,
      });
      (alert['data'] as Map).remove('incident_id');
      final escalation = _event({
        'type': 'boiler_telemetry_escalation',
        'event_id': 43,
        'boiler_house_id': 19,
      });
      (escalation['data'] as Map).remove('incident_id');
      start();
      messages
        ..add(resident)
        ..add(alert);
      await tester.pump();
      expect(shown(), isEmpty);
      permissions = () async => const PermissionSnapshot(
        isLoaded: true,
        permissions: {'resident.read': true, 'equipment.read': true},
      );
      start();
      messages
        ..add(resident)
        ..add(resident)
        ..add(alert)
        ..add(alert)
        ..add(escalation);
      await tester.pump();
      expect(shown(), hasLength(3));
      for (final item in shown()) {
        await callback('activated', item['id']);
      }
      expect(opens.first['resident_id'], 43);
      expect(opens.last['boiler_house_id'], 19);
      expect(opens.map((o) => o['type']), [
        'resident_registration_request',
        'boiler_telemetry_alert',
        'boiler_telemetry_escalation',
      ]);
      service.stop();
    },
  );

  testWidgets(
    'Показывает один баннер на событие, клик открывает только его инцидент',
    (tester) async {
      start();
      messages
        ..add(_event())
        ..add(_event())
        ..add(
          _event({
            'type': 'incident_created',
            'event_id': 'incident-event-2',
            'incident_id': 56,
          }),
        );
      await tester.pump();
      expect(shown(), hasLength(2));
      expect(shown().first.keys, unorderedEquals(['id', 'title', 'body']));
      expect(shown().first['body'], 'Инцидент №55\n<дом> & «квартира»');
      final first = shown().first['id'] as String;
      final second = shown().last['id'] as String;
      expect(first, matches(RegExp(r'^[a-f0-9]{16}$')));
      expect(second, isNot(first));
      await callback('activated', second);
      await callback('activated', second);
      await callback('activated', 'unknown');
      await callback('activated', first);
      expect(opens.map((p) => p['incident_id']), [56, 55]);
      expect(opens.last['type'], 'new_comment');
      expect(opens.last['recipient_ids'], [8]);
      expect(opens.last.containsKey('body'), isFalse);
      service.stop();
    },
  );

  testWidgets(
    'Не показывает свои действия, чужие организации, других адресатов и события без прав',
    (tester) async {
      start();
      for (final data in [
        {'action_user_id': '8'},
        {
          'recipient_ids': [3],
        },
        {
          'recipient_ids': [8, 3],
        },
        {'organization_id': 45},
        {'organization_id': null},
        {'organization_id': 17.0},
        {
          'recipient_ids': [8.0],
        },
        {'event_id': null},
        {'incident_id': -1},
        {'type': 'sync'},
      ]) {
        messages.add(_event(data));
      }
      messages
        ..add(_event()..['recipient_ids'] = [7])
        ..add(_event()..['organization_id'] = 1);
      await tester.pump();
      expect(shown(), isEmpty);
      permissions = () async => const PermissionSnapshot(
        isLoaded: true,
        permissions: {'incident.read': true},
      );
      start();
      messages.add(_event());
      await tester.pump();
      expect(shown(), isEmpty);
      messages.add(_event({'type': 'incident_updated'}));
      await tester.pump();
      expect(shown(), hasLength(1));
      active = false;
      await callback('activated', shown().single['id']);
      expect(opens, isEmpty);
      service.stop();
    },
  );

  testWidgets(
    'Смена профиля во время проверки прав отменяет показ, удаляет старые нажатия и историю',
    (tester) async {
      start();
      messages.add(_event());
      await tester.pump();
      final oldId = shown().single['id'];
      final pending = Completer<PermissionSnapshot>();
      permissions = () => pending.future;
      start('other');
      messages.add(_event());
      await tester.pump();
      start();
      pending.complete(_rights);
      await callback('activated', oldId);
      await tester.pump();
      expect(shown(), hasLength(1));
      expect(opens, isEmpty);
      expect(calls.where((e) => e.method == 'clear').length, greaterThan(1));
      service.stop();
    },
  );

  testWidgets(
    'Проверка локальная, ошибка показа видна, тест не открывает инцидент',
    (tester) async {
      gate.transitionTo(BackgroundProcessMode.offline);
      start();
      show = false;
      expect(await service.showTest(), isFalse);
      expect(service.failed.value, isTrue);
      show = true;
      expect(await service.showTest(), isTrue);
      expect(service.failed.value, isFalse);
      await callback('activated', shown().last['id']);
      await service.showTest();
      await callback('failed', shown().last['id']);
      expect(service.failed.value, isTrue);
      expect(opens, isEmpty);
      expect(registrations, isEmpty);
      service.stop();
    },
  );

  testWidgets(
    'Трей включается явно, настройка сохраняется отдельно для каждого профиля',
    (tester) async {
      start();
      await tester.pump();
      expect(service.trayEnabled.value, isFalse);
      expect(await service.setTray(true), isTrue);
      expect(service.trayEnabled.value, isTrue);
      start('profile-2');
      await tester.pump();
      expect(service.trayEnabled.value, isFalse);
      start();
      await tester.pump();
      expect(service.trayEnabled.value, isTrue);
      service.stop();
      expect(calls.last.arguments, {'enabled': false});
    },
  );

  testWidgets(
    'Возврат сети регистрирует ПК, сбой повторяется, после выхода таймер не срабатывает',
    (tester) async {
      gate.transitionTo(BackgroundProcessMode.offline);
      start();
      register = false;
      await tester.pump();
      expect(registrations, isEmpty);
      gate.transitionTo(BackgroundProcessMode.active);
      await tester.pump();
      expect(registrations, hasLength(1));
      expect(service.delivery.value, isNull);
      register = true;
      await tester.pump(const Duration(seconds: 5));
      expect(registrations, hasLength(2));
      expect(service.delivery.value, WindowsDelivery.live);
      service.stop();
      await tester.pump(const Duration(days: 2));
      expect(registrations, hasLength(2));
      expect(service.delivery.value, isNull);
    },
  );

  test('При выходе из учётной записи Windows отзывает канал', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(_wns, (call) async {
      calls.add(call.method);
      return true;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    start();
    service.stop();
    expect(calls, isEmpty);
    await WnsPushService.unregisterIfWindows();
    expect(calls, ['unregisterWns']);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await WnsPushService.unregisterIfWindows();
    expect(calls, hasLength(1));
  });

  testWidgets(
    'Сбой и таймаут MSIX сохраняют канал, повтор восстанавливает WNS',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final dio = Dio();
      final api = WnsPushService(dio, DeviceIdService(_Storage()));
      service.dispose();
      service = WindowsNotificationService(
        register: (token) => api.registerIfWindows(request: token),
      );
      final pending = Completer<String>();
      var attempts = 0;
      messenger.setMockMethodCallHandler(_wns, (call) async {
        attempts++;
        if (attempts == 2) throw PlatformException(code: 'WNS_UNAVAILABLE');
        if (attempts == 3) return pending.future;
        return 'https://db5.notify.windows.com/$attempts';
      });
      final posts = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            posts.add(options);
            final fallback = options.path == '/devices/';
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: fallback ? 201 : 200,
                data: fallback
                    ? {...options.data as Map, 'is_active': true}
                    : {'success': true, 'wns_registered': true},
              ),
            );
          },
        ),
      );
      start();
      await tester.pump(Duration.zero);
      expect(service.delivery.value, WindowsDelivery.wns);
      await tester.pump(const Duration(hours: 24));
      expect(service.delivery.value, WindowsDelivery.liveRetry);
      await tester.pump(const Duration(seconds: 5));
      expect(attempts, 3);
      await tester.pump(const Duration(seconds: 15));
      expect(service.delivery.value, WindowsDelivery.liveRetry);
      pending.complete('https://db5.notify.windows.com/late');
      await tester.pump(const Duration(seconds: 9));
      expect(attempts, 3);
      await tester.pump(const Duration(seconds: 1));
      expect(service.delivery.value, WindowsDelivery.wns);
      await tester.pump(const Duration(hours: 23));
      expect(posts.map((post) => post.path), [
        '/push/register',
        '/devices/',
        '/devices/',
        '/push/register',
      ]);

      expect(posts.first.data['wns_channel_uri'], endsWith('/1'));
      expect(posts.last.data['wns_channel_uri'], endsWith('/4'));
      for (final post in posts.sublist(1, 3)) {
        expect(
          post.data.keys,
          unorderedEquals(['device_id', 'device_type', 'device_name']),
        );
        expect(post.data['device_type'], 'windows');
      }
      service.stop();
      debugDefaultTargetPlatformOverride = null;
    },
  );

  for (final mode in [
    'error',
    'empty',
    'wrongDevice',
    'inactive',
    'absent',
    'available',
    'unconfigured',
    'cancelled',
  ]) {
    test('Регистрация Windows через API при WNS $mode', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final request = CancelToken();
      final dio = Dio();
      final api = WnsPushService(dio, DeviceIdService(_Storage()));
      const uri = 'https://db5.notify.windows.com/example';
      messenger.setMockMethodCallHandler(_wns, (call) async {
        expect(call.method, 'getWnsChannelUri');
        if (mode == 'error') throw PlatformException(code: 'WNS_UNAVAILABLE');
        if (['empty', 'wrongDevice', 'inactive'].contains(mode)) return '';
        if (mode == 'cancelled') request.cancel();
        return mode == 'absent' ? null : uri;
      });
      final received = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            received.add(options);
            handler.resolve(
              Response(
                requestOptions: options,
                data: options.path == '/devices/'
                    ? {
                        'device_type': 'windows',
                        'device_id': mode == 'wrongDevice' ? 'other' : 'win-01',
                        'is_active': mode != 'inactive',
                      }
                    : {
                        'success': true,
                        'wns_registered': mode != 'unconfigured',
                      },
              ),
            );
          },
        ),
      );
      final ok = await api.registerIfWindows(request: request);
      if (mode == 'cancelled') {
        expect(ok, isNull);
        expect(received, isEmpty);
        return;
      }
      final post = received.single;
      expect(post.extra[httpOnlyExtraKey], isTrue);
      expect(post.data['device_id'], 'win-01');
      if (['error', 'empty', 'wrongDevice', 'inactive'].contains(mode)) {
        expect(post.path, '/devices/');
        expect(post.data['device_type'], 'windows');
        expect(post.data.containsKey('wns_channel_uri'), isFalse);
        expect(post.data.containsKey('is_active'), isFalse);
        expect(
          ok,
          ['error', 'empty'].contains(mode) ? WindowsDelivery.liveRetry : null,
        );
        return;
      }
      expect(ok, switch (mode) {
        'available' => WindowsDelivery.wns,
        'unconfigured' => WindowsDelivery.liveRetry,
        _ => WindowsDelivery.live,
      });
      expect(post.path, '/push/register');
      expect(post.data['platform'], 'windows');
      expect(post.data['desktop_notifications'], isTrue);
      expect(
        post.data['wns_channel_uri'],
        ['available', 'unconfigured'].contains(mode) ? uri : null,
      );
    });
  }
}
