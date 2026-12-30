part of 'screens.dart';

const _kinds = {
  'item': 'Товар или услуга',
  'extra': 'Дополнительные затраты',
  'discount': 'Скидка',
};
const _directions = {'uk': 'УК', 'rso': 'РСО', 'common': 'Общие затраты'};

String _quantity(int milli) {
  final fraction = (milli % 1000)
      .toString()
      .padLeft(3, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return fraction.isEmpty ? '${milli ~/ 1000}' : '${milli ~/ 1000},$fraction';
}

int? _parseQuantity(String input, String unit) {
  final match = RegExp(
    r'^([0-9]{1,7})(?:[,.]([0-9]{1,3}))?$',
  ).firstMatch(input.trim());
  if (match == null) return null;
  final milli = int.parse('${match[1]}${(match[2] ?? '').padRight(3, '0')}');
  final whole = const {
    'шт',
    'штука',
    'штуки',
    'компл',
    'комплект',
    'услуга',
  }.contains(unit.trim().toLowerCase().replaceFirst(RegExp(r'\.+$'), ''));
  if (milli == 0 || milli > 1000000000 || (whole && milli % 1000 != 0)) {
    return null;
  }
  return milli;
}

// Multiplication can exceed both the safe integer range on web and 64 bits.
// Round each extended price to a kopeck before applying the discount sign.
int? _lineAmount(_Json line, [int? price]) {
  final cents = price ?? line['price_cents'] as int;
  if (cents <= 0 || cents > 1000000000000) return null;
  final raw = BigInt.from(line['quantity_milli']) * BigInt.from(cents);
  final rounded = (raw + BigInt.from(500)) ~/ BigInt.from(1000);
  if (rounded == BigInt.zero || rounded > BigInt.from(1000000000000)) {
    return null;
  }
  return rounded.toInt() * (line['kind'] == 'discount' ? -1 : 1);
}

int? _sum(List<_Json> items, [List<String>? prices]) {
  var sum = 0;
  for (final (index, line) in items.indexed) {
    final price = prices == null
        ? line['price_cents']
        : parseMoney(prices[index]);
    if (price == null) return null;
    final amount = _lineAmount(line, price);
    if (amount == null) return null;
    sum += amount;
  }
  return sum > 0 && sum <= 1000000000000 ? sum : null;
}

String _lineName(_Json line) => [
  if (line['kind'] == 'discount') 'Скидка',
  line['name'],
  if ((line['model'] ?? '') != '') line['model'],
  if ((line['sku'] ?? '') != '') 'арт. ${line['sku']}',
].join(' · ');

String _lineText(_Json line, [int? price]) => [
  '${_quantity(line['quantity_milli'])} ${line['unit']} × ${formatMoney(price ?? line['price_cents'])}',
  '= ${formatMoney(_lineAmount(line, price) ?? 0)}',
  line['tax_included'] == true ? '· налоги включены' : '· без налогов',
  if ((line['reason'] ?? '') != '') '· ${line['reason']}',
].join(' ');

class _Editor extends StatefulWidget {
  const _Editor(
    this.session,
    this.incidentId, {
    this.purchase,
    this.relatedId,
    this.localUuid,
  });
  final _Session session;
  final int incidentId;
  final _Json? purchase;
  final int? relatedId;
  final String? localUuid;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> with FinanceLiveState<_Editor> {
  FinanceApi get api => widget.session.api;
  late final _Json p = widget.purchase ?? {};
  String _requestId = const Uuid().v4();
  late final items = _rows(p['items']).toList();
  late int? house = p['house_id'];
  late String? object = p['object_key'];
  late String name = p['object_name'] ?? '';
  late String direction = p['direction'] ?? 'uk';
  late String reason = p['reason'] ?? '';
  late String supplier = p['supplier'] ?? '';
  late String offer = p['offer_until'] ?? '';
  late String date = p['needed_on'] ?? widget.session.today;
  late String consequences = p['consequences'] ?? '';
  late String source = p['requested_source'] ?? '';
  late bool urgent = p['urgent'] ?? false;
  late final shares = <int, String>{
    for (final row in _rows(p['allocations']))
      row['house_id']: '${row['percent']}',
  };
  late bool split = shares.isNotEmpty;
  late Future<_Json> _load = _incident();
  late Map<int, String> houses;
  String? _localUuid;
  _Json? _source;
  _Json? _review;
  String? _blocked;
  bool get _pending => widget.incidentId <= 0;
  bool get _offline => financeIsOffline(api);
  bool get _denied => financeSyncFor(api)?.denied == true;

  @override
  void initState() {
    super.initState();
    if (financeSyncFor(api) == null ||
        p.isNotEmpty ||
        widget.relatedId != null) {
      return;
    }
    var uuid = widget.localUuid;
    if (uuid == null && widget.session.identity.user != null) {
      final scope = ProviderScope.containerOf(context, listen: false);
      if (scope.exists(allIncidentsProvider)) {
        final incidents = scope.read(allIncidentsProvider).asData?.value;
        final match = incidents
            ?.where((i) => i.id == widget.incidentId)
            .toList();
        if (match != null && match.length == 1) uuid = match.single.localUUID;
      }
    }
    if (uuid != null && RegExp(r'^[A-Za-z0-9_-]{8,80}$').hasMatch(uuid)) {
      _localUuid = uuid;
    }
  }

  _Json? _unfinished;
  late final _draft = _Draft(
    _draftKey(
      widget.session,
      'estimate',
      widget.incidentId,
      p,
      related: widget.relatedId,
      localUuid: _pending ? _localUuid : null,
    ),
    p['version'],
    () => {
      'request_id': _requestId,
      'items': items,
      'line': _unfinished,
      'house': house,
      'object': object,
      'name': name,
      'direction': direction,
      'reason': reason,
      'supplier': supplier,
      'offer': offer,
      'date': date,
      'consequences': consequences,
      'source': source,
      'urgent': urgent,
      'split': split,
      'shares': {for (final e in shares.entries) '${e.key}': e.value},
    },
  );

  void _edit(VoidCallback change) {
    setState(change);
    _draft.changed();
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    await _verifyAccess(widget.session, 'purchase.create');
    if (!mounted) throw const _Validation('Форма закрыта.');
    if (p.isNotEmpty) await _verifyOrder(widget.session, p, 'edit');
  }

  Future<void> _verifyRestore() async {
    if (!_pending && !_offline) return _verify();
    if (_denied ||
        widget.session.info['enabled'] == false ||
        !widget.session.can('purchase.create') ||
        !widget.session.rights.hasPermission('incident.read') ||
        (p.isNotEmpty && !(p['actions'] as List).contains('edit'))) {
      throw const _Validation('Нет доступа к черновику.');
    }
  }

  // Only form dependencies matter. A reordered response or a new chat message
  // must not invalidate an estimate or move the text cursor.
  String _signature(_Json data) => jsonEncode([
    data['id'],
    data['closed'],
    data['both'],
    data['local_only'],
    (_rows(data['houses']).map((h) => jsonEncode([h['id'], h['name']])).toList()
      ..sort()),
    (_rows(
        data['objects'],
      ).map((o) => jsonEncode([o['key'], o['house_id'], o['name']])).toList()
      ..sort()),
  ]);

  Future<void> _liveUpdate() async {
    if (_denied || _pending || _offline) {
      setState(() {});
      return;
    }
    if (_source == null) {
      try {
        await _load;
      } catch (_) {
        if (mounted) {
          setState(() {
            _load = _incident();
          });
        }
        return;
      }
    }
    if (!mounted || _source == null) return;
    try {
      final checked = await Future.wait([
        _verifyAccess(widget.session, 'purchase.create'),
        if (p.isNotEmpty) widget.session.liveOrder(p['id']),
      ]);
      if (!mounted || _denied || _offline) return;
      if (p.isNotEmpty) {
        final fresh = checked.last;
        if (fresh['version'] != p['version'] ||
            fresh['revision'] != p['revision'] ||
            fresh['id'] != p['id'] ||
            fresh['incident_id'] != widget.incidentId ||
            !(fresh['actions'] as List).contains('edit')) {
          throw const _Validation(
            'Закупка изменилась. Вернитесь к карточке и проверьте новую версию.',
          );
        }
      }
      final next =
          await api.get('/purchases/incident/${widget.incidentId}') as _Json;
      if (!mounted || _denied || _offline) return;
      if (next['id'] != widget.incidentId) {
        throw const _Validation('Инцидент недоступен. Откройте смету снова.');
      }
      setState(() {
        _blocked = null;
        _review = _signature(next) == _signature(_source!) ? null : next;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _blocked = error is _Validation ? error.message : financeError(error);
      });
    }
  }

  void _acceptChanges() {
    final next = _review!;
    _edit(() {
      _source = next;
      _review = null;
      houses = {for (final h in _rows(next['houses'])) h['id']: h['name']};
      if (!houses.containsKey(house)) house = null;
      if (object != null) {
        final selected = _rows(next['objects'])
            .where((o) => o['key'] == object && o['house_id'] == house)
            .firstOrNull;
        if (selected == null) {
          object = null;
        } else {
          name = selected['name'];
        }
      }
      if (houses.length <= 1 || house == null) split = false;
      if (next['both'] != true) direction = 'uk';
    });
  }

  Future<_Json> _incident() async {
    final local = <String, dynamic>{
      'id': widget.incidentId,
      'title': 'Описание ремонта',
      'local_only': true,
    };
    _Json data;
    if (_pending) {
      await _verifyRestore();
      data = local;
    } else {
      try {
        data =
            await api.get('/purchases/incident/${widget.incidentId}') as _Json;
      } catch (error) {
        if (!_offline ||
            _denied ||
            p.isNotEmpty ||
            error is DioException &&
                const [401, 403, 404].contains(error.response?.statusCode)) {
          rethrow;
        }
        await _verifyRestore();
        data = local;
      }
    }
    if (!mounted) return data;
    houses = {for (final h in _rows(data['houses'])) h['id']: h['name']};
    final saved = await _draft.restore(
      context,
      _verifyRestore,
      pendingKey: !_pending && _localUuid != null
          ? _draftKey(widget.session, 'estimate', 0, p, localUuid: _localUuid)
          : null,
    );
    if (!mounted) return data;
    if (saved != null) {
      _requestId = saved['request_id'];
      items
        ..clear()
        ..addAll(_rows(saved['items']));
      _unfinished = saved['line'];
      house = saved['house'];
      object = saved['object'];
      name = saved['name'];
      direction = saved['direction'];
      reason = saved['reason'];
      supplier = saved['supplier'];
      offer = saved['offer'];
      date = saved['date'];
      consequences = saved['consequences'];
      source = saved['source'];
      urgent = saved['urgent'];
      split = saved['split'];
      shares
        ..clear()
        ..addAll({
          for (final entry in (saved['shares'] as _Json).entries)
            int.parse(entry.key): entry.value as String,
        });
      if (data['local_only'] != true &&
          object != null &&
          !_rows(
            data['objects'],
          ).any((item) => item['key'] == object && item['house_id'] == house)) {
        object = null;
      }
    }
    if (house == null && houses.length == 1 && object == null) {
      house = houses.keys.first;
    }
    _source = data;
    return data;
  }

  Future<void> _line([int? index]) async {
    final result = await _open<_Json>(
      context,
      _LineEditor(
        widget.session,
        index == null ? null : items[index],
        pending: _unfinished?['fields'],
        onEdit: (fields) {
          _unfinished = {'index': index, 'fields': fields};
          _draft.changed();
        },
      ),
    );
    if (!mounted) return;
    if (result == null) {
      setState(() {});
      return;
    }
    _edit(() {
      _unfinished = null;
      if (index == null) {
        items.add(result);
      } else {
        items[index] = result;
      }
    });
  }

  Future<_Json> _save() async {
    if (_pending || _offline || _source?['local_only'] == true) {
      await _draft.flush(force: true);
      throw const _Validation(
        'Отправка доступна после синхронизации инцидента.',
      );
    }
    if (_denied || _blocked != null || _review != null) {
      throw const _Validation('Проверьте изменения перед отправкой.');
    }
    if (houses.isNotEmpty &&
        !houses.containsKey(house) &&
        !(object ?? '').startsWith('equipment:')) {
      throw const _Validation('Выберите дом из инцидента.');
    }
    if (name.trim().isEmpty) {
      throw const _Validation('Выберите или опишите объект ремонта.');
    }
    if (_sum(items) == null || !items.any((i) => i['kind'] == 'item')) {
      throw const _Validation('Добавьте позиции с положительным общим итогом.');
    }
    if (reason.trim().isEmpty) {
      throw const _Validation('Обоснуйте закупку для заявления.');
    }
    final allocations = <_Json>[];
    if (split) {
      var total = 0;
      for (final id in houses.keys) {
        final value = shares[id]?.trim() ?? '';
        if (value.isEmpty) continue;
        final percent = int.tryParse(value);
        if (percent == null || percent <= 0 || percent > 100) {
          throw const _Validation(
            'Для каждого участвующего дома укажите целое число процентов от 1 до 100.',
          );
        }
        total += percent;
        allocations.add({'house_id': id, 'percent': percent});
      }
      if (total != 100 || !allocations.any((a) => a['house_id'] == house)) {
        throw const _Validation(
          'Распределите ровно 100% и включите основной дом.',
        );
      }
    }
    final data = {
      'incident_id': widget.incidentId,
      'house_id': house,
      'object_key': object,
      'object_name': name.trim(),
      'direction': direction,
      'allocations': allocations,
      'items': [
        for (final item in items) {...item}..remove('amount_cents'),
      ],
      'reason': reason.trim(),
      'supplier': supplier.trim().isEmpty ? 'На выборе' : supplier.trim(),
      'offer_until': offer.isEmpty ? null : offer,
      'needed_on': date,
      'urgent': urgent,
      'consequences': consequences,
      'requested_source': source,
      'related_id': widget.relatedId ?? p['related_id'],
      'duplicate_reason': p['duplicate_reason'] ?? '',
    };
    await _draft.flush(force: true);
    if (!mounted) throw const _Validation('Форма закрыта.');
    await _verify();
    if (!mounted) throw const _Validation('Форма закрыта.');
    final current =
        await api.get('/purchases/incident/${widget.incidentId}') as _Json;
    final active = _rows(current['houses']).map((h) => h['id']).toSet();
    if (!mounted ||
        _offline ||
        _denied ||
        _blocked != null ||
        _review != null ||
        _signature(current) != _signature(_source!) ||
        current['id'] != widget.incidentId ||
        (current['closed'] == true && p.isEmpty) ||
        (house != null && !active.contains(house)) ||
        allocations.any((a) => !active.contains(a['house_id'])) ||
        (object != null &&
            !_rows(current['objects']).any(
              (item) => item['key'] == object && item['house_id'] == house,
            ))) {
      throw const _Validation(
        'Инцидент изменился. Откройте смету заново и проверьте объект.',
      );
    }
    final result = p.isEmpty
        ? await api.post('/purchases', {...data, 'request_id': _requestId})
        : await api.put('/purchases/${p['id']}', {
            ...data,
            'version': p['version'],
          });
    final confirmed = _confirmedOrder(result, expectedId: p['id']);
    await _draft.clear();
    return confirmed;
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(api, _liveUpdate);
    if (_denied) {
      return Scaffold(
        appBar: AppBar(),
        body: FinanceSyncBar(api: api),
      );
    }
    return FutureBuilder<_Json>(
      future: _load,
      builder: (context, snap) {
        final incident = _source ?? snap.data;
        if (incident == null) {
          if (ModalRoute.isCurrentOf(context) == false) {
            return const SizedBox.shrink();
          }
          return Scaffold(
            appBar: AppBar(),
            body: _Loading(
              snap.error,
              () => setState(() {
                _load = _incident();
              }),
              api: api,
            ),
          );
        }
        final equipment =
            incident['both'] == true &&
            _rows(incident['objects']).any((i) => i['house_id'] == null);
        final objects = <String, String>{
          for (final obj in _rows(incident['objects']))
            if (obj['house_id'] == house) obj['key']: obj['name'],
        };
        final total = _sum(items);
        return _FormPage(
          _pending
              ? 'Черновик сметы'
              : 'Смета · инцидент № ${widget.incidentId}',
          [
            FinanceSyncBar(
              api: api,
              keys: [
                '/context',
                if (!_pending) '/purchases/incident/${widget.incidentId}',
                if (p['id'] != null) '/purchases/${p['id']}',
              ],
            ),
            _DraftNotice(_draft),
            if (_pending)
              const _Hint(
                'Инцидент ещё не синхронизирован. После синхронизации снова откройте его и проверьте черновик. Заявление не отправлено.',
              )
            else if (_offline)
              const _Hint(
                'Можно продолжить ввод. Для отправки сметы нужна связь с сервером.',
              ),
            if (_blocked != null) ...[
              _Hint(_blocked!, warning: true),
              TextButton(
                onPressed: _liveUpdate,
                child: const Text('Проверить изменения'),
              ),
            ] else if (_review != null) ...[
              _Hint(
                _review!['closed'] == true
                    ? 'Инцидент закрыт. Проверьте незавершённые работы.'
                    : 'Инцидент изменился. Обновите список домов и проверьте объект перед отправкой.',
                warning: true,
              ),
              OutlinedButton(
                onPressed: _acceptChanges,
                child: const Text('Обновить данные инцидента'),
              ),
            ],
            _Section(incident['title'] ?? 'Объект ремонта', [
              if (incident['closed'] == true)
                const _Hint(
                  'Инцидент закрыт. Проверьте поручения с бухгалтером.',
                  warning: true,
                ),
              if (widget.relatedId != null)
                Text('Доплата по закупке № ${widget.relatedId}'),
              if (houses.isNotEmpty)
                _Choice<int>(
                  'Основной дом',
                  house ?? (equipment ? 0 : null),
                  {...houses, if (equipment) 0: 'Оборудование РСО'},
                  (v) => _edit(() {
                    if (house != v) {
                      house = v == 0 ? null : v;
                      object = null;
                      name = '';
                      split = false;
                    }
                  }),
                ),
              if (objects.isNotEmpty)
                _Choice<String>(
                  'Объект ремонта',
                  object ?? '',
                  {...objects, '': 'Описать вручную'},
                  (v) => _edit(() {
                    object = v.isEmpty ? null : v;
                    name = objects[v] ?? '';
                  }),
                ),
              if (object == null)
                _Field(
                  'Объект, подъезд, номер',
                  name,
                  (v) => _edit(() => name = v),
                  key: ValueKey(house),
                  helper: 'Ручное описание нужно будет уточнить по реестру.',
                ),
              if (incident['both'] == true)
                _Choice<String>(
                  'Направление',
                  direction,
                  _directions,
                  (v) => _edit(() => direction = v),
                ),
              if (houses.length > 1 && house != null) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: split,
                  title: const Text('Разделить расходы между домами'),
                  subtitle: split
                      ? Text(
                          'Распределено ${houses.keys.fold<int>(0, (sum, id) => sum + (int.tryParse(shares[id]?.trim() ?? '') ?? 0))}% из 100%. Включите основной дом.',
                        )
                      : null,
                  onChanged: (v) => _edit(() => split = v),
                ),
                if (split)
                  for (final h in houses.entries)
                    _Field(
                      '${h.value} · %',
                      shares[h.key],
                      (v) => _edit(() => shares[h.key] = v),
                      numeric: true,
                      key: ValueKey('share-${h.key}'),
                    ),
              ],
            ], icon: Icons.apartment),
            _Section('Позиции · ${items.length}', [
              if (items.isEmpty && _unfinished == null)
                const _Hint(
                  'Добавьте товар или услугу. Для доставки и скидки используйте отдельные строки.',
                  icon: Icons.playlist_add_rounded,
                )
              else if (_unfinished == null)
                const Text(
                  'Нажмите на позицию, чтобы изменить количество или цену.',
                ),
              for (final (index, line) in items.indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_lineName(line)),
                  subtitle: Text(_lineText(line)),
                  onTap: _unfinished == null ? () => _line(index) : null,
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Убрать позицию',
                    onPressed: _unfinished == null
                        ? () => _edit(() => items.removeAt(index))
                        : null,
                  ),
                ),
              if (_unfinished != null) ...[
                OutlinedButton(
                  onPressed: () => _line(_unfinished!['index']),
                  child: const Text('Продолжить незавершённую позицию'),
                ),
                TextButton(
                  onPressed: () => _edit(() => _unfinished = null),
                  child: const Text('Отменить ввод позиции'),
                ),
              ] else if (items.length < 100)
                OutlinedButton.icon(
                  onPressed: _line,
                  icon: const Icon(Icons.add),
                  label: const Text('Добавить позицию'),
                ),
              const Text(
                'Для разных сроков оплаты или поставщиков создайте отдельные закупки.',
              ),
            ], icon: Icons.inventory_2_outlined),
            _Section('Заявление', [
              _Field(
                'Обоснование и дополнения',
                reason,
                (v) => _edit(() => reason = v),
                lines: 3,
                helper:
                    'Сумму и перечень позиций приложение добавит автоматически.',
              ),
              _Field(
                'Поставщик',
                supplier,
                (v) => _edit(() => supplier = v),
                helper: 'Пустое поле означает «На выборе».',
              ),
              _Date(
                'Предложение до',
                offer,
                (v) => _edit(() => offer = v),
                optional: true,
              ),
              _Field(
                'Предлагаемый источник оплаты',
                source,
                (v) => _edit(() => source = v),
                helper:
                    'Например, касса участка. Источник утвердит согласующий.',
              ),
              _Date(
                'Нужно к',
                date,
                (v) => _edit(() => date = v),
                first: widget.session.today,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Срочно'),
                value: urgent,
                onChanged: (v) => _edit(() => urgent = v),
              ),
              _Field(
                'Последствия задержки',
                consequences,
                (v) => _edit(() => consequences = v),
                lines: 2,
                helper: urgent
                    ? 'Что произойдёт, если отложить покупку?'
                    : null,
              ),
              if (!_pending)
                const _Hint(
                  'После сохранения проверьте заявление, приложите предложение и отправьте директору.',
                ),
            ], icon: Icons.description_outlined),
          ],
          'Составить заявление',
          _pending ||
                  _offline ||
                  _blocked != null ||
                  _review != null ||
                  incident['local_only'] == true ||
                  _unfinished != null ||
                  incident['closed'] == true && p.isEmpty
              ? null
              : _save,
          info: _unfinished != null
              ? 'Завершите ввод позиции'
              : total == null
              ? 'Добавьте товар или услугу'
              : 'Итого ${formatMoney(total)}',
        );
      },
    );
  }
}

class _LineEditor extends StatefulWidget {
  const _LineEditor(
    this.session,
    this.line, {
    required this.onEdit,
    this.pending,
  });
  final _Json? pending;
  final ValueChanged<_Json> onEdit;
  final _Session session;
  final _Json? line;
  @override
  State<_LineEditor> createState() => _LineEditorState();
}

class _LineEditorState extends State<_LineEditor>
    with FinanceLiveState<_LineEditor> {
  FinanceApi get api => widget.session.api;
  int? _lastPrice;
  bool _catalogChanged = false;
  String? _priceNote;
  late final _Json line = widget.line ?? {};
  late int? id = line['catalog_id'];
  late String kind = line['kind'] ?? 'item';
  late String name = line['name'] ?? '';
  late String unit = line['unit'] ?? 'шт';
  late String model = line['model'] ?? '';
  late String sku = line['sku'] ?? '';
  late String category = line['category'] ?? '';
  late String quantity = _quantity(line['quantity_milli'] ?? 1000);
  late String price = line.isEmpty ? '' : _rubles(line['price_cents']);
  late String reason = line['reason'] ?? '';
  late bool tax = line['tax_included'] ?? true;
  int _revision = 0;

  Future<void> _refreshItem() async {
    final selected = id;
    final revision = _revision;
    if (selected == null ||
        financeIsOffline(api) ||
        financeSyncFor(api)?.denied == true) {
      setState(() {});
      return;
    }
    final rows = _rows(await api.get('/purchases/catalog', query: {'q': name}));
    if (!mounted ||
        selected != id ||
        revision != _revision ||
        financeIsOffline(api)) {
      return;
    }
    final current = rows.where((row) => row['id'] == selected).firstOrNull;
    final int? latest = current?['actual_cents'] ?? current?['approved_cents'];
    setState(() {
      _catalogChanged =
          current == null ||
          current['name'] != name ||
          current['unit'] != unit ||
          (current['model'] ?? '') != model ||
          (current['sku'] ?? '') != sku;
      if (_lastPrice != null && latest != null && latest != _lastPrice) {
        _priceNote =
            'Цена в каталоге изменилась на ${formatMoney(latest)}. Проверьте введённую цену.';
      }
      _lastPrice = latest;
    });
  }

  @override
  void initState() {
    super.initState();
    final pending = widget.pending;
    if (pending == null) return;
    id = pending['id'];
    kind = pending['kind'];
    name = pending['name'];
    unit = pending['unit'];
    model = pending['model'];
    sku = pending['sku'];
    category = pending['category'];
    quantity = pending['quantity'];
    price = pending['price'];
    reason = pending['reason'];
    tax = pending['tax'];
  }

  void _edit(VoidCallback apply) {
    setState(apply);
    widget.onEdit({
      'id': id,
      'kind': kind,
      'name': name,
      'unit': unit,
      'model': model,
      'sku': sku,
      'category': category,
      'quantity': quantity,
      'price': price,
      'reason': reason,
      'tax': tax,
    });
  }

  Future<void> _pick() async {
    final item = await _open<_Json>(context, _Catalog(widget.session));
    if (!mounted || item == null) return;
    _edit(() {
      id = item['id'];
      name = item['name'];
      unit = item['unit'];
      model = item['model'] ?? '';
      sku = item['sku'] ?? '';
      category = item['category'] ?? '';
      final last = item['actual_cents'] ?? item['approved_cents'];
      _lastPrice = last;
      _catalogChanged = false;
      _priceNote = null;
      price = last == null ? '' : _rubles(last);
      _revision++;
    });
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(api, _refreshItem);
    if (financeSyncFor(api)?.denied == true) {
      return Scaffold(
        appBar: AppBar(),
        body: FinanceSyncBar(api: api),
      );
    }
    final milli = _parseQuantity(quantity, unit);
    final cents = parseMoney(price);
    final amount = milli == null || cents == null
        ? null
        : _lineAmount({'quantity_milli': milli, 'kind': kind}, cents);
    return _FormPage(
      'Позиция сметы',
      [
        FinanceSyncBar(api: api),
        if (id != null && _catalogChanged)
          const _Hint(
            'Товар изменился. Выберите его заново или оставьте временную позицию.',
            warning: true,
          )
        else if (id != null && _priceNote != null)
          _Hint(_priceNote!),
        _Section('Что покупаем', [
          _Choice<String>(
            'Вид строки',
            kind,
            _kinds,
            (v) => _edit(() => kind = v),
            helper: switch (kind) {
              'discount' =>
                'Введите скидку без минуса. Она уменьшит итог сметы.',
              'extra' =>
                'Например, доставка. Сумма прибавится к стоимости товаров.',
              _ => 'Выберите товар из каталога или впишите название вручную.',
            },
          ),
          OutlinedButton.icon(
            onPressed: _pick,
            icon: const Icon(Icons.search),
            label: const Text('Найти в каталоге'),
          ),
          if (id != null) ...[
            Text(
              [name, model, sku, unit].where((s) => s.isNotEmpty).join(' · '),
            ),
            TextButton(
              onPressed: () => _edit(() => id = null),
              child: const Text('Заменить временной позицией'),
            ),
          ] else ...[
            _Field('Название', name, (v) => _edit(() => name = v)),
            _Field(
              'Модель и совместимость',
              model,
              (v) => _edit(() => model = v),
            ),
            _Field('Артикул', sku, (v) => _edit(() => sku = v)),
            _Field('Категория', category, (v) => _edit(() => category = v)),
            _Field(
              'Единица',
              unit,
              (v) => _edit(() => unit = v),
              length: 30,
              helper: 'Например, шт, м или кг.',
            ),
          ],
          _Field(
            'Количество',
            quantity,
            (v) => _edit(() => quantity = v),
            numeric: true,
            helper:
                'Для штучных товаров — целое число, для мерных — до трёх знаков после запятой.',
          ),
          _Field(
            'Цена за единицу',
            price,
            (v) => _edit(() => price = v),
            money: true,
            key: ValueKey('price-$_revision'),
            helper: 'Проверьте актуальность цены перед сохранением.',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: tax,
            title: const Text('Налоги включены в цену'),
            onChanged: (v) => _edit(() => tax = v),
          ),
          if (kind != 'item')
            _Field(
              'Основание',
              reason,
              (v) => _edit(() => reason = v),
              lines: 2,
              helper: kind == 'discount'
                  ? 'Где поставщик указал скидку?'
                  : 'Почему эти затраты нужны для ремонта?',
            ),
        ], icon: Icons.inventory_2_outlined),
      ],
      'Сохранить позицию',
      () async {
        if (id != null && _catalogChanged) {
          throw const _Validation('Выберите актуальную позицию каталога.');
        }
        if (name.trim().isEmpty || unit.trim().isEmpty) {
          throw const _Validation('Укажите товар и единицу измерения.');
        }
        if (kind != 'item' && reason.trim().isEmpty) {
          throw const _Validation(
            'Укажите основание скидки или дополнительных затрат.',
          );
        }
        if (milli == null) {
          throw const _Validation(
            'Проверьте количество для выбранной единицы.',
          );
        }
        if (amount == null || amount == 0) {
          throw const _Validation('Проверьте цену и итог строки.');
        }
        return {
          'catalog_id': id,
          'kind': kind,
          'name': name.trim(),
          'unit': unit.trim(),
          'model': model,
          'sku': sku,
          'category': category,
          'quantity_milli': milli,
          'price_cents': cents,
          'tax_included': tax,
          'reason': reason,
        };
      },
      info: amount == null ? null : 'Сумма строки ${formatMoney(amount)}',
    );
  }
}

class _Catalog extends StatefulWidget {
  const _Catalog(this.session, {this.choose = true});
  final _Session session;
  final bool choose;
  @override
  State<_Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<_Catalog> with FinanceLiveState<_Catalog> {
  FinanceApi get api => widget.session.api;
  String _query = '';
  late Future<dynamic> _search = _fetch();

  Future<dynamic> _fetch() =>
      widget.session.api.get('/purchases/catalog', query: {'q': _query.trim()});
  void _reload() {
    setState(() {
      _search = _fetch();
    });
  }

  Future<void> _refreshCatalog() async {
    if (financeSyncFor(api)?.denied == true || financeIsOffline(api)) {
      setState(() {});
      return;
    }
    _reload();
    await _search;
  }

  Future<void> _add() async {
    final item = await _open<_Json>(context, _NewProduct(widget.session));
    if (!mounted || item == null) return;
    if (widget.choose) {
      Navigator.pop(context, item);
    } else {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(api, _refreshCatalog);
    if (financeSyncFor(api)?.denied == true) {
      return Scaffold(
        appBar: AppBar(),
        body: FinanceSyncBar(api: api),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Каталог товаров'),
        actions: [
          if (widget.session.can('finance.manage'))
            IconButton(
              onPressed: _add,
              tooltip: 'Новый товар',
              icon: const Icon(Icons.add),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                onChanged: (v) => _query = v,
                onSubmitted: (_) => _reload(),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: 'Поиск по каталогу',
                  hintText: 'Товар или артикул',
                  suffixIcon: IconButton(
                    tooltip: 'Найти',
                    onPressed: _reload,
                    icon: const Icon(Icons.search),
                  ),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder(
                future: _search,
                builder: (_, snap) {
                  final rows = _rows(snap.data);
                  return CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: FinanceSyncBar(
                          api: api,
                          keys: [
                            financeReadKey(
                              '/purchases/catalog',
                              query: {'q': _query.trim()},
                            ),
                          ],
                        ),
                      ),
                      if (rows.isNotEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: _Hint(
                              widget.choose
                                  ? 'Выберите позицию, затем сверьте цену с предложением поставщика.'
                                  : 'Ищите по названию, модели, артикулу или категории. Цены показаны на дату закупки.',
                            ),
                          ),
                        ),
                      if (!snap.hasData)
                        SliverFillRemaining(
                          hasScrollBody: true,
                          child: _Loading(snap.error, _reload),
                        )
                      else if (rows.isEmpty)
                        SliverToBoxAdapter(
                          child: PurchaseEmpty(
                            'Товары не найдены',
                            widget.choose
                                ? 'Вернитесь в смету и введите название вручную.'
                                : 'Попробуйте часть названия или артикул.',
                          ),
                        )
                      else
                        SliverList.builder(
                          itemCount: rows.length,
                          itemBuilder: (_, i) {
                            final row = rows[i];
                            return ListTile(
                              trailing: widget.choose
                                  ? const Icon(Icons.chevron_right_rounded)
                                  : null,
                              title: Text(_lineName(row)),
                              subtitle: Text(
                                [
                                  [row['category'], row['unit']]
                                      .whereType<String>()
                                      .where((s) => s.isNotEmpty)
                                      .join(' · '),
                                  if (row['approved_cents'] != null)
                                    'Согласовано ${formatMoney(row['approved_cents'])} · ${_day(row['approved_on'])}',
                                  if (row['actual_cents'] != null)
                                    'Куплено ${formatMoney(row['actual_cents'])} · ${_day(row['actual_on'])}',
                                ].join('\n'),
                              ),
                              onTap: widget.choose
                                  ? () => Navigator.pop(context, row)
                                  : null,
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewProduct extends StatefulWidget {
  const _NewProduct(this.session);
  final _Session session;
  @override
  State<_NewProduct> createState() => _NewProductState();
}

class _NewProductState extends State<_NewProduct>
    with FinanceLiveState<_NewProduct> {
  FinanceApi get api => widget.session.api;
  final _values = <String, String>{'unit': 'шт'};
  String? _blocked;

  Future<void> _check() async {
    if (financeSyncFor(api)?.denied == true || financeIsOffline(api)) {
      setState(() {});
      return;
    }
    try {
      await _verifyAccess(widget.session, 'finance.manage');
      if (mounted) setState(() => _blocked = null);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _blocked = error is _Validation ? error.message : financeError(error);
      });
    }
  }

  Future<_Json> _save() async {
    if ((_values['name'] ?? '').trim().isEmpty ||
        _values['unit']!.trim().isEmpty) {
      throw const _Validation('Укажите название и единицу измерения.');
    }
    await _verifyAccess(widget.session, 'finance.manage');
    if (!mounted ||
        financeIsOffline(api) ||
        financeSyncFor(api)?.denied == true) {
      throw const _Validation(
        'Для добавления товара нужно подключение к серверу.',
      );
    }
    return await api.post('/purchases/catalog', _values);
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(api, _check);
    if (financeSyncFor(api)?.denied == true) {
      return Scaffold(
        appBar: AppBar(),
        body: FinanceSyncBar(api: api),
      );
    }
    return _FormPage(
      'Новый товар',
      [
        FinanceSyncBar(api: api),
        if (financeIsOffline(api))
          const _Hint(
            'Для добавления товара в каталог нужна сеть. В смете можно использовать временную позицию.',
          ),
        if (_blocked != null) ...[
          _Hint(_blocked!, warning: true),
          TextButton(onPressed: _check, child: const Text('Проверить доступ')),
        ],
        _Section('Каталог', [
          const Text(
            'Укажите название и единицу измерения. Модель и артикул помогут отличить похожие товары.',
          ),
          for (final entry in const {
            'name': 'Название',
            'model': 'Модель',
            'sku': 'Артикул',
            'unit': 'Единица',
            'category': 'Категория',
          }.entries)
            _Field(
              entry.value,
              _values[entry.key],
              (v) => _values[entry.key] = v,
              length: entry.key == 'unit' ? 30 : 250,
            ),
        ], icon: Icons.inventory_2_outlined),
      ],
      'Добавить в каталог',
      financeIsOffline(api) || _blocked != null ? null : _save,
    );
  }
}
