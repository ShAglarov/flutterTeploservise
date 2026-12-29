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

class _Section extends StatelessWidget {
  const _Section(this.title, this.children, {this.tint});
  final String title;
  final List<Widget> children;
  final Color? tint;

  @override
  Widget build(BuildContext context) => IosGlassCard(
    tintColor: tint,
    margin: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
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
      Text(name, style: Theme.of(context).textTheme.bodySmall),
      Text(value, textAlign: TextAlign.end),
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
    this.onRawChanged,
    this.optional = false,
    this.allowZero = false,
    super.key,
  });
  final String label;
  final ValueChanged<int?> onChanged;
  final int? initial;
  final String? initialText;
  final ValueChanged<String>? onRawChanged;
  final bool optional, allowZero;

  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: initialText ?? (initial == null ? '' : _input(initial!)),
    decoration: InputDecoration(labelText: label, suffixText: '₽'),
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
    this.optional = false,
    this.trim = true,
    this.max = 160,
    super.key,
  });
  final String label;
  final ValueChanged<String> onChanged;
  final String? initial;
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
      errorMaxLines: 3,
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
    return IosGlassCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: onTap,
      tintColor: selected
          ? theme.colorScheme.primary
          : conflict
          ? AppTheme.orange(context)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: [
              Text(
                '${_sources[row['source']]} № ${row['id']} · ${_date(row['occurred_on'])}',
                style: theme.textTheme.bodySmall,
              ),
              Text(
                '${amount > 0 ? '+' : ''}${formatMoney(amount)}',
                style: theme.textTheme.titleMedium,
              ),
            ],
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
              if (_present(details['reference']) &&
                  (row['source'] != 'cashier' ||
                      details.containsKey('cashier_note')))
                '№ ${details['reference']}',
              if (_present(details['account_number']))
                'ЛС ${details['account_number']}',
            ].join(' · '),
          ),
          Text(
            [
              _statuses[row['status']]!,
              if (remaining != 0 && remaining != amount)
                'Осталось ${formatMoney(remaining)}',
              if (row['entry_id'] != null) 'Журнал № ${row['entry_id']}',
            ].join(' • '),
            style: theme.textTheme.labelLarge?.copyWith(
              color: conflict
                  ? theme.colorScheme.error
                  : theme.colorScheme.primary,
            ),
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
    this.draft,
    this.localOnly = false,
  });
  final String title, action;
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 14,
                          children: [
                            FinanceSyncBar(api: api),
                            if (changed)
                              const Text(
                                'Данные могли измениться. Сверьте сведения перед подтверждением.',
                              ),
                            if (!widget.localOnly && financeIsOffline(api))
                              const Text(
                                'Для отправки нужна связь с сервером. Введённые данные не отправятся автоматически.',
                              ),
                            if (widget.draft != null &&
                                financeSyncFor(api) != null)
                              Wrap(
                                spacing: 8,
                                children: [
                                  OutlinedButton(
                                    onPressed: () => _draftAction('save'),
                                    child: const Text('Сохранить черновик'),
                                  ),
                                  TextButton(
                                    onPressed: () => _draftAction('restore'),
                                    child: const Text('Восстановить черновик'),
                                  ),
                                  TextButton(
                                    onPressed: () => _draftAction('delete'),
                                    child: const Text('Удалить черновик'),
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
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton(
                    onPressed: busy || !widget.localOnly && _unavailable(api)
                        ? null
                        : _submit,
                    child: Text(widget.action),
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
      Text(widget.description),
      _Field('Основание', (s) => reason = s, max: 500),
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
