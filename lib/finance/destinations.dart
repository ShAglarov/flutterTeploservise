import 'package:flutter/material.dart';

import '../models/permission_key.dart';
import '../services/permission_service.dart';

/// Destinations are calculated from the live snapshot. Role names are not grants.
enum MoneyPage {
  overview('Обзор', Icons.account_balance_wallet_outlined),
  journal('Операции', Icons.receipt_long_outlined),
  purchases('Закупки', Icons.shopping_bag_outlined),
  payroll('Сотрудники', Icons.people_outline_rounded),
  tasks('Задачи', Icons.task_alt_rounded),
  tools('Ещё', Icons.more_horiz_rounded),
  shifts('Смены и выдачи', Icons.point_of_sale_outlined),
  bank('Банк и сверка', Icons.account_balance_outlined),
  reports('Отчёты и выгрузка', Icons.bar_chart_rounded),
  accounts('Кассы и счета', Icons.savings_outlined),
  periods('Закрытие периода', Icons.event_available_outlined),
  readiness('Проверка учёта', Icons.fact_check_outlined),
  purchaseSettings('Настройки закупок', Icons.assignment_ind_outlined),
  settings('Настройки учёта', Icons.tune_rounded);

  const MoneyPage(this.label, this.icon);
  final String label;
  final IconData icon;

  bool allowed(PermissionSnapshot rights) {
    final has = rights.hasPermission;
    if (!rights.isLoaded) return false;
    return switch (this) {
      overview || reports => has(PermissionKey.financeRead),
      journal => has(PermissionKey.financeRead),
      purchases => const [
        PermissionKey.purchaseRead,
        PermissionKey.purchaseApprove,
        PermissionKey.purchaseCreate,
        PermissionKey.purchaseBuy,
      ].any(has),
      payroll => const [
        PermissionKey.payrollRead,
        PermissionKey.payrollManage,
        PermissionKey.payrollPay,
        PermissionKey.financeCashier,
      ].any(has),
      shifts => const [
        PermissionKey.financeCashier,
        PermissionKey.financeRead,
        PermissionKey.financeCorrect,
        PermissionKey.financeReconcile,
      ].any(has),
      bank =>
        has(PermissionKey.financeRead) || has(PermissionKey.financeReconcile),
      accounts =>
        has(PermissionKey.financeRead) || has(PermissionKey.financeManage),
      periods =>
        has(PermissionKey.financeClose) || has(PermissionKey.financeReopen),
      purchaseSettings || settings => has(PermissionKey.financeManage),
      readiness =>
        has(PermissionKey.financeRead) &&
            (has(PermissionKey.financeClose) ||
                has(PermissionKey.financeManage)),
      tasks => [
        purchases,
        payroll,
        shifts,
        bank,
      ].any((item) => item.allowed(rights)),
      tools => utilities.any((item) => item.allowed(rights)),
    };
  }

  static const utilities = [
    tasks,
    shifts,
    bank,
    reports,
    accounts,
    periods,
    readiness,
    settings,
    purchaseSettings,
  ];

  static List<MoneyPage> tabs(
    PermissionSnapshot rights, {
    required bool hasUk,
  }) {
    if (!hasUk || !rights.isLoaded) return [];
    final tabs = [
      overview,
      journal,
      purchases,
      payroll,
      tools,
    ].where((page) => page.allowed(rights)).toList();
    if (rights.hasPermission(PermissionKey.financeCashier) &&
        !rights.hasPermission(PermissionKey.financeRead) &&
        !rights.hasPermission(PermissionKey.payrollManage) &&
        !rights.hasPermission(PermissionKey.payrollRead)) {
      tabs.insert(0, shifts);
    }
    if (tabs.contains(tools)) {
      final pages = utilities.where((page) => page.allowed(rights)).toList();
      if (tabs.contains(shifts)) pages.remove(shifts);
      if (pages.length == 1) tabs[tabs.indexOf(tools)] = pages.single;
    }
    return tabs;
  }
}
