import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/screens/benefits_screen.dart';
import 'package:teploservice_flutter/screens/extra_services_screen.dart';
import 'package:teploservice_flutter/screens/subsidies_screen.dart';
import 'package:teploservice_flutter/screens/tariffs_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_cache_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/billing_creation_guard.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';

import 'offline/fake_adapter.dart';
import 'support/action_rights.dart';

void main() {
  const keys = {PermissionKey.accountCreate, PermissionKey.accountRead};
  const screens = {
    'tariffs': TariffsScreen(),
    'benefits': BenefitsScreen(),
    'subsidies': SubsidiesScreen(),
    'extra-services': ExtraServicesScreen(),
  };
  const owner = (org: 10, user: 7, folder: 'test', suffix: '_test');
  APIUserResponse user(int id, int org, {bool canQueue = true}) =>
      APIUserResponse(
        id: id,
        username: 'test',
        email: 'test@test.invalid',
        role: UserRole.dispatcher,
        createdAt: '2026-01-01',
        organizationId: org,
        canEditOffline: canQueue,
      );
  late ProviderContainer client;
  late FakeAdapter api;
  late ActionRights rights;

  Future<void> start(
    WidgetTester tester,
    String path, {
    required bool offline,
    required bool canQueue,
    Future<void>? waitCategories,
    bool populated = false,
    bool coldProfile = false,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api = FakeAdapter();
    void get(String path, Object body) =>
        api.on('GET', '/api/v1$path', (_) => FakeReply(200, body));
    get('/tariffs/', []);
    get('/benefits/', []);
    get('/benefits/categories', [
      {'code': 'hero', 'label': 'Герой'},
    ]);
    get('/accounts/', [
      {'id': 42, 'account_number': '77', 'fio': 'Тест'},
    ]);
    get('/extra-services/', {
      'items': [
        if (populated)
          {
            'id': 42,
            'name': 'Место',
            'code': 'parking',
            'unit': 'fixed',
            'is_active': true,
          },
      ],
    });
    get('/extra-services/portal-catalog', {
      'items': [
        {'name': 'Парковка', 'kind': 'Дополнительная'},
      ],
    });
    get('/subsidies/', {
      'items': [
        if (populated)
          {
            'id': 42,
            'account_number': '77',
            'status': 'assigned',
            'amount_total': 100,
            'source': 'budget',
          },
      ],
    });
    get('/subsidies/sources', {'budget': 'Бюджет'});
    get('/subsidies/statuses', {'assigned': 'Назначена'});
    get('/subsidies/stats', {'total_count': 0});
    api.on('POST', '/api/v1/$path/', (_) => const FakeReply(201, {'id': 91}));
    final dio = fakeDio(api);
    if (waitCategories != null) {
      dio.interceptors.add(
        InterceptorsWrapper(
          onResponse: (response, handler) async {
            if (response.requestOptions.path == '/benefits/categories') {
              await waitCategories;
            }
            handler.next(response);
          },
        ),
      );
    }
    addTearDown(dio.close);
    rights = ActionRights(keys);
    client = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        permissionStateProvider.overrideWith(() => rights),
        isOfflineProvider.overrideWithValue(offline),
        offlineIdentityProvider.overrideWithBuild((_, _) => owner),
        if (!coldProfile)
          currentUserProvider.overrideWith(
            (_) async => user(owner.user, owner.org, canQueue: canQueue),
          ),
      ],
    );
    addTearDown(client.dispose);
    if (!coldProfile) await client.read(currentUserProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: client,
        child: MaterialApp(home: screens[path]),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder command(String path) => switch (path) {
    'benefits' => find.byWidgetPredicate(
      (w) => w is IosCircleIconButton && w.tooltip == 'Добавить льготу',
    ),
    'tariffs' => find.byWidgetPredicate(
      (w) => w is IosCircleIconButton && w.tooltip == 'Новый тариф',
    ),
    'extra-services' => find.text('Добавить услугу'),
    _ => find.text('Новая субсидия'),
  };

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<VoidCallback> fill(WidgetTester tester, String path) async {
    await tap(tester, command(path));
    Future<void> enter(String label, String value) => tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      ),
      value,
    );
    switch (path) {
      case 'tariffs':
        await enter('Ставка (₽)', '6');
      case 'extra-services':
        await enter('Название для оператора', 'Стоянка');
        await enter('Код', 'parking');
        await tap(tester, find.byType(DropdownButtonFormField<String>).first);
        await tap(tester, find.textContaining('Парковка').last);
      case 'subsidies':
        await enter('ID лицевого счёта', '42');
        await enter('Общая сумма (₽)', '100');
      case 'benefits':
        await tap(tester, find.text('Выберите ЛС'));
        await tap(tester, find.textContaining('ЛС: 77'));
        await tap(tester, find.byType(DropdownButtonFormField<String>));
        await tap(tester, find.text('Герой').last);
    }
    await tester.pumpAndSettle();
    return tester
        .widget<FilledButton>(
          find.widgetWithText(
            FilledButton,
            path == 'subsidies' ? 'Сохранить' : 'Создать',
          ),
        )
        .onPressed!;
  }

  testWidgets('Загрузка справочника видна в списке и открытой форме', (
    tester,
  ) async {
    final delay = Completer<void>();
    await start(
      tester,
      'benefits',
      offline: false,
      canQueue: false,
      waitCategories: delay.future,
    );
    expect(find.text('Загрузка категорий льгот…'), findsOneWidget);
    await tap(tester, command('benefits'));
    expect(find.text('Загрузка категорий льгот…'), findsNWidgets(2));
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Создать'))
          .onPressed,
      isNull,
    );
    delay.complete();
    await tester.pumpAndSettle();
    expect(find.text('Загрузка категорий льгот…'), findsNothing);
    expect(find.text('Выберите категорию'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Создать'))
          .onPressed,
      isNull,
    );
  });

  for (final path in ['extra-services', 'subsidies']) {
    testWidgets(
      '$path — заполненный список убирает плавающую кнопку после отзыва',
      (tester) async {
        await start(
          tester,
          path,
          offline: false,
          canQueue: false,
          populated: true,
        );
        expect(find.byType(FloatingActionButton), findsOneWidget);
        rights.change({PermissionKey.accountRead});
        await tester.pumpAndSettle();
        expect(find.byType(FloatingActionButton), findsNothing);
        expect(
          find.text(path == 'subsidies' ? 'Л/С: 77' : 'Место'),
          findsOneWidget,
        );
      },
    );
  }

  for (final loading in [false, true]) {
    for (final (cachedUser, cachedOrg) in [(7, 10), (9, 10), (7, 11)]) {
      test(
        'Автономный вход — кэш $cachedUser/$cachedOrg, владелец 7/10, загрузка $loading',
        () async {
          SharedPreferences.setMockInitialValues({});
          addTearDown(UserCacheService.clear);
          await UserCacheService.saveUser(user(cachedUser, cachedOrg));
          final matches = cachedUser == owner.user && cachedOrg == owner.org;
          final server = FakeAdapter();
          final dio = fakeDio(server);
          addTearDown(dio.close);
          final next = Completer<APIUserResponse>();
          final scope = ProviderContainer(
            overrides: [
              dioProvider.overrideWithValue(dio),
              permissionStateProvider.overrideWith(() => ActionRights(keys)),
              offlineIdentityProvider.overrideWithBuild((_, _) => owner),
              isOfflineProvider.overrideWithValue(true),
              serverReachabilityProvider.overrideWithBuild(
                (_, _) => ServerReachability.unreachable,
              ),
              if (loading || !matches)
                currentUserProvider.overrideWith((_) => next.future),
            ],
          );
          addTearDown(scope.dispose);
          if (loading) {
            expect(scope.read(currentUserProvider).isLoading, isTrue);
          }
          final access = scope.listen(billingCreationAccessProvider, (_, _) {});
          await scope.pump();
          expect(access.read().allowedNow, matches);
          expect(scope.exists(currentUserProvider), loading || matches);
          // Даже если профиль запустил другой экран, кэш прошлого сотрудника
          // не даёт разрешения ни на чтение, ни на запись.
          expect(scope.read(canReadOfflineProvider), matches);
          expect(scope.read(canEditOfflineProvider), matches);
          if (loading || !matches) {
            next.complete(user(owner.user, owner.org));
            await scope.read(currentUserProvider.future);
            await scope.pump();
            expect(scope.read(canReadOfflineProvider), isTrue);
            expect(scope.read(canEditOfflineProvider), isTrue);
            if (loading) expect(access.read().allowedNow, isTrue);
          }
          expect(server.calls, isEmpty);
        },
      );
    }
  }

  for (final path in screens.keys) {
    testWidgets('$path — без сети не запускает профиль ради команды создания', (
      tester,
    ) async {
      await start(
        tester,
        path,
        offline: true,
        canQueue: false,
        coldProfile: true,
      );
      await tester.pump(const Duration(seconds: 3));
      expect(command(path), findsNothing);
      expect(find.text(BillingCreation.offlineReason), findsOneWidget);
      expect(client.exists(currentUserProvider), isFalse);
      expect(api.calls.where((call) => call.contains('/users/me')), isEmpty);
    });

    for (final offline in [false, true]) {
      testWidgets(
        '$path, offline=$offline — нет команды и нет POST при отзыве',
        (tester) async {
          await start(tester, path, offline: offline, canQueue: offline);
          final add = command(path);
          final stale = tester.widget(add) is IosCircleIconButton
              ? tester.widget<IosCircleIconButton>(add).onPressed!
              : tester
                    .widget<FilledButton>(
                      find.ancestor(
                        of: add,
                        matching: find.byWidgetPredicate(
                          (w) => w is FilledButton,
                        ),
                      ),
                    )
                    .onPressed!;
          rights.change(keys, loaded: false);
          await tester.pumpAndSettle();
          expect(add, findsNothing);
          rights.change({PermissionKey.accountRead});
          stale();
          await tester.pumpAndSettle();
          expect(add, findsNothing);
          expect(find.byType(AlertDialog), findsNothing);
          expect(find.byType(BottomSheet), findsNothing);
          rights.change(keys);
          await tester.pumpAndSettle();
          final save = await fill(tester, path);
          rights.change({PermissionKey.accountRead});
          save();
          await tester.pumpAndSettle();
          expect(find.text('Создание недоступно'), findsOneWidget);
          save();
          await tester.pumpAndSettle();
          expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
        },
      );
    }

    testWidgets('$path — без допуска офлайн видна причина', (tester) async {
      await start(tester, path, offline: true, canQueue: false);
      expect(find.text(BillingCreation.offlineReason), findsOneWidget);
      expect(command(path), findsNothing);
    });

    testWidgets('$path — без допуска офлайн можно создать онлайн один раз', (
      tester,
    ) async {
      await start(tester, path, offline: false, canQueue: false);
      final save = await fill(tester, path);
      save();
      save();
      await tester.pumpAndSettle();
      expect(
        api.requests.where((r) => r.method == 'POST').single.path,
        '/$path/',
      );
    });

    testWidgets('$path — при смене организации старая форма не отправляется', (
      tester,
    ) async {
      await start(tester, path, offline: false, canQueue: false);
      final save = await fill(tester, path);
      client.read(currentOrganizationProvider.notifier).set(17);
      save();
      await tester.pumpAndSettle();
      expect(find.text('Создание недоступно'), findsOneWidget);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    });
  }
}
