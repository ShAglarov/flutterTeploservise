part of 'screens.dart';

const _shiftPath = '/receipts/shifts';

Future<_Row> _loadShift(WidgetRef ref, FinanceApi api, String path) async {
  final context = ref.context;
  final data = await api.get(path) as _Row;
  if (context.mounted && identical(ref.read(financeApiProvider), api)) {
    ref.read(cashierPausedProvider.notifier).updateFrom(data);
  }
  return data;
}

String _difference(int delta) => switch (delta) {
  0 => 'Суммы совпадают',
  < 0 => 'Недостача ${formatMoney(-delta)}',
  _ => 'Излишек ${formatMoney(delta)}',
};

String _status(_Row shift) => [
  if (shift['status'] == 'open') 'Открыта' else 'Закрыта',
  if (shift['needs_review'] == true)
    'Нужна сверка'
  else if (shift['reviewed_at'] != null)
    'Сверено',
  if (shift['receiver_id'] != null && shift['received_at'] == null)
    'Ожидает приёмки',
].join(' · ');

// Очередь общая для кассы и других разделов. Не смешиваем смены, пользователей
// и организации. Старые автономные чеки без shift_id требуют проверки.
int? _pendingHere(WidgetRef ref, {int? shiftId}) {
  final actor = ref.watch(outboxActorScopeProvider);
  final items = ref.watch(outboxActiveItemsProvider).asData?.value;
  if (items == null || actor.userId <= 0 || actor.organizationId <= 0) {
    return null;
  }
  return items.where((item) {
    if (item.userId != actor.userId ||
        item.organizationId != actor.organizationId ||
        !OutboxOperationType.isCashierOperation(item.operationType)) {
      return false;
    }
    try {
      final data = jsonDecode(item.payloadJson);
      if (data is! Map || shiftId == null) return true;
      return data['payment_method'] != 'bank' &&
          (data['shift_id'] == null || data['shift_id'] == shiftId);
    } on FormatException {
      return true;
    }
  }).length;
}

String _deviceNote(int? count) => switch (count) {
  null => 'Очередь этого устройства не проверена',
  0 => '',
  _ => 'На этом устройстве ждут синхронизации операции кассы ($count)',
};

Widget _localQueue(
  BuildContext context,
  FinanceApi api,
  int? count, [
  VoidCallback? reload,
]) => Card(
  child: ListTile(
    leading: const Icon(Icons.sync_problem),
    title: Text(_deviceNote(count)),
    subtitle: const Text('Проверить очередь отправки'),
    onTap: () async {
      await _open(context, api, const SyncQueueScreen());
      if (context.mounted) reload?.call();
    },
  ),
);

class _ShiftList extends ConsumerStatefulWidget {
  const _ShiftList(this.api, {super.key});
  final FinanceApi api;

  @override
  ConsumerState<_ShiftList> createState() => _ShiftListState();
}

class _ShiftListState extends ConsumerState<_ShiftList> {
  int? account;
  bool attention = false;
  final requests = <int, String>{};

  @override
  Widget build(BuildContext context) {
    final cashier = ref
        .watch(permissionStateProvider)
        .hasPermission('finance.cashier');
    final pending = cashier ? _pendingHere(ref) : 0;
    final api = widget.api;
    return _Page(
      title: 'Кассовые смены',
      load: () => _loadShift(ref, api, _shiftPath),
      content: (data, reload) {
        final paused = data['enabled'] == false;
        final starting = data['cashier_started'] == false;
        final accounts = _rows(data['accounts']);
        final all = _rows(data['shifts']);
        final active = all.where((s) => s['status'] == 'open');
        final own = active.any((s) => s['can_close'] == true);
        // Первый POST мог сохраниться, даже если его ответ был потерян.
        if (own) requests.clear();
        final shifts = all
            .where(
              (s) =>
                  !attention ||
                  s['needs_review'] == true ||
                  s['can_receive'] == true ||
                  (s['pending_count'] ?? 0) > 0,
            )
            .toList();
        final available = accounts
            .where(
              (a) =>
                  a['opening_date'] != null &&
                  !all.any(
                    (s) =>
                        s['account_id'] == a['id'] &&
                        (s['status'] == 'open' ||
                            s['receiver_id'] != null &&
                                s['received_at'] == null),
                  ),
            )
            .toList();
        final point = available.where((a) => a['id'] == account).firstOrNull;
        Future<void> visit(Widget page) async {
          await _open(context, api, page);
          if (mounted) reload();
        }

        return ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: shifts.length + 1,
          itemBuilder: (_, i) {
            if (i == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (paused) const _Warning(cashierPauseNotice),
                  if (cashier && accounts.any((a) => a['opening_date'] == null))
                    OutlinedButton.icon(
                      icon: const Icon(Icons.calculate_outlined),
                      label: const Text('Пересчёт наличных'),
                      onPressed: paused
                          ? null
                          : () async {
                              await Navigator.of(
                                context,
                              ).pushNamed('/finance/counts');
                              if (mounted) reload();
                            },
                    ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.receipt_long),
                        onPressed: () => visit(_PaymentList(api)),
                        label: const Text('Оплаты жильцов'),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.fact_check_outlined),
                        onPressed: () => visit(_PaymentList(api, review: true)),
                        label: const Text('Оплаты на сверке'),
                      ),
                    ],
                  ),
                  if (pending != 0) _localQueue(context, api, pending, reload),
                  if (cashier && !own && !paused) ...[
                    _heading(context, 'Новая смена'),
                    if (starting)
                      const Text('Первая смена. $cashierStartNotice'),
                    if (accounts.isEmpty)
                      const Text(
                        'Нет назначенных касс. Обратитесь к бухгалтеру.',
                      ),
                    for (final a in accounts.where(
                      (a) => a['opening_date'] == null,
                    ))
                      Text('${a['name']} · Остаток не задан'),
                    if (available.isEmpty &&
                        accounts.any((a) => a['opening_date'] != null))
                      const Text(
                        'Касса занята или ожидает подтверждения передачи.',
                      ),
                    if (available.isNotEmpty) ...[
                      _choices(
                        'Выберите точку приёма платежей',
                        available,
                        account,
                        (id) => setState(() => account = id),
                      ),
                      _Submit(
                        api,
                        'Открыть смену',
                        enabled: point != null,
                        summary:
                            'Касса «${point?['name']}». Приём наличных будет связан с этой точкой.'
                            '${starting ? '\n\n$cashierStartNotice' : ''}',
                        check: reload,
                        submit: () async {
                          final id = point!['id'] as int;
                          final opened = await api.post(_shiftPath, {
                            'account_id': id,
                            'request_id': requests.putIfAbsent(
                              id,
                              () => const Uuid().v4(),
                            ),
                          });
                          if (!mounted) return;
                          account = null;
                          requests.remove(id);
                          attention = false;
                          await visit(_ShiftDetail(api, opened['id'], data));
                        },
                      ),
                    ],
                  ],
                  _heading(context, 'История смен'),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilterChip(
                      label: const Text('Требуют внимания'),
                      selected: attention,
                      onSelected: (value) => setState(() => attention = value),
                    ),
                  ),
                  if (shifts.isEmpty) const Text('Нет смен для отображения'),
                ],
              );
            }
            final shift = shifts[i - 1];
            return Card(
              child: ListTile(
                title: Text('${shift['name']} · № ${shift['id']}'),
                subtitle: Text(
                  [
                    '${shift['cashier_name']} · ${_stamp(shift['opened_at'])}',
                    _status(shift),
                    'По журналу ${formatMoney(shift['expected_cents'])}',
                    if ((shift['difference_cents'] ?? 0) != 0)
                      _difference(shift['difference_cents']),
                    if ((shift['pending_count'] ?? 0) > 0)
                      'Оплат на проверке — ${shift['pending_count']}',
                  ].join('\n'),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => visit(_ShiftDetail(api, shift['id'], data)),
              ),
            );
          },
        );
      },
    );
  }
}

class _ShiftDetail extends ConsumerWidget {
  const _ShiftDetail(this.api, this.id, this.directory);
  final FinanceApi api;
  final int id;
  final _Row? directory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permissions = ref.watch(permissionStateProvider);
    final mayRead = permissions.hasPermission('finance.read');
    return _Page(
      title: 'Смена № $id',
      load: () async {
        final shift = await _loadShift(ref, api, '$_shiftPath/$id');
        final contacts = directory ?? await api.get(_shiftPath) as _Row;
        return (shift, contacts);
      },
      content: (data, reload) {
        final (shift, directory) = data as (_Row, _Row);
        final paused = shift['enabled'] == false;
        final cashiers = _rows(
          directory['accounts'],
        ).where((a) => a['id'] == shift['account_id']).firstOrNull?['cashiers'];
        final pending = shift['pending_count'] ?? 0;
        final filename = shift['document_name'] as String?;
        Future<void> openPage(Widget widget) async {
          await _open(context, api, widget);
          if (context.mounted) reload();
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              shift['name'],
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text('${shift['cashier_name']} · ${_status(shift)}'),
            if (paused) const _Warning(cashierPauseNotice),
            Text('Начало ${_stamp(shift['opened_at'])}'),
            if (shift['closed_at'] != null)
              Text('Конец ${_stamp(shift['closed_at'])}'),
            _heading(context, 'Наличные'),
            for (final field in const {
              'opening_cents': 'На начало смены',
              'income_cents': 'Поступило',
              'expense_cents': 'Выдано',
              'refund_income_cents': 'Возвраты плательщикам',
              'refund_expense_cents': 'Возвраты расходов',
              'transfer_in_cents': 'Переводы в кассу',
              'transfer_out_cents': 'Переводы из кассы',
            }.entries)
              _amount(field.value, shift[field.key]),
            if ((shift['correction_cents'] ?? 0) != 0)
              _amount('Исправления без выдачи', shift['correction_cents']),
            if ((shift['in_transit_cents'] ?? 0) > 0)
              _amount(
                shift['status'] == 'open'
                    ? 'Из них в пути'
                    : 'Из них в пути на момент закрытия',
                shift['in_transit_cents'],
              ),
            const Divider(),
            _amount('По журналу', shift['expected_cents'], bold: true),
            if (shift['counted_cents'] != null) ...[
              _amount('По пересчёту', shift['counted_cents'], bold: true),
              Text(_difference(shift['difference_cents'])),
            ],
            if (pending > 0) _Warning('Оплат на проверке — $pending'),
            if ((shift['late_count'] ?? 0) > 0)
              Text(
                'Поздних оплат — ${shift['late_count']}. Подписанный итог сохранён.',
              ),
            if (shift['devices'] != null) Text(shift['devices']),
            if (shift['comment'] != null) Text(shift['comment']),
            if (shift['reviewer_name'] != null)
              Text('Проверяет ${shift['reviewer_name']}'),
            if (shift['decision'] != null)
              Text(
                'Решение от ${_stamp(shift['reviewed_at'])} · ${shift['decision']}',
              ),
            if (shift['receiver_name'] != null)
              Text(
                '${shift['received_at'] == null ? 'Передача ожидает подтверждения' : 'Касса принята ${_stamp(shift['received_at'])}'} · ${shift['receiver_name']}',
              ),
            if (shift['has_document'] == true && filename != null)
              OutlinedButton.icon(
                onPressed: () => _open(
                  context,
                  api,
                  PrivateDocumentViewerScreen(
                    title: 'Документ смены № $id',
                    filename: filename,
                    mimeType: switch (filename.split('.').last.toLowerCase()) {
                      'pdf' => 'application/pdf',
                      'png' => 'image/png',
                      _ => 'image/jpeg',
                    },
                    loadBytes: () => api.bytes('$_shiftPath/$id/document'),
                  ),
                ),
                icon: const Icon(Icons.attach_file),
                label: Text(filename),
              ),
            OutlinedButton.icon(
              onPressed: () =>
                  openPage(_PaymentList(api, shiftId: id, review: pending > 0)),
              icon: const Icon(Icons.receipt_long),
              label: const Text('Оплаты смены'),
            ),
            if (shift['status'] == 'open' &&
                !paused &&
                mayRead &&
                permissions.hasPermission('finance.post'))
              OutlinedButton.icon(
                onPressed: () async {
                  await Navigator.of(context).pushNamed(
                    '/finance/journal',
                    arguments: shift['account_id'],
                  );
                  if (context.mounted) reload();
                },
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Сдать выручку через «Свой перевод»'),
              ),
            for (final action in _Action.values)
              if (!paused && shift['can_${action.name}'] == true)
                FilledButton(
                  onPressed: () => openPage(
                    _ShiftForm(
                      api,
                      shift,
                      action,
                      cashiers: _rows(cashiers),
                      reviewers: _rows(directory['reviewers']),
                    ),
                  ),
                  child: Text(action.label),
                ),
            _heading(context, 'Движения кассы'),
            if (_rows(shift['entries']).isEmpty) const Text('Движений нет'),
            for (final entry in _rows(shift['entries']))
              InkWell(
                onTap: mayRead
                    ? () => Navigator.of(
                        context,
                      ).pushNamed('/finance/entry', arguments: entry['id'])
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: _amount(
                    '${_kind(entry['kind'])} № ${entry['id']}\n${_stamp(entry['occurred_on'])}',
                    entry['delta_cents'],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  String _kind(String kind) => switch (kind) {
    'income' => 'Приход',
    'expense' => 'Расход',
    'transfer' => 'Перевод',
    'refund_income' => 'Возврат прихода',
    'correction' => 'Исправление без выдачи',
    'refund_expense' => 'Возврат расхода',
    _ => 'Движение',
  };
}

enum _Action {
  close('Закрыть смену'),
  receive('Принять кассу'),
  review('Подтвердить сверку');

  const _Action(this.label);
  final String label;
}

class _ShiftForm extends ConsumerStatefulWidget {
  const _ShiftForm(
    this.api,
    this.shift,
    this.action, {
    required this.cashiers,
    required this.reviewers,
  });
  final FinanceApi api;
  final _Row shift;
  final _Action action;
  final List<_Row> cashiers, reviewers;

  @override
  ConsumerState<_ShiftForm> createState() => _ShiftFormState();
}

class _ShiftFormState extends ConsumerState<_ShiftForm> {
  final countedInput = TextEditingController();
  final devicesInput = TextEditingController();
  final commentInput = TextEditingController();

  @override
  void dispose() {
    countedInput.dispose();
    devicesInput.dispose();
    commentInput.dispose();
    super.dispose();
  }

  int? reviewer, receiver;
  PlatformFile? document;
  String? fileError;

  Future<void> _attach() async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'],
        withData: true,
      );
      if (!mounted || picked == null) return;
      final file = picked.files.single;
      setState(() {
        if (file.bytes == null ||
            file.size == 0 ||
            file.size > 5 * 1024 * 1024) {
          fileError = 'Выберите непустой файл до 5 МБ.';
        } else {
          fileError = null;
          document = file;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => fileError = 'Не удалось прочитать файл. Выберите его заново.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shift = widget.shift;
    final close = widget.action == _Action.close;
    final receive = widget.action == _Action.receive;
    final api = widget.api;
    final pending = close ? _pendingHere(ref, shiftId: shift['id']) : 0;
    final counted = countedInput.text;
    final devices = devicesInput.text;
    final comment = commentInput.text;
    final note = [
      _deviceNote(pending),
      devices.trim(),
    ].where((v) => v.isNotEmpty).join('\n');
    final expected =
        (close ? shift['expected_cents'] : shift['counted_cents']) as int;
    final actual = parseMoney(counted);
    final difference = actual == null ? null : actual - expected;
    final review =
        close &&
        (difference != 0 && difference != null ||
            note.isNotEmpty ||
            shift['pending_count'] > 0);
    final reviewerOptions = widget.reviewers
        .where((r) => r['id'] != shift['cashier_id'])
        .toList();
    final receivers = widget.cashiers
        .where((r) => r['id'] != shift['cashier_id'])
        .toList();
    final ready = switch (widget.action) {
      _Action.close =>
        actual != null &&
            fileError == null &&
            (!review || reviewer != null && comment.trim().isNotEmpty),
      _Action.receive => difference == 0,
      _Action.review => comment.trim().isNotEmpty,
    };
    final label = review
        ? 'Закрыть с передачей на сверку'
        : widget.action.label;
    return Scaffold(
      appBar: AppBar(title: Text(widget.action.label)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        '${shift['name']} · № ${shift['id']}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      _amount(
                        close ? 'По журналу' : 'По пересчёту при закрытии',
                        expected,
                        bold: true,
                      ),
                      if (close && (shift['in_transit_cents'] ?? 0) > 0)
                        _amount(
                          'Из переводов в пути',
                          shift['in_transit_cents'],
                        ),
                      if (close || receive) ...[
                        TextField(
                          key: const ValueKey('counted'),
                          controller: countedInput,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Фактически в кассе, ₽',
                            hintText: '0,00',
                            errorText: counted.isNotEmpty && actual == null
                                ? 'Введите сумму с точностью до копейки'
                                : null,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        if (difference != null)
                          _heading(context, _difference(difference)),
                        if (receive && difference != null && difference != 0)
                          const _Warning(
                            'Суммы различаются. Сверьте пересчёт с передающим кассиром.',
                          ),
                      ],
                      if (close) ...[
                        if (pending != 0) _localQueue(context, api, pending),
                        if (shift['pending_count'] > 0)
                          _Warning(
                            'Оплат на проверке — ${shift['pending_count']}',
                          ),
                        TextField(
                          controller: devicesInput,
                          maxLength: 900,
                          maxLines: null,
                          decoration: const InputDecoration(
                            labelText: 'Не синхронизированы другие устройства',
                            hintText: 'Укажите их, если есть',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        if (review) ...[
                          const _Warning(
                            'Потребуется отдельная сверка. Разница не меняет остаток кассы.',
                          ),
                          if (reviewerOptions.isEmpty)
                            const Text(
                              'Нет доступных проверяющих. Обратитесь к бухгалтеру.',
                            )
                          else
                            _choices(
                              'Назначьте проверяющего',
                              reviewerOptions,
                              reviewer,
                              (id) => setState(() => reviewer = id),
                            ),
                        ],
                      ],
                      if (!receive)
                        TextField(
                          maxLines: null,
                          controller: commentInput,
                          maxLength: 2000,
                          decoration: InputDecoration(
                            labelText: close
                                ? review
                                      ? 'Причина расхождения или задержки'
                                      : 'Пояснение'
                                : 'Решение по сверке',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      if (close) ...[
                        const Text(
                          'Документ пересчёта · PDF, JPG или PNG до 5 МБ',
                        ),
                        OutlinedButton.icon(
                          onPressed: _attach,
                          icon: const Icon(Icons.attach_file),
                          label: Text(document?.name ?? 'Приложить документ'),
                        ),
                        if (fileError != null) _Warning(fileError!),
                        if (fileError != null || document != null)
                          TextButton(
                            onPressed: () => setState(() {
                              document = null;
                              fileError = null;
                            }),
                            child: const Text('Убрать файл'),
                          ),
                        if (receivers.isNotEmpty)
                          _choices(
                            'Передать кассу следующему сотруднику (по желанию)',
                            receivers,
                            receiver,
                            (id) => setState(() => receiver = id),
                          ),
                      ],
                      if (widget.action == _Action.review) ...[
                        _amount('По журналу', shift['expected_cents']),
                        Text(_difference(shift['difference_cents'])),
                        if (shift['comment'] != null) Text(shift['comment']),
                        const Text(
                          'Сверка сохраняет решение. Подписанный итог остаётся прежним.',
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: _Submit(
                    api,
                    label,
                    enabled: ready,
                    summary: [
                      '${shift['name']} · смена № ${shift['id']}',
                      if (actual != null) 'Пересчитано ${formatMoney(actual)}',
                      if (difference != null) _difference(difference),
                      if (review && reviewer != null)
                        'Проверяет ${reviewerOptions.firstWhere((r) => r['id'] == reviewer)['name']}',
                      if (receiver != null)
                        'Принимает ${receivers.firstWhere((r) => r['id'] == receiver)['name']}',
                      if (note.isNotEmpty) note,
                      if (comment.trim().isNotEmpty) comment.trim(),
                    ].join('\n'),
                    check: () => Navigator.pop(context),
                    submit: () async {
                      await api.post(
                        '$_shiftPath/${shift['id']}/${widget.action.name}',
                        {
                          'version': shift['version'],
                          'counted_cents': ?actual,
                          if (close) ...{
                            'expected_cents': expected,
                            'last_entry_id': shift['last_entry_id'],
                            'pending_count': shift['pending_count'],
                            if (comment.trim().isNotEmpty)
                              'comment': comment.trim(),
                            if (review) 'reviewer_id': reviewer,
                            if (receiver != null) 'receiver_id': receiver,
                            if (note.isNotEmpty) 'devices': note,
                            if (document != null) ...{
                              'document_name': document!.name,
                              'document_base64': base64Encode(document!.bytes!),
                            },
                          },
                          if (widget.action == _Action.review)
                            'decision': comment.trim(),
                        },
                      );
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
