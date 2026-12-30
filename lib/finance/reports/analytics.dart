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
    this.icon,
    this.hint,
  });
  final String title;
  final int? cents, scale;
  final bool signed, strong;
  final Color? colour;
  final IconData? icon;
  final String? hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final number = cents;
    final value = number == null
        ? 'Нет данных'
        : signed
        ? _signed(number)
        : formatMoney(number);
    final amount = Text(
      value,
      textAlign: TextAlign.end,
      style: (strong ? theme.textTheme.titleLarge : theme.textTheme.bodyLarge)
          ?.copyWith(
            color: strong ? colour : null,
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
      hint: hint,
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: onTap != null ? 10 : 5),
          child: Row(
            children: [
              if (icon case final glyph?) ...[
                _Badge(glyph, colour: colour),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LayoutBuilder(
                      builder: (context, box) =>
                          box.maxWidth <
                              MediaQuery.textScalerOf(
                                context,
                              ).scale(strong ? 284 : 274)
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
    required this.anchor,
    required this.dimension,
    required this.choose,
    required this.drill,
  });
  final _Report report;
  final String dimension;
  final Key anchor;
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
    final groups = report.groups[dimension] ?? const <_Group>[];
    final visible = groups.where((g) => g.key != null).toList(growable: false);
    final largest = visible.fold(0, (v, g) => max(v, g.largest));
    final summary = _Panel(
      title: 'Итоги за период',
      children: [
        _Amount(
          'Поступления',
          t.income,
          strong: true,
          icon: Icons.south_west_rounded,
          colour: _flowColour(context, true),
          hint: 'Открыть все поступления с возвратами',
          onTap: _movement('income'),
        ),
        _Amount(
          'Расходы',
          t.expense,
          strong: true,
          icon: Icons.north_east_rounded,
          colour: _flowColour(context, false),
          hint: 'Открыть все расходы с возвратами',
          onTap: _movement('expense'),
        ),
        const Divider(),
        _Amount(
          'Изменение с переводами',
          t.change,
          strong: true,
          icon: Icons.swap_horiz_rounded,
          hint: 'Открыть операции за период',
          signed: true,
          onTap: () => drill({}),
        ),
        if (report.privacyNote case final note?)
          _Hint(note, icon: Icons.lock_outline_rounded),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Обороты и возвраты'),
          subtitle: Text(
            'Как рассчитан итог',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          children: [
            const _Hint(
              'Из поступлений и расходов уже вычтены возвраты. Переводы между своими счетами показаны отдельно.',
            ),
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
        if (t.incoming != 0 ||
            t.outgoing != 0 ||
            report.query['movement'] == 'transfer') ...[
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
        ],
        if (t.count == 0) ...[
          const Divider(),
          const Text('За выбранный период операций по фильтрам нет.'),
          const _Hint('Увеличьте период или сбросьте фильтры выше.'),
          _Amount('Остаток на начало по счетам', report.check.opening),
          _Amount('На конец по счетам', report.check.closing),
        ],
        const Divider(height: 18),
        Padding(
          key: anchor,
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Разобрать итог',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in _dimensions.entries)
                    _Action(
                      item.value,
                      () => choose(item.key),
                      selected: item.key == dimension,
                    ),
                ],
              ),
              for (final total in groups.where((group) => group.key == null))
                _Amount(
                  total.label,
                  total.change,
                  signed: true,
                  strong: true,
                  icon: Icons.lock_outline_rounded,
                  hint: 'Итог без детализации',
                ),
              if (groups.isEmpty)
                const _Hint(
                  'Нет операций для этой группы. Выберите другой период или измените фильтры.',
                )
              else if (visible.isNotEmpty)
                const _Hint(
                  'Нажмите на название группы, чтобы увидеть её операции.',
                  icon: Icons.touch_app_outlined,
                ),
            ],
          ),
        ),
      ],
    );
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              summary,
              if (dimension == 'house_id' || dimension == 'direction')
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: _Hint(
                    'Каждая группа учитывает только свою долю. Общая сумма не удваивается.',
                    icon: Icons.pie_chart_outline_rounded,
                  ),
                ),
              if (dimension == 'day' && visible.length > 1)
                _DailyTrend(visible, drill),
            ],
          ),
        ),
        SliverList.builder(
          itemCount: visible.length,
          itemBuilder: (context, index) {
            final g = visible[index];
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
                  colour: _flowColour(context, true),
                ),
                _Amount(
                  'Расходы',
                  g.expense,
                  scale: largest,
                  colour: _flowColour(context, false),
                ),
                if (g.incoming != 0)
                  _Amount('Переводы на счёт', g.incoming, scale: largest),
                if (g.outgoing != 0)
                  _Amount(
                    'Переводы со счёта',
                    g.outgoing,
                    scale: largest,
                    colour: _accent(context),
                  ),
                const Divider(height: 18),
                _Amount('Изменение', g.change, signed: true),
              ],
            );
          },
        ),
      ],
    );
  }
}
