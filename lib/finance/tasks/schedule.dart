part of 'screens.dart';

class _Schedule extends StatefulWidget {
  const _Schedule(this.values, this.zone);
  final _Row values;
  final String zone;

  @override
  State<_Schedule> createState() => _ScheduleState();
}

class _ScheduleState extends State<_Schedule> {
  late final _Row values = {...widget.values};
  late final days = (values['days'] as List).cast<int>().toSet();
  static const labels = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

  Future<void> _time(String field) async {
    final parts = (values[field] as String).split(':').map(int.parse);
    final time = await showTimePicker(
      context: context,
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
    final summary = values['summary_at'] as String;
    final valid =
        days.isNotEmpty &&
        summary.compareTo(values['start']) >= 0 &&
        summary.compareTo(values['end']) < 0;
    return AlertDialog(
      scrollable: true,
      title: const Text('Рабочие часы'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Часовой пояс УК · ${widget.zone}'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Напоминать в приложении'),
            value: values['enabled'] as bool,
            onChanged: (value) => setState(() {
              values['enabled'] = value;
              if (!value) values['push_enabled'] = false;
            }),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Напоминать на телефоне'),
            subtitle: const Text(
              'Один раз в рабочий день при наличии задач, начиная со времени сводки. '
              'На экране блокировки только «$_hint».',
            ),
            value: values['push_enabled'] == true,
            onChanged: values['enabled'] != true
                ? null
                : (value) => setState(() => values['push_enabled'] = value),
          ),
          const Text('Мои рабочие дни'),
          Wrap(
            spacing: 6,
            children: [
              for (int day = 1; day <= 7; day++)
                FilterChip(
                  selected: days.contains(day),
                  label: Text(labels[day - 1]),
                  onSelected: (yes) => setState(() {
                    if (yes) {
                      days.add(day);
                    } else {
                      days.remove(day);
                    }
                  }),
                ),
            ],
          ),
          for (final field in const {
            'start': 'Начало дня',
            'end': 'Конец дня',
            'summary_at': 'Сводка за день',
          }.entries)
            TextButton(
              onPressed: () => _time(field.key),
              child: Text('${field.value} · ${values[field.key]}'),
            ),
          if (!valid)
            Text(
              days.isEmpty
                  ? 'Выберите хотя бы один рабочий день'
                  : 'Время сводки должно входить в рабочий день',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const Text(
            'Разрешите уведомления приложения на телефоне. Если телефонов несколько, '
            'сводка придёт на последний активный. '
            'Очередь доступна и без уведомлений.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: valid
              ? () => Navigator.pop(context, {
                  ...values,
                  'days': days.toList()..sort(),
                })
              : null,
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}
