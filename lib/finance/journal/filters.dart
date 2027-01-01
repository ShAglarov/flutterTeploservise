part of 'screens.dart';

const _filterLabels = {
  'q': 'Поиск по номеру или документу',
  'account_id': 'Касса или счёт',
  'account_kind': 'Тип счёта',
  'movement': 'Движение',
  'source': 'Источник',
  'direction': 'Направление',
  'status': 'Состояние',
  'method': 'Способ оплаты',
  'category': 'Статья',
  'supplier': 'Контрагент',
  'contract': 'Договор',
  'incident_id': 'Инцидент №',
  'house_id': 'Дом №',
  'actor_id': 'Автор №',
  'cashier_id': 'Кассир №',
  'shift_id': 'Связанная смена №',
  'min_cents': 'От, ₽',
  'max_cents': 'До, ₽',
};

const _methods = {
  'transit': 'В пути',
  'advance': 'Под отчётом',
  'special': 'Специальные средства',
  'cash': 'Наличные',
  'bank': 'Через банк',
  'cashier': 'Через кассира',
  'card': 'Карта',
  'sbp': 'СБП',
  'transfer': 'Перевод',
  'online': 'Онлайн',
};

const _choices = {
  'method': _methods,
  'movement': _kinds,
  'source': _sources,
  'direction': _directions,
  'status': _statuses,
  'account_kind': _accountKinds,
};

String _caption(String key, dynamic value, List<_Data> accounts) {
  if (key == 'account_id') {
    for (final account in accounts) {
      if (account['id'] == value) return account['name'];
    }
  }
  if (_choices.containsKey(key)) return _choices[key]![value] ?? '$value';
  if (key == 'house_id' && value == 0) return 'Без дома';
  if (key == 'min_cents') return 'От ${formatMoney(value)}';
  if (key == 'max_cents') return 'До ${formatMoney(value)}';
  if (key == 'q') return '«$value»';
  return '${_filterLabels[key]} $value';
}

class _Filters extends ConsumerStatefulWidget {
  const _Filters(this.api, this.initial, this.accounts, this.today);
  final FinanceApi api;
  final _Data initial;
  final List<_Data> accounts;
  final String today;

  @override
  ConsumerState<_Filters> createState() => _FiltersState();
}

class _FiltersState extends ConsumerState<_Filters>
    with _JournalAccess<_Filters>, FinanceLiveState<_Filters> {
  bool _changed = false;
  final form = GlobalKey<FormState>();
  late final _Data selected = {...widget.initial};
  String? filterError;
  String? _preset;

  void dates([_Data? values, String? preset]) {
    setState(() {
      _preset = preset;
      selected.remove('from_date');
      selected.remove('to_date');
      if (values != null) selected.addAll(values);
    });
  }

  Future<void> calendar() async {
    final range = await _calendar(context, widget.today, selected);
    if (mounted && range != null) dates(range);
  }

  Widget periods() {
    final today = DateTime.parse(widget.today);
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final week = DateTime(
      today.year,
      today.month,
      today.day - today.weekday + 1,
    );
    final month = DateTime(today.year, today.month, 1);
    final presets = [
      ('Сегодня', today, today),
      ('Вчера', yesterday, yesterday),
      ('Неделя', week, today),
      ('Месяц', month, today),
    ];
    // В начале месяца или в понедельник несколько диапазонов могут совпасть.
    final active =
        _preset ??
        presets
            .where(
              (p) =>
                  selected['from_date'] == _iso(p.$2) &&
                  selected['to_date'] == _iso(p.$3),
            )
            .firstOrNull
            ?.$1;
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        for (final (label, start, end) in presets)
          ChoiceChip(
            label: Text(label),
            selected: active == label,
            onSelected: (_) =>
                dates({'from_date': _iso(start), 'to_date': _iso(end)}, label),
          ),
        ChoiceChip(
          label: const Text('Всё время'),
          selected:
              !selected.containsKey('from_date') &&
              !selected.containsKey('to_date'),
          onSelected: (_) => dates(),
        ),
        OutlinedButton.icon(
          onPressed: calendar,
          icon: const Icon(Icons.calendar_today_outlined),
          label: const Text('Выбрать даты'),
        ),
      ],
    );
  }

  Widget choice(String key, Map<Object, String> options) {
    final current = selected[key];
    return DropdownButtonFormField<Object>(
      key: ValueKey(key),
      initialValue: current ?? '',
      isExpanded: true,
      decoration: InputDecoration(
        labelText: _filterLabels[key],
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
      items: [
        const DropdownMenuItem(value: '', child: Text('Все')),
        if (current != null && !options.containsKey(current))
          DropdownMenuItem(value: current, child: Text('№ $current')),
        for (final option in options.entries)
          DropdownMenuItem(
            value: option.key,
            child: Text(option.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (value) {
        if (value == '') {
          selected.remove(key);
        } else {
          selected[key] = value;
        }
      },
    );
  }

  Widget field(String key) {
    final money = key == 'min_cents' || key == 'max_cents';
    final id = key.endsWith('_id');
    final current = selected[key];
    return TextFormField(
      key: ValueKey(key),
      decoration: InputDecoration(
        labelText: _filterLabels[key],
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        hintText: switch (key) {
          'q' => 'Например, акт 123',
          'supplier' => 'Имя или организация',
          'min_cents' || 'max_cents' => '0,00',
          _ => null,
        },
        prefixIcon: key == 'q' ? const Icon(Icons.search_rounded) : null,
        helperMaxLines: 3,
        errorMaxLines: 3,
        helperText: key == 'house_id'
            ? 'Введите 0 для операций без дома'
            : null,
      ),
      keyboardType: money || id
          ? TextInputType.numberWithOptions(decimal: money)
          : TextInputType.text,
      initialValue: current == null
          ? ''
          : money
          ? formatMoney(current).split('₽').first.trim()
          : '$current',
      validator: (raw) {
        final value = raw!.trim();
        if (value.isEmpty) return null;
        if (money && parseMoney(value) == null) {
          return 'Укажите рубли и до двух знаков копеек';
        }
        if (key == 'house_id' && value == '0') return null;
        if (id &&
            (!RegExp(r'^[1-9][0-9]*$').hasMatch(value) ||
                (int.tryParse(value) ?? 2147483648) > 2147483647)) {
          return 'Укажите номер цифрами';
        }
        if (value.length > (key == 'category' ? 200 : 120)) {
          return 'Сократите запрос';
        }
        return null;
      },
      onSaved: (raw) {
        final value = raw!.trim();
        if (value.isEmpty) {
          selected.remove(key);
        } else {
          selected[key] = money
              ? parseMoney(value)
              : id
              ? int.parse(value)
              : value;
        }
      },
    );
  }

  void apply() {
    FocusScope.of(context).unfocus();
    if (!validateJournalFields(form.currentState!)) return;
    form.currentState!.save();
    if (selected['max_cents'] != null &&
        (selected['min_cents'] ?? 0) > selected['max_cents']) {
      setState(() => filterError = 'Минимальная сумма больше максимальной');
      return;
    }
    final salary =
        selected['source'] == 'payroll' ||
        selected['category'] == _payrollCategory ||
        selected['category'] == 'Выплаты сотрудникам';
    const companyFields = {
      'from_date',
      'to_date',
      'source',
      'category',
      'movement',
    };
    if (salary &&
        !_canViewPayouts(ref.read(permissionStateProvider).hasPermission) &&
        (selected['movement'] == 'refund' ||
            selected.keys.any((key) => !companyFields.contains(key)))) {
      setState(
        () => filterError =
            'Оплата труда доступна только общим итогом. Уберите уточняющие фильтры или измените статью и источник.',
      );
      return;
    }
    Navigator.of(context).pop(selected);
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(financeApiProvider) != widget.api || denied) {
      return const _Unavailable();
    }
    watchFinance(widget.api, () {
      if (!_changed && !denied) setState(() => _changed = true);
    });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Фильтры'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(<String, dynamic>{}),
            child: const JournalLabel(Icons.clear_rounded, 'Сбросить'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Form(
              key: form,
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 14,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              FinanceSyncBar(api: widget.api),
                              if (_changed)
                                const Text(
                                  'Данные изменились. Журнал обновится при возврате с выбранными фильтрами.',
                                ),
                            ],
                          ),
                          field('q'),
                          if (!_canViewPayouts(
                            ref.watch(permissionStateProvider).hasPermission,
                          ))
                            const JournalNote(
                              'Оплата труда доступна общим итогом по организации. Поиск, отбор по счёту и другие уточнения исключают её из итогов.',
                            ),
                          JournalHeading(
                            Icons.date_range_rounded,
                            'Период',
                            hint:
                                selected['from_date'] == null &&
                                    selected['to_date'] == null
                                ? null
                                : _periodLabel(selected, widget.today),
                          ),
                          periods(),
                          const JournalHeading(
                            Icons.account_balance_wallet_outlined,
                            'Счёт и движение',
                          ),
                          choice('account_id', {
                            for (final a in widget.accounts)
                              a['id'] as int:
                                  '${a['name']}${a['active'] == false ? ' · архив' : ''}',
                          }),
                          for (final item in _choices.entries)
                            choice(item.key, item.value),
                          const JournalHeading(
                            Icons.payments_outlined,
                            'Сумма операции',
                            hint: 'Укажите одну границу или обе.',
                          ),
                          field('min_cents'),
                          field('max_cents'),
                          const JournalHeading(
                            Icons.description_outlined,
                            'Документы и участники',
                          ),
                          for (final key in [
                            'category',
                            'supplier',
                            'contract',
                            'incident_id',
                            'house_id',
                            'actor_id',
                            'cashier_id',
                            'shift_id',
                          ])
                            field(key),
                          const JournalNote(
                            'Фильтр находит возвраты и исправления по смене приёма платежа. '
                            'Чтобы сверить все движения за смену, откройте «Ещё» → «Смены и выдачи» и выберите смену.',
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (filterError != null)
                    Text(
                      filterError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: apply,
                        child: const JournalLabel(
                          Icons.check_rounded,
                          'Применить',
                        ),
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
}
