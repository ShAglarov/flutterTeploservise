part of 'screens.dart';

const _paymentPath = '/receipts/payments';

String _method(_Row row) => row['method'] == 'bank' ? 'Банк' : 'Касса';
String _paymentStatus(_Row row) => switch (row['status']) {
  'posted' => 'Проведено',
  'cancelled' => 'Отменено',
  'refunded' => 'Деньги возвращены',
  'history' => 'Для справки',
  'bank' => switch (row['candidate_status']) {
    'conflict' => 'Расхождение с банком',
    'ignored' => 'Отклонено при банковской сверке',
    'matched' => 'Подтверждено банком',
    _ => 'Передано на сверку с банком',
  },
  _ => 'Ожидает проверки',
};

class _PaymentList extends ConsumerStatefulWidget {
  const _PaymentList(this.api, {this.shiftId, this.review = false, super.key});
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
    final canReconcile = ref
        .watch(permissionStateProvider)
        .hasPermission('finance.reconcile');
    return _Page(
      key: ValueKey((review, offset)),
      title: shift == null ? 'Оплаты жильцов' : 'Оплаты смены № $shift',
      load: () => api.get(
        _paymentPath,
        query: {
          'shift_id': ?shift,
          if (review) 'review': true,
          'offset': offset,
          'limit': limit,
        },
      ),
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
                  if (shift == null && canReconcile)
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
                    Text(review ? 'Нет оплат на сверке' : 'Нет оплат'),
                ],
              );
            }
            if (index > rows.length) {
              return Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  if (offset > 0)
                    TextButton(
                      onPressed: () => setState(() => offset -= limit),
                      child: const Text('Предыдущие'),
                    ),
                  if (rows.length == limit)
                    TextButton(
                      onPressed: () => setState(() => offset += limit),
                      child: const Text('Следующие'),
                    ),
                ],
              );
            }
            final row = rows[index - 1];
            return Card(
              child: ListTile(
                title: _amount(
                  '${_method(row)} · № ${row['id']}',
                  row['amount_cents'],
                  bold: true,
                ),
                subtitle: Text(
                  [
                    'ЛС ${row['account_number'] ?? '—'} · ${_stamp(row['payment_date'])}',
                    _paymentStatus(row),
                    if (row['needs_review'] == true)
                      row['review_reason'] ?? 'Требуется сверка',
                  ].join('\n'),
                ),
                onTap: () async {
                  await _open(
                    context,
                    api,
                    CashReceiptScreen(paymentId: row['id']),
                  );
                  if (mounted) reload();
                },
              ),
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
      title: 'Оплата № $id',
      load: () => api.get('$_paymentPath/$id'),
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
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              formatMoney(amount),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            Text('${_method(row)} · ${_paymentStatus(row)}'),
            if (row['needs_review'] == true)
              _Warning(row['review_reason'] ?? 'Требуется сверка'),
            if (local != null) ...[
              _amount('На устройстве', local),
              if (local != amount)
                _amount('Разница после синхронизации', amount - local),
            ],
            _heading(context, 'Лицевой счёт ${row['account_number'] ?? '—'}'),
            Text('Платёжный документ № ${row['payment_document_id']}'),
            if (period.isNotEmpty) Text('Период $period'),
            Text('Дата оплаты ${_stamp(row['payment_date'])}'),
            Text('$acceptance · $channel'),
            Text('Синхронизация ${_stamp(row['synced_at'])}'),
            Text('Кассир · ${row['cashier_name'] ?? 'Не указан'}'),
            if (row['shift_id'] != null) Text('Смена № ${row['shift_id']}'),
            if (row['account_id'] != null)
              Text('${bank ? 'Счёт' : 'Касса'} № ${row['account_id']}'),
            if (bank && row['candidate_id'] != null)
              Text('Банковская сверка № ${row['candidate_id']}'),
            if (row['tx_group_id'] != null)
              SelectableText('Группа ${row['tx_group_id']}'),
            _heading(context, 'Услуги'),
            for (final service in _rows(row['services']))
              _amount(service['label'], service['amount_cents']),
            _amount('В том числе аванс', row['advance_cents'], bold: true),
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
                child: Text('Движение № ${row['entry_id']}'),
              ),
            if (bank && (can('finance.reconcile') || journal))
              OutlinedButton(
                onPressed: () async {
                  await Navigator.of(context).pushNamed('/finance/bank');
                  if (context.mounted) reload();
                },
                child: const Text('Банковская сверка'),
              ),
            if (row['needs_review'] == true && row['can_review'] == true)
              FilledButton(
                onPressed: () async {
                  await _open(context, api, _PaymentReview(api, row));
                  if (context.mounted) reload();
                },
                child: const Text('Разобрать расхождение'),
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

  Future<_Row> _options() async {
    if (widget.row['can_post'] != true || widget.row['method'] != 'cashier') {
      return {};
    }
    final result = await Future.wait([
      widget.api.get('/context'),
      widget.api.get('/accounts'),
    ]);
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
    return _Page(
      title: 'Сверка оплаты № $id',
      load: _options,
      content: (data, reload) {
        final accounts = _rows(data['accounts']);
        final point = accounts.where((a) => a['id'] == account).firstOrNull;
        final date = day?.toIso8601String().substring(0, 10);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _amount(
              'ЛС ${row['account_number'] ?? '—'}',
              row['amount_cents'],
              bold: true,
            ),
            Text('Дата оплаты ${_stamp(row['payment_date'])}'),
            if (row['review_reason'] != null) _Warning(row['review_reason']),
            _heading(context, 'Результат сверки'),
            _choices(
              'Выберите действие',
              [
                {'id': 0, 'name': 'Закрыть без движения денег'},
                if (accounts.isNotEmpty) {'id': 1, 'name': 'Провести в кассе'},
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
                          initialDate: day ?? today,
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
              decoration: const InputDecoration(labelText: 'Основание решения'),
              onChanged: (_) => setState(() {}),
            ),
            _Submit(
              api,
              post ? 'Подтвердить приход' : 'Завершить сверку',
              enabled:
                  action != null &&
                  reason.length >= 3 &&
                  (!post || point != null && date != null),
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
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ],
        );
      },
    );
  }
}
