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
                _Hint(financeError(error!), warning: true),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: retry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Повторить'),
                ),
              ],
            ),
          ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children, {super.key, this.icon});
  final String title;
  final List<Widget> children;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            PurchaseHeading(title, icon: icon),
            ...children,
          ],
        ),
      ),
    );
  }
}

typedef _Hint = PurchaseNote;

class _Field extends StatelessWidget {
  const _Field(
    this.label,
    this.value,
    this.onChanged, {
    super.key,
    this.money = false,
    this.optionalMoney = false,
    this.allowZero = false,
    this.minimumCents = 0,
    this.numeric = false,
    this.lines = 1,
    this.length,
    this.helper,
  });
  final String label;
  final String? value;
  final ValueChanged<String> onChanged;
  final bool money;
  final bool optionalMoney, allowZero;
  final int minimumCents;
  final bool numeric;
  final int lines;
  final int? length;
  final String? helper;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Floating labels are limited to one line. Keep the full label above
      // the field if it would otherwise be truncated on a compact device.
      final style = Theme.of(context).textTheme.bodyMedium;
      final measure = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final separate = measure.width + (money ? 64 : 34) > box.maxWidth;
      measure.dispose();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          if (separate) ExcludeSemantics(child: Text(label, style: style)),
          Semantics(
            label: separate ? label : null,
            child: TextFormField(
              initialValue: value,
              onChanged: onChanged,
              autovalidateMode: money ? AutovalidateMode.onUserInteraction : null,
              validator: money
                  ? (text) => moneyInputError(
                      text,
                      maxCents: _purchaseMaxCents,
                      minimumCents: minimumCents,
                      optional: optionalMoney,
                      allowZero: allowZero,
                    )
                  : null,
              keyboardType: money || numeric
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : lines > 1
                  ? TextInputType.multiline
                  : TextInputType.text,
              minLines: lines,
              maxLines: lines > 1 ? null : 1,
              maxLength: length ?? (lines > 1 ? 3000 : 250),
              decoration: InputDecoration(
                labelText: separate ? null : label,
                counterText: '',
                helperText: helper,
                helperMaxLines: 12,
                errorMaxLines: 4,
                alignLabelWithHint: true,
                floatingLabelBehavior: FloatingLabelBehavior.always,
                suffixText: money ? '₽' : null,
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _Choice<T> extends StatelessWidget {
  const _Choice(
    this.label,
    this.value,
    this.options,
    this.onChanged, {
    super.key,
    this.helper,
  });
  final String label;
  final T? value;
  final String? helper;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    key: ValueKey((label, value)),
    initialValue: options.containsKey(value) ? value : null,
    isExpanded: true,
    isDense: false,
    itemHeight: null,
    decoration: InputDecoration(
      label: Text(label, maxLines: 4),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      helperText: helper,
      helperMaxLines: 10,
    ),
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

const _purchaseMaxCents = 1000000000000;

int _amount(String value, {String label = 'сумму'}) {
  final cents = parseMoney(value);
  if (cents == null || cents <= 0 || cents > _purchaseMaxCents) {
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
  final _formKey = GlobalKey<FormState>();
  bool _sending = false;
  bool _recheck = false;
  String? _error;
  _FormRefusal? _refusal;

  Future<void> _send({Future<_Json?> Function()? open}) async {
    if (_sending) return;
    if (open == null && !_recheck && !_formKey.currentState!.validate()) {
      setState(() {
        _error = 'Проверьте выделенные суммы.';
        _refusal = null;
      });
      return;
    }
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
        if (_error != null)
          Semantics(liveRegion: true, child: _Hint(_error!, warning: true)),
        if (_recheck)
          const Text('Проверка обновит карточку без повторной отправки.'),
        if (_refusal?.hint case final hint?) Text(hint),
        if (_refusal?.action case final action?)
          OutlinedButton(
            onPressed: _sending ? null : () => _send(open: action.open),
            child: PurchaseButtonLabel(
              Icons.forward_to_inbox_outlined,
              action.label,
            ),
          ),
        if (widget.info case final message?)
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        FilledButton(
          onPressed: _sending || (!_recheck && widget.submit == null)
              ? null
              : _send,
          child: _sending
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : PurchaseButtonLabel(
                  _recheck ? Icons.refresh : Icons.check_rounded,
                  _recheck ? 'Проверить состояние закупки' : widget.label,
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
                        child: SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.all(12),
                          child: AbsorbPointer(
                            absorbing: _sending || _recheck,
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [...widget.children],
                              ),
                            ),
                          ),
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          border: Border(
                            top: BorderSide(
                              color: Theme.of(context).dividerColor,
                              width: .5,
                            ),
                          ),
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: box.maxHeight * (compact ? .55 : .4),
                          ),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(12),
                            child: footer,
                          ),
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
