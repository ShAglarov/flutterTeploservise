part of 'screens.dart';

class _InputError implements Exception {
  const _InputError(this.message);
  final String message;
}

String _rubles(int cents) =>
    '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';

Future<String?> _pickDate(BuildContext context, String initial) async {
  final date = await showDatePicker(
    context: context,
    useRootNavigator: false,
    initialDate: DateTime.parse(initial),
    firstDate: DateTime(1900),
    lastDate: DateTime(2199, 12, 31),
  );
  return date == null ? null : _iso(date);
}

Widget _withSync(FinanceApi api, Widget Function(FinanceSync? sync) build) {
  final sync = financeSyncFor(api);
  return sync == null
      ? build(null)
      : ListenableBuilder(listenable: sync, builder: (_, _) => build(sync));
}

bool _unavailable(FinanceApi api, [Iterable<String> keys = const []]) {
  final sync = financeSyncFor(api);
  return financeIsOffline(api) ||
      sync?.denied == true ||
      sync?.snapshotFor(keys) != null;
}

/// A live notification is only a hint. Compare the server versions and the
/// specific evidence used by this form, never the version of a different row.
Future<bool> _currentContract(
  _Data data,
  _Row original, {
  _Row? period,
  _Row? accrual,
  bool settlement = false,
}) async {
  final result = await data.scope.api.getFresh(
    '/payroll/cards',
    query: {'user_id': original['user_id']},
  );
  final current = _rows(
    result['contracts'],
  ).where((row) => row['id'] == original['id']).firstOrNull;
  if (current == null || _rows(current['terms']).isEmpty) {
    throw const _AccessLost();
  }
  if (current['version'] != original['version']) return false;
  if (accrual != null) {
    final entry = _rows(
      current['accruals'],
    ).where((a) => a['id'] == accrual['id']).firstOrNull;
    if (entry == null || entry['version'] != accrual['version']) return false;
  }
  if (period != null) {
    final row = _rows(
      current['periods'],
    ).where((p) => p['id'] == period['id']).firstOrNull;
    if (row == null ||
        row['version'] != period['version'] ||
        row['remaining_cents'] != period['remaining_cents'] ||
        row['status'] != period['status']) {
      return false;
    }
    List<Object?> documents(_Row p) =>
        _rows(p['documents']).map((d) => d['id']).toList();
    if (!listEquals(documents(row), documents(period))) return false;
  }
  if (settlement) {
    Map<int, Object> payments(_Row card) => {
      for (final row in _rows(card['open_payments']))
        row['id']: (row['status'], row['amount_cents']),
    };
    if (current['debt_cents'] != original['debt_cents'] ||
        current['reserved_cents'] != original['reserved_cents'] ||
        !mapEquals(payments(current), payments(original))) {
      return false;
    }
  }
  return true;
}

class _AccessLost implements Exception {
  const _AccessLost();
}

Future<bool> _ask(
  BuildContext context,
  String title,
  List<Widget> children,
  String action, {
  FinanceApi? onlineApi,
}) async {
  Widget button(BuildContext context, bool enabled) => FilledButton(
    onPressed: enabled ? () => Navigator.pop(context, true) : null,
    child: PayrollButtonLabel(Icons.check_rounded, action),
  );
  final accepted = await showDialog<bool>(
    context: context,
    useRootNavigator: false,
    builder: (context) => AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
      actionsOverflowButtonSpacing: 10,
      title: Text(title),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          if (onlineApi != null)
            _withSync(
              onlineApi,
              (_) => !_unavailable(onlineApi)
                  ? const SizedBox.shrink()
                  : const Text(
                      'Подтверждение доступно только при связи с сервером',
                    ),
            ),
          ...children,
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const PayrollButtonLabel(Icons.arrow_back_rounded, 'Назад'),
        ),
        if (onlineApi == null)
          button(context, true)
        else
          _withSync(
            onlineApi,
            (_) => button(context, !_unavailable(onlineApi)),
          ),
      ],
    ),
  );
  return accepted == true;
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.api,
    this.checkFresh,
    this.readKeys = const [],
    this.onlineOnly = false,
    required this.title,
    required this.action,
    required this.today,
    required this.initial,
    required this.fields,
    required this.submit,
  });
  final FinanceApi api;
  final Iterable<String> readKeys;
  final Future<bool> Function()? checkFresh;
  final bool onlineOnly;
  final String title, action, today;
  final _Row initial;
  final List<Widget> Function(_EditorState) fields;
  final Future<bool> Function(_EditorState) submit;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> with FinanceLiveState<_Editor> {
  late final values = {...widget.initial};
  final _form = GlobalKey<FormState>();
  bool _sending = false;
  bool _stale = false;
  bool _denied = false;
  String? _error;
  String? _checkError;
  Future<void>? _checking;

  Future<void> _onChange() async {
    if (_checking != null || _stale || _denied || widget.checkFresh == null) {
      return;
    }
    if (financeIsOffline(widget.api) ||
        financeSyncFor(widget.api)?.denied == true) {
      return;
    }
    _checking = _verify();
    try {
      await _checking;
    } finally {
      _checking = null;
    }
  }

  Future<void> _verify() async {
    try {
      final current = await widget.checkFresh!();
      if (!mounted) return;
      setState(() {
        _stale = !current;
        _checkError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _denied =
            error is _AccessLost ||
            error is DioException &&
                const {401, 403, 404}.contains(error.response?.statusCode);
        _checkError = financeError(error);
      });
      if (_denied) {
        // A reassignment can revoke just this card while a confirmation
        // dialog is still open and the user still has access to payroll.
        final page = ModalRoute.of(context);
        if (page != null && page.isActive && !page.isCurrent) {
          Navigator.of(context).popUntil((route) => route == page);
        }
      }
    }
  }

  // Also called after a confirmation dialog closes. Never substitute a
  // refreshed version into a command whose old values the user reviewed.
  Future<bool> ensureFresh() async {
    while (mounted && _checking != null) {
      await _checking;
    }
    return mounted &&
        !_stale &&
        !_denied &&
        financeSyncFor(widget.api)?.denied != true &&
        (!widget.onlineOnly || !_unavailable(widget.api, widget.readKeys)) &&
        (_checkError == null ||
            !widget.onlineOnly && financeIsOffline(widget.api));
  }

  String value(String id) => values[id]?.toString().trim() ?? '';
  int? money(String id) => parseMoney(value(id));
  int number(String id) => int.parse(value(id));

  void change(String id, dynamic value) => setState(() {
    values[id] = value;
    _error = null;
  });

  Widget input(
    String id,
    String label, {
    bool optional = false,
    bool cash = false,
    bool zero = false,
    int? min,
    int? max,
    String? hint,
  }) => TextFormField(
    key: ValueKey(id),
    initialValue: value(id),
    decoration: payrollField(label, suffix: cash ? '₽' : null, hint: hint),
    keyboardType: cash
        ? const TextInputType.numberWithOptions(decimal: true)
        : min != null
        ? TextInputType.number
        : TextInputType.text,
    onChanged: (v) {
      if (cash &&
          (values.containsKey('deductions') ||
              values.containsKey('register_lines'))) {
        change(id, v);
      } else {
        values[id] = v;
      }
    },
    validator: (raw) {
      final text = raw?.trim() ?? '';
      if (text.isEmpty) return optional ? null : 'Заполните поле';
      if (cash) {
        final cents = parseMoney(text);
        if (cents == null || !zero && cents == 0) {
          return 'Укажите сумму в рублях и копейках';
        }
      } else if (min != null && max != null) {
        final parsed = int.tryParse(text);
        if (parsed == null || parsed < min || parsed > max) {
          return 'Допустимо от $min до $max';
        }
      }
      return null;
    },
  );

  Widget choice<T extends Object>(
    String id,
    String label,
    Map<T, String> options,
  ) => DropdownButtonFormField<T>(
    key: ValueKey(id),
    isExpanded: true,
    itemHeight: null,
    decoration: payrollField(label),
    initialValue: values[id],
    items: [
      for (final item in options.entries)
        DropdownMenuItem(
          value: item.key,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(item.value),
          ),
        ),
    ],
    onChanged: (v) => change(id, v),
  );

  Widget date(
    String id,
    String label, {
    bool optional = false,
    bool month = false,
  }) {
    final current = values[id] as String?;
    final display = current == null
        ? 'Не задано'
        : month
        ? _month(current)
        : _day(current);
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label: Text('$label · $display'),
            onPressed: () async {
              final day = await _pickDate(context, current ?? widget.today);
              if (!mounted || day == null) return;
              change(id, month ? '${day.substring(0, 7)}-01' : day);
            },
          ),
        ),
        if (optional && current != null)
          IconButton(
            onPressed: () => change(id, null),
            tooltip: 'Очистить дату',
            icon: const Icon(Icons.clear),
          ),
      ],
    );
  }

  Widget toggle(String id, String label) => CheckboxListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    tileColor: AppTheme.subtleFill(context),
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(label),
    value: values[id] == true,
    onChanged: (v) => change(id, v),
  );

  Future<void> _submit() async {
    if (_sending) return;
    final errors = _form.currentState!.validateGranularly();
    if (errors.isNotEmpty) {
      setState(() => _error = 'Проверьте выделенные поля');
      final field = errors.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (field.mounted) {
          Scrollable.ensureVisible(
            field.context,
            alignment: 0.3,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _sending = true;
    });
    try {
      if (!await ensureFresh()) return;
      final close = await widget.submit(this);
      if (mounted && close) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is _InputError
              ? error.message
              : financeError(error),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, _onChange);
    return _withSync(
      widget.api,
      (sync) => PopScope(
        canPop: !_sending,
        child: Scaffold(
          appBar: AppBar(title: Text(widget.title)),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_denied || sync?.denied == true)
                      const Expanded(
                        child: Center(child: Text('Форма больше недоступна')),
                      )
                    else ...[
                      Expanded(
                        child: AbsorbPointer(
                          absorbing: _sending,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: Form(
                              key: _form,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                spacing: 14,
                                children: [
                                  FinanceSyncBar(
                                    api: widget.api,
                                    keys: widget.readKeys,
                                  ),
                                  if (widget.onlineOnly &&
                                      _unavailable(widget.api, widget.readKeys))
                                    const PayrollNote(
                                      'Ввод сохранится на этом экране. Для подтверждения нужна связь с сервером.',
                                      icon: Icons.cloud_off_outlined,
                                    ),
                                  if (_stale)
                                    const Text(
                                      'Данные изменились. Введённые значения сохранены на экране. Откройте карточку заново.',
                                    )
                                  else if (_checkError != null)
                                    TextButton(
                                      onPressed: _onChange,
                                      child: Text(
                                        '$_checkError Проверить снова',
                                      ),
                                    ),
                                  ...widget.fields(this),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_error != null)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 72),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              _error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: FilledButton(
                          onPressed:
                              _sending ||
                                  _stale ||
                                  widget.onlineOnly &&
                                      _unavailable(
                                        widget.api,
                                        widget.readKeys,
                                      ) ||
                                  _checkError != null && sync?.offline != true
                              ? null
                              : _submit,
                          child: PayrollButtonLabel(
                            _stale
                                ? Icons.sync_problem_rounded
                                : Icons.fact_check_outlined,
                            _stale
                                ? 'Требуется сверка'
                                : _sending
                                ? 'Проверяем…'
                                : widget.action,
                          ),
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
