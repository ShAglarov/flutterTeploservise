part of 'screens.dart';

enum _RsoMode {
  create('Новый счёт', 'Создать сверку'),
  edit('Уточнение счёта', 'Сохранить изменения'),
  link('Связь с расходом', 'Подтвердить связь'),
  unlink('Отмена связи', 'Убрать связь'),
  assign('Задача по сверке', 'Поставить задачу'),
  resolve('Решение', 'Записать решение');

  const _RsoMode(this.title, this.action);
  final String title, action;
}

class _RsoEditor extends ConsumerStatefulWidget {
  const _RsoEditor({
    required this.api,
    required this.data,
    required this.mode,
    this.item,
  });
  final FinanceApi api;
  final _Json data;
  final _RsoMode mode;
  final _Json? item;

  @override
  ConsumerState<_RsoEditor> createState() => _RsoEditorState();
}

class _RsoEditorState extends ConsumerState<_RsoEditor>
    with FinanceLiveState<_RsoEditor> {
  final _fields = <String, TextEditingController>{};
  final _selected = <String, dynamic>{};
  bool _busy = false, _changed = false, _restoring = false;
  String? _error, _suggested;
  _Json? _draft;
  List<_Json> _expenses = [];
  _RsoMode get mode => widget.mode;
  FinanceApi get api => widget.api;
  _Json get data => widget.data;
  String get _path => '$_rsoPath/${data['id']}';
  bool get _cash => mode == _RsoMode.link || mode == _RsoMode.unlink;
  bool get _bill => mode == _RsoMode.create || mode == _RsoMode.edit;
  String get _key =>
      'ui/reports/rso/${mode.name}/${data['id'] ?? 0}/${widget.item?['id'] ?? 0}';
  FinanceSync? get _editorSync => financeSyncFor(api);

  TextEditingController _field(String key) =>
      _fields.putIfAbsent(key, TextEditingController.new);
  String _text(String key) => _field(key).text.trim();

  @override
  void initState() {
    super.initState();
    _selected['due_on'] = data['due_on'] ?? data['today'];
    if (mode == _RsoMode.create) {
      final day = DateTime.parse(data['today']);
      _selected.addAll({
        'period': _iso(DateTime(day.year, day.month, 1)),
        'request_id': const Uuid().v4(),
        'direct': false,
        'unit': 'Гкал',
      });
    } else if (mode == _RsoMode.edit) {
      for (final k in ['contract', 'recipient', 'document']) {
        _field(k).text = data[k];
      }
      final ev = data['evidence'];
      _selected['unit'] = ev['unit'];
      _selected['period'] = data['period'];
      _field('amount').text = _decimal(data['amount_cents'], 2);
      _field('correction').text = _decimal(
        (data['correction_cents'] as int).abs(),
        2,
      );
      _selected['deduct'] = data['correction_cents'] < 0;
      _field('price').text = _decimal(ev['price_cents'], 2);
      for (final k in ['act', 'correction_reason']) {
        _field(k).text = ev[k];
      }
      for (final k in ['volume', 'meter_start', 'meter_end']) {
        if (ev['${k}_milli'] != null) {
          _field(k).text = _decimal(ev['${k}_milli'], 3);
        }
      }
    } else if (mode == _RsoMode.link) {
      _candidates();
    } else if (mode == _RsoMode.assign) {
      _selected['due_on'] = data['today'];
      _field('document').text = data['document'];
    }
    if (!_cash && _editorSync != null) _read();
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _read() async {
    _restoring = true;
    try {
      final saved = await _editorSync!.readDraft(_key);
      if (mounted) _draft = saved;
    } catch (e) {
      _error = 'Не удалось прочитать черновик. ${financeError(e)}';
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  void _restore() {
    final draft = _draft!;
    setState(() {
      for (final pair in (draft['fields'] as Map).entries) {
        _field(pair.key).text = pair.value;
      }
      _selected.addAll(Map<String, dynamic>.from(draft['selected']));
      _draft = null;
      _error = null;
    });
  }

  Future<void> _saveLocal() async {
    setState(() => _busy = true);
    try {
      await _editorSync!.saveDraft(_key, {
        'fields': {for (final e in _fields.entries) e.key: e.value.text},
        'selected': Map.of(_selected),
        'version': data['version'],
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Черновик сохранён на устройстве. Сервер не изменён.'),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Черновик не сохранён. ${financeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _candidates() async {
    final input = _text('entry');
    final id = int.tryParse(input);
    setState(() {
      _error = null;
      _selected.remove('entry_id');
      _expenses = [];
      _busy = true;
    });
    try {
      if (input.isNotEmpty && (id == null || id < 1)) {
        throw const FormatException('Введите номер движения.');
      }
      final list = await api.getFresh(
        '$_path/expenses',
        query: {'entry_id': ?id},
      );
      if (mounted) _expenses = _items(list);
    } catch (e) {
      _error = e is FormatException ? e.message : financeError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _required(String k, String label) {
    final text = _text(k);
    if (text.isEmpty) throw FormatException('Заполните поле «$label».');
    return text;
  }

  int _money(String k, String label, {bool zero = false}) {
    final v = _text(k);
    final number = zero && v.isEmpty ? 0 : parseMoney(v);
    if (number == null || !zero && number == 0 || number > 9000000000000000) {
      throw FormatException(
        'Проверьте поле «$label». Допустимо до двух знаков после запятой.',
      );
    }
    return number;
  }

  int? _volume(String k) {
    final raw = _text(k);
    if (raw.isEmpty && k != 'volume') return null;
    final found = RegExp(r'^(\d+)(?:[,.](\d{1,3}))?$').firstMatch(raw);
    final number = found == null
        ? null
        : int.tryParse('${found[1]}${(found[2] ?? '').padRight(3, '0')}');
    if (number == null ||
        number > 9000000000000000 ||
        number == 0 && k == 'volume') {
      throw const FormatException(
        'Проверьте объём и показания. Допустимо до трёх знаков после запятой.',
      );
    }
    return number;
  }

  _Json _invoice() {
    final create = mode == _RsoMode.create;
    if (create &&
        (_selected['house_id'] == null || _selected['service'] == null)) {
      throw const FormatException('Выберите дом и услугу.');
    }
    final amount = _money('amount', 'Сумма по счёту');
    final correction =
        _money('correction', 'Корректировка', zero: true) *
        (_selected['deduct'] == true ? -1 : 1);
    if (amount + correction <= 0) {
      throw const FormatException(
        'Сумма с корректировкой должна быть положительной.',
      );
    }
    if (correction != 0) {
      _required('correction_reason', 'Основание корректировки');
    }
    final start = _volume('meter_start'), end = _volume('meter_end');
    if ((start == null) != (end == null) || (start != null && end! < start)) {
      throw const FormatException(
        'Укажите оба показания ОДПУ в порядке возрастания.',
      );
    }
    return {
      if (create) ...{
        for (final k in [
          'request_id',
          'house_id',
          'service',
          'period',
          'direct',
        ])
          k: _selected[k],
      } else
        'version': data['version'],
      'document': _required('document', 'Номер счёта'),
      'contract': _required('contract', 'Договор'),
      'recipient': _required('recipient', 'Получатель'),
      'amount_cents': amount,
      'correction_cents': correction,
      'due_on': _selected['due_on'],
      'evidence': {
        'price_cents': _money('price', 'Цена'),
        'unit':
            _selected['unit'] ??
            (throw const FormatException('Выберите единицу измерения.')),
        'volume_milli': _volume('volume'),
        'meter_start_milli': start,
        'meter_end_milli': end,
        'act': _text('act'),
        'correction_reason': _text('correction_reason'),
      },
    };
  }

  Future<dynamic> _send() {
    final version = {'version': data['version']};
    switch (mode) {
      case _RsoMode.create:
        return api.post(_rsoPath, _invoice());
      case _RsoMode.edit:
        return api.put(_path, _invoice());
      case _RsoMode.link:
        final selected = _expenses
            .where((r) => r['entry_id'] == _selected['entry_id'])
            .firstOrNull;
        if (selected == null) {
          throw const FormatException('Выберите проведённый расход.');
        }
        final amount = _money('amount', 'Зачесть');
        if (amount > data['outstanding_cents'] ||
            amount > selected['amount_cents']) {
          throw const FormatException(
            'Сумма больше расхода или остатка к оплате.',
          );
        }
        return api.post('$_path/payments', {
          ...version,
          'entry_id': selected['entry_id'],
          'amount_cents': amount,
        });
      case _RsoMode.unlink:
        return api.post(
          '$_path/payments/${widget.item!['entry_id']}/unlink',
          version,
        );
      case _RsoMode.assign:
        if (_selected['category'] == null || _selected['assignee_id'] == null) {
          throw const FormatException(
            'Выберите вид проверки и ответственного.',
          );
        }
        return api.post('$_path/tasks', {
          ...version,
          for (final k in ['category', 'assignee_id', 'due_on'])
            k: _selected[k],
          'document': _required('document', 'Документ'),
          'amount_cents': _money('amount', 'Сумма'),
          'instruction': _required('instruction', 'Что проверить'),
        });
      case _RsoMode.resolve:
        return api.post('$_path/tasks/${widget.item!['id']}/resolve', {
          ...version,
          'decision': _required('decision', 'Решение'),
        });
    }
  }

  Future<void> _save() async {
    if (_busy ||
        !_rsoOnline(api) ||
        !ref.read(permissionStateProvider).hasPermission('finance.manage')) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _send();
      if (!mounted) return;
      if (result is! Map ||
          result['id'] is! int ||
          result['version'] is! int ||
          mode != _RsoMode.create && result['id'] != data['id']) {
        throw const FormatException(
          'Нет подтверждения сервера. Обновите сверку.',
        );
      }
      if (!_cash && _editorSync != null && _draft == null) {
        try {
          await _editorSync!.deleteDraft(_key);
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Сервер подтвердил изменения. Удалить локальный черновик не удалось.',
                ),
              ),
            );
          }
        }
      }
      if (mounted) Navigator.of(context).pop(result['id']);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is FormatException ? e.message : financeError(e),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _input(
    String key,
    String title, {
    bool number = false,
    bool long = false,
    String? hint,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelLarge),
        TextField(
          key: ValueKey('rso-$key'),
          controller: _field(key),
          keyboardType: number
              ? const TextInputType.numberWithOptions(decimal: true)
              : null,
          maxLength: number
              ? 23
              : long
              ? 600
              : 160,
          maxLines: long ? 3 : 1,
          decoration: InputDecoration(hintText: hint, counterText: ''),
        ),
      ],
    ),
  );

  Widget _pick(
    String key,
    String title,
    Map<Object, String> options, {
    void Function(Object?)? change,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: _Pick(
      title,
      allLabel: 'Выберите',
      options: options,
      selected: _selected[key],
      change: (v) {
        setState(() {
          _selected[key] = v;
          change?.call(v);
        });
      },
    ),
  );

  Widget _day(String key, String title) {
    final value = _selected[key] as String;
    final month = key == 'period';
    return _Action(
      '$title · ${month ? _monthOf(value) : _date(value)}',
      () async {
        final day = await showDatePicker(
          context: context,
          initialDate: DateTime.parse(value),
          firstDate: DateTime(1900),
          lastDate: DateTime(2099, 12, 31),
          helpText: month ? 'Выберите любой день месяца потребления' : title,
          builder: (_, child) => _Scoped(api, child!),
        );
        if (!mounted || day == null) return;
        setState(
          () => _selected[key] = _iso(
            month ? DateTime(day.year, day.month) : day,
          ),
        );
      },
      icon: Icons.event_outlined,
    );
  }

  List<Widget> _billFields() {
    final period = DateTime.parse(_selected['period']);
    final next = _iso(DateTime(period.year, period.month + 1));
    return [
      if (mode == _RsoMode.create)
        _Panel(
          title: 'Что сверяем',
          children: [
            _pick('house_id', 'Дом', {
              for (final h in _items(data['houses']))
                if (h['active']) h['id'] as int: h['name'] as String,
            }),
            _pick(
              'service',
              'Услуга',
              Map<String, String>.from(data['services']),
              change: (v) {
                _selected['unit'] = switch (v) {
                  'heating' => 'Гкал',
                  'odn_electricity' => 'кВт·ч',
                  _ => 'м³',
                };
              },
            ),
            _day('period', 'Месяц потребления'),
            const _Hint(
              'Один счёт на дом и услугу за месяц. Для ГВС выберите отдельную строку, без повтора в отоплении.',
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Прямой договор'),
              subtitle: const Text('Жители платят поставщику без участия УК.'),
              value: _selected['direct'] == true,
              onChanged: (v) => setState(() => _selected['direct'] = v),
            ),
          ],
        )
      else
        _Panel(
          children: [
            Text(
              '${data['house']} · ${data['service_name']} · ${_monthOf(data['period'])}',
            ),
          ],
        ),
      _Panel(
        title: 'Данные поставщика',
        children: [
          _input('recipient', 'Получатель'),
          _input('contract', 'Договор'),
          _input('document', 'Номер счёта'),
          _day('due_on', 'Оплатить до'),
        ],
      ),
      _Panel(
        title: 'Цена и объём',
        children: [
          _pick('unit', 'Единица измерения', const {
            'Гкал': 'Гкал',
            'м³': 'м³',
            'кВт·ч': 'кВт·ч',
            'т': 'т',
          }),
          _input('price', 'Цена за единицу, ₽', number: true),
          _input(
            'volume',
            'Объём по счёту',
            number: true,
            hint: 'До трёх знаков после запятой',
          ),
          _input('amount', 'Сумма по счёту до корректировки, ₽', number: true),
          const _Hint(
            'Сверим цену и объём с суммой поставщика. Начисления жителям останутся прежними.',
          ),
        ],
      ),
      _Panel(
        title: 'Если есть корректировка',
        children: [
          _input('correction', 'Корректировка, ₽', number: true, hint: '0,00'),
          SwitchListTile.adaptive(
            title: const Text('Вычесть из счёта'),
            contentPadding: EdgeInsets.zero,
            subtitle: Text(
              _selected['deduct'] == true
                  ? 'Сумма уменьшится.'
                  : 'Сумма увеличится.',
            ),
            value: _selected['deduct'] == true,
            onChanged: (v) => setState(() => _selected['deduct'] = v),
          ),
          _input('correction_reason', 'Основание корректировки'),
        ],
      ),
      _Panel(
        title: 'ОДПУ и акт',
        children: [
          const _Hint(
            'Необязательно. Укажите оба показания в единицах счёта. Снимки и акт можно приложить после сохранения.',
          ),
          _input(
            'meter_start',
            'На ${_date(_selected['period'])}',
            number: true,
          ),
          _input('meter_end', 'На ${_date(next)}', number: true),
          _input('act', 'Номер и дата акта'),
        ],
      ),
    ];
  }

  Widget _actionFields() {
    final item = widget.item;
    return _Panel(
      title: data['document'],
      children: [
        Text('${data['recipient']} · ${data['contract']}'),
        if (mode == _RsoMode.link) ...[
          _Amount('Осталось оплатить', data['outstanding_cents']),
          const _Hint(
            'Последние доступные расходы. Для более раннего движения введите его номер из журнала.',
          ),
          _input('entry', 'Номер движения', number: true),
          _Action(
            'Найти расход',
            _busy ? null : _candidates,
            icon: Icons.search,
          ),
          if (!_busy && _expenses.isEmpty)
            const _Hint(
              'Свободных расходов не найдено. Проверьте журнал и номер движения.',
            ),
          if (_expenses.isNotEmpty)
            _pick(
              'entry_id',
              'Проведённый расход',
              {
                for (final r in _expenses)
                  r['entry_id'] as int:
                      '№${r['entry_id']} · ${_date(r['occurred_on'])} · ${r['category']} · ${formatMoney(r['amount_cents'])}',
              },
              change: (v) {
                final row = _expenses
                    .where((r) => r['entry_id'] == v)
                    .firstOrNull;
                _field('amount').text = row == null
                    ? ''
                    : _decimal(
                        min<int>(
                          row['amount_cents'],
                          data['outstanding_cents'],
                        ),
                        2,
                      );
              },
            ),
          _input('amount', 'Зачесть, ₽', number: true),
          const _Hint(
            'Проверьте получателя. Один расход можно связать с одним счётом. Нового списания не будет.',
          ),
        ] else if (mode == _RsoMode.unlink) ...[
          _Amount('Расход №${item!['entry_id']}', item['applied_cents']),
          const _Hint(
            'Увеличится остаток к оплате поставщику. Проведённый расход останется в журнале.',
          ),
        ] else if (mode == _RsoMode.assign) ...[
          _pick(
            'category',
            'Вид проверки',
            _rsoKinds,
            change: (v) {
              final gap = v == 'payment'
                  ? data['collection_gap_cents']
                  : data['invoice_gap_cents'];
              if (_text('amount').isEmpty || _text('amount') == _suggested) {
                final value = v == null || gap == 0
                    ? ''
                    : _decimal((gap as int).abs(), 2);
                _suggested = value;
                _field('amount').text = value;
              }
            },
          ),
          _pick('assignee_id', 'Ответственный', {
            for (final p in _items(data['staff']))
              p['id'] as int: p['name'] as String,
          }),
          _input('instruction', 'Что проверить', long: true),
          _input('document', 'Документ'),
          _input('amount', 'Сумма, ₽', number: true),
          _day('due_on', 'Срок проверки'),
        ] else ...[
          _Amount(item!['document'], item['amount_cents']),
          Text(item['instruction']),
          _input(
            'decision',
            'Решение',
            long: true,
            hint: 'Что подтвердили и что делать дальше',
          ),
          const _Hint(
            'Задача закроется. Решение не изменит начисления или движения.',
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(api, () {
      if (!_busy && mounted) setState(() => _changed = true);
    });
    if (!ref.watch(permissionStateProvider).hasPermission('finance.manage')) {
      return const SizedBox.shrink();
    }
    final sync = _editorSync;
    return sync == null
        ? _body()
        : ListenableBuilder(listenable: sync, builder: (_, _) => _body());
  }

  Widget _body() {
    final blocked = _busy || _restoring;
    return Scaffold(
      appBar: AppBar(
        title: FittedBox(fit: BoxFit.scaleDown, child: Text(mode.title)),
      ),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: blocked,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 6, bottom: 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FinanceSyncBar(api: api),
                if (_draft != null)
                  _Panel(
                    children: [
                      _Hint(
                        _draft!['version'] == data['version']
                            ? 'Есть локальный черновик.'
                            : 'Счёт изменился после сохранения черновика. Перед отправкой сверьте все поля.',
                      ),
                      _Action(
                        'Восстановить черновик',
                        _restore,
                        icon: Icons.restore,
                      ),
                    ],
                  ),
                if (_bill) ..._billFields() else _actionFields(),
                _Panel(
                  children: [
                    if (blocked) const LinearProgressIndicator(),
                    if (_changed)
                      const _Hint(
                        'Данные могли измениться. Проверьте их перед отправкой. Введённый текст сохранён в форме.',
                      ),
                    if (!_rsoOnline(api))
                      const _Hint(
                        'Изменения можно отправить только после подключения к серверу.',
                      ),
                    if (_error case final message?)
                      _Hint(message, icon: Icons.error_outline),
                    _Action(
                      mode.action,
                      blocked || !_rsoOnline(api) ? null : _save,
                      icon: Icons.check,
                      primary: true,
                    ),
                    if (!_cash && _editorSync != null) ...[
                      const SizedBox(height: 8),
                      _Action(
                        _draft == null
                            ? 'Сохранить черновик'
                            : 'Заменить черновик',
                        blocked ? null : _saveLocal,
                        icon: Icons.save_outlined,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
