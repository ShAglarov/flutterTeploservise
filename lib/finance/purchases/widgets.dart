part of 'screens.dart';

class _Loading extends StatelessWidget {
  const _Loading(this.error, this.retry, {this.api});
  final FinanceApi? api;
  final Object? error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Center(
    child: error == null
        ? const CircularProgressIndicator()
        : SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                if (api != null) FinanceSyncBar(api: api!),
                Text(financeError(error!), textAlign: TextAlign.center),
                TextButton(onPressed: retry, child: const Text('Повторить')),
              ],
            ),
          ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children, {this.icon});
  final String title;
  final List<Widget> children;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.message, {this.warning = false});
  final String message;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: (warning ? colors.error : colors.primary).withValues(alpha: .09),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              warning ? Icons.error_outline : Icons.info_outline,
              size: 20,
              color: warning ? colors.error : colors.primary,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(
    this.label,
    this.value,
    this.onChanged, {
    super.key,
    this.money = false,
    this.numeric = false,
    this.lines = 1,
    this.length,
    this.helper,
  });
  final String label;
  final String? value;
  final ValueChanged<String> onChanged;
  final bool money;
  final bool numeric;
  final int lines;
  final int? length;
  final String? helper;

  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: value,
    onChanged: onChanged,
    keyboardType: money || numeric
        ? const TextInputType.numberWithOptions(decimal: true)
        : lines > 1
        ? TextInputType.multiline
        : TextInputType.text,
    minLines: lines,
    maxLines: lines > 1 ? null : 1,
    maxLength: length ?? (lines > 1 ? 3000 : 250),
    decoration: InputDecoration(
      labelText: label,
      counterText: '',
      helperText: helper,
      helperMaxLines: 5,
      suffixText: money ? '₽' : null,
    ),
  );
}

class _Choice<T> extends StatelessWidget {
  const _Choice(
    this.label,
    this.value,
    this.options,
    this.onChanged, {
    super.key,
  });
  final String label;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    key: ValueKey((label, value)),
    initialValue: options.containsKey(value) ? value : null,
    isExpanded: true,
    itemHeight: null,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final option in options.entries)
        DropdownMenuItem(
          value: option.key,
          child: Text(
            option.value,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: (v) {
      if (v != null) onChanged(v);
    },
  );
}

class _Date extends StatelessWidget {
  const _Date(
    this.label,
    this.value,
    this.onChanged, {
    this.first,
    this.last,
    this.optional = false,
  });
  final String label;
  final String? value;
  final ValueChanged<String> onChanged;
  final String? first;
  final String? last;
  final bool optional;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: OutlinedButton.icon(
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text('$label · ${_day(value)}'),
          onPressed: () async {
            final start = DateTime.parse(first ?? '2000-01-01');
            final end = DateTime.parse(last ?? '2100-12-31');
            final initial = DateTime.tryParse(value ?? '') ?? DateTime.now();
            final picked = await showDatePicker(
              context: context,
              useRootNavigator: false,
              firstDate: start,
              lastDate: end,
              initialDate: initial.isBefore(start)
                  ? start
                  : initial.isAfter(end)
                  ? end
                  : initial,
            );
            if (context.mounted && picked != null) onChanged(_iso(picked));
          },
        ),
      ),
      if (optional && (value ?? '').isNotEmpty)
        IconButton(
          tooltip: 'Очистить дату',
          icon: const Icon(Icons.clear),
          onPressed: () => onChanged(''),
        ),
    ],
  );
}

class _Validation implements Exception {
  const _Validation(this.message);
  final String message;
}

// Unlike field validation, a server refusal keeps the original payment locked.
class _FormRefusal implements Exception {
  const _FormRefusal(this.message, {this.hint, this.action});
  final String message;
  final String? hint;
  final ({String label, Future<_Json?> Function() open})? action;
}

int _amount(String value, {String label = 'сумму'}) {
  final cents = parseMoney(value);
  if (cents == null || cents <= 0 || cents > 1000000000000) {
    throw _Validation('Укажите $label в рублях и копейках.');
  }
  return cents;
}

// A submitted payment stays locked after an ambiguous response. Reopening its
// server card is the only way to retry, with the current version and permissions.
class _FormPage extends StatefulWidget {
  const _FormPage(
    this.title,
    this.children,
    this.label,
    this.submit, {
    this.check,
    this.info,
  });
  final String title;
  final List<Widget> children;
  final String label;
  final Future<_Json> Function()? submit;
  final Future<_Json> Function()? check;
  final String? info;

  @override
  State<_FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<_FormPage> {
  bool _sending = false;
  bool _recheck = false;
  String? _error;
  _FormRefusal? _refusal;

  Future<void> _send({Future<_Json?> Function()? open}) async {
    if (_sending) return;
    setState(() {
      _sending = true;
      if (open == null) {
        _error = null;
        _refusal = null;
      }
    });
    try {
      final run = open ?? (_recheck ? widget.check! : widget.submit!);
      final result = await run();
      if (!mounted) return;
      if (result == null) {
        // Back from a secondary form keeps the draft and the original refusal.
        setState(() => _sending = false);
        return;
      }
      Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) return;
      final status = error is DioException ? error.response?.statusCode : null;
      if (widget.check != null &&
          error is! _Validation &&
          (status == null ||
              status >= 500 ||
              const [403, 404, 408, 409].contains(status))) {
        _recheck = true;
      }
      setState(() {
        _sending = false;
        _refusal = error is _FormRefusal ? error : null;
        _error = switch (error) {
          _Validation() => error.message,
          _FormRefusal() => error.message,
          _ => financeError(error),
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final footer = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (_error != null) _Hint(_error!, warning: true),
        if (_refusal?.hint case final hint?) Text(hint),
        if (_refusal?.action case final action?)
          OutlinedButton(
            onPressed: _sending ? null : () => _send(open: action.open),
            child: Text(action.label),
          ),
        if (widget.info case final message?)
          Text(message, textAlign: TextAlign.center),
        FilledButton(
          onPressed: _sending || (!_recheck && widget.submit == null)
              ? null
              : _send,
          child: _sending
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  _recheck ? 'Проверить состояние закупки' : widget.label,
                  textAlign: TextAlign.center,
                ),
        ),
      ],
    );
    return PopScope(
      canPop: !_sending,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: LayoutBuilder(
                builder: (context, box) {
                  final compact =
                      box.maxHeight < 400 ||
                      MediaQuery.textScalerOf(context).scale(16) > 24;
                  return Column(
                    children: [
                      Expanded(
                        child: AbsorbPointer(
                          absorbing: _sending || _recheck,
                          child: SingleChildScrollView(
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [...widget.children],
                            ),
                          ),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: box.maxHeight * (compact ? .55 : .4),
                        ),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(12),
                          child: footer,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Map<int, String> _staff(List<_Json> list, {String? right}) => {
  for (final person in list)
    if (right == null || person[right] == true)
      person['id']: [
        '${person['name']} № ${person['id']}',
        if ((person['position'] ?? '') != '') person['position'],
      ].join(' · '),
};

Map<int, String> _accounts(List<_Json> list) => {
  for (final row in list)
    if (row['active'] == true &&
        !const ['transit', 'advance'].contains(row['kind']))
      row['id']: '${row['name']} № ${row['id']}',
};
