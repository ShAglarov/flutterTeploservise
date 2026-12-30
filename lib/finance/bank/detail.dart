part of 'screens.dart';

bool _qrPayment(_Json row) =>
    row['source'] == 'cashier' && row['details']['channel'] == 'bank_qr';

bool _salary(_Json row) =>
    row['details']['purpose'] == 'Расчёты с сотрудниками';

bool _unverifiedRecipient(_Json row) =>
    row['source'] == 'xls' &&
    row['details']['recipient_unverified'] == true &&
    _present(row['details']['recipient']);

typedef _Directory = ({List<_Json> accounts, String today});

Future<bool> _openDetail(
  BuildContext context,
  _Session session,
  int id,
  ValueNotifier<_Directory?> directory, {
  int? accountId,
  int? originId,
}) async {
  var changed = false;
  await _open<void>(
    context,
    session,
    Scaffold(
      appBar: AppBar(title: Text('Операция № $id')),
      body: SafeArea(
        child: ValueListenableBuilder<_Directory?>(
          valueListenable: directory,
          builder: (_, current, _) => _Detail(
            session: session,
            standalone: true,
            directory: directory,
            id: id,
            afterWrite: () => changed = true,
            accounts: current!.accounts,
            accountId: accountId,
            today: current.today,
            originId: originId,
          ),
        ),
      ),
    ),
  );
  return changed;
}

class _Detail extends StatefulWidget {
  const _Detail({
    super.key,
    required this.session,
    required this.directory,
    required this.id,
    required this.accounts,
    required this.accountId,
    required this.today,
    this.onChanged,
    this.afterWrite,
    this.originId,
    this.standalone = false,
  });
  final bool standalone;
  final _Session session;
  final ValueNotifier<_Directory?> directory;
  final int id;
  final List<_Json> accounts;
  final int? accountId, originId;
  final String today;
  final VoidCallback? onChanged, afterWrite;

  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> with FinanceLiveState<_Detail> {
  final search = TextEditingController();
  late int? accountId = widget.accountId;
  late Future<dynamic> request = _fetch();
  final parts = <int, _Json>{};
  String? revision;
  bool selectionChanged = false;
  bool savingSelection = false;
  String appliedSearch = '';
  String? previousSearch;
  Set<int> visibleIds = {};
  int generation = 0;
  _Session get session => widget.session;
  String get path => '/bank/${widget.id}';

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  _Json get _params => {
    if (accountId != null) 'account_id': accountId,
    if (appliedSearch.isNotEmpty) 'q': appliedSearch,
  };

  Future<dynamic> _fetch() async {
    final current = ++generation;
    final row = await session.api.get(path, query: _params);
    if (mounted && current == generation) {
      final options = {
        for (final item in _rows(row['candidates'])) item['id'] as int: item,
      };
      if (parts.isNotEmpty &&
          (row['revision'] != revision ||
              parts.entries.any((item) {
                final match = options[item.key];
                if (match != null) {
                  return match['revision'] != item.value['revision'];
                }
                // Keep selections from earlier searches. A previously visible row
                // disappearing for the same query needs another review.
                return previousSearch == appliedSearch &&
                    visibleIds.contains(item.key);
              }))) {
        selectionChanged = true;
      }
      previousSearch = appliedSearch;
      visibleIds = options.keys.toSet();
      revision = row['revision'];
    }
    return row;
  }

  void _reload() => setState(() {
    appliedSearch = search.text.trim();
    request = _fetch();
  });

  Future<void> _refresh() {
    final prior = request;
    return _afterRequest(prior, () => mounted && identical(request, prior), () {
      setState(() {
        request = _fetch();
      });
      return request;
    });
  }

  Future<void> _act(Widget editor) async {
    final ok = await _open<bool>(context, session, editor);
    if (!mounted) return;
    if (ok != true) {
      await _refresh();
      return;
    }
    _message(context, 'Решение сохранено');
    _changed();
  }

  // У соседней части другой счёт. Не переносим фильтр исходной карточки.
  Future<void> _openPart(int id) async {
    if (id == widget.originId) {
      Navigator.of(context).pop();
      return;
    }
    final changed = await _openDetail(
      context,
      session,
      id,
      widget.directory,
      originId: widget.id,
    );
    if (!mounted) return;
    if (changed) {
      _changed();
    } else {
      await _refresh();
    }
  }

  void _changed() {
    widget.afterWrite?.call();
    search.clear();
    parts.clear();
    // После разделения счёт строки может отличаться от последнего фильтра подбора.
    accountId = null;
    selectionChanged = false;
    _reload();
    widget.onChanged?.call();
  }

  Future<void> _entry(int id) async {
    await Navigator.of(context).pushNamed('/finance/entry', arguments: id);
    if (mounted) await _refresh();
  }

  Future<void> _section(String path) async {
    await Navigator.of(context).pushNamed(path);
    if (mounted) await _refresh();
  }

  Widget _link(_Json row, _Json link, _Json? account) {
    final active = link['active'] == true;
    final id = link['entry_id'] as int;
    return _Section(
      '${link['role'] == 'fee' ? 'Комиссия' : 'Движение'} № $id · ${active ? 'Связано' : 'Связь снята'}',
      [
        _Fact('Сумма связи', formatMoney(link['amount_cents'])),
        if (_present(link['reason'])) Text(link['reason']),
        if (_present(link['detached_reason']))
          _Fact('Основание снятия', link['detached_reason']),
        if (active && session.reconcile && session.correct)
          const _Cue(
            '«Разделить пару» снимает связь. Сумма в журнале сохранится.',
            icon: Icons.link_off_rounded,
          ),
        if (link['entry_source'] == 'bank' && link['can_reverse'] == false)
          const Text('Исправление доступно в разделе закупок.'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (session.read)
              TextButton(
                onPressed: () => _entry(id),
                child: const _Label(Icons.menu_book_rounded, 'Журнал'),
              ),
            if (active && session.reconcile && session.correct) ...[
              OutlinedButton(
                onPressed: () => _act(
                  _Reason(
                    title: 'Снять связь № ${link['id']}',
                    description:
                        'Строка № ${row['id']} и движение № $id на ${formatMoney(link['amount_cents'])}. Проведённые суммы сохранятся в журнале.',
                    save: (reason) => session.api.post('$path/unlink', {
                      'link_id': link['id'],
                      'revision': row['revision'],
                      'reason': reason,
                    }),
                  ),
                ),
                child: const _Label(Icons.link_off_rounded, 'Разделить пару'),
              ),
              if (link['entry_source'] == 'bank' &&
                  link['can_reverse'] != false &&
                  account?['active'] == true)
                TextButton(
                  onPressed: () => _act(
                    _Reverse(
                      session: session,
                      link: link,
                      row: row,
                      account: account!,
                      today: widget.today,
                    ),
                  ),
                  child: const _Label(Icons.undo_rounded, 'Исправить движение'),
                ),
            ],
          ],
        ),
      ],
      icon: active ? Icons.link_rounded : Icons.link_off_rounded,
    );
  }

  Widget _evidence(_Json row) {
    final d = row['details'] as _Json;
    final services = d['services'];
    return _Section('Основание', [
      if (_qrPayment(row))
        _Cue(
          row['entry_id'] == null
              ? 'Оплата по QR уже учтена в лицевом счёте. Осталось сверить поступление с банком. Наличные не меняются.'
              : 'Оплата по QR связана с журналом. Полноту выписки проверьте в «Сверке дня».',
          icon: Icons.qr_code_rounded,
        ),
      if (_present(d['warning'])) _Cue(d['warning'], warning: true),
      if (d['channel'] == 'csv') const Text('Загружено из CSV'),
      if (d['channel'] == 'manual') const Text('Введено по выписке вручную'),
      if (d['external_recipient'] == true)
        const Text(
          'Платёж направлен другому получателю. В остатке УК не учитывается.',
        )
      else if (_unverifiedRecipient(row))
        const Text(
          'Получатель не совпадает с банковским счётом УК. Проверьте реквизиты или подтвердите платёж другой организации.',
        )
      else if (d['recipient_unverified'] == true)
        const Text(
          'Проверьте счёт получателя. Прямую оплату другой организации нужно исключить.',
        ),
      if (d['missing_version_id'] != null)
        Text(
          'Строка отсутствует в версии № ${d['missing_version_id']}. Проверьте обе версии в разделе расхождений.',
        ),
      if ((row['occurred_on'] ?? '').compareTo(widget.today) > 0)
        const Text('Дата ещё не наступила. Проверьте документ банка.'),
      for (final f in {
        'payer': 'Контрагент',
        'recipient': 'Получатель',
        'purpose': 'Назначение',
        if (_qrPayment(row) && _present(d['bank_reference']))
          'bank_reference': 'Номер перевода QR',
        if (d['reference'] != d['bank_reference'])
          'reference':
              row['source'] == 'cashier' && !d.containsKey('cashier_note')
              ? 'Комментарий кассира'
              : 'Номер банка',
        'cashier_note': 'Комментарий кассира',
        'account_number': 'Лицевой счёт',
        'period': 'Период',
        'line': 'Строка реестра',
        'version_id': 'Реестр №',
        'cashier_id': 'Кассир №',
        'tx_group_id': 'Группа',
        if (d['reason'] != d['verified_reason']) 'reason': 'Решение',
        'excluded_by': 'Исключил сотрудник №',
        'verified_reason': 'Основание подтверждения после изменения чека',
      }.entries)
        if (_present(d[f.key])) _Fact(f.value, d[f.key].toString()),
      if (_present(d['excluded_at']))
        _Fact('Дата исключения', _decisionTime(d['excluded_at'])),
      if (services is Map)
        for (final f in const {
          'main': 'Основная оплата',
          'odn_electricity': 'ОДН электроэнергия',
          'odn_water': 'ОДН вода',
        }.entries)
          if (services[f.key] is int)
            _Fact(f.value, formatMoney(services[f.key])),
      if (session.accountRead && d['payment_document_id'] is int)
        TextButton(
          onPressed: () => Navigator.of(
            context,
          ).pushNamed('/finance/document', arguments: d['payment_document_id']),
          child: Text('Платёжный документ № ${d['payment_document_id']}'),
        ),
      if (session.canOpenReceipt && d['payment_id'] is int)
        TextButton(
          onPressed: () => Navigator.of(
            context,
          ).pushNamed('/finance/payment', arguments: d['payment_id']),
          child: Text('Чек № ${d['payment_id']}'),
        ),
      if (_rows(row['related_candidates']).isNotEmpty)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Связанные строки'),
          children: [
            for (final related in _rows(row['related_candidates']))
              TextButton(
                onPressed: () => _openPart(related['id']),
                child: _Label(
                  Icons.link_rounded,
                  '${_sources[related['source']] ?? 'Операция'} № ${related['id']} · журнал № ${related['entry_id']}',
                ),
              ),
          ],
        ),
      if (session.read && d['corrections'] is List)
        for (final id in (d['corrections'] as List).whereType<int>())
          TextButton(
            onPressed: () => _entry(id),
            child: Text('Исправление № $id'),
          ),
      if (session.read &&
          row['entry_id'] != null &&
          _rows(row['links']).isEmpty)
        TextButton(
          onPressed: () => _entry(row['entry_id']),
          child: Text('Журнал № ${row['entry_id']}'),
        ),
    ], icon: Icons.description_outlined);
  }

  Widget _selectionTools(_Json row, _Json account) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      if (parts.isNotEmpty)
        TextButton(
          onPressed: savingSelection || selectionChanged
              ? null
              : () => _selection(row, account, 'save'),
          child: const _Label(Icons.save_outlined, 'Сохранить подбор'),
        ),
      TextButton(
        onPressed: savingSelection
            ? null
            : () => _selection(row, account, 'restore'),
        child: const _Label(Icons.restore_rounded, 'Восстановить подбор'),
      ),
      TextButton(
        onPressed: savingSelection
            ? null
            : () => _selection(row, account, 'delete'),
        child: const _Label(
          Icons.delete_outline_rounded,
          'Удалить сохранённый подбор',
        ),
      ),
    ],
  );

  Future<void> _selection(_Json row, _Json account, String action) async {
    final sync = financeSyncFor(session.api);
    if (savingSelection || sync == null || sync.denied) return;
    final key = 'ui/bank/selection/${row['id']}/${account['id']}';
    final active = generation;
    setState(() => savingSelection = true);
    try {
      if (action == 'save') {
        await sync.saveDraft(key, {
          'revision': row['revision'],
          'parts': [
            for (final item in parts.values)
              {'id': item['id'], 'revision': item['revision']},
          ],
        });
        if (mounted) _message(context, 'Подбор сохранён');
      } else if (action == 'delete') {
        await sync.deleteDraft(key);
        if (mounted) _message(context, 'Сохранённый подбор удалён');
      } else {
        final data = await sync.readDraft(key);
        if (!mounted || sync.denied) return;
        if (data == null) {
          _message(context, 'Нет сохранённого подбора');
          return;
        }
        final saved = _rows(data['parts']);
        if (data['revision'] != row['revision'] ||
            saved.isEmpty ||
            saved.length > 500) {
          throw const FormatException();
        }
        final options = {
          for (final item in _rows(row['candidates'])) item['id']: item,
        };
        final recovered = <int, _Json>{};
        for (final part in saved) {
          final id = part['id'] as int;
          // A previous search can have selected a row outside the current filter.
          final item = options[id] ?? await session.api.get('/bank/$id');
          if (!mounted || sync.denied) return;
          if (item['id'] != id ||
              item['revision'] != part['revision'] ||
              recovered.containsKey(id) ||
              !_canAdd(row, item, account)) {
            throw const FormatException();
          }
          recovered[id] = item;
        }
        if (generation != active) throw const FormatException();
        setState(() {
          parts
            ..clear()
            ..addAll(recovered);
          selectionChanged = false;
        });
        _message(
          context,
          'Подбор восстановлен. Проверьте суммы перед подтверждением',
        );
      }
    } on FormatException {
      if (mounted) _message(context, 'Данные изменились. Повторите подбор.');
    } catch (_) {
      if (mounted) {
        _message(context, switch (action) {
          'save' => 'Не удалось сохранить подбор',
          'delete' => 'Не удалось удалить подбор',
          _ =>
            'Не удалось восстановить подбор. Проверьте связь и версии строк.',
        });
      }
    } finally {
      if (mounted) setState(() => savingSelection = false);
    }
  }

  bool _canAdd(_Json row, _Json candidate, _Json? account) =>
      session.reconcile &&
      account != null &&
      !_salary(row) &&
      !_salary(candidate) &&
      !_unverifiedRecipient(candidate) &&
      candidate['details']['missing_version_id'] == null &&
      (candidate['occurred_on'] ?? '').compareTo(widget.today) <= 0 &&
      candidate['source'] != row['source'] &&
      candidate['entry_id'] == null &&
      {'pending', 'conflict'}.contains(candidate['status']) &&
      (candidate['account_id'] == null ||
          candidate['account_id'] == account['id']) &&
      (candidate['remaining_cents'] as int).sign ==
          (row['remaining_cents'] as int).sign;

  Widget _selectionSummary() {
    // A receipt and a register can describe the same settlement. Never add
    // them into a single total or show a second receipt of funds.
    final bySource = <String, int>{};
    for (final item in parts.values) {
      final source = item['source'] as String;
      bySource[source] =
          (bySource[source] ?? 0) + (item['remaining_cents'] as int);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 8,
          children: [
            for (final c in parts.values)
              InputChip(
                label: Text('${_sources[c['source']]} № ${c['id']}'),
                onDeleted: () => setState(() => parts.remove(c['id'])),
              ),
          ],
        ),
        for (final source in bySource.entries)
          _Fact('${_sources[source.key]} · выбрано', formatMoney(source.value)),
        if (bySource.length > 1)
          const _Cue(
            'Источники подтверждают один платёж. Суммы разных источников не складываются.',
            icon: Icons.link_rounded,
          ),
      ],
    );
  }

  Widget _candidate(_Json row, _Json candidate, _Json? account) {
    final id = candidate['id'] as int;
    final canAdd = _canAdd(row, candidate, account);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RowCard(
          candidate,
          accounts: widget.accounts,
          selected: parts.containsKey(id),
        ),
        if (candidate['reasons'] case final List reasons
            when reasons.isNotEmpty)
          Text('Совпало — ${reasons.join(', ')}'),
        if (_present(candidate['details']['purpose']))
          Text(candidate['details']['purpose']),
        if (_unverifiedRecipient(candidate))
          Text(
            'Не подтверждён получатель — ${candidate['details']['recipient']}',
          ),
        if (canAdd)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Включить строку № $id'),
            value: parts.containsKey(id),
            onChanged: (v) => setState(() {
              if (v == true) {
                if (parts.isEmpty) selectionChanged = false;
                parts[id] = candidate;
              } else {
                parts.remove(id);
              }
            }),
          ),
        if (candidate['entry_id'] != null)
          _Cue(
            'Уже проведено. Найдите движение № ${candidate['entry_id']} в журнале ниже.',
            warning: true,
          )
        else if (candidate['source'] == row['source'])
          const _Cue(
            'Строки из одного источника нельзя объединить. Проверьте возможный повтор.',
            warning: true,
          )
        else if (candidate['details']['missing_version_id'] != null)
          const _Cue(
            'Строка пропала из реестра. Сначала сравните версии.',
            warning: true,
          ),
        const Divider(),
      ],
    );
  }

  void _confirm(_Json row, _Json account, {_Json? entry, bool refund = false}) {
    if (selectionChanged && parts.isNotEmpty) {
      _message(context, 'Сверьте изменившиеся строки и повторите подбор');
      return;
    }
    _act(
      _Confirm(
        session: session,
        row: row,
        account: account,
        today: widget.today,
        entry: entry,
        refund: refund,
        parts: parts.values.toList(),
      ),
    );
  }

  Widget _journal(_Json row, _Json item, _Json? account) {
    final remaining = row['remaining_cents'] as int;
    final cash = item['account_kind'] == 'cash';
    final canUse =
        !cash &&
        session.reconcile &&
        account != null &&
        account['id'] == item['account_id'] &&
        (!_salary(row) || item['source'] == 'payroll');
    final delta = item['delta_cents'] as int;
    final available = item['available_cents'] as int;
    final includesFee =
        item['fee_entry_id'] != null && row['source'] == 'statement';
    final comparable = available - (includesFee ? item['fee_cents'] as int : 0);
    final sameAccount = account != null && account['id'] == item['account_id'];
    final canLink =
        canUse &&
        available.sign == remaining.sign &&
        (!_qrPayment(row) ||
            (delta == remaining &&
                available == remaining &&
                item['occurred_on'] == row['occurred_on'])) &&
        (!includesFee || session.post && comparable > 0);
    final source = const {
      'bank': 'Банк',
      'cashier': 'Кассир',
      'manual': 'Ручной ввод',
      'transfer': 'Перевод',
      'purchase': 'Закупка',
      'payroll': 'Выплата',
    }[item['source']];
    return _Section(
      '${cash ? 'Наличные' : source ?? 'Журнал'} · № ${item['id']}',
      [
        _Fact(_date(item['occurred_on']), formatMoney(delta)),
        Text(item['category']),
        if (_present(item['description'])) Text(item['description']),
        if (item['reasons'] case final List reasons when reasons.isNotEmpty)
          Text('Совпало — ${reasons.join(', ')}'),
        if (cash)
          const _Cue(
            'Кассир указал наличные. Сравните чек и выписку, прежде чем проводить ещё один платёж.',
            warning: true,
          )
        else ...[
          _Fact('Доступно для связи', formatMoney(available)),
          if (account != null && !sameAccount)
            const _Cue('Движение относится к другому счёту.', warning: true)
          else if (available == 0 && delta.sign == remaining.sign)
            const _Cue(
              'Свободной суммы нет. Проверьте, не учтён ли платёж ранее.',
              warning: true,
            )
          else if (sameAccount && comparable.sign == remaining.sign)
            if (comparable == remaining)
              const _Label(
                Icons.check_circle_outline_rounded,
                'Сумма для связи совпадает',
              )
            else
              _Fact(
                comparable.abs() < remaining.abs()
                    ? 'После связи останется сверить'
                    : 'Останется в движении',
                formatMoney((comparable - remaining).abs()),
              ),
        ],
        if (item['source'] == 'bank' && item['can_reverse'] == false)
          const Text('Оформите возврат в разделе закупок.'),
        if (includesFee)
          Text(
            'Удержана комиссия ${formatMoney(item['fee_cents'])}. Для восстановления связи нужно право проведения.',
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (session.read)
              TextButton(
                onPressed: () => _entry(item['id']),
                child: const _Label(
                  Icons.menu_book_rounded,
                  'Открыть в журнале',
                ),
              ),
            if (canLink)
              FilledButton.tonal(
                onPressed: () => _confirm(row, account, entry: item),
                child: const _Label(Icons.link_rounded, 'Связать с движением'),
              ),
            if (canUse &&
                !_qrPayment(row) &&
                item['source'] == 'bank' &&
                item['can_reverse'] != false &&
                session.correct &&
                session.post &&
                delta.sign != remaining.sign)
              OutlinedButton(
                onPressed: () =>
                    _confirm(row, account, entry: item, refund: true),
                child: const _Label(Icons.undo_rounded, 'Оформить возврат'),
              ),
          ],
        ),
      ],
      icon: cash ? Icons.payments_outlined : Icons.menu_book_rounded,
      tint: cash ? AppTheme.orange(context) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(session.api, _refresh);
    final content = _Result(
      keepData: true,
      future: request,
      reload: _reload,
      builder: (row) {
        final accounts = _active(widget.accounts);
        final id = row['account_id'] ?? accountId;
        final current =
            row['account'] as _Json? ??
            widget.accounts.where((a) => a['id'] == id).firstOrNull;
        final account = current != null && current['active'] == true
            ? current
            : null;
        final remaining = row['remaining_cents'] as int;
        final pending =
            row['status'] != 'matched' && row['status'] != 'ignored';
        final d = row['details'] as _Json;
        final hasParts = _rows(d['external_parts']).isNotEmpty;
        final splitAccounts = _splitAccounts(widget.accounts, widget.today);
        final untouched =
            row['entry_id'] == null && _rows(row['links']).isEmpty;
        final canSplit =
            session.reconcile &&
            _canSplit(row) &&
            (row['occurred_on'] ?? '').compareTo(widget.today) <= 0 &&
            untouched &&
            remaining >= 2 &&
            splitAccounts.length >= 2 &&
            (row['account_id'] == null ||
                splitAccounts.containsKey(row['account_id']));
        final canUndo =
            session.reconcile &&
            session.correct &&
            untouched &&
            d['parent_id'] == null &&
            d['missing_version_id'] == null &&
            d['external_recipient'] != true &&
            (row['status'] == 'pending' ||
                (row['status'] == 'ignored' &&
                    d['split'] == null &&
                    d['before_cancel_status'] == null)) &&
            (d['split'] != null || hasParts);
        final candidates = _rows(row['candidates']);
        final entries = _rows(row['entries']);
        final possibleRepeat =
            entries.any(
              (item) =>
                  item['reasons'] is List &&
                  (item['reasons'] as List).contains('Номер банка'),
            ) ||
            candidates.any(
              (c) => c['entry_id'] != null || c['source'] == row['source'],
            ) ||
            _rows(row['links']).any((link) => link['active'] == false);
        return ListView(
          cacheExtent: 720,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          children: [
            _RowCard(row, accounts: widget.accounts),
            _evidence(row),
            _SplitEvidence(
              row: row,
              accounts: widget.accounts,
              open: _openPart,
            ),
            if (canSplit)
              OutlinedButton(
                onPressed: () => _act(
                  _Split(api: session.api, row: row, accounts: splitAccounts),
                ),
                child: const _Label(
                  Icons.call_split_rounded,
                  'Разделить по счетам',
                ),
              ),
            if (canSplit || canUndo) const SizedBox(height: 8),
            if (canUndo)
              TextButton(
                onPressed: () => _act(
                  _Reason(
                    title: 'Отменить разделение',
                    description:
                        'Отменятся все части квитанции № ${row['id']}, включая платежи другим получателям. Если хотя бы одна часть уже была связана с журналом, отмена невозможна.',
                    save: (reason) => session.api.post('$path/undo-split', {
                      'revision': row['revision'],
                      'reason': reason,
                    }),
                  ),
                ),
                child: const _Label(Icons.undo_rounded, 'Отменить разделение'),
              ),
            for (final hold in _rows(row['holds']))
              _Hold(
                session: session,
                hold: hold,
                account: current,
                candidateId: widget.id,
                onOpen: _act,
                onEntry: _entry,
              ),
            for (final link in _rows(row['links'])) _link(row, link, account),
            if (row['source'] == 'cashier' &&
                row['status'] == 'conflict' &&
                row['entry_id'] != null &&
                remaining == 0)
              _Section('Проверьте изменение чека', [
                const Text(
                  'Касса изменила подтверждённую оплату. Сверьте чек и выписку. Если деньги поступили, сохраните зачисление с пояснением.',
                ),
                if (session.reconcile && session.correct)
                  FilledButton.tonal(
                    onPressed: () => _act(
                      _Reason(
                        title: 'Оставить зачисление',
                        description:
                            'Выписка подтверждает движение № ${row['entry_id']} на ${formatMoney(row['amount_cents'])}. Сумма банка останется прежней.',
                        save: (reason) => session.api.post('$path/verify', {
                          'revision': row['revision'],
                          'reason': reason,
                        }),
                      ),
                    ),
                    child: const _Label(
                      Icons.task_alt_rounded,
                      'Оставить зачисление по выписке',
                    ),
                  ),
              ], tint: AppTheme.orange(context)),
            if (pending &&
                !_unverifiedRecipient(row) &&
                remaining != 0 &&
                row['details']['missing_version_id'] == null &&
                (row['occurred_on'] ?? '').compareTo(widget.today) <= 0) ...[
              _Section('Подбор совпадений', [
                if (row['account_id'] == null)
                  _Choice<int>(
                    'Проверенный счёт получателя',
                    accounts,
                    accounts.containsKey(id) ? id : null,
                    (id) {
                      accountId = id;
                      parts.clear();
                      selectionChanged = false;
                      _reload();
                    },
                  ),
                if (possibleRepeat)
                  const _Cue(
                    'Возможный повтор. Сначала проверьте журнал. Если платёж уже учтён, повторно проводить его нельзя.',
                    warning: true,
                  )
                else if (row['status'] == 'conflict')
                  const _Cue(
                    'Нужна ручная проверка. Сравните реквизиты с выпиской и проверьте основание расхождения.',
                    warning: true,
                  )
                else if (account == null && row['account_id'] == null)
                  const _Cue(
                    'Выберите счёт по выписке. Затем проверьте совпадения.',
                  )
                else
                  const Text(
                    'Сверьте номер банка и контрагента. Одинаковая сумма и дата ещё не означают повтор.',
                  ),
                TextField(
                  controller: search,
                  textInputAction: TextInputAction.search,
                  maxLength: 150,
                  decoration: InputDecoration(
                    labelText: 'Номер, ЛС или контрагент',
                    counterText: '',
                    prefixIcon: IconButton(
                      tooltip: 'Искать совпадения',
                      icon: const Icon(Icons.search),
                      onPressed: _reload,
                    ),
                    suffixIcon: IconButton(
                      tooltip: 'Сбросить поиск',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        search.clear();
                        _reload();
                      },
                    ),
                  ),
                  onSubmitted: (_) => _reload(),
                ),
                if (account != null &&
                    session.reconcile &&
                    financeSyncFor(session.api) != null)
                  _selectionTools(row, account),
                if (selectionChanged && parts.isNotEmpty)
                  Column(
                    children: [
                      const Text(
                        'Выбранные данные изменились. Сверьте строки перед подтверждением.',
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          parts.clear();
                          selectionChanged = false;
                        }),
                        child: const Text('Сбросить подбор'),
                      ),
                    ],
                  ),
                if (parts.isNotEmpty) _selectionSummary(),
                if (candidates.isEmpty && entries.isEmpty)
                  const Text(
                    'Совпадений нет. Уточните поиск или проверьте реквизиты.',
                  ),
              ], icon: Icons.manage_search_rounded),
              if (candidates.isNotEmpty)
                ExpansionTile(
                  initiallyExpanded: candidates.length <= 6,
                  tilePadding: EdgeInsets.zero,
                  title: Text('Другие источники (${candidates.length})'),
                  subtitle:
                      session.reconcile &&
                          candidates.any((c) => _canAdd(row, c, account))
                      ? const Text(
                          'Отметьте строки одного платежа. В следующем окне можно уточнить доли.',
                        )
                      : null,
                  children: [
                    for (final c in candidates) _candidate(row, c, account),
                  ],
                ),
              if (entries.isNotEmpty)
                ExpansionTile(
                  initiallyExpanded: entries.length <= 6,
                  tilePadding: EdgeInsets.zero,
                  title: Text('Движения журнала (${entries.length})'),
                  subtitle: const Text(
                    'При связывании основная сумма не проводится повторно.',
                  ),
                  children: [
                    for (final e in entries) _journal(row, e, account),
                  ],
                ),
              if (candidates.length >= 100 || entries.length >= 100)
                const Text(
                  'Показаны первые 100 совпадений по разделу. Уточните поиск. Выбор сохраняется.',
                ),
              if (account != null && account['opening_date'] == null)
                const Text(
                  'Остаток не задан. Сначала подтвердите начальный остаток.',
                ),
              if (!_salary(row) &&
                  session.reconcile &&
                  session.post &&
                  account != null &&
                  account['opening_date'] != null) ...[
                if (remaining > 0 || row['source'] == 'statement') ...[
                  const SizedBox(height: 10),
                  if (entries.isNotEmpty || possibleRepeat)
                    OutlinedButton(
                      onPressed: () => _confirm(row, account),
                      child: const _Label(Icons.add_rounded, 'Новое движение'),
                    )
                  else
                    FilledButton(
                      onPressed: () => _confirm(row, account),
                      child: const _Label(Icons.add_rounded, 'Новое движение'),
                    ),
                  const SizedBox(height: 8),
                ],
              ],
              if (remaining < 0 && session.reconcile) ...[
                const Text(
                  'Возврат свяжите с исходным движением. Для закупок, выплат и переводов используйте готовую запись из соответствующего раздела.',
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (session.purchaseRead)
                      TextButton(
                        onPressed: () => _section('/finance/purchases'),
                        child: const _Label(
                          Icons.shopping_bag_outlined,
                          'Закупки',
                        ),
                      ),
                    if (session.payrollRead)
                      TextButton(
                        onPressed: () => _section('/finance/payroll'),
                        child: const _Label(Icons.payments_outlined, 'Выплаты'),
                      ),
                    if (session.canOpenAccounts)
                      TextButton(
                        onPressed: () => _section('/finance/accounts'),
                        child: const _Label(
                          Icons.swap_horiz_rounded,
                          'Счета и переводы',
                        ),
                      ),
                  ],
                ),
              ],
            ],
            if (session.reconcile &&
                !_qrPayment(row) &&
                !_hasSplit(row) &&
                pending &&
                (_canSplit(row) ||
                    (!hasParts &&
                        row['entry_id'] == null &&
                        (row['source'] == 'xls' ||
                            row['source'] == 'cashier'))))
              OutlinedButton(
                onPressed: () => _act(_Exclude(api: session.api, row: row)),
                child: const _Label(
                  Icons.person_outline_rounded,
                  'Платёж другому получателю',
                ),
              ),
            const SizedBox(height: 8),
            if (session.reconcile &&
                !_qrPayment(row) &&
                !_hasSplit(row) &&
                pending &&
                row['entry_id'] == null &&
                !hasParts &&
                !_unverifiedRecipient(row))
              TextButton(
                onPressed: () => _act(
                  _Reason(
                    title: 'Исключить строку № ${row['id']}',
                    description:
                        '${formatMoney(row['amount_cents'])}. Строка будет исключена из сверки без изменения остатка. Укажите, почему это повтор или ошибочная запись.',
                    save: (reason) => session.api.post('$path/ignore', {
                      'revision': row['revision'],
                      'reason': reason,
                    }),
                  ),
                ),
                child: const _Label(
                  Icons.block_rounded,
                  'Исключить с пояснением',
                ),
              ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _reload,
              icon: const Icon(Icons.refresh),
              label: const Text('Обновить операцию'),
            ),
          ],
        );
      },
    );
    if (!widget.standalone) return content;
    return _BankPage(
      api: session.api,
      keys: [financeReadKey(path, query: _params)],
      child: content,
    );
  }
}
