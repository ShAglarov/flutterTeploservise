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
    final theme = Theme.of(context);
    return _Panel(
      children: [
        Row(
          children: [
            const _Badge(Icons.business_outlined),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    report.organisation,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Обновлено ${report.updated} · ${report.privacyNote == null ? 'Операций' : 'Строк'} ${report.totals.count}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Action(
              report.period,
              busy ? null : () => _calendar(context),
              icon: Icons.date_range_outlined,
              hint: 'Указать начало и конец периода',
            ),
            _Action(
              'Поиск и фильтры',
              busy ? null : edit,
              icon: Icons.tune_rounded,
              hint: 'Найти операцию по номеру, дому или сумме',
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in choices.entries)
              _Action(
                item.key,
                busy ? null : () => _dates(item.value.$1, item.value.$2),
                selected: item.key == selected,
                hint: _period(_iso(item.value.$1), _iso(item.value.$2)),
              ),
          ],
        ),
        if (report.filters.isNotEmpty) ...[
          const Divider(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final item in report.filters.entries) _filter(context, item),
              TextButton.icon(
                icon: const Icon(Icons.restart_alt_rounded, size: 19),
                onPressed: busy ? null : () => apply(report.dates),
                label: const Text('Сбросить'),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _filter(BuildContext context, MapEntry<String, String> item) {
    const keys = {
      'Счёт': 'account_id',
      'Тип счёта': 'account_kind',
      'Движение': 'movement',
      'Источник': 'source',
      'Направление': 'direction',
      'Способ оплаты': 'method',
      'Дом': 'house_id',
      'Статья': 'category',
      'Кассир': 'cashier_id',
      'Инцидент': 'incident_id',
      'Поставщик': 'supplier',
      'Договор': 'contract',
      'Сверка': 'status',
      'Сумма от': 'min_cents',
      'Сумма до': 'max_cents',
      'Поиск': 'q',
      'Показывать': 'exclude_payroll',
    };
    final field = keys[item.key];
    final label = Text('${item.key} · ${item.value}');
    if (field == null || !report.query.containsKey(field)) return label;
    return InputChip(
      label: label,
      deleteButtonTooltipMessage: 'Снять фильтр «${item.key}»',
      onDeleted: busy ? null : () => apply({...report.query}..remove(field)),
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
        prefixIcon: Icon(
          money
              ? Icons.currency_ruble_rounded
              : id
              ? Icons.tag_rounded
              : key == 'q'
              ? Icons.search_rounded
              : Icons.description_outlined,
        ),
        filled: true,
        fillColor: AppTheme.subtleFill(context),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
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
    final fields = SingleChildScrollView(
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
                    _SectionTitle(
                      'Период · ${report.period}',
                      Icons.date_range_outlined,
                    ),
                    const _Hint(
                      'Заполните только нужные поля. Фильтры применяются вместе.',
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
                  hint: 'Операция, чек, инцидент, акт или платёжный документ',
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
                }.entries) ...[
                  if (field.key == 'movement')
                    const _SectionTitle(
                      'Операция и сверка',
                      Icons.receipt_long_outlined,
                    ),
                  if (field.key == 'account_kind')
                    const _SectionTitle(
                      'Откуда и как прошли деньги',
                      Icons.account_balance_wallet_outlined,
                    ),
                  if (field.key == 'direction')
                    const _SectionTitle('Назначение', Icons.apartment_rounded),
                  _Pick(
                    field.value,
                    hint: const {
                      'movement':
                          'Возвраты уже входят в итог поступлений и расходов.',
                      'status':
                          'Для проверки выписки выберите «Расхождения» или «Частично сверено».',
                      'account_kind':
                          'Оставьте все счета или выберите тип, например кассу.',
                      'account_id':
                          'Для сверки одного счёта выберите его по названию.',
                      'method':
                          'Каким способом заплатили, например картой или наличными.',
                      'source':
                          'Где появилась запись, например в кассе или банке.',
                      'direction': 'УК, РСО или общие расходы.',
                      'house_id':
                          'При распределении между домами в итог войдёт только доля выбранного дома.',
                      'category':
                          'Статья объединяет операции с одним назначением.',
                      'cashier_id':
                          'В списке есть кассиры с операциями за выбранный период.',
                    }[field.key],
                    options:
                        _fixed[field.key] ?? report.options[field.key] ?? {},
                    selected: _query[field.key],
                    change: (item) => setState(() {
                      if (item == null) {
                        _query.remove(field.key);
                      } else {
                        _query[field.key] = item;
                      }
                    }),
                  ),
                ],
                const _SectionTitle('Документы', Icons.description_outlined),
                _field(
                  'incident_id',
                  '№ инцидента',
                  hint: 'Только цифры из карточки инцидента',
                ),
                _field(
                  'supplier',
                  'Поставщик',
                  hint: 'Можно ввести часть названия',
                ),
                _field(
                  'contract',
                  'Договор',
                  hint: 'Номер или часть номера договора',
                ),
                const _SectionTitle(
                  'Сумма операции',
                  Icons.currency_ruble_rounded,
                ),
                const _Hint(
                  'Укажите одну или обе границы в рублях без знака минус. Границы включаются.',
                ),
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
    );
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Поиск и фильтры'),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: fields),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  _Action(
                    'Сбросить',
                    () => Navigator.pop(context, report.dates),
                    icon: Icons.restart_alt_rounded,
                    hint: 'Снять фильтры и оставить период',
                  ),
                  _Action(
                    'Применить',
                    invalid ? null : _apply,
                    icon: Icons.check_rounded,
                    hint: 'Показать найденные операции',
                    primary: true,
                  ),
                ],
              ),
            ),
          ],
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
    this.hint,
    this.allLabel = 'Все',
    required this.options,
    required this.selected,
    required this.change,
  });
  final String title;
  final String? hint;
  final String allLabel;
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
        title: Text(option?.value ?? widget.allLabel),
        selected: option?.key == selected,
        trailing: option?.key == selected
            ? Icon(Icons.check_circle_rounded, color: _accent(context))
            : null,
        onTap: () {
          widget.change(option?.key);
          _controller.collapse();
          // The expanded options can be taller than a phone. Keep the chosen
          // value and the controls below it on screen as the list folds up.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Scrollable.ensureVisible(
                context,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                alignmentPolicy:
                    ScrollPositionAlignmentPolicy.keepVisibleAtStart,
              );
            }
          });
        },
      );
    }

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(
          color: selected == null
              ? AppTheme.glassBorder(context)
              : _accent(context),
        ),
      ),
      child: ExpansionTile(
        shape: const Border(),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        controller: _controller,
        title: Text(widget.title),
        subtitle: Text(
          selected == null
              ? widget.allLabel
              : widget.options[selected] ?? selected.toString(),
        ),
        onExpansionChanged: (open) {
          if (!open) _pattern = '';
        },
        children: [
          if (widget.hint case final hint?) _Hint(hint),
          if (widget.options.length > 8)
            TextField(
              decoration: const InputDecoration(labelText: 'Найти в списке'),
              onChanged: (value) =>
                  setState(() => _pattern = value.trim().toLowerCase()),
            ),
          if (choices.isEmpty)
            Text(
              _pattern.isEmpty
                  ? 'Нет вариантов за период'
                  : 'Совпадений нет. Измените запрос.',
            ),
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
