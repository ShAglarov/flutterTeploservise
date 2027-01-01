import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../utils/app_theme.dart';
import '../utils/gis_dictionaries.dart' show gisTimezones;
import 'finance_api.dart';
import 'finance_guide.dart';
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
  String? loadedKey;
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
          scrollable: true,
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
        scrollable: true,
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
          FinanceSyncBar(api: api, keys: [?loadedKey]),
          if (!binding.denied) Expanded(child: form()),
        ],
      ),
    );
  }

  List<Widget> get localControls {
    if (sync == null || draftName == null) return const [];
    final locked = busy || _refreshing;
    final theme = Theme.of(context);
    return [
      if (conflict)
        Card(
          color: theme.colorScheme.secondaryContainer,
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Данные организации изменились. $currentDescription Ваш ввод сохранён на экране.',
                  style: TextStyle(
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Выберите, какие данные оставить в форме. Изменения нужно подтвердить отдельно.',
                  style: TextStyle(
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: locked
                      ? null
                      : () => setState(() => _accept(_latest!)),
                  child: const Text('Взять текущие данные'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: locked
                      ? null
                      : () => setState(() => _base = _latest),
                  child: const Text('Сверено, оставить мой ввод'),
                ),
              ],
            ),
          ),
        ),
      if (_draftError != null)
        Text(_draftError!, style: TextStyle(color: theme.colorScheme.error))
      else if (_draft != null)
        const Text('Есть локальный черновик. Изменения не применены.'),
      if (sync!.offline)
        const Text('Применить изменения можно после подключения к серверу.'),
      if (dirty || _draft != null) ...[
        if (dirty && _draft == null)
          Text(
            'Черновик останется на этом устройстве. Другие сотрудники его не увидят.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            if (dirty)
              OutlinedButton(
                onPressed: locked ? null : _storeDraft,
                child: const Text('Сохранить черновик'),
              ),
            if (_draft != null) ...[
              OutlinedButton(
                onPressed: locked ? null : _restore,
                child: const Text('Открыть черновик'),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                onPressed: locked ? null : () => _storeDraft(remove: true),
                child: const Text('Удалить черновик'),
              ),
            ],
          ],
        ),
      ],
      if (dirty || _draft != null || _draftError != null || sync!.offline)
        const SizedBox(height: 14),
    ];
  }
}

class _FinanceSetupState extends ConsumerState<FinanceSetup>
    with FinanceLiveState<FinanceSetup>, FinanceSettingEditor<FinanceSetup> {
  final zone = TextEditingController();
  bool enabled = true;
  Map<String, dynamic>? value;
  DateTimeRange? range;
  bool _onlyIssues = false;

  String? get zoneError {
    final id = zone.text.trim();
    if (id.isEmpty) {
      return 'Выберите город или введите название часового пояса.';
    }
    if (id.length > 80) return 'Сократите название до 80 символов.';
    return null;
  }

  Future<void> pickZone() async {
    if (!validSession || busy) return;
    FocusScope.of(context).unfocus();
    final initial = zone.text;
    final result = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => SafeArea(
        top: false,
        child: FractionallySizedBox(
          heightFactor: .78,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Выберите часовой пояс',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Закрыть',
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Подойдёт любой город из часового пояса вашей организации. Другой пояс можно вписать вручную.',
              ),
              const SizedBox(height: 8),
              for (final item in gisTimezones)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  title: Text(item.city),
                  subtitle: Text(item.id),
                  selected: initial.trim() == item.id,
                  trailing: initial.trim() == item.id
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.pop(ctx, item.id),
                ),
            ],
          ),
        ),
      ),
    );
    if (result == null || !validSession || busy || zone.text != initial) return;
    setState(() => zone.text = result);
  }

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
    final path = widget.readiness ? '/readiness' : '/context';
    final query = range == null
        ? null
        : {'date_from': day(range!.start), 'date_to': day(range!.end)};
    final result = await api.get(path, query: query);
    if (!validSession) return null;
    loadedKey = financeReadKey(path, query: query);
    value = Map<String, dynamic>.from(result as Map);
    if (widget.readiness) return null;
    return {
      'timezone': value!['timezone'].toString(),
      'enabled': value!['enabled'] == true,
    };
  }

  Future<void> save() async {
    if (busy || zoneError != null) return;
    final proposed = inputs;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Применить для всей организации?'),
        content: Text(
          'Часовой пояс — ${zone.text.trim()}.\n\n'
          '${enabled ? 'Проведение операций включено. По выбранному времени будут закрываться дни и рассчитываться даты начислений.' : 'Проведение операций будет приостановлено для всех сотрудников. История сохранится. Для возобновления включите переключатель и сохраните настройки.'}',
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
    if (selected == null || !validSession) return;
    range = selected;
    await load();
  }

  List<Widget> checks(Map<String, dynamic> data) {
    final theme = Theme.of(context);
    final checks = data['checks'] as List;
    final accounts = data['accounts'] as List;
    final errors = checks.where((c) => c['status'] == 'error').length;
    final warnings = checks.where((c) => c['status'] == 'warning').length;
    final canFilter =
        errors + warnings > 0 && checks.length > errors + warnings;
    final filtered = canFilter && _onlyIssues;
    final from = DateTime.parse(data['date_from'] as String);
    final to = DateTime.parse(data['date_to'] as String);
    String date(DateTime value) => day(value).split('-').reversed.join('.');
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FinanceGuide(
            topic: 'reports',
            title: 'Как сверить учёт?',
            hint:
                'Сверяйте поступления и расходы за выбранный период, а остатки на счетах — на сегодня.',
            steps: const [
              'Нажмите на даты, чтобы выбрать период. Если есть ошибки или предупреждения, проверьте их в первую очередь.',
              'В разделе «Сверка счетов» раскройте нужную кассу или счёт. Сравните текущий остаток с итогом по журналу.',
              'Нажмите «Открыть операции счёта», чтобы найти причину расхождения. После исправления вернитесь и обновите проверку.',
            ],
            from: from,
            to: to,
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 16),
            child: ListTile(
              title: Text('${date(from)} — ${date(to)}'),
              subtitle: Text('Период сверки · ${data['timezone']}'),
              trailing: Icon(
                Icons.date_range_rounded,
                color: theme.colorScheme.primary,
              ),
              onTap: busy ? null : dates,
            ),
          ),
          Text(
            data['ready'] != true
                ? 'Есть вопросы к учёту'
                : warnings > 0
                ? 'Есть предупреждения'
                : 'Контрольные проверки пройдены',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          if (errors + warnings > 0)
            Text('Ошибок — $errors · Предупреждений — $warnings'),
          if (canFilter) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => setState(() => _onlyIssues = !filtered),
              child: Text(
                filtered
                    ? 'Показать все проверки'
                    : 'Только ошибки и предупреждения',
              ),
            ),
          ],
          if (checks.isNotEmpty)
            Card(
              margin: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  for (final check in checks)
                    if (!filtered || check['status'] != 'ok')
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        leading: switch (check['status']) {
                          'ok' => Icon(
                            Icons.check_circle_outline,
                            color: AppTheme.green(context),
                            semanticLabel: 'В порядке',
                          ),
                          'warning' => Icon(
                            Icons.info_outline,
                            color: AppTheme.orange(context),
                            semanticLabel: 'Предупреждение',
                          ),
                          _ => Icon(
                            Icons.error_outline,
                            color: theme.colorScheme.error,
                            semanticLabel: 'Ошибка',
                          ),
                        },
                        title: Text(check['title'].toString()),
                        subtitle: Text(check['detail'].toString()),
                      ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text('Сверка счетов', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            accounts.isEmpty
                ? 'Пока нет счетов для сверки. Проверьте раздел «Кассы и счета» в меню «Ещё».'
                : 'Нажмите на счёт, чтобы сравнить остатки и открыть журнал.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      for (final row in accounts)
        Card(
          margin: const EdgeInsets.only(top: 12),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            key: PageStorageKey('readiness-account-${row['id']}'),
            shape: const Border(),
            title: Text(row['name'].toString()),
            subtitle: Text(
              row['difference_cents'] == 0
                  ? 'Остатки совпадают'
                  : 'Расхождение ${formatMoney(row['difference_cents'] as int)}',
            ),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            children: [
              for (final item in const {
                'opening_cents': 'На начало периода',
                'income_cents': 'Поступило',
                'expense_cents': 'Израсходовано',
                'transfer_cents': 'Внутренние переводы',
                'closing_cents': 'На конец периода',
                'current_cents': 'Сейчас по счёту',
                'expected_cents': 'Сейчас по журналу',
                'restricted_cents': 'Ограничено',
                'reserved_cents': 'В резерве',
                'available_cents': 'Свободно',
              }.entries)
                if (row[item.key] is int)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                          Text(item.value),
                          Text(
                            formatMoney(row[item.key] as int),
                            style: theme.textTheme.titleSmall,
                          ),
                        ],
                      ),
                    ),
                  ),
              OutlinedButton(
                onPressed: () => Navigator.pushNamed(
                  context,
                  '/finance/journal',
                  arguments: row['id'],
                ),
                child: const Text('Открыть операции счёта'),
              ),
            ],
          ),
        ),
    ];
  }

  List<Widget> _errors() => [
    if (error != null) ...[
      Semantics(
        liveRegion: true,
        child: Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: busy ? null : load,
        child: Text(value == null ? 'Повторить' : 'Обновить данные'),
      ),
      const SizedBox(height: 12),
    ],
  ];

  List<Widget> settings() {
    final theme = Theme.of(context);
    return [
      const FinanceGuide(
        topic: 'overview',
        showAi: false,
        title: 'Настройки для всей организации',
        hint:
            'Проверьте часовой пояс и режим работы. Изменения вступят в силу после подтверждения.',
        steps: [
          'Выберите город с тем же местным временем или впишите часовой пояс вручную.',
          'Чтобы временно остановить проведение операций, выключите переключатель. История останется доступной.',
          'Нажмите «Сохранить настройки» и проверьте данные в окне подтверждения.',
          'Чтобы описать порядок закупок и выплат, откройте «Правила организации». У правил своя дата начала действия.',
        ],
      ),
      Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Часовой пояс организации',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'По местному времени закрываются дни и расчётные периоды.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                label: 'Часовой пояс',
                child: TextField(
                  controller: zone,
                  onChanged: (_) => setState(() {}),
                  enabled: !busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    hintText: 'Europe/Moscow',
                    errorText: zoneError,
                    errorMaxLines: 5,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: busy ? null : pickZone,
                child: const Text('Выбрать по городу'),
              ),
            ],
          ),
        ),
      ),
      Card(
        margin: const EdgeInsets.only(bottom: 16),
        child: SwitchListTile.adaptive(
          value: enabled,
          onChanged: busy ? null : (v) => setState(() => enabled = v),
          title: const Text('Проведение операций'),
          subtitle: Text(
            enabled
                ? 'Сотрудники с нужными правами могут проводить операции.'
                : 'Операции будут приостановлены. Вы сможете просматривать историю.',
          ),
        ),
      ),
      ...localControls,
      ..._errors(),
      FilledButton(
        onPressed: canSubmit && zoneError == null ? save : null,
        child: const Text('Сохранить настройки'),
      ),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: const Icon(Icons.account_balance_outlined),
          title: const Text('Поступления банка'),
          subtitle: const Text('Выберите кассу для отчёта по каждому счёту.'),
          onTap: busy
              ? null
              : () => Navigator.pushNamed(context, '/finance/bank-routing'),
        ),
      ),
      const SizedBox(height: 22),
      Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          title: const Text('Правила организации'),
          subtitle: const Text(
            'Пять решений о средствах, закупках и выплатах. Здесь же хранится история утверждений.',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          enabled: !busy,
          onTap: busy
              ? null
              : () => Navigator.pushNamed(context, '/finance/policy'),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(api, load);
    final ready = widget.readiness;
    return Scaffold(
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(ready ? 'Проверка учёта' : 'Настройки учёта'),
        ),
        actions: [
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
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (busy) const LinearProgressIndicator(),
                  if (ready || value == null) ..._errors(),
                  if (value != null)
                    if (ready)
                      ...checks(value!)
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: settings(),
                      ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
