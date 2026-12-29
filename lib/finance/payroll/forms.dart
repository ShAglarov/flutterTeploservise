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

Future<bool> _ask(
  BuildContext context,
  String title,
  List<Widget> children,
  String action,
) async {
  final accepted = await showDialog<bool>(
    context: context,
    useRootNavigator: false,
    builder: (context) => AlertDialog(
      title: Text(title),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: children,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Назад'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return accepted == true;
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.title,
    required this.action,
    required this.today,
    required this.initial,
    required this.fields,
    required this.submit,
  });
  final String title, action, today;
  final _Row initial;
  final List<Widget> Function(_EditorState) fields;
  final Future<bool> Function(_EditorState) submit;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final values = {...widget.initial};
  final _form = GlobalKey<FormState>();
  bool _sending = false;
  String? _error;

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
    decoration: InputDecoration(
      labelText: label,
      suffixText: cash ? '₽' : null,
      helperText: hint,
      helperMaxLines: 5,
      errorMaxLines: 3,
    ),
    keyboardType: cash
        ? const TextInputType.numberWithOptions(decimal: true)
        : min != null
        ? TextInputType.number
        : TextInputType.text,
    onChanged: (v) => values[id] = v,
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
    decoration: InputDecoration(labelText: label),
    initialValue: values[id],
    items: [
      for (final item in options.entries)
        DropdownMenuItem(
          value: item.key,
          child: Text(item.value, overflow: TextOverflow.ellipsis),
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
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    value: values[id] == true,
    onChanged: (v) => change(id, v),
  );

  Future<void> _submit() async {
    if (_sending) return;
    if (!_form.currentState!.validate()) {
      setState(() => _error = 'Проверьте выделенные поля');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _sending = true;
    });
    try {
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
  Widget build(BuildContext context) => PopScope(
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
                          children: widget.fields(this),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton(
                    onPressed: _sending ? null : _submit,
                    child: Text(_sending ? 'Проверяем…' : widget.action),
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
