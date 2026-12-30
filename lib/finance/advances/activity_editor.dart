part of 'activity.dart';

BigInt? _units(String value) {
  final clean = value.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,10}(\.\d{1,6})?$').hasMatch(clean)) return null;
  final parts = clean.split('.');
  return BigInt.parse(
    parts.first + (parts.length == 1 ? '' : parts.last).padRight(6, '0'),
  );
}

String _display(BigInt amount) {
  final digits = amount.toString().padLeft(7, '0');
  return '${digits.substring(0, digits.length - 6)},${digits.substring(digits.length - 6)}'
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r',$'), '');
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.scope,
    required this.row,
    required this.action,
    required this.available,
    required this.cents,
    required this.close,
  });
  final AdvanceScope scope;
  final AdvanceJson row;
  final String action;
  final num available;
  final int cents;
  final ValueChanged<String?> close;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> with AdvanceEditor<_Editor> {
  @override
  bool get hasPendingInput =>
      busy || files.isNotEmpty || selected != null || savedDraft != null ||
      qty.text.isNotEmpty || place.text.isNotEmpty || reason.text.isNotEmpty ||
      day != _iso(today);

  final qty = TextEditingController();
  final place = TextEditingController();
  final reason = TextEditingController();
  final files = <String, int>{};
  AdvanceScope get scope => widget.scope;
  AdvanceJson get row => widget.row;
  String get action => widget.action;
  bool get transfer => action == 'transfer';
  bool get install => action == 'install';
  bool get needReason => action == 'return' || action == 'write_off';
  bool get offline => scope.contextData['offline'] == true;
  DateTime get today => DateTime.parse(scope.contextData['today']);
  DateTime get first => DateTime.parse(row['last_date'] ?? row['date']);
  late String day;
  late int version;
  bool busy = false;
  String? savedDraft;
  bool get stale => version != scope.purchase!['version'];
  String? error, notice;
  List<AdvanceJson>? options;
  AdvanceJson? selected;
  @override
  void initState() {
    super.initState();
    day = _iso(today);
    version = scope.purchase!['version'];
  }

  @override
  void dispose() {
    qty.dispose();
    place.dispose();
    reason.dispose();
    super.dispose();
  }

  ({int cost, String left})? get preview {
    final have = _units(_qty(widget.available));
    final use = _units(qty.text);
    if (have == null || use == null || use <= BigInt.zero || use > have) {
      return null;
    }
    final unit = row['unit']
        .toString()
        .toLowerCase()
        .replaceAll('.', '')
        .trim();
    if (const ['шт', 'штуки', 'штука', 'штук'].contains(unit) &&
        use % BigInt.from(1000000) != BigInt.zero) {
      return null;
    }
    final cost = (BigInt.from(widget.cents) * use + (have >> 1)) ~/ have;
    return (cost: cost.toInt(), left: _display(have - use));
  }

  Future<void> _run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      await task();
    } catch (e) {
      if (mounted) setState(() => error = _error(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: today,
      initialDate: DateTime.parse(day).isBefore(first)
          ? first
          : DateTime.parse(day),
    );
    if (!mounted || d == null || day == _iso(d)) return;
    setState(() {
      day = _iso(d);
      if (install) {
        options = null;
        selected = null;
      }
    });
  }

  Future<void> _choose() => _run(() async {
    final rows = _rows(
      await scope.api.get(
        transfer ? '/activity/recipients' : '/activity/works',
        query: {
          'purchase_id': scope.purchase!['id'],
          if (!transfer) ...{
            'report_id': row['report_id'],
            'row_index': row['row_index'],
            'date': day,
          },
        },
      ),
    );
    if (mounted) setState(() => options = rows);
  });

  Future<void> _upload(String field) => _run(() async {
    final id = await scope.upload('material');
    if (mounted && id != null) setState(() => files[field] = id);
  });

  String get draftKey => jsonEncode([
    'movement',
    scope.purchase!['id'],
    row['report_id'],
    row['row_index'],
    action,
  ]);
  FinanceVault _vault() {
    final providers = ProviderScope.containerOf(context, listen: false);
    final identity = providers.read(offlineIdentityProvider);
    if (identity.org == null ||
        identity.org != scope.contextData['organization_id'] ||
        identity.user == null ||
        identity.user != scope.contextData['user_id'] ||
        !scope.can('advance.material')) {
      throw const AdvanceException(
        'Войдите в свою организацию для доступа к локальным черновикам.',
      );
    }
    final rights = List<String>.from(scope.contextData['rights'])..sort();
    return FinanceVault(
      scope: jsonEncode([
        'advance-materials',
        providers.read(dioProvider).options.baseUrl,
        identity.org,
        identity.user,
        rights,
      ]),
    );
  }

  Future<void> _draft(String mode) => _run(() async {
    try {
      final vault = _vault();
      final key = draftKey;
      if (mode == 'delete') {
        await vault.remove(key);
        savedDraft = null;
        if (mounted) setState(() => notice = 'Черновик удалён с устройства.');
      } else if (mode == 'write') {
        final draft = {
          'version': version,
          'qty': qty.text,
          'place': place.text,
          'reason': reason.text,
          'date': day,
          'files': Map.of(files),
          'selection': selected,
        };
        await vault.write(key, draft);
        savedDraft = jsonEncode(draft);
        if (mounted) {
          setState(
            () => notice =
                'Черновик сохранён на устройстве. Серверное движение ещё не создано.',
          );
        }
      } else {
        final data = await vault.read(key);
        if (!mounted) return;
        if (data == null) {
          throw const AdvanceException(
            'На этом устройстве пока нет черновика действия.',
          );
        }
        if (data['version'] != scope.purchase!['version']) {
          throw const AdvanceException(
            'Заявка изменилась. Устаревший черновик нельзя применить. Сверьте остаток и историю.',
          );
        }
        if (qty.text.isNotEmpty ||
            place.text.isNotEmpty ||
            reason.text.isNotEmpty ||
            files.isNotEmpty ||
            selected != null) {
          throw const AdvanceException(
            'В форме есть ввод. Для восстановления закройте её и начните это действие заново.',
          );
        }
        setState(() {
          savedDraft = jsonEncode(data);
          qty.text = data['qty'];
          place.text = data['place'];
          reason.text = data['reason'];
          files.addAll(Map<String, int>.from(data['files']));
          selected = data['selection'];
          day = data['date'];
          notice = 'Проверьте восстановленные данные перед подтверждением.';
        });
      }
    } on AdvanceException {
      rethrow;
    } catch (_) {
      throw const AdvanceException(
        'Локальное хранилище недоступно. Введённые данные остались в форме.',
      );
    }
  });

  Future<void> _confirm() => _run(() async {
    if (stale || offline || !scope.can('advance.material')) return;
    final quote = preview;
    if (quote == null) {
      throw const AdvanceException(
        'Проверьте количество. Для штук введите целое число в пределах остатка.',
      );
    }
    if (place.text.trim().isEmpty) {
      throw const AdvanceException('Укажите место, например номер подъезда.');
    }
    if (needReason && reason.text.trim().isEmpty) {
      throw const AdvanceException('Укажите основание операции.');
    }
    if (transfer && selected == null) {
      throw const AdvanceException('Выберите получателя материалов.');
    }
    if (DateTime.parse(day).isBefore(first)) {
      throw const AdvanceException('Проверьте дату последнего движения.');
    }
    final response = await scope.command('activity.$action', {
      'report_id': row['report_id'],
      'row_index': row['row_index'],
      'date': day,
      'qty': qty.text.trim().replaceAll(',', '.'),
      'place': place.text.trim(),
      if (reason.text.trim().isNotEmpty) 'reason': reason.text.trim(),
      if (selected != null) (transfer ? 'to_id' : 'work_id'): selected!['id'],
      ...files,
    }, version: version);
    if (!mounted) return;
    final m = response['result'];
    if (m is! Map ||
        m['kind'] != action ||
        m['report_id'] != row['report_id'] ||
        m['row_index'] != row['row_index'] ||
        m['amount_cents'] != quote.cost) {
      throw const AdvanceException(
        'Обновите историю и сверьте статус операции перед повтором.',
      );
    }
    var status =
        '${_events[action]} · ${_qty(m['qty'])} ${row['unit']} · ${_money(m['amount_cents'])}';
    if (savedDraft != null) {
      try {
        final vault = _vault();
        final key = draftKey;
        if (jsonEncode(await vault.read(key)) == savedDraft) {
          await vault.remove(key);
        }
      } catch (_) {
        status +=
            '\nДвижение подтверждено. На устройстве мог остаться устаревший черновик.';
      }
    }
    if (mounted) widget.close(status);
  });

  @override
  Widget build(BuildContext context) {
    final quote = preview;
    final label = _actions[action]!.$1;
    return _stack([
      const Divider(),
      _title(context, label),
      Text(
        'Доступно · ${_qty(widget.available)} ${row['unit']} · ${_money(widget.cents)}',
      ),
      if (offline)
        _hint(
          context,
          'Без сети можно сохранить черновик. Для подтверждения подключитесь к серверу.',
        ),
      if (stale) ...[
        _hint(
          context,
          'Заявка изменилась. Проверьте остаток и последние движения. Ваш ввод сохранён в форме.',
          error: true,
        ),
        _button(
          'Остаток проверен',
          CupertinoIcons.check_mark,
          busy
              ? null
              : () => setState(() {
                  version = scope.purchase!['version'];
                  options = null;
                  selected = null;
                  error = null;
                }),
        ),
      ],
      _button(
        'Дата · ${_date(day)}',
        CupertinoIcons.calendar,
        busy || first.isAfter(today) ? null : _pickDate,
      ),
      TextField(
        controller: qty,
        enabled: !busy,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Количество, ${row['unit']}',
          border: const OutlineInputBorder(),
        ),
      ),
      if (quote != null) ...[
        _pair('Стоимость', _money(quote.cost)),
        _pair(
          action == 'receive' ? 'Останется у покупателя' : 'Останется у вас',
          '${quote.left} ${row['unit']} · ${_money(widget.cents - quote.cost)}',
        ),
      ] else if (qty.text.isNotEmpty)
        _hint(
          context,
          'Проверьте количество и единицу измерения.',
          error: true,
        ),
      TextField(
        controller: place,
        enabled: !busy,
        maxLength: 240,
        decoration: const InputDecoration(
          labelText: 'Место',
          hintText: 'Подъезд, этаж или склад',
          border: OutlineInputBorder(),
        ),
      ),
      TextField(
        controller: reason,
        enabled: !busy,
        maxLength: 240,
        decoration: InputDecoration(
          labelText: needReason ? 'Основание' : 'Примечание',
          border: const OutlineInputBorder(),
        ),
      ),
      if (action == 'return')
        _hint(
          context,
          'Материал останется у покупателя. Возврат продавцу оформите в авансовом отчёте.',
        ),
      if (transfer || install && row['house_id'] != null) ...[
        if (install)
          _hint(
            context,
            'Можно связать установку с работой из раздела «Фиксация работ» за тот же месяц. Приёмка заказчиком оформляется отдельно.',
          ),
        if (selected != null)
          _button(
            '${selected!['label']} · убрать',
            CupertinoIcons.xmark,
            busy ? null : () => setState(() => selected = null),
          )
        else ...[
          _button(
            transfer ? 'Выбрать получателя' : 'Выбрать работу',
            transfer ? CupertinoIcons.person : CupertinoIcons.hammer,
            busy || offline ? null : _choose,
          ),
          if (options?.isEmpty == true)
            _hint(
              context,
              transfer
                  ? 'Нет других ответственных с доступом к этим материалам.'
                  : 'По этому дому и месяцу ещё нет фактов работ.',
            ),
          if (options != null)
            for (final item in options!)
              _button(
                '${item['label']} · №${item['id']}',
                CupertinoIcons.checkmark_circle,
                busy ? null : () => setState(() => selected = item),
              ),
        ],
      ],
      if (install) ...[
        _hint(
          context,
          'Фото до и после можно приложить в формате JPEG или PNG.',
        ),
        _actionsRow([
          for (final (field, name) in const [
            ('before_file_id', 'Фото до'),
            ('after_file_id', 'Фото после'),
          ])
            _button(
              files[field] == null ? name : '$name · убрать',
              files[field] == null
                  ? CupertinoIcons.camera
                  : CupertinoIcons.xmark,
              busy
                  ? null
                  : files[field] != null
                  ? () => setState(() => files.remove(field))
                  : offline
                  ? null
                  : () => _upload(field),
            ),
        ]),
      ],
      _actionsRow([
        _button(
          'В черновик',
          CupertinoIcons.doc,
          busy ? null : () => _draft('write'),
        ),
        _button(
          'Восстановить',
          CupertinoIcons.arrow_counterclockwise,
          busy ? null : () => _draft('read'),
        ),
        _button(
          'Удалить черновик',
          CupertinoIcons.trash,
          busy ? null : () => _draft('delete'),
        ),
      ]),
      if (notice != null) _hint(context, notice!),
      if (error != null) _hint(context, error!, error: true),
      if (busy) const LinearProgressIndicator(),
      _actionsRow([
        _button(
          'Подтвердить',
          CupertinoIcons.check_mark,
          busy || offline || stale || widget.available <= 0 ? null : _confirm,
          primary: true,
        ),
        _button(
          'Отмена',
          CupertinoIcons.xmark,
          busy ? null : () => widget.close(null),
        ),
      ]),
    ]);
  }
}
