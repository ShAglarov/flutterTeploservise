part of 'screens.dart';

class _Confirm extends StatefulWidget {
  const _Confirm({
    required this.session,
    required this.row,
    required this.account,
    required this.today,
    required this.entry,
    required this.refund,
    required this.parts,
  });
  final _Session session;
  final _Json row, account;
  final _Json? entry;
  final String today;
  final bool refund;
  final List<_Json> parts;
  @override
  State<_Confirm> createState() => _ConfirmState();
}

class _ConfirmState extends State<_Confirm> {
  _Json get row => widget.row;
  _Json get details => row['details'];
  bool get link => widget.entry != null && !widget.refund;
  bool get statement => row['source'] == 'statement';
  int get left => row['remaining_cents'];
  int get limit =>
      link ? (widget.entry!['available_cents'] as int).abs() : left.abs();
  bool get tiedFee =>
      link && widget.entry!['fee_entry_id'] != null && statement;

  // При смене основной проводки уже удержанная комиссия остаётся в журнале.
  // Сервер повторно использует это движение, если его сумма подтверждена.
  late final _Json? previousFee = _detachedFee();

  _Json? _detachedFee() {
    final links = _rows(row['links']);
    final used = links
        .where((l) => l['active'] == true)
        .map((l) => l['entry_id'])
        .toSet();
    return links
        .where(
          (l) =>
              l['role'] == 'fee' &&
              l['active'] == false &&
              !used.contains(l['entry_id']),
        )
        .firstOrNull;
  }

  bool get restoreFee => tiedFee || previousFee != null && fee > 0;
  late final int initial = limit - fee < left.abs() ? limit - fee : left.abs();
  late int? amount = initial;
  late int fee = tiedFee ? widget.entry!['fee_cents'] : 0;
  late String day = row['occurred_on'] ?? widget.today;
  late String reference = row['source'] == 'cashier'
      ? ''
      : details['reference'] ?? '';
  String category = '', reason = '';
  late bool reserve =
      !link && !widget.refund && left > 0 && !_present(details['payer']);
  late final allocations = <int, int?>{
    for (final part in widget.parts)
      part['id']: (part['remaining_cents'] as int).abs(),
  };

  int get net => (amount ?? 0) * left.sign;
  int get gross => net + fee;

  // Каждое подтверждение объясняет сумму в пределах своего канала.
  // Например, реестр и чек могут относиться к одному и тому же зачислению.
  Map<String, int> get totals {
    final result = <String, int>{};
    for (final part in widget.parts) {
      final source = part['source'] as String;
      result[source] = (result[source] ?? 0) + (allocations[part['id']] ?? 0);
    }
    return result;
  }

  String? _validate() {
    if (!reserve && _reservedCategory(category)) {
      return 'Включите «До выяснения», чтобы зарезервировать поступление';
    }
    if (net.abs() > left.abs()) return 'Сумма превышает несверенный остаток';
    if (link && gross.abs() > limit) {
      return 'Недостаточно свободной суммы движения для связи';
    }
    if (widget.refund &&
        net.abs() > (widget.entry!['delta_cents'] as int).abs()) {
      return 'Возврат превышает исходное движение';
    }
    for (final part in widget.parts) {
      final id = part['id'];
      if (allocations[id]! > (part['remaining_cents'] as int).abs()) {
        return 'Превышен остаток строки № $id';
      }
      if (part['source'] == 'statement' && day != part['occurred_on']) {
        return 'Дата исполнения должна совпадать с выпиской № $id';
      }
    }
    for (final t in totals.entries) {
      if (t.value > gross.abs()) {
        return '${_sources[t.key]} — сумма расшифровки превышает сумму движения';
      }
    }
    return null;
  }

  Future<bool> _save() async {
    await widget.session.api.post('/bank/${row['id']}/confirm', {
      'revision': row['revision'],
      'account_id': widget.account['id'],
      'occurred_on': day,
      'amount_cents': net,
      'fee_cents': fee,
      'reference': reference,
      'reason': reason,
      if (link)
        'entry_id': widget.entry!['id']
      else if (widget.refund)
        'reversal_of_id': widget.entry!['id']
      else
        'category': reserve ? _unallocated : category,
      'allocations': [
        for (final part in widget.parts)
          {
            'candidate_id': part['id'],
            'revision': part['revision'],
            'amount_cents': allocations[part['id']]! * left.sign,
          },
      ],
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final change = (link ? 0 : gross) - (restoreFee ? 0 : fee);
    return _Editor<bool>(
      title: link
          ? 'Связь с журналом'
          : widget.refund
          ? 'Возврат'
          : left > 0
          ? 'Поступление'
          : 'Списание',
      action: link
          ? (fee == 0 || restoreFee
                ? 'Подтвердить связь'
                : 'Связать и провести комиссию')
          : widget.refund
          ? 'Подтвердить возврат'
          : 'Подтвердить проведение',
      validate: _validate,
      submit: _save,
      children: [
        _Section(widget.account['name'], [
          _Fact(
            '${_sources[row['source']]} № ${row['id']}',
            formatMoney(row['amount_cents']),
          ),
          if (_present(details['payer'])) Text(details['payer']),
          if (_present(details['recipient']))
            Text('Получатель — ${details['recipient']}'),
          if (_present(details['purpose'])) Text(details['purpose']),
          if (entry != null)
            _Fact(
              'Движение № ${entry['id']}',
              formatMoney(entry['delta_cents']),
            ),
          if (link)
            _Fact('Доступно для связи', formatMoney(entry!['available_cents'])),
          if (row['share_cents'] is int &&
              row['share_cents'] != row['amount_cents'])
            _Fact('Доля на этом счёте', formatMoney(row['share_cents'])),
          _Fact('Осталось сверить', formatMoney(left)),
          if (_hasSplit(row) || _rows(details['external_parts']).isNotEmpty)
            const Text(
              'После подтверждения отменить разделение квитанции будет нельзя.',
            ),
        ]),
        if (statement)
          Text('Исполнено ${_date(day)}')
        else
          _Day(
            'Дата исполнения',
            day,
            widget.today,
            (s) => setState(() => day = s),
          ),
        if (row['source'] == 'cashier' && _present(details['reference']))
          Text(
            'Комментарий кассира — ${details['cashier_note'] ?? details['reference']}',
          ),
        if (row['source'] == 'cashier' || !_present(details['reference']))
          _Field(
            'Номер операции банка',
            (s) => reference = s,
            initial: reference,
            max: 120,
            optional: link,
          )
        else
          Text('Номер банка — $reference'),
        _Money(
          left > 0 ? 'Сумма зачисления' : 'Сумма списания',
          (v) => setState(() => amount = v),
          initial: initial,
        ),
        if (tiedFee)
          Text(
            'Комиссия ${formatMoney(fee)} уже списана. Восстановится связь с движением № ${entry!['fee_entry_id']} без повторного списания.',
          )
        else if (statement &&
            !_salary(row) &&
            left > 0 &&
            !widget.refund &&
            widget.session.post)
          if (previousFee != null)
            CheckboxListTile(
              value: fee > 0,
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Связать с комиссией № ${previousFee!['entry_id']} на ${formatMoney(previousFee!['amount_cents'])}',
              ),
              subtitle: const Text(
                'Комиссия уже списана. Сумма не спишется повторно.',
              ),
              onChanged: (v) => setState(
                () => fee = v == true
                    ? (previousFee!['amount_cents'] as int).abs()
                    : 0,
              ),
            )
          else
            _Money(
              'Удержанная комиссия',
              (v) => setState(() => fee = v ?? 0),
              allowZero: true,
              optional: true,
            ),
        if (!link && !widget.refund)
          if (left < 0) ...[
            _Choice<String>(
              'Статья',
              const {
                'Комиссия банка': 'Комиссия банка',
                'Прочий расход': 'Прочий расход',
              },
              null,
              (v) => category = v,
            ),
            const Text(
              'Закупку, выплату и перевод проведите в профильном разделе, затем свяжите с журналом.',
            ),
          ] else ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(_unallocated),
              subtitle: const Text(
                'Если неизвестен плательщик или назначение, зарезервируйте всё зачисление за вычетом комиссии. Потратить эти деньги можно после распределения или снятия резерва.',
              ),
              value: reserve,
              onChanged: (v) => setState(() => reserve = v),
            ),
            if (!reserve)
              _Field(
                'Статья поступления',
                (v) => category = v,
                key: const ValueKey('income_category'),
                initial: category,
                max: 200,
              ),
          ],
        if (widget.parts.isNotEmpty)
          _Section('Расшифровка', [
            const Text(
              'Каждый источник сверяется отдельно. Если оплачена часть, укажите сумму по каждой строке.',
            ),
            for (final part in widget.parts) ...[
              Text(
                [
                  '${_sources[part['source']]} № ${part['id']}',
                  if (_present(part['details']['payer']))
                    part['details']['payer'],
                  if (_present(part['details']['account_number']))
                    'ЛС ${part['details']['account_number']}',
                  _date(part['occurred_on']),
                ].join(' · '),
              ),
              _Money(
                'Часть строки № ${part['id']}',
                (v) => setState(() => allocations[part['id']] = v),
                key: ValueKey(part['id']),
                initial: (part['remaining_cents'] as int).abs(),
              ),
            ],
          ]),
        _Field('Основание подтверждения', (v) => reason = v, max: 500),
        _Section('После подтверждения', [
          _Fact(link ? 'Будет связано' : 'Движение', formatMoney(gross)),
          if (fee != 0) _Fact('Комиссия', formatMoney(-fee)),
          for (final t in totals.entries)
            _Fact(
              '${_sources[t.key]} · распределено',
              formatMoney(t.value * left.sign),
            ),
          _Fact('Останется сверить', formatMoney(left - net)),
          _Fact('Изменение счёта', formatMoney(change)),
          if (reserve) _Fact('В резерв до выяснения', formatMoney(net)),
          if (reserve && widget.account['available_cents'] is int)
            _Fact(
              'Доступно к расходованию',
              formatMoney(widget.account['available_cents'] + change - net),
            ),
          if (widget.account['balance_cents'] != null)
            _Fact(
              'Остаток по журналу',
              formatMoney(widget.account['balance_cents'] + change),
            ),
        ]),
      ],
    );
  }
}

class _Reverse extends StatefulWidget {
  const _Reverse({
    required this.session,
    required this.row,
    required this.link,
    required this.account,
    required this.today,
  });
  final _Session session;
  final _Json row, link, account;
  final String today;
  @override
  State<_Reverse> createState() => _ReverseState();
}

class _ReverseState extends State<_Reverse> {
  late String day = widget.today;
  String reason = '';
  int? amount;

  @override
  Widget build(BuildContext context) {
    final id = widget.link['entry_id'];
    final delta =
        (widget.link['delta_cents'] ?? widget.link['amount_cents']) as int;
    final change = -(amount ?? 0) * delta.sign;
    return _Editor<bool>(
      title: 'Исправить движение № $id',
      action: 'Провести исправление',
      validate: () => amount! > delta.abs()
          ? 'Исправление превышает сумму исходного движения'
          : null,
      submit: () async {
        await widget.session.api.post('/bank/${widget.row['id']}/reverse', {
          'revision': widget.row['revision'],
          'entry_id': id,
          'amount_cents': amount,
          'occurred_on': day,
          'reason': reason,
        });
        return true;
      },
      children: [
        _Section(widget.account['name'], [
          _Fact('Исходное движение', formatMoney(delta)),
          _Fact(
            'Связь с этой строкой',
            formatMoney(widget.link['amount_cents']),
          ),
          const Text(
            'В журнале появится обратная операция. Для исправления одной связи используйте «Разделить пару».',
          ),
        ]),
        _Day(
          'Дата исправления',
          day,
          widget.today,
          (s) => setState(() => day = s),
        ),
        _Money('Сумма исправления', (v) => setState(() => amount = v)),
        _Field('Основание исправления', (s) => reason = s, max: 500),
        if (amount != null)
          _Section('После исправления', [
            _Fact('Обратная операция', formatMoney(change)),
            if (widget.account['balance_cents'] != null)
              _Fact(
                'Остаток по журналу',
                formatMoney(widget.account['balance_cents'] + change),
              ),
          ]),
      ],
    );
  }
}
