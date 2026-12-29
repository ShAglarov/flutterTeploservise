part of 'screens.dart';

const _accountKinds = {
  'cash': 'Касса',
  'bank': 'Расчётный счёт',
  'special': 'Специальные средства',
  'advance': 'Под отчётом',
  'transit': 'В пути',
};

const _fixed = <String, Map<Object, String>>{
  'movement': {
    'income': 'Поступления с возвратами',
    'expense': 'Расходы с возвратами',
    'transfer': 'Переводы',
    'refund': 'Возвраты',
  },
  'status': {
    'posted': 'Проведено',
    'matched': 'Сверено',
    'partial': 'Частично сверено',
    'conflict': 'Расхождения',
  },
  'account_kind': _accountKinds,
  'source': {
    'cashier': 'Кассир',
    'bank': 'Банк',
    'manual': 'Ручной ввод',
    'transfer': 'Переводы',
    'purchase': 'Закупки',
    'payroll': 'Оплата труда',
    'other': 'Прочие',
  },
  'direction': {
    'uk': 'Управление домами',
    'rso': 'Ресурсоснабжение',
    'common': 'Общие',
    'unallocated': 'Требует распределения',
  },
};

class _Controls extends StatelessWidget {
  const _Controls(
    this.report, {
    required this.api,
    required this.busy,
    required this.apply,
    required this.edit,
  });

  final _Report report;
  final FinanceApi api;
  final bool busy;
  final ValueChanged<_Json> apply;
  final VoidCallback edit;

  void _dates(DateTime first, DateTime last) =>
      apply({...report.query, 'from_date': _iso(first), 'to_date': _iso(last)});

  Future<void> _calendar(BuildContext context) async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: report.today,
      currentDate: report.today,
      initialDateRange: DateTimeRange(
        start: DateTime.parse(report.start),
        end: DateTime.parse(report.end),
      ),
      builder: (_, child) => _Scoped(api, child!),
    );
    if (context.mounted && range != null) _dates(range.start, range.end);
  }

  @override
  Widget build(BuildContext context) {
    final today = report.today;
    final yesterday = DateUtils.addDaysToDate(today, -1);
    final choices = {
      'Сегодня': (today, today),
      'Вчера': (yesterday, yesterday),
      'Неделя': (DateUtils.addDaysToDate(today, 1 - today.weekday), today),
      'Месяц': (DateTime(today.year, today.month), today),
    };
    final selected = choices.entries
        .where(
          (e) =>
              _iso(e.value.$1) == report.start &&
              _iso(e.value.$2) == report.end,
        )
        .firstOrNull
        ?.key;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            report.organisation,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            'Обновлено ${report.updated} · ${report.privacyNote == null ? 'Операций' : 'Строк'} ${report.totals.count}',
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            children: [
              TextButton.icon(
                icon: const Icon(Icons.date_range_outlined),
                onPressed: busy ? null : () => _calendar(context),
                label: Text(report.period),
              ),
              TextButton.icon(
                icon: const Icon(Icons.tune_rounded),
                onPressed: busy ? null : edit,
                label: const Text('Поиск и фильтры'),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final item in choices.entries)
                ChoiceChip(
                  label: Text(item.key),
                  showCheckmark: false,
                  selected: item.key == selected,
                  onSelected: busy
                      ? null
                      : (_) => _dates(item.value.$1, item.value.$2),
                ),
            ],
          ),
          if (report.filters.isNotEmpty)
            Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final item in report.filters.entries)
                  Text('${item.key} · ${item.value}'),
                TextButton(
                  onPressed: busy ? null : () => apply(report.dates),
                  child: const Text('Сбросить'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _FilterForm extends StatefulWidget {
  const _FilterForm(this.report, {required this.api});
  final _Report report;
  final FinanceApi api;

  @override
  State<_FilterForm> createState() => _FilterFormState();
}

class _FilterFormState extends State<_FilterForm>
    with FinanceLiveState<_FilterForm> {
  bool _changed = false;
  final _form = GlobalKey<FormState>();
  late final _Json _query = {...widget.report.query};

  void _apply() {
    if (!_form.currentState!.validate()) return;
    Navigator.of(context).pop(_query);
  }

  Widget _field(String key, String title, {String? hint, bool money = false}) {
    final id = key == 'incident_id';
    final value = _query[key];
    return TextFormField(
      key: ValueKey(key),
      initialValue: value == null
          ? null
          : money
          ? formatMoney(value).replaceAll('₽', '').trim()
          : value.toString(),
      maxLength: money || id ? null : 120,
      keyboardType: money || id
          ? TextInputType.numberWithOptions(decimal: money)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: title,
        helperText: hint,
        helperMaxLines: 3,
        errorMaxLines: 3,
        counterText: '',
      ),
      validator: (value) {
        final text = value!.trim();
        if (text.isEmpty) return null;
        if (money) {
          final cents = parseMoney(text);
          if (cents == null || cents > 9000000000000000) {
            return 'Укажите допустимую сумму с точностью до копейки.';
          }
        }
        if (id &&
            (!RegExp(r'^[0-9]+$').hasMatch(text) ||
                (int.tryParse(text) ?? 0) <= 0 ||
                (int.tryParse(text) ?? 0) > 2147483647)) {
          return 'Введите номер инцидента.';
        }
        return null;
      },
      onChanged: (value) {
        final text = value.trim();
        if (text.isEmpty) {
          _query.remove(key);
        } else {
          _query[key] = money
              ? parseMoney(text)
              : id
              ? int.tryParse(text)
              : text;
        }
        setState(() {});
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, () {
      if (!_changed) setState(() => _changed = true);
    });
    final report = widget.report;
    final int? low = _query['min_cents'];
    final int? high = _query['max_cents'];
    final invalid = low != null && high != null && low > high;
    return Scaffold(
      appBar: AppBar(title: const Text('Поиск и фильтры')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: MediaQuery.viewInsetsOf(
            context,
          ).copyWith(left: 14, right: 14, top: 8),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context, report.dates),
                child: const Text('Сбросить'),
              ),
              FilledButton(
                onPressed: invalid ? null : _apply,
                child: const Text('Применить'),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FinanceSyncBar(api: widget.api),
                        Text(
                          report.period,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (_changed)
                          Semantics(
                            liveRegion: true,
                            child: const Text(
                              'Данные отчёта изменились. Проверьте выбранные фильтры перед применением.',
                            ),
                          ),
                      ],
                    ),
                    if (report.privacyNote != null)
                      SwitchListTile.adaptive(
                        title: const Text('Без оплаты труда'),
                        subtitle: const Text(
                          'Показать обычные операции за выбранные даты, в том числе за неполный месяц.',
                        ),
                        value: _query['exclude_payroll'] == true,
                        onChanged: (enabled) => setState(() {
                          if (enabled) {
                            _query['exclude_payroll'] = true;
                          } else {
                            _query.remove('exclude_payroll');
                          }
                        }),
                      ),
                    _field(
                      'q',
                      'Номер или текст',
                      hint:
                          'Операция, чек, инцидент, акт или платёжный документ',
                    ),
                    for (final field in const {
                      'movement': 'Движение',
                      'status': 'Состояние сверки',
                      'account_kind': 'Тип счёта',
                      'account_id': 'Касса или счёт',
                      'method': 'Способ оплаты',
                      'source': 'Источник ввода',
                      'direction': 'Вид деятельности',
                      'house_id': 'Дом',
                      'category': 'Статья',
                      'cashier_id': 'Кассир',
                    }.entries)
                      _Pick(
                        field.value,
                        options:
                            _fixed[field.key] ??
                            report.options[field.key] ??
                            {},
                        selected: _query[field.key],
                        change: (item) => setState(() {
                          if (item == null) {
                            _query.remove(field.key);
                          } else {
                            _query[field.key] = item;
                          }
                        }),
                      ),
                    _field('incident_id', '№ инцидента'),
                    _field('supplier', 'Поставщик'),
                    _field('contract', 'Договор'),
                    _field('min_cents', 'Сумма от, ₽', money: true),
                    _field('max_cents', 'Сумма до, ₽', money: true),
                    if (invalid)
                      Text(
                        'Нижняя граница больше верхней.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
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

// Keep tenant-specific lists in the guarded route instead of an independent
// dropdown overlay, which could remain visible when the session changes.
class _Pick extends StatefulWidget {
  const _Pick(
    this.title, {
    required this.options,
    required this.selected,
    required this.change,
  });
  final String title;
  final Map<Object, String> options;
  final Object? selected;
  final ValueChanged<Object?> change;

  @override
  State<_Pick> createState() => _PickState();
}

class _PickState extends State<_Pick> {
  String _pattern = '';
  final _controller = ExpansibleController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final choices = widget.options.entries
        .where((e) => e.value.toLowerCase().contains(_pattern))
        .toList();
    final selected = widget.selected;
    Widget tile(int index) {
      final option = index == 0 ? null : choices[index - 1];
      return ListTile(
        title: Text(option?.value ?? 'Все'),
        selected: option?.key == selected,
        onTap: () {
          widget.change(option?.key);
          _controller.collapse();
        },
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        controller: _controller,
        title: Text(widget.title),
        subtitle: Text(
          selected == null
              ? 'Все'
              : widget.options[selected] ?? selected.toString(),
        ),
        onExpansionChanged: (open) {
          if (!open) _pattern = '';
        },
        children: [
          if (widget.options.length > 8)
            TextField(
              decoration: const InputDecoration(labelText: 'Найти в списке'),
              onChanged: (value) =>
                  setState(() => _pattern = value.trim().toLowerCase()),
            ),
          if (choices.isEmpty) const Text('Нет вариантов за период'),
          if (choices.length <= 8)
            for (var index = 0; index <= choices.length; index++) tile(index)
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView.builder(
                shrinkWrap: true,
                primary: false,
                itemCount: choices.length + 1,
                itemBuilder: (_, index) => tile(index),
              ),
            ),
        ],
      ),
    );
  }
}
