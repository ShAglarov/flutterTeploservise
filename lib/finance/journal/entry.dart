part of 'screens.dart';

class _EntryPage extends ConsumerStatefulWidget {
  const _EntryPage(this.id, {required super.key, this.close, this.changed});
  final int id;
  final VoidCallback? close;
  final VoidCallback? changed;

  @override
  ConsumerState<_EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends _ReadState<_EntryPage> {
  @override
  bool get fullScreen => widget.close == null;

  @override
  Iterable<String> get readKeys => ['/journal/entries/${widget.id}'];

  @override
  Future<_Data> fetch() async =>
      await ref.read(financeApiProvider).get('/journal/entries/${widget.id}')
          as _Data;

  Future<void> act(String action) async {
    await form(action, entry: data!);
    if (mounted) widget.changed?.call();
  }

  @override
  Widget buildScreen(BuildContext context) {
    final can = ref.watch(permissionStateProvider).hasPermission;
    if (data?['source'] == 'payroll' && !_canViewPayouts(can)) {
      return const _Unavailable('Запись не найдена или больше недоступна.');
    }
    return Scaffold(
      appBar: AppBar(
        leading: widget.close == null
            ? null
            : CloseButton(onPressed: widget.close),
        title: Text('Операция № ${widget.id}'),
        actions: [refreshButton()],
      ),
      body: SafeArea(
        child: data == null
            ? progress
            : RefreshIndicator(
                onRefresh: refresh,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(14),
                      children: content(data!),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  List<Widget> content(_Data row) {
    final theme = Theme.of(context);
    final can = ref.watch(permissionStateProvider).hasPermission;
    final payroll = row['source'] == 'payroll';
    // Не показываем свободный текст расчётов даже при ошибке в данных источника.
    final details = payroll
        ? <String, dynamic>{}
        : row['details'] as _Data? ?? {};
    final linked = _rows(
      row['linked'],
    ).where((item) => item['source'] != 'payroll' || _canViewPayouts(can));
    final allocations = _rows(details['allocations']);
    final registered = DateTime.parse(row['created_at']);
    final operation = switch ((details['action'], row['kind'])) {
      ('reverse', _) => 'Сторно',
      (_, 'income') => 'Поступление',
      (_, 'expense') => 'Расход',
      (_, 'transfer') => 'Свой перевод',
      (_, 'refund_income') => 'Возврат поступления',
      (_, 'refund_expense') => 'Возврат расхода',
      _ => 'Движение',
    };
    final fields = <String, String>{
      'document': 'Документ',
      'receipt_number': 'Номер чека',
      'check_number': 'Номер чека',
      'payment_document_number': 'Номер платёжного документа',
      'act_number': 'Номер акта',
      'invoice_number': 'Номер счёта',
      if (details['document_number'] != details['document'])
        'document_number': 'Номер документа',
      if (details['supplier_name'] != details['counterparty'])
        'supplier_name': 'Поставщик',
      'contract_number': 'Номер договора',
      'cashier_name': 'Кассир',
      'bank_income_desk_name': 'Безналично в отчёте кассы',
      'reference': 'Основание',
      'reason': 'Причина',
      'counterparty': 'Контрагент',
      if (details['supplier'] != details['counterparty'] &&
          details['supplier'] != details['supplier_name'])
        'supplier': 'Поставщик',
      'service_period': 'Период услуги',
      'contract': 'Договор',
      'payment_document_id': 'Платёжный документ №',
      'account_number': 'Лицевой счёт',
      'cashier_id': 'Кассир №',
      'shift_id': 'Смена №',
      'sender': 'Передал',
      'recipient': row['source'] == 'transfer' ? 'Принял' : 'Получатель',
      'from_account': 'Откуда',
      'from_cash_register': 'Аппарат передающей кассы',
      'to_cash_register': 'Аппарат принимающей кассы',
      'to_account': 'Куда',
    };
    final available = !loading && error == null;
    final actions = <Widget>[
      if (row['can_confirm'] == true && can('finance.post'))
        FilledButton(
          onPressed: available ? () => act('confirm') : null,
          child: const JournalLabel(
            Icons.check_circle_outline_rounded,
            'Подтвердить зачисление',
          ),
        ),
      if (row['can_refund'] == true && can('finance.correct'))
        FilledButton.tonal(
          onPressed: available ? () => act('refund') : null,
          child: const JournalLabel(Icons.undo_rounded, 'Оформить возврат'),
        ),
      if (row['can_reverse'] == true && can('finance.correct'))
        OutlinedButton(
          onPressed: available ? () => act('reverse') : null,
          child: const JournalLabel(Icons.history_rounded, 'Сторнировать'),
        ),
    ];
    return [
      if (fullScreen) FinanceSyncBar(api: api, keys: readKeys),
      if (loading) const LinearProgressIndicator(),
      if (error != null) _Failure(error!, refresh),
      JournalHeading(
        row['kind'] == 'transfer'
            ? Icons.swap_horiz_rounded
            : Icons.receipt_long_outlined,
        '$operation · ${_status(row)}',
        hint: row['organization_name'],
      ),
      const SizedBox(height: 8),
      Text(
        _signed(row['delta_cents']),
        style: theme.textTheme.headlineMedium?.copyWith(
          color: movementColor(context, row['delta_cents']),
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      const SizedBox(height: 14),
      _Section('Деньги', [
        _Field(
          'Счёт',
          row['account_name'],
          tap: () => navigate(JournalScreen(accountId: row['account_id'])),
        ),
        _Field('До регистрации', _balance(row, 'balance_before_cents')),
        _Field('После регистрации', _balance(row, 'balance_after_cents')),
        const Text(
          'Остатки учитывают все движения счёта независимо от фильтров.',
        ),
        _Field('Статья', _category(row)),
        if (!allocations.any((item) => item['direction'] != null))
          _Field('Направление', _directions[row['direction']] ?? 'Не указано'),
        for (final item in allocations)
          _Field(
            [
              if (item.containsKey('house_id'))
                item['house_id'] == null
                    ? 'Без дома'
                    : 'Дом № ${item['house_id']}',
              if (item['direction'] != null)
                _directions[item['direction']] ?? 'Направление не указано',
            ].join(' · '),
            formatMoney(item['amount_cents']),
          ),
        if (row['can_refund'] == true && can('finance.correct'))
          _Field('Можно вернуть', formatMoney(row['refundable_cents'])),
      ], icon: Icons.account_balance_wallet_outlined),
      if (actions.isNotEmpty) ...[
        JournalNote(
          row['can_confirm'] == true && can('finance.post')
              ? 'Подтвердите зачисление, когда деньги поступили на счёт получателя.'
              : row['can_refund'] == true && row['can_reverse'] == true
              ? 'Возврат отражает движение денег. Сторно исправляет ошибочную запись без выдачи денег.'
              : row['can_reverse'] == true
              ? 'Сторно исправляет ошибочную запись без выдачи денег.'
              : 'Укажите сумму, которую фактически вернули. Можно вернуть часть оплаты.',
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Wrap(spacing: 10, runSpacing: 10, children: actions),
        ),
      ],
      _Section('Основание', [
        _Field('Источник', _source(row)),
        _Field('Дата факта', _stamp(row)),
        if (row['timezone'] != null) _Field('Часовой пояс', row['timezone']),
        _Field(
          'Регистрация',
          '${_day(_iso(registered))} · ${_time(registered)} UTC',
        ),
        if (!payroll) ...[
          if (row['actor_name'] != null) _Field('Автор', row['actor_name']),
          if (_methods[row['method']] case final String method)
            _Field('Способ оплаты', method),
          if (details['advance_cents'] case final int amount when amount > 0)
            _Field('Аванс', formatMoney(amount)),
          if ((row['description'] ?? '').isNotEmpty)
            _Field('Назначение', row['description']),
          if (row['transfer_id'] != null)
            _Field('Перевод №', "${row['transfer_id']}"),
          if (row['house_id'] != null) _Field('Дом №', "${row['house_id']}"),
          for (final field in fields.entries)
            if (details[field.key] != null &&
                '${details[field.key]}'.isNotEmpty)
              _Field(field.value, '${details[field.key]}'),
          if (row['incident_id'] != null)
            _Field(
              'Инцидент №',
              "${row['incident_id']}",
              tap: can('incident.read')
                  ? () => source('incident', row['incident_id'])
                  : null,
            ),
          if (details['payment_id'] case final int id)
            _Field('Открыть чек', '№ $id', tap: () => source('payment', id)),
          if (details['purchase_id'] case final int id)
            _Field(
              'Закупка',
              '№ $id',
              tap: can('purchase.read') ? () => source('purchase', id) : null,
            ),
          if (details['shift_id'] != null)
            TextButton(
              onPressed: () => source('shifts', details['shift_id'] as int?),
              child: const JournalLabel(
                Icons.point_of_sale_rounded,
                'Смены кассиров',
              ),
            ),
          if (row['source'] == 'bank')
            TextButton(
              onPressed: () => source('bank', details['candidate_id'] as int?),
              child: const JournalLabel(
                Icons.fact_check_outlined,
                'Сверка с банком',
              ),
            ),
        ] else if (_canViewPayouts(can))
          TextButton(
            onPressed: () => source('payout-entry', row['id']),
            child: const JournalLabel(
              Icons.groups_outlined,
              'Расчёты с сотрудниками',
            ),
          ),
      ], icon: Icons.description_outlined),
      if (_rows(details['services']).isNotEmpty)
        _Section('Услуги', [
          for (final item in _rows(details['services']))
            _Field(
              item['label'] ?? 'Услуга',
              formatMoney(item['amount_cents']),
            ),
        ]),
      if (linked.isNotEmpty || row['reversal_of_id'] != null)
        _Section('Связанные операции', [
          if (row['reversal_of_id'] case final int id)
            _Field(
              'Исходная операция',
              '№ $id',
              tap: () => navigate(JournalScreen(entryId: id)),
            ),
          for (final item in linked)
            if (item['id'] != row['reversal_of_id'])
              _CompactEntry(
                item,
                () => navigate(JournalScreen(entryId: item['id'])),
              ),
        ]),
    ];
  }
}
