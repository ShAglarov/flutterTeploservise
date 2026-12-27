import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../database/offline_identity.dart';
import '../services/registry_access_service.dart';
import '../services/tenant_service.dart';
import '../utils/app_theme.dart';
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
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final screenSize = MediaQuery.sizeOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final compactH = screenSize.height < 420;
    final compactW = screenSize.width < 420;
    final secondaryColor = dark
        ? const Color(0xFFD1D1D6)
        : const Color(0xFF484852);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: compactH
            ? 44
            : (compactW && textScale >= 1.3 ? 64 : null),
        titleSpacing: compactW ? 4 : null,
        title: const Text(
          'Доступ к реестру УК',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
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
            padding: EdgeInsets.fromLTRB(
              compactW ? 12 : 16,
              compactH ? 6 : 12,
              compactW ? 12 : 16,
              36,
            ),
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
                  style: TextStyle(
                    fontSize: compactH ? 15.5 : 16.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    letterSpacing: -0.25,
                    color: cs.onSurface,
                  ),
                ),
                SizedBox(height: compactH ? 3 : 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _statusBadge(
                      data['effective_status'] as String? ?? '',
                      dark: dark,
                      compact: compactH,
                    ),
                    Text(
                      'Версия ${data['version']}',
                      style: TextStyle(
                        fontSize: compactH ? 12.5 : 13,
                        fontWeight: FontWeight.w500,
                        height: 1.25,
                        color: secondaryColor,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: compactH ? 6 : 12),
                _buildGrantCard(
                  data: data,
                  theme: theme,
                  cs: cs,
                  secondaryColor: secondaryColor,
                  compactH: compactH,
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
                    if (!_regional) ...[
                      const SizedBox(height: 6),
                      _buildFieldLabel('Муниципалитеты', cs: cs),
                      Semantics(
                        container: true,
                        label: 'Муниципалитеты',
                        child: TextField(
                          controller: _territories,
                          decoration: InputDecoration(
                            hintText: 'Махачкала; Каспийск',
                            hintMaxLines: 2,
                            helperText:
                                'Точные названия из реестра через точку с запятой',
                            helperMaxLines: 6,
                            helperStyle: TextStyle(
                              fontSize: 12.5,
                              height: 1.3,
                              color: secondaryColor,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    _buildValidityTile(cs: cs, secondaryColor: secondaryColor),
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
                    for (final employee in _employees)
                      _employee(
                        employee,
                        cs: cs,
                        secondaryColor: secondaryColor,
                      ),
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

  Widget _statusBadge(
    String status, {
    required bool dark,
    required bool compact,
  }) {
    final color = switch (status) {
      'active' => dark ? const Color(0xFF30D158) : const Color(0xFF157A36),
      'suspended' => dark ? const Color(0xFFFFB340) : const Color(0xFFB25000),
      _ => dark ? const Color(0xFFD1D1D6) : const Color(0xFF484852),
    };
    final bg = switch (status) {
      'active' => color.withAlpha(dark ? 42 : 24),
      'suspended' => color.withAlpha(dark ? 44 : 26),
      _ => dark ? Colors.white.withAlpha(24) : Colors.black.withAlpha(14),
    };
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 9,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        registryStatusLabel(status),
        style: TextStyle(
          fontSize: compact ? 12 : 12.5,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: color,
        ),
      ),
    );
  }

  Widget _buildGrantCard({
    required _Map data,
    required ThemeData theme,
    required ColorScheme cs,
    required Color secondaryColor,
    required bool compactH,
  }) {
    final canToggle = data['organization_active'] == true;
    final hasActions = data['status'] != 'revoked';
    return IosGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            color: Colors.transparent,
            child: MergeSemantics(
              key: const Key('registry-grant-switch'),
              child: InkWell(
                canRequestFocus: canToggle,
                onTap: canToggle
                    ? () => setState(() => _enabled = !_enabled)
                    : null,
                child: Semantics(
                  enabled: canToggle,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      14,
                      compactH ? 7 : 14,
                      12,
                      hasActions ? (compactH ? 5 : 9) : (compactH ? 5 : 11),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                'Разрешить организации изменять общий реестр',
                                style: TextStyle(
                                  fontSize: compactH ? 14 : 15,
                                  fontWeight: FontWeight.w600,
                                  height: 1.22,
                                  color: canToggle
                                      ? cs.onSurface
                                      : secondaryColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ExcludeFocus(
                              child: Switch.adaptive(
                                materialTapTargetSize: compactH
                                    ? MaterialTapTargetSize.shrinkWrap
                                    : MaterialTapTargetSize.padded,
                                value: _enabled,
                                onChanged: canToggle
                                    ? (v) => setState(() => _enabled = v)
                                    : null,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: compactH ? 3 : 6),
                        Text(
                          canToggle
                              ? 'Изменения будут видны всем организациям. Доступ получают только отмеченные сотрудники.'
                              : 'Организация отключена. Выдать допуск можно после её активации.',
                          style: TextStyle(
                            fontSize: compactH ? 12.5 : 13,
                            height: compactH ? 1.28 : 1.35,
                            color: secondaryColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (hasActions) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Divider(
                height: 1,
                thickness: 0.75,
                color: AppTheme.glassBorder(context),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                compactH ? 2 : 4,
                12,
                compactH ? 4 : 10,
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 2,
                alignment: WrapAlignment.start,
                children: [
                  if (data['status'] == 'active')
                    TextButton(
                      onPressed: () => _save('suspended'),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: compactH ? 4 : 6,
                        ),
                        minimumSize: Size(0, compactH ? 34 : 40),
                        tapTargetSize: compactH
                            ? MaterialTapTargetSize.shrinkWrap
                            : MaterialTapTargetSize.padded,
                      ),
                      child: const Text('Приостановить'),
                    ),
                  TextButton(
                    onPressed: () => _save('revoked'),
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                      padding: EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: compactH ? 4 : 6,
                      ),
                      minimumSize: Size(0, compactH ? 34 : 40),
                      tapTargetSize: compactH
                          ? MaterialTapTargetSize.shrinkWrap
                          : MaterialTapTargetSize.padded,
                    ),
                    child: const Text('Отозвать допуск'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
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

  Widget _buildFieldLabel(String text, {required ColorScheme cs}) =>
      ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: cs.onSurface,
            ),
          ),
        ),
      );

  Widget _buildValidityTile({
    required ColorScheme cs,
    required Color secondaryColor,
  }) => Material(
    color: Colors.transparent,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: MergeSemantics(
            child: Semantics(
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _pickDate,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.event_outlined,
                          size: 20,
                          color: secondaryColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _date(_until),
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.28,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                        if (_until == null) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right,
                            size: 22,
                            color: secondaryColor,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_until != null)
          IconButton(
            tooltip: 'Снять срок',
            icon: const Icon(Icons.close, size: 20),
            padding: const EdgeInsets.all(8),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            visualDensity: VisualDensity.standard,
            onPressed: () => setState(() => _until = null),
          ),
      ],
    ),
  );

  Widget _employee(
    _Map user, {
    required ColorScheme cs,
    required Color secondaryColor,
  }) {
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
          const SizedBox(height: 8),
          _buildFieldLabel('Территории сотрудника', cs: cs),
          Semantics(
            container: true,
            label: 'Территории сотрудника',
            child: TextFormField(
              key: ValueKey(op),
              initialValue: op.territories,
              onChanged: (value) => op.territories = value,
              decoration: InputDecoration(
                helperText:
                    'Через точку с запятой. Пустое поле означает всю территорию организации.',
                helperMaxLines: 6,
                helperStyle: TextStyle(
                  fontSize: 12.5,
                  height: 1.3,
                  color: secondaryColor,
                ),
              ),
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
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final secondaryColor = dark
        ? const Color(0xFFD1D1D6)
        : const Color(0xFF484852);
    final mq = MediaQuery.of(context);
    final availH = mq.size.height - mq.viewInsets.bottom;
    final narrow = mq.size.width < 420;
    final hPad = narrow ? 14.0 : 18.0;

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: narrow ? 12 : 24,
        vertical: availH < 260 ? 4 : (availH < 360 ? 10 : 16),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.dialogCornerRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final boxH = constraints.maxHeight;
            final tightH = boxH < 250;
            final compactH = boxH < 340;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      tightH ? 4 : (compactH ? 12 : 16),
                      hPad,
                      tightH ? 4 : 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          active
                              ? 'Подтвердите доступ'
                              : widget.status == 'revoked'
                              ? 'Отозвать допуск?'
                              : 'Приостановить допуск?',
                          style: TextStyle(
                            fontSize: tightH ? 15.5 : 18,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                            color: cs.onSurface,
                          ),
                        ),
                        SizedBox(height: tightH ? 4 : 8),
                        Text(
                          widget.name,
                          style: TextStyle(
                            fontSize: tightH ? 13.5 : 15,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                            color: cs.onSurface,
                          ),
                        ),
                        SizedBox(height: tightH ? 4 : 6),
                        Text(
                          active
                              ? 'Изменения в реестре будут видны всем организациям.'
                              : 'Доступ к записи прекратится у всех сотрудников. При повторной выдаче выберите операторов заново. Опубликованные сведения сохранятся.',
                          style: TextStyle(
                            fontSize: tightH ? 12.5 : 13.5,
                            height: 1.32,
                            color: secondaryColor,
                          ),
                        ),
                        for (final item in widget.summary)
                          Padding(
                            padding: EdgeInsets.only(top: tightH ? 4 : 8),
                            child: Text(
                              item,
                              style: TextStyle(
                                fontSize: tightH ? 12.5 : 13.5,
                                height: 1.32,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 0.75,
                  color: AppTheme.glassBorder(context),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    hPad,
                    tightH ? 5 : 10,
                    hPad,
                    tightH ? 5 : 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExcludeSemantics(
                        child: Padding(
                          padding: EdgeInsets.only(bottom: tightH ? 2 : 5),
                          child: Text(
                            'Причина изменения',
                            style: TextStyle(
                              fontSize: tightH ? 12 : 13,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                      ),
                      Semantics(
                        container: true,
                        label: 'Причина изменения',
                        child: TextField(
                          key: const Key('registry-reason'),
                          maxLength: 500,
                          minLines: 1,
                          maxLines: tightH ? 2 : 3,
                          style: TextStyle(
                            fontSize: tightH ? 13.5 : 15,
                            height: 1.2,
                            color: cs.onSurface,
                          ),
                          decoration: InputDecoration(
                            isDense: tightH,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: tightH ? 5 : 10,
                            ),
                            counterStyle: TextStyle(
                              fontSize: tightH ? 10.5 : 12,
                              height: 1.05,
                              color: secondaryColor,
                            ),
                          ),
                          onChanged: (text) =>
                              setState(() => _reason = text.trim()),
                        ),
                      ),
                      SizedBox(height: tightH ? 4 : 8),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: narrow ? 6 : 8,
                        runSpacing: 6,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.symmetric(
                                horizontal: narrow ? 8 : 10,
                                vertical: tightH ? 4 : 8,
                              ),
                              minimumSize: Size(0, tightH ? 36 : 42),
                              tapTargetSize: tightH
                                  ? MaterialTapTargetSize.shrinkWrap
                                  : MaterialTapTargetSize.padded,
                            ),
                            child: const Text('Отмена'),
                          ),
                          FilledButton(
                            onPressed: _reason.isEmpty
                                ? null
                                : () => Navigator.pop(context, _reason),
                            style: FilledButton.styleFrom(
                              padding: EdgeInsets.symmetric(
                                horizontal: narrow ? 12 : 14,
                                vertical: tightH ? 4 : 8,
                              ),
                              minimumSize: Size(0, tightH ? 36 : 42),
                              tapTargetSize: tightH
                                  ? MaterialTapTargetSize.shrinkWrap
                                  : MaterialTapTargetSize.padded,
                            ),
                            child: const Text('Подтвердить'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
