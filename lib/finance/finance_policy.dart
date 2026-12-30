import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'finance_guide.dart';
import 'finance_setup.dart' show FinanceSettingEditor;
import 'finance_sync.dart';

const _rules = {
  'funds': (
    'Использование средств',
    'Какие суммы можно тратить на нужды организации, какие перечисляют другим, а какие идут на конкретную цель?',
  ),
  'purchases': (
    'Оплата закупки',
    'Кто согласует закупку и из какой кассы или с какого счёта её оплачивают?',
  ),
  'act': (
    'Назначение акта',
    'Какой документ служит основанием для покупки и кто его подписывает?',
  ),
  'net_pay': (
    'Сумма к выдаче',
    'Как бухгалтер определяет сумму после удержаний?',
  ),
  'gph': (
    'Вознаграждение по ГПХ',
    'Когда возникает обязанность оплатить работу по договору и как определить срок выплаты?',
  ),
};

class FinancePolicy extends ConsumerStatefulWidget {
  const FinancePolicy({super.key});
  @override
  ConsumerState<FinancePolicy> createState() => _PolicyState();
}

class _PolicyState extends ConsumerState<FinancePolicy>
    with FinanceLiveState<FinancePolicy>, FinanceSettingEditor<FinancePolicy> {
  final fields = {for (final k in _rules.keys) k: TextEditingController()};
  final form = GlobalKey<FormState>();
  final sections = {for (final k in _rules.keys) k: GlobalKey()};
  bool _checked = false;
  bool _complete(String? value) => (value ?? '').trim().length >= 3;
  String _dateLabel(String value) => value.split('-').reversed.join('.');
  bool get _beforeLatest =>
      versions.isNotEmpty &&
      day!.isBefore(DateTime.parse(versions.first['effective_on']));
  List<Map> versions = [];
  int? active;
  DateTime? day;
  int _inputVersion = 0;
  String get iso => day!.toIso8601String().substring(0, 10);

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  String get draftName => 'ui/settings/policy';

  @override
  String get currentDescription =>
      'Последняя редакция №${versions.firstOrNull?['version'] ?? 0}.';

  @override
  Map<String, dynamic> get inputs => {
    'version': _inputVersion,
    'effective_on': iso,
    for (final f in fields.entries) f.key: f.value.text,
  };

  @override
  void fill(Map<String, dynamic> values) {
    _checked = false;
    day = DateTime.parse(values['effective_on']);
    _inputVersion = values['version'] as int;
    for (final f in fields.entries) {
      f.value.text = values[f.key] as String;
    }
  }

  @override
  Future<Map<String, dynamic>?> fetch() async {
    final result = await api.get('/policy');
    loadedKey = '/policy';
    if (!validSession) return null;
    versions = (result['versions'] as List)
        .map((row) => Map.of(row as Map))
        .toList();
    active = result['active'] as int?;
    final last = versions.firstOrNull;
    final today = DateTime.parse(result['today'] as String);
    final start = DateTime.tryParse(last?['effective_on'] ?? '');
    final defaultDay = start != null && start.isAfter(today) ? start : today;
    return {
      'version': last?['version'] ?? 0,
      'effective_on': defaultDay.toIso8601String().substring(0, 10),
      for (final f in fields.keys) f: last?[f] ?? '',
    };
  }

  Future<void> pickDate() async {
    final first = versions.isEmpty
        ? DateTime(1900)
        : DateTime.parse(versions.first['effective_on']);
    final selected = day;
    final date = await showDatePicker(
      context: context,
      helpText: 'С какого дня применять правила?',
      initialDate: day!.isBefore(first) ? first : day,
      firstDate: first,
      lastDate: DateTime(9999, 12, 31),
    );
    if (date != null && validSession && !busy && selected == day) {
      setState(() => day = date);
    }
  }

  Future<void> submit() async {
    if (!canSubmit || _beforeLatest) return;
    if (!form.currentState!.validate()) {
      setState(() => _checked = true);
      final missing = fields.entries.firstWhere(
        (e) => !_complete(e.value.text),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final section = sections[missing.key]?.currentContext;
        if (section != null && mounted) {
          Scrollable.ensureVisible(
            section,
            duration: const Duration(milliseconds: 220),
          );
        }
      });
      return;
    }
    final proposed = inputs;
    final agreed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Утвердить правила?'),
        content: Text(
          'Дата начала действия — ${_dateLabel(iso)}. Ваше имя и все пять решений сохранятся в истории. Для исправления понадобится новая редакция.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Утвердить'),
          ),
        ],
      ),
    );
    if (agreed != true || !validSession || !mapEquals(proposed, inputs)) return;
    await commit(
      path: '/policy',
      data: {
        'version': versions.firstOrNull?['version'] ?? 0,
        'effective_on': iso,
        for (final f in fields.entries) f.key: f.value.text.trim(),
      },
      success: 'Решения сохранены в истории',
    );
  }

  Widget _decision(String id, int number) {
    final theme = Theme.of(context);
    final (label, hint) = _rules[id]!;
    return Card(
      key: sections[id],
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('$number. $label', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              hint,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Semantics(
              label: label,
              child: TextFormField(
                controller: fields[id],
                onChanged: (_) => setState(() {}),
                enabled: !busy,
                maxLength: 1000,
                minLines: 2,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Ваше решение',
                  hintMaxLines: 2,
                  errorMaxLines: 3,
                  border: OutlineInputBorder(),
                ),
                autovalidateMode: _checked
                    ? AutovalidateMode.always
                    : AutovalidateMode.disabled,
                validator: (v) => _complete(v) ? null : 'Заполните решение',
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _history(ThemeData theme) => [
    const SizedBox(height: 22),
    Text('История утверждений', style: theme.textTheme.titleMedium),
    const SizedBox(height: 6),
    Text(
      'Нажмите на редакцию, чтобы прочитать решения.',
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    ),
    for (final row in versions)
      Card(
        margin: const EdgeInsets.only(top: 10),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: ValueKey(row['version']),
          shape: const Border(),
          title: Text(
            '№${row["version"]} · с ${_dateLabel(row["effective_on"])}',
          ),
          subtitle: Text('Утвердил(а) ${row["approved_name"]}'),
          children: [
            for (final r in _rules.entries)
              ListTile(title: Text(r.value.$1), subtitle: Text(row[r.key])),
          ],
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    watchFinance(api, load);
    final theme = Theme.of(context);
    final completed = fields.values.where((c) => _complete(c.text)).length;
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Правила организации'),
        ),
        actions: [
          IconButton(
            onPressed: busy ? null : load,
            tooltip: 'Обновить правила',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: syncedBody(
        () => SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                child: Form(
                  key: form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (busy) const LinearProgressIndicator(),
                      if (day != null) ...[
                        FinanceGuide(
                          topic: 'overview',
                          showAi: false,
                          title: active == null
                              ? 'Пока нет действующей версии'
                              : 'Действует версия №$active',
                          hint:
                              'Укажите дату и пять решений. Права сотрудников, ограничения на счетах и условия договоров настраиваются отдельно.',
                          steps: const [
                            'Установите день, с которого сотрудники будут применять эти правила. Можно выбрать будущую дату.',
                            'Запишите решения вашей организации по каждому вопросу. Если редакция уже есть, сначала проверьте заполненные поля.',
                            'Нажмите «Утвердить редакцию» и проверьте дату. Решения сохранятся в истории после подтверждения.',
                            'Ищите предыдущие версии в разделе «История утверждений» под формой.',
                          ],
                        ),
                        Text(
                          'Новая редакция',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Заполнено $completed из ${fields.length} · от 3 символов в каждом решении',
                        ),
                        Card(
                          margin: const EdgeInsets.symmetric(vertical: 14),
                          child: ListTile(
                            title: Text('Применять с ${_dateLabel(iso)}'),
                            subtitle: Text(
                              versions.isEmpty
                                  ? 'Нажмите, чтобы изменить дату'
                                  : 'Не раньше ${_dateLabel(versions.first["effective_on"])}',
                              style: _beforeLatest
                                  ? TextStyle(color: theme.colorScheme.error)
                                  : null,
                            ),
                            trailing: Icon(
                              Icons.calendar_today_rounded,
                              color: theme.colorScheme.primary,
                            ),
                            onTap: busy ? null : pickDate,
                          ),
                        ),
                        for (final (index, id) in _rules.keys.indexed)
                          _decision(id, index + 1),
                        ...localControls,
                        if (_beforeLatest) ...[
                          Text(
                            'Дата в черновике раньше последней версии. Выберите другую дату в начале формы.',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                          const SizedBox(height: 8),
                        ],
                        FilledButton(
                          onPressed: canSubmit && !_beforeLatest
                              ? submit
                              : null,
                          child: const Text('Утвердить редакцию'),
                        ),
                      ],
                      if (error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: busy ? null : load,
                          child: Text(
                            day == null ? 'Повторить' : 'Обновить историю',
                          ),
                        ),
                      ],
                      if (versions.isNotEmpty) ..._history(theme),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
