part of 'forms.dart';

const _cashBalancePath = '/journal/transfers/cash-balance';

bool _mayTransferCash(PermissionSnapshot access) =>
    access.hasPermission('finance.read') &&
    access.hasPermission('finance.post');

bool _cashDrawer(_Row row) =>
    row['kind'] == 'cash' &&
    row['active'] == true &&
    row['opening_date'] != null &&
    row['balance_private'] != true &&
    row['balance_cents'] is int &&
    row['details']?['system'] != true;

class _CashTransferButton extends StatelessWidget {
  const _CashTransferButton(this.api, this.open);
  final FinanceApi api;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final sync = financeSyncFor(api);
    Widget button() => OutlinedButton(
      onPressed: financeIsOffline(api)
          ? null
          : () {
              if (!financeIsOffline(api)) open();
            },
      child: const JournalLabel(
        Icons.swap_horiz_rounded,
        'Передать весь остаток',
      ),
    );
    return sync == null
        ? button()
        : ListenableBuilder(listenable: sync, builder: (_, _) => button());
  }
}

class _CashBalance extends ConsumerStatefulWidget {
  const _CashBalance(this.source);
  final int source;
  @override
  ConsumerState<_CashBalance> createState() => _CashBalanceState();
}

class _CashBalanceState extends _EditState<_CashBalance> {
  Map<int, _Row> _cash = {};
  Map<int, String> _staff = {};
  int? _destination;
  int? _sender;
  int? _recipient;

  @override
  bool get _onlineOnly => true;
  @override
  String get title => 'Передача остатка';
  @override
  String get confirmLabel => 'Подтвердить передачу';
  @override
  bool permitted(PermissionSnapshot access) => _mayTransferCash(access);
  @override
  Iterable<String> get readKeys => const [_cashBalancePath];

  _Row? get _from => _cash[widget.source];
  _Row? get _to => _cash[_destination];

  String _label(_Row row) {
    final register = row['cash_register'] as String?;
    return [
      row['name'],
      if (register != null && register.isNotEmpty) register,
    ].join(' · ');
  }

  Map<int, String> get _targets => {
    for (final item in _cash.entries)
      if (item.key != widget.source) item.key: _label(item.value),
  };

  int? _assigned(_Row? row) {
    final active = (row?['assignee_ids'] as List? ?? const [])
        .cast<int>()
        .where(_staff.containsKey);
    return active.length == 1 ? active.first : null;
  }

  @override
  Future<void> load() => _fetch(initial: true);

  @override
  Future<void> refreshLive() => _fetch(initial: false);

  Future<void> _fetch({required bool initial}) async {
    final data = await api.getFresh(_cashBalancePath);
    if (!sessionActive) return;
    final accounts = _rows(data['accounts']);
    final staff = _names(_rows(data['staff']));
    today = DateTime.parse(data['today']);
    _cash = {for (final row in accounts) row['id'] as int: row};
    _staff = staff;
    if (initial) {
      final targets = _targets;
      _destination = targets.length == 1 ? targets.keys.first : null;
      _sender = _assigned(_from);
      _recipient = _assigned(_to);
    } else {
      if (_to == null) {
        _destination = null;
        _recipient = null;
      }
      if (!_staff.containsKey(_sender)) _sender = null;
      if (!_staff.containsKey(_recipient)) _recipient = null;
    }
  }

  String? get _issue {
    final source = _from;
    final target = _to;
    if (source == null || _targets.isEmpty) {
      return 'Нужны две действующие кассы с подтверждёнными остатками.';
    }
    if (_refreshError != null) return 'Обновите остатки перед передачей.';
    if (source['issue'] != null) return '${source['name']}. ${source['issue']}';
    if (source['balance_cents'] == 0) return 'В кассе уже нет наличных.';
    if (source['balance_cents'] != source['available_cents']) {
      return 'Сначала снимите ограничения и резервы в передающей кассе.';
    }
    if (target != null && target['issue'] != null) {
      return '${target['name']}. ${target['issue']}';
    }
    return null;
  }

  @override
  bool get _allowed => _issue == null;

  // A fresh snapshot may invalidate the preview. Never update a confirmed
  // amount or destination in place while the employee is reviewing it.
  @override
  String? get reviewIssue {
    final intent = _pending;
    if (intent == null || _unknown) return null;
    if (_issue != null) return _issue;
    if (_to != null && _sender != null && _recipient != null) {
      final current = prepare();
      if (current.data.entries.every((e) => intent.data[e.key] == e.value) &&
          listEquals(current.summary, intent.summary)) {
        return null;
      }
    }
    return 'Данные изменились. Нажмите «Изменить» и заново проверьте передачу.';
  }

  @override
  List<Widget> inputs() {
    final source = _from;
    final target = _to;
    final issue = _issue;
    final amount = source?['balance_cents'] as int? ?? 0;
    return [
      if (source != null)
        JournalHeading(
          Icons.point_of_sale_rounded,
          _label(source),
          hint: 'Остаток на ${_day(_iso(today))} · ${formatMoney(amount)}',
        ),
      if (_targets.isNotEmpty)
        choice<int>(
          'Куда передать',
          _destination,
          _targets,
          (id) => setState(() {
            _destination = id;
            _recipient = _assigned(_to);
          }),
        ),
      if (issue != null)
        JournalNote(issue, warning: true, icon: Icons.warning_amber_rounded)
      else ...[
        if (target != null) ...[
          Text(_projection(source!, 0)),
          Text(_projection(target, (target['balance_cents'] as int) + amount)),
        ],
        const JournalNote(
          'Пересчитайте наличные и закройте обе смены. Перевод сохранит историю обеих касс. В передающей кассе следующую смену можно начать с нуля.',
          icon: Icons.swap_horiz_rounded,
        ),
        choice<int>(
          'Кто передал',
          _sender,
          _staff,
          (id) => setState(() => _sender = id),
        ),
        choice<int>(
          'Кто принял',
          _recipient,
          _staff,
          (id) => setState(() => _recipient = id),
        ),
        field('document', 'Документ передачи'),
      ],
      TextButton.icon(
        onPressed: _refreshing || financeIsOffline(api) ? null : _onChanged,
        icon: const Icon(Icons.refresh_rounded),
        label: const Text('Обновить остатки'),
      ),
    ];
  }

  String _projection(_Row row, int after) =>
      '${_label(row)} · ${formatMoney(row['balance_cents'])} → ${formatMoney(after)}';

  @override
  _Intent prepare() {
    final issue = _issue;
    if (issue != null) throw FormatException(issue);
    final source = _from!;
    final target = _to!;
    final amount = source['balance_cents'] as int;
    final before = target['balance_cents'] as int;
    return _Intent(
      _cashBalancePath,
      {
        'occurred_on': _iso(today),
        'source_id': source['id'],
        'destination_id': target['id'],
        'source_name': source['name'],
        'destination_name': target['name'],
        'source_version': source['version'],
        'destination_version': target['version'],
        'source_last_entry_id': source['last_entry_id'],
        'destination_last_entry_id': target['last_entry_id'],
        'amount_cents': amount,
        'destination_balance_cents': before,
        'sender_id': _sender,
        'recipient_id': _recipient,
        'document': value('document'),
      },
      [
        'Передать весь остаток · ${formatMoney(amount)}',
        'Из кассы · ${_projection(source, 0)}',
        'В кассу · ${_projection(target, before + amount)}',
        'Передал · ${_staff[_sender]}',
        'Принял · ${_staff[_recipient]}',
        '${_day(_iso(today))} · ${value('document')}',
        'Подтвердите, только если деньги уже переданы. Общая сумма в кассах не изменится.',
      ],
    );
  }

  @override
  int result(_Row response) {
    if ((response['transfer_id'] as int) <= 0) throw const FormatException();
    return response['entry_id'] as int;
  }
}
