import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'finance_api.dart';

class FinanceSetup extends ConsumerStatefulWidget {
  const FinanceSetup({super.key, this.readiness = false});
  final bool readiness;
  @override
  ConsumerState<FinanceSetup> createState() => _FinanceSetupState();
}

class _FinanceSetupState extends ConsumerState<FinanceSetup> {
  late final FinanceApi api = ref.read(financeApiProvider);
  final zone = TextEditingController();
  bool busy = false;
  bool enabled = true;
  String? error;
  Map<String, dynamic>? value;
  DateTimeRange? range;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    zone.dispose();
    super.dispose();
  }

  String day(DateTime date) => date.toIso8601String().substring(0, 10);

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      value = null;
    });
    try {
      final result = await api.get(
        widget.readiness ? '/readiness' : '/context',
        query: range == null
            ? null
            : {'date_from': day(range!.start), 'date_to': day(range!.end)},
      );
      if (!mounted) return;
      value = Map<String, dynamic>.from(result as Map);
      enabled = value!['enabled'] == true;
      zone.text = value!['timezone'].toString();
    } catch (e) {
      if (mounted) error = financeError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (busy || zone.text.trim().isEmpty) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Применить для всей организации?'),
        content: Text(
          enabled
              ? 'День учёта и график начислений будут определяться по часовому поясу ${zone.text.trim()}.'
              : 'Проведение движений будет приостановлено. Перед возобновлением сверьте журнал с кассой и банком.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Применить'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await api.put('/settings', {
        'timezone': zone.text.trim(),
        'enabled': enabled,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Настройки учёта сохранены')),
      );
      busy = false;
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

  Future<void> dates() async {
    final end =
        DateTime.tryParse(value?['checked_on']?.toString() ?? '') ??
        DateTime.now();
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: end,
      initialDateRange: range,
      helpText: 'Период сверки',
    );
    if (selected == null || !mounted) return;
    range = selected;
    await load();
  }

  List<Widget> checks(Map<String, dynamic> data) {
    final theme = Theme.of(context);
    return [
      Text(
        data['ready'] == true
            ? 'Контрольные проверки пройдены'
            : 'Есть вопросы к учёту',
        style: theme.textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      Text('${data['date_from']} — ${data['date_to']} · ${data['timezone']}'),
      const SizedBox(height: 12),
      for (final check in data['checks'] as List)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: switch (check['status']) {
            'ok' => const Icon(Icons.check_circle_outline, color: Colors.teal),
            'warning' => const Icon(Icons.info_outline, color: Colors.orange),
            _ => Icon(Icons.error_outline, color: theme.colorScheme.error),
          },
          title: Text(check['title'].toString()),
          subtitle: Text(check['detail'].toString()),
        ),
      const Divider(),
      Text('Сверка счетов', style: theme.textTheme.titleMedium),
      for (final row in data['accounts'] as List)
        ExpansionTile(
          title: Text(row['name'].toString()),
          subtitle: Text(
            'Расхождение ${formatMoney(row['difference_cents'] as int)}',
          ),
          children: [
            for (final item in const {
              'opening_cents': 'На начало',
              'income_cents': 'Поступило',
              'expense_cents': 'Израсходовано',
              'transfer_cents': 'Внутренние переводы',
              'closing_cents': 'На конец',
              'current_cents': 'Сейчас по счёту',
              'expected_cents': 'Сейчас по журналу',
              'restricted_cents': 'Ограничено',
              'reserved_cents': 'В резерве',
              'available_cents': 'Свободно',
            }.entries)
              if (row[item.key] is int)
                ListTile(
                  dense: true,
                  title: Text(item.value),
                  subtitle: Text(formatMoney(row[item.key] as int)),
                ),
            TextButton(
              onPressed: () => Navigator.pushNamed(
                context,
                '/finance/journal',
                arguments: row['id'],
              ),
              child: const Text('Открыть операции счёта'),
            ),
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ready = widget.readiness;
    return Scaffold(
      appBar: AppBar(
        title: Text(ready ? 'Проверка учёта' : 'Настройки учёта'),
        actions: [
          if (ready)
            IconButton(
              onPressed: busy ? null : dates,
              tooltip: 'Период',
              icon: const Icon(Icons.date_range_rounded),
            ),
          IconButton(
            onPressed: busy ? null : load,
            tooltip: 'Обновить',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (value != null)
                  if (ready)
                    ...checks(value!)
                  else ...[
                    Text(
                      'Часовой пояс организации',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: zone,
                      enabled: !busy,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Часовой пояс',
                        hintText: 'Europe/Moscow',
                        helperText:
                            'Используется для закрытия дней и расчётных периодов.',
                      ),
                    ),
                    const SizedBox(height: 16),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: enabled,
                      onChanged: busy
                          ? null
                          : (v) => setState(() => enabled = v),
                      title: const Text('Проведение операций'),
                      subtitle: const Text(
                        'При остановке учёта история сохраняется.',
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: busy ? null : save,
                      child: const Text('Сохранить настройки'),
                    ),
                    const Divider(height: 32),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.policy_outlined),
                      title: const Text('Правила организации'),
                      subtitle: const Text(
                        'Пять решений, дата применения и история утверждений',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: busy
                          ? null
                          : () =>
                                Navigator.pushNamed(context, '/finance/policy'),
                    ),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
