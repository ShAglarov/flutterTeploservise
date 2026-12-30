import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// У стандартного setMockInitialValues нет управления задержкой и отказом записи.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/receipts/payment_sources.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/auth_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/screens/settings_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/incident_ai_reply_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_auth_vault_service.dart';
import 'package:teploservice_flutter/utils/constants.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_cache_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';

import 'offline/fake_adapter.dart';
import 'support/action_rights.dart' as access;

const _uk = OrganizationFunction.uk;
const _rso = OrganizationFunction.rso;
const _key = 'current_organization_function';
const _orgPath = '/api/v1/organizations/current';
const _patchPath = '$_orgPath/function';
const _profile = '/api/v1/users/me';

class _Preferences extends InMemorySharedPreferencesStore {
  _Preferences() : super.empty();
  bool fail = false;
  Completer<void>? delay;
  final started = Completer<void>();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.$_key') {
      if (fail) return false;
      if (delay != null) {
        if (!started.isCompleted) started.complete();
        await delay!.future;
      }
    }
    return super.setValue(valueType, key, value);
  }
}

class _Storage extends SecureStorageService {
  final _values = <String, String>{};
  bool failVault = false;
  @override
  Future<String?> getAccessToken() async => null;
  @override
  Future<String?> readSecret(String key) async => _values[key];
  @override
  Future<void> writeSecret(String key, String value) async {
    if (failVault) throw StateError('Хранилище недоступно');
    _values[key] = value;
  }
}

class _Cache extends Fake implements OfflineCacheStore {
  @override
  Future<void> ensureOwner(int userId) async => expect(userId, 17);
}

class _SignedIn extends Auth {
  @override
  AuthState build() {
    // Оставляем настоящую подписку на события, пропускаем запуск транспорта.
    super.build();
    return AuthState(status: AuthStatus.authenticated);
  }
}

Map<String, dynamic> _org(OrganizationFunction mode, {int id = 7}) => {
  'id': id,
  'name': 'Маяк',
  'organization_function': mode.apiValue,
  'updated_at': '2026-01-05T05:30:00Z',
};

Map<String, dynamic> _user(OrganizationFunction mode) => {
  'id': 17,
  'username': 'employee',
  'email': 'user@example.invalid',
  'created_at': '2026-01-01',
  'role': 'ADMIN',
  'organization_id': 7,
  'organization_function': mode.apiValue,
};

FakeAdapter _server(OrganizationFunction mode) => FakeAdapter()
  ..on('GET', _orgPath, (_) => FakeReply(200, _org(mode)))
  ..on('GET', '/api/v1/locations/', (_) => const FakeReply(200, []))
  ..on(
    'PATCH',
    _patchPath,
    (r) => FakeReply(
      200,
      _org(OrganizationFunction.fromApi(r.data['organization_function'])),
    ),
  )
  ..on(
    'POST',
    '/api/v1/ai-reports/incidents/preview',
    (r) => FakeReply(200, {
      'title': 'Инциденты',
      'period': 'Март',
      'metrics': <String, String>{},
      'notes': [],
      'has_data': false,
      'prepared_at': '2026-03-01T10:00:00Z',
      if (r.data['explicit'] == true) 'organization_function': 'both',
    }),
  );

ProviderContainer _container(Dio dio, {bool profile = false}) {
  final scope = ProviderContainer.test(
    retry: (_, _) => null,
    overrides: [
      dioProvider.overrideWithValue(dio),
      secureStorageServiceProvider.overrideWithValue(_Storage()),
      authProvider.overrideWith(_SignedIn.new),
      serverReachabilityProvider.overrideWithBuild(
        (_, _) => ServerReachability.reachable,
      ),
      if (profile) ...[
        offlineIdentityProvider.overrideWithBuild(
          (_, _) => (org: 7, user: 17, folder: 'test', suffix: '_test'),
        ),
        offlineCacheStoreProvider.overrideWithValue(_Cache()),
      ] else
        currentUserProvider.overrideWith(
          (_) async => APIUserResponse.fromJson(_user(_uk)),
        ),
      permissionStateProvider.overrideWith(
        () => access.ActionRights({'finance.cashier'}, admin: true),
      ),
      mapDataProvider.overrideWithBuild(
        (_, _) => MapDataState(
          boilerHouses: [
            BoilerHouseResponse(
              id: 8,
              siteNumber: '1',
              address: 'Котельная',
              latitude: 42,
              longitude: 47,
              createdAt: '2026-01-01',
            ),
          ],
        ),
      ),
    ],
  );
  scope.listen(currentOrganizationFunctionProvider, (_, next) {
    expect(TenantService.currentOrganizationFunction, next);
  });
  return scope;
}

Future<void> _verify(
  ProviderContainer scope,
  OrganizationFunction mode, {
  bool disk = true,
}) async {
  expect(TenantService.currentOrganizationFunction, mode);
  expect(scope.read(currentOrganizationFunctionProvider), mode);
  expect(
    scope.read(filteredMapDataProvider).boilerHouses.isNotEmpty,
    mode.hasRso,
  );
  expect(scope.read(cashierFinanceEnabledProvider), mode.hasUk);
  final reports = scope.read(incidentAiReplyServiceProvider);
  final fallback = await reports.previewReport('incidents', {}, CancelToken());
  expect(fallback.organizationFunction, mode.apiValue);
  final explicit = await reports.previewReport('incidents', {
    'explicit': true,
  }, CancelToken());
  expect(explicit.organizationFunction, 'both');
  if (disk) {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.getString(_key), mode.apiValue);
  }
}

Future<void> _choose(
  WidgetTester tester,
  ProviderContainer scope,
  OrganizationFunction next, {
  bool wait = true,
}) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: scope,
      child: const MaterialApp(
        home: OrganizationFunctionScreen(canChange: true),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final option = find.byKey(ValueKey('org_function_option_${next.apiValue}'));
  await tester.ensureVisible(option);
  await tester.tap(option);
  await tester.pump();
  if (wait) await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Preferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesStorePlatform.instance = prefs = _Preferences();
    await TenantService.setOrganization(7, organizationFunction: _uk);
  });
  tearDown(() async {
    prefs.fail = false;
    await TenantService.clear();
    await UserCacheService.clear();
  });

  for (final (before, next) in [(_uk, _rso), (_rso, _uk)]) {
    testWidgets(
      'Конфликт $before → $next обновляет все представления без PATCH',
      (tester) async {
        await TenantService.setOrganization(7, organizationFunction: before);
        final api = _server(next);
        final scope = _container(fakeDio(api));
        final finance = scope.read(financeApiProvider);
        scope.read(mapFilterProvider.notifier).setSection('9');
        await _choose(tester, scope, next);
        expect(
          find.textContaining('Функция организации уже изменилась'),
          findsOneWidget,
        );
        expect(api.calls, ['GET $_orgPath']);
        expect(api.requests.single.extra[offlineNoStoreExtraKey], isTrue);
        expect(scope.read(mapFilterProvider).selectedSection, isNull);
        expect(scope.read(financeApiProvider), isNot(same(finance)));
        await tester.runAsync(() => _verify(scope, next));
        await tester.pumpWidget(const SizedBox.shrink());
        final snapshot = await prefs.getAll();
        await TenantService.clear();
        SharedPreferences.setMockInitialValues(snapshot);
        expect(await TenantService.restore(), 7);
        expect(
          ProviderContainer.test().read(currentOrganizationFunctionProvider),
          next,
        );
        await tester.pump(const Duration(milliseconds: 20));
      },
    );
  }

  testWidgets('Суперадминистратор может менять функцию без роли администратора организации', (tester) async {
    await TenantService.setOrganization(7, isSuperadmin: true, organizationFunction: _uk);
    final api = _server(_uk);
    final scope = _container(fakeDio(api));
    (scope.read(permissionStateProvider.notifier) as access.ActionRights).change({});
    await _choose(tester, scope, _rso);
    await tester.tap(find.text('Изменить режим'));
    await tester.pumpAndSettle();
    expect(api.requests.where((r) => r.method == 'PATCH'), hasLength(1));
    expect(scope.read(currentOrganizationFunctionProvider), _rso);
  });

  testWidgets('Понижение администратора во время подтверждения не вызывает PATCH', (tester) async {
    final api = _server(_uk);
    final scope = _container(fakeDio(api));
    await _choose(tester, scope, _rso);
    (scope.read(permissionStateProvider.notifier) as access.ActionRights).change({});
    await tester.pump();
    await tester.tap(find.text('Изменить режим'));
    await tester.pumpAndSettle();
    expect(api.requests.where((r) => r.method == 'PATCH'), isEmpty);
    expect(scope.read(currentOrganizationFunctionProvider), _uk);
  });

  for (final fail in [false, true]) {
    testWidgets('Подтверждённый PATCH, отказ локального сохранения = $fail', (
      tester,
    ) async {
      final api = _server(_uk);
      final scope = _container(fakeDio(api));
      await _choose(tester, scope, _rso);
      prefs.fail = fail;
      await tester.tap(find.text('Изменить режим'));
      await tester.pumpAndSettle();
      final patch = api.requests.singleWhere((r) => r.method == 'PATCH');
      expect(patch.data, {'organization_function': 'rso'});
      expect(patch.headers['If-Unmodified-Since'], '2026-01-05T05:30:00Z');
      expect(scope.read(organizationFunctionSaveFailedProvider), fail);
      if (fail) {
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.textContaining(organizationFunctionSaveWarning),
          ),
          findsOneWidget,
        );
        await tester.drag(find.byType(ListView), const Offset(0, 600));
        await tester.pumpAndSettle();
      }
      expect(
        find.text(organizationFunctionSaveWarning),
        fail ? findsOneWidget : findsNothing,
      );
      await tester.runAsync(() => _verify(scope, _rso, disk: !fail));
      if (fail) {
        prefs.fail = false;
        final mode = scope.read(currentOrganizationFunctionProvider.notifier);
        await mode.publish(_rso, expected: mode.scope);
        await tester.pump();
        expect(find.text(organizationFunctionSaveWarning), findsNothing);
        await tester.runAsync(() => _verify(scope, _rso));
      }
    });
  }

  for (final (method, org) in [('GET', 8), ('PATCH', 7)]) {
    testWidgets(
      'Поздний $method после входа в организацию $org не меняет режим',
      (tester) async {
        final api = _server(method == 'GET' ? _rso : _uk);
        final dio = fakeDio(api);
        final release = Completer<void>();
        var pending = false;
        dio.interceptors.add(
          InterceptorsWrapper(
            onResponse: (response, handler) async {
              if (response.requestOptions.method == method && !pending) {
                pending = true;
                await release.future;
              }
              handler.next(response);
            },
          ),
        );
        final scope = _container(dio);
        await _choose(tester, scope, _rso, wait: method == 'PATCH');
        if (method == 'PATCH') {
          await tester.tap(find.text('Изменить режим'));
          await tester.pump(const Duration(milliseconds: 350));
        }
        await tester.pump(const Duration(milliseconds: 50));
        expect(pending, isTrue);
        await TenantService.setOrganization(org, organizationFunction: _uk);
        scope.read(currentOrganizationProvider.notifier).set(org);
        release.complete();
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Функция организации уже изменилась'),
          findsNothing,
        );
        expect(find.textContaining('Функция организации: '), findsNothing);
        expect(
          api.calls.where((c) => c.startsWith('PATCH')),
          hasLength(method == 'GET' ? 0 : 1),
        );
        await tester.runAsync(() => _verify(scope, _uk));
      },
    );
  }

  test(
    'WS проверяет все идентификаторы и публикует режим текущей организации',
    () async {
      final scope = _container(fakeDio(_server(_uk)));
      scope.listen(authProvider, (_, _) {});
      final bus = scope.read(realtimeEventBusProvider);
      Future<void> event(int org, int id) async {
        bus.publish(
          RealtimeDomainEvent.fromActionMap({
            'entity_type': 'organization',
            'entity_id': 7,
            'organization_id': org,
            'action_type': 'update',
            'entity_data': _org(_rso, id: id),
          }),
        );
        await Future<void>.delayed(Duration.zero);
      }

      await event(9, 7);
      await event(7, 9);
      await _verify(scope, _uk);
      await event(7, 7);
      await _verify(scope, _rso);
      expect(scope.read(authProvider).organizationName, 'Маяк');
    },
  );

  test(
    'Свежий профиль обновляет режим, устаревший кэш при обрыве его не меняет',
    () async {
      final api = _server(_uk)
        ..on('GET', _profile, (_) => FakeReply(200, _user(_rso)));
      final scope = _container(fakeDio(api), profile: true);
      expect(
        (await scope.read(currentUserProvider.future)).organizationFunction,
        'rso',
      );
      await _verify(scope, _rso);
      await UserCacheService.saveUser(APIUserResponse.fromJson(_user(_uk)));
      api.on('GET', _profile, (_) => const FakeReply.offline());
      expect(
        (await scope.refresh(currentUserProvider.future)).organizationFunction,
        'rso',
      );
      await _verify(scope, _rso);
    },
  );

  for (final fromProfile in [false, true]) {
    test(
      'Сбой записи режима в защищённый профиль исключает вход со старым доступом, GET = $fromProfile',
      () async {
        final api = _server(_uk)
          ..on('GET', _profile, (_) => FakeReply(200, _user(_rso)));
        final scope = _container(fakeDio(api), profile: true);
        final vault = scope.read(offlineAuthVaultProvider);
        final url = AppConstants.baseUrl;
        final user = APIUserResponse.fromJson(_user(_uk));
        await vault.saveOnlineLogin(
          serverBaseUrl: url,
          username: user.username,
          password: 'local',
          accessToken: 'offline',
          organizationId: 7,
          organizationFunction: 'uk',
        );
        await vault.updateUserProfile(serverBaseUrl: url, user: user);
        final storage = scope.read(secureStorageServiceProvider) as _Storage;
        storage.failVault = true;
        if (fromProfile) {
          expect(
            (await scope.read(currentUserProvider.future)).organizationFunction,
            'rso',
          );
        } else {
          final mode = scope.read(currentOrganizationFunctionProvider.notifier);
          expect(
            await mode.publish(_rso, expected: mode.scope),
            FunctionPublication.notSaved,
          );
        }
        expect(scope.read(currentOrganizationFunctionProvider), _rso);
        expect(scope.read(organizationFunctionSaveFailedProvider), isTrue);
        storage.failVault = false;
        final login = await vault.verifyOfflineLogin(
          serverBaseUrl: url,
          username: user.username,
          password: 'local',
        );
        expect(login.status, OfflineLoginStatus.offlineNotPermitted);
      },
    );
  }

  test(
    'Без свежего профиля автономный вход получает режим из события своей организации',
    () async {
      final api = _server(_uk);
      final scope = _container(fakeDio(api), profile: true);
      final vault = scope.read(offlineAuthVaultProvider);
      final url = AppConstants.baseUrl;
      final user = APIUserResponse.fromJson(_user(_uk));
      await vault.saveOnlineLogin(
        serverBaseUrl: url,
        username: user.username,
        password: 'local',
        accessToken: 'offline',
        organizationId: 7,
        organizationFunction: 'uk',
      );
      await vault.updateUserProfile(serverBaseUrl: url, user: user);
      await vault.updatePermissions(
        const PermissionSnapshot(
          isLoaded: true,
          version: 5,
          permissions: {'finance.read': true},
        ),
      );
      final mode = scope.read(currentOrganizationFunctionProvider.notifier);
      expect(
        await mode.publish(_rso, expected: mode.scope),
        FunctionPublication.saved,
      );
      // Даже при повторном использовании номера сотрудника чужая организация
      // не должна менять запись, которая всё ещё принадлежит организации 7.
      await vault.updateOrganizationFunction(
        serverBaseUrl: url,
        organizationId: 8,
        userId: 17,
        function: 'uk',
        current: () => true,
      );
      final login = await vault.verifyOfflineLogin(
        serverBaseUrl: url,
        username: user.username,
        password: 'local',
      );
      expect(login.status, OfflineLoginStatus.success);
      expect(login.user?.organizationFunction, 'rso');
      expect(login.entry?.organizationFunction, 'rso');
      expect(login.permissions?.version, 5);
      expect(api.calls, isEmpty);
    },
  );

  for (final profile in [true, false]) {
    test(
      'Ответ ${profile ? "профиля" : "отчёта"} после смены организации отклоняется',
      () async {
        final api = _server(_uk)
          ..on('GET', _profile, (_) => FakeReply(200, _user(_rso)));
        final started = Completer<void>();
        final release = Completer<void>();
        final dio = fakeDio(api)
          ..interceptors.add(
            InterceptorsWrapper(
              onResponse: (response, handler) async {
                if (!started.isCompleted) {
                  started.complete();
                  await release.future;
                }
                handler.next(response);
              },
            ),
          );
        final scope = _container(dio, profile: profile);
        final result = profile
            ? scope.read(currentUserProvider.future)
            : scope
                  .read(incidentAiReplyServiceProvider)
                  .previewReport('incidents', {}, CancelToken());
        final rejected = expectLater(result, throwsStateError);
        await started.future;
        await TenantService.setOrganization(8, organizationFunction: _uk);
        scope.read(currentOrganizationProvider.notifier).set(8);
        release.complete();
        await rejected;
        await _verify(scope, _uk);
        expect(UserCacheService.current, isNull);
      },
    );
  }

  test(
    'Настройка старого режима не перезаписывает более позднее событие того же сеанса',
    () async {
      final scope = _container(fakeDio(_server(_uk)));
      final mode = scope.read(currentOrganizationFunctionProvider.notifier);
      final old = mode.scope;
      prefs.delay = Completer<void>();
      final first = mode.publish(_rso, expected: old);
      await prefs.started.future;
      final next = mode.publish(
        OrganizationFunction.both,
        expected: mode.scope,
      );
      expect(await mode.publish(_uk, expected: old), FunctionPublication.stale);
      prefs.delay!.complete();
      expect(await first, FunctionPublication.stale);
      expect(await next, FunctionPublication.saved);
      await _verify(scope, OrganizationFunction.both);
    },
  );

  test(
    'Медленная запись не перетирает более поздний режим и новый сеанс',
    () async {
      final scope = _container(fakeDio(_server(_uk)));
      final mode = scope.read(currentOrganizationFunctionProvider.notifier);
      prefs.delay = Completer<void>();
      final first = mode.publish(_rso, expected: mode.scope);
      await prefs.started.future;
      expect(scope.read(currentOrganizationFunctionProvider), _rso);
      final second = mode.publish(
        OrganizationFunction.both,
        expected: mode.scope,
      );
      final login = TenantService.setOrganization(9, organizationFunction: _uk);
      scope.read(currentOrganizationProvider.notifier).set(9);
      prefs.delay!.complete();
      await login;
      expect(await first, FunctionPublication.stale);
      expect(await second, FunctionPublication.stale);
      await _verify(scope, _uk);
      expect((await prefs.getAll())['flutter.current_organization_id'], 9);
    },
  );
}
