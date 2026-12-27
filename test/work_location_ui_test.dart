import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/providers/work_location_requests.dart';
import 'package:teploservice_flutter/screens/work_location_settings.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/services/work_location_service.dart';
import 'package:teploservice_flutter/widgets/work_location_result.dart';

APIUserResponse _employee(int id, {UserRole role = UserRole.operatorUser}) =>
    APIUserResponse(
      id: id,
      username: 'test$id',
      email: 'test$id@example.com',
      role: role,
      organizationId: 7,
      createdAt: '2025-01-01T00:00:00Z',
      // Старый ответ общего API с GPS не даёт права показывать точку.
      lastLatitude: 70,
      lastLongitude: 80,
    );

class _Users extends UsersNotifier {
  @override
  UsersState build() =>
      UsersState(users: [_employee(1), _employee(2)], isLoading: false);
  void removeTarget() => state = UsersState(users: [_employee(1)]);
}

class _Identity extends OfflineIdentityNotifier {
  @override
  OfflineIdentity build() => (user: 1, org: 7, folder: '7_1', suffix: '_7_1');
}

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {'user.read': true, 'user.update': true},
  );
  void revoke() => state = const PermissionSnapshot(isLoaded: true);
}

WorkLocationPoint _point(Duration ttl) => WorkLocationPoint(
  latitude: 10,
  longitude: 20,
  accuracy: 3,
  timestamp: DateTime.now(),
  expiresAt: DateTime.now().add(ttl),
  requestId: 'response',
);

class _Service extends WorkLocationService {
  _Service()
    : super(
        () => throw StateError('No network'),
        () async => 'test',
        () => OfflineIdentityNotifier.guest,
      );

  int requests = 0;
  bool active = true;
  int checks = 0;
  int prompts = 0;
  int loads = 0;
  WorkLocationPolicy configured = const WorkLocationPolicy();
  WorkLocationPolicy? saved;
  int? savedUser;
  Future<WorkLocationPoint> Function() next = () async =>
      _point(const Duration(minutes: 2));

  @override
  Future<WorkLocationPoint> request(int userId) {
    requests++;
    return next();
  }

  @override
  Future<bool> pointActive(int userId, String requestId) async {
    checks++;
    return active;
  }

  @override
  Future<WorkLocationPolicy> policy(int userId) async {
    loads++;
    return configured;
  }

  @override
  Future<WorkLocationPolicy> savePolicy(
    int userId,
    WorkLocationPolicy policy,
  ) async {
    savedUser = userId;
    saved = policy;
    return policy;
  }

  @override
  Future<WorkLocationState> status() async => WorkLocationState(
    enabled: true,
    permissionGranted: prompts > 0,
    backgroundAllowed: prompts > 0,
    lastRequestedBy: 'Диспетчер',
    lastRequestedAt: DateTime(2026, 1, 23, 8, 30),
  );

  @override
  Future<WorkLocationState> requestPermission() {
    prompts++;
    return status();
  }
}

Future<ProviderContainer> _scope(
  _Service service, {
  UserRole role = UserRole.admin,
}) async {
  final scope = ProviderContainer(
    overrides: [
      workLocationServiceProvider.overrideWithValue(service),
      usersWithPresenceProvider.overrideWith(_Users.new),
      currentUserProvider.overrideWith((_) async => _employee(1, role: role)),
      permissionStateProvider.overrideWith(_Rights.new),
      offlineIdentityProvider.overrideWith(_Identity.new),
      isOfflineProvider.overrideWithValue(false),
    ],
  );
  addTearDown(scope.dispose);
  await scope.read(currentUserProvider.future);
  return scope;
}

Future<void> _show(
  WidgetTester tester,
  ProviderContainer scope,
  Widget page,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: scope,
      child: MaterialApp(
        home: const Scaffold(),
        routes: {'/test': (_) => page},
        initialRoute: '/test',
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test(
    'Просмотр по роли, настройка только у администратора с правом изменения',
    () async {
      for (final role in UserRole.values) {
        final scope = await _scope(_Service(), role: role);
        final viewer = [
          UserRole.admin,
          UserRole.manager,
          UserRole.dispatcher,
        ].contains(role);
        expect(scope.read(workLocationViewerProvider), viewer ? 1 : null);
        expect(
          scope.read(workLocationManagerProvider),
          role == UserRole.admin ? 1 : null,
        );
        (scope.read(permissionStateProvider.notifier) as _Rights).revoke();
        expect(scope.read(workLocationViewerProvider), isNull);
        expect(scope.read(workLocationManagerProvider), isNull);
      }
    },
  );

  test('Личные запросы, чужой профиль и повтор в ожидании исключены', () async {
    final service = _Service();
    final pending = Completer<WorkLocationPoint>();
    service.next = () => pending.future;
    final scope = await _scope(service);
    final requests = scope.read(workLocationRequestsProvider.notifier);
    await requests.request(1);
    await requests.request(42);
    expect(service.requests, 0);
    final sent = requests.request(2);
    await requests.request(2);
    expect(service.requests, 1);
    expect(scope.read(workLocationRequestsProvider)[2]?.waiting, isTrue);
    scope.read(offlineIdentityProvider.notifier).clear();
    pending.complete(_point(const Duration(minutes: 1)));
    await sent;
    expect(scope.read(workLocationRequestsProvider), isEmpty);
  });

  test('Новый запрос скрывает старый ответ сразу и при ошибке', () async {
    final service = _Service();
    final scope = await _scope(service);
    final requests = scope.read(workLocationRequestsProvider.notifier);
    await requests.request(2);
    expect(
      scope.read(workLocationRequestsProvider)[2]?.visiblePoint?.latitude,
      10,
    );
    service.next = () async =>
        throw const WorkLocationException('Смена завершена');
    final sent = requests.request(2);
    expect(scope.read(workLocationRequestsProvider)[2]?.visiblePoint, isNull);
    await sent;
    expect(
      scope.read(workLocationRequestsProvider)[2]?.message,
      'Смена завершена',
    );
    service.next = () async => _point(const Duration(seconds: -1));
    await requests.request(2);
    expect(scope.read(workLocationRequestsProvider)[2]?.visiblePoint, isNull);
  });

  testWidgets('Проверка отзыва и таймер не вызывают новых запросов GPS', (
    tester,
  ) async {
    final service = _Service();
    final scope = await _scope(service);
    final requests = scope.read(workLocationRequestsProvider.notifier);
    await requests.request(2);
    service.active = false;
    await tester.pump(const Duration(seconds: 9));
    expect(service.checks, 1);
    expect(service.requests, 1);
    expect(scope.read(workLocationRequestsProvider), isEmpty);
    service.active = true;
    service.next = () async => _point(const Duration(minutes: 10));
    await requests.request(2);
    await tester.pump(const Duration(minutes: 2));
    expect(scope.read(workLocationRequestsProvider), isEmpty);
    expect(service.requests, 2);
    service.next = () async => _point(const Duration(seconds: 2));
    await requests.request(2);
    await tester.pump(const Duration(seconds: 3));
    expect(scope.read(workLocationRequestsProvider), isEmpty);
  });

  test(
    'Отзыв права или исчезновение сотрудника немедленно убирают ответ',
    () async {
      final service = _Service();
      final scope = await _scope(service);
      final requests = scope.read(workLocationRequestsProvider.notifier);
      await requests.request(2);
      (scope.read(permissionStateProvider.notifier) as _Rights).revoke();
      expect(scope.read(workLocationRequestsProvider), isEmpty);
      await requests.request(2);
      expect(service.requests, 1);
      final other = await _scope(service);
      await other.read(workLocationRequestsProvider.notifier).request(2);
      (other.read(usersWithPresenceProvider.notifier) as _Users).removeTarget();
      expect(other.read(workLocationRequestsProvider), isEmpty);
    },
  );

  testWidgets(
    'Нет согласия по умолчанию, администратор подтверждает его до сохранения',
    (tester) async {
      final service = _Service();
      final scope = await _scope(service);
      await _show(
        tester,
        scope,
        const WorkLocationPolicyScreen(userId: 2, name: 'Сотрудник'),
      );
      expect(find.text('Запросы выключены'), findsOneWidget);
      expect(find.text('Начало 09:00'), findsOneWidget);
      expect(find.text('Конец 18:00'), findsOneWidget);
      await tester.tap(find.text('Сб'));
      await tester.ensureVisible(find.text('Разрешить по графику'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Разрешить по графику'));
      await tester.pumpAndSettle();
      expect(service.savedUser, 2);
      expect(service.saved?.enabled, isTrue);
      expect(service.saved?.timezone, 'Europe/Moscow');
      expect(service.saved?.weekdays, [1, 2, 3, 4, 5, 6]);
    },
  );

  testWidgets('Ночная смена и отзыв согласия администратором', (tester) async {
    final service = _Service()
      ..configured = const WorkLocationPolicy(
        enabled: true,
        weekdays: [7],
        startMinute: 1380,
        endMinute: 0,
        timezone: 'Asia/Omsk',
      );
    final scope = await _scope(service);
    await _show(
      tester,
      scope,
      const WorkLocationPolicyScreen(userId: 2, name: 'Сотрудник'),
    );
    expect(
      find.textContaining('Вс с 23:00 до 00:00 следующего дня'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(find.text('Отключить запросы'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отключить запросы'));
    await tester.pumpAndSettle();
    expect(service.saved?.enabled, isFalse);
    expect(service.savedUser, 2);
  });

  testWidgets(
    'Администратор не может установить себе график и запросить свою точку',
    (tester) async {
      final service = _Service();
      final scope = await _scope(service);
      await _show(
        tester,
        scope,
        const WorkLocationPolicyScreen(userId: 1, name: 'Я'),
      );
      expect(find.text('Нет доступа к этой настройке.'), findsOneWidget);
      expect(service.loads, 0);
      await tester.pumpWidget(const SizedBox());
      await _show(
        tester,
        scope,
        const Scaffold(body: WorkLocationResult(userId: 1)),
      );
      expect(find.text('Геопозиция недоступна.'), findsOneWidget);
      expect(find.text('Запросить координаты'), findsNothing);
      expect(service.requests, 0);
    },
  );

  testWidgets(
    'Сотруднику видны график, запрос и доступ телефона, менять политику нельзя',
    (tester) async {
      final service = _Service();
      final scope = await _scope(service, role: UserRole.operatorUser);
      await _show(
        tester,
        scope,
        const Scaffold(
          body: SingleChildScrollView(child: WorkLocationInfoPanel()),
        ),
      );
      expect(find.textContaining('с 09:00 до 18:00'), findsOneWidget);
      expect(
        find.textContaining('Последний запрос · Диспетчер'),
        findsOneWidget,
      );
      expect(find.textContaining('«Всегда»'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(Switch), findsNothing);
      await tester.ensureVisible(find.text('Разрешение на телефоне'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Разрешение на телефоне'));
      await tester.pumpAndSettle();
      expect(service.prompts, 1);
      expect(find.text('Доступ к геопозиции в фоне разрешён.'), findsOneWidget);
      expect(service.saved, isNull);
    },
  );
}
