part of 'screens.dart';

const _rsoPath = '/reports/rso';
const _rsoKinds = {
  'supplier': 'Уточнить счёт РСО',
  'accrual': 'Проверить начисления',
  'payment': 'Проверить платежи',
};
const _rsoDocuments = {
  'start': 'ОДПУ на начало',
  'end': 'ОДПУ на конец',
  'act': 'Акт поставщика',
};

String _monthOf(String iso) => _date(iso).substring(3);

String _decimal(int number, int places) {
  final digits = number.abs().toString().padLeft(places + 1, '0');
  final index = digits.length - places;
  return '${number < 0 ? '-' : ''}${digits.substring(0, index)},${digits.substring(index)}';
}

bool _rsoOnline(FinanceApi api) {
  final sync = financeSyncFor(api);
  return !financeIsOffline(api) &&
      sync?.snapshotFor(const [_rsoPath]) == null &&
      sync?.denied != true;
}

class RsoReconciliationScreen extends ConsumerWidget {
  const RsoReconciliationScreen({super.key, this.invoiceId});
  final int? invoiceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(permissionStateProvider);
    if (!rights.hasPermission('finance.read')) {
      return Scaffold(
        appBar: AppBar(title: const Text('Сверка с РСО')),
        body: const Center(child: Text('Нет доступа к финансовым отчётам.')),
      );
    }
    final api = ref.watch(financeApiProvider);
    final argument = ModalRoute.of(context)?.settings.arguments;
    final id = invoiceId ?? (argument is int ? argument : null);
    final manage = rights.hasPermission('finance.manage');
    return _Scoped(
      api,
      _RsoPage(
        key: ValueKey((api, manage, id)),
        api: api,
        id: id,
        manage: manage,
      ),
      root: true,
    );
  }
}

class _RsoPage extends StatefulWidget {
  const _RsoPage({super.key, required this.api, required this.manage, this.id});
  final FinanceApi api;
  final int? id;
  final bool manage;

  @override
  State<_RsoPage> createState() => _RsoState();
}

class _RsoState extends State<_RsoPage> with FinanceLiveState<_RsoPage> {
  FinanceApi get api => widget.api;
  _Json? _data;
  String? _error;
  bool _busy = false, _reload = false, _writing = false;
  String _query = '';
  Object? _house, _service, _month;
  bool _pending = false, _tasks = false;
  bool get _enabled => !_busy && !_writing && _error == null && _rsoOnline(api);
  String get _path => '$_rsoPath/${widget.id}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy || _writing) {
      _reload = true;
      return;
    }
    do {
      _reload = false;
      setState(() => _busy = true);
      try {
        final response = await api.get(widget.id == null ? _rsoPath : _path);
        if (!mounted) return;
        if (response is! _Json ||
            widget.id != null && response['id'] != widget.id) {
          throw const FormatException();
        }
        _data = response;
        _error = null;
      } catch (e) {
        if (!mounted) return;
        if (e is DioException &&
            const [401, 403, 404].contains(e.response?.statusCode)) {
          _data = null;
        }
        _error = financeError(e);
      }
      setState(() => _busy = false);
    } while (_reload && mounted);
  }

  Future<void> _open(int id) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            _Scoped(api, _RsoPage(api: api, manage: widget.manage, id: id)),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _editor(_RsoMode mode, {_Json? item}) async {
    final data = _data;
    if (data == null || !widget.manage || _writing) return;
    final saved = await Navigator.of(context).push(
      MaterialPageRoute<int>(
        builder: (_) => _Scoped(
          api,
          _RsoEditor(api: api, data: data, mode: mode, item: item),
        ),
      ),
    );
    if (!mounted) return;
    await _load();
    if (mounted && saved != null && mode == _RsoMode.create) await _open(saved);
  }

  Future<void> _file({String? kind, _Json? doc}) async {
    if (!_enabled || _data == null) return;
    final version = _data!['version'];
    setState(() => _writing = true);
    try {
      if (doc != null) {
        final bytes = await api.bytes('$_path/documents/${doc['id']}');
        if (!mounted ||
            !_rsoOnline(api) ||
            ModalRoute.isCurrentOf(context) != true) {
          return;
        }
        final name = 'rso-${doc['id']}${doc['extension']}';
        if (kIsWeb) {
          await triggerWebDownload(
            bytes,
            name,
            mimeType: switch (doc['extension']) {
              '.pdf' => 'application/pdf',
              '.png' => 'image/png',
              _ => 'image/jpeg',
            },
          );
        } else {
          await FilePicker.saveFile(
            dialogTitle: 'Сохранить документ',
            fileName: name,
            bytes: bytes,
          );
        }
      } else {
        final picked = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'],
          withData: true,
        );
        if (!mounted || picked == null || !widget.manage) return;
        final file = picked.files.single;
        if (file.bytes == null || file.size > 5 * 1024 * 1024) {
          throw const FinanceOfflineException(
            'Выберите читаемый файл до 5 МБ.',
          );
        }
        if (!_rsoOnline(api) || _reload) {
          throw const FinanceOfflineException(
            'Обновите сверку перед загрузкой документа.',
          );
        }
        final saved = await api.post(
          '$_path/documents',
          FormData.fromMap({
            'kind': kind,
            'version': version,
            'file': MultipartFile.fromBytes(file.bytes!, filename: file.name),
          }),
        );
        if (saved is! Map || saved['id'] != widget.id) {
          throw const FormatException();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(financeError(e))));
      }
    } finally {
      if (mounted) {
        setState(() => _writing = false);
        if (_reload || doc == null) await _load();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(api, _load);
    final sync = financeSyncFor(api);
    return sync == null
        ? _body()
        : ListenableBuilder(listenable: sync, builder: (_, _) => _body());
  }

  Widget _body() {
    final data = _data;
    return Scaffold(
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(widget.id == null ? 'Сверка с РСО' : 'Счёт РСО'),
        ),
        actions: [
          IconButton(
            tooltip: 'Обновить сверку',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 42, top: 4),
            children: [
              FinanceSyncBar(api: api),
              if (_busy || _writing) const LinearProgressIndicator(),
              if (_error case final message?)
                _Panel(
                  children: [
                    _Hint(message, icon: Icons.error_outline),
                    _Action('Попробовать снова', _load, icon: Icons.refresh),
                  ],
                ),
              if (data != null)
                ...widget.id == null ? _list(data) : _detail(data),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _list(_Json data) {
    final rows = _items(data['rows']);
    final houses = {
      for (final h in _items(data['houses']))
        h['id'] as int: h['name'] as String,
    };
    final services = Map<String, String>.from(data['services']);
    final periods = rows.map((r) => r['period'] as String).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    final shown =
        rows
            .where(
              (r) =>
                  (_house == null || _house == r['house_id']) &&
                  (_service == null || _service == r['service']) &&
                  (_month == null || _month == r['period']) &&
                  (!_pending || r['outstanding_cents'] > 0) &&
                  (!_tasks || r['open_tasks'] > 0) &&
                  [
                    r['recipient'],
                    r['contract'],
                    r['document'],
                    houses[r['house_id']],
                  ].join(' ').toLowerCase().contains(_query),
            )
            .toList()
          ..sort((a, b) {
            final left = a['outstanding_cents'] > 0,
                right = b['outstanding_cents'] > 0;
            if (left != right) return left ? -1 : 1;
            return (a['due_on'] as String).compareTo(b['due_on']) *
                (left ? 1 : -1);
          });
    final outstanding = shown.fold<int>(
      0,
      (sum, r) => sum + (r['outstanding_cents'] as int),
    );
    return [
      _Panel(
        title: 'Счета поставщиков',
        icon: Icons.receipt_long_outlined,
        children: [
          _Amount('К оплате по выборке', outstanding, strong: true),
          const _Hint(
            'Откройте счёт, чтобы сравнить его с начислениями и сборами за месяц.',
          ),
          if (widget.manage)
            _Action(
              'Добавить счёт',
              () => _editor(_RsoMode.create),
              icon: Icons.add,
              primary: true,
            ),
        ],
      ),
      if (rows.isNotEmpty)
        _Panel(
          children: [
            TextField(
              decoration: const InputDecoration(
                hintText: 'Дом, договор, счёт или получатель',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            ExpansionTile(
              title: const Text('Фильтры'),
              subtitle: Text('Выбрано счетов — ${shown.length}'),
              children: [
                _Pick(
                  'Дом',
                  options: houses,
                  selected: _house,
                  change: (v) => setState(() => _house = v),
                ),
                _Pick(
                  'Услуга',
                  options: services,
                  selected: _service,
                  change: (v) => setState(() => _service = v),
                ),
                _Pick(
                  'Месяц потребления',
                  options: {for (final p in periods) p: _monthOf(p)},
                  selected: _month,
                  change: (v) => setState(() => _month = v),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Action(
                  'К оплате',
                  () => setState(() => _pending = !_pending),
                  selected: _pending,
                  icon: Icons.schedule,
                ),
                _Action(
                  'С задачами',
                  () => setState(() => _tasks = !_tasks),
                  selected: _tasks,
                  icon: Icons.checklist,
                ),
              ],
            ),
          ],
        ),
      if (shown.isEmpty)
        _Panel(
          children: [
            _Hint(
              rows.isEmpty
                  ? 'Счетов ещё нет. Для сверки понадобятся договор, счёт поставщика и объём за месяц.'
                  : 'Совпадений нет. Измените поиск или фильтры.',
            ),
          ],
        ),
      for (final r in shown)
        _Panel(
          title:
              '${houses[r['house_id']] ?? 'Дом из архива'} · ${services[r['service']]}',
          children: [
            Text('${_monthOf(r['period'])} · ${r['recipient']}'),
            Text('${r['document']} · ${r['contract']}'),
            if (r['direct'])
              const _Hint('Прямой договор. Через УК не проходит.')
            else
              _Amount(
                r['outstanding_cents'] == 0
                    ? 'Оплачено'
                    : '${(r['due_on'] as String).compareTo(data['today']) < 0 ? 'Просрочено с' : 'Оплатить до'} ${_date(r['due_on'])}',
                r['outstanding_cents'] == 0
                    ? r['paid_cents']
                    : r['outstanding_cents'],
              ),
            if (r['open_tasks'] > 0)
              _Hint(
                'Открытых задач — ${r['open_tasks']}, просрочено — ${r['late_tasks']}',
              ),
            _Action(
              'Открыть сверку',
              () => _open(r['id']),
              icon: Icons.arrow_forward,
            ),
          ],
        ),
    ];
  }

  List<Widget> _detail(_Json d) {
    final ev = d['evidence'] as _Json;
    final warnings = (d['warnings'] as List).cast<String>();
    final direct = d['direct'] == true;
    final unit = ev['unit'];
    final start = _date(d['period']), end = _date(d['meter_end_on']);
    final tasks = _items(d['tasks']);
    return [
      _Panel(
        title: '${d['house']} · ${d['service_name']}',
        icon: Icons.apartment_rounded,
        children: [
          Text('${_monthOf(d['period'])} · ${d['recipient']}'),
          Text('${d['document']} · ${d['contract']}'),
          if (direct)
            const _Hint(
              'Прямой договор. Суммы справочные и не входят в долги УК.',
            ),
          _Amount('Счёт поставщика', d['total_cents'], strong: true),
          _Amount('Начислено жителям', d['charged_cents']),
          if (d['recalc_cents'] != 0)
            _Amount('В том числе перерасчёт', d['recalc_cents']),
          _Amount('Получено за месяц потребления', d['collected_cents']),
          if (!direct)
            _Amount(
              'Осталось оплатить до ${_date(d['due_on'])}',
              d['outstanding_cents'],
              strong: true,
            ),
          const _Hint('Сверка не меняет начисления жителям.'),
        ],
      ),
      _Panel(
        title: 'Качество расчёта',
        icon: Icons.fact_check_outlined,
        children: [
          Text('Лицевых счетов в расчёте — ${d['accounts']}'),
          if (warnings.isEmpty)
            const _Hint(
              'Нет замечаний по распределению сумм.',
              icon: Icons.check_circle_outline,
            ),
          for (final w in warnings)
            _Hint(
              w,
              icon: Icons.warning_amber_rounded,
              colour: _flowColour(context, false),
            ),
        ],
      ),
      _Panel(
        title: 'Из чего сложилась разница',
        icon: Icons.compare_arrows_rounded,
        children: [
          _Amount(
            'Счёт минус начисления',
            d['invoice_gap_cents'],
            strong: true,
          ),
          const _Hint(
            'Сверьте договор, тариф, объём и корректировки. Подогрев воды относится только к ГВС.',
          ),
          const Divider(),
          _Amount(
            'Начисления минус сборы',
            d['collection_gap_cents'],
            strong: true,
          ),
          const _Hint(
            'Сверьте чеки по лицевым счетам и нераспределённые переводы.',
          ),
          const Divider(),
          _Amount(
            'Счёт минус сборы',
            d['total_gap_cents'],
            strong: true,
            colour: _accent(context),
          ),
          const _Hint(
            'Положительная разница показывает, сколько не покрыто сборами. Для прогноза на дату оплаты проверьте остатки и ограничения.',
          ),
        ],
      ),
      _Panel(
        title: 'Вне сборов за месяц',
        children: [
          _Amount('Оплата прошлых долгов', d['old_cents']),
          _Amount('Авансы', d['advance_cents']),
          _Amount(
            'Переплата на начало месяца в счёт начислений',
            d['credit_cents'],
          ),
          _Amount('Нужно уточнить распределение', d['ambiguous_cents']),
          _Amount('Ждут подтверждения', d['pending_cents']),
          if (d['returned_cents'] != 0)
            _Amount('Отменено или возвращено', d['returned_cents']),
          if (!direct) ...[
            _Amount('Начислено по прямым договорам', d['direct_charged_cents']),
            _Amount('Оплачено напрямую по документам', d['direct_paid_cents']),
          ],
          if (d['unknown'] > 0) ...[
            _Amount('Начислено без типа ЛС', d['unknown_charged_cents']),
            _Amount('Оплачено без типа ЛС', d['unknown_paid_cents']),
          ],
          _Amount(
            'Банк · не распределено по всей УК за месяц',
            d['bank_queue_cents'],
          ),
          const _Hint(
            'Очередь банка может включать эти же переводы. Строки не складываются.',
          ),
        ],
      ),
      _Panel(
        title: 'Объём и документы',
        icon: Icons.speed_outlined,
        children: [
          Text(
            '${_decimal(ev['volume_milli'], 3)} $unit × ${formatMoney(ev['price_cents'])}',
          ),
          _Amount('По цене и объёму', d['calculated_cents']),
          _Amount('Сумма по счёту', d['amount_cents']),
          _Amount('Корректировка', d['correction_cents']),
          if (ev['correction_reason'] != '') Text(ev['correction_reason']),
          if (d['meter_volume_milli'] != null) ...[
            Text(
              'ОДПУ · $start · ${_decimal(ev['meter_start_milli'], 3)} $unit',
            ),
            Text('ОДПУ · $end · ${_decimal(ev['meter_end_milli'], 3)} $unit'),
            Text(
              'Расход по ОДПУ — ${_decimal(d['meter_volume_milli'], 3)} $unit',
            ),
          ] else
            const _Hint('Показания ОДПУ не указаны.'),
          Text(ev['act'] == '' ? 'Акт не указан' : ev['act']),
          if (widget.manage)
            _Action(
              'Уточнить счёт',
              () => _editor(_RsoMode.edit),
              icon: Icons.edit_outlined,
            ),
          for (final doc in _items(d['documents'])) ...[
            const SizedBox(height: 8),
            _Action(
              '${_rsoDocuments[doc['kind']]} · №${doc['id']}${doc['extension']}',
              _enabled ? () => _file(doc: doc) : null,
              icon: Icons.download_outlined,
            ),
          ],
          if (widget.manage) ...[
            const _Hint(
              'При споре приложите акт и показания на обе даты. Фото или PDF до 5 МБ.',
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final k in _rsoDocuments.keys)
                  _Action(
                    '${_rsoDocuments[k]}${k == 'act' ? '' : ' · ${k == 'start' ? start : end}'}',
                    _enabled ? () => _file(kind: k) : null,
                    icon: Icons.attach_file,
                  ),
              ],
            ),
          ],
        ],
      ),
      if (!direct)
        _Panel(
          title: 'Оплата поставщику',
          icon: Icons.payments_outlined,
          children: [
            _Amount('Зачтено', d['paid_cents']),
            for (final p in _items(d['payments'])) ...[
              _Amount(
                '№${p['entry_id']} · ${_date(p['occurred_on'])}',
                p['applied_cents'],
              ),
              if (p['applied_cents'] != p['amount_cents'])
                _Amount('Было связано', p['amount_cents']),
              if (widget.manage)
                _Action(
                  'Убрать связь',
                  _enabled ? () => _editor(_RsoMode.unlink, item: p) : null,
                  icon: Icons.link_off,
                ),
            ],
            if (widget.manage && d['outstanding_cents'] > 0) ...[
              const _Hint(
                'Выберите проведённый расход из журнала. Деньги повторно не спишутся.',
              ),
              _Action(
                'Связать расход',
                _enabled ? () => _editor(_RsoMode.link) : null,
                icon: Icons.link,
              ),
            ],
          ],
        ),
      _Panel(
        title: 'Задачи по разнице',
        icon: Icons.assignment_outlined,
        children: [
          if (tasks.isEmpty)
            const _Hint(
              'Здесь будут ответственные, сроки и решения по сверке.',
            ),
          for (final kind in _rsoKinds.keys)
            for (final t in tasks.where((t) => t['category'] == kind)) ...[
              const Divider(),
              _Amount(_rsoKinds[kind]!, t['amount_cents']),
              Text('${t['assignee']} · до ${_date(t['due_on'])}'),
              Text('${t['document']} · ${t['instruction']}'),
              if (t['decision'] != null)
                _Hint(
                  'Решение от ${_date(t['resolved_on'])} · ${t['decision']}',
                  icon: Icons.task_alt,
                )
              else if (widget.manage)
                _Action(
                  'Записать решение',
                  () => _editor(_RsoMode.resolve, item: t),
                  icon: Icons.task_alt,
                ),
            ],
          if (widget.manage) ...[
            const SizedBox(height: 8),
            _Action(
              'Поставить задачу',
              () => _editor(_RsoMode.assign),
              icon: Icons.add_task,
            ),
          ],
        ],
      ),
    ];
  }
}
