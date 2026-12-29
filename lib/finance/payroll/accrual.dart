part of 'screens.dart';

class _Upload extends StatefulWidget {
  const _Upload(this.api, this.periodId, this.onRefresh);
  final FinanceApi api;
  final int periodId;
  final VoidCallback onRefresh;

  @override
  State<_Upload> createState() => _UploadState();
}

class _UploadState extends State<_Upload> with FinanceLiveState<_Upload> {
  bool _sending = false;
  bool _deferred = false;

  Future<void> _attach() async {
    if (_sending || _unavailable(widget.api)) return;
    final period = widget.periodId;
    final api = widget.api;
    setState(() => _sending = true);
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
        withData: true,
      );
      if (!mounted ||
          result == null ||
          _unavailable(api) ||
          widget.periodId != period ||
          widget.api != api) {
        return;
      }
      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
        _message(context, 'Выберите непустой документ до 10 МБ');
        return;
      }
      final accepted = await _ask(
        context,
        'Прикрепить акт',
        [
          Text(file.name),
          const Text(
            'Проверьте договор и период услуг. Загруженная копия сохранится в карточке.',
          ),
        ],
        'Прикрепить',
        onlineApi: api,
      );
      if (!accepted ||
          !mounted ||
          _unavailable(api) ||
          widget.periodId != period ||
          widget.api != api) {
        return;
      }
      final response = await api.post(
        '/payroll/periods/$period/documents',
        FormData.fromMap({
          'file': MultipartFile.fromBytes(bytes, filename: file.name),
        }),
      );
      if (!mounted) return;
      if (response is! Map || response['id'] is! int) {
        _message(context, 'Загрузка не подтверждена. Проверьте карточку.');
        return;
      }
      _message(context, 'Акт прикреплён. Для начисления нужна приёмка.');
      _deferred = true;
    } catch (error) {
      if (mounted) _message(context, financeError(error));
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        if (_deferred) {
          _deferred = false;
          widget.onRefresh();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, () {
      if (_sending) _deferred = true;
    });
    return _withSync(
      widget.api,
      (_) => OutlinedButton.icon(
        onPressed: _sending || _unavailable(widget.api) ? null : _attach,
        icon: const Icon(Icons.attach_file),
        label: Text(
          _sending ? 'Загрузка…' : 'Приложить акт · PDF, JPG, PNG до 10 МБ',
        ),
      ),
    );
  }
}

class _Document extends StatefulWidget {
  const _Document(this.api, this.doc);
  final FinanceApi api;
  final _Row doc;

  @override
  State<_Document> createState() => _DocumentState();
}

class _DocumentState extends State<_Document>
    with FinanceLiveState<_Document>, _PayrollRead<_Document, Uint8List> {
  MemoryImage? _image;

  @override
  Future<Uint8List> _load() async {
    if (financeIsOffline(widget.api) ||
        financeSyncFor(widget.api)?.denied == true) {
      throw const _AccessLost();
    }
    final bytes = await widget.api.bytes(
      '/payroll/documents/${widget.doc['id']}',
    );
    if (_result != null && listEquals(bytes, _result)) return _result!;
    _image?.evict();
    _image = null;
    return bytes;
  }

  @override
  void dispose() {
    _image?.evict();
    super.dispose();
  }

  Widget _preview(Uint8List bytes) {
    const failed = Center(child: Text('Не удалось открыть документ'));
    if (String.fromCharCodes(bytes.take(5)) == '%PDF-') {
      return PdfPreview(
        key: ObjectKey(bytes),
        build: (_) async => bytes,
        useActions: false,
        allowSharing: false,
        allowPrinting: false,
        onError: (_, _) => failed,
      );
    }
    return Center(
      child: InteractiveViewer(
        child: Image(
          image: _image ??= MemoryImage(bytes),
          errorBuilder: (_, _, _) => failed,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, _refresh);
    final bytes = _result;
    return Scaffold(
      appBar: AppBar(title: Text(widget.doc['filename'])),
      body: SafeArea(
        child: _withSync(widget.api, (_) {
          final online = !_unavailable(widget.api);
          if (!online) {
            return ListView(
              children: [
                FinanceSyncBar(api: widget.api),
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Для просмотра акта нужна связь с сервером.'),
                ),
              ],
            );
          }
          if (bytes == null) return _readState(widget.api);
          return Column(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height / 3,
                ),
                child: SingleChildScrollView(
                  child: FinanceSyncBar(api: widget.api),
                ),
              ),
              Expanded(child: _preview(bytes)),
            ],
          );
        }),
      ),
    );
  }
}

Widget _confirmation(
  _Data data,
  _Row c,
  _Row p,
  List<_Row> accruals,
  List<_Row> docs,
) {
  final act = p['part'] == 'act';
  final finalPart = p['part'] == 'final';
  final first = finalPart
      ? _sum(accruals.where((a) => a['part'] == 'first'), 'net_cents')
      : 0;
  final closed = p['status'] == 'closed';
  return _Editor(
    api: data.scope.api,
    onlineOnly: true,
    checkFresh: () => _currentContract(data, c, period: p),
    title: act ? 'Приёмка результата' : 'Подтверждение расчёта',
    action: 'Проверить начисление',
    today: data.today,
    initial: {
      if (act) 'document_id': docs.first['id'],
      'accrued_on': act || closed ? data.today : p['accrued_on'],
      'due_on': act ? null : p['due_on'],
      'deductions': 0,
    },
    fields: (e) => [
      Text('${_person(c)} · ${_contractLabel(c)}'),
      Text(
        '${_parts[p['part']]} · ${_day(p['starts_on'])} – ${_day(p['ends_on'])}',
      ),
      Text(p['reason']),
      if (closed)
        const Text(
          'Укажите основание в открытом периоде. Исходный месяц останется прежним.',
        ),
      if (act) ...[
        Text('Ожидает приёмки ${formatMoney(p['remaining_cents'])}'),
        e.choice<int>('document_id', 'Подписанный акт', {
          for (final doc in docs) doc['id']: doc['filename'],
        }),
        OutlinedButton(
          onPressed: () => _open<void>(
            e.context,
            _Document(
              data.scope.api,
              docs.firstWhere((d) => d['id'] == e.values['document_id']),
            ),
          ),
          child: const Text('Открыть акт'),
        ),
        e.input('stage', 'Этап работ'),
        e.input('parties', 'Стороны договора'),
        e.input('result', 'Принятый результат'),
        e.toggle(
          'signed',
          'Проверены подписи, номер договора, период и сумма акта',
        ),
      ],
      e.date('accrued_on', act ? 'Дата приёмки' : 'Дата основания'),
      if (!act) Text('Исходный срок выплаты ${_day(p['due_on'])}'),
      if (finalPart)
        Text(
          'Первая часть ${formatMoney(first)} уже начислена. Укажите итог за весь месяц, включая первую часть.',
        ),
      e.input(
        'basis',
        act ? 'Реквизиты акта' : 'Расчётная ведомость или табель',
      ),
      e.input(
        'net_cents',
        finalPart ? 'К выплате за весь месяц' : 'К выплате',
        cash: true,
        zero: !act,
      ),
      e.input(
        'gross_cents',
        'Начислено до удержаний',
        cash: true,
        optional: true,
        hint: 'Оставьте пустым, если подтверждена только сумма к выдаче',
      ),
      for (var i = 0; i < e.number('deductions'); i++) ...[
        e.input('type_$i', 'Вид удержания ${i + 1}'),
        e.input('amount_$i', 'Сумма удержания ${i + 1}', cash: true),
      ],
      if (e.number('deductions') < 100)
        OutlinedButton(
          onPressed: () => e.change('deductions', e.number('deductions') + 1),
          child: const Text('Добавить удержание'),
        ),
      if (e.number('deductions') > 0)
        TextButton(
          onPressed: () => e.change('deductions', e.number('deductions') - 1),
          child: const Text('Убрать последнее удержание'),
        ),
    ],
    submit: (e) async {
      final net = e.money('net_cents')!;
      final gross = e.money('gross_cents');
      if (act && e.values['signed'] != true) {
        throw const _InputError('Проверьте и подтвердите подписи на акте');
      }
      final acceptedAmount = p['gross_only'] == true ? gross ?? net : net;
      if (act && acceptedAmount > p['remaining_cents']) {
        throw const _InputError(
          'Сумма превышает непринятый остаток по договору',
        );
      }
      if (net < first) {
        throw const _InputError(
          'Месячный итог меньше первой части. Проверьте корректировки.',
        );
      }
      final deductions = {
        for (var i = 0; i < e.number('deductions'); i++)
          e.value('type_$i'): e.money('amount_$i')!,
      };
      if (deductions.length != e.number('deductions')) {
        throw const _InputError('Объедините суммы одного вида удержания');
      }
      final withheld = deductions.values.fold(0, (a, b) => a + b);
      if ((gross != null || withheld > 0) && gross != net + withheld) {
        throw const _InputError(
          'К выплате должно остаться начисленное за вычетом удержаний',
        );
      }
      final accepted = await _ask(
        e.context,
        'Проверка начисления',
        [
          Text('${_person(c)} · ${_contractLabel(c)} · ${_month(p['month'])}'),
          if (finalPart)
            Text(
              'Итог месяца ${formatMoney(net)} · уже учтено ${formatMoney(first)}',
            ),
          Text('Начислить ${formatMoney(net - first)}'),
          if (act) ...[
            Text('Этап ${e.value('stage')} · ${e.value('result')}'),
            Text(
              'Останется к приёмке ${formatMoney(p['remaining_cents'] - acceptedAmount)}',
            ),
          ],
          Text(
            'Основание ${e.value('basis')} от ${_day(e.value('accrued_on'))}',
          ),
        ],
        'Подтвердить',
        onlineApi: data.scope.api,
      );
      if (!accepted || !e.mounted || !await e.ensureFresh()) return false;
      await data.scope.api.post('/payroll/periods/${p['id']}/confirm', {
        'version': p['version'],
        'basis': e.value('basis'),
        'net_cents': net,
        'gross_cents': ?gross,
        'deductions': deductions,
        'accrued_on': e.value('accrued_on'),
        if (!act) 'due_on': e.value('due_on'),
        if (act) ...{
          'stage': e.value('stage'),
          'document_id': e.values['document_id'],
          'signed': true,
          'parties': e.value('parties'),
          'result': e.value('result'),
        },
      });
      return true;
    },
  );
}

Widget _decline(_Data data, _Row c, _Row p) => _Editor(
  api: data.scope.api,
  onlineOnly: true,
  checkFresh: () => _currentContract(data, c, period: p),
  title: 'Отказ от приёмки',
  action: 'Проверить решение',
  today: data.today,
  initial: const {},
  fields: (e) => [
    Text('${_person(c)} · ${_contractLabel(c)} · ${_month(p['month'])}'),
    Text('Не принято ${formatMoney(p['remaining_cents'])}'),
    const Text(
      'Принятые этапы и долг сохранятся. Возврат предоплаты оформляется отдельно.',
    ),
    e.input('reason', 'Основание отказа'),
  ],
  submit: (e) async {
    final ok = await _ask(
      e.context,
      'Завершить приёмку без остатка?',
      [
        Text(
          'После отказа новые акты за ${_month(p['month'])} принять нельзя.',
        ),
        Text(e.value('reason')),
      ],
      'Подтвердить отказ',
      onlineApi: data.scope.api,
    );
    if (!ok || !e.mounted || !await e.ensureFresh()) return false;
    await data.scope.api.post('/payroll/periods/${p['id']}/decline', {
      'version': p['version'],
      'reason': e.value('reason'),
    });
    return true;
  },
);
