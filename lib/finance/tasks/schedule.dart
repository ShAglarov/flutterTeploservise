part of 'screens.dart';

class _Schedule extends StatefulWidget {
  const _Schedule(
    this.api,
    this.values,
    this.zone, {
    required this.changed,
    required this.draft,
  });
  final FinanceApi api;
  final bool changed, draft;
  final _Row values;
  final String zone;

  @override
  State<_Schedule> createState() => _ScheduleState();
}

class _ScheduleState extends State<_Schedule> {
  late final _Row values = {...widget.values};
  late final days = (values['days'] as List).cast<int>().toSet();
  static const labels = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

  static const times = {
    'start': 'Начало дня',
    'end': 'Конец дня',
    'summary_at': 'Сводка за день',
  };
  bool saving = false;
  bool confirmingDelete = false;
  String? error;

  Future<void> _save({bool discard = false}) async {
    if (saving) return;
    final api = widget.api;
    final sync = financeSyncFor(api);
    if (sync?.denied == true) return;
    final offline = financeIsOffline(api);
    final settings = {...values, 'days': days.toList()..sort()};
    setState(() {
      saving = true;
      error = null;
    });
    var applied = false;
    try {
      if (discard) {
        await sync!.deleteDraft(_scheduleKey);
      } else if (offline) {
        await sync!.saveDraft(_scheduleKey, settings);
      } else {
        await api.put('/tasks/settings', settings);
        if (!mounted || sync?.denied == true) return;
        if (financeIsOffline(api)) {
          setState(
            () => error =
                'Сервер не подтвердил расписание. Проверьте очередь после подключения.',
          );
          return;
        }
        applied = true;
        if (widget.draft) await sync!.deleteDraft(_scheduleKey);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(
        () => error = applied
            ? 'Расписание обновлено, но не удалось удалить черновик с устройства.'
            : discard
            ? 'Не удалось удалить черновик.'
            : e is FinanceOfflineException
            ? financeError(e)
            : offline
            ? 'Не удалось сохранить черновик на устройстве.'
            : financeError(e),
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _time(String field) async {
    final parts = (values[field] as String).split(':').map(int.parse);
    final time = await showTimePicker(
      context: context,
      helpText: times[field],
      confirmText: 'Готово',
      cancelText: 'Отмена',
      initialTime: TimeOfDay(hour: parts.first, minute: parts.last),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted || time == null) return;
    String two(int value) => value.toString().padLeft(2, '0');
    setState(() => values[field] = '${two(time.hour)}:${two(time.minute)}');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = values['summary_at'] as String;
    final start = values['start'] as String;
    final end = values['end'] as String;
    final timeError = start.compareTo(end) >= 0
        ? 'Укажите конец дня позже начала.'
        : summary.compareTo(start) < 0 || summary.compareTo(end) >= 0
        ? 'Выберите время сводки с $start и до $end, не включая $end.'
        : null;
    final offline = financeIsOffline(widget.api);
    final enabled = values['enabled'] == true;
    final push = values['push_enabled'] == true;
    final detail = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return PopScope(
      canPop: !saving,
      child: _TaskDialog(
        title: 'Рабочие часы',
        icon: Icons.notifications_outlined,
        children: [
          if (widget.changed) const _Notice(_changed),
          if (offline || widget.draft)
            _Notice(
              offline
                  ? 'Черновик останется на устройстве. После подключения проверьте его и нажмите «Сохранить».'
                  : 'Проверьте черновик. «Сохранить» применит расписание для вашего аккаунта.',
              icon: Icons.edit_calendar_outlined,
            ),
          Text(
            'Задачи видны в любое время. Расписание влияет только на напоминания.',
            style: detail,
          ),
          _ReminderSwitch(
            label: 'Напоминать в приложении',
            subtitle: 'В рабочие дни, если есть задачи.',
            enabled: enabled,
            onChanged: saving
                ? null
                : (value) => setState(() {
                    values['enabled'] = value;
                    if (!value) values['push_enabled'] = false;
                  }),
          ),
          _ReminderSwitch(
            label: 'Напоминать на телефоне',
            subtitle: enabled
                ? 'Раз в рабочий день со времени сводки, если есть задачи.'
                : 'Сначала включите напоминания в приложении.',
            enabled: push,
            onChanged: !enabled || saving
                ? null
                : (value) => setState(() => values['push_enabled'] = value),
          ),
          if (push)
            Text(
              'Разрешите уведомления в настройках телефона. На последнем активном устройстве появится только «$_hint».',
              style: detail,
            ),
          Text(
            'Мои рабочие дни',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (int day = 1; day <= 7; day++)
                FilterChip(
                  selected: days.contains(day),
                  showCheckmark: false,
                  label: Text(labels[day - 1]),
                  labelStyle: TextStyle(
                    color: days.contains(day)
                        ? _ink(context)
                        : theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide(
                    color: days.contains(day)
                        ? _ink(context)
                        : theme.colorScheme.outlineVariant,
                  ),
                  selectedColor: _ink(context).withAlpha(25),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  onSelected: saving
                      ? null
                      : (yes) => setState(() {
                          if (yes) {
                            days.add(day);
                          } else {
                            days.remove(day);
                          }
                        }),
                ),
            ],
          ),
          if (days.isEmpty)
            const _Notice('Выберите хотя бы один рабочий день', warning: true),
          Text(
            'Часовой пояс УК · ${widget.zone}',
            style: theme.textTheme.titleSmall,
          ),
          Text(
            'Нажмите на время, чтобы изменить его. Сводка приходит в пределах рабочего дня.',
            style: detail,
          ),
          for (final field in times.entries)
            OutlinedButton(
              onPressed: saving ? null : () => _time(field.key),
              style: OutlinedButton.styleFrom(
                foregroundColor: _ink(context),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    field.key == 'summary_at'
                        ? Icons.fact_check_outlined
                        : Icons.schedule_rounded,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('${field.value} · ${values[field.key]}'),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 19),
                ],
              ),
            ),
          if (timeError != null) _Notice(timeError, warning: true),
          if (widget.draft && !confirmingDelete)
            TextButton.icon(
              onPressed: saving
                  ? null
                  : () => setState(() => confirmingDelete = true),
              style: TextButton.styleFrom(foregroundColor: _alert(context)),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Удалить черновик'),
            ),
          if (error != null) _Notice(error!, warning: true),
          if (confirmingDelete) ...[
            const Text(
              'Удалить черновик с устройства? Действующее расписание сохранится.',
            ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: saving
                      ? null
                      : () => setState(() => confirmingDelete = false),
                  child: const Text('Оставить'),
                ),
                TextButton.icon(
                  onPressed: saving ? null : () => _save(discard: true),
                  style: TextButton.styleFrom(foregroundColor: _alert(context)),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Удалить'),
                ),
              ],
            ),
          ] else
            _DialogActions(
              offline ? 'Сохранить черновик' : 'Сохранить',
              offline ? Icons.save_outlined : Icons.check_rounded,
              days.isNotEmpty && timeError == null ? () => _save() : null,
              saving: saving,
            ),
        ],
      ),
    );
  }
}

class _ReminderSwitch extends StatelessWidget {
  const _ReminderSwitch({
    required this.label,
    required this.subtitle,
    required this.enabled,
    required this.onChanged,
  });
  final String label, subtitle;
  final bool enabled;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: AppTheme.subtleFill(context),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: SwitchListTile.adaptive(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        title: Text(label, style: theme.textTheme.titleSmall),
        subtitle: Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        value: enabled,
        onChanged: onChanged,
      ),
    );
  }
}
