part of 'bank.dart';

const _titles = {
  'prepare': 'Подготовить поручение',
  'statement': 'Строка выписки',
  'reject': 'Отказ банка',
  'recheck': 'Повторная проверка',
  'execute': 'Сопоставить списание',
  'document': 'Документ об исполнении',
  'confirm': 'Независимая проверка',
  'verify': 'Сверка с выпиской',
  'return': 'Возврат на счёт',
};

Future<void> _edit(
  BuildContext context,
  AdvanceScope scope,
  String action, {
  _Map order = const {},
  _Map fact = const {},
  int amount = 0,
}) async {
  final text = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _Editor(
      scope: scope,
      action: action,
      order: order,
      fact: fact,
      amount: amount,
    ),
  );
  if (context.mounted && text != null) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.scope,
    required this.action,
    required this.order,
    required this.fact,
    required this.amount,
  });
  final AdvanceScope scope;
  final String action;
  final _Map order, fact;
  final int amount;
  @override
  State<_Editor> createState() => _EditorState();
}

String _rub(int cents) =>
    '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';

class _EditorState extends State<_Editor> with AdvanceEditor<_Editor> {
  AdvanceScope get scope => widget.scope;
  _Map get order => widget.order;
  _Map get fact => widget.fact;
  _Map get p => scope.purchase!;
  String get action => widget.action;
  _Map get panel => _map(_map(p['panels'])['bank']);
  List<_Map> get accounts => _list(panel['accounts']);
  bool get reimbursement => p['status'] == 'reimbursement';
  bool get fixedAccount =>
      order.isNotEmpty || action == 'prepare' && !reimbursement;
  late int? account =
      order['account_id'] ??
      (accounts.any((a) => a['id'] == p['account_id'])
          ? p['account_id']
          : accounts.firstOrNull?['id']);
  late String date = scope.contextData['today'];
  late String amount = widget.amount == 0 ? '' : _rub(widget.amount);
  String reference = '',
      payer = '',
      purpose = '',
      reason = '',
      manualEntry = '',
      side = 'out';
  int? file;
  _Map? line, fee;
  bool external = false, busy = false, checked = false;
  String? error;

  Future<void> _upload() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final id = await scope.upload('bank');
      if (!mounted) return;
      if (id != null) {
        setState(() {
          file = id;
          checked = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = _error(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _pick(String kind) async {
    final result = await showModalBottomSheet<_Map>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _Lines(scope: scope, account: account!, kind: kind),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (kind == 'fee') {
        fee = result;
      } else {
        if (result['id'] != line?['id']) {
          fee = null;
          manualEntry = '';
        }
        line = result;
      }
      checked = false;
      error = null;
    });
  }

  _Map _body() {
    void need(bool ok, String text) {
      if (!ok) throw AdvanceException(text);
    }

    final cents = parseMoney(amount);
    final decision = action == 'reject' || action == 'recheck';
    if (!decision) {
      need(
        cents != null && cents > 0,
        'Укажите положительную сумму с точностью до копейки.',
      );
    }
    if (decision || action == 'return') {
      need(reason.trim().isNotEmpty, 'Укажите основание.');
    }
    if (!decision && action != 'prepare') {
      need(checked, 'Проверьте реквизиты и отметьте сверку.');
    }
    if (['statement', 'document'].contains(action)) {
      need(file != null, 'Приложите банковский документ.');
      need(
        reference.trim().isNotEmpty &&
            payer.trim().isNotEmpty &&
            purpose.trim().isNotEmpty,
        'Перенесите номер, контрагента и назначение из документа.',
      );
    }
    if (['execute', 'verify', 'return'].contains(action)) {
      need(line != null, 'Выберите строку выписки.');
    }
    if (action == 'prepare') {
      need(cents! <= widget.amount, 'Проверьте остаток по заявке.');
      need(
        !external || reference.trim().isNotEmpty,
        'Введите номер зарегистрированного поручения.',
      );
    }
    if (manualEntry.isNotEmpty) {
      need((int.tryParse(manualEntry) ?? 0) > 0, 'Проверьте номер журнала.');
    }
    return {
      if (order.isNotEmpty && action != 'return') 'order_id': order['id'],
      if (['prepare', 'return', 'statement'].contains(action))
        'account_id': account,
      if (!decision && action != 'verify') 'amount_cents': cents,
      if (decision || action == 'return') 'reason': reason.trim(),
      if (!decision && action != 'prepare') 'checked': checked,
      if (line != null) 'candidate_id': line!['id'],
      if (fee != null) 'fee_candidate_id': fee!['id'],
      if (action == 'return' && fact.isNotEmpty)
        'original_entry_id': fact['entry_id'],
      if (action == 'verify') 'entry_id': fact['entry_id'],
      if (action == 'execute' && manualEntry.isNotEmpty)
        'entry_id': int.parse(manualEntry),
      if (action == 'prepare') ...{
        'kind': reimbursement ? 'reimburse' : 'issue',
        if (external) ...{'external_number': reference.trim(), 'date': date},
      },
      if (action == 'document' || action == 'statement') ...{
        'reference': reference.trim(),
        'date': date,
        'purpose': purpose.trim(),
        if (action == 'document') ...{
          'currency': 'RUB',
          'buyer_name': payer.trim(),
        } else ...{
          'payer': payer.trim(),
          'side': side,
        },
      },
      if (file != null && (action != 'prepare' || external)) 'file_id': file,
    };
  }

  Future<void> _save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final response = await scope.command(
        'bank.${action == 'confirm' ? 'execute' : action}',
        _body(),
      );
      if (!mounted) return;
      final data = _map(response['result']);
      Navigator.pop(
        context,
        data['review'] ??
            switch (action) {
              'prepare' => 'Поручение сохранено. Исполните его в банке.',
              'statement' =>
                data['duplicate'] == true
                    ? 'Эта строка уже есть в выписке.'
                    : 'Строка добавлена. Откройте поручение для сверки.',
              'document' =>
                'Передайте документ другому сотруднику для проверки.',
              'confirm' => 'Исполнение учтено. Сверьте его с полной выпиской.',
              'reject' => 'Ожидание снято. История сохранена.',
              'verify' => 'Выписка сверена без повторного списания.',
              'recheck' => 'Проверка сохранена. Выберите строку выписки.',
              'return' => 'Возврат подтверждён. Остаток пересчитан.',
              _ => 'Исполнение подтверждено банком.',
            },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          error = _error(e);
          busy = false;
        });
      }
    }
  }

  Widget _field(
    String label,
    ValueChanged<String> set, {
    String initial = '',
    String? hint,
    bool money = false,
    Object? fieldKey,
  }) {
    return TextFormField(
      key: ValueKey(fieldKey ?? label),
      initialValue: initial,
      enabled: !busy,
      maxLines: money ? 1 : null,
      keyboardType: money
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        helperMaxLines: 6,
        suffixText: money ? '₽' : null,
      ),
      onChanged: (v) => setState(() {
        set(v);
        checked = false;
      }),
    );
  }

  Future<void> _day() async {
    final today = DateTime.parse(scope.contextData['today']);
    final chosen = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(date),
      firstDate: DateTime(1990),
      lastDate: today,
    );
    if (mounted && chosen != null) {
      setState(() {
        date = chosen.toIso8601String().substring(0, 10);
        checked = false;
      });
    }
  }

  Widget _pickButton(String kind, _Map? selection, String label) => _Action(
    selection == null
        ? label
        : '№ ${selection['reference']} · ${_date(selection['date'])} · ${formatMoney(selection['amount_cents'])}',
    Icons.find_in_page_outlined,
    busy || account == null ? null : () => _pick(kind),
  );

  @override
  Widget build(BuildContext context) {
    final prepare = action == 'prepare',
        statement = action == 'statement',
        document = action == 'document';
    final decision = action == 'reject' || action == 'recheck';
    final entry = line?['entry_id'];
    final cents = parseMoney(amount);
    final mismatch =
        line != null && (line!['amount_cents'] as int).abs() != cents;
    final payee = panel['buyer_name'];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Text(
                _titles[action]!,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (payee != null)
                Text(payee, style: Theme.of(context).textTheme.titleMedium),
              if (order.isNotEmpty)
                SelectableText('№ ${order['number']} · ${order['purpose']}'),
              if (fixedAccount)
                Text(
                  'Счёт · ${accounts.where((a) => a['id'] == account).firstOrNull?['name'] ?? 'Не назначен'}',
                )
              else
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: account,
                  items: [
                    for (final a in accounts)
                      DropdownMenuItem<int>(
                        value: a['id'],
                        child: Text(a['name'], overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (v) => setState(() {
                          account = v;
                          line = null;
                          fee = null;
                          checked = false;
                        }),
                  decoration: const InputDecoration(
                    labelText: 'Расчётный счёт',
                  ),
                ),
              if (prepare) ...[
                const _Hint(
                  'Создайте проект 0401060 или внесите номер уже оформленного поручения. Списания пока не будет.',
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: external,
                  title: const Text('Уже оформлено в банке'),
                  onChanged: busy ? null : (v) => setState(() => external = v!),
                ),
              ],
              if (statement) ...[
                const _Hint(
                  'Перенесите одну строку из полной выписки. После сохранения выберите её при сверке.',
                ),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: side,
                  items: const [
                    DropdownMenuItem(value: 'out', child: Text('Списание')),
                    DropdownMenuItem(value: 'fee', child: Text('Комиссия')),
                    DropdownMenuItem(value: 'in', child: Text('Возврат')),
                  ],
                  onChanged: busy
                      ? null
                      : (v) => setState(() {
                          side = v!;
                          checked = false;
                        }),
                  decoration: const InputDecoration(labelText: 'Вид операции'),
                ),
              ],
              if (action == 'return')
                _Hint(
                  fact.isEmpty
                      ? 'Укажите в назначении «Возврат» и номер основания ${panel['basis_number']}. При отмене покупки нужен нулевой отчёт.'
                      : 'Возврат банка должен содержать номер исходной операции ${fact['reference']}.',
                ),
              if (action == 'document')
                const _Hint(
                  'Нужен документ банка об исполнении. Другой сотрудник проверит его независимо. Затем понадобится полная выписка.',
                ),
              if (action == 'confirm')
                const _Hint(
                  'Убедитесь, что банк исполнил поручение. Списание будет учтено сейчас. Затем сверьте его с выпиской.',
                ),
              if (action == 'confirm')
                Text(
                  'Документ № ${order['document']['reference']} от ${_date(order['document']['date'])} · ${formatMoney(widget.amount)}',
                ),
              if (statement || document || external) ...[
                _Action(
                  'Дата · ${_date(date)}',
                  Icons.event_outlined,
                  busy ? null : _day,
                ),
                _field(
                  external ? 'Номер поручения' : 'Идентификатор банка',
                  (v) => reference = v,
                  initial: reference,
                ),
              ],
              if (statement || document) ...[
                _field(
                  document ? 'Получатель' : 'Контрагент',
                  (v) => payer = v,
                  hint: 'Точное наименование или ФИО из документа',
                ),
                _field('Назначение платежа', (v) => purpose = v),
              ],
              if (!decision && !['verify', 'confirm'].contains(action))
                _field(
                  'Сумма',
                  (v) => amount = v,
                  initial: amount,
                  money: true,
                  hint: action == 'execute'
                      ? 'Допустима частичная сумма без комиссии'
                      : null,
                ),
              if (['execute', 'verify', 'return'].contains(action)) ...[
                _pickButton(
                  action == 'return' ? 'in' : 'out',
                  line,
                  'Выбрать строку выписки',
                ),
                if (entry != null)
                  Text(
                    'Движение № $entry будет использовано повторно без изменения остатка банка.',
                  ),
                if (mismatch)
                  const _Hint(
                    'Сумма отличается от выписки. Проверьте сумму исполнения.',
                    alert: true,
                  ),
                if (action == 'execute' && line != null && entry == null)
                  _field(
                    'Движение в журнале',
                    (v) => manualEntry = v.trim(),
                    fieldKey: line?['id'],
                    hint: 'Только если списание уже занесли вручную',
                  ),
              ],
              if (action == 'execute' || action == 'confirm') ...[
                _pickButton('fee', fee, 'Добавить комиссию из выписки'),
                if (fee != null)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => setState(() {
                            fee = null;
                            checked = false;
                          }),
                    child: const Text('Убрать комиссию'),
                  ),
              ],
              if (statement || document || external)
                _Action(
                  file == null
                      ? 'Прикрепить документ'
                      : 'Документ № $file · заменить',
                  Icons.attachment,
                  busy ? null : _upload,
                ),
              if (decision || action == 'return')
                _field(
                  'Основание',
                  (v) => reason = v,
                  hint: 'Без номеров карт и полных реквизитов',
                ),
              if (decision)
                _Hint(
                  action == 'reject'
                      ? 'Снимется только неисполненная часть. Проведённые суммы сохранятся.'
                      : 'Сверьте получателя и актуальные реквизиты. Платёж не будет проведён.',
                ),
              if (!decision && !prepare) ...[
                if (action == 'confirm' || action == 'execute')
                  _Hint(
                    'После подтверждения изменится сальдо сотрудника. Комиссия учитывается отдельно. Наличные не изменятся.',
                  ),
                if (action == 'verify')
                  const _Hint(
                    'Добавится связь с выпиской без нового списания.',
                  ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: checked,
                  title: const Text('Данные сверены с банком'),
                  subtitle: const Text(
                    'Реквизиты, сумма в рублях, дата и назначение',
                  ),
                  onChanged: busy ? null : (v) => setState(() => checked = v!),
                ),
              ],
              if (error != null) _Hint(error!, alert: true),
              if (busy) const LinearProgressIndicator(),
              _Action(
                switch (action) {
                  'prepare' =>
                    external ? 'Зарегистрировать поручение' : 'Создать проект',
                  'execute' =>
                    mismatch
                        ? 'Передать на проверку'
                        : 'Подтвердить исполнение',
                  'document' => 'Передать на проверку',
                  'verify' => 'Связать без списания',
                  'statement' => 'Сохранить строку',
                  'return' => 'Подтвердить возврат',
                  'reject' => 'Подтвердить отказ',
                  _ => 'Подтвердить проверку',
                },
                Icons.check_circle_outline,
                busy ? null : _save,
                primary: true,
              ),
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(context),
                child: const Text('Отмена'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Lines extends StatefulWidget {
  const _Lines({
    required this.scope,
    required this.account,
    required this.kind,
  });
  final AdvanceScope scope;
  final int account;
  final String kind;
  @override
  State<_Lines> createState() => _LinesState();
}

class _LinesState extends State<_Lines> {
  String q = '';
  Future<dynamic> _load() => widget.scope.api.get(
    '/bank/lines',
    query: {
      'purchase_id': widget.scope.purchase!['id'],
      'account_id': widget.account,
      'side': widget.kind,
      if (q.trim().isNotEmpty) 'q': q.trim(),
    },
  );
  late Future<dynamic> rows = _load();
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(switch (widget.kind) {
              'fee' => 'Комиссии',
              'in' => 'Возвраты',
              _ => 'Исходящие платежи',
            }, style: Theme.of(context).textTheme.titleLarge),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Точный номер банка',
              ),
              onChanged: (v) => q = v,
              onSubmitted: (_) => setState(() => rows = _load()),
            ),
            _Action(
              'Найти в выписке',
              Icons.search,
              () => setState(() => rows = _load()),
            ),
            FutureBuilder<dynamic>(
              future: rows,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const LinearProgressIndicator();
                }
                if (snapshot.hasError) {
                  return _Hint(_error(snapshot.error!), alert: true);
                }
                final items = _list(_map(snapshot.data)['rows']);
                if (items.isEmpty) {
                  return const _Hint(
                    'Нет подходящих строк. Уточните номер или добавьте строку выписки в заявке.',
                  );
                }
                return Column(
                  children: [
                    for (final row in items)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${formatMoney(row['amount_cents'])} · ${_date(row['date'])}',
                        ),
                        subtitle: Text(
                          '№ ${row['reference']} · ${row['entry_id'] == null ? 'Без движения' : 'Журнал № ${row['entry_id']}'}',
                        ),
                        onTap: () => Navigator.pop(context, row),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}
