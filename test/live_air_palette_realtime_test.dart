import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_directory.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/theme_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/command_palette.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';

class _Permissions extends PermissionStateNotifier {
  final keys = {
    PermissionKey.savedLocationRead,
    PermissionKey.boilerHouseRead,
    PermissionKey.incidentRead,
  };
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {for (final key in keys) key: true},
  );
  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

class _Theme extends ThemeController {
  @override
  ThemePreference build() => ThemePreference.dark;
}

Map<String, dynamic> _house(String name) => {
  'id': 42,
  'name': name,
  'latitude': 1.0,
  'longitude': 1.0,
  'created_at': '',
};

class _Map extends MapData {
  bool local = false;
  MapDataState rows(String label) => MapDataState(
    locations: [SavedLocationResponse.fromJson(_house('Дом $label'))],
    boilerHouses: [
      BoilerHouseResponse(
        id: 7,
        address: 'Котельная $label',
        latitude: 0,
        longitude: 0,
        createdAt: '',
      ),
    ],
    incidents: [
      IncidentResponse(id: 3, title: 'Порыв $label', boilerHouseId: 7),
    ],
  );
  @override
  MapDataState build() => local
      ? rows('Север-1')
      : MapDataState(directory: const LocationDirectory(87858, {}));
  void update() => state = rows('Север-2');
}

class _Network extends Notifier<bool> {
  @override
  bool build() => false;
  void setOffline(bool value) => state = value;
}

final _offline = NotifierProvider<_Network, bool>(_Network.new);

void main() {
  final search = find.byKey(const Key('operator_search'));
  late _Map map;
  late _Permissions rights;
  late RealtimeEventBus bus;
  late String? house;
  late String account, meter;
  late List<RequestOptions> requests;
  late List<String> opened;
  late GlobalKey<NavigatorState> navigator;
  Completer<void>? delayed;
  late _Network network;

  setUp(() {
    network = _Network();
    map = _Map();
    rights = _Permissions();
    bus = RealtimeEventBus();
    addTearDown(bus.dispose);
    navigator = GlobalKey<NavigatorState>();
    house = 'Север-1';
    account = meter = '111';
    requests = [];
    opened = [];
    delayed = null;
  });

  Future<void> start(WidgetTester t) async {
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, handler) async {
          requests.add(r);
          if (network.state) {
            handler.reject(
              DioException(
                requestOptions: r,
                type: DioExceptionType.connectionError,
              ),
            );
            return;
          }
          final reply = switch (r.path) {
            '/locations/' => [if (house != null) _house(house!)],
            '/accounts/' => [
              {'id': 8, 'account_number': account},
            ],
            '/meters/' => [
              {'id': 19, 'serial_number': meter},
            ],
            _ => throw StateError(r.path),
          };
          final gate = delayed;
          delayed = null;
          if (gate != null) await gate.future;
          handler.resolve(
            Response(requestOptions: r, statusCode: 200, data: reply),
          );
        },
      ),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          realtimeEventBusProvider.overrideWithValue(bus),
          dioProvider.overrideWithValue(dio),
          _offline.overrideWith(() => network),
          isOfflineProvider.overrideWith((ref) => ref.watch(_offline)),
          permissionStateProvider.overrideWith(() => rights),
          currentOrganizationFunctionProvider.overrideWithBuild(
            (_, _) => OrganizationFunction.both,
          ),
          mapDataProvider.overrideWith(() => map),
          currentUserProvider.overrideWith(
            (_) async => APIUserResponse(
              id: 1,
              username: 'operator',
              email: 'operator@example.test',
              lastName: 'Тест',
              firstName: 'Оператор',
              role: UserRole.admin,
              isActive: true,
              createdAt: '2026-01-01T00:00:00Z',
            ),
          ),
          outboxActiveItemsProvider.overrideWith((_) => Stream.value(const [])),
          pendingCountsProvider.overrideWith(
            (_) => Stream.value(const PendingCounts()),
          ),
          themeControllerProvider.overrideWith(_Theme.new),
          appUpdateVersionProvider.overrideWithValue(null),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: TextButton(
                onPressed: () => showOperatorPalette(
                  context,
                  ref,
                  onHouse: (h) => opened.add(h.name),
                  onBoiler: (b) => opened.add(b.address),
                  onFocusSegment: (_) {},
                ),
                child: const Text('Поиск'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Поиск'));
    await t.pumpAndSettle();
  }

  Future<void> tick(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 50));
  }

  void event(String scope, {String action = 'reload', int id = 42, int? org}) {
    bus.publish(
      RealtimeDomainEvent.fromActionMap({
        'entity_type': scope,
        'action_type': action,
        'entity_id': id,
        'organization_id': ?org,
      }),
    );
  }

  testWidgets(
    'Изменение дома освежает открытый поиск один раз, удаление убирает строку',
    (t) async {
      await start(t);
      await t.enterText(search, 'Север');
      await tick(t);
      expect(find.text('Север-1'), findsOneWidget);
      house = 'Север-2';
      event('saved_location');
      event('saved_location');
      event('action_log');
      await tick(t);
      expect(find.text('Север-2'), findsOneWidget);
      expect(find.text('Север-1'), findsNothing);
      expect(find.text('Север'), findsOneWidget);
      expect(requests, hasLength(2));
      house = null;
      event('saved_location');
      await tick(t);
      expect(find.text('Совпадений нет'), findsOneWidget);
      expect(opened, isEmpty);
    },
  );

  testWidgets('Запоздавший ответ не восстанавливает прежнее имя', (t) async {
    await start(t);
    final old = delayed = Completer<void>();
    await t.enterText(search, 'Север');
    await tick(t);
    house = 'Север-новый';
    event('saved_location');
    await tick(t);
    old.complete();
    await tick(t);
    expect(find.text('Север-новый'), findsOneWidget);
    expect(find.text('Север-1'), findsNothing);
    expect(requests, hasLength(2));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(opened, ['Север-новый']);
  });
  testWidgets(
    'Пустой результат обновляется по ЛС, при удалении Enter и старое касание безопасны',
    (t) async {
      house = null;
      await start(t);
      event('saved_location');
      await tick(t);
      expect(requests, isEmpty);
      await t.enterText(search, '1122');
      await tick(t);
      expect(find.text('Совпадений нет'), findsOneWidget);
      house = 'Север-1';
      event('account', id: 8);
      await tick(t);
      expect(find.text('Север-1'), findsOneWidget);
      final oldTap = t
          .widget<ListTile>(find.widgetWithText(ListTile, 'Север-1'))
          .onTap!;
      event('saved_location', action: 'delete');
      await t.pump();
      oldTap();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await tick(t);
      expect(opened, isEmpty);
      expect(find.text('Совпадений нет'), findsOneWidget);
      expect(requests, hasLength(3));
      event('saved_location', action: 'restore');
      await tick(t);
      expect(find.text('Север-1'), findsOneWidget);
      house = null;
      event('account', action: 'delete', id: 8);
      await tick(t);
      expect(find.text('Совпадений нет'), findsOneWidget);
    },
  );

  testWidgets(
    'Малый справочник, котельные и инциденты следуют за Drift после раннего сигнала',
    (t) async {
      map.local = true;
      await start(t);
      await t.enterText(search, 'Север');
      await tick(t);
      expect(find.text('Дом Север-1'), findsOneWidget);
      final early = RealtimeDomainEvent.fromActionMap({
        'entity_type': 'boiler_house',
        'entity_id': 7,
        'action_type': 'reload',
      });
      bus.publishForRemoteReaders(early);
      await tick(t);
      await t.tap(find.text('Котельная Север-1'));
      await tick(t);
      expect(opened, isEmpty);
      bus.publish(early, includeRemoteReaders: false);
      event('incident', id: 3);
      event('saved_location');
      await tick(t);
      map.update();
      await tick(t);
      expect(find.text('Котельная Север-2'), findsOneWidget);
      expect(find.text('Дом Север-2'), findsOneWidget);
      expect(find.text('№3 · Порыв Север-2'), findsOneWidget);
      expect(find.textContaining('Север-1'), findsNothing);
      expect(requests, isEmpty);
      event('boiler_house', action: 'delete', id: 7);
      await tick(t);
      expect(find.text('Котельная Север-2'), findsNothing);
      await t.tap(find.text('Дом Север-2'));
      await t.pumpAndSettle();
      expect(opened, ['Дом Север-2']);
    },
  );

  testWidgets('Чужая организация, скрытый маршрут и отзыв доступа', (t) async {
    await start(t);
    await t.enterText(search, 'Север');
    await tick(t);
    event('saved_location', action: 'delete', org: 23);
    await tick(t);
    expect(find.text('Север-1'), findsOneWidget);
    navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Scaffold()),
    );
    await t.pumpAndSettle();
    house = 'Север-2';
    event('saved_location');
    await tick(t);
    expect(requests, hasLength(1));
    navigator.currentState!.pop();
    await t.pumpAndSettle();
    await tick(t);
    expect(find.text('Север-2'), findsOneWidget);
    expect(requests, hasLength(2));
    rights.revoke();
    event('saved_location');
    await t.pumpAndSettle();
    await tick(t);
    expect(search, findsNothing);
    expect(requests, hasLength(2));
  });

  testWidgets(
    'Изменения ПУ не повторяют поиск ЛС, касса и карточки не дублируются',
    (t) async {
      rights.keys
        ..clear()
        ..addAll({PermissionKey.accountRead, PermissionKey.meterRead});
      await start(t);
      await t.enterText(search, '111');
      await tick(t);
      meter = '1115';
      event('meter', id: 19);
      event('meter_value');
      await tick(t);
      expect(find.text('ПУ № 1115'), findsOneWidget);
      expect(find.textContaining('ЛС 111 ·'), findsNWidgets(3));
      expect(requests, hasLength(3));
      account = '1116';
      event('account', id: 8);
      await tick(t);
      expect(find.textContaining('ЛС 1116 ·'), findsNWidgets(3));
      expect(find.textContaining('ЛС 111 ·'), findsNothing);
      expect(requests, hasLength(5));
    },
  );

  testWidgets('Серия обновлений во время запроса объединяется в один повтор', (
    t,
  ) async {
    await start(t);
    await t.enterText(search, 'Север');
    await tick(t);
    final gate = delayed = Completer<void>();
    event('saved_location');
    await tick(t);
    house = 'Север-3';
    for (var i = 0; i < 4; i++) {
      event('saved_location');
      await tick(t);
    }
    expect(requests, hasLength(2));
    gate.complete();
    await tick(t);
    expect(requests, hasLength(3));
    expect(find.text('Север-3'), findsOneWidget);
  });

  testWidgets('Возврат сети повторяет неудавшийся запрос без потери текста', (
    t,
  ) async {
    await start(t);
    network.setOffline(true);
    await t.enterText(search, 'Север');
    await tick(t);
    expect(find.textContaining('Недоступны'), findsOneWidget);
    network.setOffline(false);
    await tick(t);
    expect(find.text('Север-1'), findsOneWidget);
    expect(requests, hasLength(2));
  });

  testWidgets('Сигнал до первого запроса не блокирует переход к дому из сети', (
    t,
  ) async {
    await start(t);
    await t.enterText(search, 'Сев');
    bus.publishForRemoteReaders(
      RealtimeDomainEvent.fromActionMap({
        'entity_type': 'saved_location',
        'entity_id': 42,
        'action_type': 'reload',
      }),
    );
    await t.pump();
    await t.enterText(search, 'Север');
    await tick(t);
    expect(requests, hasLength(1));
    expect(requests.single.queryParameters['q'], 'Север');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(opened, ['Север-1']);
  });
}
