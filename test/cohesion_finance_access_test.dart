import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/finance/journal/screens.dart';
import 'package:teploservice_flutter/finance/purchases/screens.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/theme_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/accountant_help_screen.dart';
import 'package:teploservice_flutter/screens/billing_screen.dart';
import 'package:teploservice_flutter/screens/receipt_generation_screen.dart';
import 'package:teploservice_flutter/screens/settings/settings_catalog.dart';
import 'package:teploservice_flutter/screens/settings/settings_ios_widgets.dart';
import 'package:teploservice_flutter/screens/settings_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/pulse_search/workspace.dart';

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.accountRead: true,
      PermissionKey.financeRead: true,
      PermissionKey.purchaseDocuments: true,
      PermissionKey.pulseSearchRead: true,
    },
  );

  void grant(String permission, bool value) {
    state = state.copyWith(
      permissions: {...state.permissions, permission: value},
    );
  }
}

class _Theme extends ThemeController {
  @override
  ThemePreference build() => ThemePreference.light;
}

class _Api extends FinanceApi {
  _Api(super.dio);
  final paths = <String>[];
  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    paths.add(path);
    return switch (path) {
      '/context' => {
        'today': '2026-03-01',
        'permissions': ['purchase.read'],
      },
      '/purchases' => [],
      '/journal/overview' => {
        'organization_name': 'Учебная УК',
        'today': '2026-03-01',
        'timezone': 'Europe/Moscow',
        'from_date': '2026-03-01',
        'to_date': '2026-03-01',
        'updated_at': '2026-03-01T10:00:00Z',
        'current': {
          'balance_cents': 0,
          'available_cents': 0,
          'restricted_cents': 0,
          'reserved_cents': 0,
          'transit_cents': 0,
          'unconfirmed_count': 0,
        },
        'period': {
          'opening_cents': 0,
          'closing_cents': 0,
          'started_cents': 0,
          'income_cents': 0,
          'expense_cents': 0,
          'change_cents': 0,
          'transfer_cents': 0,
        },
        'attention': {
          'transit_count': 0,
          'bank_count': 0,
          'unallocated_count': 0,
        },
      },
      _ => throw StateError(path),
    };
  }
}

class _Fixture {
  final permissions = _Permissions();
  final dio = Dio();
  final requests = <String>[];
  late final api = _Api(dio);

  Future<void> show(
    WidgetTester t,
    Widget home, {
    RouteFactory? route = financeRoute,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1200, 1400);
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          requests.add(r.path);
          h.resolve(
            Response(
              requestOptions: r,
              statusCode: 200,
              data: r.path.endsWith('/search/catalog')
                  ? {
                      'permissions': [PermissionKey.pulseSearchRead],
                      'sources': [],
                    }
                  : r.path.contains('resource-rules') ||
                        r.path.contains('extra-services')
                  ? {'items': []}
                  : [],
            ),
          );
        },
      ),
    );
    addTearDown(dio.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          isOfflineProvider.overrideWithValue(true),
          dioProvider.overrideWithValue(dio),
          permissionStateProvider.overrideWith(() => permissions),
          tenantSessionProvider.overrideWithValue(1),
          currentOrganizationProvider.overrideWithBuild((_, _) => 1),
          currentOrganizationFunctionProvider.overrideWithBuild(
            (_, _) => OrganizationFunction.uk,
          ),
          financeApiProvider.overrideWithValue(api),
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
        child: MaterialApp(onGenerateRoute: route, home: home),
      ),
    );
    await t.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'Вложенный поиск передаёт исходные параметры и сохраняет запрет финансов',
    (t) async {
      final fixture = _Fixture();
      final calls = <RouteSettings>[];
      final search = find.text('Поиск обращений');
      await fixture.show(
        t,
        PulseSearchWorkspace(
          onDenied: () => fail('Отказ поиска'),
          compose: (_, _, _, _) => const Text('Поиск обращений'),
        ),
        route: (settings) {
          calls.add(settings);
          return financeRoute(settings);
        },
      );
      final nav = Navigator.of(t.element(search));
      for (final (name, id) in [
        ('/finance/payment', 0),
        ('/finance/unknown', 42),
        ('/finance/purchases', 9),
      ]) {
        nav.pushNamed<void>(name, arguments: id);
        await t.pumpAndSettle();
        expect(calls, isNotEmpty);
        expect(calls.last.name, name);
        expect(calls.last.arguments, id);
        expect(find.textContaining('Раздел недоступен'), findsOneWidget);
        expect(fixture.api.paths, isEmpty);
        nav.pop();
        await t.pumpAndSettle();
        expect(search, findsOneWidget);
      }
    },
  );

  testWidgets(
    'Поиск не открывает произвольные маршруты и не обходит снятый обработчик',
    (t) async {
      final fixture = _Fixture();
      final names = <String?>[];
      await fixture.show(
        t,
        PulseSearchWorkspace(
          onDenied: () => fail('Отказ поиска'),
          compose: (_, _, _, _) => const Text('Поиск'),
        ),
        route: (settings) {
          names.add(settings.name);
          return null;
        },
      );
      final nav = Navigator.of(t.element(find.text('Поиск')));
      for (final name in ['/billing', '/finance/bank']) {
        nav.pushNamed<void>(name, arguments: 58);
        await t.pumpAndSettle();
        expect(find.text('Раздел недоступен.'), findsOneWidget);
        nav.pop();
        await t.pumpAndSettle();
        expect(find.text('Поиск'), findsOneWidget);
      }
      expect(names, ['/finance/bank']);
      expect(fixture.api.paths, isEmpty);
    },
  );

  testWidgets('Обзор и ссылка закупок используют одинаковые права УК', (
    t,
  ) async {
    final fixture = _Fixture();
    await fixture.show(t, const OverviewScreen());
    final nav = Navigator.of(t.element(find.byType(OverviewScreen)));
    final button = find.text('Закупки');
    await t.scrollUntilVisible(find.text('Отчёты'), 300);
    expect(button, findsNothing);
    nav.pushNamed<void>('/finance/purchases');
    await t.pumpAndSettle();
    expect(find.textContaining('Раздел недоступен'), findsOneWidget);
    expect(fixture.api.paths, ['/journal/overview']);
    nav.pop();
    await t.pumpAndSettle();
    fixture.permissions.grant(PermissionKey.purchaseRead, true);
    await t.pumpAndSettle();
    expect(button, findsOneWidget);
    await t.ensureVisible(button);
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.byType(PurchasesScreen), findsOneWidget);
    expect(fixture.api.paths, contains('/purchases'));
    nav.pop();
    await t.pumpAndSettle();
    nav.pushNamed<void>('/finance/purchases');
    await t.pumpAndSettle();
    expect(find.byType(PurchasesScreen), findsOneWidget);
    fixture.permissions.grant(PermissionKey.purchaseRead, false);
    await t.pumpAndSettle();
    expect(find.byType(PurchasesScreen), findsNothing);
    expect(find.textContaining('Раздел недоступен'), findsOneWidget);
  });

  for (final (id, name, title, screen) in [
    ('billing_run', 'billing', 'Начисления', BillingScreen),
    ('receipts', 'receipts', 'Квитанции', ReceiptGenerationScreen),
  ]) {
    testWidgets(
      'Сохранённый переход $id из настроек проверяет права повторно',
      (t) async {
        final fixture = _Fixture();
        late List<SettingsCategory> catalog;
        await fixture.show(
          t,
          SettingsScreen(
            catalogBuilder: (categories) {
              catalog = categories;
              return const Scaffold(body: Text('Каталог'));
            },
          ),
        );
        final ctx = t.element(find.text('Каталог'));
        final open = catalog
            .expand((c) => c.allEntries)
            .singleWhere((e) => e.id == id)
            .navigation!;
        fixture.permissions.grant(PermissionKey.accountRead, false);
        fixture.requests.clear();
        open(ctx);
        await t.pumpAndSettle();
        expect(find.byType(screen), findsNothing);
        expect(fixture.requests, isEmpty);
        expect(
          catalog.expand((c) => c.allEntries).where((e) => e.id == id),
          isEmpty,
        );

        // Право отозвано между нажатием и первым кадром новой страницы.
        fixture.permissions.grant(PermissionKey.accountRead, true);
        await t.pumpAndSettle();
        open(ctx);
        fixture.permissions.grant(PermissionKey.accountRead, false);
        await t.pumpAndSettle();
        expect(find.byType(screen), findsNothing);
        expect(fixture.requests, isEmpty);
        expect(Navigator.of(ctx).canPop(), isTrue);
      },
    );

    for (final entry in ['справка', 'настройки', 'поиск']) {
      testWidgets('$entry → $title до и после отзыва account.read', (t) async {
        final fixture = _Fixture();
        final isSearch = entry == 'поиск';
        final help = entry == 'справка';
        await fixture.show(
          t,
          help
              ? const AccountantHelpScreen()
              : SettingsScreen(
                  standaloneCategoryId: isSearch ? null : 'billing',
                ),
        );
        if (isSearch) {
          await t.enterText(
            find.byType(TextField),
            id == 'billing_run' ? 'массовое' : 'массовая печать',
          );
          await t.pumpAndSettle();
        }
        final button = help
            ? find.byKey(ValueKey('accountant_open_$name'))
            : isSearch
            ? find.byWidgetPredicate(
                (w) => w is HighlightedText && w.text == title,
              )
            : find.text(title);
        await t.ensureVisible(button);
        await t.tap(button);
        await t.pumpAndSettle();
        expect(find.byType(screen), findsOneWidget);
        expect(
          fixture.requests,
          contains(
            id == 'billing_run'
                ? '/tariffs/billing-periods'
                : '/receipts/templates',
          ),
        );
        fixture.permissions.grant(PermissionKey.accountRead, false);
        await t.pumpAndSettle();
        expect(find.byType(screen), findsNothing);
        expect(find.textContaining('Нет доступа к разделу'), findsOneWidget);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        fixture.requests.clear();
        if (help) {
          await t.tap(button);
          await t.pumpAndSettle();
          expect(find.byType(AccountantHelpScreen), findsOneWidget);
          expect(find.textContaining('Нет доступа к разделу'), findsOneWidget);
        } else {
          expect(button, findsNothing);
        }
        expect(find.byType(screen), findsNothing);
        expect(fixture.requests, isEmpty);
      });
    }
  }
}
