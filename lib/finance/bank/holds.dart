part of 'screens.dart';

const _unallocated = 'До выяснения';
const _directions = {'uk': 'УК', 'rso': 'РСО', 'common': 'Общее'};
const _holdActions = {
  'reserve': 'Зарезервировано',
  'allocate': 'Распределено',
  'release': 'Снят резерв',
  'reverse': 'Обратная операция',
  'restore': 'Резерв восстановлен',
  'fee': 'Удержана комиссия',
};

bool _reservedCategory(String category) =>
    category.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim() ==
    _unallocated.toLowerCase();

class _Hold extends StatelessWidget {
  const _Hold({
    required this.hold,
    required this.account,
    required this.candidateId,
    required this.session,
    required this.onOpen,
    required this.onEntry,
  });
  final _Json hold;
  final _Json? account;
  final int candidateId;
  final _Session session;
  final ValueChanged<Widget> onOpen;
  final ValueChanged<int> onEntry;

  void _edit(bool release) => onOpen(
    _Allocate(
      api: session.api,
      candidateId: candidateId,
      account: account,
      hold: hold,
      release: release,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cents = hold['amount_cents'] as int;
    final id = hold['entry_id'] as int;
    final history = _rows(hold['history']);
    final canEdit =
        cents > 0 &&
        session.reconcile &&
        session.post &&
        account?['active'] != false;
    return _Section(
      '$_unallocated · движение № $id',
      [
        _Fact('Осталось в резерве', formatMoney(cents)),
        if (cents > 0)
          const Text(
            'Эти деньги входят в остаток счёта. Потратить их можно только после распределения или снятия резерва.',
          ),
        if (account?['available_cents'] is int)
          _Fact(
            'Доступно к расходованию',
            formatMoney(account!['available_cents']),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (canEdit) ...[
              FilledButton.tonal(
                onPressed: () => _edit(false),
                child: const _Label(
                  Icons.account_tree_outlined,
                  'Распределить',
                ),
              ),
              OutlinedButton(
                onPressed: () => _edit(true),
                child: const _Label(Icons.lock_open_rounded, 'Снять резерв'),
              ),
            ],
            if (session.read)
              TextButton(
                onPressed: () => onEntry(id),
                child: const _Label(
                  Icons.menu_book_rounded,
                  'Открыть в журнале',
                ),
              ),
          ],
        ),
        if (history.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('История резерва (${history.length})'),
            children: [
              for (final item in history.reversed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 4,
                    children: [
                      _Fact(
                        _holdActions[item['action']] ?? 'Изменение',
                        formatMoney(item['amount_cents']),
                      ),
                      Text(
                        '${_date(item['on'])} · сотрудник № ${item['actor_id']}',
                      ),
                      if (_present(item['category']))
                        _Fact('Статья', item['category']),
                      if (_directions.containsKey(item['direction']))
                        _Fact('Направление', _directions[item['direction']]!),
                      if (_present(item['account_number']))
                        _Fact(
                          'Лицевой счёт',
                          item['account_number'].toString(),
                        ),
                      if (_present(item['reason'])) Text(item['reason']),
                      _Fact(
                        'После операции в резерве',
                        formatMoney(item['remaining_cents']),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
      icon: cents > 0 ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
      tint: cents > 0 ? AppTheme.orange(context) : null,
    );
  }
}

class _Allocate extends StatefulWidget {
  const _Allocate({
    required this.api,
    required this.candidateId,
    required this.account,
    required this.hold,
    required this.release,
  });
  final FinanceApi api;
  final int candidateId;
  final _Json? account;
  final _Json hold;
  final bool release;
  @override
  State<_Allocate> createState() => _AllocateState();
}

class _AllocateState extends State<_Allocate> {
  int get limit => widget.hold['amount_cents'];
  late int? amount = limit;
  late String amountText = _input(limit);
  String? direction;
  String reason = '', category = '', personal = '';

  _BankDraft get _draft => _BankDraft(
    key: 'ui/bank/allocate/${widget.candidateId}/${widget.hold['entry_id']}',
    capture: () => <String, dynamic>{
      'revision': widget.hold['revision'],
      'amount_cents': limit,
      'amount': amountText,
      'direction': direction,
      'category': category,
      'account_number': personal,
      'reason': reason,
    },
    restore: (data) {
      if (data['revision'] is! String ||
          data['revision'] != widget.hold['revision'] ||
          data['amount_cents'] is! int ||
          data['amount_cents'] != limit) {
        throw const FormatException(
          'Резерв изменился. Проверьте сумму и заполните распределение заново.',
        );
      }
      final savedDirection = data['direction'];
      if (!data.containsKey('direction') ||
          savedDirection != null && !_directions.containsKey(savedDirection)) {
        throw const FormatException('Проверьте направление в черновике.');
      }
      final savedAmount = _draftMoneyText(data, 'amount');
      final savedCategory = _draftText(data, 'category', 200);
      final savedPersonal = _draftText(data, 'account_number', 100);
      final savedReason = _draftText(data, 'reason', 500);
      setState(() {
        amountText = savedAmount;
        amount = parseMoney(savedAmount);
        direction = savedDirection;
        category = savedCategory;
        personal = savedPersonal;
        reason = savedReason;
      });
    },
  );

  Future<bool> _save() async {
    await widget.api.post('/bank/${widget.candidateId}/allocate', {
      'action': widget.release ? 'release' : 'allocate',
      'entry_id': widget.hold['entry_id'],
      // Резерв изменяется и после разделения пары. Его версия независима от строки.
      'revision': widget.hold['revision'],
      'amount_cents': amount,
      'reason': reason.trim(),
      if (!widget.release) ...{
        'category': category.trim(),
        'direction': direction,
        if (personal.trim().isNotEmpty) 'account_number': personal.trim(),
      },
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final available = widget.account?['available_cents'];
    return _Editor<bool>(
      title: widget.release ? 'Снятие резерва' : 'Распределение поступления',
      action: widget.release
          ? 'Подтвердить снятие'
          : 'Подтвердить распределение',
      effect: amount != null && amount! > 0 && amount! <= limit
          ? 'Станет доступно ещё ${formatMoney(amount!)}'
          : null,
      draft: widget.release ? null : _draft,
      submit: _save,
      validate: () {
        if (amount! > limit) return 'Сумма превышает остаток резерва';
        if (!widget.release && _reservedCategory(category)) {
          return 'Выберите уточнённую статью поступления';
        }
        return null;
      },
      children: [
        _Section('Движение № ${widget.hold['entry_id']}', [
          if (widget.account != null) Text(widget.account!['name']),
          _Fact('В резерве', formatMoney(limit)),
          Text(
            widget.release
                ? 'Деньги станут доступны без назначения статьи. Поясните, почему ограничение можно снять.'
                : 'Уточните, за что поступили деньги. Можно распределить часть суммы, а остаток оставить до выяснения.',
          ),
          const _Cue(
            'Остаток по журналу не изменится. Решение запишется сегодняшним числом по времени организации.',
          ),
        ]),
        _Money(
          widget.release ? 'Сумма снятия' : 'Сумма к распределению',
          (v) => setState(() => amount = v),
          initialText: amountText,
          onRawChanged: (v) => amountText = v,
        ),
        if (!widget.release) ...[
          _Field(
            'Уточнённая статья',
            (v) => category = v,
            help: 'Укажите услугу, за которую поступили деньги.',
            initial: category,
            trim: false,
            max: 200,
          ),
          _Choice<String>(
            'Направление',
            _directions,
            direction,
            (v) => direction = v,
          ),
          _Field(
            'Лицевой счёт, если указан',
            (v) => personal = v,
            initial: personal,
            trim: false,
            optional: true,
            max: 100,
          ),
        ],
        _Field(
          'Основание решения',
          (v) => reason = v,
          help: 'Например, реквизиты письма об уточнении платежа.',
          initial: reason,
          trim: false,
          max: 500,
        ),
        if (amount != null && amount! > 0 && amount! <= limit)
          _Section('После подтверждения', [
            _Fact('Останется в резерве', formatMoney(limit - amount!)),
            if (available is int)
              _Fact(
                'Доступно к расходованию',
                formatMoney(available + amount!),
              ),
          ]),
      ],
    );
  }
}

bool _canSplit(_Json row) =>
    !_qrPayment(row) &&
    (row['source'] == 'xls' || row['source'] == 'cashier') &&
    !_hasSplit(row) &&
    row['status'] == 'pending' &&
    row['remaining_cents'] > 0 &&
    !_present(row['details']['recipient']) &&
    row['details']['missing_version_id'] == null;

class _Exclude extends StatefulWidget {
  const _Exclude({required this.api, required this.row});
  final FinanceApi api;
  final _Json row;
  @override
  State<_Exclude> createState() => _ExcludeState();
}

class _ExcludeState extends State<_Exclude> {
  int get remaining => widget.row['remaining_cents'];
  bool get split => _canSplit(widget.row);
  bool get fixedRecipient => _present(widget.row['details']['recipient']);
  late int? amount = remaining;
  late String amountText = _input(remaining);
  bool get sendAmount =>
      split &&
      (amount != remaining ||
          widget.row['entry_id'] != null ||
          _rows(widget.row['details']['external_parts']).isNotEmpty);
  late String recipient =
      widget.row['details']['recipient']?.toString().trim() ?? '';
  String reason = '';

  _BankDraft get _draft => _BankDraft(
    key: 'ui/bank/exclude/${widget.row['id']}',
    capture: () => <String, dynamic>{
      'revision': widget.row['revision'],
      'remaining_cents': remaining,
      if (split) 'amount': amountText,
      if (!fixedRecipient) 'recipient': recipient,
      'reason': reason,
    },
    restore: (data) {
      if (data['revision'] is! String ||
          data['revision'] != widget.row['revision'] ||
          data['remaining_cents'] is! int ||
          data['remaining_cents'] != remaining ||
          data.containsKey('amount') != split ||
          data.containsKey('recipient') == fixedRecipient) {
        throw const FormatException(
          'Условия исключения изменились. Проверьте получателя и остаток.',
        );
      }
      final savedAmount = split ? _draftMoneyText(data, 'amount') : null;
      final savedRecipient = fixedRecipient
          ? null
          : _draftText(data, 'recipient', 255);
      final savedReason = _draftText(data, 'reason', 500);
      setState(() {
        if (savedAmount != null) {
          amountText = savedAmount;
          amount = parseMoney(savedAmount);
        }
        if (savedRecipient != null) recipient = savedRecipient;
        reason = savedReason;
      });
    },
  );

  @override
  Widget build(BuildContext context) => _Editor<bool>(
    title: 'Платёж другому получателю',
    action: 'Подтвердить исключение',
    effect: split && amount != null && amount! > 0 && amount! <= remaining
        ? 'Исключить ${formatMoney(amount!)} без зачисления'
        : 'Без зачисления на счёт УК',
    draft: _draft,
    validate: () => split && amount! > remaining
        ? 'Сумма превышает несверенный остаток'
        : null,
    submit: () async {
      await widget.api.post('/bank/${widget.row['id']}/exclude', {
        'revision': widget.row['revision'],
        if (recipient.trim().length <= 255) 'recipient': recipient.trim(),
        if (sendAmount) 'amount_cents': amount,
        'reason': reason.trim(),
      });
      return true;
    },
    children: [
      _Section('Строка № ${widget.row['id']}', [
        _Fact('Сумма', formatMoney(widget.row['amount_cents'])),
        if (split) _Fact('Осталось сверить', formatMoney(remaining)),
        Text(
          split
              ? 'Укажите, сколько поступило напрямую другой организации. Исключите только её часть платежа. Остаток УК не изменится.'
              : 'Подтвердите, что платёж поступил напрямую другой организации. Оплата сохранится в расчётах жильца. Остаток УК не изменится.',
        ),
      ]),
      if (split) ...[
        _Money(
          'Сумма другому получателю',
          (v) => setState(() => amount = v),
          help: 'Если часть поступила в УК, уменьшите сумму исключения.',
          initialText: amountText,
          onRawChanged: (v) => amountText = v,
        ),
        if (amount != null && amount! > 0 && amount! <= remaining)
          _Fact('Останется сверить', formatMoney(remaining - amount!)),
      ],
      if (fixedRecipient)
        _Fact('Получатель по документу', recipient)
      else
        _Field(
          'Фактический получатель',
          (v) => recipient = v,
          initial: recipient,
          trim: false,
          max: 255,
        ),
      _Field(
        'Основание исключения',
        (v) => reason = v,
        help: 'Укажите документ, по которому проверили получателя.',
        initial: reason,
        trim: false,
        max: 500,
      ),
    ],
  );
}
