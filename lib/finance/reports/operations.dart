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
            children: [
              _Amount('Поступления', t.income),
              _Amount('Расходы', t.expense),
              _Amount('Изменение с переводами', t.change, signed: true),
              if (report.privacyNote case final note?) Text(note),
              if (showBalances)
                const Text(
                  'Остатки до и после операции учитывают все движения на счёте в порядке регистрации, включая скрытые фильтрами.',
                ),
              if (t.count == 0)
                const Text('Операций за выбранный период не найдено.'),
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
              style: Theme.of(context).textTheme.titleMedium,
            );
            final label = Text('${row.date} · ${row.kind} · ${row.channel}');
            return Card(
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
    const Text('В выборке учтена доля операции'),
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
            FilledButton.tonal(
              onPressed: open,
              child: const Text('Открыть операцию'),
            ),
          ],
        ],
      ),
    );
  }
}
