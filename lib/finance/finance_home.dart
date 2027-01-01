import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/permission_key.dart';
import '../screens/incident_detail_screen.dart';
import '../screens/cashier_detail/cashier_detail_screen.dart';
import '../services/permission_service.dart';
import '../services/tenant_service.dart';
import 'advances/assist_links.dart';
import 'advances/assist_navigation.dart';
import 'bank/screens.dart';
import 'destinations.dart';
import 'finance_api.dart';
import 'finance_calendar.dart';
import 'route_arguments.dart';
import 'reports/rso.dart';
import 'tasks/obligations.dart';
import 'finance_guide.dart';
import 'finance_insights.dart';
import 'finance_links.dart';
import 'finance_sync.dart';
import 'finance_setup.dart';
import 'finance_policy.dart';
import 'year_reports.dart';
import 'annual/screens.dart' show AnnualReportScreen;
import 'activity/screens.dart' show ActivityReportScreen;
import 'building_year/screens.dart' show BuildingYearScreen;
import 'journal/screens.dart';
import 'payroll/screens.dart';
import 'payroll/payments.dart';
import 'purchases/screens.dart';
import 'receipts/screens.dart';
import 'tasks/screens.dart';
import 'cash_desks.dart';
import 'reports/screens.dart' as finance;

Route<dynamic>? financeRoute(RouteSettings settings) {
  final path = settings.name;
  if (path == null || !path.startsWith('/finance/')) return null;
  if (path.startsWith(advancePath)) {
    final target = AdvanceTarget.parse(settings);
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (_) =>
          target == null ? const _Denied() : AdvanceDestination(target),
    );
  }
  final arg = settings.arguments;
  final record = FinanceRecord.parse(path, arg);
  final id = arg is int && arg > 0 ? arg : record?.id;
  final period = arg is FinancePeriod ? arg : null;
  final calendar = arg is PayrollSource ? arg : null;
  final page = switch (path) {
    '/finance/entry' || '/finance/journal' => MoneyPage.journal,
    '/finance/purchase' || '/finance/purchases' => MoneyPage.purchases,
    '/finance/employee' ||
    '/finance/payout-entry' ||
    '/finance/payout' ||
    '/finance/payroll' => MoneyPage.payroll,
    '/finance/payment' ||
    '/finance/receipt' ||
    '/finance/cash-year' ||
    '/finance/shifts' => MoneyPage.shifts,
    '/finance/bank' => MoneyPage.bank,
    '/finance/calendar' ||
    '/finance/obligations' ||
    '/finance/rso' ||
    '/finance/annual' ||
    '/finance/activity' ||
    '/finance/building-year' ||
    '/finance/year' ||
    '/finance/cash-desks' ||
    '/finance/reports' => MoneyPage.reports,
    '/finance/accounts' => MoneyPage.accounts,
    '/finance/periods' => MoneyPage.periods,
    '/finance/overview' => MoneyPage.overview,
    '/finance/purchaseSettings' => MoneyPage.purchaseSettings,
    '/finance/tasks' => MoneyPage.tasks,
    '/finance/bank-routing' ||
    '/finance/policy' ||
    '/finance/settings' => MoneyPage.settings,
    '/finance/readiness' => MoneyPage.readiness,
    _ => null,
  };
  final requiresId = const {
    '/finance/entry',
    '/finance/employee',
    '/finance/payout-entry',
    '/finance/payout',
    '/finance/payment',
    '/finance/document',
    '/finance/purchase',
    '/finance/incident',
    '/finance/receipt',
  }.contains(path);
  return MaterialPageRoute<void>(
    settings: settings,
    builder: (_) => _SessionBoundary(
      builder: (access) {
        if (path == FinanceAnalysisMenu.route &&
            FinanceAnalysisMenu.available(access)) {
          return FinanceAnalysisMenu(access);
        }
        if (path == FinanceInsightRequest.route &&
            arg is FinanceInsightRequest &&
            arg.allowed(access)) {
          return FinanceInsightsScreen(arg);
        }
        if (requiresId && id == null) return const _Denied();
        if (arg is FinanceRecord && record == null) return const _Denied();
        if (arg is CashJournalTarget &&
            (path != '/finance/journal' ||
                arg.desk <= 0 ||
                !arg.period.valid)) {
          return const _Denied();
        }
        if (period != null) {
          final annual = const {
            '/finance/annual',
            '/finance/activity',
            '/finance/building-year',
          }.contains(path);
          if (!period.valid ||
              (annual && period.year == null) ||
              (annual && path != '/finance/activity' && period.year! < 2025) ||
              (!annual &&
                  !const {
                    '/finance/journal',
                    '/finance/cash-desks',
                    '/finance/overview',
                    '/finance/reports',
                  }.contains(path))) {
            return const _Denied();
          }
        }
        if (calendar != null &&
            (path != '/finance/payroll' ||
                calendar.sourceId <= 0 ||
                !access.hasPermission(PermissionKey.payrollRead))) {
          return const _Denied();
        }
        if (path == '/finance/counts' &&
            access.hasPermission(PermissionKey.financeCashier)) {
          return const AccountsScreen();
        }
        if (path == '/finance/document' &&
            access.hasPermission(PermissionKey.accountRead)) {
          return CashierDetailScreen(docId: id!);
        }
        if (path == '/finance/incident' &&
            access.hasPermission(PermissionKey.incidentRead)) {
          return IncidentDetailScreen(incidentId: id!);
        }
        if ((path == '/finance/employee' || path == '/finance/payout-entry') &&
            ![
              PermissionKey.payrollRead,
              PermissionKey.payrollPay,
              PermissionKey.payrollManage,
            ].any(access.hasPermission)) {
          return const _Denied();
        }
        if (page == null || !page.allowed(access)) return const _Denied();
        if (record != null) {
          return switch (record) {
            ReceiptTarget(:final id) => CashReceiptScreen(paymentId: id),
            PayoutTarget(:final id) => PayrollScreen(paymentId: id),
            PayoutEntryTarget(:final id) => PayrollPaymentsScreen(entryId: id),
          };
        }
        return switch (path) {
          '/finance/cash-desks' => CashDesksScreen(initial: period),
          '/finance/bank-routing' => const CashDesksScreen(settings: true),
          '/finance/policy' => const FinancePolicy(),
          '/finance/calendar' => FinanceCalendar(
            initialDays: id == 30 ? 30 : 7,
          ),
          '/finance/obligations' => ObligationsScreen(obligationId: id),
          '/finance/rso' => RsoReconciliationScreen(invoiceId: id),
          '/finance/annual' => AnnualReportScreen(initialYear: period?.year),
          '/finance/activity' => ActivityReportScreen(
            initialYear: period?.year,
          ),
          '/finance/building-year' => BuildingYearScreen(
            initialYear: period?.year,
          ),
          '/finance/year' => YearReports(
            canManage: access.hasPermission(PermissionKey.financeManage),
            canExport: access.hasPermission(PermissionKey.financeExport),
          ),
          '/finance/entry' => JournalScreen(entryId: id),
          '/finance/bank' => BankScreen(candidateId: id),
          '/finance/cash-year' => const CashYearScreen(),
          '/finance/shifts' => CashShiftsScreen(shiftId: id),
          '/finance/journal' => JournalScreen(
            accountId: arg is CashJournalTarget ? arg.desk : id,
            filters: arg is CashJournalTarget
                ? arg.period.filters
                : period?.filters ?? const {},
          ),
          '/finance/overview' => OverviewScreen(
            initial: period?.filters ?? const {},
          ),
          '/finance/reports' => finance.ReportsScreen(
            initial: period?.filters ?? const {},
          ),
          '/finance/payroll' => PayrollScreen(source: calendar),
          '/finance/employee' => PayrollScreen(userId: id),
          '/finance/purchase' => PurchasesScreen(purchaseId: id),
          _ => _screen(page, access),
        };
      },
    ),
  );
}

Widget _screen(MoneyPage page, PermissionSnapshot rights) => switch (page) {
  MoneyPage.overview => const OverviewScreen(),
  MoneyPage.journal => const JournalScreen(),
  MoneyPage.purchases => const PurchasesScreen(),
  MoneyPage.payroll => const PayrollScreen(),
  MoneyPage.tasks => const FinanceTasksScreen(),
  MoneyPage.tools => _Tools(rights),
  MoneyPage.accounts => const AccountsScreen(),
  MoneyPage.periods => const PeriodsScreen(),
  MoneyPage.shifts => const CashShiftsScreen(),
  MoneyPage.bank => const BankScreen(),
  MoneyPage.reports => const finance.ReportsScreen(),
  MoneyPage.readiness => const FinanceSetup(readiness: true),
  MoneyPage.purchaseSettings => const PurchaseSettingsScreen(),
  MoneyPage.settings => const FinanceSetup(),
};

class FinanceHome extends StatelessWidget {
  const FinanceHome({super.key, this.initial});

  // The host opens from the map or the settings catalog, both at "/".
  // Flutter skips unnamed routes when reporting pops to the browser. Give
  // the host its original address so a closed report or shift cannot linger.
  static const hostSettings = RouteSettings(name: Navigator.defaultRouteName);

  final MoneyPage? initial;
  @override
  Widget build(BuildContext context) => _SessionBoundary(
    allowAdvances: initial == null,
    builder: (access) => _Tabs(access: access, initial: initial),
  );
}

/// A route belongs to the identity that opened it, including a re-login to
/// the same organization. Never reinterpret an old document ID in a new session.
class _SessionBoundary extends ConsumerStatefulWidget {
  const _SessionBoundary({required this.builder, this.allowAdvances = false});
  final bool allowAdvances;
  final Widget Function(PermissionSnapshot) builder;
  @override
  ConsumerState<_SessionBoundary> createState() => _SessionBoundaryState();
}

class _SessionBoundaryState extends ConsumerState<_SessionBoundary> {
  late final int? org = ref.read(currentOrganizationProvider);
  late final int session = ref.read(tenantSessionProvider);
  @override
  Widget build(BuildContext context) {
    final activeOrg = ref.watch(currentOrganizationProvider);
    final current = ref.watch(tenantSessionProvider);
    final hasUk = ref.watch(currentOrganizationFunctionProvider).hasUk;
    final rights = ref.watch(permissionStateProvider);
    if (org == null || activeOrg != org || current != session) {
      return const _Denied();
    }
    if (MoneyPage.tabs(rights, hasUk: hasUk).isEmpty) {
      if (!widget.allowAdvances) return const _Denied();
      final grants = ref.watch(advanceMenuProvider);
      if (grants.isLoading) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (grants.asData?.value.isNotEmpty != true) return const _Denied();
      return const AdvanceDestination(AdvanceTarget.home);
    }
    final api = ref.watch(financeApiProvider);
    api.startFinanceSync();
    final sync = financeSyncFor(api);
    final child = KeyedSubtree(
      key: ObjectKey(api),
      child: widget.builder(rights),
    );
    if (sync == null) return child;
    return ListenableBuilder(
      listenable: sync,
      child: child,
      builder: (_, c) => sync.denied ? const _Denied() : c!,
    );
  }
}

class _Denied extends StatelessWidget {
  const _Denied();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Финансы')),
    body: const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Раздел недоступен. Проверьте организацию и права доступа.',
        ),
      ),
    ),
  );
}

class _Tabs extends ConsumerStatefulWidget {
  const _Tabs({required this.access, this.initial});
  final PermissionSnapshot access;
  final MoneyPage? initial;
  @override
  ConsumerState<_Tabs> createState() => _TabsState();
}

class _TabsState extends ConsumerState<_Tabs> {
  bool advancesSelected = false;
  late MoneyPage? selected = widget.initial;
  JournalPosition journal = JournalPosition();

  @override
  void didUpdateWidget(_Tabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.access, oldWidget.access)) {
      journal = JournalPosition();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = MoneyPage.tabs(widget.access, hasUk: true);
    final index = pages.indexOf(selected ?? pages.first);
    final advances = advanceMenu(ref).isNotEmpty;
    final count = pages.length + (advances ? 1 : 0);
    final current = advances && advancesSelected
        ? pages.length
        : (index < 0 ? 0 : index);
    final content = current == pages.length
        ? const AdvanceDestination(AdvanceTarget.home)
        : pages[current] == MoneyPage.journal
        ? JournalScreen(key: ObjectKey(journal), position: journal)
        : _screen(pages[current], widget.access);
    String label(MoneyPage p) {
      if (p == MoneyPage.shifts) return 'Смены';
      if (p == MoneyPage.payroll &&
          ![
            PermissionKey.payrollManage,
            PermissionKey.payrollRead,
            PermissionKey.payrollPay,
          ].any(widget.access.hasPermission)) {
        return 'Выплаты';
      }
      return p.label;
    }

    if (count == 1) return content;
    void change(int i) {
      if (i == current) return;
      // Switching tabs must respect nested forms and pending payment checks.
      // Unlike Navigator.pop, replacing the subtree would bypass PopScope.
      if (ModalRoute.of(context)?.popDisposition ==
          RoutePopDisposition.doNotPop) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Сначала завершите текущее действие или вернитесь к списку.',
            ),
          ),
        );
        return;
      }
      FocusScope.of(context).unfocus();
      setState(() {
        advancesSelected = i == pages.length;
        if (!advancesSelected) selected = pages[i];
      });
    }

    final wide = MediaQuery.sizeOf(context).width >= 960;
    final slot = MediaQuery.sizeOf(context).width / count;
    final palette = Theme.of(context).colorScheme;
    final activeColor = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xff90caff)
        : const Color(0xff075cb3);
    final compact =
        slot < 62 || MediaQuery.textScalerOf(context).scale(12) > 15;
    // Keep the content at a stable position when rotating or resizing a window.
    return Scaffold(
      body: Row(
        children: [
          if (wide)
            SafeArea(
              child: NavigationRail(
                selectedIndex: current,
                onDestinationSelected: change,
                indicatorColor: activeColor.withAlpha(28),
                labelType: NavigationRailLabelType.all,
                scrollable: true,
                destinations: [
                  for (final p in pages)
                    NavigationRailDestination(
                      selectedIcon: Icon(p.icon, color: activeColor),
                      icon: Icon(p.icon),
                      label: Text(label(p)),
                    ),
                  if (advances)
                    const NavigationRailDestination(
                      icon: Icon(Icons.request_quote_outlined),
                      label: Text('Подотчёт'),
                    ),
                ],
              ),
            ),
          if (wide) const VerticalDivider(width: 1),
          Expanded(
            key: ValueKey(
              current == pages.length ? advancePath : pages[current],
            ),
            child: content,
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              indicatorColor: activeColor.withAlpha(28),
              labelTextStyle: WidgetStateProperty.resolveWith(
                (states) => Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: slot < 82 ? 10.5 : 11.5,
                  color: states.contains(WidgetState.selected)
                      ? activeColor
                      : palette.onSurfaceVariant,
                  fontWeight: states.contains(WidgetState.selected)
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
              selectedIndex: current,
              onDestinationSelected: change,
              labelBehavior: compact
                  ? NavigationDestinationLabelBehavior.onlyShowSelected
                  : NavigationDestinationLabelBehavior.alwaysShow,
              destinations: [
                for (final p in pages)
                  NavigationDestination(
                    selectedIcon: Icon(p.icon, color: activeColor),
                    icon: Icon(p.icon),
                    label: slot < 75 && label(p) == 'Сотрудники'
                        ? 'Штат'
                        : label(p),
                    tooltip: p.label,
                  ),
                if (advances)
                  const NavigationDestination(
                    icon: Icon(Icons.request_quote_outlined),
                    label: 'Подотчёт',
                    tooltip: advanceTitle,
                  ),
              ],
            ),
    );
  }
}

class _Tools extends ConsumerWidget {
  const _Tools(this.access);
  final PermissionSnapshot access;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Финансы')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FinanceSyncBar(api: ref.watch(financeApiProvider)),
                FinanceTools(access),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
