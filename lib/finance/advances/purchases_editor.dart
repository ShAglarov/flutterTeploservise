part of 'purchases.dart';

class _Line {
  _Line([_Map row = const {}])
    : name = row['name'] ?? '',
      unit = row['unit'] ?? 'шт.',
      model = row['model'] ?? '',
      qty = '${row['qty'] ?? 1}',
      price =
          row['price'] ??
          (row['price_cents'] == null ? '' : _rub(row['price_cents'])),
      article = row['article'] ?? '',
      object = row['object_name'] ?? '',
      link = row['link'] ?? '',
      note = row['note'] ?? '',
      catalog = row['catalog_id'],
      direction = row['direction'],
      kind = row['kind'] ?? 'item',
      house = row['house_id'];
  String name, unit, model, qty, price, article, object, link, note, kind;
  int? catalog, house;
  String? direction;
  int? get milli {
    final parts = qty.trim().replaceAll(',', '.').split('.');
    if (parts.length > 2 ||
        parts.last.length > 3 && parts.length == 2 ||
        parts.any((v) => !RegExp(r'^[0-9]+$').hasMatch(v))) {
      return null;
    }
    final n = int.tryParse(parts.first);
    if (n == null || n > 10000000) return null;
    final value =
        n * 1000 +
        (parts.length == 1 ? 0 : int.parse(parts.last.padRight(3, '0')));
    return value > 0 && value <= 10000000000 ? value : null;
  }

  int? get amount {
    final q = milli, v = parseMoney(price);
    if (q == null ||
        v == null ||
        v <= 0 ||
        v > 1000000000000 ||
        q > 1000000000000000 ~/ v) {
      return null;
    }
    final total = (q * v + 500) ~/ 1000;
    return total > 0 ? total : null;
  }

  _Map build({bool draft = false}) {
    if (!draft) {
      _check(
        name.trim().isNotEmpty && unit.trim().isNotEmpty,
        'Заполните название и единицу каждой позиции.',
      );
      _check(
        amount != null,
        'Проверьте количество до тысячных и цену до копеек.',
      );
    }
    return {
      'name': name.trim(),
      'unit': unit.trim(),
      'model': model.trim(),
      'qty': draft ? qty : milli! / 1000,
      if (draft) 'price': price else 'price_cents': _price(price),
      'article': article.trim(),
      'object_name': object.trim(),
      'note': note.trim(),
      'kind': kind,
      'link': link.trim(),
      if (house != null) 'house_id': house,
      if (catalog != null) 'catalog_id': catalog,
      if (direction != null) 'direction': direction,
    };
  }
}

int _total(List<_Line> rows) =>
    rows.fold<int>(0, (sum, r) => sum + (r.amount ?? 0));

class _Lines extends StatelessWidget {
  const _Lines(
    this.rows,
    this.refresh, {
    this.catalog = const [],
    this.both = false,
  });
  final List<_Line> rows;
  final List<_Map> catalog;
  final VoidCallback refresh;
  final bool both;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, row) in rows.indexed)
        _Section('Позиция ${i + 1}', Icons.inventory_2_outlined, [
          if (catalog.isNotEmpty)
            _pick<int>(
              'Из каталога',
              row.catalog,
              {
                for (final item in catalog)
                  item['id']:
                      '${item['name']} ${item['model'] ?? ''} · ${item['unit']}',
              },
              (id) {
                final item = catalog.firstWhere((r) => r['id'] == id);
                rows[i] = _Line({
                  ...item,
                  'catalog_id': id,
                  'qty': row.qty,
                  'article': row.article,
                  'object_name': row.object,
                  'direction': row.direction,
                });
                refresh();
              },
            ),
          _field('Что купить', row.name, (v) {
            row.name = v;
            row.catalog = null;
          }),
          _field('Количество', row.qty, (v) {
            row.qty = v;
            refresh();
          }, number: true),
          _field('Единица', row.unit, (v) {
            row.unit = v;
            row.catalog = null;
          }),
          _field('Цена, ₽', row.price, (v) {
            row.price = v;
            refresh();
          }, number: true),
          Text(
            'Сумма · ${row.amount == null ? '—' : _money(row.amount)}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (both)
            _pick<String>('Направление', row.direction, _directions, (v) {
              row.direction = v;
              refresh();
            }),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Подробности позиции'),
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  _field('Характеристика', row.model, (v) {
                    row.model = v;
                    row.catalog = null;
                  }),
                  _field(
                    'Статья строки',
                    row.article,
                    (v) => row.article = v,
                    hint: 'Если пусто, используем статью заявки.',
                  ),
                  _field('Объект строки', row.object, (v) => row.object = v),
                  _field(
                    'Предложение поставщика',
                    row.link,
                    (v) => row.link = v,
                    hint: 'Ссылка HTTPS, без реквизитов и паролей.',
                  ),
                  _field(
                    'Допустимые аналоги',
                    row.note,
                    (v) => row.note = v,
                    lines: 2,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Услуга'),
                    value: row.kind == 'service',
                    onChanged: (v) {
                      row.kind = v ? 'service' : 'item';
                      refresh();
                    },
                  ),
                ],
              ),
            ],
          ),
          if (rows.length > 1)
            _button('Удалить позицию', Icons.remove_circle_outline, () {
              rows.removeAt(i);
              refresh();
            }),
        ], key: ObjectKey(row)),
      _button('Добавить позицию', Icons.add, () {
        rows.add(_Line());
        refresh();
      }),
    ],
  );
}

class _Editor extends StatefulWidget {
  const _Editor(this.scope);
  final AdvanceScope scope;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  AdvanceScope get s => widget.scope;
  _Map get ctx => s.contextData;
  late final int? incident = s.purchase?['incident_id'] ?? ctx['incident_id'];
  late final _vault = FinanceVault(
    scope: jsonEncode([
      'advance-purchases',
      AppConstants.baseUrl,
      ctx['organization_id'],
      ctx['user_id'],
      (_listRights(ctx)..sort()),
    ]),
  );
  final _session = TenantService.sessionGeneration;
  String get key =>
      'ui/purchases/${s.purchase?['id'] ?? 'new'}/${incident ?? 0}';
  late _Map data;
  late List<_Line> rows;
  late List<int> files;
  late Map<int, String> shares;
  _Map? options;
  String? message;
  bool saving = false;
  bool _localInUse = false;
  bool get current => _session == TenantService.sessionGeneration;
  String get today => ctx['today'];
  List<String> _listRights(_Map values) =>
      (values['rights'] as List? ?? const []).cast<String>().toList();

  @override
  void initState() {
    super.initState();
    _set(_map(s.purchase?['data']));
    _load();
  }

  void _set(_Map seed) {
    data = {
      'buyer_id': ctx['user_id'],
      'method': 'cash',
      'needed_on': today,
      for (final k in [
        'purpose',
        'article',
        'department',
        'object_name',
        'object_key',
        'buyer_id',
        'basis',
        'house_id',
        'direction',
        'method',
        'needed_on',
        'deadline',
        'spent_on',
        'urgent_reason',
        'urgent',
        'contract_id',
      ])
        if (seed[k] != null) k: seed[k],
      if (incident != null) 'incident_id': incident,
    };
    rows = _list(seed['items']).map(_Line.new).toList();
    if (rows.isEmpty) rows.add(_Line());
    files = (seed['file_ids'] as List? ?? const []).cast<int>().toList();
    shares = {
      for (final row in _list(seed['allocations']))
        row['house_id']: '${row['percent']}',
    };
  }

  Future<void> _load() async {
    try {
      final r = await s.api.get(
        '/purchases/options',
        query: incident == null ? null : {'incident_id': incident},
      );
      if (!mounted || !current) return;
      setState(() {
        options = _map(r);
        final homes = _list(options!['houses']);
        if (incident != null && homes.length == 1) {
          data['house_id'] ??= homes.first['id'];
        }
      });
    } catch (e) {
      if (mounted) {
        setState(
          () =>
              message = '${_error(e)} Можно сохранить черновик на устройстве.',
        );
      }
    }
  }

  _Map _body({bool draft = false}) {
    if (!draft) {
      _check(
        (data['purpose'] ?? '').trim().isNotEmpty,
        'Укажите цель покупки.',
      );
      _check(
        data['house_id'] != null ||
            incident != null ||
            ((data['department'] ?? '').trim().isNotEmpty &&
                (data['article'] ?? '').trim().isNotEmpty),
        'Для хознужд заполните подразделение и статью.',
      );
      _check(
        shares.isEmpty ||
            (shares.containsKey(data['house_id']) &&
                shares.values.every((v) => (int.tryParse(v) ?? 0) > 0) &&
                shares.values.fold<int>(0, (t, v) => t + int.parse(v)) == 100),
        'Укажите долю основного дома. Все доли вместе должны дать 100%.',
      );
    }
    return {
      ...data,
      'items': [for (final r in rows) r.build(draft: draft)],
      'file_ids': files,
      'allocations': [
        for (final x in shares.entries)
          {'house_id': x.key, 'percent': draft ? x.value : int.parse(x.value)},
      ],
    };
  }

  Future<void> _local(bool write) async {
    if (!current || saving) return;
    setState(() => saving = true);
    try {
      _check(
        ctx['organization_id'] is int &&
            ctx['user_id'] is int &&
            s.can('advance.create'),
        'Уточните организацию и права. Откройте закупки заново.',
      );
      if (write) {
        await _vault.write(key, {
          'version': s.purchase?['version'],
          'body': _body(draft: true),
        });
        _localInUse = true;
        message =
            'Черновик сохранён на устройстве. Для отправки откройте его при подключении к серверу.';
      } else {
        final saved = await _vault.read(key);
        if (!mounted || !current) return;
        _check(
          saved != null,
          'На устройстве пока нет черновика для этой заявки.',
        );
        _check(
          saved!['version'] == s.purchase?['version'],
          'Заявка на сервере изменилась. Откройте актуальную смету.',
        );
        _set(_map(saved['body']));
        _localInUse = true;
        message = 'Загружен местный черновик. Проверьте сумму и дату.';
      }
    } catch (e) {
      message = e is AdvanceException
          ? e.message
          : 'Не удалось открыть хранилище. Проверьте свободное место и доступ к устройству.';
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _save() async {
    _check(current, 'Сеанс изменился. Откройте закупки заново.');
    final body = _body();
    final reply = await s.command(
      s.purchase == null ? 'purchases.create' : 'purchases.edit',
      body,
    );
    final id = reply['purchase']?['id'];
    _check(id is int, 'Ответ не подтверждён. Обновите список заявок.');
    if (!mounted || !current) return;
    try {
      if (_localInUse) await _vault.remove(key);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Заявка сохранена. Не удалось удалить местную копию.',
            ),
          ),
        );
      }
    }
    if (!mounted || !current) return;
    if (s.purchase == null) {
      final open = s.open;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (current) await open(id);
      });
    }
  }

  Future<void> _attach() async {
    if (saving || !current) return;
    setState(() => saving = true);
    try {
      final file = await s.upload('order');
      if (file != null && mounted && current && !files.contains(file)) {
        files.add(file);
      }
    } catch (e) {
      message = _error(e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void _refresh() => setState(() {});
  @override
  Widget build(BuildContext context) {
    final homes = <int, String>{
      for (final h in _list((options ?? ctx)['houses'])) h['id']: h['name'],
    };
    final people = <int, String>{
      for (final h in _list((options ?? ctx)['people'])) h['id']: h['name'],
    };
    final objects = _list(
      options?['objects'],
    ).where((o) => o['house_id'] == data['house_id']);
    final both = options?['function'] == 'both';
    return _Form(
      s.purchase == null ? 'Новая заявка' : 'Изменить смету',
      [
        _Section('Кому и для чего', Icons.assignment_ind_outlined, [
          if (incident != null)
            Text("Инцидент № $incident · ${options?['title'] ?? ''}"),
          _pick<int>(
            'Получатель',
            data['buyer_id'],
            people,
            (v) => setState(() => data['buyer_id'] = v),
          ),
          _field(
            'Цель покупки',
            data['purpose'] ?? '',
            (v) => data['purpose'] = v,
            lines: 2,
          ),
          _pick<int>(
            'Дом',
            data['house_id'] ?? 0,
            {0: 'Без привязки к дому', ...homes},
            (v) => setState(() {
              data['house_id'] = v == 0 ? null : v;
              data.remove('object_key');
              shares.clear();
              for (final row in rows) {
                row.house = null;
              }
            }),
          ),
          if (objects.isNotEmpty)
            _pick<String>(
              'Объект из реестра',
              data['object_key'],
              {for (final o in objects) o['key']: o['name']},
              (v) => setState(() => data['object_key'] = v),
            ),
          if ((data['object_key'] ?? '') == '')
            _field(
              'Объект или подъезд',
              data['object_name'] ?? '',
              (v) => data['object_name'] = v,
            ),
          _field(
            'Подразделение',
            data['department'] ?? '',
            (v) => data['department'] = v,
          ),
          _field(
            'Статья расходов',
            data['article'] ?? '',
            (v) => data['article'] = v,
            hint: incident == null
                ? 'Для хознужд без дома нужны подразделение и статья.'
                : null,
          ),
          _field(
            'Основание',
            data['basis'] ?? '',
            (v) => data['basis'] = v,
            hint: 'План работ, заявка жителя или поручение.',
          ),
          if (both)
            _pick<String>(
              'Направление',
              data['direction'] ?? 'uk',
              _directions,
              (v) => setState(() => data['direction'] = v),
            ),
          if (data['house_id'] != null && homes.length > 1)
            ExpansionTile(
              title: const Text('Разделить по домам'),
              tilePadding: EdgeInsets.zero,
              children: [
                const Text(
                  'Выберите дома и укажите целые проценты. Остаток копеек распределится по наибольшим дробным частям.',
                ),
                for (final h in homes.entries) ...[
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: shares.containsKey(h.key),
                    title: Text(h.value),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        shares[h.key] = '';
                      } else {
                        shares.remove(h.key);
                      }
                    }),
                  ),
                  if (shares.containsKey(h.key))
                    _field(
                      'Доля, %',
                      shares[h.key]!,
                      (v) => shares[h.key] = v,
                      number: true,
                      key: ValueKey(h.key),
                    ),
                ],
              ],
            ),
        ], key: ObjectKey(data)),
        _Section('Получение денег', Icons.payments_outlined, [
          _pick<String>(
            'Способ',
            data['method'],
            _methods,
            (v) => setState(() {
              data['method'] = v;
              if (v != 'personal') {
                data.remove('spent_on');
                data.remove('urgent_reason');
              }
            }),
          ),
          _date(
            context,
            'Нужно к',
            data['needed_on'],
            (v) => setState(() => data['needed_on'] = v),
            from: today,
          ),
          _date(
            context,
            'Использовать до',
            data['deadline'] ?? data['needed_on'],
            (v) => setState(() => data['deadline'] = v),
            from: today,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Срочная заявка'),
            value: data['urgent'] == true,
            onChanged: (v) => setState(() => data['urgent'] = v),
          ),
          if (data['method'] == 'personal') ...[
            const Text(
              'Выдачи не будет. Сумму возмещения утвердят после проверки отчёта.',
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Уже куплено срочно'),
              value: data['spent_on'] != null,
              onChanged: (v) => setState(() {
                data['spent_on'] = v ? today : null;
                if (!v) data.remove('urgent_reason');
              }),
            ),
            if (data['spent_on'] != null) ...[
              _date(
                context,
                'Дата покупки',
                data['spent_on'],
                (v) => setState(() => data['spent_on'] = v),
                until: today,
              ),
              _field(
                'Причина срочности',
                data['urgent_reason'] ?? '',
                (v) => data['urgent_reason'] = v,
                lines: 2,
              ),
            ],
          ],
        ]),
        _Lines(rows, _refresh, catalog: _list(options?['catalog']), both: both),
        const SizedBox(height: 12),
        _Section('Приложения и черновик', Icons.attach_file, [
          if (s.purchase != null)
            _button(
              'Фото или ведомость',
              Icons.upload_file,
              saving ? null : _attach,
            )
          else
            const Text(
              'Сохраните заявку и откройте «Изменить смету», чтобы приложить фото или ведомость.',
            ),
          for (final id in files)
            _button(
              'Убрать файл № $id',
              Icons.close,
              () => setState(() => files.remove(id)),
            ),
          _button(
            'Сохранить на устройстве',
            Icons.save_outlined,
            saving ? null : () => _local(true),
          ),
          _button(
            'Открыть местный черновик',
            Icons.restore,
            saving ? null : () => _local(false),
          ),
          if (message != null) Text(message!),
        ]),
      ],
      'Сохранить смету',
      saving ? null : _save,
      info: 'Итого · ${_money(_total(rows))}',
    );
  }
}
