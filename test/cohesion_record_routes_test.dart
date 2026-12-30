import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/management_company_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/activity_providers.dart';
import 'package:teploservice_flutter/providers/chat_providers.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/screens/account_details_screen.dart';
import 'package:teploservice_flutter/screens/accounts_bulk_screen.dart';
import 'package:teploservice_flutter/screens/incident_chat_screen.dart';
import 'package:teploservice_flutter/screens/incident_detail_screen.dart';
import 'package:teploservice_flutter/screens/management_company_detail_screen.dart';
import 'package:teploservice_flutter/screens/pd_extra_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/chat_route_visibility.dart';
import 'package:teploservice_flutter/widgets/house_detail/house_detail_sheet.dart';

import 'offline/fake_adapter.dart';

class _Changes extends NavigatorObserver {
  final removed = <Route<dynamic>>[];
  late Route<dynamic> last;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    last = route;
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    removed.add(route);
  }
}

class _Chat extends IncidentChat {
  @override
  Stream<List<IncidentComment>> build(int id) => Stream.value([]);
}

class _Unread extends UnreadCountsNotifier {
  @override
  Map<int, int> build() => {};
}

class _Reads extends Fake implements ChatReadService {
  final requests = <int>[];
  @override
  Future<void> markAsRead(int id) async {
    requests.add(id);
    await pending?.future;
  }

  Completer<void>? pending;
  @override
  Future<List<UnreadCountItem>> getUnreadCounts() async => [];
}

Widget _company() => ManagementCompanyDetailScreen(
  company: ManagementCompanyResponse(
    id: '42',
    name: 'Учебная УК',
    locationUUIDs: const [],
    createdAt: '2026-01-01',
  ),
);

RealtimeDomainEvent _event(String entity, {int id = 42, bool off = false}) =>
    RealtimeDomainEvent(
      entityType: entity,
      action: off ? RealtimeAction.update : RealtimeAction.delete,
      rawAction: off ? 'update' : 'delete',
      entityData: off ? {'is_off_balance': true} : null,
      entityId: '$id',
      entityIdInt: id,
      receivedAt: DateTime(2026),
    );

class _App {
  final changes = _Changes();
  final bus = RealtimeEventBus();
  final key = GlobalKey<NavigatorState>();
  final reads = _Reads();
  final unread = _Unread();
  final api = FakeAdapter();
  final house = SavedLocationResponse(
    id: 42,
    name: 'Победы, 2',
    latitude: 42,
    longitude: 47,
    createdAt: '2026-01-01',
  );
  NavigatorState get nav => key.currentState!;
  ProviderContainer get container =>
      ProviderScope.containerOf(nav.context, listen: false);

  Future<void> open(WidgetTester tester, {Widget? home}) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1250, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(bus.dispose);
    final dio = fakeDio(api);
    addTearDown(dio.close);
    api.on('GET', '/api/v1/management-companies/42', (_) => const FakeReply(200, {
      'id': '42', 'name': 'Учебная УК', 'created_at': '2026-01-01',
    }));
    for (final path in [
      'gis/details/entrances',
      'gis/details/rooms',
      'gis/details/bases',
      'gis/details/pd/penalties',
      'gis/details/pd/debts',
      'gis/details/pd/energy',
      'gis/details/pd/requisites',
      'incidents/42/attachments',
    ]) {
      api.on('GET', '/api/v1/$path', (_) => const FakeReply(200, []));
    }
    api.on(
      'GET',
      '/api/v1/payment-documents/42',
      (_) => const FakeReply(200, {
        'id': 42,
        'updated_at': '2026-01-02T00:00:00',
        'gis_recalc_reason': 'Дом',
      }),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          realtimeEventBusProvider.overrideWithValue(bus),
          currentOrganizationProvider.overrideWithBuild((_, _) => 1),
          currentOrganizationFunctionProvider.overrideWithBuild(
            (_, _) => OrganizationFunction.uk,
          ),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              isLoaded: true,
              permissions: {
                PermissionKey.managementCompanyRead: true,
                PermissionKey.managementCompanyUpdate: true,
                PermissionKey.incidentRead: true,
                PermissionKey.incidentCommentRead: true,
                PermissionKey.accountRead: true,
                PermissionKey.accountUpdate: true,
              },
            ),
          ),
          mapDataProvider.overrideWithBuild(
            (_, _) => MapDataState(locations: [house]),
          ),
          housePhotosProvider.overrideWith((ref, id) => Stream.value(const [])),
          currentUserIdProvider.overrideWithValue(7),
          usersMapProvider.overrideWithValue(const AsyncData({})),
          usersProvider.overrideWithValue(const AsyncData([])),
          singleIncidentProvider(42).overrideWith(
            (_) => Stream.value(IncidentResponse(id: 42, title: 'Проверка')),
          ),
          incidentActivityFeedProvider(
            42,
          ).overrideWithBuild((_, _) async => []),
          isOfflineProvider.overrideWithValue(false),
          chatFreshnessProvider(42).overrideWith((_) async => null),
          unreadCountsProvider.overrideWith(() => unread),
          chatReadServiceProvider.overrideWithValue(reads),
          incidentChatProvider(42).overrideWith(_Chat.new),
        ],
        child: MaterialApp(
          navigatorKey: key,
          navigatorObservers: [changes, ChatRouteObserver()],
          home: home ?? const Scaffold(body: Text('Журнал')),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void openHouse() {
    unawaited(
      showHouseDetailSheet(
        nav.context,
        initialLocation: house,
        onEditLocation: (_) {},
        onDeleteLocation: (_) {},
        onOpenBoilerIncidents: (_) {},
        onOpenLocationIncidents: (_) {},
      ),
    );
  }
}

void main() {
  for (final (label, entity, page, off) in <(String, String, Widget?, bool)>[
    ('УК', 'management_company', _company(), false),
    ('инцидент', 'incident', const IncidentDetailScreen(incidentId: 42), false),
    (
      'создание ЛС',
      'saved_location',
      const AccountsBulkScreen(locationId: 42),
      false,
    ),
    (
      'ПД',
      'payment_document',
      const PdExtraScreen(documentId: 42, documentTitle: 'ПД'),
      false,
    ),
    ('дом', 'saved_location', null, false),
    ('снятие с баланса', 'saved_location', null, true),
    (
      'ЛС',
      'account',
      const AccountDetailsScreen(accountId: 42, accountTitle: 'ЛС'),
      false,
    ),
  ]) {
    testWidgets('$label · два события закрывают только карточку под формой', (
      tester,
    ) async {
      final app = _App();
      await app.open(tester);
      if (page == null) {
        app.openHouse();
      } else {
        app.nav.push(MaterialPageRoute<void>(builder: (_) => page));
      }
      await tester.pumpAndSettle();
      final detail = app.changes.last;
      app.nav.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: TextField(key: Key('child'))),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('child')), 'Номер 781');
      app.bus.publish(_event(entity, id: 43, off: off));
      await tester.pumpAndSettle();
      expect(detail.isActive, isTrue);
      for (var i = 0; i < 2; i++) {
        app.bus.publish(_event(entity, off: off));
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pumpAndSettle();
      expect(find.text('Номер 781'), findsOneWidget);
      expect(app.changes.removed, [detail]);
      app.nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('Журнал'), findsOneWidget);
    });
  }

  testWidgets('Первая страница остаётся, без действий над удалённой УК', (
    tester,
  ) async {
    final app = _App();
    await app.open(tester, home: _company());
    app.bus.publish(_event('management_company'));
    await tester.pumpAndSettle();
    expect(find.text('Запись недоступна'), findsOneWidget);
    expect(find.byTooltip('Редактировать'), findsNothing);
    expect(app.changes.removed, isEmpty);
  });

  testWidgets('Оставшаяся форма УК не записывает удалённый объект', (
    tester,
  ) async {
    final app = _App();
    await app.open(tester);
    app.nav.push(MaterialPageRoute<void>(builder: (_) => _company()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Редактировать'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'УК Озеро');
    final action = find.widgetWithText(FilledButton, 'Сохранить');
    final save = tester.widget<FilledButton>(action).onPressed!;
    app.bus.publish(_event('management_company'));
    await tester.pumpAndSettle();
    expect(find.text('УК Озеро'), findsOneWidget);
    expect(find.textContaining('Сохранение недоступно'), findsOneWidget);
    expect(tester.widget<FilledButton>(action).onPressed, isNull);
    save();
    await tester.pumpAndSettle();
    expect(find.text('УК Озеро'), findsOneWidget);
    expect(app.api.requests.where((r) => r.method != 'GET'), isEmpty);
  });

  testWidgets('Старое действие формы УК не записывает данные в другой сеанс', (
    tester,
  ) async {
    final app = _App();
    await app.open(tester, home: _company());
    await tester.tap(find.byTooltip('Редактировать'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'УК Озеро');
    final action = find.widgetWithText(FilledButton, 'Сохранить');
    final save = tester.widget<FilledButton>(action).onPressed!;
    await TenantService.setOrganization(2);
    save();
    await tester.pumpAndSettle();
    expect(app.api.requests.where((r) => r.method != 'GET'), isEmpty);
    await TenantService.setOrganization(null);
  });

  testWidgets(
    'Первая страница ПД · нельзя сохранить основание перерасчёта после удаления',
    (tester) async {
      final app = _App();
      await app.open(
        tester,
        home: const PdExtraScreen(documentId: 42, documentTitle: 'ПД'),
      );
      await tester.tap(find.text('Основание перерасчёта ЖКУ'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Показания прибора');
      await tester.pump();
      final save = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Сохранить'),
      );
      expect(save.onPressed, isNotNull);
      app.bus.publish(_event('payment_document'));
      await tester.pumpAndSettle();
      expect(find.text('Показания прибора'), findsOneWidget);
      save.onPressed!();
      await tester.pumpAndSettle();
      expect(app.api.requests.where((r) => r.method != 'GET'), isEmpty);
      app.nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('Запись недоступна'), findsOneWidget);
    },
  );

  testWidgets(
    'Синхронизация во время предыдущего прочтения сохраняет новый счётчик',
    (tester) async {
      final app = _App();
      final pending = app.reads.pending = Completer<void>();
      await app.open(tester, home: const IncidentChatScreen(incidentId: 42));
      app.nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
      await tester.pumpAndSettle();
      app.unread.handleIncomingComment(42);
      await app.unread.fetchAll();
      pending.complete();
      await tester.pumpAndSettle();
      expect(app.container.read(unreadCountsProvider), {42: 1});
      expect(app.reads.requests, [42]);
      app.nav.pop();
      await tester.pumpAndSettle();
      expect(app.container.read(unreadCountsProvider), isEmpty);
      expect(app.reads.requests, [42, 42]);
    },
  );

  testWidgets(
    'Вложенный чат закрывается по видимости и в локальном, и в корневом стеке',
    (tester) async {
      final app = _App();
      final child = GlobalKey<NavigatorState>();
      await app.open(
        tester,
        home: Navigator(
          key: child,
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => const IncidentDetailScreen(incidentId: 42),
          ),
        ),
      );
      final nested = child.currentState!;
      expect(app.unread.isIncidentOpen(42), isTrue);
      nested.push(
        MaterialPageRoute<void>(
          builder: (_) => const IncidentChatScreen(incidentId: 42),
        ),
      );
      await tester.pumpAndSettle();
      expect(app.unread.isIncidentOpen(42), isTrue);
      for (final nav in [app.nav, nested]) {
        final before = app.reads.requests.length;
        nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
        await tester.pumpAndSettle();
        app.unread.handleIncomingComment(42);
        expect(app.container.read(unreadCountsProvider), {42: 1});
        expect(app.reads.requests, hasLength(before));
        nav.pop();
        await tester.pumpAndSettle();
        expect(app.container.read(unreadCountsProvider), isEmpty);
        expect(app.reads.requests, hasLength(before + 1));
      }
      nested.pop();
      await tester.pumpAndSettle();
      expect(app.unread.isIncidentOpen(42), isTrue);
      final before = app.reads.requests.length;
      unawaited(
        showDialog<void>(
          context: nested.context,
          builder: (_) => const AlertDialog(content: Text('Проверка')),
        ),
      );
      // Even before the next layout, the underlying view is already covered.
      app.unread.handleIncomingComment(42);
      await tester.pumpAndSettle();
      expect(app.container.read(unreadCountsProvider), {42: 1});
      expect(app.reads.requests, hasLength(before));
      app.nav.pop();
      await tester.pumpAndSettle();
      expect(app.reads.requests, hasLength(before + 1));
    },
  );

  for (final full in [true, false]) {
    testWidgets(
      'Чат full=$full · сообщение под другим маршрутом остаётся непрочитанным',
      (tester) async {
        final app = _App();
        await app.open(
          tester,
          home: full
              ? const IncidentChatScreen(incidentId: 42)
              : const IncidentDetailScreen(incidentId: 42),
        );
        expect(app.unread.isIncidentOpen(42), isTrue);
        final before = app.reads.requests.length;
        app.nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
        await tester.pumpAndSettle();
        app.unread.handleIncomingComment(42);
        expect(app.container.read(unreadCountsProvider), {42: 1});
        expect(app.reads.requests, hasLength(before));
        app.nav.pop();
        await tester.pumpAndSettle();
        expect(app.container.read(unreadCountsProvider), isEmpty);
        expect(app.reads.requests, hasLength(before + 1));
      },
    );
  }
}
