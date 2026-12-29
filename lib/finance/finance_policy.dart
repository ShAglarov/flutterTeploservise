import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'finance_setup.dart' show FinanceSettingEditor;
import 'finance_sync.dart';

const _rules = {
  'funds': (
    'Использование средств',
    'Какие суммы собственные, агентские или целевые?',
  ),
  'purchases': ('Оплата закупки', 'Кто подтверждает покупку и из какой кассы?'),
  'act': ('Назначение акта', 'Какой документ разрешает покупку?'),
  'net_pay': (
    'Сумма к выдаче',
    'Как бухгалтер определяет сумму после удержаний?',
  ),
  'gph': (
    'Вознаграждение по ГПХ',
    'Когда возникает долг и как определить срок выплаты?',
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
    day = DateTime.parse(values['effective_on']);
    _inputVersion = values['version'] as int;
    for (final f in fields.entries) {
      f.value.text = values[f.key] as String;
    }
  }

  @override
  Future<Map<String, dynamic>?> fetch() async {
    final result = await api.get('/policy');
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
    final date = await showDatePicker(
      context: context,
      initialDate: day!.isBefore(first) ? first : day,
      firstDate: first,
      lastDate: DateTime(9999, 12, 31),
    );
    if (date != null && mounted) setState(() => day = date);
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    final proposed = inputs;
    final agreed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Утвердить правила?'),
        content: Text(
          'Ваше имя и дата применения $iso сохранятся в истории организации. Для исправления потребуется новая версия.',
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

  @override
  Widget build(BuildContext context) {
    watchFinance(api, load);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Правила организации')),
      body: syncedBody(
        () => SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (busy) const LinearProgressIndicator(),
                      if (day != null) ...[
                        Text(
                          active == null
                              ? 'Пока нет действующей версии'
                              : 'Действует версия №$active',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Зафиксируйте пять решений для сотрудников организации. Права, ограничения на счетах и условия договоров настраиваются отдельно.',
                        ),
                        for (final row in versions)
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: Text(
                              '№${row["version"]} · с ${row["effective_on"]}',
                            ),
                            subtitle: Text(
                              'Утвердил(а) ${row["approved_name"]}',
                            ),
                            children: [
                              for (final r in _rules.entries)
                                ListTile(
                                  title: Text(r.value.$1),
                                  subtitle: Text(row[r.key]),
                                ),
                            ],
                          ),
                        const Divider(height: 32),
                        Text(
                          'Новая редакция',
                          style: theme.textTheme.titleMedium,
                        ),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.event_outlined),
                          title: Text('Применять с $iso'),
                          onTap: busy ? null : pickDate,
                        ),
                        for (final r in _rules.entries)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: TextFormField(
                              controller: fields[r.key],
                              onChanged: (_) => setState(() {}),
                              enabled: !busy,
                              maxLength: 1000,
                              minLines: 2,
                              maxLines: 6,
                              decoration: InputDecoration(
                                labelText: r.value.$1,
                                helperText: r.value.$2,
                                helperMaxLines: 4,
                                alignLabelWithHint: true,
                                border: const OutlineInputBorder(),
                              ),
                              validator: (v) => (v ?? '').trim().length < 3
                                  ? 'Заполните решение'
                                  : null,
                            ),
                          ),
                        ...localControls,
                        FilledButton(
                          onPressed: canSubmit ? submit : null,
                          child: const Text('Утвердить редакцию'),
                        ),
                      ],
                      if (error != null) ...[
                        Text(
                          error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                        TextButton(
                          onPressed: busy ? null : load,
                          child: Text(
                            day == null
                                ? 'Повторить'
                                : 'Загрузить сохранённую версию заново',
                          ),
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
    );
  }
}
