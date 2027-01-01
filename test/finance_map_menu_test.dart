import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/assist_links.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/cached_tile_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/map_floating_menu.dart';

import 'offline/fake_adapter.dart';

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot();

  void grant(List<String> codes, {bool loaded = true}) {
    state = PermissionSnapshot(
      isAdmin: true,
      isLoaded: loaded,
      permissions: {for (final code in codes) code: true},
    );
  }
}

class _Unread extends UnreadCountsNotifier {
  @override
  Map<int, int> build() => const {};
  @override
  Future<void> fetchAll() async {}
}

class _Schedule extends Fake implements IncidentScheduleManager {}

class _Network extends Notifier<bool> {
  @override
  bool build() => true;
  void reconnect() => state = false;
}

final _offline = NotifierProvider<_Network, bool>(_Network.new);

ProviderContainer _scope({Dio? dio}) => ProviderContainer.test(
  overrides: [
    if (dio != null) ...[
      dioProvider.overrideWithValue(dio),
      currentUserProvider.overrideWith(
        (_) async => APIUserResponse(
          id: 7,
          username: 'test',
          email: 'test@test.invalid',
          createdAt: '2026-01-01',
          role: UserRole.dispatcher,
          organizationId: 1,
        ),
      ),
      advanceApiProvider.overrideWith((ref) {
        final api = AdvanceApi(dio, organizationId: 1);
        ref.onDispose(api.close);
        return api;
      }),
    ],
    currentOrganizationProvider.overrideWithBuild((_, _) => 1),
    currentOrganizationFunctionProvider.overrideWithBuild(
      (_, _) => OrganizationFunction.uk,
    ),
    tenantSessionProvider.overrideWithValue(1),
    permissionStateProvider.overrideWith(_Permissions.new),
    financeApiProvider.overrideWithValue(FinanceApi(dio ?? Dio())),
    isOfflineProvider.overrideWith((ref) => ref.watch(_offline)),
    appUpdateVersionProvider.overrideWithValue(null),
    registryMapProvider.overrideWithValue(
      RegistryMapSnapshot({'date': '2026-03-01', 'revision': 1, 'items': []}),
    ),
    mapDataProvider.overrideWithBuild((_, _) => MapDataState()),
    allIncidentsProvider.overrideWith((_) => Stream.value(const [])),
    unreadCountsProvider.overrideWith(_Unread.new),
    usersWithPresenceProvider.overrideWithBuild((_, _) => UsersState()),
    pendingCountsProvider.overrideWith(
      (_) => Stream.value(const PendingCounts()),
    ),
    syncActivityProvider.overrideWith(
      (_) => Stream.value(const SyncActivity(isSyncing: false)),
    ),
    incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
    resolvedMapTileSourceProvider.overrideWithValue(
      const MapTileConfig(
        urlTemplate: 'https://example.invalid/{z}/{x}/{y}.png',
      ),
    ),
  ],
);

void main() {
  for (final (label, active, grant) in [
    ('нет доступа', false, false),
    ('меню закрыто', false, true),
    ('открытое меню без доступа', true, false),
    ('есть доступ и открыто меню', true, true),
  ]) {
    testWidgets('Карта после возврата сети · подотчёт · $label', (
      tester,
    ) async {
      final tiles =
          CachedTileProviderManager.instance.tileProvider as CachedTileProvider;
      final blank = InterceptorsWrapper(
        onRequest: (r, handler) {
          handler.resolve(
            Response<List<int>>(
              requestOptions: r,
              data: TileProvider.transparentImage,
              statusCode: 200,
            ),
          );
        },
      );
      tiles.dio.interceptors.add(blank);
      addTearDown(() => tiles.dio.interceptors.remove(blank));
      final fake = FakeAdapter();
      var attempts = 0;
      fake.on('GET', '/api/v1/finance/advances', (_) {
        attempts++;
        if (!grant || attempts == 1) {
          return const FakeReply(403, {
            'detail': 'Нет доступа к этому разделу подотчёта',
          });
        }
        return const FakeReply(200, {
          'context': {
            'organization_id': 1,
            'rights': ['advance.buy'],
          },
        });
      });
      final dio = fakeDio(fake);
      addTearDown(dio.close);
      final scope = _scope(dio: dio);
      (scope.read(permissionStateProvider.notifier) as _Permissions).grant([
        'saved_location.read',
        if (grant) 'purchase.buy',
      ]);
      final listener = active
          ? scope.listen(advanceMenuProvider, (_, _) {})
          : null;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: const MaterialApp(home: MapScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(attempts, active ? 1 : 0, reason: fake.calls.toString());
      final before = attempts;
      scope.read(_offline.notifier).reconnect();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        attempts - before,
        active && grant ? 1 : 0,
        reason: fake.calls.toString(),
      );
      if (active && grant) {
        final retry = fake.requests.lastWhere(
          (r) => r.path == '/finance/advances',
        );
        expect(retry.uri.queryParameters['context_only'], 'true');
        expect(listener!.read().requireValue, {'advance.buy'});
      }
      listener?.close();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  }

  testWidgets('Пункт финансов на карте независим от доступа к лицевым счетам', (
    tester,
  ) async {
    final scope = _scope();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope,
        child: const MaterialApp(home: MapScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final permissions =
        scope.read(permissionStateProvider.notifier) as _Permissions;
    final organization = scope.read(
      currentOrganizationFunctionProvider.notifier,
    );
    List<MapMenuEntry> entries() =>
        tester.widget<MapFloatingMenu>(find.byType(MapFloatingMenu)).entries;
    const finance = 'Доходы и расходы';
    const documents = 'Документы и оплаты';
    Future<void> check(
      List<String> codes, {
      required bool money,
      bool docs = false,
      bool loaded = true,
    }) async {
      permissions.grant(codes, loaded: loaded);
      await tester.pumpAndSettle();
      final labels = entries().map((entry) => entry.label);
      expect(
        labels.where((label) => label == finance),
        hasLength(money ? 1 : 0),
        reason: codes.toString(),
      );
      expect(labels.contains(documents), docs);
      expect(labels.contains('Отчёты'), docs);
    }

    await check(['finance.read'], money: false, loaded: false);
    await check([], money: false);
    await check(['finance.post'], money: false);
    await check(['account.read'], money: false, docs: true);
    for (final grant in [
      'finance.read',
      'finance.cashier',
      'payroll.read',
      'purchase.create',
      'finance.close',
    ]) {
      await check([grant], money: true);
    }
    await check(['finance.read', 'account.read'], money: true, docs: true);
    organization.set(OrganizationFunction.rso);
    await check(['finance.read', 'account.read'], money: false, docs: true);
    await check(['finance.manage'], money: false);
    organization.set(OrganizationFunction.both);
    await tester.pumpAndSettle();
    entries().singleWhere((entry) => entry.label == finance).onTap!();
    await tester.pumpAndSettle();
    expect(find.byType(FinanceHome), findsOneWidget);
    expect(find.text('Настройки закупок'), findsOneWidget);
    expect(find.text(documents), findsNothing);
    permissions.grant([]);
    await tester.pumpAndSettle();
    expect(find.textContaining('Раздел недоступен'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
