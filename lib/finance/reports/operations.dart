part of 'screens.dart';

class _Operations extends StatelessWidget {
  const _Operations(
    this.report, {
    required this.rights,
    required this.wide,
    required this.selected,
    required this.select,
    required this.more,
  });

  final _Report report;
  final PermissionSnapshot rights;
  final bool wide;
  final int? selected;
  final ValueChanged<int?> select;
  final VoidCallback? more;

  @override
  Widget build(BuildContext context) {
    final t = report.totals;
    final movements = report.rows.whereType<_Movement>();
    final showBalances = movements.any((r) => r.after != null);
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: _Panel(
            title: 'Вся выборка · ${t.count}',
            icon: Icons.receipt_long_outlined,
            children: [
              _Amount('Поступления', t.income),
              _Amount('Расходы', t.expense),
              _Amount('Изменение с переводами', t.change, signed: true),
              if (report.privacyNote case final note?)
                _Hint(note, icon: Icons.lock_outline_rounded),
              if (showBalances)
                const _Hint(
                  'Остатки до и после операции учитывают все движения по счёту, включая скрытые фильтрами.',
                ),
              if (movements.isNotEmpty)
                _Hint(
                  wide
                      ? 'Выберите строку для просмотра деталей.'
                      : 'Нажмите на операцию, чтобы открыть документ.',
                  icon: Icons.touch_app_outlined,
                ),
              if (t.count == 0)
                const Text('Операций за выбранный период не найдено.'),
              if (t.count == 0)
                const _Hint('Измените период или снимите один из фильтров.'),
            ],
          ),
        ),
        if (wide && movements.isNotEmpty)
          PinnedHeaderSliver(
            child: Material(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const Expanded(child: Text('Дата и основание')),
                    const Expanded(child: Text('Счёт и сверка')),
                    Expanded(
                      child: Text(
                        showBalances ? 'Сумма и остаток' : 'Сумма',
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        SliverList.builder(
          itemCount: report.rows.length,
          itemBuilder: (context, index) {
            final row = report.rows[index];
            if (row is! _Movement) {
              return _Panel(
                children: [
                  _Amount(
                    'Оплата труда',
                    row.amount,
                    signed: true,
                    strong: true,
                  ),
                ],
              );
            }
            final payroll = row.source == 'payroll';
            final open = _openDocument(context, row, rights);
            if (payroll && open == null) return const SizedBox.shrink();
            final expanded = wide && selected == row.id;
            final title = Text(
              payroll ? row.category : '№ ${row.id} · ${row.category}',
              style: Theme.of(context).textTheme.titleMedium,
            );
            final account = Text('${row.account} · ${row.status}');
            final amount = Text(
              row.isShare ? 'Доля ${_signed(row.amount)}' : _signed(row.amount),
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: _flowColour(context, row.amount >= 0),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            );
            final label = Text(
              '${row.date} · ${row.kind} · ${row.channel}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            );
            return Card(
              elevation: 0,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: expanded
                      ? _accent(context)
                      : AppTheme.glassBorder(context),
                ),
              ),
              color: expanded
                  ? Theme.of(context).colorScheme.secondaryContainer
                  : null,
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: InkWell(
                onTap: wide && !payroll
                    ? () => select(expanded ? null : row.id)
                    : open,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: wide
                      ? Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [title, label],
                              ),
                            ),
                            Expanded(child: account),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  amount,
                                  if (row.after case final after?)
                                    Text(
                                      'После ${formatMoney(after)}',
                                      textAlign: TextAlign.end,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                _Badge(
                                  row.amount >= 0
                                      ? Icons.south_west_rounded
                                      : Icons.north_east_rounded,
                                  colour: _flowColour(context, row.amount >= 0),
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: title),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                ),
                              ],
                            ),
                            amount,
                            label,
                            account,
                            ..._entryBalances(row),
                            const Divider(height: 18),
                            ..._details(context, row, rights),
                          ],
                        ),
                ),
              ),
            );
          },
        ),
        if (report.rows.length < t.count)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: _Action(
                'Показать ещё · ${report.rows.length} из ${t.count}',
                more,
                icon: Icons.expand_more_rounded,
                hint: 'Загрузить следующую страницу без изменения итогов',
              ),
            ),
          ),
      ],
    );
  }
}

VoidCallback? _openDocument(
  BuildContext context,
  _Movement row,
  PermissionSnapshot rights,
) {
  if (row.source == 'payroll') {
    if (!_canReadPayroll(rights)) return null;
    return () => Navigator.of(
      context,
    ).pushNamed('/finance/payout-entry', arguments: row.id);
  }
  return () =>
      Navigator.of(context).pushNamed('/finance/entry', arguments: row.id);
}

List<Widget> _entryBalances(_Movement row) => [
  if (row.isShare) ...[
    const _Hint(
      'В выборке учтена доля операции',
      icon: Icons.pie_chart_outline_rounded,
    ),
    _Amount('Полная сумма', row.fullAmount, signed: true),
  ],
  if (row.after case final after?) ...[
    _Amount('До операции', after - row.fullAmount),
    _Amount('После операции', after),
  ],
];

List<Widget> _details(
  BuildContext context,
  _Movement row,
  PermissionSnapshot rights,
) => [
  if (row.description.isNotEmpty) Text(row.description),
  if (row.incident != null)
    if (rights.hasPermission('incident.read'))
      TextButton.icon(
        icon: const Icon(Icons.open_in_new_rounded, size: 16),
        onPressed: () => Navigator.of(
          context,
        ).pushNamed('/finance/incident', arguments: row.incident),
        label: Text('Инцидент № ${row.incident}'),
      )
    else
      Text('Инцидент № ${row.incident}'),
  if (row.house.isNotEmpty) Text(row.house),
  Text('${row.method} · ${row.direction}'),
  Text(
    'Регистрация ${row.registered}',
    style: Theme.of(context).textTheme.bodySmall,
  ),
];

/// The list keeps its width and scroll offset while the selection changes.
class _EntryPane extends StatelessWidget {
  const _EntryPane({required this.row, required this.rights});
  final _Entry? row;
  final PermissionSnapshot rights;

  @override
  Widget build(BuildContext context) {
    final current = row;
    if (current is! _Movement || current.source == 'payroll') {
      return const Align(
        alignment: Alignment.topCenter,
        child: _Panel(
          title: 'Детали операции',
          children: [Text('Выберите операцию в списке слева.')],
        ),
      );
    }
    final open = _openDocument(context, current, rights);
    return SingleChildScrollView(
      key: ValueKey(current.id),
      primary: false,
      child: _Panel(
        title: '№ ${current.id} · ${current.category}',
        children: [
          Text('${current.date} · ${current.status}'),
          Text('${current.account} · ${current.channel}'),
          _Amount(
            current.isShare ? '${current.kind} · Доля' : current.kind,
            current.amount,
            signed: true,
            strong: true,
          ),
          ..._entryBalances(current),
          const Divider(),
          ..._details(context, current, rights),
          if (open != null) ...[
            const SizedBox(height: 12),
            _Action(
              'Открыть операцию',
              open,
              icon: Icons.open_in_new_rounded,
              primary: true,
            ),
          ],
        ],
      ),
    );
  }
}
