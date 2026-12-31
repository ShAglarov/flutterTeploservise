import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/providers/boiler_digital_twin_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/boiler_digital_twin_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/telemetry_service.dart';

import 'offline/fake_adapter.dart';
import 'support/action_rights.dart';

class _Socket extends Fake implements RealtimeService {
  @override
  Stream<Map<String, dynamic>> get onBoilerTelemetry => const Stream.empty();
  @override
  Stream<Map<String, dynamic>> get onBoilerTelemetryAlert =>
      const Stream.empty();
}

const _manual = '/boiler-houses/8/telemetry/manual';
const _journal = PermissionKey.operationLogCreate;
final _twin = boilerDigitalTwinProvider(8);

void main() {
  test('Ручной замер и настройка имеют разный набор разрешений', () {
    for (final key in [
      _journal,
      PermissionKey.equipmentWrite,
      PermissionKey.boilerHouseUpdate,
    ]) {
      final granted = PermissionSnapshot(
        isLoaded: true,
        permissions: {key: true},
      );
      expect(granted.canSubmitManualMeasurement, isTrue, reason: key);
      expect(granted.canRunBoilerSimulation, key != _journal, reason: key);
      expect(
        granted.copyWith(isLoaded: false).canSubmitManualMeasurement,
        isFalse,
      );
    }
    expect(
      const PermissionSnapshot(
        isLoaded: true,
        isAdmin: true,
        permissions: {PermissionKey.operationLogRead: true},
      ).canSubmitManualMeasurement,
      isFalse,
    );
  });

  late Dio dio;
  late AppDatabase db;
  late ProviderContainer app;
  late ActionRights rights;
  late List<RequestOptions> requests;
  Completer<void>? release;
  late Map<String, dynamic> latest;
  final manualButton = find.byKey(const ValueKey('twin_manual_btn'));
  final settings = find.byKey(const ValueKey('twin_settings_btn'));
  final scenario = find.byKey(const ValueKey('twin_scenario_picker_btn'));
  final save = find.text('Сохранить замер смены');

  Future<void> open(
    WidgetTester tester, {
    double width = 1024,
    String key = _journal,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = Size(width, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    latest = {
      'boiler_house_id': 8,
      'source': 'manual_shift',
      'measured_at': '2026-01-02T03:04:00Z',
      'supply_temp_c': 65.0,
      'is_online': true,
      'overall_status': 'normal',
    };
    requests = [];
    release = null;
    db = AppDatabase.forTesting(NativeDatabase.memory());
    dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) async {
            requests.add(request);
            if (request.path == _manual) {
              await release?.future;
              latest = {
                ...latest,
                ...(request.data as Map<String, dynamic>),
                'measured_at': '2026-01-02T03:05:00Z',
              };
            }
            final data = switch (request.path) {
              '/boiler-houses/8/digital-twin' => {
                'boiler_house_id': 8,
                'boiler_house_address': 'Тест',
                'config': {'boiler_house_id': 8},
                'latest': latest,
              },
              '/telemetry/scenarios' => {'scenarios': []},
              '/telemetry/overview' => [latest],
              '/boiler-houses/8/telemetry/devices' => <Object>[],
              _manual => latest,
              _ => <String, dynamic>{},
            };
            handler.resolve(
              Response(requestOptions: request, data: data, statusCode: 200),
            );
          },
        ),
      );
    addTearDown(() async {
      dio.close();
      await db.close();
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          telemetryServiceProvider.overrideWithValue(TelemetryService(dio, db)),
          realtimeServiceProvider.overrideWithValue(_Socket()),
          isOfflineProvider.overrideWithValue(false),
          permissionStateProvider.overrideWith(
            () => ActionRights({PermissionKey.boilerHouseRead, key}),
          ),
        ],
        child: const MaterialApp(
          home: BoilerDigitalTwinScreen(boilerHouseId: 8),
        ),
      ),
    );
    app = ProviderScope.containerOf(
      tester.element(find.byType(BoilerDigitalTwinScreen)),
    );
    rights = app.read(permissionStateProvider.notifier) as ActionRights;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(app.read(_twin).twin?.boilerHouseId, 8);
    requests.clear();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
  }

  void manualOnly() {
    expect(settings, findsNothing);
    expect(scenario, findsNothing);
    expect(
      find.byKey(const ValueKey('telemetry_manual_sheet')),
      findsOneWidget,
    );
    expect(save, findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('Уставки и график'), findsNothing);
    expect(find.text('Контроллеры (API)'), findsNothing);
    expect(find.text('Настройки телеметрии и схемы'), findsNothing);
  }

  testWidgets(
    'С правом журнала доступен только замер, один POST обновляет двойник',
    (tester) async {
      await open(tester);
      await tap(tester, manualButton);
      manualOnly();
      expect(requests, isEmpty);
      await tester.enterText(find.byType(TextField).first, '64,5');
      await tap(tester, save);
      await tester.pump(const Duration(milliseconds: 400));
      final post = requests.where((r) => r.method != 'GET').single;
      expect(post.path, _manual);
      expect(post.method, 'POST');
      expect(post.data['supply_temp_c'], 64.5);
      expect(app.read(_twin).twin?.latest?.supplyTempC, 64.5);
      expect(save, findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Мобильная форма и отложенные команды закрываются при отзыве', (
    tester,
  ) async {
    await open(tester, width: 375);
    await tap(tester, find.byTooltip('Действия котельной'));
    expect(find.text('Настройки и дооснащение'), findsNothing);
    await tap(
      tester,
      find.descendant(
        of: find.byType(PopupMenuItem<String>),
        matching: find.text('Замер смены'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    final list = find.descendant(
      of: find.byKey(const ValueKey('telemetry_manual_sheet')),
      matching: find.byType(ListView),
    );
    await tester.drag(list, const Offset(0, -450));
    await tester.pump(const Duration(milliseconds: 250));
    manualOnly();
    final notifier = app.read(_twin.notifier);
    expect(await notifier.updateConfig({}), isFalse);
    await notifier.startScenario('normal');
    await notifier.stopScenario();
    final delayed = _onPressed(tester, save);
    rights.change({PermissionKey.boilerHouseRead});
    delayed();
    expect(
      await notifier.submitManualMeasurement({'supply_temp_c': 64.5}),
      isFalse,
    );
    await tester.pump();
    expect(save, findsNothing);
    expect(find.text('Нет доступа к замеру смены'), findsOneWidget);
    expect(requests, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Отзыв настройки удаляет вкладки и не даёт сохранить старую форму',
    (tester) async {
      await open(tester, key: PermissionKey.boilerHouseUpdate);
      expect(scenario, findsOneWidget);
      await tap(tester, settings);
      expect(find.text('Уставки и график'), findsOneWidget);
      expect(find.text('Контроллеры (API)'), findsOneWidget);
      requests.clear();
      rights.change({PermissionKey.boilerHouseRead, _journal});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      manualOnly();
      expect(await app.read(_twin.notifier).updateConfig({}), isFalse);
      expect(requests, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Отзыв во время ожидания токена останавливает замер до отправки',
    (tester) async {
      await open(tester);
      final server = FakeAdapter();
      final ready = Completer<void>();
      final token = Completer<void>();
      dio.httpClientAdapter = server;
      dio.interceptors.clear();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) async {
            ready.complete();
            await token.future;
            handler.next(request);
          },
        ),
      );
      final pending = app.read(_twin.notifier).submitManualMeasurement({
        'supply_temp_c': 64.5,
      });
      await tester.pump(const Duration(milliseconds: 20));
      expect(ready.isCompleted, isTrue);
      rights.change({PermissionKey.boilerHouseRead});
      token.complete();
      await tester.pump(const Duration(milliseconds: 20));
      expect(await pending, isFalse);
      expect(server.calls, isEmpty);
      expect(app.read(_twin).isSubmitting, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Отзыв во время запроса исключает повтор и устаревший успех', (
    tester,
  ) async {
    await open(tester);
    release = Completer();
    final notifier = app.read(_twin.notifier);
    final pending = notifier.submitManualMeasurement({'supply_temp_c': 64.5});
    await tester.pump(const Duration(milliseconds: 20));
    expect(requests.single.path, _manual);
    expect(await notifier.submitManualMeasurement({}), isFalse);
    rights.change({PermissionKey.boilerHouseRead});
    release!.complete();
    await tester.pump(const Duration(milliseconds: 20));
    expect(await pending, isFalse);
    expect(app.read(_twin).isSubmitting, isFalse);
    expect(requests, hasLength(1));
    expect(app.read(_twin).twin?.latest?.supplyTempC, 65);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

VoidCallback _onPressed(WidgetTester tester, Finder label) => tester
    .widget<ButtonStyleButton>(
      find.ancestor(
        of: label,
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    )
    .onPressed!;
