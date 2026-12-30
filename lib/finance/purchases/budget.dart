part of 'screens.dart';

const _budgetPath = '/purchases/budgets';

bool _budgetOffline(FinanceApi api) =>
    financeIsOffline(api) || financeSyncFor(api)?.denied == true;

class _Budgets extends StatefulWidget {
  const _Budgets(this.session);
  final _Session session;
  @override
  State<_Budgets> createState() => _BudgetsState();
}

class _BudgetsState extends State<_Budgets> with FinanceLiveState<_Budgets> {
  FinanceApi get api => widget.session.api;
  _Json? _data;
  Object? _error;
  String _query = '';
  int _serial = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final serial = ++_serial;
    if (financeSyncFor(api)?.denied == true) return;
    try {
      final data = await api.get(_budgetPath) as _Json;
      if (!mounted || serial != _serial) return;
      setState(() {
        _error = null;
        _data = data;
      });
    } catch (error) {
      if (!mounted || serial != _serial) return;
      setState(() {
        if (_mustHide(api, error)) _data = null;
        _error = error;
      });
    }
  }

  Future<void> _openForm({_Json? previous, _Json? exception}) async {
    if (_data == null || _budgetOffline(api)) return;
    await _open<_Json>(
      context,
      _BudgetForm(
        widget.session,
        _data!,
        previous: previous,
        exception: exception,
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(api, _load);
    final data = _data;
    final budgets = _rows(data?['budgets'])
        .where(
          (r) =>
              "${r['house_name']} ${r['article']} ${r['starts_on']} ${r['ends_on']}"
                  .toLowerCase()
                  .contains(_query),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Бюджеты домов'),
        actions: [
          IconButton(
            onPressed: _load,
            tooltip: 'Обновить бюджеты',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: data == null
          ? _Loading(_error, _load, api: api)
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(12),
                      itemCount: 1 + (budgets.isEmpty ? 1 : budgets.length),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              FinanceSyncBar(api: api),
                              if (_error != null)
                                _Hint(financeError(_error!), warning: true),
                              _Section(
                                'Лимит расходов по статье',
                                [
                                  const Text(
                                    'Период определяет дата «Нужно к» в смете. После покупки вместо занятого лимита учитывается факт за вычетом возвратов.',
                                  ),
                                  if (_rows(data['houses']).isEmpty)
                                    const Text(
                                      'Сначала добавьте дом на баланс УК.',
                                    )
                                  else
                                    FilledButton.icon(
                                      onPressed: _budgetOffline(api)
                                          ? null
                                          : () => _openForm(),
                                      icon: const Icon(Icons.add),
                                      label: const Text('Утвердить бюджет'),
                                    ),
                                  if (_budgetOffline(api))
                                    const Text(
                                      'Утверждение и разбор доступны при подключении к серверу.',
                                    ),
                                  TextField(
                                    onChanged: (value) => setState(
                                      () => _query = value.trim().toLowerCase(),
                                    ),
                                    decoration: const InputDecoration(
                                      prefixIcon: Icon(Icons.search),
                                      hintText: 'Дом, статья или год',
                                    ),
                                  ),
                                ],
                                icon: Icons.account_balance_wallet_outlined,
                              ),
                            ],
                          );
                        }
                        if (budgets.isEmpty) {
                          return PurchaseEmpty(
                            _query.isEmpty
                                ? 'Бюджетов пока нет'
                                : 'Статья не найдена',
                            _query.isEmpty
                                ? 'Задайте период и сумму для дома.'
                                : 'Проверьте адрес и название статьи.',
                          );
                        }
                        return _card(budgets[index - 1], data['today']);
                      },
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _card(_Json b, String today) {
    final free = b['available_cents'] as int;
    final history = _rows(b['history']);
    final exceptions = _rows(b['exceptions']);
    final overdue = exceptions
        .where(
          (e) =>
              e['review_on'] != null &&
              (e['review'] as Map).isEmpty &&
              (e['review_on'] as String).compareTo(today) < 0,
        )
        .length;
    return _Section(
      b['article'],
      [
        Text(b['house_name'], style: Theme.of(context).textTheme.titleSmall),
        Text(
          '${_day(b['starts_on'])} – ${_day(b['ends_on'])} · версия ${b['version']}',
        ),
        _Hint(
          free < 0
              ? 'Сверх бюджета · ${formatMoney(-free)}'
              : 'Свободно · ${formatMoney(free)}',
          warning: free < 0,
          icon: Icons.account_balance_wallet_outlined,
        ),
        LinearProgressIndicator(
          value: (1 - free / (b['amount_cents'] as int)).clamp(0, 1).toDouble(),
          borderRadius: BorderRadius.circular(5),
          minHeight: 7,
        ),
        Text('Утверждено · ${formatMoney(b['amount_cents'])}'),
        Text('Занято поручениями · ${formatMoney(b['held_cents'])}'),
        Text('Факт до возвратов · ${formatMoney(b['spent_cents'])}'),
        Text('Возвращено · ${formatMoney(b['refunded_cents'])}'),
        Text('Чистый расход · ${formatMoney(b['net_cents'])}'),
        Text('Утвердил · ${b['approver_name']}'),
        Text('Ответственный · ${b['responsible_name']}'),
        Text(b['reason']),
        if (overdue > 0) _Hint('Просрочен разбор · $overdue', warning: true),
        if (exceptions.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('Решения о превышении · ${exceptions.length}'),
            children: [for (final ex in exceptions) _decision(b, ex)],
          ),
        if (history.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Предыдущие версии'),
            children: [
              for (final entry in history)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    "Версия ${entry['version']} · ${formatMoney(entry['amount_cents'])}",
                  ),
                  subtitle: Text(
                    "${_day(entry['created_at'])} · ${entry['approver_name']}\nОтветственный · ${entry['responsible_name']}\n${entry['reason']}",
                  ),
                ),
            ],
          ),
        OutlinedButton.icon(
          onPressed: _budgetOffline(api) ? null : () => _openForm(previous: b),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Изменить бюджет'),
        ),
      ],
      icon: Icons.home_outlined,
      key: ValueKey(b['id']),
    );
  }

  Widget _decision(_Json b, _Json ex) {
    final review = ex['review'] as _Json;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            "Закупка № ${ex['purchase_id']} · ${formatMoney(ex['excess_cents'])}",
          ),
          Text(
            "${ex['kind'] == 'emergency' ? 'Аварийное решение' : 'Отдельное решение'} · ${_day(ex['date'])} · ${ex['name']}",
          ),
          Text(ex['reason']),
          if (review.isNotEmpty)
            Text(
              "Итог · ${review['name']} · ${_day(review['date'])}\n${review['reason']}",
            )
          else ...[
            if (ex['review_on'] != null)
              Text("Разобрать до ${_day(ex['review_on'])}"),
            OutlinedButton.icon(
              onPressed: _budgetOffline(api)
                  ? null
                  : () => _openForm(previous: b, exception: ex),
              icon: const Icon(Icons.task_alt),
              label: const Text('Записать итог разбора'),
            ),
          ],
          const Divider(),
        ],
      ),
    );
  }
}

class _BudgetForm extends StatefulWidget {
  const _BudgetForm(this.session, this.data, {this.previous, this.exception});
  final _Session session;
  final _Json data;
  final _Json? previous, exception;

  @override
  State<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<_BudgetForm>
    with FinanceLiveState<_BudgetForm> {
  FinanceApi get api => widget.session.api;
  _Json? get original => widget.previous;
  final _request = const Uuid().v4();
  late final _dayNow = DateTime.parse(widget.data['today']);
  late String from =
      original?['starts_on'] ?? _iso(DateTime(_dayNow.year, _dayNow.month));
  late String until =
      original?['ends_on'] ??
      _iso(DateTime(_dayNow.year, _dayNow.month + 1, 0));
  late int? house = original?['house_id'], person = original?['responsible_id'];
  late String article = original?['article'] ?? '';
  late String amount = original == null
      ? ''
      : _rubles(original!['amount_cents']);
  String reason = '';
  bool _stale = false;
  bool _denied = false;
  String? _checkError;

  int get _minimumCents => original == null
      ? 0
      : (original!['held_cents'] as int) + (original!['net_cents'] as int);

  bool _matches(_Json data) {
    if (original == null) return true;
    final current = _rows(
      data['budgets'],
    ).where((r) => r['id'] == original!['id']).firstOrNull;
    return current != null &&
        current['version'] == original!['version'] &&
        current['available_cents'] == original!['available_cents'] &&
        jsonEncode(current['exceptions']) ==
            jsonEncode(original!['exceptions']);
  }

  Future<void> _live() async {
    if (_budgetOffline(api)) {
      setState(() {});
      return;
    }
    try {
      final updated = await api.getFresh(_budgetPath) as _Json;
      if (mounted) {
        setState(() {
          _stale = !_matches(updated);
          _checkError = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _denied = _mustHide(api, error);
          _checkError = financeError(error);
        });
      }
    }
  }

  Future<_Json> _save() async {
    if (_budgetOffline(api) || _stale || _denied) {
      throw const _Validation('Обновите бюджет перед подтверждением.');
    }
    if (reason.trim().isEmpty) {
      throw _Validation(
        widget.exception != null
            ? 'Укажите итог разбора.'
            : 'Укажите основание утверждения бюджета.',
      );
    }
    if (widget.exception case final exception?) {
      final result = await api.post('$_budgetPath/${exception['id']}/review', {
        'reason': reason.trim(),
      });
      if (result is! _Json || result['actor_id'] is! int) {
        throw const _Validation('Обновите бюджет и проверьте результат.');
      }
      return result;
    }
    if (house == null ||
        person == null ||
        article.trim().isEmpty ||
        from.compareTo(until) > 0) {
      throw const _Validation('Укажите дом, статью, период и ответственного.');
    }
    final value = _amount(amount);
    if (value < _minimumCents) {
      throw const _Validation(
        'Сумма меньше уже занятых средств и чистого расхода.',
      );
    }
    final result = await api.post(_budgetPath, {
      'request_id': _request,
      if (original != null) 'previous_id': original!['id'],
      'version': original?['version'] ?? 0,
      'house_id': house,
      'article': article.trim(),
      'starts_on': from,
      'ends_on': until,
      'amount_cents': value,
      'responsible_id': person,
      'reason': reason.trim(),
    });
    if (result is! _Json || result['version'] is! int || result['id'] is! int) {
      throw const _Validation(
        'Обновите список и проверьте, сохранилась ли версия.',
      );
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(api, _live);
    final review = widget.exception;
    if (_denied) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Доступ к бюджету изменился.')),
      );
    }
    final houses = {
      for (final h in _rows(widget.data['houses']))
        h['id'] as int: h['name'] as String,
    };
    final people = {
      for (final h in _rows(widget.data['people']))
        h['id'] as int: '${h['name']} · № ${h['id']}',
    };
    return _FormPage(
      review != null
          ? 'Разбор превышения'
          : original == null
          ? 'Бюджет дома'
          : 'Новая версия бюджета',
      [
        FinanceSyncBar(api: api),
        if (_stale)
          const _Hint(
            'Бюджет изменился. Сохраните введённый текст и откройте актуальную версию.',
            warning: true,
          ),
        if (_checkError != null) _Hint(_checkError!, warning: true),
        _Section(
          review != null
              ? 'Закупка № ${review['purchase_id']}'
              : 'Статья и период',
          [
            if (original == null) ...[
              _Choice<int>(
                'Дом',
                house,
                houses,
                (v) => setState(() => house = v),
              ),
              _Field(
                'Статья расходов',
                article,
                (v) => article = v,
                helper:
                    'Например, ремонт лифтов. Одна статья на дом не может иметь пересекающиеся периоды.',
              ),
              _Date('Начало', from, (v) => setState(() => from = v)),
              _Date('Окончание', until, (v) => setState(() => until = v)),
              const _Hint(
                'В первый бюджет за период войдут ранее согласованные закупки дома без статьи. Период берётся из даты «Нужно к».',
              ),
            ] else ...[
              Text('${original!['house_name']} · $article'),
              Text(
                '${_day(from)} – ${_day(until)} · версия ${original!['version']}',
              ),
            ],
            if (review == null) ...[
              _Field(
                'Сумма бюджета',
                amount,
                (v) => amount = v,
                money: true,
                minimumCents: _minimumCents,
              ),
              _Choice<int>(
                'Ответственный',
                person,
                people,
                (v) => setState(() => person = v),
              ),
              _Field(
                'Основание',
                reason,
                (v) => reason = v,
                lines: 2,
                helper: 'Укажите документ или причину изменения лимита.',
              ),
            ] else ...[
              Text("Превышение · ${formatMoney(review['excess_cents'])}"),
              Text(review['reason']),
              _Field(
                'Итог разбора',
                reason,
                (v) => reason = v,
                lines: 3,
                helper: 'Что проверили и какое решение приняли?',
              ),
            ],
          ],
          icon: Icons.account_balance_wallet_outlined,
        ),
      ],
      review != null
          ? 'Сохранить итог'
          : original == null
          ? 'Утвердить бюджет'
          : 'Утвердить новую версию',
      _budgetOffline(api) || _stale || _checkError != null ? null : _save,
      info: _budgetOffline(api)
          ? 'Для подтверждения нужна связь с сервером.'
          : null,
    );
  }
}
