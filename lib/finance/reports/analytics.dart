part of 'screens.dart';

typedef _Drill = ValueChanged<_Json>;

/// Amounts stay in kopecks until display. Only the relative bar width uses
/// floating point. Signs, values and labels are available without colour.
class _Amount extends StatelessWidget {
  const _Amount(
    this.title,
    this.cents, {
    this.onTap,
    this.signed = false,
    this.strong = false,
    this.scale,
    this.colour,
  });
  final String title;
  final int? cents, scale;
  final bool signed, strong;
  final Color? colour;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final number = cents;
    final value = number == null
        ? 'Не задано'
        : signed
        ? _signed(number)
        : formatMoney(number);
    final amount = Text(
      value,
      textAlign: TextAlign.end,
      style: (strong ? theme.textTheme.titleLarge : theme.textTheme.bodyLarge)
          ?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
    );
    final label = Text(
      title,
      style: strong ? theme.textTheme.titleMedium : theme.textTheme.bodyMedium,
    );
    return Semantics(
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: onTap != null ? 10 : 5),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LayoutBuilder(
                      builder: (context, box) =>
                          box.maxWidth <
                              MediaQuery.textScalerOf(
                                context,
                              ).scale(strong ? 440 : 330)
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [label, amount],
                            )
                          : Row(
                              children: [
                                Expanded(child: label),
                                const SizedBox(width: 8),
                                Flexible(child: amount),
                              ],
                            ),
                    ),
                    if (scale != null && number != null) ...[
                      const SizedBox(height: 4),
                      ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: scale == 0 ? 0 : number.abs() / scale!,
                          minHeight: 8,
                          color: colour,
                          backgroundColor:
                              theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (onTap != null) const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class _Analytics extends StatelessWidget {
  const _Analytics(
    this.report, {
    required this.dimension,
    required this.choose,
    required this.drill,
  });
  final _Report report;
  final String dimension;
  final ValueChanged<String> choose;
  final _Drill drill;

  static const _dimensions = {
    'day': 'По дням',
    'account_id': 'По счетам',
    'house_id': 'По домам',
    'source': 'По источникам',
    'category': 'По статьям',
    'method': 'По способам оплаты',
    'direction': 'По направлениям',
  };

  VoidCallback? _movement(String kind) {
    // When a type is already selected, never silently widen it (e.g. returns).
    if (report.query.containsKey('movement') &&
        report.query['movement'] != kind) {
      return null;
    }
    return () => drill({'movement': kind});
  }

  @override
  Widget build(BuildContext context) {
    final t = report.totals;
    final groups = report.groups[dimension]!;
    final largest = groups
        .where((g) => g.key != null)
        .fold(0, (v, g) => max(v, g.largest));
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: _Panel(
            title: 'Итоги за период',
            children: [
              _Amount(
                'Поступления',
                t.income,
                strong: true,
                onTap: _movement('income'),
              ),
              _Amount(
                'Расходы',
                t.expense,
                strong: true,
                onTap: _movement('expense'),
              ),
              const Divider(),
              _Amount(
                'Изменение с переводами',
                t.change,
                strong: true,
                signed: true,
                onTap: () => drill({}),
              ),
              Text(
                'Возвраты уменьшают поступления и расходы. Внутренние переводы показаны отдельно.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (report.privacyNote case final note?) Text(note),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Обороты и возвраты'),
                children: [
                  _Amount('Поступило до возвратов', t.grossIncome),
                  _Amount('Вернули плательщикам', t.refundIncome),
                  _Amount('Потрачено до возвратов', t.grossExpense),
                  _Amount('Получили обратно', t.refundExpense),
                  if (!report.query.containsKey('movement'))
                    TextButton(
                      onPressed: _movement('refund'),
                      child: const Text('Посмотреть возвраты'),
                    ),
                ],
              ),
              _Amount(
                'Переводы на счета',
                t.incoming,
                onTap: _movement('transfer'),
              ),
              _Amount(
                'Переводы со счетов',
                t.outgoing,
                onTap: _movement('transfer'),
              ),
              if (t.count == 0) ...[
                const Divider(),
                const Text('За выбранный период операций по фильтрам нет.'),
                _Amount('Остаток на начало по счетам', report.check.opening),
                _Amount('На конец по счетам', report.check.closing),
              ],
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Wrap(
              spacing: 6,
              children: [
                for (final item in _dimensions.entries)
                  ChoiceChip(
                    label: Text(item.value),
                    selected: item.key == dimension,
                    onSelected: (_) => choose(item.key),
                  ),
              ],
            ),
          ),
        ),
        if (dimension == 'house_id' || dimension == 'direction')
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                'Одна операция может относиться к нескольким домам или направлениям. '
                'Каждая группа учитывает только свою долю. Общая сумма не удваивается.',
              ),
            ),
          ),
        if (dimension == 'day' && groups.length > 1)
          SliverToBoxAdapter(child: _DailyTrend(groups, drill)),
        SliverList.builder(
          itemCount: groups.length,
          itemBuilder: (context, index) {
            final g = groups[index];
            if (g.key == null) {
              return _Panel(
                children: [
                  _Amount(g.label, g.change, signed: true, strong: true),
                ],
              );
            }
            return _Panel(
              children: [
                TextButton(
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: () => drill(
                    dimension == 'day'
                        ? {'from_date': g.key, 'to_date': g.key}
                        : {dimension: g.key},
                  ),
                  child: Row(
                    children: [
                      Expanded(child: Text('${g.label} · ${g.count}')),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
                _Amount(
                  'Поступления',
                  g.income,
                  scale: largest,
                  colour: Colors.teal,
                ),
                _Amount(
                  'Расходы',
                  g.expense,
                  scale: largest,
                  colour: Colors.deepOrange,
                ),
                if (g.incoming != 0)
                  _Amount('Переводы на счёт', g.incoming, scale: largest),
                if (g.outgoing != 0)
                  _Amount(
                    'Переводы со счёта',
                    g.outgoing,
                    scale: largest,
                    colour: Colors.purple,
                  ),
                _Amount('Изменение', g.change, signed: true),
              ],
            );
          },
        ),
      ],
    );
  }
}
