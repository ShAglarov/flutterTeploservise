part of 'screens.dart';

typedef _Imported = ({int accountId, String message});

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
  int sign = 1;
  String payer = '', purpose = '', reference = '', personal = '';
  PlatformFile? file;
  String? fileError;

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
            'reference': reference,
            'payer': payer,
            'purpose': purpose,
            if (personal.isNotEmpty) 'account_number': personal,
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
    validate: () =>
        widget.upload && file == null ? 'Выберите выписку CSV' : null,
    submit: _save,
    children: [
      _Choice<int>('Расчётный счёт', accounts, accountId, (v) => accountId = v),
      if (widget.upload) ...[
        const Text(
          'Выберите CSV до 5 МБ и 5 000 операций в кодировке UTF-8 или Windows-1251. Для списаний поставьте минус перед суммой. Столбец ЛС необязателен.',
        ),
        const SelectableText(
          'Дата;Номер;Сумма;Контрагент;Назначение;ЛС\n12.05.2026;00015;-150,00;Банк;Комиссия;',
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
        _Money('Сумма по выписке', (v) => amount = v),
        _Field('Номер операции банка', (s) => reference = s, max: 120),
        _Field('Контрагент', (s) => payer = s, max: 255),
        _Field('Назначение платежа', (s) => purpose = s, max: 500),
        _Field(
          'Лицевой счёт, если указан',
          (s) => personal = s,
          max: 100,
          optional: true,
        ),
      ],
      const Text(
        'Совпадения с проведёнными движениями проверяются автоматически. Для новых движений потребуется подтверждение.',
      ),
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

class _DayCheckState extends State<_DayCheck> {
  late Future<dynamic> request = widget.session.api.get(
    '/bank/day',
    query: {'account_id': widget.account!['id'], 'day': widget.day},
  );

  Future<void> _save(_Json data) async {
    final success = await _open<bool>(
      context,
      widget.session,
      _CheckForm(
        session: widget.session,
        account: widget.account!,
        day: widget.day,
        totals: data,
      ),
    );
    if (mounted && success == true) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.account;
    if (a == null) {
      return const Center(
        child: _Notice('Выберите расчётный счёт для сверки дня'),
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
            future: request,
            reload: widget.onSaved,
            builder: (data) {
              final check = data['check'] as _Json?;
              final ids = (data['candidate_ids'] as List? ?? const [])
                  .whereType<int>();
              final entries = (data['entry_ids'] as List? ?? const [])
                  .whereType<int>();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                                  child: Text('Выписка № $id'),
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
                              data['pending_count'])
                            const Text(
                              'Показана часть расхождений. Для полной проверки откройте операции за день.',
                            ),
                        ],
                      ),
                  ]),
                  if (check != null)
                    _Section(
                      check['status'] == 'matched'
                          ? 'День сверён'
                          : 'Есть расхождения',
                      [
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
                        Text(check['reason']),
                      ],
                      tint: check['status'] == 'matched'
                          ? AppTheme.green(context)
                          : AppTheme.orange(context),
                    )
                  else
                    const _Notice('За этот день сверки ещё не было'),
                  if (widget.session.reconcile && a['active'] == true)
                    FilledButton(
                      onPressed: () => _save(data),
                      child: const Text('Сверить по выписке'),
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
  final _Json account, totals;
  final String day;

  @override
  State<_CheckForm> createState() => _CheckFormState();
}

class _CheckFormState extends State<_CheckForm> {
  int? opening, closing;
  String reason = '';

  @override
  Widget build(BuildContext context) {
    final journal = widget.totals;
    return _Editor<bool>(
      title: 'Сверка за ${_date(widget.day)}',
      action: 'Сохранить сверку',
      submit: () async {
        await widget.session.api.post('/bank/day', {
          'day': widget.day,
          'account_id': widget.account['id'],
          'opening_cents': opening,
          'closing_cents': closing,
          'reason': reason,
        });
        return true;
      },
      children: [
        Text(
          widget.account['name'],
          style: Theme.of(context).textTheme.titleMedium,
        ),
        _Money(
          'По выписке на начало',
          (v) => setState(() => opening = v),
          allowZero: true,
        ),
        _Money(
          'По выписке на конец',
          (v) => setState(() => closing = v),
          allowZero: true,
        ),
        _Section('Сравнение с журналом', [
          _Fact('По журналу на начало', formatMoney(journal['opening_cents'])),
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
          Text('Ожидают сверки — ${journal['pending_count']}'),
        ]),
        _Field('Основание и пояснение разницы', (s) => reason = s, max: 500),
      ],
    );
  }
}
