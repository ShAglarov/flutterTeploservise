part of 'screens.dart';

Color _accent(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xff81bdff)
    : const Color(0xff005cc5);

Color _flowColour(BuildContext context, bool positive) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return positive
      ? (dark ? const Color(0xff63dfbe) : const Color(0xff00745b))
      : (dark ? const Color(0xffffb079) : const Color(0xffac4614));
}

class _Badge extends StatelessWidget {
  const _Badge(this.icon, {this.colour});
  final IconData icon;
  final Color? colour;
  @override
  Widget build(BuildContext context) {
    final tint = colour ?? _accent(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: tint.withValues(alpha: .12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(7),
        child: Icon(icon, size: 19, color: tint),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children, this.title, this.icon});
  final String? title;
  final IconData? icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: theme.cardColor,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
        side: BorderSide(color: AppTheme.glassBorder(context), width: .75),
      ),
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title case final heading?)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    if (icon case final glyph?) ...[
                      _Badge(glyph),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          heading,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text, {this.icon = Icons.info_outline_rounded, this.colour});
  final String text;
  final IconData icon;
  final Color? colour;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: colour ?? _accent(context)),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One tap target per action. Buttons wrap without sharing borders.
class _Action extends StatelessWidget {
  const _Action(
    this.label,
    this.onPressed, {
    this.icon,
    this.hint,
    this.selected,
    this.primary = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final String? hint;
  final bool? selected;
  final bool primary;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = selected == true || primary;
    final tint = active ? Colors.white : _accent(context);
    final content = TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        foregroundColor: tint,
        backgroundColor: onPressed == null
            ? AppTheme.subtleFill(context)
            : active
            ? const Color(0xff0664d3)
            : _accent(context).withValues(
                alpha: theme.brightness == Brightness.dark ? .14 : .075,
              ),
        padding: EdgeInsets.symmetric(
          horizontal: icon == null ? 11 : 12,
          vertical: 8,
        ),
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon case final glyph?) ...[
            Icon(glyph, size: 18),
            const SizedBox(width: 6),
          ],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
    return Semantics(
      selected: selected,
      child: hint == null ? content : Tooltip(message: hint!, child: content),
    );
  }
}

class _Views extends StatelessWidget implements PreferredSizeWidget {
  const _Views(this.selected, this.choose, this.height);
  final _View selected;
  final ValueChanged<_View> choose;
  final double height;

  @override
  Size get preferredSize => Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    const views = {
      _View.chart: ('Аналитика', Icons.bar_chart_rounded),
      _View.entries: ('Операции', Icons.receipt_long_outlined),
      _View.balances: ('Сверка', Icons.fact_check_outlined),
    };
    final width = MediaQuery.sizeOf(context).width;
    final scale = MediaQuery.textScalerOf(context);
    if (width < scale.scale(418) && width >= scale.scale(310)) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
        child: Row(
          spacing: 8,
          children: [
            for (final item in views.entries)
              Expanded(
                child: Semantics(
                  selected: item.key == selected,
                  child: TextButton(
                    onPressed: () => choose(item.key),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        vertical: 4,
                        horizontal: 3,
                      ),
                      minimumSize: const Size(44, 44),
                      backgroundColor: item.key == selected
                          ? const Color(0xff0664d3)
                          : _accent(context).withValues(alpha: .1),
                      foregroundColor: item.key == selected
                          ? Colors.white
                          : _accent(context),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(item.value.$2, size: 18),
                        Text(
                          item.value.$1,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return SizedBox(
      height: height,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        primary: false,
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
        child: Row(
          spacing: 8,
          children: [
            for (final item in views.entries)
              _Action(
                item.value.$1,
                () => choose(item.key),
                selected: item.key == selected,
                icon: item.value.$2,
              ),
          ],
        ),
      ),
    );
  }
}

enum _Destination {
  day,
  house,
  source,
  category,
  reconciliation,
  purchases,
  payroll,
  annual,
}

class _ReportPicker extends ConsumerWidget {
  const _ReportPicker(this.report);
  final _Report report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(permissionStateProvider);
    final options = {
      _Destination.day: (
        Icons.date_range_outlined,
        'Деньги по дням',
        'Динамика поступлений и расходов',
      ),
      _Destination.house: (
        Icons.apartment_rounded,
        'Движение по домам',
        'Доли каждого дома в операциях',
      ),
      _Destination.source: (
        Icons.account_tree_outlined,
        'Источники денег',
        'Касса, банк и другие источники',
      ),
      _Destination.category: (
        Icons.category_outlined,
        'Доходы и расходы по статьям',
        'Из чего складывается каждая сумма',
      ),
      _Destination.reconciliation: (
        Icons.fact_check_outlined,
        'Сверка остатков',
        'Проверка счетов и выписок',
      ),
      if (_PurchaseReport.canRead(rights))
        _Destination.purchases: (
          Icons.shopping_bag_outlined,
          'Смета и факт закупок',
          'Лимиты, экономия и перерасход',
        ),
      if (_canReadPayroll(rights))
        _Destination.payroll: (
          Icons.people_outline_rounded,
          'Расчёты с сотрудниками',
          'Начисления и выплаты',
        ),
      _Destination.annual: (
        Icons.calendar_month_outlined,
        'Годовые отчёты',
        'Выбор года и вида отчёта',
      ),
    };
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Выберите отчёт',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Закрыть',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Text(report.period, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 8),
            for (final entry in options.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Material(
                  color: AppTheme.subtleFill(context),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.pop(context, entry.key),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          _Badge(entry.value.$1),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.value.$2,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                Text(
                                  entry.value.$3,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, size: 20),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

void _showPurchases(BuildContext context, FinanceApi api, _Report report) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _Scoped(
        api,
        _PurchaseReport(api: api, query: report.query, report: report),
      ),
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label, this.icon);
  final String label;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      children: [
        Icon(icon, size: 20, color: _accent(context)),
        const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    ),
  );
}
