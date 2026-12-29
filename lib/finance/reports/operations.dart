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
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: _Panel(
            title: 'Вся выборка · ${t.count}',
            children: [
              _Amount('Поступления', t.income),
              _Amount('Расходы', t.expense),
              _Amount('Изменение с переводами', t.change, signed: true),
              if (t.count > 0)
                const Text(
                  'Остатки до и после операции учитывают все движения на счёте в порядке регистрации, включая скрытые фильтрами.',
                )
              else
                const Text('Операций за выбранный период не найдено.'),
            ],
          ),
        ),
        if (wide && t.count != 0)
          PinnedHeaderSliver(
            child: Material(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 28, vertical: 8),
                child: Row(
                  children: [
                    Expanded(child: Text('Дата и основание')),
                    Expanded(child: Text('Счёт и сверка')),
                    Expanded(
                      child: Text('Сумма и остаток', textAlign: TextAlign.end),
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
            final payroll = row.source == 'payroll';
            final open = _openDocument(context, row, rights);
            final expanded = wide && selected == row.id;
            final title = Text(
              payroll ? row.category : '№ ${row.id} · ${row.category}',
              style: Theme.of(context).textTheme.titleMedium,
            );
            final account = Text('${row.account} · ${row.status}');
            final amount = Text(
              row.isShare ? 'Доля ${_signed(row.amount)}' : _signed(row.amount),
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleMedium,
            );
            final after = Text(
              'После ${formatMoney(row.after)}',
              textAlign: TextAlign.end,
            );
            final label = Text('${row.date} · ${row.kind} · ${row.channel}');
            return Card(
              color: expanded
                  ? Theme.of(context).colorScheme.secondaryContainer
                  : null,
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: InkWell(
                onTap: wide ? () => select(expanded ? null : row.id) : open,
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
                                children: [amount, after],
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            title,
                            amount,
                            label,
                            account,
                            ..._entryBalances(row),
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
            child: TextButton(
              onPressed: more,
              child: Text('Показать ещё · ${report.rows.length} из ${t.count}'),
            ),
          ),
      ],
    );
  }
}

VoidCallback? _openDocument(
  BuildContext context,
  _Entry row,
  PermissionSnapshot rights,
) {
  if (row.source == 'payroll') {
    return rights.hasPermission('payroll.read')
        ? () => Navigator.of(context).pushNamed('/finance/payroll')
        : null;
  }
  return () =>
      Navigator.of(context).pushNamed('/finance/entry', arguments: row.id);
}

List<Widget> _entryBalances(_Entry row) => [
  if (row.isShare) ...[
    const Text('В выборке учтена доля операции'),
    _Amount('Полная сумма', row.fullAmount, signed: true),
  ],
  _Amount('До операции', row.before),
  _Amount('После операции', row.after),
];

List<Widget> _details(
  BuildContext context,
  _Entry row,
  PermissionSnapshot rights,
) => [
  if (row.description.isNotEmpty) Text(row.description),
  if (row.incident != null)
    if (rights.hasPermission('incident.read'))
      TextButton(
        onPressed: () => Navigator.of(
          context,
        ).pushNamed('/finance/incident', arguments: row.incident),
        child: Text('Инцидент № ${row.incident}'),
      )
    else
      Text('Инцидент № ${row.incident}'),
  if (row.house.isNotEmpty) Text(row.house),
  Text('${row.method} · ${row.direction}'),
  Text('Регистрация ${row.registered}'),
];

/// The list keeps its width and scroll offset while the selection changes.
class _EntryPane extends StatelessWidget {
  const _EntryPane({required this.row, required this.rights});
  final _Entry? row;
  final PermissionSnapshot rights;

  @override
  Widget build(BuildContext context) {
    final current = row;
    if (current == null) {
      return const Align(
        alignment: Alignment.topCenter,
        child: _Panel(
          title: 'Детали операции',
          children: [Text('Выберите операцию в списке слева.')],
        ),
      );
    }
    final payroll = current.source == 'payroll';
    final open = _openDocument(context, current, rights);
    return SingleChildScrollView(
      key: ValueKey(current.id),
      primary: false,
      child: _Panel(
        title: payroll
            ? current.category
            : '№ ${current.id} · ${current.category}',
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
            FilledButton.tonal(
              onPressed: open,
              child: Text(
                payroll ? 'Расчёты с сотрудниками' : 'Открыть операцию',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
