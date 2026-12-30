part of 'screens.dart';

class _Periods extends StatelessWidget {
  const _Periods(this.report);
  final _Report report;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (report.periods.isEmpty) const Text('Журнал за период ещё не закрыт.'),
      for (final p in report.periods)
        Text(
          '№ ${p['id']} · ${p['active'] == true ? 'Закрыто' : 'Открыто повторно'} по ${_date(p['through'])}',
        ),
    ],
  );
}

class _Evidence extends StatelessWidget {
  const _Evidence(this.data);
  final _Report data;

  @override
  Widget build(BuildContext context) {
    final names = {for (final house in data.houses) house.id: house.label};
    return _Panel('Источники и доли', [
      _Periods(data),
      const Divider(),
      const Text(
        'Без привязки к дому после возвратов. Оплата труда и переводы сюда не входят.',
      ),
      _Amount('Поступления без дома', data.unallocated!.income),
      _Amount('Выплаты без дома', data.unallocated!.expense),
      if (data.distributions.isNotEmpty)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Доли общих операций'),
          children: [
            _MoreRows(data.distributions, (row) {
              final kind = switch (row['kind']) {
                'expense' => 'Расход',
                'income' => 'Поступление',
                _ => 'Возврат',
              };
              final rule = switch (row['method']) {
                'equal' =>
                  'Поровну · версия ${row['rule_version']}. Остаток по возрастанию номера дома в системе.',
                'remaining' =>
                  'По остаткам исходных долей · версия ${row['rule_version']}.',
                _ => 'По долям документа.',
              };
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Amount(
                    '$kind № ${row['entry_id']} · ${_date(row['occurred_on'])}',
                    row['amount_cents'],
                    strong: true,
                  ),
                  Text(rule),
                  for (final share in _rows(row['shares']))
                    _Amount(
                      '${names[share['house_id']] ?? 'Дом'} (№ ${share['house_id']})',
                      share['amount_cents'],
                    ),
                  _Amount('Не распределено', row['unallocated_cents']),
                  const Divider(),
                ],
              );
            }),
          ],
        ),
      if (data.origins.isNotEmpty)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Проводки по источникам'),
          children: [
            const Text(
              'Номер ищите в журнале операций. Суммы показаны со знаком движения денег. Оплата труда доступна только в итогах по месяцам.',
            ),
            _MoreRows(
              data.origins,
              (row) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Amount(
                    '${row['month']} · ${row['source']} · ${row['kind']}',
                    row['delta_cents'],
                    strong: true,
                  ),
                  Text(
                    '${row['category']} · № ${(row['entry_ids'] as List).join(', ')}',
                  ),
                  const Divider(),
                ],
              ),
            ),
          ],
        ),
    ], icon: CupertinoIcons.doc_text_search);
  }
}

/// Ограничиваем число одновременно открытых строк на длинных годовых отчётах.
class _MoreRows extends StatefulWidget {
  const _MoreRows(this.rows, this.item);
  final List<_Json> rows;
  final Widget Function(_Json) item;

  @override
  State<_MoreRows> createState() => _MoreRowsState();
}

class _MoreRowsState extends State<_MoreRows> {
  int _shown = 20;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final row in widget.rows.take(_shown)) widget.item(row),
      if (widget.rows.length > _shown)
        TextButton(
          onPressed: () => setState(() => _shown += 20),
          child: const Text('Показать ещё'),
        ),
    ],
  );
}
