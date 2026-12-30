part of 'screens.dart';

typedef _Imported = ({int accountId, String message});

// В черновике остаётся исходный текст, включая ещё не дописанные копейки.
String _draftMoneyText(_Json data, String key) {
  final value = data[key];
  if (value is! String || value.contains('\x00')) {
    throw const FormatException('Проверьте сумму в черновике.');
  }
  return value;
}

class _Statement extends StatefulWidget {
  const _Statement({
    required this.session,
    required this.accounts,
    required this.accountId,
    required this.today,
    required this.upload,
  });
  final _Session session;
  final List<_Json> accounts;
  final int? accountId;
  final String today;
  final bool upload;

  @override
  State<_Statement> createState() => _StatementState();
}

class _StatementState extends State<_Statement> {
  late final accounts = _active(widget.accounts);
  late int? accountId = accounts.containsKey(widget.accountId)
      ? widget.accountId
      : accounts.length == 1
      ? accounts.keys.single
      : null;
  late String day = widget.today;
  int? amount;
  String amountText = '';
  int sign = 1;
  String payer = '', purpose = '', reference = '', personal = '';
  PlatformFile? file;
  String? fileError;

  _BankDraft get _draft => _BankDraft(
    key: 'ui/bank/statement',
    capture: () => <String, dynamic>{
      'account_id': accountId,
      'occurred_on': day,
      'sign': sign,
      'amount': amountText,
      'reference': reference,
      'payer': payer,
      'purpose': purpose,
      'account_number': personal,
    },
    restore: _restore,
  );

  void _restore(_Json data) {
    final id = data['account_id'];
    final direction = data['sign'];
    final date = _draftText(data, 'occurred_on', 10);
    final parsed = DateTime.tryParse(date);
    if (!data.containsKey('account_id') ||
        (id != null && (id is! int || !accounts.containsKey(id))) ||
        direction is! int ||
        (direction != 1 && direction != -1) ||
        parsed == null ||
        parsed.year < 1900 ||
        _iso(parsed) != date ||
        date.compareTo(widget.today) > 0) {
      throw const FormatException(
        'Проверьте счёт, вид движения и дату в черновике выписки.',
      );
    }
    final rawAmount = _draftMoneyText(data, 'amount');
    final number = _draftText(data, 'reference', 120);
    final counterparty = _draftText(data, 'payer', 255);
    final description = _draftText(data, 'purpose', 500);
    final personalAccount = _draftText(data, 'account_number', 100);
    setState(() {
      accountId = id;
      day = date;
      sign = direction;
      amountText = rawAmount;
      amount = parseMoney(rawAmount);
      reference = number;
      payer = counterparty;
      purpose = description;
      personal = personalAccount;
    });
  }

  Future<void> _pick() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
        withData: true,
      );
      if (!mounted || result == null) return;
      final picked = result.files.single;
      setState(() {
        fileError = picked.size > 5 * 1024 * 1024
            ? 'Размер выписки превышает 5 МБ'
            : picked.bytes == null || picked.bytes!.isEmpty
            ? 'Файл пуст или недоступен'
            : null;
        file = fileError == null ? picked : null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          fileError = 'Не удалось открыть выписку. Выберите файл ещё раз.';
          file = null;
        });
      }
    }
  }

  Future<_Imported> _save() async {
    final account = accountId!;
    final result = widget.upload
        ? await widget.session.api.post(
            '/bank/import',
            FormData.fromMap({
              'account_id': account,
              'file': MultipartFile.fromBytes(
                file!.bytes!,
                filename: file!.name,
              ),
            }),
          )
        : await widget.session.api.post('/bank/statement', {
            'account_id': account,
            'occurred_on': day,
            'amount_cents': sign * amount!,
            'reference': reference.trim(),
            'payer': payer.trim(),
            'purpose': purpose.trim(),
            if (personal.trim().isNotEmpty) 'account_number': personal.trim(),
          });
    return (
      accountId: account,
      message:
          'Добавлено ${result['created']} • повторов ${result['duplicates']} • сопоставлено ${result['matched']}',
    );
  }

  @override
  Widget build(BuildContext context) => _Editor<_Imported>(
    title: widget.upload ? 'Импорт выписки' : 'Строка выписки',
    action: widget.upload ? 'Загрузить для сверки' : 'Добавить для сверки',
    draft: widget.upload ? null : _draft,
    validate: () =>
        widget.upload && file == null ? 'Выберите выписку CSV' : null,
    submit: _save,
    children: [
      const _Cue(
        'После добавления проверьте совпадения в «Операциях». Новое движение появится в журнале только после подтверждения.',
        icon: Icons.fact_check_outlined,
      ),
      _Choice<int>('Расчётный счёт', accounts, accountId, (v) => accountId = v),
      if (widget.upload) ...[
        const Text(
          'Один счёт, до 5 МБ и 5 000 строк, UTF-8 или Windows-1251. Для полной сверки включите поступления, списания и комиссии.',
        ),
        const _Cue(
          'После перерыва захватите последний проверенный день. Повтор строки с тем же номером не добавит деньги. Затем проверьте остатки и обороты за каждый день.',
        ),
        OutlinedButton.icon(
          onPressed: _pick,
          icon: const Icon(Icons.upload_file),
          label: Text(file?.name ?? 'Выбрать CSV'),
        ),
        if (fileError != null)
          Text(
            fileError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Пример файла CSV'),
          children: const [
            Text(
              'Для списаний укажите минус перед суммой. Столбец ЛС необязателен.',
            ),
            SizedBox(height: 8),
            SelectableText(
              'Дата;Номер;Сумма;Контрагент;Назначение;ЛС\n12.05.2026;00015;-150,00;Банк;Комиссия;',
            ),
          ],
        ),
        const _Cue(
          'Для импорта нужна сеть. Файл не попадёт в черновики. При обрыве связи загрузка автоматически не повторится.',
          icon: Icons.wifi_rounded,
        ),
      ] else ...[
        _Day(
          'Дата исполнения',
          day,
          widget.today,
          (value) => setState(() => day = value),
        ),
        _Choice<int>(
          'Вид движения',
          const {1: 'Поступление', -1: 'Списание'},
          sign,
          (v) => sign = v,
        ),
        _Money(
          'Сумма по выписке',
          (v) => amount = v,
          help: 'Введите без минуса. Вид движения задаёт знак.',
          initialText: amountText,
          onRawChanged: (v) => amountText = v,
        ),
        _Field(
          'Номер операции банка',
          (s) => reference = s,
          initial: reference,
          help: 'Скопируйте номер из выписки вместе с ведущими нулями.',
          trim: false,
          max: 120,
        ),
        _Field(
          'Контрагент',
          (s) => payer = s,
          initial: payer,
          help:
              'Для поступления укажите отправителя, для списания — получателя.',
          trim: false,
          max: 255,
        ),
        _Field(
          'Назначение платежа',
          (s) => purpose = s,
          initial: purpose,
          trim: false,
          max: 500,
        ),
        _Field(
          'Лицевой счёт, если указан',
          (s) => personal = s,
          initial: personal,
          trim: false,
          max: 100,
          optional: true,
        ),
      ],
    ],
  );
}

class _DayCheck extends StatefulWidget {
  const _DayCheck({
    super.key,
    required this.session,
    required this.account,
    required this.today,
    required this.day,
    required this.onDay,
    required this.onSaved,
    required this.openCandidate,
  });
  final _Session session;
  final _Json? account;
  final String today, day;
  final ValueChanged<String> onDay;
  final VoidCallback onSaved;
  final ValueChanged<int> openCandidate;

  @override
  State<_DayCheck> createState() => _DayCheckState();
}

class _DayCheckState extends State<_DayCheck> with FinanceLiveState<_DayCheck> {
  Future<_Json>? request;
  ValueNotifier<_Json>? _formTotals;

  Future<_Json> _fetch() async {
    final data =
        await widget.session.api.get(
              '/bank/day',
              query: {'account_id': widget.account!['id'], 'day': widget.day},
            )
            as _Json;
    if (mounted) _formTotals?.value = data;
    return data;
  }

  Future<void> _refresh() async {
    final previous = request;
    if (previous == null) return;
    await _afterRequest(
      previous,
      () {
        if (!mounted || !identical(request, previous)) return false;
        final opening = widget.account?['opening_date'];
        return opening != null && widget.day.compareTo(opening) >= 0;
      },
      () {
        final next = _fetch();
        setState(() {
          request = next;
        });
        return next;
      },
    );
  }

  Future<void> _save(_Json data) async {
    final totals = ValueNotifier<_Json>(data);
    _formTotals = totals;
    bool? success;
    try {
      success = await _open<bool>(
        context,
        widget.session,
        _CheckForm(
          session: widget.session,
          account: widget.account!,
          day: widget.day,
          totals: totals,
        ),
      );
    } finally {
      _formTotals = null;
      totals.dispose();
    }
    if (!mounted) return;
    if (success == true) widget.onSaved();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.session.api, _refresh);
    final a = widget.account;
    if (a == null) {
      return const Center(
        child: SingleChildScrollView(
          child: _Notice('Выберите расчётный счёт для сверки дня'),
        ),
      );
    }
    if (a['opening_date'] == null) {
      return const Center(child: _Notice('Остаток не задан'));
    }
    return ListView(
      children: [
        _Day('День сверки', widget.day, widget.today, widget.onDay),
        const SizedBox(height: 10),
        if (widget.day.compareTo(a['opening_date']) < 0)
          _Notice('Учёт ведётся с ${_date(a['opening_date'])}')
        else
          _Result(
            future: request ??= _fetch(),
            keepData: true,
            reload: _refresh,
            builder: (data) {
              final check = data['check'] as _Json?;
              final ids = (data['candidate_ids'] as List? ?? const [])
                  .whereType<int>();
              final entries = (data['entry_ids'] as List? ?? const [])
                  .whereType<int>();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if ((data['missing_credit_count'] ?? 0) > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _Cue(
                        'Банк подтвердил поступления без строки выписки — ${data['missing_credit_count']}. '
                        'Загрузите выписку за этот день. Сверьте номер, дату и сумму. '
                        'Спорный перевод можно учесть «До выяснения».',
                        warning: true,
                      ),
                    ),
                  if (data['pending_count'] >
                      (data['missing_credit_count'] ?? 0))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _Cue(
                        ids.isNotEmpty || entries.isNotEmpty
                            ? 'Не все операции сверены. Откройте «Проверить расхождения» и сравните строки с журналом.'
                            : 'Не все операции сверены. Откройте «Операции» и выберите этот день в фильтрах.',
                        warning: true,
                      ),
                    ),
                  if (data['incoming_cents'] is int)
                    _Section('Строки выписки', [
                      _Fact('Поступления', formatMoney(data['incoming_cents'])),
                      _Fact('Списания', formatMoney(data['outgoing_cents'])),
                      _Fact(
                        'Комиссии в журнале',
                        formatMoney(data['commission_cents']),
                      ),
                      if ((data['commission_refund_cents'] ?? 0) > 0)
                        _Fact(
                          'Возвращено комиссий',
                          formatMoney(data['commission_refund_cents']),
                        ),
                      if ((data['qr_count'] ?? 0) > 0) ...[
                        _Fact('Входящие QR', formatMoney(data['qr_cents'])),
                        const Text(
                          'Платежи QR показаны для сравнения. К сумме выписки повторно не прибавляются.',
                        ),
                      ],
                      if (check?['full_statement'] != true)
                        const _Cue(
                          'Полная выписка за день не подтверждена. Сравните оба оборота и остатки с документом банка.',
                          warning: true,
                        ),
                    ], icon: Icons.receipt_long_outlined),
                  _Section('По журналу', [
                    _Fact('На начало', formatMoney(data['opening_cents'])),
                    _Fact('На конец', formatMoney(data['closing_cents'])),
                    _Fact(
                      'Изменение по выписке',
                      formatMoney(data['statement_cents']),
                    ),
                    _Fact('Не сверено', '${data['pending_count']}'),
                    if (ids.isNotEmpty || entries.isNotEmpty)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text('Проверить расхождения'),
                        children: [
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final id in ids)
                                TextButton(
                                  onPressed: () => widget.openCandidate(id),
                                  child: Text(
                                    (data['pending_qr_ids'] as List?)?.contains(
                                              id,
                                            ) ==
                                            true
                                        ? 'Оплата QR № $id'
                                        : 'Выписка № $id',
                                  ),
                                ),
                              for (final id in entries)
                                if (widget.session.read)
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pushNamed(
                                          '/finance/entry',
                                          arguments: id,
                                        ),
                                    child: Text('Журнал № $id'),
                                  )
                                else
                                  Text('Журнал № $id'),
                            ],
                          ),
                          if (ids.length + entries.length <
                              data['pending_count'] -
                                  (data['missing_credit_count'] ?? 0))
                            const Text(
                              'Показана часть расхождений. Для полной проверки откройте операции за день.',
                            ),
                        ],
                      ),
                  ], icon: Icons.menu_book_rounded),
                  if (check != null)
                    _Section(
                      check['full_statement'] == true
                          ? 'День сверён'
                          : check['status'] == 'matched'
                          ? 'Сверены только остатки'
                          : 'Есть расхождения',
                      [
                        if (check['checked_at'] != null)
                          _Fact(
                            'Дата проверки',
                            _decisionTime(check['checked_at']),
                          ),
                        if (check['actor_id'] != null)
                          _Fact('Проверил сотрудник', '№ ${check['actor_id']}'),
                        if (check['incoming_cents'] != null)
                          _Fact(
                            'Поступления по документу',
                            formatMoney(check['incoming_cents']),
                          ),
                        if (check['outgoing_cents'] != null)
                          _Fact(
                            'Списания по документу',
                            formatMoney(check['outgoing_cents']),
                          ),
                        _Fact(
                          'По выписке на начало',
                          formatMoney(check['opening_cents']),
                        ),
                        _Fact(
                          'Разница на начало',
                          formatMoney(
                            check['opening_cents'] - data['opening_cents'],
                          ),
                        ),
                        _Fact(
                          'По выписке на конец',
                          formatMoney(check['closing_cents']),
                        ),
                        _Fact(
                          'Разница на конец',
                          formatMoney(
                            check['closing_cents'] - data['closing_cents'],
                          ),
                        ),
                        if (check['status'] != 'matched')
                          const Text(
                            'Проверьте начало дня по предыдущей выписке. Затем сверьте поступления, списания и комиссии.',
                          ),
                        Text(check['reason']),
                      ],
                      icon: check['full_statement'] == true
                          ? Icons.task_alt_rounded
                          : Icons.warning_amber_rounded,
                      tint: check['full_statement'] == true
                          ? AppTheme.green(context)
                          : AppTheme.orange(context),
                    )
                  else
                    const _Notice('За этот день сверки ещё не было'),
                  if (widget.session.reconcile && a['active'] == true)
                    FilledButton(
                      onPressed: () => _save(data),
                      child: const _Label(
                        Icons.fact_check_outlined,
                        'Сверить по выписке',
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _CheckForm extends StatefulWidget {
  const _CheckForm({
    required this.session,
    required this.account,
    required this.day,
    required this.totals,
  });
  final _Session session;
  final _Json account;
  final ValueNotifier<_Json> totals;
  final String day;

  @override
  State<_CheckForm> createState() => _CheckFormState();
}

class _CheckFormState extends State<_CheckForm> {
  int? opening, closing, incoming, outgoing;
  String incomingText = '', outgoingText = '';
  late String? revision = widget.totals.value['revision'];
  bool get withTurnover => widget.totals.value['incoming_cents'] is int;
  String openingText = '', closingText = '', reason = '';

  _BankDraft get _draft => _BankDraft(
    key: 'ui/bank/day/${widget.account['id']}/${widget.day}',
    capture: () => <String, dynamic>{
      'account_id': widget.account['id'],
      'day': widget.day,
      'opening': openingText,
      'closing': closingText,
      if (withTurnover) ...{
        'incoming': incomingText,
        'outgoing': outgoingText,
        'revision': revision,
      },
      'reason': reason,
    },
    restore: (data) {
      if (data['account_id'] is! int ||
          data['account_id'] != widget.account['id'] ||
          data['day'] != widget.day) {
        throw const FormatException(
          'Черновик относится к другому счёту или дню сверки.',
        );
      }
      final start = _draftMoneyText(data, 'opening');
      final end = _draftMoneyText(data, 'closing');
      final credit = data.containsKey('incoming')
          ? _draftMoneyText(data, 'incoming')
          : '';
      final debit = data.containsKey('outgoing')
          ? _draftMoneyText(data, 'outgoing')
          : '';
      final explanation = _draftText(data, 'reason', 500);
      setState(() {
        openingText = start;
        closingText = end;
        incomingText = credit;
        outgoingText = debit;
        incoming = parseMoney(credit);
        outgoing = parseMoney(debit);
        if (withTurnover && data['revision'] is String) {
          revision = data['revision'];
        }
        opening = parseMoney(start);
        closing = parseMoney(end);
        reason = explanation;
      });
    },
  );

  @override
  Widget build(BuildContext context) {
    return _Editor<bool>(
      title: 'Сверка за ${_date(widget.day)}',
      action: 'Сохранить сверку',
      draft: _draft,
      validate: () => revision != widget.totals.value['revision']
          ? 'Проверьте изменения и подтвердите актуальность сумм'
          : null,
      submit: () async {
        await widget.session.api.post('/bank/day', {
          'day': widget.day,
          'account_id': widget.account['id'],
          'opening_cents': opening,
          'closing_cents': closing,
          if (withTurnover) ...{
            'incoming_cents': incoming,
            'outgoing_cents': outgoing,
            if (revision != null) 'revision': revision,
          },
          'reason': reason.trim(),
        });
        return true;
      },
      children: [
        Text(
          widget.account['name'],
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const _Cue(
          'Перенесите входящий и исходящий остатки из выписки за этот день. Сохранение сверки не меняет остаток счёта.',
        ),
        _Money(
          'По выписке на начало',
          (v) => setState(() => opening = v),
          initialText: openingText,
          onRawChanged: (v) => openingText = v,
          allowZero: true,
        ),
        _Money(
          'По выписке на конец',
          (v) => setState(() => closing = v),
          initialText: closingText,
          onRawChanged: (v) => closingText = v,
          allowZero: true,
        ),
        if (withTurnover) ...[
          const _Cue(
            'Введите итоги из полной выписки без знака минус. Если движений не было, укажите нули.',
          ),
          _Money(
            'Поступления по выписке',
            (v) => setState(() => incoming = v),
            initialText: incomingText,
            onRawChanged: (v) => incomingText = v,
            allowZero: true,
          ),
          _Money(
            'Списания по выписке',
            (v) => setState(() => outgoing = v),
            initialText: outgoingText,
            onRawChanged: (v) => outgoingText = v,
            allowZero: true,
            help: 'Включите комиссии, показанные отдельным списанием.',
          ),
        ],
        ValueListenableBuilder<_Json>(
          valueListenable: widget.totals,
          builder: (_, journal, _) => _Section('Сравнение с журналом', [
            _Fact(
              'По журналу на начало',
              formatMoney(journal['opening_cents']),
            ),
            if (opening != null)
              _Fact(
                'Разница',
                formatMoney(opening! - (journal['opening_cents'] as int)),
              ),
            _Fact('По журналу на конец', formatMoney(journal['closing_cents'])),
            if (closing != null)
              _Fact(
                'Разница',
                formatMoney(closing! - (journal['closing_cents'] as int)),
              ),
            if (opening != null && closing != null)
              _Fact(
                'Расхождение с оборотом выписки',
                formatMoney(
                  closing! - opening! - (journal['statement_cents'] as int),
                ),
              ),
            if (withTurnover && incoming != null)
              _Fact(
                'Разница по поступлениям',
                formatMoney(incoming! - (journal['incoming_cents'] as int)),
              ),
            if (withTurnover && outgoing != null)
              _Fact(
                'Разница по списаниям',
                formatMoney(outgoing! - (journal['outgoing_cents'] as int)),
              ),
            Text('Ожидают сверки — ${journal['pending_count']}'),
            if (revision != journal['revision']) ...[
              const _Cue(
                'Данные дня изменились. Сверьте суммы с обновлённым журналом.',
                warning: true,
              ),
              OutlinedButton(
                onPressed: () => setState(() => revision = journal['revision']),
                child: const _Label(
                  Icons.fact_check_outlined,
                  'Суммы перепроверены',
                ),
              ),
            ],
            if (opening != null &&
                closing != null &&
                (!withTurnover || incoming != null && outgoing != null))
              if (withTurnover &&
                      (incoming != journal['incoming_cents'] ||
                          outgoing != journal['outgoing_cents']) ||
                  opening != journal['opening_cents'] ||
                  closing != journal['closing_cents'] ||
                  closing! - opening! != journal['statement_cents'] ||
                  journal['pending_count'] > 0)
                const _Cue(
                  'Есть расхождения. Укажите причину и проверьте несверенные операции.',
                  warning: true,
                )
              else
                const _Label(
                  Icons.check_circle_outline,
                  'Остатки и оборот совпадают',
                ),
          ], icon: Icons.compare_arrows_rounded),
        ),
        _Field(
          'Основание и пояснение разницы',
          (s) => reason = s,
          help:
              'Укажите дату и номер выписки, при расхождении — что нужно проверить.',
          initial: reason,
          trim: false,
          max: 500,
        ),
      ],
    );
  }
}
