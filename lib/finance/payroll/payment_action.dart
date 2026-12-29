part of 'payments.dart';

const _titles = {
  'paid': 'Подтвердить выдачу',
  'cancelled': 'Отменить подготовку',
  'rejected': 'Отказ банка',
  'absent': 'Не получено',
  'refund': 'Оформить возврат',
  'transit': 'Списание по всей ведомости',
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
  bool get _transfer => widget.action == 'transit';
  bool get _refund => widget.action == 'refund';

  Future<_Rows> _load() async {
    final api = widget.desk.api;
    final data = await Future.wait([
      api.get('/context'),
      api.get(_paymentsPath, query: {'payment_id': widget.original['id']}),
      if (_transfer) api.get(_accountsPath),
    ]);
    if (!mounted) return [];
    _today = _day = data.first['today'];
    if (_transfer) {
      _accounts = _rows(
        data.last,
      ).where((a) => a['kind'] == 'transit').toList();
    }
    return _rows(data[1]);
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
    widget.submit(
      _transfer
          ? '/payroll/sheets/${row['sheet_id']}/transit'
          : '$_paymentsPath/${row['id']}/action',
      {
        'document': _document.trim(),
        'occurred_on': _day,
        if (_transfer) ...{
          'transit_account_id': _transit,
          'amount_cents': row['sheet_cents'],
          if (_candidate.isNotEmpty) 'candidate_id': int.parse(_candidate),
        } else ...{
          'version': row['version'],
          'action': widget.action,
          if (_refund) 'amount_cents': parseMoney(_amount),
        },
      },
    );
  }

  @override
  Widget build(BuildContext context) => _Load<_Rows>(
    load: _load,
    child: (rows) {
      if (rows.length != 1 ||
          rows.single['version'] != widget.original['version'] ||
          !(rows.single['actions'] as List).contains(widget.action)) {
        return const Center(
          child: Text(
            'Состояние выплаты изменилось. Вернитесь к списку и проверьте результат.',
          ),
        );
      }
      final row = rows.single;
      final cash = row['kind'] == 'cash';
      final inTransit = row['status'] == 'transit';
      final value = parseMoney(_amount) ?? 0;
      final limit = row['paid_cents'] as int;
      final valid =
          _document.trim().isNotEmpty &&
          (!_transfer ||
              (_transit != null &&
                  (_candidate.isEmpty ||
                      (int.tryParse(_candidate) ?? 0) > 0))) &&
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
        children: [
          Text(
            _titles[widget.action]!,
            style: Theme.of(context).textTheme.titleLarge,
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
            if (widget.desk.reconcile)
              _input(
                '№ строки выписки для сверки (если есть)',
                _candidate,
                (v) => setState(() {
                  _confirm = false;
                  _candidate = v.trim();
                }),
                number: true,
              ),
          ] else ...[
            Text(_person(row), style: Theme.of(context).textTheme.titleMedium),
            if (widget.action != 'paid')
              Text('Сумма выплаты ${_money(row, 'amount_cents')}'),
            _Breakdown(row: row, project: widget.action == 'paid'),
          ],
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
          _input(
            label,
            _document,
            (v) => setState(() {
              _confirm = false;
              _document = v;
            }),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _confirm,
            title: Text(message),
            onChanged: valid ? (v) => setState(() => _confirm = v!) : null,
          ),
          FilledButton(
            onPressed: valid && _confirm ? () => _save(row) : null,
            child: const Text('Подтвердить операцию'),
          ),
        ],
      );
    },
  );
}
