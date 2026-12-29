part of 'screens.dart';

enum _View {
  summary('Итоги'),
  directions('Направления'),
  houses('Дома'),
  categories('Статьи'),
  months('Месяцы');

  const _View(this.title);
  final String title;
}

class _Preview extends StatefulWidget {
  const _Preview(
    this.data, {
    required this.status,
    required this.onYear,
    required this.canExport,
    required this.onSave,
  });

  final _Report data;
  final Widget status;
  final ValueChanged<int?>? onYear;
  final bool canExport;
  final VoidCallback? onSave;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  _View _view = _View.summary;

  @override
  Widget build(BuildContext context) {
    final report = widget.data;
    final theme = Theme.of(context);
    final groups = switch (_view) {
      _View.directions => report.directions,
      _View.categories => report.categories,
      _View.months => report.months,
      _ => const <_Group>[],
    };
    final houses = _view == _View.houses;
    final rows = houses ? report.houses.length : groups.length;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                widget.status,
                Text(
                  'Финансово-хозяйственная деятельность',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(report.name, style: theme.textTheme.titleMedium),
                Text(report.period),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    DropdownButton<int>(
                      value: report.year,
                      menuMaxHeight: 360,
                      items: [
                        for (var year = report.lastYear; year >= 1900; year--)
                          DropdownMenuItem(
                            value: year,
                            child: Text('$year год'),
                          ),
                      ],
                      onChanged: widget.onYear,
                    ),
                    if (widget.canExport)
                      FilledButton.icon(
                        onPressed: widget.onSave,
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Сохранить PDF'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  report.complete
                      ? 'Полная кассовая история'
                      : 'Неполная кассовая история',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: report.complete
                        ? theme.colorScheme.primary
                        : theme.colorScheme.error,
                  ),
                ),
                for (final warning in report.warnings)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(warning, style: theme.textTheme.bodySmall),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final view in _View.values)
                      ChoiceChip(
                        label: Text(view.title),
                        showCheckmark: false,
                        selected: _view == view,
                        onSelected: (_) => setState(() => _view = view),
                      ),
                  ],
                ),
                if (houses || _view == _View.directions)
                  Text(
                    'Оплата труда входит в общие расходы организации. По домам и направлениям её не распределяем.',
                    style: theme.textTheme.bodySmall,
                  ),
                if (_view != _View.summary)
                  Text(
                    rows == 0
                        ? 'За период нет данных.'
                        : 'Суммы после возвратов. Каждая группа учитывает только свою долю движения.',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
        if (_view == _View.summary)
          SliverToBoxAdapter(child: _Summary(report))
        else
          SliverList.builder(
            key: ValueKey(_view),
            itemCount: rows,
            itemBuilder: (_, index) {
              if (houses) return _HouseCard(report.houses[index]);
              final group = groups[index];
              return _Panel(group.label, _flows(group));
            },
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.data);
  final _Report data;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(
      children: [
        _Panel('Движение денег', [
          const Text(
            'Кассовый метод. Поступления и выплаты показаны после возвратов. Изменение денег не является бухгалтерской прибылью.',
          ),
          if (!data.hasMovements) const Text('За период нет движений.'),
          const Divider(),
          ..._flows(data.totals, summary: true),
        ]),
        _Panel('Остатки организации и сверка', [
          _Amount('На начало периода', data.opening),
          _Amount('Старт новых счетов', data.added),
          _Amount('Изменение с переводами', data.totals.change),
          const Divider(),
          _Amount('На конец периода', data.closing, strong: true),
          _Amount('Расхождение на сегодня', data.difference),
          Text(
            'Сравниваем текущий остаток с расчётом за всю историю счетов.',
            style: small,
          ),
        ]),
        _Panel('Начисления', [
          _Amount('По платёжным документам', data.accrued),
          Text(data.accrualNote, style: small),
        ]),
        _Panel('Сведения об отчёте', [
          if (data.requisites.isNotEmpty) Text(data.requisites),
          Text('Сформирован ${data.updated} по времени организации.'),
        ]),
      ],
    );
  }
}

List<Widget> _flows(_Flow flow, {bool summary = false}) => [
  _Amount('Поступления', flow.income),
  _Amount('Выплаты', flow.expense),
  if (flow is _Month)
    _Amount('В том числе оплата труда по организации', flow.payroll),
  if (summary || flow.incoming != 0 || flow.outgoing != 0) ...[
    _Amount('Внутренние переводы на счета', flow.incoming),
    _Amount('Внутренние переводы со счетов', flow.outgoing),
  ],
  _Amount('Изменение денег', flow.change, strong: true),
  ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: const Text('Обороты и возвраты'),
    children: [
      _Amount('Поступило до возвратов', flow.grossIncome),
      _Amount('Вернули плательщикам', flow.refundIncome),
      _Amount('Выплатили до возвратов', flow.grossExpense),
      _Amount('Получили обратно', flow.refundExpense),
    ],
  ),
];

class _HouseCard extends StatelessWidget {
  const _HouseCard(this.house);
  final _House house;

  @override
  Widget build(BuildContext context) => _Panel(house.label, [
    ..._flows(house.totals),
    if (house.maintenance.grossIncome != 0 ||
        house.maintenance.refundIncome != 0)
      _Amount(
        'В том числе ТО по чекам без направления',
        house.maintenance.income,
      ),
    _Amount('Начислено отдельно от движения денег', house.accrued),
    if (house.accruals.isNotEmpty)
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: const Text('Начисления по видам услуг'),
        children: [
          for (final charge in house.accruals) ...[
            Text(
              '${charge.label} · месяцев с документами — ${charge.months}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            for (final item in charge.amounts.entries)
              _Amount(item.key, item.value),
            _Amount('С учётом перерасчётов', charge.total, strong: true),
            const Divider(),
          ],
        ],
      ),
    for (final (label, items) in [
      ('Направления', house.directions),
      ('В том числе услуги УК', house.services),
    ])
      if (items.isNotEmpty)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          title: Text(label),
          children: [
            for (final item in items) ...[
              Text(item.label, style: Theme.of(context).textTheme.titleSmall),
              _Amount('Поступления', item.income),
              _Amount('Выплаты', item.expense),
              const Divider(),
            ],
          ],
        ),
  ]);
}

class _Panel extends StatelessWidget {
  const _Panel(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );
}

class _Amount extends StatelessWidget {
  const _Amount(this.label, this.cents, {this.strong = false});

  final String label;
  final int? cents;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(label),
          Text(
            cents == null ? 'Нет данных' : formatMoney(cents!),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
              fontWeight: strong ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ],
      ),
    ),
  );
}
