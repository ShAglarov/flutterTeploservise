part of 'screens.dart';

typedef _Json = Map<String, dynamic>;

List<_Json> _rows(Object? value) =>
    value is List ? value.cast<_Json>() : const [];

String _date(Object? iso) {
  if (iso is! String || iso.length < 10) return 'Без даты';
  return iso.substring(0, 10).split('-').reversed.join('.');
}

String _iso(DateTime value) => value.toIso8601String().substring(0, 10);

String _input(int cents) =>
    formatMoney(cents.abs()).split('\u00a0₽').first.replaceAll('\u00a0', '');

/// Keeps a button's label readable even when the action wraps on iPhone.
class _Label extends StatelessWidget {
  const _Label(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 7,
    children: [
      Icon(icon, size: 19),
      Flexible(child: Text(text)),
    ],
  );
}

class _Cue extends StatelessWidget {
  const _Cue(
    this.text, {
    this.icon = Icons.info_outline_rounded,
    this.warning = false,
  });
  final String text;
  final IconData icon;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = warning
        ? AppTheme.orange(context)
        : theme.colorScheme.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: accent.withAlpha(theme.brightness == Brightness.dark ? 30 : 17),
      ),
      child: Padding(
        padding: const EdgeInsets.all(11),
        child: Row(
          spacing: 9,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              warning ? Icons.warning_amber_rounded : icon,
              size: 20,
              color: accent,
            ),
            Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children, {this.tint, this.icon});
  final String title;
  final List<Widget> children;
  final Color? tint;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => IosGlassCard(
    tintColor: tint,
    padding: const EdgeInsets.all(14),
    margin: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          spacing: 8,
          children: [
            if (icon != null)
              Icon(
                icon,
                size: 21,
                color: tint ?? Theme.of(context).colorScheme.primary,
              ),
            Expanded(
              child: Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        ...children,
      ],
    ),
  );
}

class _Fact extends StatelessWidget {
  const _Fact(this.name, this.value);
  final String name;
  final String value;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    runSpacing: 4,
    children: [
      Text(
        name,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      Text(
        value,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.retry});
  final String text;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, textAlign: TextAlign.center),
        if (retry != null)
          TextButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Обновить'),
          ),
      ],
    ),
  );
}

class _Day extends StatelessWidget {
  const _Day(this.label, this.iso, this.today, this.onChange);
  final String label;
  final String iso, today;
  final ValueChanged<String> onChange;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () async {
      final last = DateTime.parse(today);
      final result = await showDatePicker(
        context: context,
        initialDate: DateTime.parse(iso),
        firstDate: DateTime(1900),
        lastDate: last,
        currentDate: last,
        helpText: label,
      );
      if (result != null && context.mounted) onChange(_iso(result));
    },
    icon: const Icon(Icons.calendar_today_outlined, size: 18),
    label: Text('$label · ${_date(iso)}'),
  );
}

class _Money extends StatelessWidget {
  const _Money(
    this.label,
    this.onChanged, {
    this.initial,
    this.initialText,
    this.help,
    this.onRawChanged,
    this.optional = false,
    this.allowZero = false,
    super.key,
  });
  final String label;
  final ValueChanged<int?> onChanged;
  final int? initial;
  final String? initialText, help;
  final ValueChanged<String>? onRawChanged;
  final bool optional, allowZero;

  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: initialText ?? (initial == null ? '' : _input(initial!)),
    decoration: InputDecoration(
      labelText: label,
      suffixText: '₽',
      helperText: help,
      helperMaxLines: 5,
      errorMaxLines: 4,
    ),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    onChanged: (value) {
      onRawChanged?.call(value);
      onChanged(parseMoney(value));
    },
    autovalidateMode: AutovalidateMode.onUserInteraction,
    validator: (value) {
      final text = value?.trim() ?? '';
      if (optional && text.isEmpty) return null;
      final cents = parseMoney(text);
      if (cents != null && cents > 9000000000000000) {
        return 'Сумма превышает допустимую';
      }
      if (cents == null) return 'Укажите рубли и до двух знаков копеек';
      return !allowZero && cents == 0 ? 'Укажите сумму больше нуля' : null;
    },
  );
}

class _Field extends StatelessWidget {
  const _Field(
    this.label,
    this.onChanged, {
    this.initial,
    this.help,
    this.optional = false,
    this.trim = true,
    this.max = 160,
    super.key,
  });
  final String label;
  final ValueChanged<String> onChanged;
  final String? initial, help;
  final bool optional, trim;
  final int max;

  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: initial,
    maxLength: max,
    maxLines: max > 180 ? 3 : 1,
    decoration: InputDecoration(
      labelText: label,
      counterText: '',
      helperText: help,
      helperMaxLines: 5,
      errorMaxLines: 5,
    ),
    validator: (v) => !optional && (v == null || v.trim().isEmpty)
        ? 'Заполните поле «$label»'
        : null,
    onChanged: (v) => onChanged(trim ? v.trim() : v),
  );
}

class _Choice<T> extends StatelessWidget {
  const _Choice(
    this.label,
    this.options,
    this.value,
    this.onChanged, {
    super.key,
  });
  final String label;
  final Map<T, String> options;
  final T? value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    initialValue: value,
    decoration: InputDecoration(labelText: label),
    isExpanded: true,
    itemHeight: null,
    items: [
      for (final item in options.entries)
        DropdownMenuItem(
          value: item.key,
          child: Text(item.value, maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
    ],
    validator: (v) => v == null ? 'Сделайте выбор' : null,
    onChanged: (v) {
      if (v != null) onChanged(v);
    },
  );
}

bool _present(Object? value) =>
    value != null && value.toString().trim().isNotEmpty;

String _accountName(List<_Json> accounts, int? id) =>
    accounts.where((a) => a['id'] == id).firstOrNull?['name'] ??
    'Счёт не определён';

Map<int, String> _active(List<_Json> accounts) => {
  for (final a in accounts)
    if (a['active'] == true) a['id'] as int: a['name'] as String,
};

void _message(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class _RowCard extends StatelessWidget {
  const _RowCard(
    this.row, {
    required this.accounts,
    this.selected = false,
    this.onTap,
  });
  final _Json row;
  final List<_Json> accounts;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = row['details'] as _Json;
    final amount = row['amount_cents'] as int;
    final remaining = row['remaining_cents'] as int;
    final conflict = row['status'] == 'conflict';
    final (statusIcon, accent) = switch (row['status']) {
      'matched' => (
        Icons.check_circle_outline_rounded,
        AppTheme.green(context),
      ),
      'ignored' => (Icons.block_rounded, theme.colorScheme.onSurfaceVariant),
      'conflict' => (Icons.warning_amber_rounded, AppTheme.orange(context)),
      _ => (Icons.schedule_rounded, theme.colorScheme.primary),
    };
    final waiting =
        row['status'] == 'pending' &&
        row['entry_id'] != null &&
        remaining != 0 &&
        remaining != (row['share_cents'] ?? amount);
    return IosGlassCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      tintColor: selected
          ? theme.colorScheme.primary
          : conflict
          ? AppTheme.orange(context)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Row(
            spacing: 6,
            children: [
              Icon(
                switch (row['source']) {
                  'xls' => Icons.table_rows_outlined,
                  'cashier' => Icons.receipt_long_outlined,
                  _ => Icons.account_balance_outlined,
                },
                size: 17,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              Expanded(
                child: Text(
                  '${_sources[row['source']]} № ${row['id']} · ${_date(row['occurred_on'])}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
            ],
          ),
          Text(
            '${amount > 0 ? '+' : ''}${formatMoney(amount)}',
            style: theme.textTheme.titleLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
              fontWeight: FontWeight.w600,
            ),
          ),
          if (row['share_cents'] is int && row['share_cents'] != amount)
            _Fact('Доля на этом счёте', formatMoney(row['share_cents'])),
          Text(
            _present(details['payer'])
                ? details['payer']
                : 'Контрагент не указан',
            style: theme.textTheme.titleSmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            [
              _accountName(accounts, row['account_id']),
              if (_qrPayment(row) && _present(details['bank_reference']))
                'QR № ${details['bank_reference']}'
              else if (_present(details['reference']) &&
                  (row['source'] != 'cashier' ||
                      details.containsKey('cashier_note')))
                '№ ${details['reference']}',
              if (_present(details['account_number']))
                'ЛС ${details['account_number']}',
            ].join(' · '),
          ),
          Row(
            spacing: 6,
            children: [
              Icon(statusIcon, color: accent, size: 18),
              Expanded(
                child: Text(
                  [
                    waiting ? 'Сверено частично' : _statuses[row['status']]!,
                    if (remaining != 0 && remaining != amount)
                      'Осталось ${formatMoney(remaining)}',
                    if (row['entry_id'] != null) 'Журнал № ${row['entry_id']}',
                  ].join(' • '),
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({
    required this.future,
    this.keepData = false,
    required this.reload,
    required this.builder,
  });
  final Future<dynamic> future;
  final bool keepData;
  final VoidCallback reload;
  final Widget Function(_Json data) builder;

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done &&
          !(keepData && snapshot.hasData)) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: SingleChildScrollView(
            child: _Notice(financeError(snapshot.error!), retry: reload),
          ),
        );
      }
      return builder(snapshot.requireData as _Json);
    },
  );
}

class _Editor<T> extends ConsumerStatefulWidget {
  const _Editor({
    required this.title,
    required this.action,
    required this.children,
    required this.submit,
    this.validate,
    this.effect,
    this.draft,
    this.localOnly = false,
  });
  final String title, action;
  final String? effect;
  final List<Widget> children;
  final Future<T> Function() submit;
  final String? Function()? validate;
  final _BankDraft? draft;
  final bool localOnly;

  @override
  ConsumerState<_Editor<T>> createState() => _EditorState<T>();
}

class _EditorState<T> extends ConsumerState<_Editor<T>>
    with FinanceLiveState<_Editor<T>> {
  final _form = GlobalKey<FormState>();
  late final FinanceApi api = ref.read(financeApiProvider);
  bool get _current => mounted && identical(ref.read(financeApiProvider), api);
  bool busy = false;
  String? error;

  bool changed = false;
  int restored = 0;
  _Json? saved;
  String? feedback;

  Future<void> _draftAction(String action) async {
    if (!_current) return;
    final sync = financeSyncFor(api);
    final draft = widget.draft;
    if (busy || sync == null || sync.denied || draft == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = feedback = null;
    });
    try {
      if (action == 'save') {
        final data = draft.capture();
        await sync.saveDraft(draft.key, data);
        saved = data;
        feedback = 'Черновик сохранён';
      } else if (action == 'restore') {
        final data = await sync.readDraft(draft.key);
        if (!_current || sync.denied) return;
        if (data == null) {
          feedback = 'Сохранённого черновика нет';
        } else {
          draft.restore(data);
          saved = data;
          restored++;
          feedback = 'Черновик восстановлен';
        }
      } else {
        await sync.deleteDraft(draft.key);
        saved = null;
        feedback = 'Черновик удалён';
      }
    } on FormatException catch (exception) {
      error = action == 'restore'
          ? exception.message
          : 'Не удалось сохранить черновик';
    } catch (_) {
      error = switch (action) {
        'save' => 'Не удалось сохранить черновик',
        'restore' => 'Не удалось восстановить черновик',
        _ => 'Не удалось удалить черновик',
      };
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _submit() async {
    if (!_current) return;
    if (busy || !widget.localOnly && _unavailable(api)) return;
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) {
      setState(() => error = 'Проверьте выделенные поля');
      return;
    }
    final warning = widget.validate?.call();
    if (warning != null) {
      setState(() => error = warning);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.submit();
      if (!_current) return;
      if (!widget.localOnly && _unavailable(api)) {
        setState(() {
          busy = false;
          error =
              'Подтверждения сервера нет. Проверьте операцию после восстановления связи.';
        });
        return;
      }
      final draft = widget.draft;
      final sync = financeSyncFor(api);
      if (draft != null && saved != null && sync != null) {
        try {
          final current = await sync.readDraft(draft.key);
          // A different editor may have saved a newer local version.
          if (_current &&
              !sync.denied &&
              jsonEncode(current) == jsonEncode(saved)) {
            await sync.deleteDraft(draft.key);
          }
        } catch (_) {
          if (mounted) {
            _message(
              context,
              'Сервер подтвердил операцию. Не удалось удалить черновик',
            );
          }
        }
      }
      if (mounted && identical(ref.read(financeApiProvider), api)) {
        Navigator.of(context).pop<T>(result);
      }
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
    if (!identical(ref.watch(financeApiProvider), api)) {
      return const SizedBox.shrink();
    }
    watchFinance(api, () {
      if (!widget.localOnly && !changed) setState(() => changed = true);
    });
    return _syncState(api, _page);
  }

  Widget _page() => PopScope<T>(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: AbsorbPointer(
                      absorbing: busy,
                      child: Form(
                        key: _form,
                        onChanged: () {
                          if (error != null && !busy) {
                            setState(() => error = null);
                          }
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 14,
                          children: [
                            FinanceSyncBar(api: api),
                            if (changed)
                              const _Cue(
                                'Данные могли измениться. Сверьте сведения перед подтверждением.',
                                warning: true,
                              ),
                            if (!widget.localOnly && financeIsOffline(api))
                              const Text(
                                'Для отправки нужна связь с сервером. Введённые данные не отправятся автоматически.',
                              ),
                            if (widget.draft != null &&
                                financeSyncFor(api) != null)
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton(
                                    onPressed: () => _draftAction('save'),
                                    child: const _Label(
                                      Icons.save_outlined,
                                      'Сохранить черновик',
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => _draftAction('restore'),
                                    child: const _Label(
                                      Icons.restore_rounded,
                                      'Восстановить черновик',
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => _draftAction('delete'),
                                    child: const _Label(
                                      Icons.delete_outline_rounded,
                                      'Удалить черновик',
                                    ),
                                  ),
                                ],
                              ),
                            if (feedback != null) Text(feedback!),
                            Column(
                              key: ValueKey(restored),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 14,
                              children: widget.children,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (busy) const LinearProgressIndicator(),
                if (error != null || widget.effect != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight:
                          (MediaQuery.sizeOf(context).height -
                              MediaQuery.viewInsetsOf(context).bottom) *
                          .16,
                    ),
                    child: SingleChildScrollView(
                      primary: false,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          error ?? widget.effect!,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: error != null
                                    ? Theme.of(context).colorScheme.error
                                    : null,
                              ),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton(
                    onPressed: busy || !widget.localOnly && _unavailable(api)
                        ? null
                        : _submit,
                    child: _Label(
                      widget.localOnly
                          ? Icons.tune_rounded
                          : Icons.check_rounded,
                      widget.action,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Reason extends StatefulWidget {
  const _Reason({
    required this.title,
    required this.description,
    required this.save,
  });
  final String title, description;
  final Future<dynamic> Function(String) save;
  @override
  State<_Reason> createState() => _ReasonState();
}

class _ReasonState extends State<_Reason> {
  String reason = '';
  @override
  Widget build(BuildContext context) => _Editor<bool>(
    title: widget.title,
    action: 'Подтвердить решение',
    submit: () async {
      await widget.save(reason);
      return true;
    },
    children: [
      _Cue(widget.description, icon: Icons.fact_check_outlined),
      _Field(
        'Основание',
        (s) => reason = s,
        max: 500,
        help: 'Укажите, что проверили и на какой документ опираетесь.',
      ),
    ],
  );
}

class _Filters extends StatefulWidget {
  const _Filters({required this.today, required this.initial});
  final String today;
  final _Json initial;
  @override
  State<_Filters> createState() => _FiltersState();
}

class _FiltersState extends State<_Filters> {
  late final _Json query = {...widget.initial};
  void _period(String? from, String? to) => setState(() {
    query.remove('date_from');
    query.remove('date_to');
    if (from != null) query['date_from'] = from;
    if (to != null) query['date_to'] = to;
  });

  @override
  Widget build(BuildContext context) {
    final today = DateTime.parse(widget.today);
    final yesterday = _iso(today.subtract(const Duration(days: 1)));
    return _Editor<_Json>(
      localOnly: true,
      title: 'Отбор операций',
      action: 'Применить',
      validate: () =>
          query['date_from'] != null &&
              query['date_to'] != null &&
              (query['date_from'] as String).compareTo(query['date_to']) > 0
          ? 'Дата начала позже даты окончания'
          : null,
      submit: () async => query,
      children: [
        for (final key in ['source', 'status'])
          _Choice<String>(
            key == 'source' ? 'Источник' : 'Состояние',
            {'': 'Все', ...(key == 'source' ? _sources : _statuses)},
            query[key] ?? '',
            (v) {
              if (v.isEmpty) {
                query.remove(key);
              } else {
                query[key] = v;
              }
            },
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              label: const Text('Сегодня'),
              onPressed: () => _period(widget.today, widget.today),
            ),
            ActionChip(
              label: const Text('Вчера'),
              onPressed: () => _period(yesterday, yesterday),
            ),
            ActionChip(
              label: const Text('Неделя'),
              onPressed: () => _period(
                _iso(today.subtract(const Duration(days: 6))),
                widget.today,
              ),
            ),
            ActionChip(
              label: const Text('Месяц'),
              onPressed: () => _period(
                _iso(DateTime(today.year, today.month)),
                widget.today,
              ),
            ),
            ActionChip(
              label: const Text('Всё время'),
              onPressed: () => _period(null, null),
            ),
          ],
        ),
        if (query['date_from'] == null && query['date_to'] == null)
          const Text('Период не ограничен'),
        _Day(
          'С',
          query['date_from'] ?? widget.today,
          widget.today,
          (s) => _period(s, query['date_to']),
        ),
        _Day(
          'По',
          query['date_to'] ?? widget.today,
          widget.today,
          (s) => _period(query['date_from'], s),
        ),
      ],
    );
  }
}

/// Keep every bank section discoverable without horizontal scrolling. Under a
/// keyboard or large type, a single labeled menu leaves the list usable.
class _BankSections extends StatelessWidget {
  const _BankSections(this.tabs);
  final TabController tabs;
  static const labels = [
    'Операции',
    'Версии реестров',
    'Расхождения',
    'Сверка дня',
  ];
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = dark ? const Color(0xff99cdff) : const Color(0xff065bac);
    return ListenableBuilder(
      listenable: tabs,
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          final height =
              MediaQuery.sizeOf(context).height -
              MediaQuery.viewInsetsOf(context).bottom;
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          if (height < 540 || box.maxWidth < 280 || scale > 1.32) {
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: PopupMenuButton<int>(
                tooltip: 'Разделы банка',
                initialValue: tabs.index,
                onSelected: (index) => tabs.animateTo(index),
                itemBuilder: (_) => [
                  for (final (i, label) in labels.indexed)
                    CheckedPopupMenuItem(
                      value: i,
                      checked: i == tabs.index,
                      child: Text(label),
                    ),
                ],
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          labels[tabs.index],
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.expand_circle_down_outlined, color: ink),
                    ],
                  ),
                ),
              ),
            );
          }
          final columns = box.maxWidth >= 740 * scale ? 4 : 2;
          final width = (box.maxWidth - 8 * (columns - 1)) / columns;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, label) in labels.indexed)
                  SizedBox(
                    width: width,
                    child: Semantics(
                      selected: i == tabs.index,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: i == tabs.index
                              ? const Color(0xff0764c7)
                              : ink.withAlpha(24),
                          foregroundColor: i == tabs.index ? Colors.white : ink,
                          minimumSize: const Size(44, 46),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 7,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        onPressed: () => tabs.animateTo(i),
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
