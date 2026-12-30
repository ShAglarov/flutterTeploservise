import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/permission_key.dart';
import '../services/permission_service.dart';
import '../utils/app_theme.dart';

/// Only the server supplies figures. The local house label is never sent to AI.
@immutable
class FinanceInsightRequest {
  const FinanceInsightRequest(
    this.topic, {
    this.year,
    this.houseId,
    this.houseLabel,
    this.reportVersion,
    this.horizonDays,
    this.from,
    this.to,
    this.fromMenu = false,
  });
  static const route = '/finance/insights';
  final String topic;
  final bool fromMenu;
  final int? year, houseId, reportVersion, horizonDays;
  final String? houseLabel;
  final DateTime? from, to;

  bool allowed(PermissionSnapshot access) {
    final has = access.hasPermission;
    if (!access.isLoaded ||
        (houseLabel != null && houseId == null) ||
        (houseId != null && (topic != 'building_year' || houseId! <= 0)) ||
        (reportVersion != null &&
            (reportVersion! < 1 ||
                year == null ||
                !const {
                  'annual',
                  'activity',
                  'building_year',
                }.contains(topic) ||
                (topic == 'building_year' && houseId == null))) ||
        (horizonDays != null &&
            (topic != 'calendar' || !const {7, 30}.contains(horizonDays)))) {
      return false;
    }
    return switch (topic) {
      'calendar' ||
      'overview' ||
      'journal' ||
      'reports' ||
      'annual' ||
      'activity' ||
      'building_year' => has(PermissionKey.financeRead),
      'accounts' =>
        has(PermissionKey.financeRead) || has(PermissionKey.financeManage),
      'bank' =>
        has(PermissionKey.financeRead) || has(PermissionKey.financeReconcile),
      'receipts' =>
        has(PermissionKey.financeRead) ||
            has(PermissionKey.financeReconcile) ||
            has(PermissionKey.financeCashier),
      'tasks' => PermissionKey.financeKeys.any(has),
      'purchases' => has(PermissionKey.purchaseRead),
      'payroll' => has(PermissionKey.payrollRead),
      _ => false,
    };
  }
}

/// One short hint on the screen. Longer instructions stay in a separate,
/// scrollable sheet and are available without a connection.
class FinanceGuide extends ConsumerWidget {
  const FinanceGuide({
    super.key,
    required this.topic,
    required this.title,
    required this.hint,
    required this.steps,
    this.year,
    this.houseId,
    this.houseLabel,
    this.reportVersion,
    this.horizonDays,
    this.showAi = true,
    this.from,
    this.to,
  });
  final String topic, title, hint;
  final List<String> steps;
  final int? year, houseId, reportVersion, horizonDays;
  final String? houseLabel;
  final DateTime? from, to;
  final bool showAi;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = dark ? const Color(0xff93caff) : const Color(0xff075cb3);
    final violet = dark ? const Color(0xffc7b6ff) : const Color(0xff5836b5);
    final request = FinanceInsightRequest(
      topic,
      year: year,
      houseId: houseId,
      houseLabel: houseLabel,
      reportVersion: reportVersion,
      horizonDays: horizonDays,
      from: from,
      to: to,
    );
    final canAnalyze =
        showAi && request.allowed(ref.watch(permissionStateProvider));
    return Container(
      alignment: AlignmentDirectional.centerStart,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
        border: Border.all(
          color: AppTheme.glassBorder(context),
          width: AppTheme.cardBorderWidth,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              ink.withAlpha(dark ? 21 : 16),
              theme.colorScheme.surface,
            ),
            Color.alphaBlend(violet.withAlpha(8), theme.colorScheme.surface),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            hint,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.33,
            ),
          ),
          if (steps.isNotEmpty || canAnalyze) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (steps.isNotEmpty)
                  _GuideButton(
                    key: ValueKey('finance-help-$topic'),
                    icon: CupertinoIcons.question_circle,
                    label: 'Как это работает',
                    ink: ink,
                    onPressed: () => _help(context),
                  ),
                if (canAnalyze)
                  _GuideButton(
                    key: ValueKey('finance-ai-$topic'),
                    icon: CupertinoIcons.sparkles,
                    label: 'Pulse AI',
                    ink: violet,
                    onPressed: () => Navigator.of(context).pushNamed(
                      FinanceInsightRequest.route,
                      arguments: request,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _help(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 570),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppTheme.sheetCornerRadius),
      ),
    ),
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Закрыть подсказку',
                  icon: const Icon(CupertinoIcons.xmark, size: 18),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            for (final (index, step) in steps.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 16, right: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: AppTheme.subtleFill(context),
                      child: FittedBox(
                        child: Text(
                          '${index + 1}',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        step,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyLarge?.copyWith(height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _GuideButton extends StatelessWidget {
  const _GuideButton({
    super.key,
    required this.icon,
    required this.label,
    required this.ink,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final Color ink;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: ink,
      backgroundColor: ink.withAlpha(24),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      minimumSize: const Size(44, 44),
      shape: const StadiumBorder(),
      visualDensity: VisualDensity.standard,
    ),
    onPressed: onPressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: ink),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
