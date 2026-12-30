part of 'tasks.dart';

class _Settings extends StatefulWidget {
  const _Settings({
    required this.scope,
    required this.vault,
    required this.data,
    required this.disabled,
    required this.refresh,
  });
  final AdvanceScope scope;
  final FinanceVault? vault;
  final _Map data;
  final bool disabled;
  final Future<void> Function() refresh;

  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  String? _editing;
  _Map _saved = {};
  _Map _form = {};
  bool _sending = false;
  String? _message;
  String? _storageError;
  _Map? _draft;
  int _revision = 0;
  late final _vault =
      widget.vault ??
      FinanceVault(
        scope: jsonEncode([
          'advance-reminders',
          AppConstants.baseUrl,
          widget.data['organization_id'],
          widget.data['owner_id'],
          (List<String>.from(widget.scope.contextData['rights'])..sort()),
        ]),
      );

  String _key(String group) => 'ui/tasks/$group';

  Future<void> _read(String group, int rev) async {
    try {
      final draft = await _vault.read(_key(group));
      if (!mounted || rev != _revision || draft == null) return;
      if (draft['values'] is _Map &&
          !mapEquals(_saved, draft['values'] as _Map)) {
        setState(() => _draft = draft);
      }
    } catch (_) {
      if (mounted && rev == _revision) {
        setState(
          () => _storageError = 'Не удалось прочитать черновик на устройстве.',
        );
      }
    }
  }

  Future<void> _clear(String group) async {
    try {
      await _vault.remove(_key(group));
      if (mounted && _editing == group) setState(() => _draft = null);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Не удалось удалить локальный черновик.'),
          ),
        );
      }
    }
  }

  Future<void> _change(String field, dynamic value) async {
    final rev = ++_revision;
    final group = _editing!;
    setState(() {
      _storageError = null;
      _message = null;
      _draft = null;
      _form = {..._form, field: value};
    });
    try {
      if (mapEquals(_saved, _form)) {
        await _vault.remove(_key(group));
      } else {
        await _vault.write(_key(group), {'base': _saved, 'values': _form});
      }
    } catch (_) {
      if (mounted && rev == _revision) {
        setState(
          () => _storageError =
              'Не удалось сохранить черновик. Не закрывайте форму до подтверждения.',
        );
      }
    }
  }

  void _edit(String? key) {
    final rev = ++_revision;
    setState(() {
      _draft = null;
      _storageError = null;
      _editing = key;
      _message = null;
      _saved = key == null ? {} : widget.data[key] as _Map;
      _form = {..._saved};
    });
    if (key != null) unawaited(_read(key, rev));
  }

  bool get _changed =>
      _editing != null && !mapEquals(_saved, widget.data[_editing] as _Map?);

  Future<void> _time(String key) async {
    final parts = (_form[key] as String).split(':').map(int.parse).toList();
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: parts[0], minute: parts[1]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted || selected == null) return;
    await _change(
      key,
      '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}',
    );
  }

  Future<void> _save() async {
    if (_changed || _sending || widget.disabled) return;
    final group = _editing!;
    final personal = group == 'settings';
    if (personal && (_form['start'] as String).compareTo(_form['end']) >= 0) {
      setState(() => _message = 'Выберите время окончания позже начала.');
      return;
    }
    setState(() {
      _sending = true;
      _message = null;
    });
    try {
      await widget.scope.command(personal ? 'tasks.settings' : 'tasks.assign', {
        ..._form,
      });
      await _clear(group);
      if (!mounted) return;
      _edit(null);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Настройки сохранены')));
      await widget.refresh();
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _message = error is AdvanceException && error.statusCode == 422
            ? 'Проверьте время и выберите сотрудников с нужными полномочиями.'
            : 'Не удалось подтвердить сохранение. Проверьте подключение и обновите список.',
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _person(String field, String label, String fallback) {
    final people = (widget.scope.contextData['people'] as List? ?? const [])
        .cast<_Map>();
    final values = <int, String>{
      0: fallback,
      for (final p in people) p['id'] as int: p['name'] as String,
    };
    final id = _form[field] as int? ?? 0;
    values.putIfAbsent(id, () => 'Проверьте прежнее назначение');
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: DropdownButtonFormField<int>(
        isExpanded: true,
        initialValue: id,
        decoration: InputDecoration(labelText: label),
        items: values.entries
            .map(
              (p) => DropdownMenuItem(
                value: p.key,
                child: Text(p.value, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(),
        onChanged: _sending
            ? null
            : (value) => _change(field, value == 0 ? null : value),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final disabled = _sending || widget.disabled;
    final theme = Theme.of(context);
    final assignment =
        widget.scope.can('advance.manage') && data['assignments'] != null;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_editing == null) ...[
            OutlinedButton.icon(
              onPressed: disabled ? null : () => _edit('settings'),
              icon: const Icon(CupertinoIcons.bell),
              label: const Text('Мои уведомления'),
            ),
            if (assignment) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: disabled ? null : () => _edit('assignments'),
                icon: const Icon(CupertinoIcons.person_2),
                label: const Text('Ответственные'),
              ),
            ],
          ] else ...[
            if (_draft != null) ...[
              Text(
                mapEquals(_saved, _draft!['base'] as _Map?)
                    ? 'Сохранился черновик на этом устройстве.'
                    : 'На сервере уже другая версия. Проверьте настройки вручную.',
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (mapEquals(_saved, _draft!['base'] as _Map?))
                    OutlinedButton(
                      onPressed: () => setState(() {
                        _form = _draft!['values'] as _Map;
                        _draft = null;
                      }),
                      child: const Text('Восстановить'),
                    ),
                  TextButton(
                    onPressed: () => _clear(_editing!),
                    child: const Text('Удалить черновик'),
                  ),
                ],
              ),
            ],
            if (_storageError != null)
              Text(
                _storageError!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            if (_editing == 'settings') ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Уведомления Pulse',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Switch.adaptive(
                    value: _form['push_enabled'] == true,
                    onChanged: _sending
                        ? null
                        : (value) => _change('push_enabled', value),
                  ),
                ],
              ),
              const Text(
                'На экране блокировки видна только подсказка. Задачи остаются в списке даже без уведомлений.',
              ),
              if (_form['push_enabled'] == true) ...[
                const SizedBox(height: 10),
                Text(
                  'Время организации (${data["timezone"] ?? "местное"}). Срочные заявки дежурному приходят сразу.',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final key in ['start', 'end'])
                      OutlinedButton(
                        onPressed: _sending ? null : () => _time(key),
                        child: Text(
                          '${key == "start" ? "С" : "До"} ${_form[key]}',
                        ),
                      ),
                  ],
                ),
              ],
            ] else if (assignment) ...[
              Text('Ответственные', style: theme.textTheme.titleMedium),
              const Text(
                'Выберите дежурного с правом согласования и бухгалтера для контроля сроков. Назначение не меняет права.',
              ),
              _person('duty_id', 'Дежурный', 'По полномочиям'),
              _person('accountant_id', 'Бухгалтер', 'Все бухгалтеры'),
            ],
            const SizedBox(height: 12),
            Text(
              'Напомним за ${data['reminder_days']} раб. дн. После срока задачу увидит бухгалтер, через ${data['escalation_days']} раб. дн. — руководитель.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (assignment)
              TextButton.icon(
                onPressed: disabled
                    ? null
                    : () => Navigator.of(context).pushNamed(
                        '/finance/advances',
                        arguments: const {'section': 'staff'},
                      ),
                icon: const Icon(CupertinoIcons.calendar),
                label: const Text('Сроки и рабочие дни'),
              ),
            if (_message != null || _changed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  _changed
                      ? 'Настройки изменились. Откройте их заново, чтобы сверить версию.'
                      : _message!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: disabled || _changed || _draft != null
                      ? null
                      : _save,
                  child: const Text('Сохранить'),
                ),
                OutlinedButton(
                  onPressed: _sending
                      ? null
                      : () {
                          unawaited(_clear(_editing!));
                          _edit(null);
                        },
                  child: const Text('Отмена'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
