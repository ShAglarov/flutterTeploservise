part of 'records.dart';

class _RecordEditor extends StatefulWidget {
  const _RecordEditor({
    required this.scope,
    required this.type,
    this.existing,
    this.parent,
    this.houseId,
    this.incidentId,
    this.workId,
  });
  final AdvanceScope scope;
  final String type;
  final AdvanceJson? existing, parent;
  final int? houseId, incidentId, workId;
  @override
  State<_RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends State<_RecordEditor> with AdvanceEditor<_RecordEditor> {
  AdvanceScope get scope => widget.scope;
  String get type => widget.type;
  bool get _act => type == 'act' || type == 'remarks';
  bool get _special => _values['procedure'] == '761';
  bool get _incoming => type == 'incoming';
  bool get _editing => widget.existing != null;
  bool get _correction => type == 'act' && widget.parent?['type'] == 'act';
  final AdvanceJson _values = {};
  final Map<int, AdvanceJson> _selected = {};
  final List<int> _files = [];
  final Map<String, TextEditingController> _controls = {};
  AdvanceJson _sources = {};
  String? _errorMessage, _sourceError;
  bool _loading = false, _busy = false, _hasLocal = false;
  int _revision = 0;
  FinanceVault? _vault;
  String? _word, _digest, _diff;
  bool _checked = false;
  String get _key => jsonEncode([
    type,
    widget.existing?['id'],
    widget.existing?['version'],
    widget.parent?['id'],
    scope.purchase?['id'],
    widget.incidentId,
    widget.houseId,
    widget.workId,
  ]);
  static const _actKeys = [
    'contract',
    'contract_start',
    'contract_end',
    'contract_due',
    'contractor',
    'customer',
    'performer',
    'contractor_authority',
    'method',
    'council',
    'representative',
    'authority',
    'authority_until',
    'role',
    'management',
    'contract_type',
    'verified',
    'procedure',
    'copies',
  ];
  static const _letterKeys = [
    'sender',
    'recipient',
    'source_date',
    'source_number',
    'received_on',
    'category',
    'basis',
    'due_date',
  ];

  @override
  void initState() {
    super.initState();
    final purchase = scope.purchase;
    final parent = widget.parent;
    final source = widget.existing ?? parent;
    _values.addAll({
      'house_id':
          source?['house_id'] ??
          widget.houseId ??
          purchase?['data']?['house_id'],
      'incident_id':
          source?['incident_id'] ??
          widget.incidentId ??
          purchase?['incident_id'],
      'subject': source?['subject'] ?? purchase?['data']?['purpose'],
      'text': widget.existing?['text'],
      if (!_editing && parent != null && type == 'reply')
        'recipient': parent['sender'],
      if (_act) 'procedure': 'ordinary',
    });
    if (source != null && (_editing || _act)) {
      for (final k in _act ? _actKeys : _letterKeys) {
        if (source[k] != null) _values[k] = source[k];
      }
      if (type == 'remarks') _values['procedure'] = 'ordinary';
      if (_correction) _values['verified'] = false;
      if (type == 'act') {
        for (final row in _list(source['lines'])) {
          _selected[row['work_id']] = Map.of(row);
        }
      }
    }
    if (_editing) {
      _files.addAll(
        _list(widget.existing!['attachments']).map((item) => item['id'] as int),
      );
    }
    _fetch(prefill: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_vault != null) return;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final server = container.read(serverManagerProvider).state.currentBaseUrl;
      final data = scope.contextData;
      if (data['organization_id'] == null || data['user_id'] == null) return;
      _vault = FinanceVault(
        scope: jsonEncode([
          'records-draft',
          server,
          data['organization_id'],
          data['user_id'],
          data['rights'],
        ]),
      );
      _checkDraft();
    } catch (_) {
      // A server-bound session is required to persist sensitive draft text.
    }
  }

  Future<void> _checkDraft() async {
    try {
      final has = (await _vault!.keys(_key)).contains(_key);
      if (mounted) setState(() => _hasLocal = has);
    } catch (_) {
      if (mounted) setState(() => _vault = null);
    }
  }

  Future<void> _store() async {
    try {
      await _vault!.write(_key, {
        'form': _values,
        'lines': _selected.values.toList(),
        'files': _files,
      });
      if (!mounted) return;
      setState(() => _hasLocal = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Черновик сохранён локально.')),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'Не удалось сохранить черновик на устройстве.',
        );
      }
    }
  }

  Future<void> _restore() async {
    try {
      final saved = await _vault!.read(_key);
      if (!mounted || saved == null) return;
      final values = saved['form'] as AdvanceJson;
      if ((values['house_id'] != null && _sources['can_house'] != true) ||
          (values['incident_id'] != null && _sources['can_incident'] != true)) {
        setState(
          () => _errorMessage =
              'Для этого черновика нужно проверить доступ к исходному разделу.',
        );
        return;
      }
      _values
        ..clear()
        ..addAll(values);
      _files
        ..clear()
        ..addAll(List<int>.from(saved['files']));
      _selected.clear();
      for (final v in _list(saved['lines'])) {
        _selected[v['work_id']] = v;
      }
      for (final x in _controls.entries) {
        x.value.text = _values[x.key]?.toString() ?? '';
      }
      await _fetch();
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'Не удалось открыть сохранённый черновик.',
        );
      }
    }
  }

  @override
  void dispose() {
    for (final c in _controls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(String key, Object? value) {
    if (value == null || value == '' || (_values[key] ?? '') != '') return;
    _values[key] = value;
    _controls[key]?.text = value.toString();
  }

  Future<void> _fetch({bool prefill = false, String? q}) async {
    final revision = ++_revision;
    setState(() {
      _loading = true;
      _sourceError = null;
    });
    try {
      final response =
          await scope.api.get(
                '/records/sources',
                query: {
                  'house_id': ?_values['house_id'],
                  'incident_id': ?_values['incident_id'],
                  'parent_id': ?widget.parent?['id'],
                  'q': ?q,
                },
              )
              as AdvanceJson;
      if (!mounted || revision != _revision) return;
      _sources = response;
      if (_values['house_id'] != null &&
          widget.workId != null &&
          prefill &&
          !_editing) {
        for (final work in _list(_sources['works'])) {
          if (work['work_id'] == widget.workId) {
            _selected[widget.workId!] = Map.of(work);
          }
        }
      }
      if (!_editing && prefill) {
        if (type == 'director') _fill('recipient', _sources['director']);
        if (_act) {
          _fill('contractor', _sources['organization']);
        } else {
          _fill(
            _incoming ? 'recipient' : 'sender',
            type == 'director' ? _sources['author'] : _sources['organization'],
          );
        }
        final source = _list(
          _sources['incidents'],
        ).where((r) => r['id'] == _values['incident_id']).firstOrNull;
        if (source != null) {
          _fill('subject', source['title']);
          if (_incoming || type == 'gis') {
            _fill('source_number', source['number']);
            _fill('source_date', source['source_date']);
            _fill(_incoming ? 'sender' : 'recipient', source['applicant']);
            _fill('text', _incoming ? source['text'] : source['answer']);
          }
        }
      }
    } catch (e) {
      if (mounted && revision == _revision) _sourceError = _error(e);
    } finally {
      if (mounted && revision == _revision) setState(() => _loading = false);
    }
  }

  Future<void> _upload() async {
    setState(() {
      _busy = true;
      _errorMessage = null;
    });
    try {
      final fid = await scope.upload('record');
      if (!mounted || fid == null) return;
      if (!_files.contains(fid)) _files.add(fid);
    } catch (e) {
      if (mounted) _errorMessage = _error(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _compare() async {
    setState(() {
      _busy = true;
      _errorMessage = null;
    });
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['docx'],
        withData: false,
        withReadStream: true,
      );
      if (!mounted || picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      const limit = 256 * 1024;
      const invalid = AdvanceException('Выберите DOCX до 256 КБ.');
      if (file.size < 1 || file.size > limit) throw invalid;
      final bytes = <int>[];
      await for (final chunk in file.readStream ?? file.xFile.openRead()) {
        if (!mounted) return;
        if (bytes.length + chunk.length > limit) throw invalid;
        bytes.addAll(chunk);
      }
      if (!mounted || bytes.length != file.size) throw invalid;
      final word = base64Encode(bytes);
      final previous = widget.existing!;
      final result = await scope.api.post(
        '/records/${previous["id"]}/compare',
        {'version': previous['version'], 'returned_word': word},
      );
      if (!mounted) return;
      setState(() {
        _word = word;
        _digest = result['sha256'];
        _diff = result['diff'];
        _checked = false;
      });
    } catch (e) {
      if (mounted) setState(() => _errorMessage = _error(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
    });
    final old = widget.existing;
    final content = <String, dynamic>{
      for (final k in [
        'subject',
        'text',
        'house_id',
        'incident_id',
        ...(_act ? _actKeys : _letterKeys),
      ])
        if (_values[k] != null) k: _values[k],
      if (_act)
        'lines': [
          for (final line in _selected.values)
            {
              for (final k in ['work_id', 'unit', 'qty', 'date']) k: line[k],
            },
        ],
      'file_ids': _files,
    };
    try {
      final result = await scope.command(
        _editing ? 'records.revise' : 'records.create',
        old != null
            ? {
                'record_id': old['id'],
                'version': old['version'],
                'reason': _values['reason'],
                'changes': content,
                if (_word != null) ...{
                  'returned_word': _word,
                  'word_sha256': _digest,
                  'compared': _checked,
                },
              }
            : {'type': type, 'parent_id': ?widget.parent?['id'], ...content},
        purchaseId: scope.purchase?['id'],
        version:
            old?['purchase_version'] ??
            widget.parent?['purchase_version'] ??
            scope.purchase?['version'],
      );
      if (_vault != null) {
        try {
          await _vault!.remove(_key);
        } catch (_) {
          /* The server already saved this revision. */
        }
      }
      if (mounted) Navigator.pop(context, result['result']['record_id']);
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = _error(e));
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_errorMessage!)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    String key,
    String label, {
    bool date = false,
    int lines = 1,
    AdvanceJson? row,
  }) {
    final item = row ?? _values;
    final id = row == null ? key : '${row["work_id"]}-$key';
    final controller = _controls.putIfAbsent(
      id,
      () => TextEditingController(text: item[key]?.toString() ?? ''),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        key: ValueKey(id),
        controller: controller,
        minLines: lines,
        maxLines: lines > 1 ? null : 1,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          hintText: date ? 'ГГГГ-ММ-ДД' : null,
          suffixIcon: date
              ? IconButton(
                  tooltip: 'Выбрать дату',
                  icon: const Icon(Icons.calendar_today_outlined),
                  onPressed: () async {
                    final current =
                        DateTime.tryParse(controller.text) ??
                        DateTime.tryParse(scope.contextData['today'] ?? '');
                    final picked = await showDatePicker(
                      context: context,
                      initialDate:
                          current != null &&
                              current.year >= 1900 &&
                              current.year <= 2200
                          ? current
                          : null,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2200, 12, 31),
                    );
                    if (!mounted || picked == null) return;
                    controller.text = picked.toIso8601String().substring(0, 10);
                    item[key] = controller.text;
                  },
                )
              : null,
        ),
        onChanged: (v) => item[key] = v,
      ),
    );
  }

  Widget _choice<T>(
    String field,
    String label,
    Map<T, String> values, {
    VoidCallback? changed,
  }) {
    final selected = values.containsKey(_values[field])
        ? _values[field] as T
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DropdownButtonFormField<T>(
        key: ValueKey('$field-$selected'),
        isExpanded: true,
        initialValue: selected,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final v in values.entries)
            DropdownMenuItem(
              value: v.key,
              child: Text(v.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) {
          setState(() => _values[field] = v);
          changed?.call();
        },
      ),
    );
  }

  Widget _heading(String label) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 14),
    child: Text(label, style: Theme.of(context).textTheme.titleMedium),
  );

  List<Widget> _sourceFields() {
    final purchase = scope.purchase;
    final houseLocked =
        widget.existing?['house_id'] != null ||
        widget.existing?['number'] != null ||
        widget.houseId != null ||
        widget.parent?['house_id'] != null ||
        purchase?['data']?['house_id'] != null;
    final incidentLocked =
        widget.existing?['incident_id'] != null ||
        widget.existing?['number'] != null ||
        widget.incidentId != null ||
        widget.parent?['incident_id'] != null ||
        purchase?['incident_id'] != null;
    final houses = {
      for (final h in _list(scope.contextData['houses']))
        h['id'] as int: h['name'] as String,
    };
    final incidents = {
      for (final i in _list(_sources['incidents']))
        if (type != 'gis' || i['gis'] == true)
          i['id'] as int: '${i["number"] ?? i["id"]} · ${i["title"]}',
    };
    return [
      if (widget.parent != null)
        _Notice(
          'Основание — ${widget.parent!["title"]} № ${widget.parent!["number"]}',
        ),
      if (purchase != null)
        _heading('Заявка № ${scope.state["number"] ?? purchase["id"]}'),
      if (_loading) const LinearProgressIndicator(),
      if (_sourceError != null) ...[
        _Notice(_sourceError!, error: true),
        TextButton(
          onPressed: () => _fetch(prefill: true),
          child: const Text('Повторить загрузку'),
        ),
      ],
      if (houseLocked && _values['house_id'] != null)
        _heading(houses[_values['house_id']] ?? 'Дом № ${_values["house_id"]}')
      else if (!houseLocked && _sources['can_house'] == true)
        _choice<int?>(
          'house_id',
          'Дом',
          {if (!_act) null: 'Без привязки', ...houses},
          changed: () {
            _selected.clear();
            _fetch();
          },
        ),
      if (incidentLocked && _values['incident_id'] != null)
        _heading(
          incidents[_values['incident_id']] ??
              'Инцидент № ${_values["incident_id"]}',
        )
      else if (!incidentLocked && _sources['can_incident'] == true) ...[
        if (_values['incident_id'] == null)
          TextField(
            decoration: const InputDecoration(
              labelText: 'Найти обращение или инцидент',
              prefixIcon: Icon(Icons.search),
            ),
            textInputAction: TextInputAction.search,
            onSubmitted: (q) => _fetch(q: q),
          ),
        const SizedBox(height: 12),
        _choice<int?>(
          'incident_id',
          type == 'gis' ? 'Обращение ГИС' : 'Инцидент',
          {if (type != 'gis') null: 'Без привязки', ...incidents},
          changed: () => _fetch(prefill: true),
        ),
      ],
    ];
  }

  List<Widget> _letterFields() => [
    _field('sender', 'Отправитель'),
    _field('recipient', 'Адресат'),
    if (_incoming) ...[
      _field('source_number', 'Номер отправителя или б/н'),
      _field('source_date', 'Дата отправителя', date: true),
      _field('received_on', 'Фактическое получение', date: true),
      _choice('category', 'Правило срока', const {
        'owner': 'Обычный запрос собственника',
        'emergency': 'Аварийное обращение',
        'special': 'Специальное правило',
        'other': 'Иное обращение',
      }),
      if (_values['category'] == 'owner')
        const _Notice(
          'Пункт 36 Правил № 416 · 10 рабочих дней от получения по календарю организации.',
        )
      else if (_values['category'] != null) ...[
        _field('basis', 'Основание срока'),
        _field('due_date', 'Ответить до', date: true),
      ],
    ] else if (type == 'assignment')
      _field('due_date', 'Исполнить до', date: true),
    if (type == 'gis')
      const _Notice(
        'Текст сохраняется в Pulse. Выгрузка создаёт проект для ручной проверки в ГИС ЖКХ.',
      ),
  ];

  List<Widget> _actFields() => [
    if (type == 'act')
      _choice('procedure', 'Процедура', const {
        'ordinary': 'Обычная приёмка',
        '761': 'Форма № 761/пр · МКД',
      }),
    if (_special) ...[
      _choice('management', 'Способ управления', const {
        'uk': 'Управляющая организация',
        'direct': 'Непосредственное управление',
        'tszh': 'ТСЖ или ТСН',
        'other': 'Другой способ',
      }),
      _choice('contract_type', 'Вид договора', const {
        'management': 'Договор управления',
        'maintenance': 'Содержание и текущий ремонт',
        'other': 'Иной договор',
      }),
    ],
    _field('contract', 'Договор и номер'),
    _field('contract_start', 'Начало договора', date: true),
    _field('contract_end', 'Окончание договора', date: true),
    if (_special)
      _field('contract_due', 'Срок оформления по договору', date: true),
    _heading('Стороны и полномочия'),
    _field('contractor', 'Исполнитель'),
    _field('performer', 'Представитель исполнителя'),
    _field('contractor_authority', 'Основание полномочий исполнителя'),
    _field('customer', 'Заказчик'),
    _field('representative', 'Представитель заказчика'),
    _field('authority', 'Основание полномочий заказчика'),
    if (_special) ...[
      _field('council', 'Состав совета дома', lines: 2),
      _choice('role', 'Роль подписанта', const {
        'chair': 'Председатель',
        'member': 'Член совета',
      }),
      _field('authority_until', 'Полномочия действуют до', date: true),
      _field('method', 'Согласованный способ направления'),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Два экземпляра'),
        value: _values['copies'] == 2,
        onChanged: (v) => setState(() => _values['copies'] = v == true ? 2 : 1),
      ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Проверены применимость порядка и полномочия совета'),
        value: _values['verified'] == true,
        onChanged: (v) => setState(() => _values['verified'] = v == true),
      ),
    ],
    if (type == 'act') ...[
      _heading('Фактические работы'),
      if (_values['house_id'] == null)
        const Text('Выберите дом для загрузки работ.')
      else if (!_loading && _list(_sources['works']).isEmpty)
        const Text('Нет свободных работ с указанной стоимостью.'),
      for (final work in _list(_sources['works'])) _line(work),
      for (final key in _selected.keys.where(
        (id) => !_list(_sources['works']).any((w) => w['work_id'] == id),
      ))
        if (!_loading)
          TextButton(
            onPressed: () => setState(() => _selected.remove(key)),
            child: Text('Убрать недоступную работу № $key'),
          ),
    ],
  ];

  Widget _line(AdvanceJson work) {
    final id = work['work_id'] as int;
    final row = _selected[id];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: row != null,
              title: Text(work['name']),
              subtitle: Text(
                '${work["month"]}.${work["year"]} · ${work["qty"] ?? "по смете"} · ${_money(work["amount_cents"])}',
              ),
              onChanged: (active) => setState(() {
                if (active == true) {
                  _selected[id] = Map.of(work);
                  for (final key in ['date', 'unit', 'qty']) {
                    if (_controls.containsKey('$id-$key')) {
                      _selected[id]![key] = _controls['$id-$key']!.text;
                    }
                  }
                } else {
                  _selected.remove(id);
                }
              }),
            ),
            if (row != null) ...[
              _field('date', 'Дата работы', date: true, row: row),
              _field('unit', 'Единица измерения', row: row),
              if (work['qty'] == null)
                _field('qty', 'Объём по смете', row: row),
              if (work['price'] != null) Text('Цена работы ${work["price"]} ₽'),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_types[type]!)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_hasLocal)
                    OutlinedButton(
                      onPressed: _busy ? null : _restore,
                      child: const Text('Восстановить местный черновик'),
                    ),
                  ..._sourceFields(),
                  _field('subject', 'Тема'),
                  if (_act) ..._actFields() else ..._letterFields(),
                  const SizedBox(height: 12),
                  _field('text', _act ? 'Замечания' : 'Текст', lines: 5),
                  if (_editing) ...[
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _compare,
                      icon: const Icon(Icons.compare_outlined),
                      label: const Text('Сверить изменения Word'),
                    ),
                    if (_diff != null) ...[
                      const _Notice(
                        'Минусом отмечены исходные строки, плюсом — изменения в Word. Перенесите проверенные правки в поля формы.',
                      ),
                      SelectableText(_diff!),
                      CheckboxListTile(
                        title: const Text('Отличия проверены и учтены в полях'),
                        value: _checked,
                        onChanged: (v) => setState(() => _checked = v == true),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _word = null;
                          _diff = null;
                          _digest = null;
                        }),
                        child: const Text('Убрать документ Word'),
                      ),
                    ],
                    _field('reason', 'Основание новой редакции'),
                  ],
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final id in _files)
                        InputChip(
                          label: Text('Файл № $id'),
                          onDeleted: () => setState(() => _files.remove(id)),
                        ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _upload,
                    icon: const Icon(Icons.attach_file),
                    label: const Text('Приложить файл'),
                  ),
                  if (_errorMessage != null)
                    _Notice(_errorMessage!, error: true),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _busy || (_word != null && !_checked)
                        ? null
                        : _save,
                    child: Text(
                      _editing
                          ? 'Сохранить новую редакцию'
                          : 'Сохранить черновик',
                    ),
                  ),
                  if (_vault != null && _word == null)
                    TextButton(
                      onPressed: _busy ? null : _store,
                      child: const Text('Сохранить на устройстве'),
                    ),
                  if (_busy) const LinearProgressIndicator(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
