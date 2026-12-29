import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'finance_api.dart';
import 'finance_sync.dart';

class FinanceSetup extends ConsumerStatefulWidget {
  const FinanceSetup({super.key, this.readiness = false});
  final bool readiness;
  @override
  ConsumerState<FinanceSetup> createState() => _FinanceSetupState();
}

/// Shared by the two organization-wide editors. Incoming events only update
/// the baseline when the form is untouched. Reconciliation is always explicit.
mixin FinanceSettingEditor<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  late final FinanceApi api = ref.read(financeApiProvider);
  bool busy = false;
  bool _queued = false;
  bool _refreshing = false;
  String? error;
  String? _draftError;
  Map<String, dynamic>? _base, _latest, _draft;
  FinanceSync? get sync => financeSyncFor(api);

  String? get draftName;
  String get currentDescription;
  Map<String, dynamic> get inputs;
  void fill(Map<String, dynamic> values);
  Future<Map<String, dynamic>?> fetch();

  bool get validSession =>
      mounted &&
      identical(ref.read(financeApiProvider), api) &&
      sync?.denied != true;
  bool get dirty => _base != null && !mapEquals(_base, inputs);
  bool get conflict => !mapEquals(_base, _latest);
  bool get canSubmit =>
      !busy &&
      !_refreshing &&
      !conflict &&
      sync?.offline != true &&
      sync?.denied != true;

  void _accept(Map<String, dynamic> values) {
    _base = _latest;
    fill(values);
  }

  Future<void> load({bool saved = false}) async {
    if (!validSession) return;
    if (busy || _refreshing) {
      _queued = true;
      return;
    }
    setState(() {
      _refreshing = true;
      busy = saved || _latest == null;
      error = null;
    });
    try {
      final result = await fetch();
      if (!validSession) return;
      if (result != null) {
        final preserve = !saved && dirty;
        _latest = result;
        if (saved || (!preserve && !mapEquals(result, _base))) {
          _accept(result);
        }
        if (sync != null && draftName != null) {
          try {
            _draft = await sync!.readDraft(draftName!);
            _draftError = null;
          } catch (_) {
            _draftError = 'Не удалось прочитать локальный черновик.';
          }
        }
      }
    } catch (e) {
      if (mounted) error = financeError(e);
    } finally {
      _refreshing = false;
      _done();
    }
  }

  void _done() {
    if (!mounted) return;
    setState(() => busy = false);
    if (_queued) {
      _queued = false;
      load();
    }
  }

  Future<void> _storeDraft({bool remove = false}) async {
    if (busy || !validSession || _refreshing || draftName == null) return;
    if (remove) {
      final consent = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Удалить локальный черновик?'),
          content: const Text(
            'Поля на экране и настройки организации останутся прежними.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Удалить'),
            ),
          ],
        ),
      );
      if (!validSession || consent != true || busy || _refreshing) return;
    }
    setState(() => busy = true);
    try {
      if (remove) {
        await sync!.deleteDraft(draftName!);
        _draft = null;
      } else {
        final data = {'base': _base, 'values': inputs};
        await sync!.saveDraft(draftName!, data);
        _draft = data;
      }
      _draftError = null;
    } catch (_) {
      _draftError = 'Не удалось изменить черновик на устройстве.';
    } finally {
      _done();
    }
  }

  Future<void> _restore() async {
    final draft = _draft;
    if (draft == null || busy || !validSession) return;
    final raw = draft['values'];
    final baseline = draft['base'];
    if (raw is! Map ||
        baseline is! Map ||
        _latest == null ||
        (raw.containsKey('effective_on') &&
            DateTime.tryParse(raw['effective_on'].toString()) == null) ||
        !_latest!.keys.every(baseline.containsKey) ||
        !_latest!.entries.every(
          (e) => raw[e.key]?.runtimeType == e.value.runtimeType,
        )) {
      setState(() => _draftError = 'Не удалось проверить поля черновика.');
      return;
    }
    final stale = !mapEquals(baseline, _latest);
    final latest = _latest;
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Восстановить черновик?'),
        content: Text(
          '${stale ? "После сохранения данные изменились. $currentDescription " : ""}'
          'Текущий ввод будет заменён. Для применения нужно отдельное подтверждение.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Восстановить'),
          ),
        ],
      ),
    );
    if (!validSession ||
        approved != true ||
        busy ||
        !mapEquals(latest, _latest)) {
      return;
    }
    setState(() {
      _base = Map<String, dynamic>.from(baseline);
      fill(Map<String, dynamic>.from(raw));
    });
  }

  Future<void> commit({
    required String path,
    required Map<String, dynamic> data,
    required String success,
  }) async {
    if (!validSession || !canSubmit) return;
    setState(() {
      busy = true;
      error = null;
    });
    var sent = false;
    try {
      if (sync != null) {
        final current = await fetch();
        if (!validSession || current == null) return;
        _latest = current;
        if (conflict || sync!.offline) return;
      }
      await api.put(path, data);
      if (!mounted || !validSession) return;
      sent = true;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(success)));
      if (_draft != null &&
          draftName != null &&
          sync != null &&
          _draft!['values'] is Map &&
          mapEquals(_draft!['values'] as Map, inputs)) {
        try {
          await sync!.deleteDraft(draftName!);
          _draft = null;
        } catch (_) {
          _draftError =
              'Настройки приняты. Не удалось удалить локальный черновик.';
        }
      }
    } catch (e) {
      if (mounted) error = financeError(e);
    } finally {
      if (sent && validSession) {
        _queued = false;
        busy = false;
        await load(saved: true);
      } else {
        _done();
      }
    }
  }

  Widget syncedBody(Widget Function() form) {
    final binding = sync;
    if (binding == null) return form();
    return ListenableBuilder(
      listenable: binding,
      builder: (_, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FinanceSyncBar(api: api),
          if (!binding.denied) Expanded(child: form()),
        ],
      ),
    );
  }

  List<Widget> get localControls => [
    if (sync != null && draftName != null) ...[
      if (conflict) ...[
        Text(
          'Данные организации изменились. $currentDescription Ваш ввод сохранён на экране.',
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: busy ? null : () => setState(() => _accept(_latest!)),
              child: const Text('Взять текущие данные'),
            ),
            TextButton(
              onPressed: busy ? null : () => setState(() => _base = _latest),
              child: const Text('Сверено, оставить мой ввод'),
            ),
          ],
        ),
      ],
      if (_draftError != null)
        Text(_draftError!)
      else if (_draft != null)
        const Text('Есть локальный черновик. Изменения не применены.'),
      Wrap(
        children: [
          if (dirty)
            TextButton.icon(
              onPressed: busy || _refreshing ? null : _storeDraft,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Сохранить черновик'),
            ),
          if (_draft != null) ...[
            TextButton(
              onPressed: busy ? null : _restore,
              child: const Text('Открыть черновик'),
            ),
            TextButton(
              onPressed: busy || _refreshing
                  ? null
                  : () => _storeDraft(remove: true),
              child: const Text('Удалить черновик'),
            ),
          ],
        ],
      ),
      if (sync!.offline)
        const Text('Применить изменения можно после подключения к серверу.'),
    ],
  ];
}

class _FinanceSetupState extends ConsumerState<FinanceSetup>
    with FinanceLiveState<FinanceSetup>, FinanceSettingEditor<FinanceSetup> {
  final zone = TextEditingController();
  bool enabled = true;
  Map<String, dynamic>? value;
  DateTimeRange? range;

  @override
  String? get draftName => widget.readiness ? null : 'ui/settings/general';

  @override
  String get currentDescription =>
      'Часовой пояс ${value?['timezone']}, проведение операций ${value?['enabled'] == true ? "включено" : "отключено"}.';

  @override
  Map<String, dynamic> get inputs => {
    'timezone': zone.text,
    'enabled': enabled,
  };

  @override
  void fill(Map<String, dynamic> values) {
    enabled = values['enabled'] as bool;
    zone.text = values['timezone'] as String;
  }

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

  @override
  Future<Map<String, dynamic>?> fetch() async {
    final result = await api.get(
      widget.readiness ? '/readiness' : '/context',
      query: range == null
          ? null
          : {'date_from': day(range!.start), 'date_to': day(range!.end)},
    );
    if (!validSession) return null;
    value = Map<String, dynamic>.from(result as Map);
    if (widget.readiness) return null;
    return {
      'timezone': value!['timezone'].toString(),
      'enabled': value!['enabled'] == true,
    };
  }

  Future<void> save() async {
    if (busy || zone.text.trim().isEmpty) return;
    final proposed = inputs;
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
    if (confirm != true || !validSession || !mapEquals(proposed, inputs)) {
      return;
    }
    await commit(
      path: '/settings',
      data: {
        'timezone': zone.text.trim(),
        'enabled': enabled,
        if (sync != null) ...{
          'expected_timezone': _base!['timezone'],
          'expected_enabled': _base!['enabled'],
        },
      },
      success: 'Настройки учёта сохранены',
    );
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
    watchFinance(api, load);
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
      body: syncedBody(
        () => SafeArea(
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
                        onChanged: (_) => setState(() {}),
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
                      ...localControls,
                      FilledButton(
                        onPressed: canSubmit ? save : null,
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
                            : () => Navigator.pushNamed(
                                context,
                                '/finance/policy',
                              ),
                      ),
                    ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
