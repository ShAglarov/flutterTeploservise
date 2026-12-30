part of 'screens.dart';

class _Detail extends StatefulWidget {
  const _Detail(
    this.session,
    this.id, {
    super.key,
    this.back,
    this.inline = false,
    this.refreshId = 0,
    this.onChanged,
  });
  final _Session session;
  final int id;
  final Widget? back;
  final bool inline;
  final int refreshId;
  final Future<void> Function()? onChanged;

  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> with FinanceLiveState<_Detail> {
  _Session get session => widget.session;
  int _serial = 0;
  _Json? _data;
  Object? _error;
  bool _busy = false;
  bool _pending = false;
  final _scroll = ScrollController();
  final _decisionKey = GlobalKey();
  final _confirmKey = GlobalKey();
  final _estimateKey = GlobalKey();
  final _statementKey = GlobalKey();
  final _documentsKey = GlobalKey();
  final _actionsKey = GlobalKey();

  void _jump(GlobalKey key) {
    final target = key.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      alignment: .03,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_Detail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshId != oldWidget.refreshId) unawaited(_onLive());
  }

  Future<void> _onLive() async {
    if (_busy) {
      _pending = true;
      return;
    }
    await _refresh(live: true);
  }

  Future<void> _refresh({bool markRead = false, bool live = false}) async {
    if (financeSyncFor(session.api)?.denied == true) return;
    final serial = ++_serial;
    final path = '/purchases/${widget.id}';
    if (!live) {
      setState(() {
        _busy = true;
        _error = null;
      });
    }
    try {
      if (markRead && financeIsOffline(session.api)) {
        throw const _Validation(
          'Чтобы отметить уведомление, подключитесь к сети.',
        );
      }
      final result = markRead
          ? await session.api.post('$path/seen', {'version': _data!['version']})
          : live
          ? await session.liveOrder(widget.id)
          : await session.api.get(path);
      if (!mounted || serial != _serial) return;
      if (markRead) _confirmedOrder(result, expectedId: widget.id);
      if (!live && !financeIsOffline(session.api)) {
        unawaited(_clearAfterDecision(session, result as _Json));
      }
      setState(() {
        _data = result;
        _busy = false;
        _error = null;
      });
      if (markRead) widget.onChanged?.call();
    } catch (error) {
      if (!mounted || serial != _serial) return;
      setState(() {
        if (_mustHide(session.api, error)) _data = null;
        _error = error;
        _busy = false;
      });
    } finally {
      if (mounted && !_busy && _pending) {
        _pending = false;
        await _onLive();
      }
    }
  }

  Future<void> _afterDocuments() async {
    await _refresh();
    if (mounted) widget.onChanged?.call();
  }

  Future<void> _apply(Widget page) async {
    final result = await _open<_Json>(context, page);
    if (!mounted) return;
    if (result == null ||
        result['id'] != widget.id ||
        (result['version'] as int? ?? 0) < (_data?['version'] as int? ?? 0)) {
      await _refresh();
    } else {
      _serial++;
      setState(() {
        _data = result;
        _busy = false;
        _error = null;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
    if (mounted) widget.onChanged?.call();
  }

  Future<void> _openExternal(String route, int id) async {
    await Navigator.of(
      context,
      rootNavigator: true,
    ).pushNamed(route, arguments: id);
    if (mounted) await _afterDocuments();
  }

  Future<void> _related(int id) async {
    await _open<void>(context, _Detail(session, id));
    if (mounted) await _afterDocuments();
  }

  Future<void> _extra(_Json p) async {
    final result = await _open<_Json>(
      context,
      _Editor(session, p['incident_id'], relatedId: widget.id),
    );
    if (mounted && result != null) await _related(result['id']);
  }

  Future<void> _match(_Json p, int index) async {
    final item = await _open<_Json>(context, _Catalog(session));
    if (!mounted || item == null) return;
    await _apply(_Operation(session, p, 'match', index: index, product: item));
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(session.api, _onLive);
    final p = _data;
    return Scaffold(
      appBar: AppBar(
        leading: widget.back,
        automaticallyImplyLeading: !widget.inline,
        title: Text('Закупка № ${widget.id}'),
        actions: [
          IconButton(
            onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Обновить закупку',
          ),
        ],
      ),
      body: p == null
          ? _Loading(_error, _refresh, api: widget.inline ? null : session.api)
          : SafeArea(
              child: RefreshIndicator(
                onRefresh: _afterDocuments,
                child: AbsorbPointer(
                  absorbing: _busy,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(12),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (!widget.inline)
                              FinanceSyncBar(
                                api: session.api,
                                keys: ['/purchases/${widget.id}'],
                              ),
                            if (_busy) const LinearProgressIndicator(),
                            if (_error case final error?)
                              _Hint(
                                error is _Validation
                                    ? error.message
                                    : financeError(error),
                                warning: true,
                              ),
                            ..._sections(p),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  List<Widget> _decision(_Json decision) => [
    Text('${decision['actor_name']} · редакция № ${decision['revision']}'),
    Text(
      'Разрешено до ${formatMoney(decision['limit_cents'])} · срок ${_day(decision['deadline'])}',
    ),
    Text('Исполнитель · ${decision['buyer_name']}'),
    Text('${_methods[decision['method']]} · ${decision['account_name']}'),
    if (decision['act_template'] case final _Json template)
      Text(
        'Форма · ${template['title']}'
        "${template['version'] == 0 ? '' : ' · редакция № ${template['version']}'}",
      ),
    if ((decision['conditions'] ?? '') != '') Text(decision['conditions']),
    if (decision['cash'] case final _Json cash) ..._cashSummary(cash),
  ];

  List<Widget> _sections(_Json p) {
    final actions = (p['actions'] as List).cast<String>();
    final decision = p['decision'] as _Json? ?? {};
    final actual = p['actual'] as _Json? ?? {};
    final statement = p['statement'] as _Json? ?? {};
    final recipient = p['recipient_name'] ?? statement['recipient_name'];
    final history = _rows(p['history']);
    final items = _rows(p['items']);
    final bought = (p['actual_cents'] ?? 0) > 0;
    final amount = p['actual_cents'] as int? ?? 0;
    final refund = p['refunded_cents'] as int? ?? 0;
    final savings = (p['total_cents'] as int) - amount;
    final canBuy =
        !bought &&
        actions.contains('buy') &&
        p['has_act'] == true &&
        p['blocked'] == null;
    final text = p['preview'] ?? statement['text'];
    final latest = history
        .where((event) => (event['reason'] ?? '') != '')
        .firstOrNull;
    final readIncident = session.rights.hasPermission('incident.read');
    final documents =
        session.can('purchase.documents') && p['documents'] != null;
    final uploadedAct =
        documents &&
        _rows(
          p['documents'],
        ).any((doc) => doc['current'] == true && doc['kind'] == 'act');
    final canSubmit =
        actions.contains('submit') &&
        p['setup_error'] == null &&
        p['preview'] != null;
    // Section links only scroll. Every decision stays behind its own form.
    final next = switch (p['status']) {
      _
          when actions.contains('edit') &&
              (p['status'] == 'returned' || !canSubmit) =>
        (
          _estimateKey,
          'К смете',
          'Сверьте позиции и обоснование перед отправкой.',
        ),
      _ when canSubmit => (
        _statementKey,
        'Проверить заявление',
        'Проверьте адресата и приложения. Кнопка отправки находится в разделе «Действия».',
      ),
      _ when actions.contains('approve') => (
        _estimateKey,
        'Сверить смету',
        'Проверьте сумму и заявление, затем выберите решение в разделе «Действия».',
      ),
      _ when decision.isNotEmpty && actions.contains('issue') => (
        _decisionKey,
        'К выдаче',
        'Сверьте исполнителя и лимит. При выдаче укажите сумму и номер документа.',
      ),
      _
          when decision.isNotEmpty &&
              (actions.contains('settle') || actions.contains('change')) =>
        (
          _decisionKey,
          'К расчётам',
          actions.contains('change')
              ? 'Проверьте остаток у сотрудника и подтвердите возврат в кассу.'
              : 'Сверьте сумму и документ об оплате. Проведённый банковский расход можно связать с закупкой.',
        ),
      _ when canBuy => (
        _confirmKey,
        'К покупке',
        'Включите «Куплено», чтобы сверить цены и чек до подтверждения.',
      ),
      'approved'
          when !bought &&
              p['has_act'] != true &&
              documents &&
              (p['upload_kinds'] as List? ?? const []).contains('act') =>
        (
          _documentsKey,
          'К подписанному акту',
          uploadedAct
              ? 'Откройте все файлы акта и проверьте подписи перед подтверждением.'
              : 'Загрузите подписанную копию и откройте все листы для проверки.',
        ),
      _ when bought && actions.contains('refund') => (
        _confirmKey,
        'К возврату',
        'Проверьте поступление денег от поставщика перед подтверждением.',
      ),
      _ when p['setup_error'] != null => (
        _statementKey,
        'К заявлению',
        'Проверьте, что мешает отправить заявление.',
      ),
      _ => null,
    };
    void perform(String code) => _apply(_Operation(session, p, code));
    Widget action(String code, {bool primary = false}) {
      final label = code == 'settle' && p['status'] == 'reimbursement'
          ? 'Подтвердить возмещение'
          : _actionLabels[code]!;
      final icon = switch (code) {
        'approve' => Icons.assignment_turned_in_outlined,
        'submit' => Icons.send_outlined,
        'return' || 'revise' => Icons.edit_note_outlined,
        'cancel' || 'revoke' || 'reject' => Icons.block_rounded,
        'delegate' || 'control' => Icons.person_outline,
        'report' => Icons.flag_outlined,
        'exchange' => Icons.swap_horiz_rounded,
        'resolve' => Icons.task_alt_rounded,
        'refund' || 'refund_request' => Icons.undo_rounded,
        _ => Icons.payments_outlined,
      };
      final child = PurchaseButtonLabel(icon, label);
      if (primary) {
        return FilledButton(onPressed: () => perform(code), child: child);
      }
      return OutlinedButton(
        style: const {'cancel', 'revoke', 'reject'}.contains(code)
            ? OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              )
            : null,
        onPressed: () => perform(code),
        child: child,
      );
    }

    return [
      _Section(p['title'], [
        Text(
          '${p['status_label']} · ${formatMoney(bought ? amount : p['total_cents'])}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          [
            p['address'],
            p['object_name'],
          ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
        ),
        if (next != null) ...[
          _Hint(next.$3, icon: Icons.near_me_outlined),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _jump(next.$1),
                icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                label: Text(next.$2),
              ),
              if (canSubmit || actions.contains('approve'))
                OutlinedButton.icon(
                  onPressed: () => _jump(_actionsKey),
                  icon: const Icon(Icons.touch_app_outlined, size: 18),
                  label: const Text('К действиям'),
                ),
            ],
          ),
        ],
        if (documents && next?.$1 != _documentsKey)
          OutlinedButton.icon(
            icon: const Icon(Icons.folder_outlined),
            onPressed: () => _jump(_documentsKey),
            label: const Text('К документам'),
          ),
        if (p['manual_object'] == true)
          const Text('Объект указан вручную. Уточните по реестру.'),
        Text(
          '${p['author_name']} · к ${_day(p['needed_on'])}${p['urgent'] == true ? ' · Срочно' : ''}',
        ),
        if (p['status'] == 'submitted' && recipient != null)
          Text(
            'Согласующий · $recipient${p['director_id'] == null ? '' : ' · № ${p['director_id']}'}',
          ),
        if ((p['consequences'] ?? '') != '') Text(p['consequences']),
        if (p['unread'] == true)
          OutlinedButton.icon(
            onPressed: () => _refresh(markRead: true),
            icon: const Icon(Icons.mark_email_read_outlined),
            label: const Text('Отметить уведомление прочитанным'),
          ),
        if (p['exception'] == true || p['control_id'] != null)
          _Hint(
            [
              'Отдельный контроль',
              if ((p['control_name'] ?? '') != '') p['control_name'],
              if (p['control_id'] != null) '№ ${p['control_id']}',
            ].join(' · '),
          ),
        if (p['correction'] != null)
          _Hint('Запрос исправления · ${p['correction']}', warning: true),
        if (latest != null) _Hint('${latest['action']} · ${latest['reason']}'),
        if (readIncident)
          OutlinedButton.icon(
            icon: const Icon(Icons.build_outlined),
            onPressed: () =>
                _openExternal('/finance/incident', p['incident_id']),
            label: Text(
              bought
                  ? 'Проверить работы и завершить инцидент № ${p['incident_id']}'
                  : 'Инцидент № ${p['incident_id']}',
            ),
          )
        else
          Text('Инцидент № ${p['incident_id']}'),
        if (p['related_id'] case final int id?)
          TextButton(
            onPressed: () => _related(id),
            child: Text('Основная закупка № $id'),
          ),
        if (p['joined_id'] case final int id?)
          TextButton(
            onPressed: () => _related(id),
            child: Text('Продолжение в закупке № $id'),
          ),
      ], icon: Icons.shopping_bag_outlined),
      if (decision.isNotEmpty)
        _Section(
          'Решение · ${_day(decision['date'])}',
          [
            ..._decision(decision),
            if (p['reserved_cents'] == null &&
                decision['reserved'] == true &&
                p['status'] == 'approved' &&
                decision['issue'] == null)
              Text('Резерв ${formatMoney(decision['limit_cents'])}'),
            if ((p['reserved_cents'] ?? 0) > 0) ...[
              Text('Денежный резерв · ${formatMoney(p['reserved_cents'])}'),
              if (p['active_reserve_cents'] > 0)
                Text(
                  'В резерве сейчас · ${formatMoney(p['active_reserve_cents'])}',
                ),
              if (p['released_reserve_cents'] > 0)
                Text(
                  'Высвобождено из резерва · ${formatMoney(p['released_reserve_cents'])}',
                ),
            ],
            for (final row in _rows(p['budget_allocations'])) ...[
              const Divider(),
              Text(
                'Дом № ${row['house_id']} · ${row['article']} · версия ${row['version']}',
              ),
              Text('${_day(row['starts_on'])} – ${_day(row['ends_on'])}'),
              Text(
                'Занято · ${formatMoney(row['held_cents'])}  •  Чистый расход · ${formatMoney(row['spent_cents'] - row['refunded_cents'])}',
              ),
              if (row['exception_kind'] != null)
                _Hint(
                  row['reviewed'] == true
                      ? 'Превышение бюджета разобрано.'
                      : row['review_on'] != null
                      ? 'Превышение бюджета. Разбор до ${_day(row['review_on'])}.'
                      : 'Превышение бюджета согласовано отдельно.',
                ),
            ],
            for (final field in const {
              'issue': 'Выдано',
              'change': 'Возвращено в кассу',
            }.entries)
              if (decision[field.key] case final _Json receipt)
                Text(
                  '${field.value} ${formatMoney(receipt['amount_cents'])} · ${_day(receipt['occurred_on'])} · ${receipt['reference']}',
                ),
            if ((p['advance_cents'] ?? 0) > 0)
              Text('У сотрудника ${formatMoney(p['advance_cents'])}'),
            for (final code in ['issue', 'change', 'settle'])
              if (actions.contains(code)) action(code),
          ],
          icon: Icons.assignment_turned_in_outlined,
          key: _decisionKey,
        ),
      _Section(
        'Подтверждение',
        [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Куплено'),
            subtitle: Text(
              bought
                  ? '${formatMoney(amount)} · ${_day(actual['occurred_on'])} ${actual['time'] ?? ''}'
                  : p['blocked'] ??
                        'Проверьте фактический состав и способ оплаты',
            ),
            value: bought,
            onChanged: canBuy ? (_) => perform('buy') : null,
          ),
          if (p['has_act'] == true) const Text('Подписанный акт проверен'),
          if (bought) ...[
            Text('${actual['supplier']} · ${actual['reference']}'),
            for (final line in _rows(actual['items']))
              Text('${_lineName(line)} · ${_lineText(line)}'),
            if (savings > 0) Text('Экономия ${formatMoney(savings)}'),
            if ((p['released_reserve_cents'] ?? 0) > 0)
              const Text(
                'Экономия считается от сметы. Из резерва высвобождается неиспользованная часть выделенных денег.',
              ),
            if (savings < 0) Text('Сверх сметы ${formatMoney(-savings)}'),
            if (actual['settlement'] case final _Json settlement)
              Text(
                'Оплата · ${_day(settlement['occurred_on'])} · ${settlement['reference']}',
              ),
            if (actions.contains('read_entry'))
              FilledButton.tonal(
                onPressed: () => _openExternal('/finance/entry', p['entry_id']),
                child: Text('Открыть расход № ${p['entry_id']}'),
              ),
            if ((p['pending_refund_cents'] ?? 0) > 0)
              _Hint(
                'Ожидаем возврат ${formatMoney(p['pending_refund_cents'])}',
              ),
            if (refund > 0) ...[
              Text(
                'Возвращено ${formatMoney(refund)} · чистый расход ${formatMoney(amount - refund)}',
              ),
              for (final row in _rows(actual['refunds']))
                Text(
                  '${_day(row['occurred_on'])} · ${formatMoney(row['amount_cents'])} · ${row['reference']} · ${row['reason']}',
                ),
            ],
            for (final code in [
              'report',
              'resolve',
              'refund_request',
              'refund',
              'exchange',
            ])
              if (actions.contains(code)) action(code),
            if (p['status'] == 'purchased' &&
                session.can('purchase.create') &&
                readIncident)
              OutlinedButton(
                onPressed: () => _extra(p),
                child: const Text('Создать заявку на доплату'),
              ),
          ],
          if (actions.contains('revise')) action('revise'),
        ],
        key: _confirmKey,
        icon: Icons.receipt_long_outlined,
      ),
      _Section(
        'Смета · ${formatMoney(p['total_cents'])}',
        [
          Text(
            '${p['supplier']}${p['offer_until'] == null ? '' : ' · предложение до ${_day(p['offer_until'])}'}',
          ),
          Text('Направление · ${_directions[p['direction']]}'),
          for (final row in _rows(p['allocations']))
            Text(
              'Дом № ${row['house_id']} · ${row['percent']}% · ${formatMoney(row['amount_cents'])}',
            ),
          for (final (index, line) in items.indexed) ...[
            const Divider(),
            Text(
              _lineName(line),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(_lineText(line)),
            if (line['kind'] == 'item' &&
                line['catalog_id'] == null &&
                p['matches']?['$index'] == null)
              if (actions.contains('match'))
                TextButton(
                  onPressed: () => _match(p, index),
                  child: const Text('Связать с каталогом'),
                )
              else
                const Text('Временная позиция'),
          ],
          if (actions.contains('edit'))
            OutlinedButton.icon(
              onPressed: () =>
                  _apply(_Editor(session, p['incident_id'], purchase: p)),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Исправить смету и обоснование'),
            ),
        ],
        key: _estimateKey,
        icon: Icons.calculate_outlined,
      ),
      _Section(
        p['preview'] != null ? 'Предпросмотр заявления' : 'Заявление',
        [
          if (p['setup_error'] != null) _Hint(p['setup_error'], warning: true),
          if (text != null) SelectableText(text) else Text(p['reason'] ?? ''),
          if (p['preview'] != null && recipient != null)
            Text('Получатель · $recipient'),
          if (statement['recipient_name'] != null && p['preview'] == null)
            Text('Адресат при отправке · ${statement['recipient_name']}'),
          if ((p['duplicate_reason'] ?? '') != '')
            Text('Повторная потребность · ${p['duplicate_reason']}'),
          for (final similar in _rows(p['similar'])) ...[
            _Hint('Похожая заявка · ${similar['title']}'),
            if (similar['id'] != null) ...[
              TextButton(
                onPressed: () => _related(similar['id']),
                child: Text('Открыть № ${similar['id']}'),
              ),
              if (actions.contains('join'))
                OutlinedButton(
                  onPressed: () =>
                      _apply(_Operation(session, p, 'join', other: similar)),
                  child: const Text('Присоединиться к заявке'),
                ),
            ],
          ],
        ],
        icon: Icons.description_outlined,
        key: _statementKey,
      ),
      if (session.can('purchase.documents'))
        KeyedSubtree(
          key: _documentsKey,
          child: PurchaseDocuments(
            key: ValueKey('documents-${p['id']}'),
            purchase: p,
            onChanged: _afterDocuments,
          ),
        )
      else if (p['status'] == 'approved' && p['has_act'] != true ||
          actions.contains('edit') ||
          actions.contains('approve'))
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: _Hint(
            'Для просмотра и загрузки файлов нужно право доступа к закрытым документам закупок.',
          ),
        ),
      if (actions.contains('approve'))
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: _Hint(
            'Сверьте заявление, смету и приложения. При расхождении верните заявку на доработку. '
            'Согласование фиксирует внутреннее решение без электронной подписи.',
          ),
        ),
      if (actions.any(
        const [
          'submit',
          'approve',
          'return',
          'reject',
          'revoke',
          'cancel',
          'delegate',
          'control',
        ].contains,
      ))
        _Section(
          'Действия',
          [
            if (canSubmit) action('submit', primary: true),
            if (actions.contains('approve')) action('approve', primary: true),
            if (actions.contains('approve')) const Divider(),
            for (final code in [
              'return',
              'reject',
              'revoke',
              'cancel',
              'delegate',
              'control',
            ])
              if (actions.contains(code)) action(code),
          ],
          key: _actionsKey,
          icon: Icons.touch_app_outlined,
        ),
      if (history.isNotEmpty)
        _Section('История и редакции', [
          for (final event in history) ...[
            Text(
              '${event['action']} · ${event['actor_name']} · ${_day(event['created_at'])}',
            ),
            if ((event['reason'] ?? '') != '') Text(event['reason']),
            if ((event['control_name'] ?? '') != '')
              Text('Ответственный за контроль · ${event['control_name']}'),
            if (event['decision'] case final _Json snapshot)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('Решение · редакция № ${event['revision']}'),
                children: _decision(snapshot),
              ),
            if (event['statement']?['text'] != null)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('Заявление · редакция № ${event['revision']}'),
                children: [SelectableText(event['statement']['text'])],
              ),
            const Divider(),
          ],
        ], icon: Icons.history),
    ];
  }
}
