part of 'screens.dart';

const _methods = {
  'direct': 'Прямая оплата из кассы',
  'link': 'Связать с готовой оплатой',
  'advance': 'Под отчёт',
  'personal': 'Личные средства с возмещением',
  'deferred': 'Отсрочка поставщика',
  'external': 'Платит другой заказчик',
};
const _explain = {
  'return': 'Вернуть на доработку',
  'reject': 'Отказать',
  'revoke': 'Отозвать поручение',
  'cancel': 'Отменить заявку',
  'revise': 'Запросить новое согласование',
  'control': 'Передать на отдельный контроль',
  'exchange': 'Оформить обмен без доплаты',
  'report': 'Сообщить об ошибке',
  'resolve': 'Закрыть замечание',
  'delegate': 'Передать другому согласующему',
};
const _actionLabels = {
  ..._explain,
  'submit': 'Отправить на согласование',
  'approve': 'Согласовать и поручить',
  'join': 'Присоединиться к заявке',
  'issue': 'Выдать под отчёт',
  'change': 'Принять остаток подотчёта',
  'settle': 'Подтвердить оплату',
  'refund_request': 'Оформить ожидаемый возврат',
  'refund': 'Подтвердить поступление возврата',
  'match': 'Связать с каталогом',
  'buy': 'Подтверждение покупки',
};
const _receipts = {'issue', 'change', 'settle', 'refund', 'buy'};

const _reasonHints = {
  'submit': 'Уточните, чем эта потребность отличается от найденной заявки.',
  'return': 'Укажите, какие цены, позиции или приложения нужно исправить.',
  'reject': 'Объясните, почему закупку нельзя согласовать.',
  'cancel': 'Объясните, почему закупка больше не нужна.',
  'revoke': 'Укажите, почему нужно остановить исполнение поручения.',
  'revise': 'Что изменилось и какую сумму нужно согласовать заново?',
  'control':
      'Что должен проверить бухгалтер и какие документы ему понадобятся?',
  'exchange': 'Укажите, что заменили и как подтвердили обмен без доплаты.',
  'report': 'Опишите расхождение и укажите документ, с которым сверяли данные.',
  'resolve': 'Укажите, что проверено и как устранено расхождение.',
  'delegate': 'Укажите причину передачи заявления другому согласующему.',
  'refund_request': 'За что поставщик должен вернуть деньги?',
  'refund': 'Укажите основание возврата и за какие позиции пришли деньги.',
};

const _shortage = 'Недостаточно свободных средств. Обратитесь к бухгалтеру';
const _controlled = 'Закупка уже передана на отдельный контроль.';
final _shortageWithAmount = RegExp(
  r'^На выбранном счёте не хватает \d[\d \u00A0\u202F]*(?:,\d{2})?\s*₽\. Обратитесь к бухгалтеру\.?$',
);

List<Widget> _cashSummary(_Json cash) => [
  if (cash['confirmed'] == true) const Text('Проверка наличных подтверждена'),
  Text('Происхождение наличных · ${cash['origin']}'),
  Text('Разрешённая цель · ${cash['purpose']}'),
  if ((cash['contract'] ?? '') != '') ...[
    Text('Договор · ${cash['contract']} · ${cash['supplier']}'),
    Text(
      cash['limit_cents'] == null
          ? 'Лимит по договору не указан'
          : 'Лимит по договору · ${formatMoney(cash['limit_cents'])}',
    ),
    Text('Оплачено вне приложения · ${formatMoney(cash['prior_cents'] ?? 0)}'),
  ] else
    const Text('Без договора'),
];

class _Operation extends StatefulWidget {
  const _Operation(
    this.session,
    this.purchase,
    this.action, {
    this.other,
    this.index,
    this.product,
  });
  final _Session session;
  final _Json purchase;
  final String action;
  final _Json? other;
  final int? index;
  final _Json? product;

  @override
  State<_Operation> createState() => _OperationState();
}

class _OperationState extends State<_Operation>
    with FinanceLiveState<_Operation> {
  FinanceApi get api => widget.session.api;
  _Json get p => widget.purchase;
  String get op => widget.action;
  String get path => '/purchases/${p['id']}';
  String get today => p['today'] ?? widget.session.today;
  late Future<void> _loaded = _load();
  List<_Json> _allAccounts = [];
  Map<int, String> _buyers = {};
  late final _items = _rows(p['items']);
  late final _prices = [for (final row in _items) _rubles(row['price_cents'])];
  late String _amountText = op == 'issue' ? _rubles(p['limit_cents']) : '';
  late String _limit = _rubles(p['total_cents']);
  late String _date = today;
  late String _deadline = '${p['needed_on']}'.compareTo(today) < 0
      ? today
      : p['needed_on'];
  late String _time = p['local_time'] ?? '';
  String get _estimateSupplier =>
      p['supplier'] == 'На выборе' ? '' : p['supplier'] ?? '';
  String get _approvedSupplier => p['decision']?['cash']?['supplier'] ?? '';
  late String _supplier = _approvedSupplier.isEmpty
      ? _estimateSupplier
      : _approvedSupplier;
  String _origin = '';
  String _purpose = '';
  String _contract = '';
  late String _contractSupplier = _estimateSupplier;
  String _cashLimit = '';
  String _prior = '0';
  bool _confirmed = false;
  bool _linkSettlement = false;
  late String? _sourceKind = p['decision']?['account_kind'];
  final _purposes = <int, String>{};
  bool get _bankSettlement =>
      op == 'settle' && const ['bank', 'special'].contains(_sourceKind);
  bool get _cashApproval =>
      op == 'approve' &&
      _account != null &&
      _allAccounts.any((a) => a['id'] == _account && a['kind'] == 'cash');
  late String _reason = op == 'submit' ? p['duplicate_reason'] ?? '' : '';
  late String _method = op == 'approve'
      ? 'direct'
      : p['decision']?['method'] ?? 'direct';
  String _reference = '';
  String _conditions = '';
  int? _buyer, _account, _controlId;
  _Json? _entry;
  String? _notice;
  bool _changed = false;
  late final _budgets = _ApprovalBudgets(p);
  bool get _requiresServer => _receipts.contains(op) || op == 'approve';
  bool get _offline => _requiresServer && financeIsOffline(api);
  late final String _original;

  // Ignore unrelated events and server clock ticks. Compare just the decision,
  // permissions and facts that this form asks the user to confirm.
  String _facts(_Json order) => jsonEncode([
    for (final key in [
      'id',
      'version',
      'revision',
      'status',
      'buyer_id',
      'account_id',
      'limit_cents',
      'deadline',
      'has_act',
      'control_id',
      'entry_id',
      if (op == 'approve') 'budget_options',
      if (op == 'submit') ...['preview_hash', 'recipient_name', 'similar'],
    ])
      order[key],
    (order['actions'] as List?)?.contains(op),
  ]);

  @override
  void initState() {
    super.initState();
    _original = _facts(p);
  }

  Future<void> _onLive() async {
    if (financeSyncFor(api)?.denied == true) return;
    try {
      await _loaded;
    } catch (_) {
      if (mounted && !financeIsOffline(api)) setState(() => _loaded = _load());
      return;
    }
    if (!mounted) return;
    try {
      final current = await widget.session.liveOrder(p['id']);
      if (!mounted) return;
      final changed = _facts(current) != _original;
      String? notice;
      if (changed) {
        notice =
            'Закупка изменилась. Введённые данные остались на экране. Вернитесь в карточку и проверьте новую версию.';
      } else if (op == 'approve' || op == 'refund') {
        final purpose = _purposes[_account];
        await _loadOptions();
        if (!mounted) return;
        if (_account != null &&
            (!_sources.containsKey(_account) ||
                purpose != _purposes[_account])) {
          _confirmed = false;
          _account = null;
          notice = 'Условия оплаты изменились. Выберите источник заново.';
        }
        if (_buyer != null && !_buyers.containsKey(_buyer)) {
          _buyer = null;
          notice =
              'Исполнитель больше недоступен. Выберите другого сотрудника.';
        }
      }
      setState(() {
        _changed = changed;
        _notice = notice;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (_mustHide(api, error)) _changed = true;
        _notice = financeError(error);
      });
    }
  }

  late final _draft = op != 'buy'
      ? null
      : _Draft(
          _draftKey(widget.session, 'buy', p['incident_id'], p),
          p['version'],
          () => {
            'prices': _prices,
            'date': _date,
            'time': _time,
            'supplier': _supplier,
            'reference': _reference,
            'reason': _reason,
          },
        );

  void _edit(VoidCallback change) {
    setState(change);
    _draft?.changed();
  }

  @override
  void dispose() {
    _draft?.dispose();
    super.dispose();
  }

  Future<({_Json order, bool readBalance})> _verify(
    String action, {
    bool forControl = false,
  }) async {
    final access = await _verifyAccess(widget.session, 'purchase.buy');
    if (!mounted) throw const _Validation('Форма закрыта.');
    final order = await _verifyOrder(
      widget.session,
      p,
      action,
      forControl: forControl,
    );
    if (!mounted) throw const _Validation('Форма закрыта.');
    return (
      order: order,
      readBalance:
          widget.session.can('finance.read') &&
          (access['permissions'] as List).contains('finance.read'),
    );
  }

  Future<_Json?> _handoff() async {
    final current = (await _verify('buy', forControl: true)).order;
    if (!mounted) return null;
    if (!(current['actions'] as List).contains('control')) {
      throw const _Validation(
        'Передача недоступна. Проверьте состояние закупки.',
      );
    }
    return _open<_Json>(
      context,
      _Operation(widget.session, current, 'control'),
    );
  }

  Future<_Json> _postBuy(_Json data, _Json order, bool readBalance) async {
    try {
      return await api.post('$path/buy', data) as _Json;
    } on DioException catch (error) {
      if (!mounted || error.response?.statusCode != 409) rethrow;
      final message = financeError(error);
      final numbered = _shortageWithAmount.hasMatch(message);
      if (!numbered && message != _shortage && message != '$_shortage.') {
        // A changed server message cannot grant a handoff or expose a balance.
        if (!readBalance &&
            message.startsWith('На выбранном счёте не хватает')) {
          throw const _FormRefusal(_shortage);
        }
        rethrow;
      }
      final assigned = order['control_id'] != null;
      final canHandoff =
          !assigned && (order['actions'] as List).contains('control');
      throw _FormRefusal(
        numbered && !readBalance ? _shortage : message,
        hint: assigned ? _controlled : null,
        action: canHandoff
            ? (label: 'Передать бухгалтеру', open: _handoff)
            : null,
      );
    }
  }

  Future<_Json> _check() async {
    final session = widget.session;
    if (financeIsOffline(api)) {
      throw const _Validation(
        'Для проверки результата нужна связь с сервером.',
      );
    }
    final current = await api.getFresh(path) as _Json;
    if (financeIsOffline(api)) {
      throw const _Validation('Доступна только сохранённая копия закупки.');
    }
    await _clearAfterDecision(session, current);
    return current;
  }

  Future<void> _load() async {
    if (op == 'buy') {
      final saved = await _draft!.restore(context, () => _verify('buy'));
      if (!mounted || saved == null) return;
      final prices = (saved['prices'] as List).cast<String>();
      if (prices.length != _items.length) {
        throw const _Validation('Изменился состав закупки.');
      }
      _prices.setAll(0, prices);
      _date = saved['date'];
      _time = saved['time'];
      if (_approvedSupplier.isEmpty) _supplier = saved['supplier'];
      _reference = saved['reference'];
      _reason = saved['reason'];
      // Never restore an old link to a ledger entry. Pick it again from current expenses.
      _entry = null;
    }
    await _loadOptions();
  }

  final _options = <String>{};

  Future<dynamic> _readOption(String path) {
    _options.add(path);
    return api.get(path);
  }

  Future<void> _loadOptions() async {
    final lookupKind =
        op == 'settle' && _sourceKind == null && p['account_id'] != null;
    if (op == 'approve' || op == 'refund' || lookupKind) {
      _allAccounts = _rows(await _readOption('/accounts'));
      if (!mounted) return;
      if (lookupKind) {
        _sourceKind = _allAccounts
            .where((a) => a['id'] == p['account_id'])
            .firstOrNull?['kind'];
      }
    }
    if (op == 'approve') {
      _buyers = _staff(
        _rows(await _readOption('/purchases/staff')),
        right: 'can_buy',
      );
      if (!mounted) return;
      final cash = _allAccounts.where((a) => a['kind'] == 'cash');
      _purposes.clear();
      if (cash.isEmpty) return;
      for (final account in cash) {
        final purpose = account['details']?['purpose'];
        if (purpose is String && purpose.trim().isNotEmpty) {
          _purposes[account['id']] = purpose.trim();
        }
      }
      try {
        final purposes = await _readOption('/purchases/cash-purposes');
        if (!mounted || purposes is! List) return;
        for (final row in _rows(purposes)) {
          final purpose = row['purpose'];
          if (purpose is String && purpose.trim().isNotEmpty) {
            _purposes[row['id']] = purpose.trim();
          }
        }
      } on DioException catch (error) {
        // Older servers only include the purpose in a full account listing.
        if (!const [404, 405, 422].contains(error.response?.statusCode)) {
          rethrow;
        }
      }
    }
  }

  Map<int, String> get _sources => _accounts(
    _allAccounts
        .where(
          (a) =>
              op != 'approve' ||
              !const ['direct', 'advance'].contains(_method) ||
              a['kind'] == 'cash',
        )
        .toList(),
  );

  Future<void> _pickTime() async {
    final parts = _time.split(':');
    final time = await showTimePicker(
      context: context,
      useRootNavigator: false,
      initialTime: parts.length == 2
          ? TimeOfDay(
              hour: int.parse(parts.first),
              minute: int.parse(parts.last),
            )
          : TimeOfDay.now(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted || time == null) return;
    _edit(() => _time = '${_two(time.hour)}:${_two(time.minute)}');
  }

  Future<void> _link(int total) async {
    final entry = await _open<_Json>(context, _Expenses(api, path, total));
    if (mounted && entry != null) {
      setState(() {
        _entry = entry;
        if (_bankSettlement) {
          _date = entry['occurred_on'];
          _reference = entry['reference'] ?? '';
        }
      });
    }
  }

  _Json _cashData() {
    if (_origin.trim().isEmpty || _purpose.trim().isEmpty) {
      throw const _Validation(
        'Укажите происхождение наличных и разрешённую цель.',
      );
    }
    final contract = _contract.trim();
    final supplier = contract.isEmpty ? '' : _contractSupplier.trim();
    if (contract.isNotEmpty && supplier.isEmpty) {
      throw const _Validation('Укажите поставщика по договору.');
    }
    final limit = contract.isEmpty || _cashLimit.trim().isEmpty
        ? null
        : _amount(_cashLimit, label: 'подтверждённый лимит по договору');
    final prior = contract.isEmpty ? 0 : parseMoney(_prior);
    if (prior == null || prior < 0 || prior > 1000000000000) {
      throw const _Validation('Проверьте сумму прошлых оплат вне приложения.');
    }
    if (!_confirmed) {
      throw const _Validation(
        'Подтвердите проверку условий расчёта наличными.',
      );
    }
    return {
      'origin': _origin.trim(),
      'purpose': _purpose.trim(),
      'confirmed': true,
      'contract': contract,
      'supplier': supplier,
      'limit_cents': limit,
      'prior_cents': prior,
    };
  }

  Future<_Json> _submit(String action) async {
    if (_changed) {
      throw const _Validation('Откройте актуальную версию закупки.');
    }
    if (_offline) {
      throw const _Validation('Для подтверждения нужна связь с сервером.');
    }
    final data = <String, dynamic>{'version': p['version']};
    if (_explain.containsKey(action) ||
        action == 'refund_request' ||
        action == 'refund') {
      if (_reason.trim().isEmpty) {
        throw const _Validation('Укажите конкретную причину.');
      }
      data['reason'] = _reason.trim();
    }
    if (action == 'control') {
      if (_controlId == null) {
        throw const _Validation('Выберите ответственного за контроль.');
      }
      data['control_id'] = _controlId;
    }
    if (action == 'submit') {
      if (_rows(p['similar']).isNotEmpty && _reason.trim().isEmpty) {
        throw const _Validation('Объясните, почему нужна повторная закупка.');
      }
      data['duplicate_reason'] = _reason.trim();
      if (p['preview_hash'] != null) data['preview_hash'] = p['preview_hash'];
    }
    if (action == 'join') data['other_id'] = widget.other!['id'];
    if (action == 'match') {
      data.addAll({'index': widget.index, 'catalog_id': widget.product!['id']});
    }
    if (action == 'approve') {
      if (_buyer == null) {
        throw const _Validation('Выберите исполнителя с правом покупки.');
      }
      if (_method == 'external' && _conditions.trim().isEmpty) {
        throw const _Validation(
          'Укажите плательщика и основание в условиях поручения.',
        );
      }
      data.addAll({
        'buyer_id': _buyer,
        if (_method != 'external' &&
            _budgets.enabled &&
            _amount(_limit) >= p['total_cents'])
          'budgets': _budgets.payload(_amount(_limit)),
        'limit_cents': _amount(_limit, label: 'лимит'),
        'deadline': _deadline,
        'conditions': _conditions.trim(),
        'method': _method,
      });
    }
    if ((action == 'approve' && _method != 'external') || action == 'refund') {
      if (!_sources.containsKey(_account)) {
        throw const _Validation('Выберите действующую кассу или счёт.');
      }
      data['account_id'] = _account;
      if (_cashApproval) data['cash'] = _cashData();
    }
    if (action == 'issue' || action == 'refund_request') {
      final amount = _amount(_amountText);
      if (action == 'issue' && amount > p['limit_cents']) {
        throw const _Validation('Выдача превышает лимит поручения.');
      }
      if (action == 'refund_request' &&
          amount > p['actual_cents'] - (p['refunded_cents'] ?? 0)) {
        throw const _Validation('Сумма превышает невозвращённый остаток.');
      }
      data['amount_cents'] = amount;
    }
    if (_bankSettlement && _linkSettlement) {
      if (_entry == null) {
        throw const _Validation('Выберите проведённый банковский расход.');
      }
      final number = _entry!['reference'] as String?;
      if (number != null &&
          number.trim().isNotEmpty &&
          _reference.trim() != number.trim()) {
        throw const _Validation(
          'Номер подтверждения должен совпадать с банковским расходом.',
        );
      }
      data['entry_id'] = _entry!['id'];
    }
    if (_receipts.contains(action)) {
      if (_reference.trim().isEmpty) {
        throw _Validation(
          _bankSettlement
              ? 'Укажите номер подтверждения банка.'
              : 'Укажите документ, подтверждающий операцию.',
        );
      }
      data.addAll({'reference': _reference.trim(), 'occurred_on': _date});
    }
    if (action == 'buy') {
      if (_supplier.trim().isEmpty || _time.isEmpty) {
        throw const _Validation('Укажите поставщика и время покупки.');
      }
      if (_method == 'link' && _entry == null) {
        throw const _Validation('Выберите существующий платёж.');
      }
      data.addAll({
        'prices': _prices.map(_amount).toList(),
        'time': _time,
        'supplier': _supplier.trim(),
        if (_method == 'link') 'entry_id': _entry!['id'],
      });
    }
    final session = widget.session;
    final draft = _draft;
    if (draft != null) {
      await draft.flush(force: true);
      if (!mounted) throw const _Validation('Форма закрыта.');
      final verified = await _verify(action);
      if (!mounted) throw const _Validation('Форма закрыта.');
      if (_offline || _changed) {
        throw const _Validation('Проверьте связь и актуальность закупки.');
      }
      final result = action == 'buy'
          ? await _postBuy(data, verified.order, verified.readBalance)
          : await api.post('$path/$action', data) as _Json;
      _confirmedOrder(result, expectedId: p['id']);
      await draft.clear();
      return result;
    }
    final result = _confirmedOrder(
      await api.post('$path/$action', data),
      expectedId: action == 'join' ? null : p['id'],
    );
    if (action == 'submit') {
      // Submitting increments revision. Delete the estimate at its previous key.
      await _clearAfterDecision(session, p, submitted: true);
    } else {
      await _clearAfterDecision(session, result);
    }
    return result;
  }

  Widget _cashForm() => _Section('Проверка наличных', [
    _Field(
      'Происхождение наличных',
      _origin,
      (v) => setState(() {
        _origin = v;
        _confirmed = false;
      }),
      key: ValueKey(('origin', _account)),
      helper: 'Откуда деньги поступили в кассу? Сверьте с кассовым документом.',
    ),
    if (_purposes[_account] case final String approvedPurpose)
      _Hint('Разрешённая цель кассы · $approvedPurpose')
    else
      _Field(
        'Разрешённая цель',
        _purpose,
        (v) => setState(() {
          _purpose = v;
          _confirmed = false;
        }),
        key: ValueKey(('purpose', _account)),
        helper: 'На какие расходы УК разрешила использовать эти деньги?',
        length: 500,
      ),
    _Field(
      'Договор, если есть',
      _contract,
      (v) => setState(() {
        _contract = v;
        _confirmed = false;
      }),
      helper:
          'Укажите номер и дату так же, как в прошлых закупках по этому договору.',
    ),
    if (_contract.trim().isNotEmpty) ...[
      _Field(
        'Поставщик по договору',
        _contractSupplier,
        (v) => setState(() {
          _contractSupplier = v;
          _confirmed = false;
        }),
      ),
      _Field(
        'Лимит по договору',
        _cashLimit,
        (v) => setState(() {
          _cashLimit = v;
          _confirmed = false;
        }),
        money: true,
        optionalMoney: true,
        helper: 'Укажите лимит, если его подтвердила УК.',
      ),
      _Field(
        'Оплачено вне приложения',
        _prior,
        (v) => setState(() {
          _prior = v;
          _confirmed = false;
        }),
        money: true,
        allowZero: true,
        helper:
            'Введите только прошлые оплаты вне Pulse. Остальные платежи по договору учтутся автоматически.',
      ),
    ],
    CheckboxListTile(
      value: _confirmed,
      onChanged: (v) => setState(() => _confirmed = v == true),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: const Text(
        'Подтверждаю проверку источника, цели, прошлых оплат и применимого лимита наличных',
      ),
    ),
  ], icon: Icons.payments_outlined);

  Widget _approval() {
    final smaller = (parseMoney(_limit) ?? 0) < p['total_cents'];
    return _Section('Поручение', [
      if (_buyers.isEmpty)
        const _Hint(
          'Нет сотрудников с правами покупки и доступа к закрытым документам.',
          warning: true,
        ),
      _Choice<int>(
        'Исполнитель',
        _buyer,
        _buyers,
        (v) => setState(() => _buyer = v),
        helper: 'Сотрудник получит поручение и проверит подписанный акт.',
      ),
      _Field(
        'Максимальная сумма',
        _limit,
        (v) => setState(() {
          _limit = v;
          _budgets.clearDecisions();
          _confirmed = false;
        }),
        money: true,
      ),
      if (smaller)
        const _Hint(
          'Лимит ниже сметы. Автору нужно уточнить состав и отправить новую редакцию.',
          warning: true,
        ),
      _Choice<String>(
        'Способ оплаты',
        _method,
        _methods,
        (v) => setState(() {
          _method = v;
          _budgets.clearDecisions();
          _account = null;
          _confirmed = false;
        }),
        helper: switch (_method) {
          'direct' => 'Деньги спишутся при подтверждении покупки.',
          'advance' =>
            'Сначала бухгалтер выдаёт деньги. После покупки нужно вернуть остаток.',
          'personal' =>
            'Сотрудник заплатит сам, затем бухгалтер подтвердит возмещение.',
          'deferred' =>
            'Исполнитель подтвердит получение. Оплату поставщику проведут отдельно.',
          'link' => 'Выберите счёт, по которому уже проведён расход.',
          _ => null,
        },
      ),
      if (_method != 'external') ...[
        if (_sources.isEmpty)
          const _Hint(
            'Нет подходящего источника оплаты. Уточните кассу или счёт у бухгалтера.',
            warning: true,
          ),
        _Choice<int>(
          'Источник оплаты',
          _account,
          _sources,
          (v) => setState(() {
            if (_account != v) {
              _origin = '';
              _purpose = _purposes[v] ?? '';
            }
            _account = v;
            _confirmed = false;
          }),
        ),
      ] else
        const _Hint(
          'Укажите плательщика и основание в условиях. Деньги УК не списываются.',
        ),
      _Date(
        'Крайний срок',
        _deadline,
        (v) => setState(() => _deadline = v),
        first: today,
      ),
      _Field(
        'Условия поручения',
        _conditions,
        (v) => _conditions = v,
        lines: 3,
        helper: 'Например, допустимые аналоги или требования к поставке.',
      ),
    ], icon: Icons.assignment_ind_outlined);
  }

  List<Widget> _purchase(int? total, bool over) => [
    _Section('Фактические цены', [
      Text('Разрешено до ${formatMoney(p['limit_cents'])}'),
      const Text(
        'Сверьте с чеком цену одной единицы каждой позиции. Итог пересчитается автоматически.',
      ),
      for (final (index, line) in _items.indexed) ...[
        Text(
          '${_lineName(line)} · ${_quantity(line['quantity_milli'])} ${line['unit']}',
        ),
        _Field(
          'Цена за единицу',
          _prices[index],
          (v) => _edit(() {
            _prices[index] = v;
            _entry = null;
          }),
          money: true,
        ),
      ],
      if (_method == 'advance')
        _Hint(
          'Под отчётом ${formatMoney(p['advance_cents'])}. Стоимость не должна превышать выданную сумму.',
          warning: total != null && total > p['advance_cents'],
        ),
      if (total == null)
        const _Hint('Проверьте цены и общий итог.', warning: true),
      if (over)
        _Hint(
          'Превышение ${formatMoney(total! - (p['limit_cents'] as int))}. До нового решения списания не будет.',
          warning: true,
        ),
      if (over && !_canRevise)
        const _Hint(
          'Обратитесь к бухгалтеру для возврата подотчётных средств и пересогласования.',
          warning: true,
        ),
      if (!over) ...[
        if (_approvedSupplier.isNotEmpty)
          Text('Поставщик по договору · $_approvedSupplier')
        else
          _Field('Поставщик', _supplier, (v) => _edit(() => _supplier = v)),
        OutlinedButton.icon(
          onPressed: _pickTime,
          icon: const Icon(Icons.schedule),
          label: Text('Время покупки · $_time'),
        ),
        if (_method == 'link') ...[
          const _Hint(
            'Выберите уже проведённый расход. Второго списания не будет.',
          ),
          OutlinedButton(
            onPressed: total == null ? null : () => _link(total),
            child: Text(
              _entry == null
                  ? 'Связать с оплатой'
                  : 'Выбран расход № ${_entry!['id']} · ${_day(_entry!['occurred_on'])}',
            ),
          ),
        ],
        if (_method == 'personal')
          const _Hint(
            'Будет создано требование на возмещение. Оплату проведёт бухгалтер.',
          ),
        if (_method == 'deferred')
          const _Hint(
            'Будет отмечено получение. Оплату поставщику подтвердит бухгалтер.',
          ),
        if (_method == 'external')
          const _Hint('Расход по счетам УК не создаётся.'),
      ],
    ], icon: Icons.shopping_bag_outlined),
  ];

  bool get _canRevise => (p['actions'] as List).contains('revise');

  String _label(String action, int? total) {
    if (action == 'approve' && (parseMoney(_limit) ?? 0) < p['total_cents']) {
      return 'Направить на уточнение сметы';
    }
    if (action == 'buy' && total != null) {
      final label = switch (_method) {
        'link' => 'Связать с оплатой',
        'deferred' || 'external' => 'Подтвердить получение',
        'personal' => 'Запросить возмещение',
        _ => 'Подтвердить расход',
      };
      return '$label ${formatMoney(total)}';
    }
    if (_bankSettlement && _linkSettlement) {
      return 'Связать с банковским расходом';
    }
    if (action == 'settle' && _method == 'personal') {
      return 'Подтвердить возмещение';
    }
    return _actionLabels[action]!;
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(api, _onLive);
    return FutureBuilder<void>(
      future: _loaded,
      builder: (context, snap) {
        if (snap.hasError || snap.connectionState != ConnectionState.done) {
          if (ModalRoute.isCurrentOf(context) == false) {
            return const SizedBox.shrink();
          }
          return Scaffold(
            appBar: AppBar(),
            body: _Loading(
              snap.error,
              () => setState(() => _loaded = _load()),
              api: api,
            ),
          );
        }
        final total = op == 'buy' ? _sum(_items, _prices) : null;
        final requested = op == 'approve' ? parseMoney(_limit) : null;
        final over = total != null && total > p['limit_cents'];
        final action = over ? 'revise' : op;
        final disabled =
            op == 'buy' &&
            (total == null ||
                (over && !_canRevise) ||
                (_method == 'advance' && total > p['advance_cents']));
        return _FormPage(
          _actionLabels[op]!,
          [
            FinanceSyncBar(api: api, keys: [path, ..._options]),
            _Section(
              'Закупка № ${p['id']} · ${p['title']}',
              [
                Text('${p['address']} · ${p['object_name']}'),
                Text('Смета ${formatMoney(p['total_cents'])}'),
                if (p['decision']?['method'] != null)
                  Text(
                    [
                          _methods[_method],
                          p['account_name'] ?? p['decision']['account_name'],
                          p['buyer_name'] ?? p['decision']['buyer_name'],
                        ]
                        .whereType<String>()
                        .where((s) => s.isNotEmpty)
                        .join(' · '),
                  ),
                if (op == 'submit' && p['recipient_name'] != null)
                  Text('Получатель · ${p['recipient_name']}'),
                if (op == 'submit') Text(p['preview'] ?? ''),
                if (op == 'submit')
                  const _Hint(
                    'После отправки решение появится в этой карточке.',
                    icon: Icons.send_outlined,
                  ),
                if (op == 'join')
                  Text(
                    'Существующая заявка № ${widget.other!['id']} · ${widget.other!['title']}',
                  ),
                if (op == 'match')
                  Text(
                    '${_lineName(_items[widget.index!])} → ${_lineName(widget.product!)}',
                  ),
                if (op == 'settle')
                  Text('К оплате ${formatMoney(p['actual_cents'])}'),
                if (op == 'change')
                  Text('Остаток к возврату ${formatMoney(p['advance_cents'])}'),
                if (op == 'refund')
                  Text(
                    'Возвращено поставщиком ${formatMoney(p['pending_refund_cents'])}',
                  ),
                if (op == 'refund_request')
                  const _Hint(
                    'Счёт пополнится только после подтверждения поступления.',
                  ),
                if (op == 'resolve') Text(p['correction'] ?? ''),
              ],
              icon: Icons.shopping_bag_outlined,
            ),
            if (op == 'approve') _approval(),
            if (requested != null &&
                requested <= 1000000000000 &&
                _method != 'external' &&
                _budgets.enabled &&
                requested >= p['total_cents'])
              _budgets.panel(
                context,
                widget.session,
                requested,
                enabled: !_changed && !_offline,
                update: (fn) => setState(fn),
              ),
            if (_cashApproval) _cashForm(),
            if (const ['buy', 'issue', 'settle'].contains(op))
              if (p['decision']?['cash'] case final _Json cash)
                _Section('Условия расчёта наличными', _cashSummary(cash)),
            if (op == 'buy') ...[
              _DraftNotice(_draft!),
              ..._purchase(total, over),
            ],
            if (op == 'issue' || op == 'refund_request')
              _Section('Сумма', [
                _Field(
                  'Сумма операции',
                  _amountText,
                  (v) => _amountText = v,
                  money: true,
                  helper: op == 'issue'
                      ? 'Укажите, сколько сотрудник получает сейчас. Лимит поручения — ${formatMoney(p['limit_cents'])}.'
                      : 'Укажите сумму, которую ожидаете от поставщика.',
                ),
              ], icon: Icons.payments_outlined),
            if (_receipts.contains(action))
              _Section('Подтверждение', [
                if (op == 'refund')
                  _Choice<int>(
                    'Счёт поступления',
                    _account,
                    _sources,
                    (v) => setState(() => _account = v),
                  ),
                if (_bankSettlement) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Расход уже проведён в журнале'),
                    value: _linkSettlement,
                    onChanged: (v) => setState(() {
                      _linkSettlement = v;
                      _entry = null;
                      _date = today;
                      _reference = '';
                    }),
                  ),
                  if (_linkSettlement) ...[
                    const _Hint(
                      'Связь с проведённым расходом не создаёт второго списания.',
                    ),
                    OutlinedButton(
                      onPressed: () => _link(p['actual_cents']),
                      child: Text(
                        _entry == null
                            ? 'Выбрать банковский расход'
                            : 'Расход № ${_entry!['id']} · ${_day(_entry!['occurred_on'])}',
                      ),
                    ),
                  ] else
                    const _Hint(
                      'В журнале появится новый расход. Если оплата уже учтена, выберите её выше.',
                    ),
                ],
                if (!_linkSettlement)
                  _Date(
                    'Дата факта',
                    _date,
                    (v) => _edit(() => _date = v),
                    first: switch (op) {
                      'buy' || 'issue' =>
                        p['decision']?['issue']?['occurred_on'] ??
                            p['decision']?['date'],
                      'change' || 'refund' || 'settle' =>
                        p['actual']?['occurred_on'] ??
                            p['decision']?['issue']?['occurred_on'],
                      _ => null,
                    },
                    last: today,
                  ),
                _Field(
                  _bankSettlement
                      ? 'Номер подтверждения банка'
                      : 'Подтверждающий документ',
                  _reference,
                  (v) => _edit(() => _reference = v),
                  key: ValueKey((_linkSettlement, _entry?['id'])),
                  helper: _bankSettlement
                      ? 'Укажите банковский номер исполненной операции.'
                      : switch (op) {
                          'issue' =>
                            'Сверьте номер и дату выдачи с расходным документом.',
                          'change' || 'refund' =>
                            'Укажите номер и дату документа о поступлении денег.',
                          _ =>
                            'Укажите вид, номер и дату чека, накладной или платёжного документа.',
                        },
                ),
              ], icon: Icons.receipt_long_outlined),
            if (_explain.containsKey(action) ||
                const ['refund', 'refund_request'].contains(action) ||
                action == 'submit' && _rows(p['similar']).isNotEmpty)
              _Section(
                action == 'submit'
                    ? 'Похожая заявка уже существует'
                    : 'Основание',
                [
                  if (action == 'control')
                    ControlRecipient(
                      api: api,
                      purchaseId: p['id'],
                      onChanged: (id) => _controlId = id,
                    ),
                  _Field(
                    action == 'submit'
                        ? 'Зачем нужна ещё одна закупка'
                        : 'Причина и пояснения',
                    _reason,
                    (v) => _edit(() => _reason = v),
                    lines: 3,
                    helper: _reasonHints[action],
                  ),
                ],
                icon: Icons.edit_note_outlined,
              ),
          ],
          _label(action, total),
          disabled || _changed || _offline ? null : () => _submit(action),
          check: _check,
          info:
              _notice ??
              (_offline
                  ? 'Для подтверждения нужна связь с сервером.'
                  : total != null && over
                  ? 'Фактически ${formatMoney(total)}'
                  : null),
        );
      },
    );
  }
}

class _Expenses extends StatefulWidget {
  const _Expenses(this.api, this.path, this.total);
  final FinanceApi api;
  final String path;
  final int total;
  @override
  State<_Expenses> createState() => _ExpensesState();
}

class _ExpensesState extends State<_Expenses> with FinanceLiveState<_Expenses> {
  String _query = '';
  late Future<dynamic> _load = _fetch();

  Future<dynamic> _fetch() => widget.api.get(
    '${widget.path}/expenses',
    query: {'amount_cents': widget.total},
  );

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, () async {
      if (financeSyncFor(widget.api)?.denied == true) return;
      final next = _fetch();
      setState(() => _load = next);
      await next;
    });
    return Scaffold(
      appBar: AppBar(title: Text('Оплата ${formatMoney(widget.total)}')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                onChanged: (v) =>
                    setState(() => _query = v.trim().toLowerCase()),
                decoration: const InputDecoration(
                  labelText: 'Номер, дата, описание',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder(
                future: _load,
                builder: (_, snapshot) {
                  if (!snapshot.hasData) {
                    return _Loading(
                      snapshot.error,
                      () => setState(() => _load = _fetch()),
                      api: widget.api,
                    );
                  }
                  final entries = _rows(snapshot.data)
                      .where(
                        (e) =>
                            '${e['id']} ${_day(e['occurred_on'])} ${e['description']} ${e['reference'] ?? ''}'
                                .toLowerCase()
                                .contains(_query),
                      )
                      .toList();
                  return ListView.builder(
                    itemCount: entries.isEmpty ? 2 : entries.length + 1,
                    itemBuilder: (_, index) {
                      if (index == 0) {
                        return Column(
                          children: [
                            FinanceSyncBar(
                              api: widget.api,
                              keys: [
                                financeReadKey(
                                  '${widget.path}/expenses',
                                  query: {'amount_cents': widget.total},
                                ),
                              ],
                            ),
                            if (entries.isNotEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 12),
                                child: _Hint(
                                  'Сверьте дату и номер платежа. Подтвердите связь в форме покупки.',
                                  icon: Icons.link_rounded,
                                ),
                              ),
                          ],
                        );
                      }
                      if (entries.isEmpty) {
                        return PurchaseEmpty(
                          'Нет подходящих расходов по заданному источнику.',
                          _query.isEmpty
                              ? 'Проверьте счёт и сумму в журнале. Убедитесь, что расход уже проведён.'
                              : 'Проверьте номер платежа или очистите поиск.',
                        );
                      }
                      final row = entries[index - 1];
                      return ListTile(
                        trailing: const Icon(Icons.chevron_right_rounded),
                        title: Text(
                          '№ ${row['id']} · ${_day(row['occurred_on'])} · ${formatMoney(row['amount_cents'])}',
                        ),
                        subtitle: Text(
                          [
                            row['description'] ?? '',
                            if ((row['reference'] ?? '') != '')
                              'Подтверждение банка · ${row['reference']}',
                          ].join('\n'),
                        ),
                        onTap: () => Navigator.pop(context, row),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
