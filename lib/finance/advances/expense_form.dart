part of 'expense.dart';

void _edit(
  BuildContext context,
  AdvanceScope scope,
  String verb, {
  _Json? report,
  int? index,
}) {
  _privateRoute(
    context,
    _Action(scope: scope, verb: verb, report: report, index: index),
  );
}

class _Action extends StatefulWidget {
  const _Action({
    required this.scope,
    required this.verb,
    this.report,
    this.index,
  });
  final AdvanceScope scope;
  final String verb;
  final _Json? report;
  final int? index;
  @override
  State<_Action> createState() => _ActionState();
}

const _titles = {
  'submit': 'Авансовый отчёт',
  'zero': 'Закрытие без покупки',
  'receive': 'Расписка о приёме',
  'review': 'Проверка бухгалтером',
  'approve': 'Решение руководителя',
  'return': 'Замечания к отчёту',
  'refund': 'Возврат продавцу',
  'shortage': 'Недостача',
};

const _submitText = {
  'submit': 'Отправить на проверку',
  'zero': 'Сдать нулевой отчёт',
  'receive': 'Выдать расписку',
  'review': 'Сохранить проверку',
  'approve': 'Утвердить отчёт',
  'return': 'Вернуть мастеру',
  'refund': 'Подтвердить возврат',
  'shortage': 'Сохранить отметку',
};

class _ActionState extends State<_Action> with AdvanceEditor<_Action> {
  AdvanceScope get scope => widget.scope;
  _Json get p => scope.purchase!;
  _Json get report => widget.report ?? const {};
  List<_Json> get original => _rows(report['rows']);
  String get verb => widget.verb;
  String get today => scope.contextData['today'];
  int get balance => _int(scope.state['balance_cents']);
  final fields = <String, dynamic>{};
  final lines = <_Json>[];
  final indexes = <int>{};
  bool busy = false;
  String? error;
  String? draftStatus;
  FinanceVault? vault;
  Timer? timer;
  String get draftKey =>
      'report/${p['id']}/${p['revision']}/${report['id'] ?? 'new'}/${report['revision'] ?? _rows(scope.state['reports']).length}';
  bool get isSubmit => verb == 'submit';

  @override
  void initState() {
    super.initState();
    fields['reason'] = '';
    if (isSubmit) {
      fields['reason'] = report['reason'] ?? '';
      fields['final'] = report['final'] ?? true;
      if (widget.report != null) {
        for (final row in original) {
          lines.add(_initial(row, correction: true));
        }
      } else {
        for (final (index, item) in _rows(p['data']['items']).indexed) {
          lines.add(_initial(item, estimateIndex: index));
        }
        if (lines.isEmpty) lines.add(_initial({}));
      }
      _restore();
    }
    if (verb == 'review') {
      for (final row in original) {
        lines.add({
          'accepted': _decimal(
            row['review'] == null &&
                    !const {'lost', 'photo'}.contains(row['original'])
                ? _int(row['amount_cents'])
                : _int(row['accepted_cents']),
          ),
          'disputed': _decimal(_int(row['disputed_cents'])),
          'reason': row['review']?['reason'] ?? '',
          'note': row['review']?['note'] ?? '',
          'verified': false,
          'verification': row['review']?['verification'] ?? 'manual',
        });
      }
    }
    if (verb == 'shortage') {
      fields['amount'] = _decimal(balance);
    }
    if (verb == 'refund') {
      final item = original[widget.index!];
      fields.addAll({
        'date': today,
        'qty': _qty(item['qty']),
        'amount': _decimal(_int(item['accepted_cents'])),
        'direct': false,
      });
    }
  }

  _Json _initial(_Json item, {int? estimateIndex, bool correction = false}) {
    final fiscal = item['fiscal'];
    final cents = _int(item['receipt_cents']);
    return {
      'name': item['name'] ?? '',
      'unit': item['unit'] ?? 'шт.',
      'qty': _qty(item['qty'] ?? 1),
      'price': item['price_cents'] == null ? '' : _decimal(item['price_cents']),
      'kind': correction
          ? item['kind']
          : item['kind'] == 'service'
          ? 'service'
          : 'receipt',
      'material': item['material'] ?? item['kind'] != 'service',
      'date': item['date'] ?? p['data']['spent_on'] ?? today,
      'estimate_index': estimateIndex ?? item['estimate_index'],
      'original': item['original'] ?? 'photo',
      'original_to': item['original_to'] ?? '',
      'original_on': item['original_on'] ?? today,
      'seller': item['seller'] ?? '',
      'number': item['number'] ?? '',
      'contract': item['contract'] ?? '',
      'total': cents > 0 ? _decimal(cents) : '',
      'personal': _decimal(_int(item['personal_cents'])),
      'split': item['split'] == true,
      'vat': item['vat_cents'] == null ? '' : _decimal(item['vat_cents']),
      'file_id': item['file_id'],
      'supporting_file_ids': [...?item['supporting_file_ids'] as List?],
      'qr': fiscal?['fn'] == null
          ? ''
          : 't=${fiscal['time']}&s=${_decimal(cents).replaceAll(',', '.')}&fn=${fiscal['fn']}&i=${fiscal['fd']}&fp=${fiscal['fp']}&n=1',
    };
  }

  Future<void> _restore() async {
    try {
      final server = ProviderScope.containerOf(
        context,
        listen: false,
      ).read(serverManagerProvider).state.currentBaseUrl;
      final data = scope.contextData;
      vault = FinanceVault(
        scope: jsonEncode([
          'expense',
          server,
          data['organization_id'],
          data['user_id'],
        ]),
      );
      final draft = await vault!.read(draftKey);
      if (!mounted || draft == null || timer != null || busy) return;
      setState(() {
        fields.addAll(draft['fields'] as _Json);
        lines
          ..clear()
          ..addAll(_rows(draft['lines']));
        draftStatus =
            'Черновик восстановлен. Перед отправкой сверьте цены и документы.';
      });
    } catch (_) {
      if (mounted) {
        draftStatus =
            'Локальное хранилище недоступно. Не закрывайте форму до отправки.';
      }
    }
  }

  Future<void> _save() async {
    if (vault == null) return;
    try {
      await vault!.write(
        draftKey,
        jsonDecode(jsonEncode({'fields': fields, 'lines': lines})) as _Json,
      );
      if (mounted) {
        setState(() => draftStatus = 'Черновик сохранён на устройстве');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => draftStatus =
              'Черновик не сохранён. Проверьте доступ к хранилищу.',
        );
      }
    }
  }

  void _changed() {
    if (!mounted) return;
    setState(() => error = null);
    if (!isSubmit) return;
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 500), _save);
  }

  @override
  void dispose() {
    if (timer?.isActive == true) {
      timer?.cancel();
      unawaited(_save());
    }
    super.dispose();
  }

  Future<void> _remote(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await task();
    } catch (e) {
      if (mounted) setState(() => error = _error(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _upload(_Json row, {bool extra = false}) => _remote(() async {
    final id = await scope.upload('receipt');
    if (!mounted || id == null) return;
    if (extra) {
      final files = row['supporting_file_ids'] as List;
      if (!files.contains(id)) files.add(id);
    } else {
      row['file_id'] = id;
    }
    _changed();
  });

  void _scan(_Json row, bool fromPhoto) => _remote(() async {
    final data =
        await scope.api.post('/expense/qr', {
              'purchase_id': p['id'],
              if (fromPhoto) 'file_id': row['file_id'] else 'qr': row['qr'],
            })
            as _Json;
    if (!mounted) return;
    row.addAll({
      'date': data['date'],
      'number': data['number'],
      'total': _decimal(data['receipt_cents']),
      'qr': data['qr'],
      'scan': _int(row['scan']) + 1,
    });
    _changed();
    _message(
      context,
      'Проверьте дату, номер и итог по изображению. QR не подтверждает подлинность.',
    );
  });

  _Json _body() {
    final reason = (fields['reason'] as String).trim();
    final id = report['id'];
    switch (verb) {
      case 'submit':
      case 'zero':
        if (lines.isEmpty && reason.isEmpty) {
          throw const AdvanceException('Укажите причину нулевого отчёта.');
        }
        final details = [
          for (final (i, row) in lines.indexed) _submitted(row, i),
        ];
        return {
          'report_id': ?id,
          'rows': details,
          'reason': reason,
          'final': fields['final'] ?? true,
        };
      case 'receive':
        return {'report_id': id};
      case 'review':
        return {
          'report_id': id,
          'reason': reason,
          'rows': [
            for (final (i, row) in lines.indexed)
              _reviewed(row, original[i], i),
          ],
        };
      case 'return':
        if (reason.isEmpty) {
          throw const AdvanceException('Объясните, что исправить.');
        }
        return {
          'report_id': id,
          'reason': reason,
          'row_indexes': indexes.toList(),
        };
      case 'approve':
        return {'report_id': id, 'reason': reason};
      case 'shortage':
        if (reason.isEmpty) throw const AdvanceException('Укажите основание.');
        return {
          'amount_cents': _scaled(fields['amount'], 2),
          'reason': reason,
          'file_id': fields['file_id'],
        };
      case 'refund':
        if (fields['file_id'] == null ||
            reason.isEmpty ||
            (fields['number'] ?? '').trim().isEmpty) {
          throw const AdvanceException(
            'Нужны номер документа, причина и подтверждение возврата.',
          );
        }
        final direct = fields['direct'] == true;
        final entry = int.tryParse(fields['entry'] ?? '');
        if (direct && (fields['account'] == null || entry == null)) {
          throw const AdvanceException(
            'Выберите счёт и укажите номер записи журнала по выписке.',
          );
        }
        return {
          'report_id': id,
          'row_index': widget.index,
          'qty': _scaled(fields['qty'], 3) / 1000,
          'amount_cents': _scaled(fields['amount'], 2),
          'file_id': fields['file_id'],
          'number': fields['number'],
          'date': fields['date'],
          'reason': reason,
          if (direct) ...{'account_id': fields['account'], 'entry_id': entry},
        };
      default:
        throw const AdvanceException('Обновите заявку.');
    }
  }

  void _send() => _remote(() async {
    final body = _body();
    await scope.command('expense.${verb == 'zero' ? 'submit' : verb}', body);
    timer?.cancel();
    if (isSubmit && vault != null) {
      try {
        await vault!.remove(draftKey);
      } catch (_) {
        if (mounted) {
          _message(
            context,
            'Отчёт принят. Локальный черновик не удалось удалить.',
          );
        }
      }
    }
    if (mounted) Navigator.of(context).pop();
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_titles[verb]!)),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (busy) const LinearProgressIndicator(),
              Expanded(
                child: AbsorbPointer(
                  absorbing: busy,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        Text(
                          '${scope.state['number'] ?? ''} · ${p['data']['purpose']}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (isSubmit) ..._editor(),
                        if (verb == 'zero')
                          PurchaseNote(
                            'При отсутствии покупки верните остаток через кассу или банк. ${_balance(balance)}.',
                          ),
                        if (verb == 'review') ..._review(),
                        if (verb == 'receive')
                          PurchaseNote(
                            'Отчёт № ${report['number']} на ${_rub(report['amount_cents'])}. Мастер получит расписку. Суммы проверяются отдельно.',
                          ),
                        if (verb == 'approve') ...[
                          Text(
                            'К утверждению ${_rub(report['accepted_cents'])}',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          Text(
                            'Лимит поручения ${_rub(p['limit_cents'])}\nПосле решения · ${_balance(balance - _int(report['accepted_cents']))}',
                          ),
                          if (_int(scope.state['accepted_cents']) +
                                  _int(report['accepted_cents']) >
                              _int(p['limit_cents']))
                            PurchaseNote(
                              'Сверх лимита ${_rub(_int(scope.state['accepted_cents']) + _int(report['accepted_cents']) - _int(p['limit_cents']))}. Проверьте бюджет и укажите основание.',
                              warning: true,
                            ),
                          if ((report['deviations'] as List? ?? []).isNotEmpty)
                            PurchaseNote(
                              (report['deviations'] as List).join('\n'),
                              warning: true,
                            ),
                          if (report['reason'] != '')
                            Text('Пояснение мастера · ${report['reason']}'),
                          for (final row in original) ...[
                            Text('${row['name']}'),
                            _evidence(scope, row),
                          ],
                          const PurchaseNote(
                            'Утверждение проведёт принятый расход. Возмещение оформляется отдельно.',
                          ),
                        ],
                        if (verb == 'return') ...[
                          const Text(
                            'Выберите позиции для исправления или оставьте список пустым для всего отчёта.',
                          ),
                          for (final (i, row) in original.indexed)
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: indexes.contains(i),
                              title: Text(
                                '${i + 1}. ${row['name']} · ${_rub(row['amount_cents'])}',
                              ),
                              onChanged: (v) => setState(() {
                                if (v == true) {
                                  indexes.add(i);
                                } else {
                                  indexes.remove(i);
                                }
                              }),
                            ),
                        ],
                        if (verb == 'shortage') ...[
                          PurchaseNote(
                            'Остаток ${_rub(balance)}. Отметка не меняет сальдо и не удерживает деньги из зарплаты. Для снятия отметки укажите ноль и основание.',
                          ),
                          _field(
                            fields,
                            'amount',
                            'Недостача, ₽',
                            decimal: true,
                          ),
                          _button(
                            fields['file_id'] == null
                                ? 'Приложить акт'
                                : 'Заменить акт № ${fields['file_id']}',
                            Icons.attach_file,
                            () => _upload(fields),
                          ),
                        ],
                        if (verb == 'refund') ..._refund(),
                        if (verb != 'receive')
                          _field(fields, 'reason', switch (verb) {
                            'submit' => 'Пояснение мастера',
                            'review' => 'Заключение бухгалтера',
                            'approve' => 'Основание решения',
                            'return' => 'Что исправить',
                            _ => 'Причина',
                          }, multiline: true),
                        if (isSubmit && draftStatus != null)
                          Text(
                            draftStatus!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (error != null)
                Flexible(
                  flex: 0,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 95),
                    child: SingleChildScrollView(
                      child: PurchaseNote(error!, warning: true),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: _button(
                  _submitText[verb]!,
                  Icons.check,
                  busy ? null : _send,
                  primary: true,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _field(
    _Json data,
    String key,
    String title, {
    bool decimal = false,
    bool multiline = false,
    String? hint,
  }) => TextFormField(
    key: ValueKey('$key-${identityHashCode(data)}-${data['scan'] ?? 0}'),
    initialValue: data[key]?.toString() ?? '',
    maxLines: multiline ? null : 1,
    minLines: multiline ? 2 : 1,
    keyboardType: decimal
        ? const TextInputType.numberWithOptions(decimal: true)
        : multiline
        ? TextInputType.multiline
        : TextInputType.text,
    decoration: InputDecoration(
      labelText: title,
      helperText: hint,
      helperMaxLines: 5,
      border: const OutlineInputBorder(),
    ),
    onChanged: (value) {
      data[key] = value;
      _changed();
    },
  );

  Widget _check(_Json data, String key, String title) => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    value: data[key] == true,
    title: Text(title),
    onChanged: (value) {
      data[key] = value;
      _changed();
    },
  );

  Widget _choice(
    _Json data,
    String key,
    String title,
    Map<String, String> values,
  ) => DropdownButtonFormField<String>(
    key: ValueKey('$key-${identityHashCode(data)}-${data[key]}'),
    isExpanded: true,
    initialValue: data[key],
    decoration: InputDecoration(
      labelText: title,
      border: const OutlineInputBorder(),
    ),
    items: [
      for (final option in values.entries)
        DropdownMenuItem(
          value: option.key,
          child: Text(
            option.value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: (v) {
      data[key] = v;
      _changed();
    },
  );
}
