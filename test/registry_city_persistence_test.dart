import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/management_registry/management_registry_screen.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'management_registry_screen_test.dart' as fixture;
import 'offline/fake_adapter.dart';

const _button = ValueKey('registry-city');
const _houses = '${fixture.prefix}/houses';

class _Account extends OfflineIdentityNotifier {
  void select(int user, int org) {
    state = (
      user: user,
      org: org,
      suffix: '_demo_u$user',
      folder: 'demo_${org}_$user',
    );
  }
}

class _Registry {
  _Registry(this.t) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1200, 920);
    addTearDown(t.view.reset);
  }

  final WidgetTester t;
  final api = fixture.fixture()
    ..on(
      'GET',
      '${fixture.prefix}/version',
      (_) => const FakeReply(200, {
        'revision': 8,
        'territory_options': [
          {'name': 'Каспийск', 'kind': 'city', 'count': 3},
          {'name': 'Махачкала', 'kind': 'city', 'count': 9},
        ],
      }),
    );

  ProviderContainer session() {
    final dio = fakeDio(api);
    addTearDown(dio.close);
    final scope = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        isOfflineProvider.overrideWithValue(false),
        offlineIdentityProvider.overrideWith(_Account.new),
        permissionStateProvider.overrideWithBuild(
          (_, _) => const PermissionSnapshot(
            isLoaded: true,
            permissions: {PermissionKey.managementCompanyRead: true},
          ),
        ),
      ],
    );
    addTearDown(scope.dispose);
    select(scope);
    return scope;
  }

  void select(ProviderContainer scope, {int user = 11, int org = 4}) {
    scope.read(currentOrganizationProvider.notifier).set(org);
    (scope.read(offlineIdentityProvider.notifier) as _Account).select(
      user,
      org,
    );
  }

  Future<void> close() async {
    // Keep the application scope alive while only the registry page closes.
    final scope = ProviderScope.containerOf(
      t.element(find.byType(ManagementRegistryScreen)),
      listen: false,
    );
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: scope,
        child: const SizedBox.shrink(),
      ),
    );
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox.shrink());
  }

  Future<void> open(ProviderContainer scope, {String? city}) async {
    final start = api.requests.length;
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: scope,
        child: const MaterialApp(home: ManagementRegistryScreen()),
      ),
    );
    await check(start, city);
  }

  Future<void> choose(String? city) async {
    final button = find.byKey(_button);
    await t.ensureVisible(button);
    await t.tap(button);
    await t.pumpAndSettle();
    final start = api.requests.length;
    await fixture.tap(t, city ?? 'Все города');
    await check(start, city);
  }

  Future<void> check(int start, String? city) async {
    await t.pumpAndSettle();
    final calls = api.requests.skip(start).where((r) => r.uri.path == _houses);
    expect(calls, isNotEmpty, reason: 'Список домов должен загрузиться');
    // Проверяем и первый запрос, чтобы заметить даже краткий показ всей РД
    // или сохранённого города предыдущего пользователя.
    for (final request in calls) {
      final query = request.queryParameters;
      expect(
        query['territory'],
        city,
        reason: 'Запросы после перехода: ${calls.map((c) => c.uri).toList()}',
      );
      expect(
        query['territory_exact'],
        city == null ? anyOf(isNull, isFalse) : isTrue,
      );
    }
    expect(
      find.descendant(
        of: find.byKey(_button),
        matching: find.text(city ?? 'Все города'),
        matchRoot: true,
      ),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Повторный вход учитывает выбранный город и сброс с первого запроса',
    (t) async {
      final registry = _Registry(t);
      final first = registry.session();
      await registry.open(first);
      await registry.choose('Каспийск');
      await registry.close();
      await registry.open(first, city: 'Каспийск');
      await registry.close();

      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      await registry.open(registry.session(), city: 'Каспийск');
      await registry.choose(null);
      await registry.close();
      await prefs.reload();
      await registry.open(registry.session());
      await registry.close();
    },
  );

  testWidgets('Открытый реестр разделяет города сотрудников и организаций', (
    t,
  ) async {
    final registry = _Registry(t);
    final scope = registry.session();
    await registry.open(scope);
    await registry.choose('Каспийск');

    Future<void> switchTo({int user = 11, int org = 4, String? city}) async {
      final start = registry.api.requests.length;
      registry.select(scope, user: user, org: org);
      await registry.check(start, city);
    }

    await switchTo(user: 12);
    await registry.choose('Махачкала');
    await switchTo(city: 'Каспийск');
    await switchTo(org: 5);
    await registry.choose('Махачкала');
    await switchTo(city: 'Каспийск');
    await registry.choose(null);
    await switchTo(user: 12, city: 'Махачкала');
    await switchTo(org: 5, city: 'Махачкала');
    await switchTo();
    await registry.close();
  });
}
