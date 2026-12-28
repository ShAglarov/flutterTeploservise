import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/windows_notification_service.dart';
import 'package:teploservice_flutter/widgets/windows_notification_settings_panel.dart';

class _Notifications extends Fake implements WindowsNotificationService {
  @override
  final ValueNotifier<bool> trayEnabled = ValueNotifier(false);
  @override
  final ValueNotifier<WindowsDelivery?> delivery =
      ValueNotifier<WindowsDelivery?>(null);
  @override
  final ValueNotifier<bool> failed = ValueNotifier(false);
  @override
  String? failureReason;
  int tests = 0;
  bool trayAvailable = true;

  @override
  Future<bool> setTray(bool enabled) async {
    if (trayAvailable) trayEnabled.value = enabled;
    return trayAvailable;
  }

  @override
  Future<bool> showTest() async {
    tests++;
    return true;
  }
}

class _Realtime extends Fake implements RealtimeService {
  final changes = StreamController<bool>.broadcast();
  @override
  Stream<bool> get connectionState => changes.stream;
  @override
  bool get isConnected => true;
}

void main() {
  late _Notifications service;
  late _Realtime realtime;

  Future<void> mount(WidgetTester tester) async {
    service = _Notifications();
    realtime = _Realtime();
    addTearDown(realtime.changes.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          windowsNotificationServiceProvider.overrideWithValue(service),
          realtimeServiceProvider.overrideWithValue(realtime),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WindowsNotificationSettingsPanel(),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('Показывает регистрацию, потерю связи и ошибку Windows', (
    tester,
  ) async {
    await mount(tester);
    expect(find.textContaining('не подтверждена'), findsOneWidget);
    service.delivery.value = WindowsDelivery.live;
    await tester.pump();
    expect(find.text('Компьютер зарегистрирован в Pulse'), findsOneWidget);
    realtime.changes.add(false);
    await tester.pumpAndSettle();
    expect(find.textContaining('Нет связи'), findsOneWidget);
    await tester.tap(find.text('Проверить уведомления'));
    await tester.pumpAndSettle();
    expect(service.tests, 1);
    expect(find.textContaining('передано Windows'), findsOneWidget);
    realtime.changes.add(true);
    service.failed.value = true;
    await tester.pumpAndSettle();
    expect(find.text('Компьютер зарегистрирован в Pulse'), findsOneWidget);
    expect(find.textContaining('не удалось показать'), findsOneWidget);
    expect(find.textContaining('передано Windows'), findsNothing);
  });

  testWidgets(
    'Причина ошибки Windows не раскрывает произвольный текст исключений',
    (tester) async {
      await mount(tester);
      service.failureReason = 'disabled_app';
      service.failed.value = true;
      await tester.pump();
      expect(
        find.textContaining('Разрешите уведомления для Pulse'),
        findsOneWidget,
      );
      service.failureReason = '0x80070005';
      service.failed.value = false;
      service.failed.value = true;
      await tester.pump();
      expect(find.textContaining('0x80070005'), findsOneWidget);
      service.failureReason = 'internal details';
      service.failed.value = false;
      service.failed.value = true;
      await tester.pump();
      expect(find.textContaining('internal details'), findsNothing);
    },
  );

  testWidgets('Только подтверждённый канал WNS показывает фоновую доставку', (
    tester,
  ) async {
    await mount(tester);
    service.delivery.value = WindowsDelivery.live;
    await tester.pump();
    expect(find.textContaining('нужна версия MSIX'), findsOneWidget);
    service.delivery.value = WindowsDelivery.liveRetry;
    await tester.pump();
    expect(find.textContaining('Повторим подключение к WNS'), findsOneWidget);
    expect(find.textContaining('после закрытия Pulse'), findsNothing);
    service.delivery.value = WindowsDelivery.wns;
    await tester.pump();
    expect(
      find.textContaining('Канал Windows (WNS) зарегистрирован'),
      findsOneWidget,
    );
    expect(find.textContaining('нужна версия MSIX'), findsNothing);
    expect(find.textContaining('после закрытия Pulse'), findsOneWidget);
  });

  testWidgets('Переключатель трея отражает подтверждённое состояние', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(service.trayEnabled.value, isTrue);
    expect(find.textContaining('рядом с часами'), findsOneWidget);
    service.trayAvailable = false;
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(
      find.textContaining('Не удалось изменить настройку'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Открывает параметры уведомлений и даёт путь при отказе Windows',
    (tester) async {
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger = tester.binding.defaultBinaryMessenger;
      MethodCall? launch;
      messenger.setMockMethodCallHandler(channel, (call) async {
        launch = call;
        return false;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await mount(tester);
      await tester.tap(find.text('Параметры уведомлений Windows'));
      await tester.pumpAndSettle();
      expect(launch?.method, 'launch');
      expect(launch?.arguments['url'], 'ms-settings:notifications');
      expect(find.textContaining('«Система» → «Уведомления»'), findsOneWidget);
      expect(service.tests, 0);
    },
  );
}
