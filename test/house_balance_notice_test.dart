import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/screens/address_book_screen.dart';
import 'package:teploservice_flutter/screens/off_balance_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/auto_dismiss_scaffold_messenger.dart';
import 'package:teploservice_flutter/widgets/house_detail/house_detail_sheet.dart';

import 'offline/fake_adapter.dart';
import 'support/action_rights.dart';

const _name = 'Учебный архив 89874';
const _message = 'Дом «$_name» снят с баланса и исключён из отчётов и ГИС ЖКХ';
const _read = PermissionKey.savedLocationRead;
const _edit = PermissionKey.savedLocationUpdate;

SavedLocationResponse _house(bool off) => SavedLocationResponse(
  id: 42,
  name: _name,
  latitude: 42,
  longitude: 47,
  createdAt: '2026-01-01',
  isOffBalance: off,
  offBalanceManual: off,
);

class _Locations extends Fake implements LocationService {
  bool off = false;
  final writes = <(int, bool, String?)>[];
  Completer<void>? gate;

  @override
  Future<SavedLocationResponse> setOffBalance(
    int id, {
    required bool isOffBalance,
    String? reason,
  }) async {
    writes.add((id, isOffBalance, reason));
    off = isOffBalance;
    await gate?.future;
    return _house(isOffBalance);
  }

  @override
  Future<List<SavedLocationResponse>> searchHouses({
    int skip = 0,
    int limit = 20,
    String? q,
    bool unassignedOnly = false,
    HouseBuildingKind? houseKind,
    HouseDirectorySort? sort,
  }) async => off || skip > 0 ? [] : [_house(false)];

  @override
  Future<Map<HouseBuildingKind, int>> houseKindCounts({
    int? boilerHouseId,
    bool assignedOnly = false,
    bool unassignedOnly = false,
  }) async => {HouseBuildingKind.unknown: off ? 0 : 1};
}

class _Store extends Fake implements OfflineCacheStore {
  _Store(this.service);
  final _Locations service;
  final checked = <int?>[];
  Completer<dynamic>? pending;
  @override
  Future<dynamic> locationResponse(
    Map<String, String> query, {
    bool count = false,
    int? id,
  }) async {
    checked.add(id);
    return pending?.future ?? _house(service.off).toJson();
  }
}

class _App {
  late final store = _Store(service);

  void reload(int id) {
    bus.publish(
      RealtimeDomainEvent.fromActionMap({
        'entity_type': 'saved_location',
        'action_type': 'reload',
        'entity_id': id,
        'affected_ids': [id],
        'changes': {'point_reload': true},
      }),
    );
  }

  final navKey = GlobalKey<NavigatorState>();
  final notices = GlobalKey<ScaffoldMessengerState>();
  final bus = RealtimeEventBus();
  final service = _Locations();
  final rights = ActionRights({_read, _edit});
  final api = FakeAdapter();
  NavigatorState get nav => navKey.currentState!;
  ProviderContainer get scope =>
      ProviderScope.containerOf(nav.context, listen: false);

  Future<void> start(
    WidgetTester t, {
    bool book = false,
    bool ax = true,
  }) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1250, 900);
    addTearDown(t.view.reset);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(accessibleNavigation: ax);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final dio = fakeDio(api);
    addTearDown(dio.close);
    addTearDown(bus.dispose);
    api.on(
      'GET',
      '/api/v1/locations/off-balance/summary',
      (_) => FakeReply(200, {
        'houses': [if (service.off) _house(true).toJson()],
      }),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          offlineCacheStoreProvider.overrideWithValue(store),
          realtimeEventBusProvider.overrideWithValue(bus),
          currentOrganizationProvider.overrideWithBuild((_, _) => 16),
          currentOrganizationFunctionProvider.overrideWithBuild(
            (_, _) => OrganizationFunction.uk,
          ),
          permissionStateProvider.overrideWith(() => rights),
          isOfflineProvider.overrideWithValue(false),
          locationServiceProvider.overrideWithValue(service),
          mapDataProvider.overrideWithBuild(
            (_, _) => MapDataState(locations: [_house(service.off)]),
          ),
          housePhotosProvider.overrideWith((_, _) => Stream.value(const [])),
          usersMapProvider.overrideWithValue(const AsyncData({})),
          usersProvider.overrideWithValue(const AsyncData([])),
        ],
        child: MaterialApp(
          navigatorKey: navKey,
          builder: (_, child) =>
              AutoDismissScaffoldMessenger(key: notices, child: child!),
          home: book
              ? const AddressBookScreen()
              : const Scaffold(body: Text('Карта')),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester t, {bool book = false}) async {
    if (!book) {
      unawaited(
        showHouseDetailSheet(
          t.element(find.text('Карта')),
          initialLocation: _house(service.off),
          onEditLocation: (_) {},
          onDeleteLocation: (_) {},
          onOpenBoilerIncidents: (_) {},
          onOpenLocationIncidents: (_) {},
        ),
      );
      await t.pumpAndSettle();
    }
    await t.tap(find.byTooltip(book ? 'Действия с домом' : 'Действия'));
    await t.pumpAndSettle();
    await t.tap(
      find
          .text(service.off ? 'Вернуть на баланс' : 'Снять с баланса')
          .hitTestable(),
    );
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  }

  Future<void> accept(WidgetTester t) async {
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    if (service.gate == null) {
      await t.pumpAndSettle();
    } else {
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
    }
  }

  void update({
    bool off = false,
    int id = 42,
    int org = 16,
    String action = 'update',
  }) {
    if (org == 16 && id == 42) service.off = off;
    bus.publish(
      RealtimeDomainEvent.fromActionMap({
        'entity_type': 'saved_location',
        'entity_id': id,
        'action_type': action,
        'organization_id': org,
        'entity_data': {..._house(off).toJson(), 'id': id},
      }),
    );
  }
}

void main() {
  for (final remote in [true, false]) {
    testWidgets(
      'Архив AX. Срок и отмена возврата дома, удалённое изменение=$remote',
      (t) async {
        final app = _App();
        app.service.off = true;
        await app.start(t);
        unawaited(
          app.nav.push<void>(
            MaterialPageRoute(builder: (_) => const OffBalanceScreen()),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Вернуть на баланс'));
        await t.pumpAndSettle();
        await app.accept(t);
        const restored = 'Дом «$_name» возвращён на баланс';
        expect(find.text(restored), findsOneWidget);
        app.update(id: 43, off: true);
        await t.pumpAndSettle();
        expect(find.text(restored), findsOneWidget);
        if (remote) {
          app.update(off: true);
          await t.pumpAndSettle();
          await t.pump(const Duration(seconds: 1));
        } else {
          await t.pump(const Duration(seconds: 11));
        }
        await t.pumpAndSettle();
        expect(find.text(restored), findsNothing);
        expect(app.service.writes, [(42, false, null)]);
      },
    );
  }
  for (final book in [false, true]) {
    final screen = book ? 'адресная книга' : 'карточка';
    testWidgets('AX, $screen. Возврат на другом клиенте отменяет сообщение', (
      t,
    ) async {
      final app = _App();
      await app.start(t, book: book);
      await app.confirm(t, book: book);
      await app.accept(t);
      expect(app.service.writes, [(42, true, null)]);
      expect(find.text(_message), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      expect(find.text(_message), findsOneWidget);
      app.update();
      await t.pumpAndSettle();
      final stale = find.text(_message).evaluate().length;
      app.nav.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Настройки')),
        ),
      );
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 101));
      await t.pumpAndSettle();
      expect(find.text('Настройки'), findsOneWidget);
      expect(find.text(_message), findsNothing);
      expect(stale, 0);
      app.nav.pop();
      await t.pumpAndSettle();
      expect(find.text(_message), findsNothing);
      if (book) expect(find.text(_name), findsOneWidget);
      expect(app.service.writes, hasLength(1));
    });
  }
  testWidgets(
    'AX. Своё подтверждение, другой дом и чужая организация сохраняют Открыть',
    (t) async {
      final app = _App();
      await app.start(t);
      await app.confirm(t);
      await app.accept(t);
      app.update(off: true);
      app.update(id: 91);
      app.update(org: 344);
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 12));
      expect(find.text(_message), findsOneWidget);
      expect(
        find.byTooltip('Закрыть уведомление').hitTestable(),
        findsOneWidget,
      );
      final node = find.semantics.byLabel(_message).evaluate().single;
      expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
      await t.tap(find.text('Открыть'));
      await t.pumpAndSettle();
      expect(find.byType(OffBalanceScreen), findsOneWidget);
      expect(find.text(_message), findsNothing);
      expect(
        app.api.calls.where((v) => v.endsWith('/off-balance/summary')),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'AX. Переход на другую страницу не переносит подтверждение дома',
    (t) async {
      final app = _App();
      await app.start(t);
      await app.confirm(t);
      await app.accept(t);
      app.nav.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Отчёты')),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Отчёты'), findsOneWidget);
      expect(find.text(_message), findsNothing);
      app.nav.pop();
      await t.pumpAndSettle();
      expect(find.text(_message), findsNothing);
    },
  );

  testWidgets('AX. Убирается только ожидающее подтверждение конкретного дома', (
    t,
  ) async {
    final app = _App();
    await app.start(t);
    final pending = app.notices.currentState!.showSnackBar(
      SnackBar(
        content: const Text('Документ не отправлен'),
        action: SnackBarAction(label: 'Повторить', onPressed: () {}),
      ),
    );
    await t.pumpAndSettle();
    await app.confirm(t);
    await app.accept(t);
    expect(find.text(_message), findsNothing);
    app.update();
    await t.pump(const Duration(seconds: 101));
    await t.pumpAndSettle();
    expect(find.text('Повторить'), findsOneWidget);
    await t.tap(find.text('Повторить'));
    await t.pumpAndSettle();
    expect(await pending.closed, SnackBarClosedReason.action);
    expect(find.text(_message), findsNothing);
  });

  for (final mode in ['cancel', 'revoke', 'switch', 'during request']) {
    testWidgets('Карточка. Проверки доступа и отмены, $mode', (t) async {
      final app = _App();
      await app.start(t);
      await app.confirm(t);
      if (mode == 'cancel') {
        await t.tap(find.text('Отмена'));
        await t.pumpAndSettle();
      } else {
        if (mode == 'revoke') app.rights.change({_read});
        if (mode == 'switch') {
          app.scope.read(currentOrganizationProvider.notifier).set(2);
        }
        if (mode == 'during request') app.service.gate = Completer<void>();
        await app.accept(t);
        if (mode == 'during request') {
          app.rights.change({});
          app.service.gate!.complete();
        }
      }
      await t.pumpAndSettle();
      expect(app.service.writes.length, mode == 'during request' ? 1 : 0);
      expect(find.text(_message), findsNothing);
      expect(find.byType(OffBalanceScreen), findsNothing);
    });
  }

  for (final mode in ['timeout', 'read revoked', 'session', 'deleted']) {
    testWidgets('AX. Закрытие персонального подтверждения, $mode', (t) async {
      final app = _App();
      await app.start(t);
      await app.confirm(t);
      await app.accept(t);
      final previous = t
          .widget<SnackBarAction>(find.byType(SnackBarAction))
          .onPressed;
      if (mode == 'timeout') await t.pump(const Duration(seconds: 32));
      if (mode == 'read revoked') app.rights.change({_edit});
      if (mode == 'session') {
        app.scope.read(currentOrganizationProvider.notifier).set(2);
      }
      if (mode == 'deleted') app.update(action: 'delete');
      await t.pumpAndSettle();
      previous();
      await t.pumpAndSettle();
      expect(find.text(_message), findsNothing);
      expect(find.byType(OffBalanceScreen), findsNothing);
    });
  }
  testWidgets('AX. Событие v3 читает только указанную строку после записи', (
    t,
  ) async {
    final app = _App();
    await app.start(t);
    await app.confirm(t);
    await app.accept(t);
    app.reload(71);
    await t.pumpAndSettle();
    expect(app.store.checked, isEmpty);
    app.reload(42);
    await t.pumpAndSettle();
    expect(app.store.checked, [42]);
    expect(find.text(_message), findsOneWidget);
    app.service.off = false;
    app.reload(42);
    await t.pumpAndSettle();
    expect(app.store.checked, [42, 42]);
    expect(find.text(_message), findsNothing);
    app.reload(42);
    await t.pumpAndSettle();
    expect(app.store.checked, [42, 42]);
    expect(app.service.writes, hasLength(1));
    expect(app.api.calls.where((v) => v.contains('/locations/')), isEmpty);
  });

  testWidgets(
    'AX. Медленная проверка не заменяет более новое подтверждение и не закрывает соседнюю ошибку',
    (t) async {
      final app = _App();
      await app.start(t);
      await app.confirm(t);
      await app.accept(t);
      final late = app.store.pending = Completer<dynamic>();
      app.reload(42);
      await t.pumpAndSettle();
      app.update(off: true);
      await t.pumpAndSettle();
      late.complete(_house(false).toJson());
      await t.pumpAndSettle();
      expect(find.text(_message), findsOneWidget);
      await t.tap(find.byTooltip('Закрыть уведомление'));
      await t.pumpAndSettle();
      app.notices.currentState!.showSnackBar(
        SnackBar(
          content: const Text('Проверьте документ'),
          action: SnackBarAction(label: 'Исправить', onPressed: () {}),
        ),
      );
      await t.pumpAndSettle();
      app.update();
      await t.pump(const Duration(seconds: 100));
      await t.pumpAndSettle();
      expect(find.text('Исправить'), findsOneWidget);
    },
  );

  testWidgets('AX. Время чтения кнопки начинается после показа из очереди', (
    t,
  ) async {
    final app = _App();
    await app.start(t);
    final pending = app.notices.currentState!.showSnackBar(
      SnackBar(
        content: const Text('Ошибка записи'),
        action: SnackBarAction(label: 'Повторить', onPressed: () {}),
      ),
    );
    await t.pumpAndSettle();
    await app.confirm(t);
    await app.accept(t);
    await t.pump(const Duration(seconds: 45));
    await t.pumpAndSettle();
    expect(find.text('Повторить'), findsOneWidget);
    pending.close();
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 15));
    expect(find.text(_message), findsOneWidget);
    await t.pump(const Duration(seconds: 16));
    await t.pumpAndSettle();
    expect(find.text(_message), findsNothing);
  });

  testWidgets('Без AX срок действия остаётся штатным', (t) async {
    final app = _App();
    await app.start(t, ax: false);
    await app.confirm(t);
    await app.accept(t);
    await t.pump(const Duration(seconds: 4));
    expect(find.text('Открыть'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(find.text(_message), findsNothing);
  });

  testWidgets('AX. Вернуть с баланса и повторно снять на другом клиенте', (
    t,
  ) async {
    final app = _App();
    app.service.off = true;
    await app.start(t);
    await app.confirm(t);
    await app.accept(t);
    expect(app.service.writes, [(42, false, null)]);
    const restored = 'Дом «$_name» возвращён на баланс';
    expect(find.text(restored), findsOneWidget);
    expect(find.text('Открыть'), findsNothing);
    app.update(off: true);
    await t.pumpAndSettle();
    expect(find.text(restored), findsNothing);
  });

  testWidgets('Адресная книга. Отмена, отзыв права и отсутствие отправки', (
    t,
  ) async {
    final app = _App();
    await app.start(t, book: true);
    await app.confirm(t, book: true);
    await t.tap(find.text('Отмена'));
    await t.pumpAndSettle();
    expect(app.service.writes, isEmpty);
    await app.confirm(t, book: true);
    app.rights.change({_read});
    await app.accept(t);
    expect(app.service.writes, isEmpty);
    expect(find.text(_message), findsNothing);
  });

  testWidgets(
    'Адресная книга. Задержавшийся ответ не убирает уже возвращённый дом',
    (t) async {
      final app = _App();
      app.service.gate = Completer<void>();
      await app.start(t, book: true);
      await app.confirm(t, book: true);
      await app.accept(t);
      app.update();
      await t.pumpAndSettle();
      app.service.gate!.complete();
      await t.pumpAndSettle();
      expect(find.text(_name), findsOneWidget);
      expect(find.text(_message), findsNothing);
      expect(app.service.writes, hasLength(1));
    },
  );
  for (final reversed in [false, true]) {
    testWidgets('Карточка. Изменение до ответа о снятии, возврат=$reversed', (
      t,
    ) async {
      final app = _App();
      app.service.gate = Completer<void>();
      await app.start(t);
      await app.confirm(t);
      await t.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        '  Учебная причина  ',
      );
      await app.accept(t);
      app.update(off: true);
      if (reversed) app.update();
      await t.pump();
      app.service.gate!.complete();
      await t.pumpAndSettle();
      expect(app.service.writes, [(42, true, 'Учебная причина')]);
      expect(find.text(_message), reversed ? findsNothing : findsOneWidget);
      expect(find.text('Дом перенесён в «Снятые с баланса»'), findsNothing);
      expect(find.text('Открыть'), reversed ? findsNothing : findsOneWidget);
      await t.pump(const Duration(seconds: 32));
      await t.pumpAndSettle();
      expect(find.text(_message), findsNothing);
    });
  }

  testWidgets('AX. Сбой отправки не показывает успех и остаётся доступен', (
    t,
  ) async {
    final app = _App();
    app.service.gate = Completer<void>();
    await app.start(t, book: true);
    await app.confirm(t, book: true);
    await t.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '  Для проверки  ',
    );
    await app.accept(t);
    app.service.gate!.completeError(Exception('Сохранение недоступно'));
    await t.pumpAndSettle();
    expect(find.text(_message), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
    app.reload(42);
    await t.pumpAndSettle();
    expect(app.store.checked, isEmpty);
    expect(app.service.writes, [(42, true, 'Для проверки')]);
    expect(find.byType(SnackBar), findsOneWidget);
  });
  testWidgets(
    'AX. Ожидание чужого действия не переносит уведомление на другую страницу',
    (t) async {
      final app = _App();
      await app.start(t);
      final first = app.notices.currentState!.showSnackBar(
        SnackBar(
          content: const Text('Документ не отправлен'),
          action: SnackBarAction(label: 'Повторить', onPressed: () {}),
        ),
      );
      await t.pumpAndSettle();
      await app.confirm(t);
      await app.accept(t);
      app.nav.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Профиль')),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Повторить'), findsOneWidget);
      first.close();
      await t.pumpAndSettle();
      expect(find.text('Профиль'), findsOneWidget);
      expect(find.text(_message), findsNothing);
      expect(find.text('Открыть'), findsNothing);
    },
  );
}
