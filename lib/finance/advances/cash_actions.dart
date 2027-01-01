part of 'cash.dart';

const _titles = {
  'configure': 'Правила кассы',
  'source': 'Источник наличных',
  'prepare': 'Подготовить ордер',
  'execute': 'Исполнить ордер',
  'cancel': 'Аннулировать бланк',
  'attach': 'Приложить копию',
  'release': 'Отказ от остатка',
  'record': 'Учесть первичный документ',
};

Future<bool> _form(
  BuildContext context,
  AdvanceScope scope,
  String verb, {
  required _Row row,
  List<_Row> accounts = const [],
}) async {
  final saved = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _CashForm(scope, verb, row, accounts),
    ),
  );
  return saved == true;
}

class _CashForm extends StatefulWidget {
  const _CashForm(this.scope, this.verb, this.row, this.accounts);
  final AdvanceScope scope;
  final String verb;
  final _Row row;
  final List<_Row> accounts;
  @override
  State<_CashForm> createState() => _CashFormState();
}

class _CashFormState extends State<_CashForm> with AdvanceEditor<_CashForm> {
  late final scope = widget.scope;
  late final row = widget.row;
  late final verb = widget.verb;
  late final account = widget.accounts.firstOrNull;
  late final settings = (account ?? row)['policy'] as _Row? ?? {};
  late bool external = settings['mode'] == 'external';
  late bool complete = settings['complete'] == true;
  final reason = TextEditingController(),
      number = TextEditingController(),
      link = TextEditingController();
  late final amount = TextEditingController(text: _initial());
  final checks = <String>{};
  String? source, message;
  int? file;
  bool busy = false, uncertain = false;
  bool get incoming => row['series'] == 'ПКО' || row['kind'] == 'return';

  @override
  bool get hasPendingInput =>
      busy ||
      uncertain ||
      reason.text.isNotEmpty ||
      number.text.isNotEmpty ||
      link.text.isNotEmpty ||
      amount.text != _initial() ||
      checks.isNotEmpty ||
      file != null ||
      source != null ||
      external != (settings['mode'] == 'external') ||
      complete != (settings['complete'] == true);

  String _initial() {
    final money = verb == 'configure'
        ? settings['limit_cents']
        : row['amount_cents'];
    if (money == null) return '';
    return '${money ~/ 100},${(money % 100).toString().padLeft(2, '0')}';
  }

  Map<String, String> get requiredChecks => {
    'identity_checked': incoming
        ? 'Проверил вносителя'
        : 'Проверил личность получателя',
    'signatures_checked':
        'Проверил подписи бухгалтера или руководителя по основанию',
    'amount_checked': 'Суммы цифрами и прописью совпадают',
    'attachments_checked': 'Проверил основание и приложения',
    'recipient_signed': incoming
        ? 'Проверил подписи на ПКО'
        : 'Получатель расписался в ордере',
    'handed': incoming
        ? 'Наличные пересчитаны и приняты'
        : 'Наличные пересчитаны и переданы получателю',
    'cashier_signed': 'Кассир подписал ордер',
    if (incoming) 'receipt_given': 'Выдал квитанцию к ПКО',
  };

  @override
  void dispose() {
    for (final controller in [amount, number, link, reason]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _scan() async {
    if (busy || uncertain) return;
    setState(() => busy = true);
    try {
      final id = await scope.upload('cash');
      if (mounted && id != null && id != file) {
        setState(() {
          file = id;
          message = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          message = file == null
              ? _error(e)
              : '${_error(e)} Выбрана прежняя копия.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  _Row _body() {
    final cents = parseMoney(amount.text);
    final optional = verb == 'configure' && amount.text.trim().isEmpty;
    if (['prepare', 'source', 'configure'].contains(verb) &&
        !optional &&
        (cents == null || (verb != 'configure' && cents <= 0))) {
      throw const AdvanceException(
        'Укажите сумму в рублях, не больше двух знаков после запятой.',
      );
    }
    if (['prepare', 'source'].contains(verb) &&
        cents! > (row['amount_cents'] as int)) {
      throw const AdvanceException('Сумма превышает доступный остаток.');
    }
    if (verb == 'prepare' &&
        row['fixed'] == true &&
        cents != row['amount_cents']) {
      throw const AdvanceException(
        'В приказе несколько выдач. Укажите точную сумму очередной строки.',
      );
    }
    if (verb == 'prepare' &&
        !incoming &&
        cents! > (account!['available_cents'] as int)) {
      throw const AdvanceException(
        'Недостаточно разрешённых наличных. Проверьте происхождение денег в кассе.',
      );
    }
    if (['configure', 'source', 'release', 'cancel', 'record'].contains(verb) &&
        reason.text.trim().length < 5) {
      throw const AdvanceException('Укажите основание, минимум 5 символов.');
    }
    if (verb == 'source' && source == null) {
      throw const AdvanceException('Выберите подтверждённый источник.');
    }
    if ((verb == 'record' || verb == 'prepare' && external) &&
        (number.text.trim().isEmpty || external && link.text.trim().isEmpty)) {
      throw const AdvanceException('Заполните реквизиты кассового документа.');
    }
    if (verb == 'execute' && !checks.containsAll(requiredChecks.keys)) {
      throw const AdvanceException(
        'Проверьте все пункты и отметьте только выполненные действия.',
      );
    }
    if (['record', 'attach'].contains(verb) && file == null) {
      throw const AdvanceException('Приложите подписанный экземпляр.');
    }
    return switch (verb) {
      'prepare' => {
        'kind': row['kind'],
        'amount_cents': cents,
        'account_id': account!['account_id'],
        if (external) ...{
          'date': scope.contextData['today'],
          'external_number': number.text.trim(),
          'external_ref': link.text.trim(),
        },
      },
      'execute' => {
        'order_id': row['id'],
        for (final key in requiredChecks.keys) key: true,
        'file_id': ?file,
      },
      'cancel' => {'order_id': row['id'], 'reason': reason.text.trim()},
      'attach' => {'order_id': row['id'], 'file_id': file},
      'release' => {'reason': reason.text.trim()},
      'source' => {
        'account_id': row['account_id'],
        'entry_id': row['entry_id'],
        'amount_cents': cents,
        'source': source,
        'reason': reason.text.trim(),
      },
      'configure' => {
        'account_id': row['account_id'],
        'mode': external ? 'external' : 'pulse',
        'limit_cents': cents,
        'complete': complete,
        'reason': reason.text.trim(),
      },
      'record' => {
        'account_id': row['account_id'],
        'entry_id': row['entry_id'],
        'number': number.text.trim(),
        'basis': reason.text.trim(),
        'file_id': file,
        if (external) 'external_ref': link.text.trim(),
      },
      _ => throw const AdvanceException('Недоступная операция.'),
    };
  }

  Future<void> _send() async {
    if (busy || uncertain) return;
    setState(() {
      busy = true;
      message = null;
    });
    bool sent = false;
    try {
      final body = _body();
      sent = true;
      final response = await scope.command(
        'cash.$verb',
        body,
        requestId: const Uuid().v4(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            response['replayed'] == true
                ? 'Показан результат ранее принятой операции.'
                : verb == 'execute'
                ? 'Движение учтено один раз.'
                : verb == 'prepare'
                ? 'Ордер подготовлен. Остатки не изменились.'
                : 'Изменения сохранены.',
          ),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          uncertain =
              sent &&
              (verb == 'execute' ||
                  e is! AdvanceException ||
                  e.statusCode == 409 ||
                  e.statusCode == 403 ||
                  e.statusCode == null);
          message = _error(e);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _review() async {
    setState(() => busy = true);
    try {
      await scope.refresh();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => message = _error(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    String? hint,
    bool money = false,
  }) => TextField(
    controller: controller,
    enabled: !busy && !uncertain,
    maxLength: money
        ? 22
        : controller == reason
        ? 400
        : 120,
    maxLines: controller == reason ? 3 : 1,
    minLines: 1,
    keyboardType: money
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    decoration: InputDecoration(
      labelText: label,
      helperText: hint,
      helperMaxLines: 5,
      border: const OutlineInputBorder(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = scope.purchase;
    final executing = verb == 'execute';
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: FittedBox(fit: BoxFit.scaleDown, child: Text(_titles[verb]!)),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    if (account != null || row['name'] != null)
                      ReceiptLabel(
                        (account ?? row)['name'],
                        tone: ReceiptTone.cash,
                      ),
                    if (p != null)
                      Text(
                        '${p['decision']?['buyer_name'] ?? p['data']?['buyer_name'] ?? 'Сотрудник № ${p['buyer_id']}'}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    if (row['series'] != null)
                      Text(
                        '${row['series']} № ${row['number']} · ${_date(row['date'])}',
                      ),
                    if (verb == 'record') ...[
                      Text(
                        '${row['entry_series']} · движение № ${row['entry_id']} · ${_date(row['entry_day'])}',
                      ),
                      ReceiptHint(
                        row['entry_source'] == 'transfer'
                            ? 'При передаче остатка между кассами приложите ПКО и РКО отдельными файлами. После регистрации заменить копию нельзя.'
                            : 'Сверьте номер и сумму. После регистрации заменить копию нельзя.',
                      ),
                    ],
                    if (row['basis'] != null) Text(row['basis']),
                    if (row['amount_cents'] != null)
                      _Line(
                        row['fixed'] == true
                            ? 'Точная сумма строки приказа'
                            : verb == 'prepare'
                            ? 'По заявке'
                            : 'Сумма',
                        _money(row['amount_cents']),
                      ),
                    if (verb == 'prepare') ...[
                      Text(
                        _kinds[row['kind']]!,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (!incoming)
                        _Line(
                          'Доступно в кассе',
                          _money(account!['available_cents']),
                        ),
                      Text(
                        'Дата ордера · ${_date(scope.contextData['today'])}',
                      ),
                      const ReceiptHint(
                        'Подготовка не меняет остаток. Позже откройте бланк и отдельно подтвердите передачу денег.',
                      ),
                    ],
                    if (verb == 'source') ...[
                      const ReceiptHint(
                        'Распределите подтверждённую часть поступления. Агентские средства и возврат подотчёта останутся недоступны для выдачи.',
                      ),
                      for (final key in _sources.keys.where(
                        (v) => v != 'unknown',
                      ))
                        ReceiptChoice(
                          text: _sources[key]!,
                          selected: source == key,
                          onTap: () => setState(() => source = key),
                        ),
                    ],
                    if (verb == 'configure') ...[
                      const ReceiptHint(
                        'У кассы один источник нумерации на год. После регистрации первого ордера его нельзя сменить.',
                      ),
                      ReceiptChoice(
                        text: 'Нумерация в Pulse',
                        selected: !external,
                        onTap: () => setState(() => external = false),
                      ),
                      ReceiptChoice(
                        text: 'Внешний регистр',
                        hint: 'Например, 1С',
                        selected: external,
                        onTap: () => setState(() => external = true),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: complete,
                        onChanged: (v) => setState(() => complete = v == true),
                        title: const Text('Отражаем все операции кассы'),
                        subtitle: const Text(
                          'КО-4 доступна после сверки каждого движения и смен.',
                        ),
                      ),
                    ],
                    if (['prepare', 'source', 'configure'].contains(verb))
                      _field(
                        verb == 'configure'
                            ? 'Лимит на конец дня, ₽'
                            : 'Сумма, ₽',
                        amount,
                        money: true,
                        hint: verb == 'configure'
                            ? 'Пустое поле оставляет лимит незаданным.'
                            : 'Рубли и копейки, например 1250,50.',
                      ),
                    if (verb == 'record' || verb == 'prepare' && external) ...[
                      _field('Номер ордера', number),
                      if (external)
                        _field(
                          'Документ в регистре',
                          link,
                          hint:
                              'Внутренний идентификатор без адреса, реквизитов и паролей.',
                        ),
                    ],
                    if (verb == 'release')
                      const ReceiptHint(
                        'Отменяется только оставшаяся выдача. Уже полученные деньги остаются за сотрудником.',
                      ),
                    if (verb == 'cancel')
                      const ReceiptHint(
                        'Аннулируйте бланк только если деньги не передавались. Номер сохранится в истории.',
                      ),
                    if ([
                      'release',
                      'cancel',
                      'source',
                      'configure',
                      'record',
                    ].contains(verb))
                      _field(
                        'Основание',
                        reason,
                        hint: 'Укажите документ или причину решения.',
                      ),
                    if (executing) ...[
                      const ReceiptHint(
                        'Сверьте ордер перед передачей денег. При потере связи проверьте историю, не повторяйте выплату.',
                        tone: ReceiptTone.review,
                      ),
                      for (final item in requiredChecks.entries)
                        CheckboxListTile(
                          key: ValueKey(item.key),
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: checks.contains(item.key),
                          title: Text(item.value),
                          onChanged: busy || uncertain
                              ? null
                              : (yes) => setState(() {
                                  if (yes == true) {
                                    checks.add(item.key);
                                  } else {
                                    checks.remove(item.key);
                                  }
                                }),
                        ),
                      const Text(
                        'Копию можно приложить после исполнения. До сверки следующая выдача по заявке заблокирована.',
                      ),
                    ],
                    if (['execute', 'attach', 'record'].contains(verb))
                      _Button(
                        Icons.attach_file,
                        file == null
                            ? 'Приложить копию'
                            : verb == 'record' && !uncertain
                            ? 'Копия приложена · заменить'
                            : 'Копия приложена',
                        busy || uncertain || file != null && verb != 'record'
                            ? null
                            : _scan,
                      ),
                    if (busy) const LinearProgressIndicator(),
                    if (message != null)
                      ReceiptHint(
                        message!,
                        tone: ReceiptTone.review,
                        icon: Icons.warning_amber_outlined,
                      ),
                    if (uncertain) ...[
                      const Text(
                        'Проверьте состояние документа и историю в карточке. Повторно деньги не передавайте.',
                      ),
                      _Button(
                        Icons.refresh,
                        'Проверить операцию',
                        busy ? null : _review,
                        primary: true,
                      ),
                    ] else
                      _Button(
                        Icons.check,
                        executing
                            ? (incoming ? 'Деньги приняты' : 'Деньги выданы')
                            : _titles[verb]!,
                        busy ||
                                executing &&
                                    !checks.containsAll(requiredChecks.keys)
                            ? null
                            : _send,
                        primary: true,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
