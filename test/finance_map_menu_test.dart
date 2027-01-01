import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/management_registry/map_registry.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/widgets/map_floating_menu.dart';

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

void main() {
  testWidgets('Пункт финансов на карте независим от доступа к лицевым счетам', (
    tester,
  ) async {
    final scope = ProviderContainer.test(
      overrides: [
        currentOrganizationProvider.overrideWithBuild((_, _) => 1),
        currentOrganizationFunctionProvider.overrideWithBuild(
          (_, _) => OrganizationFunction.uk,
        ),
        tenantSessionProvider.overrideWithValue(1),
        permissionStateProvider.overrideWith(_Permissions.new),
        financeApiProvider.overrideWithValue(FinanceApi(Dio())),
        isOfflineProvider.overrideWithValue(true),
        appUpdateVersionProvider.overrideWithValue(null),
        registryMapProvider.overrideWithValue(
          RegistryMapSnapshot({
            'date': '2026-03-01',
            'revision': 1,
            'items': [],
          }),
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
    final addresses = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.navigation, (call) async {
      if (call.method == 'routeInformationUpdated') {
        addresses.add((call.arguments as Map)['uri'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.navigation, null),
    );
    entries().singleWhere((entry) => entry.label == finance).onTap!();
    await tester.pumpAndSettle();
    expect(find.byType(FinanceHome), findsOneWidget);
    expect(find.text('Настройки закупок'), findsOneWidget);
    expect(find.text(documents), findsNothing);
    final navigator = Navigator.of(tester.element(find.byType(FinanceHome)));
    for (final name in ['/finance/year', '/finance/shifts']) {
      navigator.push<void>(
        MaterialPageRoute<void>(
          settings: RouteSettings(name: name),
          builder: (_) => const Scaffold(),
        ),
      );
      await tester.pumpAndSettle();
      expect(addresses.last, name);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.byType(FinanceHome), findsOneWidget);
      expect(addresses.last, Navigator.defaultRouteName);
    }
    permissions.grant([]);
    await tester.pumpAndSettle();
    expect(find.textContaining('Раздел недоступен'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
