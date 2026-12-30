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
  const _Summary(
    this.data,
    this.device,
    this.filter,
    this.choose, {
    required this.edit,
    required this.lookup,
    required this.findPayment,
    required this.offline,
  });
  final _Row data;
  final bool device, lookup, offline;
  final _Filter filter;
  final ValueChanged<_Filter> choose;
  final VoidCallback? edit, findPayment;

  int count(_Filter group) =>
      (data['summary'][group.field] as int) +
      (device && group.includes(data['today'], data['today']) ? 1 : 0);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = data['settings'] as _Row;
    final remind =
        data['in_hours'] == true && (device || data['reminder'] != null);
    final zone = data['timezone'];
    final city =
        gisTimezones.where((z) => z.id == zone).firstOrNull?.city ?? zone;
    final time = (data['checked_at'] as String).substring(11, 16);
    final detail = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      height: 1.4,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IosGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IosSquircleIcon(
                    icon: Icons.today_rounded,
                    color: AppTheme.accent(context),
                    size: 36,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            data['daily'] == true
                                ? 'Сводка за ${_date(data['today'])}'
                                : 'Задачи на ${_date(data['today'])}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text('Проверено в $time · $city', style: detail),
                      ],
                    ),
                  ),
                ],
              ),
              if (remind) ...[
                const SizedBox(height: 8),
                // The lock-screen hint never echoes a card title or a server message.
                const _Notice(_hint, icon: Icons.notifications_none_rounded),
              ] else
                const SizedBox(height: 10),
              Text(
                settings['enabled'] == true
                    ? 'Напоминания ${settings['start']}–${settings['end']} · сводка в ${settings['summary_at']}'
                    : 'Напоминания выключены',
                style: detail,
              ),
              const SizedBox(height: 8),
              _ActionGrid(
                children: [
                  _QuickAction(
                    icon: Icons.notifications_outlined,
                    label: 'Напоминания',
                    tooltip: 'Рабочие часы',
                    tap: edit,
                  ),
                  if (lookup)
                    _QuickAction(
                      icon: Icons.manage_search_rounded,
                      label: 'Найти оплату',
                      tooltip: 'Проверить операцию по номеру',
                      tap: findPayment,
                    ),
                ],
              ),
              if (lookup && offline)
                Text('Для поиска оплаты нужна сеть.', style: detail),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: _ActionGrid(
            children: [
              for (final group in _Filter.values)
                _DeadlineButton(
                  label: '${group.label} · ${count(group)}',
                  selected: group == filter,
                  late: group == _Filter.overdue && count(group) > 0,
                  tap: () => choose(group),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// Keep each pair aligned without clipping long labels or large accessibility text.
class _ActionGrid extends StatelessWidget {
  const _ActionGrid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final unit = MediaQuery.textScalerOf(context).scale(14);
      final capacity = constraints.maxWidth / (unit * 8 + 30);
      final columns = capacity >= 2 ? 2 : 1;
      if (children.length == 1 || capacity >= 4) {
        return Wrap(spacing: 8, runSpacing: 8, children: children);
      }
      return Column(
        spacing: 8,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < children.length; i += columns)
            if (columns == 1)
              children[i]
            else
              IntrinsicHeight(
                child: Row(
                  spacing: 8,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in children.skip(i).take(columns))
                      Expanded(child: item),
                  ],
                ),
              ),
        ],
      );
    },
  );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.tap,
  });
  final IconData icon;
  final String label, tooltip;
  final VoidCallback? tap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: TextButton.icon(
      onPressed: tap,
      icon: Icon(icon, size: 19),
      label: Text(label),
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        foregroundColor: _ink(context),
        backgroundColor: _ink(context).withAlpha(20),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
}

class _DeadlineButton extends StatelessWidget {
  const _DeadlineButton({
    required this.label,
    required this.selected,
    required this.late,
    required this.tap,
  });
  final String label;
  final bool selected, late;
  final VoidCallback tap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = late ? _alert(context) : _ink(context);
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        onPressed: tap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          side: BorderSide(
            color: selected ? ink : AppTheme.glassBorder(context),
          ),
          backgroundColor: selected
              ? ink.withAlpha(25)
              : theme.colorScheme.surface,
          foregroundColor: selected || late ? ink : theme.colorScheme.onSurface,
          textStyle: theme.textTheme.labelLarge?.copyWith(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}

class _DeviceQueueCard extends StatelessWidget {
  const _DeviceQueueCard(this.row, this.open);
  final _Row row;
  final VoidCallback? open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      enabled: open != null,
      child: IosGlassCard(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        onTap: open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Row(
              children: [
                Icon(
                  Icons.phone_iphone_rounded,
                  size: 18,
                  color: _ink(context),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    row['note'] as String,
                    style: theme.textTheme.labelMedium,
                  ),
                ),
              ],
            ),
            Text(row['title'] as String, style: theme.textTheme.titleSmall),
            Row(
              children: [
                Expanded(
                  child: Text(
                    row['action'] as String,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: _ink(context),
                    ),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: _ink(context)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard(
    this.row,
    this.today,
    this.open, {
    required this.requiresNetwork,
  });
  final _Row row;
  final String today;
  final VoidCallback? open;
  final bool requiresNetwork;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final day = row['due_on'] as String;
    final late = _Filter.overdue.includes(day, today);
    final urgent = row['urgent'] == true;
    final (source, icon) = switch (row['source']) {
      'rso' => ('РСО', Icons.fact_check_outlined),
      'obligation' => ('Календарь', Icons.event_note_rounded),
      'purchase' => ('Закупки', Icons.shopping_bag_outlined),
      'bank' || 'issue' => ('Банк', Icons.account_balance_outlined),
      'shift' => ('Касса', Icons.point_of_sale_rounded),
      'receipt' => ('Касса', Icons.receipt_long_outlined),
      _ => ('Расчёты', Icons.account_balance_wallet_outlined),
    };
    final date = [
      if (late) 'Просрочено' else if (urgent) 'Срочно',
      if (day == today)
        'Сегодня'
      else if (_Filter.tomorrow.includes(day, today))
        'Завтра',
      _date(day),
    ].join(' · ');
    final dueColor = late
        ? _alert(context)
        : urgent
        ? _ink(context)
        : theme.colorScheme.onSurfaceVariant;
    final tint = requiresNetwork
        ? theme.colorScheme.onSurfaceVariant
        : _ink(context);
    return Semantics(
      button: true,
      enabled: open != null,
      hint: requiresNetwork ? _onlineOnly : 'Перейти к источнику задачи',
      child: IosGlassCard(
        onTap: open,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IosSquircleIcon(
                      icon: icon,
                      color: _ink(context),
                      size: 30,
                      iconSize: 18,
                      soft: true,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(source, style: theme.textTheme.labelLarge),
                    ),
                  ],
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: dueColor.withAlpha(20),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    child: Text(
                      date,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: dueColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              row['title'] as String,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (row['note'] != '') ...[
              const SizedBox(height: 4),
              Text(
                row['note'] as String,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    row['action'] as String,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: tint,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  requiresNetwork
                      ? Icons.cloud_off_rounded
                      : Icons.arrow_forward_ios_rounded,
                  color: tint,
                  size: 17,
                ),
              ],
            ),
            if (requiresNetwork)
              Text(
                'Доступно при подключении',
                style: theme.textTheme.bodySmall?.copyWith(color: tint),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue({
    required this.title,
    required this.snapshot,
    required this.showAll,
  });
  final String title;
  final bool snapshot;
  final VoidCallback? showAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return IosGlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          IosSquircleIcon(
            icon: showAll != null
                ? Icons.filter_alt_outlined
                : snapshot
                ? Icons.cloud_off_rounded
                : Icons.done_rounded,
            color: _ink(context),
            size: 42,
            soft: true,
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          if (showAll != null)
            TextButton.icon(
              icon: const Icon(Icons.filter_alt_off_outlined),
              onPressed: showAll,
              label: const Text('Показать все задачи'),
            )
          else
            Text(
              snapshot
                  ? 'Проверьте список после подключения.'
                  : 'Новые задачи появятся здесь автоматически.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }
}
