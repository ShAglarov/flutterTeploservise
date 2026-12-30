part of 'payments.dart';

const _titles = {
  'paid': 'Подтвердить выдачу',
  'cancelled': 'Отменить подготовку',
  'rejected': 'Отказ банка',
  'absent': 'Не получено',
  'refund': 'Оформить возврат',
  'transit': 'Списание по всей ведомости',
};

const _actionIcons = {
  'paid': Icons.payments_outlined,
  'cancelled': Icons.cancel_outlined,
  'rejected': Icons.money_off_rounded,
  'absent': Icons.person_off_outlined,
  'refund': Icons.undo_rounded,
  'transit': Icons.account_balance_outlined,
};

class _Action extends StatefulWidget {
  const _Action({
    required this.desk,
    required this.original,
    required this.action,
    required this.submit,
  });
  final _Desk desk;
  final _Json original;
  final String action;
  final _Submit submit;

  @override
  State<_Action> createState() => _ActionState();
}

class _ActionState extends State<_Action> {
  late String _today;
  late String _day;
  _Rows _accounts = [];
  int? _transit;
  String _document = '', _candidate = '', _amount = '';
  bool _confirm = false;
  bool _changed = false;
  String? _stamp;
  _Rows? _initial;
  bool get _transfer => widget.action == 'transit';
  bool get _refund => widget.action == 'refund';

  bool _individualBank(_Json row) =>
      row['kind'] == 'bank' &&
      row['status'] != 'transit' &&
      row['transit_entry_id'] == null &&
      (widget.action == 'paid' || _refund);

  bool _canMatch(_Json row) =>
      widget.desk.reconcile && (_transfer || _individualBank(row));

  Future<_Rows> _load() async {
    final api = widget.desk.api;
    final data = await Future.wait([
      api.getFresh('/context'),
      api.getFresh(_paymentsPath, query: {'payment_id': widget.original['id']}),
      if (_transfer) api.getFresh(_accountsPath),
    ]);
    if (!mounted) return [];
    if (widget.action == 'paid' &&
        data.first['organization_id'] != widget.desk.organization) {
      return [];
    }
    final rows = _rows(data[1]);
    if (rows.isEmpty) return [];
    final stamp = jsonEncode([
      data.first['today'],
      rows,
      if (_transfer) data.last,
    ]);
    if (_initial != null) {
      _changed = stamp != _stamp;
      return _initial!;
    }
    _stamp = stamp;
    _initial = _rows(jsonDecode(jsonEncode(rows)));
    _today = _day = data.first['today'];
    if (_transfer) {
      _accounts = _rows(
        data.last,
      ).where((a) => a['kind'] == 'transit').toList();
    }
    return _initial!;
  }

  Future<void> _pickDay() async {
    final day = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: DateTime.parse(_day),
      firstDate: DateTime(1900),
      lastDate: DateTime.parse(_today),
    );
    if (!mounted || day == null) return;
    setState(() {
      _confirm = false;
      _day = day.toIso8601String().substring(0, 10);
    });
  }

  void _save(_Json row) {
    if (_changed || !_online(widget.desk.api)) return;
    widget.submit(
      _transfer
          ? '/payroll/sheets/${row['sheet_id']}/transit'
          : '$_paymentsPath/${row['id']}/action',
      {
        'document': _document.trim(),
        'occurred_on': _day,
        if (_canMatch(row) && _candidate.isNotEmpty)
          'candidate_id': int.parse(_candidate),
        if (_transfer) ...{
          'transit_account_id': _transit,
          'amount_cents': row['sheet_cents'],
        } else ...{
          'version': row['version'],
          'action': widget.action,
          if (row['review'] == 'document') 'review_id': row['review_id'],
          if (_refund) 'amount_cents': parseMoney(_amount),
        },
      },
    );
  }

  @override
  Widget build(BuildContext context) => _Load<_Rows>(
    api: widget.desk.api,
    load: _load,
    child: (rows) {
      if (rows.length != 1 ||
          rows.single['version'] != widget.original['version'] ||
          !widget.desk.allows(rows.single, widget.action)) {
        return _List(
          api: widget.desk.api,
          children: const [
            Text(
              'Состояние выплаты изменилось. Вернитесь к списку и проверьте результат.',
            ),
          ],
        );
      }
      final row = rows.single;
      final cash = row['kind'] == 'cash';
      final recording = row['review'] == 'document';
      final inTransit = row['status'] == 'transit';
      final value = parseMoney(_amount) ?? 0;
      final limit = row['paid_cents'] as int;
      final bankReference = _transfer || _individualBank(row);
      final tooLong = bankReference && _document.trim().runes.length > 120;
      final invalidCandidate =
          _canMatch(row) &&
          _candidate.isNotEmpty &&
          (int.tryParse(_candidate) ?? 0) <= 0;
      final valid =
          _online(widget.desk.api) &&
          !_changed &&
          _document.trim().isNotEmpty &&
          !tooLong &&
          !invalidCandidate &&
          (!_transfer || _transit != null) &&
          (!_refund || value > 0 && value <= limit);
      final label = switch (widget.action) {
        'paid' =>
          cash
              ? 'Реквизиты кассового документа'
              : 'Подтверждение исполнения банка',
        'transit' => 'Подтверждение списания по ведомости',
        'refund' => 'Реквизиты документа возврата',
        'rejected' when inTransit => 'Документ о возврате денег из пути',
        'rejected' => 'Подтверждение отказа банка',
        _ => 'Причина и документ',
      };
      final message = switch (widget.action) {
        'paid' when recording =>
          'Деньги уже переданы. Подтверждаю только запись ранее совершённой выплаты.',
        'paid' =>
          cash
              ? 'Получатель получил деньги в кассе'
              : 'Банк подтвердил выплату получателю',
        'transit' =>
          'Банк списал всю сумму. До подтверждения отдельных выплат деньги останутся в пути.',
        'refund' => 'Деньги фактически вернулись в источник',
        'rejected' when inTransit =>
          'Банк уже вернул неисполненную сумму на счёт. Долг не изменится.',
        _ => 'Деньги не переданы. Сумма будет доступна для новой подготовки.',
      };
      return _List(
        api: widget.desk.api,
        children: [
          if (_changed)
            const PayrollNote(
              warning: true,
              'Данные выплаты изменились. Ввод сохранён. Проверьте актуальную выплату в ведомости перед подтверждением.',
            ),
          PayrollHeading(
            _actionIcons[widget.action]!,
            recording
                ? 'Оформить запись по документу'
                : _titles[widget.action]!,
            large: true,
            hint: switch (widget.action) {
              'paid' when recording =>
                'Деньги уже переданы. Укажите реквизиты прежней выдачи.',
              'paid' => 'Сверьте получателя, сумму и дату по документу.',
              'transit' =>
                'Выберите счёт для денег в пути. Операция охватывает все строки ведомости.',
              'refund' =>
                'Укажите только фактически возвращённую сумму и дату возврата.',
              'rejected' when inTransit =>
                'Проверьте поступление денег обратно на счёт.',
              'rejected' => 'Укажите основание отказа из сообщения банка.',
              'absent' => 'Убедитесь, что получатель не забрал деньги в кассе.',
              _ => 'Отменяйте резерв только до передачи денег.',
            },
          ),
          Text(_sourceName(row)),
          if (_transfer) ...[
            Text(
              'Ведомость № ${row['sheet_id']} · ${_money(row, 'sheet_cents')}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (row['balance_cents'] case final int balance)
              Text(
                'Остаток счёта ${formatMoney(balance)} → ${formatMoney(balance - (row['sheet_cents'] as int))}',
              ),
            if (_accounts.isEmpty)
              const Text('Нет действующего счёта для денег в пути')
            else
              _Choice(
                label: 'Деньги в пути',
                rows: _accounts,
                value: _transit,
                onChange: (id) => setState(() {
                  _confirm = false;
                  _transit = id;
                }),
              ),
          ] else ...[
            Text(_person(row), style: Theme.of(context).textTheme.titleMedium),
            if (widget.action != 'paid')
              Text('Сумма выплаты ${_money(row, 'amount_cents')}'),
            _Breakdown(row: row, project: widget.action == 'paid'),
          ],
          if (_canMatch(row))
            _input(
              '№ строки выписки для сверки (если есть)',
              _candidate,
              (v) => setState(() {
                _confirm = false;
                _candidate = v.trim();
              }),
              number: true,
              hint:
                  'Номер строки для связи с выпиской есть в разделе «Банк и сверка».',
            ),
          if (invalidCandidate)
            Text(
              'Укажите положительный номер строки выписки.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (_refund) ...[
            _input(
              'Сумма возврата, ₽',
              _amount,
              (v) => setState(() {
                _confirm = false;
                _amount = v;
              }),
              number: true,
            ),
            Text(
              value > 0 && value <= limit
                  ? 'Чистая выдача после возврата ${formatMoney(limit - value)}'
                  : 'Можно вернуть до ${formatMoney(limit)}',
            ),
          ],
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Дата факта'),
            subtitle: Text(_date(_day)),
            trailing: const Icon(Icons.calendar_today),
            onTap: _pickDay,
          ),
          if (bankReference)
            const PayrollNote(
              'Укажите точный идентификатор из выписки до 120 символов, без ФИО и назначения платежа.',
              icon: Icons.lock_outline,
            ),
          _input(
            label,
            _document,
            (v) => setState(() {
              _confirm = false;
              _document = v;
            }),
          ),
          if (tooLong)
            Text(
              'Идентификатор длиннее 120 символов. Проверьте его по выписке.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _confirm,
            title: Text(message),
            onChanged: valid ? (v) => setState(() => _confirm = v!) : null,
          ),
          FilledButton(
            onPressed: valid && _confirm ? () => _save(row) : null,
            child: PayrollButtonLabel(
              Icons.check_circle_outline_rounded,
              recording
                  ? 'Записать состоявшуюся выплату'
                  : 'Подтвердить операцию',
            ),
          ),
        ],
      );
    },
  );
}
