import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/ios_push_settings_screen.dart';
import 'package:teploservice_flutter/services/mobile_push_service.dart';

class _PushService extends Fake implements MobilePushService {
  @override
  final ValueNotifier<PushRegistrationStatus> status = ValueNotifier(
    PushRegistrationStatus.idle,
  );
  int starts = 0;

  @override
  void start() {
    starts++;
    status.value = PushRegistrationStatus.waitingForToken;
  }
}

void main() {
  const channel = MethodChannel('pulse/apns_settings');
  Future<void> mount(
    WidgetTester tester,
    _PushService service,
    Future<dynamic> Function(MethodCall) handler, {
    bool offline = false,
  }) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, handler);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mobilePushServiceProvider.overrideWithValue(service),
          isOfflineProvider.overrideWithValue(offline),
        ],
        child: const MaterialApp(home: Scaffold(body: IosPushSettingsPanel())),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Проверяет разрешение и регистрацию отдельно, запускает запрос только по кнопке',
    (tester) async {
      final service = _PushService();
      var permission = IosNotificationPermission.notDetermined;
      var opened = 0;
      await mount(tester, service, (call) async {
        if (call.method == 'permission') return permission.name;
        expect(call.method, 'openSettings');
        opened++;
        return true;
      });
      expect(service.starts, 0);
      expect(opened, 0);
      await tester.tap(find.text('Разрешить уведомления'));
      await tester.pumpAndSettle();
      expect(service.starts, 1);
      expect(find.text('Ждём ответ Apple…'), findsOneWidget);

      permission = IosNotificationPermission.denied;
      service.status.value = PushRegistrationStatus.denied;
      await tester.pumpAndSettle();
      expect(find.textContaining('Уведомления выключены'), findsOneWidget);
      expect(find.text('Повторить регистрацию'), findsNothing);
      expect(opened, 0);
      await tester.tap(find.text('Настройки уведомлений iOS'));
      await tester.pumpAndSettle();
      expect(opened, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      permission = IosNotificationPermission.authorized;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Уведомления разрешены'), findsOneWidget);
      expect(find.text('Сервер подтвердил регистрацию'), findsNothing);
      await tester.tap(find.text('Повторить регистрацию'));
      await tester.pumpAndSettle();
      expect(service.starts, 2);
      service.status.value = PushRegistrationStatus.tokenError;
      await tester.pumpAndSettle();
      expect(find.text('Не удалось получить токен от Apple.'), findsOneWidget);
      service.status.value = PushRegistrationStatus.serverError;
      await tester.pumpAndSettle();
      expect(find.textContaining('Сервер не подтвердил'), findsOneWidget);
      service.status.value = PushRegistrationStatus.registered;
      await tester.pumpAndSettle();
      expect(find.text('Сервер подтвердил регистрацию'), findsOneWidget);
    },
  );

  testWidgets(
    'При ошибках iOS показывает подсказку и не запускает регистрацию офлайн',
    (tester) async {
      final service = _PushService();
      await mount(tester, service, (call) async {
        if (call.method == 'permission') {
          throw PlatformException(code: 'unavailable');
        }
        return false;
      }, offline: true);
      expect(find.text('Не удалось проверить разрешение.'), findsOneWidget);
      await tester.tap(find.text('Настройки уведомлений iOS'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Откройте на iPhone'), findsOneWidget);
      await tester.tap(find.text('Повторить регистрацию'));
      expect(service.starts, 0);
    },
  );
}
