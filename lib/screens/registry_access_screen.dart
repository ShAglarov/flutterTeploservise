import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../database/offline_identity.dart';
import '../services/registry_access_service.dart';
import '../services/tenant_service.dart';
import '../widgets/ios_ui.dart';

typedef _Map = Map<String, dynamic>;

List<String> _names(String text) => text
    .split(RegExp(r'[;\n]'))
    .map((e) => e.trim())
    .where((e) => e.isNotEmpty)
    .toSet()
    .toList();

String _actionLabels(Iterable values) =>
    values.map((value) => registryActionLabels[value] ?? value).join(', ');

String _date(String? value) => value == null
    ? 'Бессрочно'
    : 'По ${DateFormat('dd.MM.yyyy').format(DateTime.parse(value))} включительно';

class _Operator {
  _Operator(this.actions, this.territories);
  final Set<String> actions;
  String territories;
}

/// Opened independently of the organization's ordinary details form. Only the
/// access endpoint may persist this state, with its own grant revision.
class RegistryAccessScreen extends ConsumerStatefulWidget {
  const RegistryAccessScreen({required this.organizationId, super.key});
  final int organizationId;

  @override
  ConsumerState<RegistryAccessScreen> createState() => _RegistryAccessState();
}

class _RegistryAccessState extends ConsumerState<RegistryAccessScreen> {
  final _session = TenantService.sessionGeneration;
  final _territories = TextEditingController();
  final _operators = <int, _Operator>{};
  final _actions = <String>{};
  _Map? _data;
  String? _until, _error;
  bool _enabled = false, _busy = false, _regional = true;

  bool get _valid =>
      mounted &&
      TenantService.isSuperadmin &&
      _session == TenantService.sessionGeneration;
  List<_Map> get _employees => (_data!['employees'] as List).cast<_Map>();
  List<String> get _areas => _regional ? [] : _names(_territories.text);

  @override
  void initState() {
    super.initState();
    if (_valid) _load();
  }

  @override
  void dispose() {
    _territories.dispose();
    super.dispose();
  }

  void _apply(_Map data) {
    _data = data;
    _enabled = data['effective_status'] == 'active';
    _until = _enabled ? data['valid_until'] as String? : null;
    _territories.text = (data['territories'] as List).join('; ');
    _regional = _territories.text.isEmpty;
    _actions
      ..clear()
      ..addAll((data['actions'] as List).cast<String>());
    _operators.clear();
    if (_enabled) {
      for (final op in (data['operators'] as List).cast<_Map>()) {
        if (op['active'] != true) continue;
        _operators[op['user_id'] as int] = _Operator(
          (op['actions'] as List).cast<String>().toSet(),
          (op['territories'] as List).join('; '),
        );
      }
    }
  }

  Future<void> _load() async {
    if (!_valid || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(registryAccessServiceProvider)
          .read(widget.organizationId);
      if (_valid) setState(() => _apply(result));
    } catch (e) {
      if (_valid) setState(() => _error = registryAccessError(e));
    } finally {
      if (_valid) setState(() => _busy = false);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _name(_Map employee) => [
    employee['name'],
    employee['username'],
  ].where((e) => e != null && e != '').join(' · ');

  String? _validate() {
    if (_actions.isEmpty) return 'Укажите хотя бы одно действие организации.';
    if (!_regional && _areas.isEmpty) {
      return 'Укажите территорию или разрешите всю республику.';
    }
    if (_operators.isEmpty) return 'Выберите хотя бы одного сотрудника.';
    final areaSet = _areas.map((e) => e.toLowerCase()).toSet();
    for (final op in _operators.values) {
      if (op.actions.isEmpty) {
        return 'У каждого выбранного сотрудника должно быть хотя бы одно действие.';
      }
      final areas = _names(op.territories);
      if (!_regional && areas.any((v) => !areaSet.contains(v.toLowerCase()))) {
        return 'Территория сотрудника должна входить в список организации.';
      }
      if ((!_regional || areas.isNotEmpty) && op.actions.contains('details')) {
        return 'Снимите право изменения реквизитов УО у сотрудников с ограниченной территорией.';
      }
    }
    return null;
  }

  Future<void> _save(String status) async {
    if (!_valid || _busy) return;
    final active = status == 'active';
    if (active) {
      final error = _validate();
      if (error != null) {
        _message(error);
        return;
      }
    }
    final version = _data!['version'];
    final body = <String, dynamic>{
      'expected_version': version,
      'status': status,
      if (active) ...{
        'actions': _actions.toList(),
        'territories': _areas,
        'valid_until': _until,
        'operators': [
          for (final entry in _operators.entries)
            {
              'user_id': entry.key,
              'actions': entry.value.actions.toList(),
              'territories': _names(entry.value.territories),
            },
        ],
      },
    };
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => _ConfirmGrant(
        name: _data!['organization_name'] as String,
        status: status,
        summary: active
            ? [
                _actionLabels(_actions),
                _regional ? 'Вся республика' : _areas.join(', '),
                _date(_until),
                for (final user in _employees)
                  if (_operators[user['user_id']] case final op?)
                    '${_name(user)}\n${_actionLabels(op.actions)}\n${op.territories.trim().isEmpty ? "Территория организации" : op.territories}',
              ]
            : const [],
      ),
    );
    if (!_valid || reason == null || version != _data?['version']) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(registryAccessServiceProvider).change(
        widget.organizationId,
        {...body, 'reason': reason},
      );
      if (!_valid) return;
      setState(() => _apply(result));
      ref.invalidate(registryAccessSummaryProvider);
      _message('Полномочия организации обновлены');
    } catch (e) {
      if (_valid) {
        setState(() => _error = registryAccessError(e));
        _message(_error!);
      }
    } finally {
      if (_valid) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(offlineIdentityProvider);
    if (!_valid) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Нужны права суперадмина')),
      );
    }
    ref.watch(registryAccessServiceProvider);
    final data = _data;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Доступ к реестру УК'),
        actions: [
          IconButton(
            onPressed: _busy ? null : _load,
            tooltip: 'Обновить',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: IosAdaptiveBody(
        maxWidth: 740,
        child: AbsorbPointer(
          absorbing: _busy,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (_error != null)
                IosGlassCard(
                  child: ListTile(
                    title: Text(_error!),
                    subtitle: TextButton(
                      onPressed: _load,
                      child: const Text('Обновить данные с сервера'),
                    ),
                  ),
                ),
              if (data != null) ...[
                Text(
                  data['organization_name'] as String,
                  style: theme.textTheme.headlineSmall,
                ),
                Text(
                  '${registryStatusLabel(data['effective_status'])} · Версия ${data['version']}',
                ),
                const SizedBox(height: 16),
                IosGlassCard(
                  child: Column(
                    children: [
                      SwitchListTile.adaptive(
                        key: const Key('registry-grant-switch'),
                        title: const Text(
                          'Разрешить организации изменять общий реестр',
                        ),
                        subtitle: Text(
                          data['organization_active'] == true
                              ? 'Изменения будут видны всем организациям. Доступ получают только отмеченные сотрудники.'
                              : 'Организация отключена. Выдать допуск можно после её активации.',
                        ),
                        value: _enabled,
                        onChanged: data['organization_active'] != true
                            ? null
                            : (v) => setState(() => _enabled = v),
                      ),
                      if (data['status'] != 'revoked')
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            children: [
                              if (data['status'] == 'active')
                                TextButton(
                                  onPressed: () => _save('suspended'),
                                  child: const Text('Приостановить'),
                                ),
                              TextButton(
                                onPressed: () => _save('revoked'),
                                style: TextButton.styleFrom(
                                  foregroundColor: theme.colorScheme.error,
                                ),
                                child: const Text('Отозвать допуск'),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                if (_enabled) ...[
                  _section('Действия организации', [
                    _actionChips(
                      _actions,
                      registryActionLabels.keys,
                      organization: true,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Для назначения УО дайте организации и сотруднику «Публикацию» и нужный источник. «ГЖИ» разрешает работу с лицензиями, «Администрация» — с конкурсами и временным управлением.',
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Для добавления УО вручную нужны «Реквизиты УО», «Публикация» и допуск на всю республику. Для спорных назначений добавьте «Разбор споров».',
                    ),
                  ]),
                  _section('Территория и срок', [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Вся республика'),
                      value: _regional,
                      onChanged: (v) => setState(() {
                        _regional = v;
                        if (!v) {
                          _actions.remove('details');
                          for (final op in _operators.values) {
                            op.actions.remove('details');
                          }
                        }
                      }),
                    ),
                    if (!_regional)
                      TextField(
                        controller: _territories,
                        decoration: const InputDecoration(
                          labelText: 'Муниципалитеты',
                          hintText: 'Махачкала; Каспийск',
                          helperText:
                              'Точные названия из реестра через точку с запятой',
                          helperMaxLines: 3,
                        ),
                      ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_date(_until)),
                      leading: const Icon(Icons.event_outlined),
                      onTap: _pickDate,
                      trailing: _until == null
                          ? const Icon(Icons.chevron_right)
                          : IconButton(
                              tooltip: 'Снять срок',
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(() => _until = null),
                            ),
                    ),
                  ]),
                  _section('Сотрудники', [
                    if (_employees.isEmpty)
                      const Text('Нет активных сотрудников.'),
                    if ((data['operators'] as List).any(
                      (op) => op['active'] == false,
                    ))
                      const Text(
                        'Некоторые назначения утратили силу. При необходимости подтвердите их заново.',
                      ),
                    for (final employee in _employees) _employee(employee),
                  ]),
                ],
                if (_enabled || data['status'] == 'active') ...[
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    key: const Key('registry-review'),
                    onPressed: _error == null
                        ? () => _save(_enabled ? 'active' : 'revoked')
                        : null,
                    icon: const Icon(Icons.verified_user_outlined),
                    label: const Text('Проверить изменения'),
                  ),
                ],
                if ((data['history'] as List).isNotEmpty)
                  _section('История доступа', [
                    for (final event in (data['history'] as List).cast<_Map>())
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(
                          '${registryStatusLabel(event['after']['status'])} · ${event['actor_name']}',
                        ),
                        subtitle: Text(
                          '${DateFormat('dd.MM.yyyy HH:mm').format(DateTime.parse(event['changed_at']).toLocal())}\n${event['reason']}',
                        ),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _history('Было', event['before']),
                          _history('Стало', event['after']),
                        ],
                      ),
                  ]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final old = DateTime.tryParse(_until ?? '');
    final date = await showDatePicker(
      context: context,
      initialDate: old == null || old.isBefore(today) ? today : old,
      firstDate: today,
      lastDate: DateTime(9999, 12, 31),
    );
    if (_valid && date != null) {
      setState(() => _until = DateFormat('yyyy-MM-dd').format(date));
    }
  }

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: IosGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );

  Widget _actionChips(
    Set<String> selected,
    Iterable<String> available, {
    bool organization = false,
  }) => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      for (final action in available)
        FilterChip(
          label: Text(registryActionLabels[action] ?? action),
          selected: selected.contains(action),
          onSelected: action == 'details' && !_regional
              ? null
              : (value) => setState(() {
                  if (value) {
                    selected.add(action);
                  } else {
                    selected.remove(action);
                    if (organization) {
                      for (final op in _operators.values) {
                        op.actions.remove(action);
                      }
                    }
                  }
                }),
        ),
    ],
  );

  Widget _employee(_Map user) {
    final id = user['user_id'] as int;
    final op = _operators[id];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          key: Key('registry-operator-$id'),
          title: Text(_name(user)),
          value: op != null,
          onChanged: (value) => setState(() {
            if (value == true) {
              _operators[id] = _Operator({..._actions}, '');
            } else {
              _operators.remove(id);
            }
          }),
        ),
        if (op != null) ...[
          if (_actions.isEmpty)
            const Text('Сначала выберите действия организации.'),
          _actionChips(op.actions, _actions),
          TextFormField(
            key: ValueKey(op),
            initialValue: op.territories,
            onChanged: (value) => op.territories = value,
            decoration: const InputDecoration(
              labelText: 'Территории сотрудника',
              helperText:
                  'Через точку с запятой. Пустое поле означает всю территорию организации.',
              helperMaxLines: 3,
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _history(String label, _Map item) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      [
        '$label · ${registryStatusLabel(item['status'])}',
        if (item['status'] == 'active') ...[
          _actionLabels(item['actions']),
          _date(item['valid_until']),
          (item['territories'] as List).isEmpty
              ? 'Вся республика'
              : item['territories'].join(', '),
          for (final op in item['operators'])
            'Сотрудник № ${op['user_id']} · ${_actionLabels(op['actions'])} ${op['territories'].join(', ')}',
        ],
      ].join('\n'),
    ),
  );
}

class _ConfirmGrant extends StatefulWidget {
  const _ConfirmGrant({
    required this.name,
    required this.status,
    required this.summary,
  });
  final String name, status;
  final List<String> summary;
  @override
  State<_ConfirmGrant> createState() => _ConfirmGrantState();
}

class _ConfirmGrantState extends State<_ConfirmGrant> {
  String _reason = '';
  @override
  Widget build(BuildContext context) {
    final active = widget.status == 'active';
    return AlertDialog(
      scrollable: true,
      title: Text(
        active
            ? 'Подтвердите доступ'
            : widget.status == 'revoked'
            ? 'Отозвать допуск?'
            : 'Приостановить допуск?',
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.name, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            active
                ? 'Изменения в реестре будут видны всем организациям.'
                : 'Доступ к записи прекратится у всех сотрудников. При повторной выдаче выберите операторов заново. Опубликованные сведения сохранятся.',
          ),
          for (final item in widget.summary)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(item)),
          TextField(
            key: const Key('registry-reason'),
            maxLength: 500,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Причина изменения'),
            onChanged: (text) => setState(() => _reason = text.trim()),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _reason.isEmpty
              ? null
              : () => Navigator.pop(context, _reason),
          child: const Text('Подтвердить'),
        ),
      ],
    );
  }
}
