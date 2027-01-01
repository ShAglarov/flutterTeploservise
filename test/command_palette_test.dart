import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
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
import 'package:teploservice_flutter/screens/account_details_screen.dart';
import 'package:teploservice_flutter/screens/command_palette.dart';
import 'package:teploservice_flutter/screens/settings_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/offline_resolver_domains.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/operator_shortcuts.dart';

import 'support/account_premises.dart';

class _Permissions extends PermissionStateNotifier {
  _Permissions(this.keys);
  final Set<String> keys;
  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    permissions: {for (final key in keys) key: true},
  );
  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

class _Map extends MapData {
  @override
  MapDataState build() => MapDataState(
    locations: [
      SavedLocationResponse(
        id: 28,
        name: 'Ленина, 28',
        latitude: 0,
        longitude: 0,
        createdAt: '',
      ),
    ],
    boilerHouses: [
      BoilerHouseResponse(
        id: 7,
        address: 'Тепловая 5',
        latitude: 0,
        longitude: 0,
        createdAt: '',
      ),
    ],
    incidents: [
      IncidentResponse(
        id: 321,
        title: 'Порыв',
        boilerHouseId: 7,
        gisTopic: 'Водоотведение',
        gisSummary: 'Повреждение трубы',
        gisText: 'Подтоплен цокольный этаж',
      ),
    ],
  );
}

class _Theme extends ThemeController {
  @override
  ThemePreference build() => ThemePreference.dark;
}

class _AdvanceSearch extends Fake implements AdvanceApi {
  int calls = 0;
  final queries = <String>[];

  @override
  Future<dynamic> post(String path, Map<String, dynamic> data) async {
    expect(path, '/assist/query');
    expect(data['mode'], 'search');
    expect(data['limit'], 6);
    queries.add(data['text'] as String);
    if (++calls > 1) throw const AdvanceException('Нет доступа', statusCode: 403);
    return {
      'organization_id': 17,
      'items': [
        {'purchase_id': 23, 'title': 'Учебная покупка 23', 'hint': 'На проверке'},
      ],
    };
  }
}

class _Fixture {
  final opened = <String>[];
  bool showNetworkAction = false;
  bool editing = false;
  Map<String, dynamic> accountFields = {};
  PremisesApi? premises;
  final requests = <RequestOptions>[];
  final old = Completer<void>();
  late final _Permissions permissions;
  final search = find.byKey(const Key('operator_search'));

  Future<void> start(
    WidgetTester tester,
    Set<String> keys, {
    OrganizationFunction function = OrganizationFunction.both,
    _AdvanceSearch? advances,
    RealtimeEventBus? events,
  }) async {
    permissions = _Permissions(keys);
    final dio = Dio();
    addTearDown(dio.close);
    premises?.attach(dio);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          requests.add(options);
          final query =
              options.queryParameters['search'] ?? options.queryParameters['q'];
          if (query == 'old') await old.future;
          final data = switch (options.path) {
            '/accounts/' => [
              {'id': 42, 'account_number': query, 'fio': 'Оператор', ...accountFields},
            ],
            '/meters/' => {
              'items': [
                {'id': 11, 'serial_number': 'A-$query'},
              ],
            },
            _ => [],
          };
          handler.resolve(
            Response(requestOptions: options, data: data, statusCode: 200),
          );
        },
      ),
    );
    late VoidCallback open;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          if (events != null) realtimeEventBusProvider.overrideWithValue(events),
          if (advances != null) ...[
            advanceApiProvider.overrideWithValue(advances),
            currentOrganizationProvider.overrideWithBuild((_, _) => 17),
          ],
          if (premises != null) isOfflineProvider.overrideWithValue(false),
          permissionStateProvider.overrideWith(() => permissions),
          currentOrganizationFunctionProvider.overrideWithBuild((_, _) => function),
          mapDataProvider.overrideWith(_Map.new),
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
          routes: {
            '/finance/annual': (_) => const Scaffold(body: Text('Форма баланса')),
          },
          builder: (_, child) =>
              OperatorShortcuts(openPalette: () => open(), child: child!),
          home: Consumer(
            builder: (context, ref, _) {
              open = () => showOperatorPalette(
                context,
                ref,
                onHouse: (h) => opened.add('house ${h.id}'),
                onBoiler: (b) {
                  opened.add('boiler ${b.id}');
                  if (!showNetworkAction) return;
                  showModalBottomSheet<void>(
                    context: context,
                    builder: (sheet) => TextButton(
                      onPressed: () {
                        Navigator.pop(sheet);
                        if (canUseMapFromPalette(context, editing: editing)) {
                          opened.add('network ${b.id}');
                        }
                      },
                      child: const Text('Показать сеть на карте'),
                    ),
                  );
                },
                onFocusSegment: (_) {},
              );
              return Scaffold(
                body: Column(
                  children: [
                    const TextField(key: Key('draft')),
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const Scaffold(
                            body: Column(
                              children: [
                                Text('Следующий экран'),
                                TextField(key: Key('editor')),
                              ],
                            ),
                          ),
                        ),
                      ),
                      child: const Text('Дальше'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> keyboard(WidgetTester tester, {bool mac = false}) async {
    final modifier = mac
        ? LogicalKeyboardKey.metaLeft
        : LogicalKeyboardKey.controlLeft;
    await tester.sendKeyDownEvent(modifier);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(modifier);
    await tester.pumpAndSettle();
    expect(search, findsOneWidget);
  }

  Future<void> enter(WidgetTester tester, String query) async {
    await tester.enterText(search, query);
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump(const Duration(milliseconds: 40));
  }

  Future<void> chooseNetwork(WidgetTester tester) async {
    showNetworkAction = true;
    await keyboard(tester);
    await enter(tester, 'Тепловая');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(find.text('Показать сеть на карте'));
    await tester.pumpAndSettle();
  }
}

void main() {
  late _Fixture f;
  setUp(() => f = _Fixture());

  testWidgets('Быстрый поиск открывает годовой баланс и учитывает отзыв прав', (
    tester,
  ) async {
    await f.start(tester, {PermissionKey.financeRead});
    await f.keyboard(tester);
    await f.enter(tester, 'годовой баланс');
    expect(find.text('Годовая бухгалтерская отчётность'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Форма баланса'), findsOneWidget);
    expect(f.requests, isEmpty);
    f.permissions.revoke();
    await tester.pumpAndSettle();
    await f.keyboard(tester);
    await f.enter(tester, 'годовой баланс');
    expect(find.text('Годовая бухгалтерская отчётность'), findsNothing);
    expect(f.requests, isEmpty);
  });

  testWidgets('При отказе сервера быстрый поиск убирает покупку ещё до обновления прав', (tester) async {
    final api = _AdvanceSearch();
    final bus = RealtimeEventBus();
    addTearDown(bus.dispose);
    await f.start(tester, {PermissionKey.advanceRead}, advances: api, events: bus);
    await f.keyboard(tester);
    await f.enter(tester, 'Учебная покупка');
    expect(find.text('Учебная покупка 23'), findsOneWidget);
    bus.publish(RealtimeDomainEvent.fromActionMap({
      'entity_type': 'system',
      'action_type': 'reload',
    }));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(api.calls, 2);
    expect(find.text('Учебная покупка 23'), findsNothing);
    expect(find.text('Учебная покупка'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(f.search, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Палитра не отправляет номер ЛС в подотчёт даже при обновлении', (
    tester,
  ) async {
    final api = _AdvanceSearch();
    final bus = RealtimeEventBus();
    addTearDown(bus.dispose);
    await f.start(
      tester,
      {PermissionKey.advanceRead, PermissionKey.accountRead},
      advances: api,
      events: bus,
    );
    await f.keyboard(tester);
    await f.enter(tester, '7736280');
    expect(f.requests.single.path, '/accounts/');
    expect(f.requests.single.queryParameters['search'], '7736280');
    expect(api.queries, isEmpty);
    expect(find.text('ЛС 7736280 · Касса'), findsOneWidget);
    bus.publish(RealtimeDomainEvent.fromActionMap({
      'entity_type': 'system',
      'action_type': 'reload',
    }));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(f.requests.where((r) => r.path == '/accounts/'), hasLength(2));
    expect(api.queries, isEmpty);
    for (final query in ['ЛС 7736280', '773-62-80', '7 (736) 280']) {
      await f.enter(tester, query);
      expect(f.requests.last.queryParameters['search'], query);
      expect(api.queries, isEmpty, reason: query);
    }
    await f.enter(tester, 'Лампочки');
    expect(api.queries, ['лампочки']);
    expect(find.text('Учебная покупка 23'), findsOneWidget);
    await f.enter(tester, '7736280');
    expect(find.text('Учебная покупка 23'), findsNothing);
    expect(api.calls, 1);
  });

  for (final number in ['23', '000125', '№ 2026-000125', 'ЗП-2026-000125']) {
    testWidgets('Палитра ищет заявку подотчёта по номеру $number', (
      tester,
    ) async {
      final api = _AdvanceSearch();
      await f.start(tester, {PermissionKey.advanceRead}, advances: api);
      await f.keyboard(tester);
      await f.enter(tester, number);
      expect(api.queries, [number.toLowerCase()]);
      expect(find.text('Учебная покупка 23'), findsOneWidget);
      expect(f.requests, isEmpty);
    });
  }

  testWidgets('Палитра не меняет скрытую карту и сохраняет форму', (
    tester,
  ) async {
    await f.start(tester, {PermissionKey.boilerHouseRead});
    await tester.tap(find.text('Дальше'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('editor')), 'Черновик');
    await f.chooseNetwork(tester);
    expect(f.opened, ['boiler 7']);
    expect(find.textContaining('Вернитесь на карту'), findsOneWidget);
    expect(find.text('Черновик'), findsOneWidget);
  });

  testWidgets('На открытой карте действие доступно после закрытия шторки', (
    tester,
  ) async {
    await f.start(tester, {PermissionKey.boilerHouseRead});
    await f.chooseNetwork(tester);
    expect(f.opened, ['boiler 7', 'network 7']);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Палитра не сбрасывает открытый редактор карты', (tester) async {
    await f.start(tester, {PermissionKey.boilerHouseRead});
    f.editing = true;
    await f.chooseNetwork(tester);
    expect(f.opened, ['boiler 7']);
    expect(find.textContaining('завершите редактирование'), findsOneWidget);
  });

  testWidgets(
    'Палитра поверх другого экрана, навигация и возврат без потери текста',
    (tester) async {
      await f.start(tester, {});
      await tester.enterText(find.byKey(const Key('draft')), '25/12');
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pumpAndSettle();
      expect(f.search, findsNothing);
      await f.keyboard(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Дальше'));
      await tester.pumpAndSettle();
      await f.keyboard(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Следующий экран'), findsOneWidget);
      await f.keyboard(tester, mac: true);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(SettingsScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.text('Следующий экран'), findsOneWidget);
      Navigator.of(tester.element(find.text('Следующий экран'))).pop();
      await tester.pumpAndSettle();
      expect(find.text('25/12'), findsOneWidget);
    },
  );

  testWidgets(
    'Команда открывает раздел, служебные действия только подсвечивает',
    (tester) async {
      await f.start(tester, {PermissionKey.accountRead});
      await f.keyboard(tester);
      await f.enter(tester, 'код запроса');
      expect(find.text('Журнал действий'), findsNothing);
      await f.enter(tester, 'готовность месяца');
      expect(find.text('Начисления'), findsOneWidget);
      await f.enter(tester, 'массовая печать');
      expect(find.text('Квитанции'), findsOneWidget);
      await f.enter(tester, 'синхронизация');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(
        tester
            .widgetList<ListTile>(find.byType(ListTile))
            .elementAt(1)
            .selected,
        isTrue,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await f.keyboard(tester);
      await f.enter(tester, 'Распределить долг по месяцам');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SettingsScreen>(find.byType(SettingsScreen))
            .standaloneCategoryId,
        'billing',
      );
      // С account.read палитра параллельно ищет ЛС. Служебных запросов нет.
      expect(
        f.requests.map((r) => (r.method, r.path, r.queryParameters['search'])),
        [
          for (final query in [
            'код запроса',
            'готовность месяца',
            'массовая печать',
            'синхронизация',
            'Распределить долг по месяцам',
          ])
            ('GET', '/accounts/', query),
        ],
      );
    },
  );

  testWidgets('Без чтения ЛС палитра скрывает начисления и квитанции', (
    tester,
  ) async {
    await f.start(tester, {});
    await f.keyboard(tester);
    await f.enter(tester, 'готовность месяца');
    expect(find.text('Начисления'), findsNothing);
    await f.enter(tester, 'массовая печать');
    expect(find.text('Квитанции'), findsNothing);
    expect(f.search, findsOneWidget);
    expect(f.requests, isEmpty);
  });

  testWidgets('В УК инцидент без дома доступен по номеру только с правом чтения', (
    tester,
  ) async {
    await f.start(tester, {PermissionKey.incidentRead}, function: OrganizationFunction.uk);
    await f.keyboard(tester);
    for (final query in ['321', 'водоотведение', 'повреждение', 'цокольный']) {
      await f.enter(tester, query);
      expect(find.text('№321 · Порыв'), findsOneWidget, reason: query);
    }
    f.permissions.revoke();
    await tester.pumpAndSettle();
    await f.keyboard(tester);
    await f.enter(tester, '321');
    expect(find.text('№321 · Порыв'), findsNothing);
    expect(f.requests, isEmpty);
  });

  testWidgets('Локальные объекты карты и журнала без сети, ↑↓ и Enter', (
    tester,
  ) async {
    await f.start(tester, {
      PermissionKey.savedLocationRead,
      PermissionKey.actionLogRead,
      PermissionKey.boilerHouseRead,
      PermissionKey.incidentRead,
    });
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pumpAndSettle();
    await f.enter(tester, 'код запроса');
    expect(find.text('Журнал действий'), findsOneWidget);
    await f.enter(tester, '321');
    expect(find.text('№321 · Порыв'), findsOneWidget);
    await f.enter(tester, 'Тепловая');
    expect(find.text('Котельная №7'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(f.opened, ['boiler 7']);
    await f.keyboard(tester);
    await f.enter(tester, 'ленина');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(f.opened, ['boiler 7', 'house 28']);
    expect(f.requests, isEmpty);
  });

  testWidgets('Касса доступна в поиске только после получения серверного ID ЛС', (tester) async {
    f.accountFields = {'id': -42};
    await f.start(tester, {PermissionKey.accountRead});
    await f.keyboard(tester);
    await f.enter(tester, '007');
    expect(find.text('ЛС 007 · Касса'), findsNothing);
    expect(find.text('ЛС 007 · Карточка'), findsNothing);
    await tester.tap(find.text('ЛС 007 · Ожидает синхронизации'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Касса станет доступна'), findsOneWidget);
    expect(f.requests.map((request) => request.path), ['/accounts/']);
    f.accountFields = {'id': 42};
    await f.keyboard(tester);
    await f.enter(tester, '007');
    expect(find.text('ЛС 007 · Касса'), findsOneWidget);
  });

  testWidgets('ЛС и ПУ, отмена старого поиска и отзыв прав', (tester) async {
    await f.start(tester, {PermissionKey.accountRead, PermissionKey.meterRead});
    await f.keyboard(tester);
    await f.enter(tester, 'old');
    await f.enter(tester, '007');
    f.old.complete();
    await tester.pumpAndSettle();
    expect(f.requests, hasLength(4));
    expect(f.requests.every((r) => r.queryParameters['limit'] == 6), isTrue);
    expect(find.text('ЛС 007 · Касса'), findsOneWidget);
    expect(find.text('ЛС 007 · Карточка'), findsOneWidget);
    expect(find.text('ЛС 007 · Досье 360°'), findsOneWidget);
    expect(find.text('ПУ № A-007'), findsOneWidget);
    expect(find.textContaining('old'), findsNothing);
    f.permissions.revoke();
    await tester.pumpAndSettle();
    expect(f.search, findsNothing);
    await f.keyboard(tester);
    await f.enter(tester, '321');
    expect(f.requests, hasLength(4));
    expect(find.textContaining('Порыв'), findsNothing);
    expect(find.textContaining('Оператор'), findsNothing);
  });

  for (final type in premisesGroups.keys) {
    testWidgets('Палитра передаёт gis_premises_type из локального ЛС · $type', (t) async {
      final api = f.premises = PremisesApi(type);
      final row = await t.runAsync(() async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        try {
          final store = OfflineCacheStore(db);
          await store.putRecords(OfflineCollections.account, [
            OfflineRecord('42', api.account),
          ]);
          final rows = await OfflineResolverDomains.accountsInScope(
            store,
            {'search': '007', 'limit': '6'},
            page: true,
          );
          return rows.single;
        } finally {
          await db.close();
        }
      });
      f.accountFields = row!;
      expect(f.accountFields.containsKey('premises_type'), isFalse);
      await f.start(t, {PermissionKey.accountRead, PermissionKey.savedLocationUpdate});
      await f.keyboard(t);
      await f.enter(t, '007');
      await tapPremises(t, find.text('ЛС 007 · Карточка'));
      final card = t.widget<AccountDetailsScreen>(find.byType(AccountDetailsScreen));
      expect(card.premisesType, type);
      await api.checkGroup(t, reads: 0);
    });
  }

  testWidgets('Палитра сохраняет старое поле premises_type', (t) async {
    f.accountFields = {'premises_type': 'Нежилое помещение'};
    await f.start(t, {PermissionKey.accountRead});
    await f.keyboard(t);
    await f.enter(t, '007');
    await tapPremises(t, find.text('ЛС 007 · Карточка'));
    expect(find.text('Назначение нежилого помещения'), findsOneWidget);
  });
}
