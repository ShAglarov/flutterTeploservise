part of 'screens.dart';

bool _hasSplit(_Json row) =>
    row['details']['split'] != null ||
    row['details']['parent_id'] != null ||
    row['details']['split_cancelled'] == true;

Map<int, String> _splitAccounts(List<_Json> accounts, String today) => {
  for (final account in accounts)
    if (account['active'] == true &&
        account['opening_date'] != null &&
        account['opening_date'].compareTo(today) <= 0 &&
        (account['kind'] == null ||
            const {'bank', 'special'}.contains(account['kind'])))
      account['id'] as int: account['name'] as String,
};

class _Share {
  _Share([this.accountId]);
  int? accountId;
  int? amount;
  String? amountText;
  int edits = 0;
}

class _Split extends StatefulWidget {
  const _Split({required this.api, required this.row, required this.accounts});
  final FinanceApi api;
  final _Json row;
  final Map<int, String> accounts;

  @override
  State<_Split> createState() => _SplitState();
}

class _SplitState extends State<_Split> {
  late final parts = [_Share(widget.row['account_id']), _Share()];
  String reason = '';
  int get total => widget.row['remaining_cents'];
  int get left => total - parts.fold<int>(0, (sum, p) => sum + (p.amount ?? 0));

  _Json _capture() => {
    'candidate_id': widget.row['id'],
    'revision': widget.row['revision'],
    'account_id': widget.row['account_id'],
    'remaining_cents': total,
    'reason': reason,
    'parts': [
      for (final p in parts)
        <String, dynamic>{
          'account_id': p.accountId,
          'amount_cents': p.amount,
          if (p.amountText != null) 'amount_text': p.amountText,
        },
    ],
  };

  void _restore(_Json data) {
    final original = widget.row['account_id'];
    if (data['candidate_id'] != widget.row['id'] ||
        data['revision'] != widget.row['revision'] ||
        !data.containsKey('account_id') ||
        data['account_id'] != original ||
        data['remaining_cents'] != total) {
      throw const FormatException(
        'Квитанция изменилась. Проверьте счёт и остаток.',
      );
    }
    final saved = data['parts'];
    if (saved is! List ||
        saved.length < 2 ||
        saved.length > 20 ||
        saved.length > widget.accounts.length ||
        saved.length > total) {
      throw const FormatException('Проверьте число частей в черновике.');
    }
    final used = <int>{};
    final restored = <_Share>[];
    for (final item in saved) {
      if (item is! _Json || !item.containsKey('account_id')) {
        throw const FormatException('В черновике отсутствуют реквизиты части.');
      }
      final id = item['account_id'];
      if (restored.isEmpty && original != null && id != original ||
          id != null &&
              (id is! int ||
                  !widget.accounts.containsKey(id) ||
                  !used.add(id))) {
        throw const FormatException(
          'Проверьте доступность и выбор счетов в черновике.',
        );
      }
      restored.add(
        _Share(id)
          ..amount = _draftAmount(item)
          ..amountText = _draftInput(item),
      );
    }
    final savedReason = _draftText(data, 'reason', 500);
    setState(() {
      parts
        ..clear()
        ..addAll(restored);
      reason = savedReason;
    });
  }

  String? _validate() {
    if (parts.map((p) => p.accountId).toSet().length != parts.length) {
      return 'Для каждой части нужен отдельный счёт';
    }
    if (left != 0) return 'Сумма частей должна точно совпадать с остатком';
    return null;
  }

  Future<bool> _save() async {
    await widget.api.post('/bank/${widget.row['id']}/split', {
      'revision': widget.row['revision'],
      'reason': reason,
      'parts': [
        for (final part in parts)
          {'account_id': part.accountId, 'amount_cents': part.amount},
      ],
    });
    return true;
  }

  Widget _part(int index) {
    final p = parts[index];
    final locked = index == 0 && widget.row['account_id'] != null;
    final options = {
      for (final account in widget.accounts.entries)
        if (!parts.any((other) => other != p && other.accountId == account.key))
          account.key: account.value,
    };
    final remainder = left + (p.amount ?? 0);
    return KeyedSubtree(
      key: ObjectKey(p),
      child: _Section('Часть ${index + 1}', [
        if (locked)
          _Fact('Счёт по документу', options[p.accountId]!)
        else
          _Choice<int>(
            'Счёт части ${index + 1}',
            options,
            p.accountId,
            (id) => setState(() => p.accountId = id),
          ),
        _Money(
          'Сумма части ${index + 1}',
          (v) => setState(() => p.amount = v),
          initial: p.amount,
          initialText: p.amountText,
          onRawChanged: (text) => p.amountText = _unfinishedMoney(text),
          key: ValueKey(p.edits),
        ),
        if ((parts.length > 2 && !locked) ||
            (p == parts.last && remainder > 0 && left != 0))
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (p == parts.last && remainder > 0 && left != 0)
                TextButton(
                  onPressed: () => setState(() {
                    p.amount = remainder;
                    p.amountText = null;
                    p.edits++;
                  }),
                  child: _Label(
                    Icons.add_circle_outline_rounded,
                    'Внести остаток ${formatMoney(remainder)}',
                  ),
                ),
              if (parts.length > 2 && !locked)
                TextButton(
                  onPressed: () => setState(() => parts.remove(p)),
                  child: const _Label(
                    Icons.remove_circle_outline,
                    'Убрать часть',
                  ),
                ),
            ],
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => _Editor<bool>(
    title: 'Разделить по счетам',
    action: 'Подтвердить разделение',
    effect: left == 0
        ? 'Суммы сходятся · без зачисления'
        : '${left > 0 ? 'Осталось распределить' : 'Превышение'} · ${formatMoney(left.abs())}',
    validate: _validate,
    submit: _save,
    draft: _BankDraft(
      key: 'ui/bank/split/${widget.row['id']}',
      capture: _capture,
      restore: _restore,
    ),
    children: [
      _Section('Квитанция № ${widget.row['id']}', [
        _Fact('К распределению', formatMoney(total)),
        const Text(
          'Выберите отдельный счёт УК для каждой части. Остатки счетов не изменятся. Подтвердите каждое зачисление отдельно по банку.',
        ),
        const _Cue(
          'После первого подтверждения отменить разделение будет нельзя.',
          warning: true,
        ),
      ], icon: Icons.call_split_rounded),
      for (var i = 0; i < parts.length; i++) _part(i),
      if (parts.length < 20 &&
          parts.length < widget.accounts.length &&
          parts.length < total)
        OutlinedButton.icon(
          onPressed: () => setState(() => parts.add(_Share())),
          icon: const Icon(Icons.add),
          label: const Text('Добавить счёт'),
        ),
      _Fact(
        left < 0 ? 'Превышение' : 'Осталось распределить',
        formatMoney(left.abs()),
      ),
      _Field(
        'Основание разделения',
        (v) => reason = v,
        help: 'Укажите, по каким реквизитам определили доли каждого счёта.',
        initial: reason,
        max: 500,
      ),
    ],
  );
}

String _decisionTime(String raw) {
  final iso = DateTime.parse(raw).toUtc().toIso8601String();
  return '${_date(iso)}, ${iso.substring(11, 16)} UTC';
}

class _SplitEvidence extends StatelessWidget {
  const _SplitEvidence({
    required this.row,
    required this.accounts,
    required this.open,
  });
  final _Json row;
  final List<_Json> accounts;
  final ValueChanged<int> open;

  List<Widget> _author(_Json event) => [
    Text('${_decisionTime(event['at'])} · сотрудник № ${event['actor_id']}'),
    Text(event['reason']),
  ];

  List<Widget> _accounts(_Json split) => [
    ..._author(split),
    for (final part in _rows(split['parts'])) ...[
      const Divider(),
      _Fact(
        _accountName(accounts, part['account_id']),
        formatMoney(part['amount_cents']),
      ),
      if (part['candidate_id'] == row['id'])
        Text('Текущая строка № ${row['id']}')
      else
        TextButton(
          onPressed: () => open(part['candidate_id']),
          child: _Label(
            Icons.arrow_forward_rounded,
            'Открыть часть № ${part['candidate_id']}',
          ),
        ),
    ],
  ];

  List<Widget> _external(List<_Json> parts) => [
    _Fact(
      'Вне счёта УК',
      formatMoney(
        parts.fold<int>(0, (sum, p) => sum + (p['amount_cents'] as int)),
      ),
    ),
    for (final part in parts) ...[
      const Divider(),
      _Fact(part['recipient'], formatMoney(part['amount_cents'])),
      Text(part['reason']),
      Text(
        '${_decisionTime(part['excluded_at'])} · сотрудник № ${part['excluded_by']}',
      ),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final d = row['details'] as _Json;
    final outside = _rows(d['external_parts']);
    final history = _rows(d['split_history']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (outside.isNotEmpty)
          _Section('Платежи другим получателям', [
            ..._external(outside),
            _Fact('Осталось сверить', formatMoney(row['remaining_cents'])),
          ]),
        if (d['split'] != null)
          _Section(
            'Части по счетам УК',
            _accounts(d['split']),
            icon: Icons.call_split_rounded,
          ),
        if (d['parent_id'] != null)
          _Section(
            d['split_cancelled'] == true
                ? 'Разделение отменено'
                : 'Часть квитанции',
            [
              if (d['split_undo'] != null)
                ..._author(d['split_undo'])
              else if (d['split_decision'] != null)
                ..._author(d['split_decision']),
              TextButton(
                onPressed: () => open(d['parent_id']),
                child: Text('Исходная строка № ${d['parent_id']}'),
              ),
            ],
          ),
        if (history.isNotEmpty)
          ExpansionTile(
            title: Text('История отмен (${history.length})'),
            children: [
              for (final item in history.reversed)
                _Section('Отмена разделения', [
                  ..._author(item),
                  if (item['split'] != null) ...[
                    const Text('Прежнее распределение по счетам'),
                    ..._accounts(item['split']),
                  ],
                  if (_rows(item['external_parts']).isNotEmpty)
                    ..._external(_rows(item['external_parts'])),
                ]),
            ],
          ),
      ],
    );
  }
}
