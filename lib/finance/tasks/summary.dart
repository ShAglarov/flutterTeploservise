part of 'screens.dart';

String _date(String iso) => iso.split('-').reversed.join('.');

enum _Filter {
  all('Все', 'total'),
  overdue('Просрочено', 'overdue'),
  today('Сегодня', 'today'),
  tomorrow('Завтра', 'tomorrow');

  const _Filter(this.label, this.field);
  final String label, field;

  bool includes(String day, String today) => switch (this) {
    all => true,
    overdue => day.compareTo(today) < 0,
    _Filter.today => day == today,
    tomorrow =>
      DateTime.parse(
            '${day}T00:00Z',
          ).difference(DateTime.parse('${today}T00:00Z')).inDays ==
          1,
  };
}

class _Summary extends StatelessWidget {
  const _Summary(this.data, this.device, this.filter, this.choose);
  final _Row data;
  final bool device;
  final _Filter filter;
  final ValueChanged<_Filter> choose;

  int count(_Filter group) =>
      (data['summary'][group.field] as int) +
      (device && group.includes(data['today'], data['today']) ? 1 : 0);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = data['settings'] as _Row;
    final remind =
        data['in_hours'] == true && (device || data['reminder'] != null);
    final time = (data['checked_at'] as String).substring(11, 16);
    return Card(
      color: data['daily'] == true
          ? theme.colorScheme.secondaryContainer
          : theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              data['daily'] == true
                  ? 'Сводка за ${_date(data['today'])}'
                  : 'Задачи на ${_date(data['today'])}',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text('Проверено в $time · ${data['timezone']}'),
            Text(
              settings['enabled'] == true
                  ? 'Напоминания ${settings['start']}–${settings['end']} · сводка в ${settings['summary_at']}'
                  : 'Напоминания выключены',
            ),
            if (remind)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Row(
                    children: [
                      Icon(
                        Icons.notifications_none,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      // Never render arbitrary notification text from a source card.
                      Expanded(
                        child: Text(_hint, style: theme.textTheme.titleSmall),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final group in _Filter.values)
                  ChoiceChip(
                    label: Text('${group.label} · ${count(group)}'),
                    selected: group == filter,
                    showCheckmark: false,
                    onSelected: (_) => choose(group),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard(this.row, this.today, this.open);
  final _Row row;
  final String today;
  final VoidCallback? open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final day = row['due_on'] as String;
    final late = _Filter.overdue.includes(day, today);
    final source = switch (row['source']) {
      'purchase' => 'Закупки',
      'bank' || 'issue' => 'Банк',
      'shift' || 'receipt' || 'device' => 'Касса',
      _ => 'Расчёты',
    };
    final date = [
      if (late) 'Просрочено' else if (row['urgent'] == true) 'Срочно',
      if (day == today)
        'Сегодня'
      else if (_Filter.tomorrow.includes(day, today))
        'Завтра',
      _date(day),
    ].join(' · ');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(source, style: theme.textTheme.labelLarge),
                  Text(
                    date,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: late
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(row['title'] as String, style: theme.textTheme.titleMedium),
              if (row['note'] != '') Text(row['note'] as String),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      row['action'] as String,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
