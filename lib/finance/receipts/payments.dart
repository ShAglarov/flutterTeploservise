part of 'screens.dart';

const _paymentPath = '/receipts/payments';
const _directions = {
  'uk': 'Управление домами',
  'rso': 'Ресурсоснабжение',
  'common': 'Общие',
  'unallocated': 'Требует распределения',
};

String _distributionLabel(List<_Row> parts, int total) {
  if (parts.isEmpty) {
    return '${_directions['unallocated']} ${formatMoney(total)}';
  }
  return parts
      .map(
        (p) =>
            '${_directions[p['direction']]} ${formatMoney(p['amount_cents'])}',
      )
      .join(' · ');
}

String _method(_Row row) => row['channel'] == 'bank_qr'
    ? 'Банк · QR'
    : row['method'] == 'bank'
    ? 'Банк'
    : 'Касса';
String _paymentStatus(_Row row) => switch (row['status']) {
  'posted' => 'Проведено',
  'cancelled' => 'Отменено',
  'refunded' => 'Деньги возвращены',
  'history' => 'Для справки',
  'bank' when row['channel'] == 'bank_qr' =>
    row['candidate_status'] == 'conflict'
        ? 'Оплата учтена · есть расхождение'
        : 'Оплата учтена',
  'bank' => switch (row['candidate_status']) {
    'conflict' => 'Расхождение с банком',
    'ignored' => 'Отклонено при банковской сверке',
    'matched' => 'Подтверждено банком',
    _ => 'Передано на сверку с банком',
  },
  _ => 'Ожидает проверки',
};

class _PaymentSummary extends StatelessWidget {
  const _PaymentSummary(this.row);
  final _Row row;

  @override
  Widget build(BuildContext context) {
    final bank = row['method'] == 'bank';
    final tone = bank ? ReceiptTone.bank : ReceiptTone.cash;
    return _Panel(
      tone: tone,
      children: [
        ReceiptLabel(bank ? 'Безналичная оплата' : 'Наличные', tone: tone),
        _total(context, row['amount_cents']),
        Text('${_method(row)} · ${_paymentStatus(row)}'),
        if (row['channel'] == 'bank_qr') ...[
          const Text('Наличные в смене не меняются.'),
          if (row['qr_journey'] case final _Row journey) _QrJourney(journey),
        ] else if (bank &&
            row['status'] == 'bank' &&
            row['entry_id'] == null &&
            !['matched', 'ignored'].contains(row['candidate_status']))
          const Text('Ждём сверки с выпиской. Остаток кассы не меняется.'),
      ],
    );
  }
}

class _QrJourney extends StatelessWidget {
  const _QrJourney(this.data);
  final _Row data;

  @override
  Widget build(BuildContext context) {
    final entry = data['entry_id'];
    final pending = data['pending_count'] as int? ?? 0;
    final movement = switch (data['movement_status']) {
      'restricted' => 'Нет доступа к журналу',
      'posted' => 'Приход в журнале № $entry',
      'conflict' => 'Расхождение в журнале. Проверьте связь с выпиской.',
      _ => 'Приход в журнале ждёт сопоставления с выпиской',
    };
    final day = switch (data['day_status']) {
      'restricted' => 'Нет доступа к сверке дня',
      'matched' when data['checked_at'] != null =>
        'День ${_stamp(data['day'])} сверен · ${_stamp(data['checked_at'])} · '
            '${data['reviewer_name'] ?? 'Сотрудник № ${data['checked_by']}'}',
      'conflict' => 'Есть расхождения. Сверьте остаток и операции дня.',
      _ => 'Сверка дня не завершена',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (data['reference'] != null)
          SelectableText('Код ${data['reference']}'),
        ReceiptHint(
          data['payment_status'] == 'advance'
              ? 'Аванс на лицевом счёте'
              : 'Зачислено на лицевой счёт',
          icon: Icons.task_alt_rounded,
          tone: ReceiptTone.bank,
        ),
        ReceiptHint(
          movement,
          icon: Icons.menu_book_outlined,
          tone: data['movement_status'] == 'posted'
              ? ReceiptTone.bank
              : ReceiptTone.review,
        ),
        ReceiptHint(
          pending > 0 ? '$day Осталось проверить операций — $pending.' : day,
          icon: Icons.event_available_outlined,
          tone: data['day_status'] == 'matched'
              ? ReceiptTone.bank
              : ReceiptTone.review,
        ),
      ],
    );
  }
}

class _PaymentList extends ConsumerStatefulWidget {
  const _PaymentList(
    this.api, {
    this.shiftId,
    this.review = false,
    this.showGuide = false,
    super.key,
  });
  final bool showGuide;
  final FinanceApi api;
  final int? shiftId;
  final bool review;

  @override
  ConsumerState<_PaymentList> createState() => _PaymentListState();
}

class _PaymentListState extends ConsumerState<_PaymentList> {
  late bool review = widget.review;
  int offset = 0;
  static const limit = 100;

  @override
  Widget build(BuildContext context) {
    final api = widget.api;
    final shift = widget.shiftId;
    final canReviewQr = ref
        .watch(permissionStateProvider)
        .hasPermission(PermissionKey.accountCreate);
    final canReconcile = ref
        .watch(permissionStateProvider)
        .hasPermission('finance.reconcile');
    final query = {
      'shift_id': ?shift,
      if (review) 'review': true,
      'offset': offset,
      'limit': limit,
    };
    final keys = [financeReadKey(_paymentPath, query: query)];
    return _Page(
      api: api,
      key: ValueKey((review, offset)),
      title: shift == null ? 'Оплаты жильцов' : 'Оплаты смены № $shift',
      readKeys: keys,
      load: () => api.get(_paymentPath, query: query),
      content: (data, reload) {
        final rows = _rows(data);
        return ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: rows.length + 2,
          itemBuilder: (_, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FinanceSyncBar(api: api, keys: keys),
                  if (widget.showGuide)
                    const FinanceGuide(
                      topic: 'receipts',
                      title: 'Проверка оплаты',
                      hint: 'Откройте чек по номеру или лицевому счёту.',
                      steps: [
                        'Сверьте способ оплаты, сумму и дату в карточке.',
                        'Для поиска расхождений включите фильтр «Только на сверке».',
                      ],
                    ),
                  if (shift == null && canReconcile) ...[
                    if (canReviewQr)
                      OutlinedButton(
                        onPressed: () async {
                          await _open(context, api, const QrReviewScreen());
                          if (context.mounted) reload();
                        },
                        child: const _ButtonLabel(
                          Icons.qr_code_rounded,
                          'Спорные переводы по QR',
                        ),
                      ),
                    const ReceiptHint(
                      'Старые чеки добавятся в историю. Долг жильца и остаток кассы сохранятся.',
                      icon: Icons.history,
                    ),
                    _Submit(
                      api,
                      'Сверить старые чеки',
                      check: reload,
                      summary:
                          'Добавим найденные оплаты в историю. Остатки и долги жильцов останутся прежними.',
                      submit: () async {
                        final result = await api.post('/receipts/history', {});
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Добавлено в историю — ${result['added']}',
                            ),
                          ),
                        );
                        reload();
                      },
                    ),
                  ],
                  _heading(
                    context,
                    review ? 'Проверьте расхождения' : 'Наличные и банк',
                  ),
                  Text(
                    review
                        ? 'Откройте оплату, чтобы увидеть причину и доступные действия.'
                        : 'В карточке оплаты видны услуги, аванс и статус сверки.',
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilterChip(
                      label: const Text('Только на сверке'),
                      selected: review,
                      onSelected: (value) => setState(() {
                        review = value;
                        offset = 0;
                      }),
                    ),
                  ),
                  if (rows.isEmpty)
                    ReceiptHint(
                      review ? 'Нет оплат на сверке' : 'Нет оплат',
                      icon: Icons.receipt_long_outlined,
                    ),
                  const SizedBox(height: 8),
                ],
              );
            }
            if (index > rows.length) {
              return Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (offset > 0)
                    TextButton(
                      onPressed: () => setState(() => offset -= limit),
                      child: const _ButtonLabel(
                        Icons.chevron_left,
                        'Предыдущие',
                      ),
                    ),
                  if (rows.length == limit)
                    TextButton(
                      onPressed: () => setState(() => offset += limit),
                      child: const _ButtonLabel(
                        Icons.chevron_right,
                        'Следующие',
                      ),
                    ),
                ],
              );
            }
            final row = rows[index - 1];
            final bank = row['method'] == 'bank';
            final tone = bank ? ReceiptTone.bank : ReceiptTone.cash;
            return _Panel(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ReceiptLabel(
                        '${_method(row)} · № ${row['id']}',
                        tone: tone,
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
                _amount(
                  bank ? 'Безналичная оплата' : 'Наличные',
                  row['amount_cents'],
                  bold: true,
                ),
                Text(
                  'ЛС ${row['account_number'] ?? '—'} · ${_stamp(row['payment_date'])}',
                ),
                if (!bank)
                  Text('Кассир · ${row['cashier_name'] ?? 'Не указан'}'),
                if (row['account_name'] != null)
                  Text('${bank ? 'Счёт' : 'Касса'} · ${row['account_name']}'),
                Text(
                  _paymentStatus(row),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (row['needs_review'] == true)
                  ReceiptHint(
                    row['review_reason'] ?? 'Требуется сверка',
                    icon: Icons.fact_check_outlined,
                    tone: ReceiptTone.review,
                  ),
              ],
              onTap: () async {
                await _open(
                  context,
                  api,
                  CashReceiptScreen(paymentId: row['id']),
                );
                if (mounted) reload();
              },
            );
          },
        );
      },
    );
  }
}

class _PaymentDetail extends ConsumerWidget {
  const _PaymentDetail(this.api, this.id, {super.key});
  final FinanceApi api;
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final can = ref.watch(permissionStateProvider).hasPermission;
    final journal = can('finance.read');
    return _Page(
      api: api,
      title: 'Оплата № $id',
      readKeys: ['$_paymentPath/$id'],
      load: () => api.get('$_paymentPath/$id'),
      loadFresh: () => api.getFresh('$_paymentPath/$id'),
      content: (data, reload) {
        final row = data as _Row;
        final bank = row['method'] == 'bank';
        final period = [
          row['period_from'],
          row['period_to'],
        ].whereType<String>().map(_stamp).join(' — ');
        final channel = switch (row['channel']) {
          'manual' => 'Разнесено вручную',
          'auto' => 'Автораспределение',
          'offline' => 'Автономная касса',
          'legacy' => 'История кассы',
          'bank_qr' => 'Перевод по QR',
          'reconcile' => 'Сверка чеков',
          _ => '—',
        };
        final historical =
            row['channel'] == 'legacy' || row['channel'] == 'reconcile';
        final acceptance = switch (row['accepted_time_estimated']) {
          true =>
            'Расчётное время приёма по регистрации чека ${_stamp(row['accepted_at'])}',
          null when historical => 'Время приёма не указано',
          _ => 'Приём ${_stamp(row['accepted_at'])}',
        };
        final local = row['offline_accepted_cents'] as int?;
        final amount = row['amount_cents'] as int;
        final history = _rows(row['history']);
        final allocations = _rows(row['allocations']);
        final allowed = (row['allowed_directions'] as List? ?? []).toSet();
        final canAllocate =
            journal &&
            can('finance.correct') &&
            row['can_allocate'] == true &&
            !bank &&
            row['needs_review'] != true &&
            row['status'] == 'posted';
        final repeated =
            allocations.map((part) => part['direction']).toSet().length !=
            allocations.length;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FinanceSyncBar(api: api, keys: ['$_paymentPath/$id']),
            _PaymentSummary(row),
            if (row['needs_review'] == true)
              _Warning(row['review_reason'] ?? 'Требуется сверка'),
            if (local != null) ...[
              _amount('На устройстве', local),
              if (local != amount)
                _amount('Разница после синхронизации', amount - local),
            ],
            if (row['needs_review'] == true && row['can_review'] == true)
              FilledButton(
                onPressed: () async {
                  await _open(context, api, _PaymentReview(api, row));
                  if (context.mounted) reload();
                },
                child: const _ButtonLabel(
                  Icons.fact_check_outlined,
                  'Разобрать расхождение',
                ),
              ),
            _heading(context, 'Лицевой счёт ${row['account_number'] ?? '—'}'),
            if (can(PermissionKey.accountRead) &&
                row['payment_document_id'] != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    await Navigator.of(context).pushNamed(
                      '/finance/document',
                      arguments: row['payment_document_id'],
                    );
                    if (context.mounted) reload();
                  },
                  icon: const Icon(Icons.description_outlined),
                  label: Text(
                    'Платёжный документ № ${row['payment_document_id']}',
                  ),
                ),
              )
            else if (row['payment_document_id'] != null)
              Text('Платёжный документ № ${row['payment_document_id']}'),
            if (period.isNotEmpty) Text('Период $period'),
            Text('Дата оплаты ${_stamp(row['payment_date'])}'),
            Text('$acceptance · $channel'),
            Text('Синхронизация ${_stamp(row['synced_at'])}'),
            if (!bank) Text('Кассир · ${row['cashier_name'] ?? 'Не указан'}'),
            if (row['shift_id'] != null)
              if (journal || can('finance.cashier') || can('finance.reconcile'))
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.point_of_sale_outlined),
                    label: Text('Смена № ${row['shift_id']}'),
                    onPressed: () async {
                      await Navigator.of(context).pushNamed(
                        '/finance/shifts',
                        arguments: row['shift_id'],
                      );
                      if (context.mounted) reload();
                    },
                  ),
                )
              else
                Text('Смена № ${row['shift_id']}'),
            if (row['account_name'] != null)
              Text('${bank ? 'Счёт' : 'Касса'} · ${row['account_name']}')
            else if (row['account_id'] != null)
              Text('${bank ? 'Счёт' : 'Касса'} № ${row['account_id']}'),
            if (!bank && row['cash_register'] != null)
              Text('Аппарат · ${row['cash_register']}'),
            if (bank && row['candidate_id'] != null)
              Text('Банковская сверка № ${row['candidate_id']}'),
            if (row['tx_group_id'] != null)
              SelectableText('Группа ${row['tx_group_id']}'),
            _heading(context, 'Услуги'),
            _Panel(
              spacing: 2,
              children: [
                for (final service in _rows(row['services']))
                  _amount(service['label'], service['amount_cents']),
                _amount('В том числе аванс', row['advance_cents'], bold: true),
              ],
            ),
            if (journal &&
                (allocations.isNotEmpty || row['status'] == 'posted')) ...[
              _heading(context, 'Направления платежа'),
              if (allocations.isEmpty)
                _amount(_directions['unallocated']!, amount),
              for (final part in allocations)
                _amount(
                  _directions[part['direction']] ?? 'Направление не указано',
                  part['amount_cents'],
                ),
              if (repeated)
                _Warning(
                  'Направления повторяются. Проверьте данные чека.',
                  onRetry: reload,
                )
              else if (canAllocate && allowed.any(_directions.containsKey))
                OutlinedButton.icon(
                  onPressed: () async {
                    await _open(context, api, _DirectionForm(api, row));
                    if (context.mounted) reload();
                  },
                  icon: const Icon(Icons.pie_chart_outline),
                  label: const Text('Распределить по направлениям'),
                ),
            ],
            const SizedBox(height: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (can(PermissionKey.accountRead) &&
                    !['cancelled', 'refunded'].contains(row['status']) &&
                    (row['tx_group_id'] != null || row['operation_id'] != null))
                  OutlinedButton.icon(
                    icon: const Icon(Icons.receipt_long),
                    label: const Text('Открыть чек'),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => _inSession(
                        api,
                        CashierReceiptDialog(
                          docId: row['payment_document_id'],
                          initialTxGroupId: row['tx_group_id'],
                          initialOperationId: row['operation_id'],
                          fromFinance: true,
                        ),
                      ),
                    ),
                  ),
                if (journal && row['entry_id'] != null)
                  OutlinedButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).pushNamed('/finance/entry', arguments: row['entry_id']),
                    child: _ButtonLabel(
                      Icons.swap_horiz_rounded,
                      'Движение № ${row['entry_id']}',
                    ),
                  ),
                if (bank && row['channel'] != 'bank_qr')
                  _BankProofCard(api, row, reload),
                if (bank && (can('finance.reconcile') || journal))
                  OutlinedButton(
                    onPressed: () async {
                      await Navigator.of(context).pushNamed(
                        '/finance/bank',
                        arguments: row['candidate_id'],
                      );
                      if (context.mounted) reload();
                    },
                    child: const _ButtonLabel(
                      Icons.account_balance_outlined,
                      'Банковская сверка',
                    ),
                  ),
              ],
            ),
            if (history.isNotEmpty) _heading(context, 'История оплаты'),
            for (final event in history.reversed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(event['action']),
                subtitle: Text(
                  [
                    '${_stamp(event['at'])} · сотрудник № ${event['actor_id']}',
                    if (event['reason'] != null) event['reason'],
                    if (journal && event['allocations'] != null) ...[
                      'Было — ${_distributionLabel(_rows(event['before_allocations']), amount)}',
                      'Стало — ${_distributionLabel(_rows(event['allocations']), amount)}',
                    ],
                    if (event['entry_id'] != null)
                      'Движение № ${event['entry_id']}',
                  ].join('\n'),
                ),
                onTap: !journal || event['entry_id'] == null
                    ? null
                    : () => Navigator.of(context).pushNamed(
                        '/finance/entry',
                        arguments: event['entry_id'],
                      ),
              ),
          ],
        );
      },
    );
  }
}

bool _paymentChanged(_Row before, _Row after) {
  // Состояние банка и доступность исправления меняются и без правки чека.
  for (final key in const [
    'id',
    'version',
    'amount_cents',
    'status',
    'entry_id',
    'account_id',
    'needs_review',
    'can_review',
    'can_post',
    'can_allocate',
    'can_attach_bank_proof',
    'candidate_status',
  ]) {
    if (before[key] != after[key]) return true;
  }
  return jsonEncode(before['allowed_directions']) !=
      jsonEncode(after['allowed_directions']);
}

class _PaymentReview extends StatefulWidget {
  const _PaymentReview(this.api, this.row);
  final FinanceApi api;
  final _Row row;

  @override
  State<_PaymentReview> createState() => _PaymentReviewState();
}

class _PaymentReviewState extends State<_PaymentReview> {
  int? account;
  DateTime? day;
  final reasonInput = TextEditingController();

  @override
  void dispose() {
    reasonInput.dispose();
    super.dispose();
  }

  String? action;

  Future<_Row> _options({bool verify = false}) async {
    if (widget.row['can_post'] != true || widget.row['method'] != 'cashier') {
      return {};
    }
    final read = verify ? widget.api.getFresh : widget.api.get;
    final result = await Future.wait([read('/context'), read('/accounts')]);
    return {
      'today': result.first['today'],
      'accounts': _rows(result.last)
          .where(
            (a) =>
                a['active'] == true &&
                a['kind'] == 'cash' &&
                (widget.row['shift_id'] == null ||
                    widget.row['account_id'] == a['id']) &&
                a['opening_date'] != null &&
                (a['opening_date'] as String).compareTo(
                      result.first['today'],
                    ) <=
                    0,
          )
          .toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final api = widget.api;
    final row = widget.row;
    final id = row['id'];
    final post = action == 'post';
    final reason = reasonInput.text.trim();
    final keys = [
      '$_paymentPath/$id',
      if (row['can_post'] == true && row['method'] == 'cashier') ...[
        '/context',
        '/accounts',
      ],
    ];
    return _Page(
      api: api,
      readKeys: keys,
      editPayment: row,
      title: 'Сверка оплаты № $id',
      load: _options,
      loadFresh: () => _options(verify: true),
      content: (data, reload) {
        final accounts = _rows(data['accounts']);
        final point = accounts.where((a) => a['id'] == account).firstOrNull;
        final date = day?.toIso8601String().substring(0, 10);
        final validDate =
            date != null &&
            point != null &&
            date.compareTo(point['opening_date']) >= 0 &&
            date.compareTo(data['today']) <= 0;
        return _Fields(
          children: [
            FinanceSyncBar(api: api, keys: keys),
            _PaymentSummary(row),
            Text('Лицевой счёт ${row['account_number'] ?? '—'}'),
            Text('Дата оплаты ${_stamp(row['payment_date'])}'),
            if (row['review_reason'] != null) _Warning(row['review_reason']),
            _heading(context, 'Результат сверки'),
            _choices(
              'Выберите действие',
              [
                {
                  'id': 0,
                  'name': 'Закрыть без движения денег',
                  'hint':
                      'Сумма уже учтена или приход не нужен. Остаток не изменится.',
                },
                if (accounts.isNotEmpty)
                  {
                    'id': 1,
                    'name': 'Провести в кассе',
                    'hint':
                        'Только если вы получили наличные и ещё не учли их в кассе.',
                  },
              ],
              action == null
                  ? null
                  : post
                  ? 1
                  : 0,
              (index) => setState(() {
                action = switch (index) {
                  0 => 'resolve',
                  1 => 'post',
                  _ => null,
                };
              }),
            ),
            if (row['can_post'] == true && accounts.isEmpty)
              const Text(
                'Для проведения нужна активная касса с подтверждённым остатком.',
              ),
            if (post) ...[
              _choices(
                'Подтвердите кассу',
                accounts,
                account,
                (id) => setState(() {
                  account = id;
                  day = null;
                }),
              ),
              if (account != null && point == null)
                const _Warning('Выбранная касса недоступна. Проверьте выбор.')
              else if (date != null && !validDate)
                const _Warning('Проверьте дату проведения по выбранной кассе.'),
              Text(
                point == null
                    ? 'Сначала выберите кассу.'
                    : 'Укажите дату прихода от ${_stamp(point['opening_date'])} до ${_stamp(data['today'])}.',
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(
                  day == null ? 'Указать дату проведения' : _stamp(date),
                ),
                onPressed: point == null
                    ? null
                    : () async {
                        final today = DateTime.parse(data['today']);
                        final selected = await showDatePicker(
                          context: context,
                          firstDate: DateTime.parse(point['opening_date']),
                          initialDate: validDate ? day : today,
                          lastDate: today,
                          currentDate: today,
                          builder: (_, child) => _inSession(api, child!),
                        );
                        if (mounted && selected != null) {
                          setState(() => day = selected);
                        }
                      },
              ),
            ],
            TextField(
              controller: reasonInput,
              maxLength: 500,
              maxLines: null,
              decoration: InputDecoration(
                labelText: 'Основание решения',
                hintText: action == null
                    ? 'Что показала проверка?'
                    : post
                    ? 'Чем подтверждён приход?'
                    : 'Почему приход не требуется?',
                hintMaxLines: 3,
                helperText: 'Укажите не менее 3 символов',
                helperMaxLines: 3,
                errorText: reason.isNotEmpty && reason.length < 3
                    ? 'Слишком короткое основание'
                    : null,
                errorMaxLines: 3,
              ),
              onChanged: (_) => setState(() {}),
            ),
            _PaymentDraft(
              api,
              row,
              'review',
              fields: () => {
                'reason': reasonInput.text,
                'action': action,
                'account': account,
                'day': date,
              },
              restore: (values) => setState(() {
                reasonInput.text = values['reason'] ?? '';
                action = values['action'];
                account = values['account'];
                day = DateTime.tryParse(values['day'] ?? '');
              }),
            ),
            _Submit(
              api,
              post ? 'Подтвердить приход' : 'Завершить сверку',
              enabled:
                  action != null && reason.length >= 3 && (!post || validDate),
              summary: [
                'Оплата № $id · ${formatMoney(row['amount_cents'])}',
                if (post)
                  'Приход в кассу «${point?['name']}» · ${_stamp(date)}'
                else
                  'Остатки не изменятся.',
                reason,
              ].join('\n'),
              check: () => Navigator.pop(context),
              submit: () async {
                await api.post('$_paymentPath/$id/review', {
                  'version': row['version'],
                  'reason': reason,
                  'action': action,
                  if (post) ...{'account_id': account, 'occurred_on': date},
                });
                if (context.mounted) {
                  await _finishPayment(context, api, row, 'review');
                }
              },
            ),
          ],
        );
      },
    );
  }
}

class _DirectionForm extends StatefulWidget {
  const _DirectionForm(this.api, this.row);
  final FinanceApi api;
  final _Row row;

  @override
  State<_DirectionForm> createState() => _DirectionFormState();
}

class _DirectionFormState extends State<_DirectionForm> {
  final reason = TextEditingController();
  late final initial = {
    for (final item in _rows(widget.row['allocations']))
      item['direction'] as String: item['amount_cents'] as int,
  };

  // У каждого доступного направления ровно одно поле, в том числе у УК + РСО.
  late final inputs = {
    for (final key in _directions.keys)
      if ((widget.row['allowed_directions'] as List).contains(key))
        key: TextEditingController(
          text: initial.containsKey(key) ? _rubles(initial[key]!) : '',
        ),
  };

  String _rubles(int cents) =>
      '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';

  @override
  void dispose() {
    for (final controller in inputs.values) {
      controller.dispose();
    }
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final amount = row['amount_cents'] as int;
    final parts = <String, int>{};
    final invalid = <String>{};
    for (final field in inputs.entries) {
      final text = field.value.text.trim();
      if (text.isEmpty) continue;
      final cents = parseMoney(text);
      if (cents == null || cents <= 0 || cents > amount) {
        invalid.add(field.key);
      } else {
        parts[field.key] = cents;
      }
    }
    final remaining = amount - parts.values.fold<int>(0, (a, b) => a + b);
    final basis = reason.text.trim();
    final changed =
        parts.length != initial.length ||
        parts.entries.any((e) => initial[e.key] != e.value);
    final complete = invalid.isEmpty && remaining == 0 && parts.isNotEmpty;
    final validReason = basis.runes.length >= 3 && basis.runes.length <= 500;
    return _Page(
      title: 'Распределение оплаты № ${row['id']}',
      api: widget.api,
      readKeys: ['$_paymentPath/${row['id']}'],
      editPayment: row,
      load: () async => null,
      content: (_, _) => _Fields(
        children: [
          FinanceSyncBar(api: widget.api, keys: ['$_paymentPath/${row['id']}']),
          _amount('Сумма чека', amount, bold: true),
          for (final service in _rows(row['services']))
            _amount(service['label'], service['amount_cents']),
          const ReceiptHint(
            'Укажите доли в рублях, лишние поля оставьте пустыми. «Остаток» заполнит последнюю долю. В журнале останется один приход.',
            icon: Icons.pie_chart_outline,
          ),
          for (final field in inputs.entries)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                Text(
                  _directions[field.key]!,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                TextField(
                  key: ValueKey('receipt-direction-${field.key}'),
                  controller: field.value,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: '0,00',
                    suffixText: '₽',
                    errorText: invalid.contains(field.key)
                        ? 'От 0,01 ₽ до ${formatMoney(amount)}, с точностью до копейки'
                        : null,
                    errorMaxLines: 6,
                    suffixIcon: field.value.text.isNotEmpty
                        ? IconButton(
                            tooltip: 'Очистить · ${_directions[field.key]}',
                            onPressed: () => setState(field.value.clear),
                            icon: const Icon(Icons.clear),
                          )
                        : remaining > 0 && invalid.isEmpty
                        ? TextButton(
                            onPressed: () => setState(
                              () => field.value.text = _rubles(remaining),
                            ),
                            child: const Text('Остаток'),
                          )
                        : null,
                  ),
                ),
              ],
            ),
          if (invalid.isEmpty)
            ReceiptLabel(
              switch (remaining) {
                0 => 'Сумма совпадает с чеком',
                > 0 => 'Осталось распределить ${formatMoney(remaining)}',
                _ => 'Сверх суммы чека ${formatMoney(-remaining)}',
              },
              tone: remaining == 0 ? ReceiptTone.cash : ReceiptTone.review,
              icon: remaining == 0
                  ? Icons.check_rounded
                  : Icons.pie_chart_outline,
            ),
          if (complete && !changed)
            const Text('Доли совпадают с текущим распределением.'),
          TextField(
            key: const ValueKey('receipt-allocation-reason'),
            controller: reason,
            maxLines: null,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: 'Основание',
              hintText: 'Например, по услугам в чеке',
              hintMaxLines: 3,
              errorMaxLines: 3,
              errorText: reason.text.isNotEmpty && !validReason
                  ? 'Укажите от 3 до 500 символов'
                  : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
          _PaymentDraft(
            widget.api,
            row,
            'directions',
            fields: () => {
              'reason': reason.text,
              for (final field in inputs.entries) field.key: field.value.text,
            },
            restore: (values) => setState(() {
              reason.text = values['reason'] ?? '';
              for (final field in inputs.entries) {
                field.value.text = values[field.key] ?? '';
              }
            }),
          ),
          _Submit(
            widget.api,
            'Сохранить распределение',
            enabled: complete && changed && validReason,
            summary: [
              'Оплата № ${row['id']} · ${formatMoney(amount)}',
              for (final part in parts.entries)
                '${_directions[part.key]} · ${formatMoney(part.value)}',
              basis,
              'Остаток кассы не изменится.',
            ].join('\n'),
            check: () => Navigator.pop(context),
            submit: () async {
              await widget.api.post('$_paymentPath/${row['id']}/directions', {
                'version': row['version'],
                'reason': basis,
                'allocations': [
                  for (final part in parts.entries)
                    {'direction': part.key, 'amount_cents': part.value},
                ],
              });
              if (context.mounted) {
                await _finishPayment(context, widget.api, row, 'directions');
              }
            },
          ),
        ],
      ),
    );
  }
}
