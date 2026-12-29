import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'finance_api.dart';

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

class _PolicyState extends ConsumerState<FinancePolicy> {
  final fields = {for (final k in _rules.keys) k: TextEditingController()};
  final form = GlobalKey<FormState>();
  late final api = ref.read(financeApiProvider);
  List<Map> versions = [];
  int? active;
  DateTime? day;
  String? error;
  bool busy = true;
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

  Future<void> load() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await api.get('/policy');
      if (!mounted) return;
      versions = (result['versions'] as List).cast<Map>();
      active = result['active'] as int?;
      final last = versions.firstOrNull;
      final today = DateTime.parse(result['today'] as String);
      final start = DateTime.tryParse(last?['effective_on'] ?? '');
      day = start != null && start.isAfter(today) ? start : today;
      for (final f in fields.entries) {
        f.value.text = last?[f.key] ?? '';
      }
    } catch (e) {
      if (mounted) error = financeError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: versions.isEmpty
          ? DateTime(1900)
          : DateTime.parse(versions.first['effective_on']),
      lastDate: DateTime(9999, 12, 31),
    );
    if (date != null && mounted) setState(() => day = date);
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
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
    if (agreed != true || busy || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await api.put('/policy', {
        'version': versions.firstOrNull?['version'] ?? 0,
        'effective_on': iso,
        for (final f in fields.entries) f.key: f.value.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Решения сохранены в истории')),
      );
      await load();
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = financeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Правила организации')),
      body: SafeArea(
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
                          subtitle: Text('Утвердил(а) ${row["approved_name"]}'),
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
                      FilledButton(
                        onPressed: busy ? null : submit,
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
    );
  }
}
