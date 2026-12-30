part of 'purchases.dart';

class _Decision extends StatefulWidget {
  const _Decision(this.scope, this.code);
  final AdvanceScope scope;
  final String code;
  @override
  State<_Decision> createState() => _DecisionState();
}

class _DecisionState extends State<_Decision> {
  AdvanceScope get s => widget.scope;
  String get op => widget.code;
  _Map get p => s.purchase!;
  _Map get ctx => s.contextData;
  _Map get data => _map(p['data']);
  _Map get panel => _panel(s);
  _Map get order => _map(s.state['order']);
  String get today => ctx['today'];
  late String method = data['method'];
  late int buyer = p['buyer_id'];
  late List<_Line> rows = _list(data['items']).map(_Line.new).toList();
  late String issue = data['needed_on'].compareTo(today) < 0
      ? today
      : data['needed_on'];
  late String deadline = data['deadline'] ?? issue;
  String? report, back, message;
  int? account, file;
  bool batch = false, editing = false, uploading = false, checked = false;
  String reason = '', exception = '', number = '', storage = '', extra = '';
  late String signed = today;
  final tranches = <_Map>[];
  final selected = <int>{};
  final choices = <int, int>{};
  List<_Map>? others;
  bool get application => panel['mode'] == 'application' && method == 'cash';
  bool get verify => op == 'sign' && order['kind'] == 'statement';
  bool get personal => method == 'personal';
  bool get attached => const ['acknowledge', 'sign', 'correct'].contains(op);
  int get total => _total(rows);
  late final grouped = <int, List<_Map>>{};
  @override
  void initState() {
    super.initState();
    for (final b in _list(panel['budgets'])) {
      (grouped[b['house_id']] ??= []).add(b);
    }
    for (final entry in grouped.entries) {
      if (entry.value.length == 1) choices[entry.key] = entry.value.first['id'];
    }
    if (op == 'batch') _load();
    if (verify) file = s.state['application']?['file_id'];
  }

  Future<void> _load() async {
    try {
      final r = await s.api.get('/purchases/batch');
      if (!mounted) return;
      setState(() {
        others = _list(r)
            .where(
              (e) =>
                  e['purchase_id'] != p['id'] &&
                  e['method'] == s.state['method'],
            )
            .toList();
        message = null;
      });
    } catch (e) {
      if (mounted) setState(() => message = _error(e));
    }
  }

  Future<void> _file() async {
    if (uploading) return;
    setState(() => uploading = true);
    try {
      if (verify) {
        await s.api.save(
          '/files/$file',
          s.state['application']?['filename'] ?? 'Заявление-${p['id']}.pdf',
        );
      } else {
        final id = await s.upload('order');
        if (mounted && id != null) file = id;
      }
    } catch (e) {
      if (mounted) message = _error(e);
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  String get title =>
      _why[op] ??
      switch (op) {
        'approve' => 'Согласование',
        'submit' => 'Заявление руководителю',
        'confirm' => 'Новые условия',
        'batch' => 'Сводный приказ',
        'sign' => verify ? 'Проверка резолюции' : 'Регистрация подписи',
        'acknowledge' => 'Заявление получателя',
        _ => 'Решение',
      };
  String get label => switch (op) {
    'approve' => 'Согласовать ${_money(total)}',
    'submit' => 'Отправить заявление',
    'confirm' => 'Принимаю изменения',
    'batch' => 'Выпустить один приказ',
    'sign' => verify ? 'Подтвердить основание' : 'Зарегистрировать скан',
    'acknowledge' => 'Передать на проверку',
    _ => title,
  };
  Future<void> _save() async {
    final body = <String, dynamic>{};
    if (op == 'submit') {
      _check(
        _list(panel['similar']).isEmpty || reason.trim().isNotEmpty,
        'Объясните, почему нужна ещё одна заявка.',
      );
      if (reason.trim().isNotEmpty) body['duplicate_reason'] = reason.trim();
    }
    if (_why.containsKey(op)) {
      _check(reason.trim().isNotEmpty, 'Укажите причину решения.');
      body['reason'] = reason.trim();
    }
    if (op == 'approve') {
      _check(
        personal || account != null,
        'Выберите кассу или счёт организации.',
      );
      _check(
        buyer != ctx['user_id'],
        'Для выдачи себе требуется другой согласующий.',
      );
      _check(
        choices.length == grouped.length,
        'Выберите статью для каждого дома.',
      );
      _check(
        !editing || reason.trim().isNotEmpty,
        'Укажите причину изменения сметы.',
      );
      body.addAll({
        if (!personal) 'account_id': account,
        'buyer_id': buyer,
        'method': method,
        'deadline': deadline,
        'issue_due': issue,
        if (report != null) 'report_due': report,
        if (back != null) 'return_due': back,
        'reason': reason.trim(),
        'batch': batch,
        if (editing) 'items': [for (final row in rows) row.build()],
        'limit_cents': total,
        'budgets': [
          for (final row in _list(panel['budgets']))
            if (choices[row['house_id']] == row['id'])
              {
                'budget_id': row['id'],
                'version': row['version'],
                'available_cents': row['available_cents'],
              },
        ],
        if (exception.trim().isNotEmpty) 'exception_reason': exception.trim(),
        if (tranches.isNotEmpty)
          'tranches': [
            for (final t in tranches)
              {'amount_cents': _price(t['amount']), 'issue_due': t['due']},
          ],
      });
    }
    if (op == 'batch') {
      _check(selected.isNotEmpty, 'Добавьте ещё одну заявку из списка.');
      body['others'] = [
        for (final entry in others!)
          if (selected.contains(entry['purchase_id']))
            {'purchase_id': entry['purchase_id'], 'version': entry['version']},
      ];
    }
    if (attached) {
      _check(
        file != null && checked,
        'Проверьте подписанный экземпляр и подтвердите сверку.',
      );
      body['file_id'] = file;
      if (op == 'correct') {
        _check(number.trim().isNotEmpty, 'Укажите номер исправления.');
        body['number'] = number.trim();
      } else {
        _check(storage.trim().isNotEmpty, 'Укажите место хранения оригинала.');
        body.addAll({'signed_on': signed, 'storage': storage.trim()});
      }
    }
    if (op == 'exception') body['amount_cents'] = _price(extra);
    final reply = await s.command('purchases.$op', body);
    _check(
      reply['purchase']?['id'] == p['id'],
      'Сервер не подтвердил решение. Проверьте карточку.',
    );
  }

  List<Widget> _approval(BuildContext context) {
    final accounts = _list(ctx['accounts']).where((a) => a['kind'] == method);
    final people = <int, String>{
      p['buyer_id']: data['buyer_name'] ?? 'Получатель',
      for (final r in _list(panel['buyers'] ?? ctx['people']))
        if (r['id'] != ctx['user_id']) r['id']: r['name'],
    };
    final dueDefault = 'По правилам организации';
    return [
      _Section('Условия поручения', Icons.assignment_ind_outlined, [
        _pick<int>(
          'Получатель',
          buyer,
          people,
          (id) => setState(() => buyer = id),
        ),
        _pick<String>(
          'Способ',
          method,
          _methods,
          (v) => setState(() {
            method = v;
            account = null;
            batch = false;
            tranches.clear();
          }),
        ),
        if (!personal) ...[
          if (accounts.isEmpty)
            const Text(
              'Подходящего источника нет. Проверьте настройки счетов.',
            ),
          _pick<int>('Источник выдачи', account, {
            for (final r in accounts) r['id']: r['name'],
          }, (id) => setState(() => account = id)),
          _date(
            context,
            'Выдать до',
            issue,
            (v) => setState(() => issue = v),
            from: today,
          ),
        ],
        _date(
          context,
          'Использовать до',
          deadline,
          (v) => setState(() => deadline = v),
          from: today,
        ),
        _date(
          context,
          report == null ? 'Отчёт · $dueDefault' : 'Отчёт до',
          report,
          (v) => setState(() => report = v),
          from: deadline,
        ),
        _date(
          context,
          back == null ? 'Возврат · $dueDefault' : 'Вернуть до',
          back,
          (v) => setState(() => back = v),
          from: deadline,
        ),
        if (application)
          const Text(
            'Основание — заявление самого получателя с резолюцией. Приказ не создаётся.',
          )
        else if (!personal) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Включить в сводный приказ'),
            subtitle: const Text(
              'После согласования выберите остальные заявки.',
            ),
            value: batch,
            onChanged: (v) => setState(() => batch = v),
          ),
          for (final (i, t) in tranches.indexed) ...[
            _field(
              'Выдача ${i + 1}, ₽',
              t['amount'],
              (v) => t['amount'] = v,
              number: true,
              key: ObjectKey(t),
            ),
            _date(
              context,
              'Срок выдачи',
              t['due'],
              (v) => setState(() => t['due'] = v),
              from: today,
              until: issue,
            ),
          ],
          _button(
            tranches.isEmpty ? 'Разделить выдачу' : 'Добавить выдачу',
            Icons.add_card_outlined,
            () => setState(() {
              if (tranches.isEmpty) tranches.add({'amount': '', 'due': issue});
              tranches.add({'amount': '', 'due': issue});
            }),
          ),
          if (tranches.isNotEmpty)
            _button(
              'Одна выдача',
              Icons.remove_circle_outline,
              () => setState(tranches.clear),
            ),
        ] else
          const Text(
            'Покупка за личные средства. Возмещение проводится после проверки отчёта.',
          ),
      ]),
      if (grouped.isNotEmpty)
        _Section('Бюджет дома', Icons.account_balance_wallet_outlined, [
          for (final e in grouped.entries) ...[
            Text(e.value.first['house_name']),
            _pick<int>('Статья', choices[e.key], {
              for (final r in e.value) r['id']: r['article'],
            }, (id) => setState(() => choices[e.key] = id)),
            for (final r in e.value)
              if (r['id'] == choices[e.key])
                Text(
                  "Свободно · ${_money(r['available_cents'])} · версия ${r['version']}",
                ),
          ],
          if (panel['can_exceed'] == true && panel['budget_rule'] != 'block')
            _field(
              'Решение о превышении',
              exception,
              (v) => exception = v,
              lines: 2,
              hint:
                  'Только если лимита статьи не хватает. Объясните, почему разрешаете превышение.',
            )
          else
            const Text('Превышение недоступно. Запросите пересмотр лимита.'),
        ]),
      _Section('Смета и резолюция', Icons.fact_check_outlined, [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Уточнить позиции'),
          value: editing,
          subtitle: const Text(
            'Оригинал сохранится. Изменения подтвердит получатель.',
          ),
          onChanged: (v) => setState(() {
            editing = v;
            if (!v) rows = _list(data['items']).map(_Line.new).toList();
          }),
        ),
        _field(
          'Причина или резолюция',
          reason,
          (v) => reason = v,
          lines: 3,
          hint:
              'Обязательна при изменении сметы, получателя, способа или сроков.',
        ),
      ]),
      if (editing)
        _Lines(
          rows,
          () => setState(() {}),
          both: (panel['function'] ?? ctx['function']) == 'both',
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final why = _why.containsKey(op);
    final issueAmount = p['limit_cents'] ?? data['total_cents'];
    return _Form(
      title,
      [
        _Section(
          s.state['number'] ?? 'Заявка № ${p['id']}',
          Icons.request_quote_outlined,
          [
            Text("${data['purpose']} · ${_money(issueAmount)}"),
            Text("${data['buyer_name']} · ${data['object_name']}"),
            if (const ['submit', 'confirm', 'approve'].contains(op))
              for (final row in _list(data['items']))
                Text(
                  "${row['name']} · ${row['qty']} ${row['unit']} × ${_money(row['price_cents'])}",
                ),
            if (op == 'submit') ...[
              Text(
                "Нужно к ${_day(data['needed_on'])} · ${_methods[data['method']]}",
              ),
              if (_list(panel['similar']).isNotEmpty)
                _field(
                  'Почему нужна ещё одна заявка',
                  reason,
                  (v) => reason = v,
                  lines: 2,
                ),
            ],
            if (op == 'confirm') ...[
              Text(
                'Исходная смета · ${_money(p['statement']?['total_cents'])}',
              ),
              Text(
                'Условия · ${p['decision']?['reason']}\n${_methods[data['method']]} · до ${_day(p['deadline'])}',
              ),
            ],
            if (op == 'revoke')
              Text(
                order['kind'] == 'batch'
                    ? 'Отзыв аннулирует весь свод и снимет резерв всех строк.'
                    : 'Неиспользованный резерв вернётся в доступный остаток.',
              ),
            if (op == 'reissue')
              const Text(
                'Старый номер останется в архиве. Новый бланк нужно подписать заново.',
              ),
            if (op == 'exception')
              _field(
                'Сумма с перерасходом, ₽',
                extra,
                (v) => extra = v,
                number: true,
              ),
            if (why)
              _field('Причина решения', reason, (v) => reason = v, lines: 3),
          ],
        ),
        if (op == 'approve') ..._approval(context),
        if (op == 'batch')
          _Section('Добавить к своду', Icons.layers_outlined, [
            const Text(
              'Показаны одобренные вами заявки с тем же способом выдачи. Проверьте получателей и суммы.',
            ),
            if (others == null && message == null)
              const LinearProgressIndicator(),
            if (others?.isEmpty == true)
              const Text('Других заявок для свода пока нет.'),
            for (final e in others ?? <_Map>[])
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text("${e['number']} · ${e['buyer_name']}"),
                subtitle: Text(
                  "${_money(e['amount_cents'])} · до ${_day(e['issue_due'])}",
                ),
                value: selected.contains(e['purchase_id']),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    selected.add(e['purchase_id']);
                  } else {
                    selected.remove(e['purchase_id']);
                  }
                }),
              ),
            Text(
              "Сумма свода · ${_money((others ?? <_Map>[]).where((r) => selected.contains(r['purchase_id'])).fold<int>(issueAmount, (sum, e) => sum + (e['amount_cents'] as int)))}",
            ),
          ]),
        if (attached)
          _Section('Бумажный оригинал', Icons.draw_outlined, [
            if (op == 'correct')
              _field('Номер исправления', number, (v) => number = v)
            else ...[
              _date(
                context,
                'Дата подписи',
                signed,
                (v) => setState(() => signed = v),
                until: today,
              ),
              _field(
                'Место хранения',
                storage,
                (v) => storage = v,
                hint: 'Например, сейф бухгалтерии, папка № 3.',
              ),
            ],
            if (order['kind'] == 'batch')
              Text(
                "Подпись относится ко всему своду · заявок ${order['cards']}. Сверьте каждую строку в печатной форме.",
              ),
            _button(
              verify
                  ? 'Скачать заявление'
                  : file == null
                  ? 'Приложить подписанный скан'
                  : 'Заменить скан № $file',
              Icons.file_present_outlined,
              uploading ? null : _file,
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: checked,
              title: Text(
                verify
                    ? 'Сверил заявление получателя и разрешительную резолюцию'
                    : 'Подтверждаю подпись и соответствие оригиналу',
              ),
              onChanged: (v) => setState(() => checked = v == true),
            ),
          ]),
        if (message != null) Text(message!),
      ],
      label,
      uploading ? null : _save,
    );
  }
}

class _Numbering extends StatefulWidget {
  const _Numbering(this.scope);
  final AdvanceScope scope;

  @override
  State<_Numbering> createState() => _NumberingState();
}

class _NumberingState extends State<_Numbering> {
  String series = 'ПД', number = '', reason = '';

  Future<void> _submit() async {
    final last = int.tryParse(number.trim());
    _check(
      last != null && last > 0 && last <= 99999999 && reason.trim().isNotEmpty,
      'Укажите последний номер и основание для продолжения серии.',
    );
    final reply = await widget.scope.command('purchases.numbering', {
      'series': series,
      'last_number': last,
      'reason': reason.trim(),
    });
    _check(
      reply['result']?['last_number'] == last,
      'Сервер не подтвердил номер. Проверьте журнал.',
    );
  }

  @override
  Widget build(BuildContext context) => _Form(
    'Продолжить нумерацию',
    [
      _Section('Начало серии', Icons.pin_outlined, [
        const Text(
          'Только до первой регистрации в текущем году. Укажите последний номер из прежнего журнала. После подтверждения изменить его нельзя.',
        ),
        _pick<String>('Серия', series, const {
          'ПД': 'Приказы',
          'ЗП': 'Заявки',
        }, (v) => setState(() => series = v)),
        _field('Последний номер', number, (v) => number = v, number: true),
        _field('Основание', reason, (v) => reason = v, lines: 2),
      ]),
    ],
    'Подтвердить серию',
    _submit,
  );
}
