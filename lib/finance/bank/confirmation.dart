part of 'screens.dart';

// Empty inputs are valid in unfinished forms. Reject malformed values before
// touching either form's state, even if a draft was saved by an older version.
int? _draftAmount(_Json item) {
  final value = item['amount_cents'];
  if (value == null && item.containsKey('amount_cents')) return null;
  if (value is! int || value < 0 || value > 9000000000000000) {
    throw const FormatException('Проверьте сумму в черновике.');
  }
  return value;
}

String? _unfinishedMoney(String text) =>
    text.isNotEmpty && parseMoney(text) == null ? text : null;

String? _draftInput(_Json item, {bool fee = false}) {
  final raw = item[fee ? 'fee_text' : 'amount_text'];
  if (raw == null) return null;
  if (raw is! String ||
      _unfinishedMoney(raw) == null ||
      (fee ? item['fee_cents'] != 0 : item['amount_cents'] != null)) {
    throw const FormatException('Проверьте незавершённую сумму в черновике.');
  }
  return raw;
}

String _draftText(_Json item, String key, int max) {
  final value = item[key];
  if (value is! String ||
      value.characters.length > max ||
      value.contains('\x00')) {
    throw const FormatException('Проверьте поля черновика.');
  }
  return value;
}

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
  late int? amount = limit - fee < left.abs() ? limit - fee : left.abs();
  late int fee = tiedFee ? widget.entry!['fee_cents'] : 0;
  String? amountText, feeText;
  final allocationTexts = <int, String?>{};
  late String day = row['occurred_on'] ?? widget.today;
  String get _originalReference => row['source'] == 'cashier'
      ? (_qrPayment(row) ? details['bank_reference'] ?? '' : '')
      : details['reference'] ?? '';
  late String reference = _originalReference;
  String category = '', reason = '';
  late bool reserve =
      !link && !widget.refund && left > 0 && !_present(details['payer']);
  late final allocations = <int, int?>{
    for (final part in widget.parts)
      part['id']: (part['remaining_cents'] as int).abs(),
  };

  static const _expenses = {
    'Комиссия банка': 'Комиссия банка',
    'Прочий расход': 'Прочий расход',
  };

  bool get _canChangeFee =>
      statement &&
      !_salary(row) &&
      left > 0 &&
      !widget.refund &&
      widget.session.post;
  bool get _canChangeReference => !_present(_originalReference);
  String get _mode => link
      ? 'link'
      : widget.refund
      ? 'refund'
      : 'post';

  // These values come from the live card, never from a saved request.
  _Json get _identity => {
    'candidate_id': row['id'],
    'revision': row['revision'],
    'remaining_cents': left,
    'account_id': widget.account['id'],
    'mode': _mode,
    'entry_id': widget.entry?['id'],
    'entry_delta_cents': widget.entry?['delta_cents'],
    'entry_available_cents': widget.entry?['available_cents'],
    'fee_entry_id': tiedFee
        ? widget.entry!['fee_entry_id']
        : previousFee?['entry_id'],
  };

  _Json _capture() => {
    ..._identity,
    'occurred_on': day,
    'amount_cents': amount,
    if (amountText != null) 'amount_text': amountText,
    'fee_cents': fee,
    if (feeText != null) 'fee_text': feeText,
    'reference': reference,
    'category': category,
    'reserve': reserve,
    'reason': reason,
    'allocations': [
      for (final part in widget.parts)
        <String, dynamic>{
          'candidate_id': part['id'],
          'revision': part['revision'],
          'remaining_cents': part['remaining_cents'],
          'amount_cents': allocations[part['id']],
          if (allocationTexts[part['id']] case final String text)
            'amount_text': text,
        },
    ],
  };

  void _restore(_Json data) {
    if (_identity.entries.any(
      (e) => !data.containsKey(e.key) || data[e.key] != e.value,
    )) {
      throw const FormatException(
        'Строка, счёт или движение изменились. Проверьте карточку.',
      );
    }
    const changed = FormatException(
      'Изменились строки расшифровки. Проверьте выбор.',
    );
    final savedParts = data['allocations'];
    if (savedParts is! List || savedParts.length != widget.parts.length) {
      throw changed;
    }
    final selected = {for (final part in widget.parts) part['id']: part};
    final restored = <int, int?>{};
    final restoredTexts = <int, String?>{};
    for (final item in savedParts) {
      if (item is! _Json) throw changed;
      final id = item['candidate_id'];
      final current = selected.remove(id);
      if (id is! int ||
          current == null ||
          current['revision'] != item['revision'] ||
          current['remaining_cents'] != item['remaining_cents']) {
        throw changed;
      }
      restored[id] = _draftAmount(item);
      restoredTexts[id] = _draftInput(item);
    }
    final savedDay = _draftText(data, 'occurred_on', 10);
    final parsed = DateTime.tryParse(savedDay);
    if (parsed == null ||
        _iso(parsed) != savedDay ||
        parsed.year < 1900 ||
        savedDay.compareTo(widget.today) > 0 ||
        (statement || _qrPayment(row)) && savedDay != row['occurred_on']) {
      throw const FormatException('Дата черновика не соответствует операции.');
    }
    final savedAmount = _draftAmount(data);
    final savedText = _draftInput(data);
    final savedFeeText = _draftInput(data, fee: true);
    final savedFee = data['fee_cents'];
    final savedReference = _draftText(data, 'reference', 120);
    final savedCategory = _draftText(data, 'category', 200);
    final savedReason = _draftText(data, 'reason', 500);
    final savedReserve = data['reserve'];
    if (savedFee is! int ||
        savedFee < 0 ||
        savedFee > 9000000000000000 ||
        savedFeeText != null &&
            (!_canChangeFee || tiedFee || previousFee != null) ||
        tiedFee && savedFee != widget.entry!['fee_cents'] ||
        savedFee > 0 &&
            (!_canChangeFee ||
                !tiedFee &&
                    previousFee != null &&
                    savedFee != (previousFee!['amount_cents'] as int).abs())) {
      throw const FormatException('Условия списания комиссии изменились.');
    }
    if (_qrPayment(row) && savedAmount != left.abs() ||
        !_canChangeReference && savedReference != _originalReference ||
        savedReserve is! bool ||
        savedReserve && (left < 0 || widget.entry != null) ||
        savedCategory.isNotEmpty &&
            (widget.entry != null ||
                left < 0 && !_expenses.containsKey(savedCategory))) {
      throw const FormatException(
        'Реквизиты черновика не подходят для этой операции.',
      );
    }
    setState(() {
      day = savedDay;
      amount = savedAmount;
      amountText = savedText;
      fee = savedFee;
      feeText = savedFeeText;
      reference = savedReference;
      category = savedCategory;
      reason = savedReason;
      reserve = savedReserve;
      allocations.addAll(restored);
      allocationTexts.addAll(restoredTexts);
    });
  }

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
    final validAmounts =
        amount != null &&
        amount! > 0 &&
        amount! <= 9000000000000000 &&
        feeText == null &&
        fee <= 9000000000000000 &&
        allocations.values.every((v) => v != null && v > 0) &&
        _validate() == null;
    final effect = switch (change) {
      0 => 'Остаток счёта не изменится',
      _ when link => 'Спишется только комиссия · ${formatMoney(fee)}',
      _ when reserve =>
        'Счёт +${formatMoney(change)} · в резерв ${formatMoney(net)}',
      _ => 'Счёт ${change > 0 ? '+' : ''}${formatMoney(change)}',
    };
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
      effect: validAmounts ? effect : 'Проверьте суммы перед подтверждением',
      validate: _validate,
      submit: _save,
      draft: _BankDraft(
        key:
            'ui/bank/confirm/${row['id']}/${widget.account['id']}/$_mode/${entry?['id'] ?? 0}',
        capture: _capture,
        restore: _restore,
      ),
      children: [
        _Cue(
          link
              ? 'Строка свяжется с движением № ${entry!['id']}. Основная сумма уже учтена в журнале.'
              : widget.refund
              ? 'В журнале появится обратное движение к записи № ${entry!['id']}.'
              : 'В журнале появится ${left > 0 ? 'новое поступление' : 'новое списание'}. Если платёж уже учтён, вернитесь к подбору и свяжите его с записью.',
          icon: link ? Icons.link_rounded : Icons.menu_book_rounded,
        ),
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
        if (statement || _qrPayment(row))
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
        if (_canChangeReference)
          _Field(
            'Номер операции банка',
            (s) => reference = s,
            initial: reference,
            max: 120,
            optional: link,
            help: link
                ? 'Если номер есть в выписке, сохраните его вместе с ведущими нулями.'
                : 'Скопируйте из выписки вместе с ведущими нулями.',
          )
        else
          Text('Номер банка — $reference'),
        if (_qrPayment(row))
          _Fact('Подтверждённое поступление QR', formatMoney(left))
        else
          _Money(
            left > 0 ? 'Сумма зачисления' : 'Сумма списания',
            (v) => setState(() => amount = v),
            initial: amount,
            initialText: amountText,
            help: _canChangeFee
                ? 'Укажите фактически зачисленную сумму после удержания комиссии.'
                : 'Можно сверить только часть. Остаток будет ждать сверки.',
            onRawChanged: (text) => amountText = _unfinishedMoney(text),
          ),
        if (tiedFee)
          Text(
            'Комиссия ${formatMoney(fee)} уже списана. Восстановится связь с движением № ${entry!['fee_entry_id']} без повторного списания.',
          )
        else if (_canChangeFee)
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
              initial: fee == 0 ? null : fee,
              initialText: feeText,
              help:
                  'Заполните, если банк вычел комиссию из платежа. Отдельное списание здесь не учитывайте.',
              onRawChanged: (text) => feeText = _unfinishedMoney(text),
              allowZero: true,
              optional: true,
            ),
        if (!link && !widget.refund)
          if (left < 0) ...[
            _Choice<String>(
              'Статья',
              _expenses,
              category.isEmpty ? null : category,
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
                help: 'Например, оплата за содержание жилья.',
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
                initial: allocations[part['id']],
                initialText: allocationTexts[part['id']],
                onRawChanged: (text) =>
                    allocationTexts[part['id']] = _unfinishedMoney(text),
              ),
            ],
          ]),
        _Field(
          'Основание подтверждения',
          (v) => reason = v,
          initial: reason,
          help: 'Укажите документ и реквизиты, по которым сверили платёж.',
          max: 500,
        ),
        if (!validAmounts)
          const _Cue(
            'Сравните суммы с остатками по каждой строке. Итог появится, когда суммы сойдутся.',
            warning: true,
          )
        else
          _Section(
            'После подтверждения',
            [
              if (fee != 0 && !restoreFee)
                Text(
                  link
                      ? 'В журнал добавится только комиссия.'
                      : 'Поступление и комиссия появятся в журнале отдельными записями.',
                ),
              _Fact(link ? 'Будет связано' : 'Движение', formatMoney(gross)),
              if (fee != 0)
                _Fact(
                  restoreFee ? 'Уже учтённая комиссия' : 'Комиссия',
                  formatMoney(-fee),
                ),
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
            ],
            icon: Icons.receipt_long_outlined,
            tint: Theme.of(context).colorScheme.primary,
          ),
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
      effect: amount != null && amount! > 0 && amount! <= delta.abs()
          ? 'Счёт ${change > 0 ? '+' : ''}${formatMoney(change)}'
          : null,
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
        if (amount != null && amount! > 0 && amount! <= delta.abs())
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
