part of 'screens.dart';

/// Each pair of bars shares the same scale and baseline. When returns exceed
/// receipts or costs, the corresponding bar extends below the zero line.
class _DailyTrend extends StatelessWidget {
  const _DailyTrend(this.groups, this.drill);

  final List<_Group> groups;
  final _Drill drill;

  @override
  Widget build(BuildContext context) {
    final days = groups.where((g) => g.key != null).toList(growable: false);
    if (days.length < 2) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final receipts = dark ? Colors.tealAccent.shade100 : Colors.teal.shade700;
    final costs = dark ? Colors.orange.shade300 : Colors.deepOrange.shade700;
    final text = MediaQuery.textScalerOf(context);
    final showYear =
        days.first.label.substring(6) != days.last.label.substring(6);
    var top = 0;
    var bottom = 0;
    for (final day in days) {
      top = max(top, max(day.income, day.expense));
      bottom = min(bottom, min(day.income, day.expense));
    }
    if (top == bottom) return const SizedBox.shrink();

    Widget legend(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.square_rounded, color: color, size: 14),
        const SizedBox(width: 4),
        Flexible(child: Text(label, style: theme.textTheme.bodySmall)),
      ],
    );

    const height = 114.0;
    final baseline = height * (top / (top - bottom));
    final axis = theme.colorScheme.outlineVariant;
    Widget bar(int cents, Color color, double x) {
      final length = height * (cents.abs() / (top - bottom));
      return Positioned(
        top: cents < 0 ? baseline : baseline - length,
        left: x,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(cents > 0 ? 3 : 0),
              bottom: Radius.circular(cents < 0 ? 3 : 0),
            ),
          ),
          child: SizedBox(width: 13, height: length),
        ),
      );
    }

    return _Panel(
      title: 'Дни с операциями',
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            legend(receipts, 'Слева поступления'),
            legend(costs, 'Справа расходы'),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final width = max(
              text.scale(showYear ? 96 : 60),
              box.maxWidth / days.length,
            );
            return SizedBox(
              height: height + text.scale(24) + 18,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                primary: false,
                itemExtent: width,
                itemCount: days.length,
                itemBuilder: (_, i) {
                  final day = days[i];
                  final label =
                      '${day.label}. Поступления ${formatMoney(day.income)}. '
                      'Расходы ${formatMoney(day.expense)}.';
                  return Semantics(
                    label: label,
                    button: true,
                    child: Tooltip(
                      message: label,
                      excludeFromSemantics: true,
                      child: InkWell(
                        key: ValueKey('day-${day.key}'),
                        onTap: () =>
                            drill({'from_date': day.key, 'to_date': day.key}),
                        child: ExcludeSemantics(
                          child: Stack(
                            children: [
                              Positioned(
                                top: baseline + 4,
                                left: 0,
                                right: 0,
                                child: ColoredBox(
                                  color: axis,
                                  child: const SizedBox(height: 1),
                                ),
                              ),
                              Positioned(
                                top: 4,
                                height: height,
                                width: width,
                                child: Stack(
                                  children: [
                                    bar(day.income, receipts, width / 2 - 15),
                                    bar(day.expense, costs, width / 2 + 2),
                                  ],
                                ),
                              ),
                              Positioned(
                                top: height + 10,
                                width: width,
                                child: Text(
                                  showYear
                                      ? day.label
                                      : day.label.substring(0, 5),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
        Text(
          'Переводы исключены. Нажмите на день, чтобы открыть его операции.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
