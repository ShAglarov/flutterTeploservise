part of 'expense.dart';

// Convert decimal strings directly to kopecks / thousandths. No binary money rounding.
int _scaled(dynamic text, int digits) {
  final value = (text ?? '').toString().trim().replaceAll(',', '.');
  final parts = value.split('.');
  if (value.length > 16 ||
      !RegExp(r'^[0-9]+(?:\.[0-9]+)?$').hasMatch(value) ||
      (parts.length > 1 && parts[1].length > digits)) {
    throw AdvanceException(
      digits == 2
          ? 'Сумму укажите в рублях с точностью до копейки.'
          : 'Количество укажите с точностью до тысячных.',
    );
  }
  final result = int.tryParse(
    parts.first + (parts.length == 1 ? '' : parts[1]).padRight(digits, '0'),
  );
  if (result == null || result > 1000000000000) {
    throw const AdvanceException('Проверьте размер суммы или количества.');
  }
  return result;
}

int _amount(_Json line) {
  final qty = _scaled(line['qty'], 3);
  final price = _scaled(line['price'], 2);
  if (price > 0 && qty > 1000000000000000 ~/ price) {
    throw const AdvanceException('Сумма позиции слишком велика.');
  }
  return (qty * price + 500) ~/ 1000;
}

int? _preview(_Json line) {
  try {
    return _amount(line);
  } on AdvanceException {
    return null;
  }
}

_Json _submitted(_Json row, int i) {
  final amount = _amount(row);
  final lost = row['original'] == 'lost';
  if (amount <= 0 ||
      [
        'name',
        'unit',
        'date',
        if (!lost) ...['seller', 'number'],
      ].any((key) => (row[key] ?? '').trim().isEmpty)) {
    throw AdvanceException(
      'Строка ${i + 1}. Проверьте товар, количество, цену и реквизиты документа.',
    );
  }
  if (!lost && row['file_id'] == null) {
    throw AdvanceException(
      'Строка ${i + 1}. Прикрепите чек или другой документ.',
    );
  }
  final personal = _scaled(row['personal'] == '' ? '0' : row['personal'], 2);
  final total = row['total'] == '' ? amount : _scaled(row['total'], 2);
  if (amount + personal > total) {
    throw AdvanceException(
      'Строка ${i + 1}. Личные товары и заявленная часть превышают итог.',
    );
  }
  return {
    for (final key in [
      'name',
      'unit',
      'kind',
      'seller',
      'number',
      'date',
      'original',
      'file_id',
      'supporting_file_ids',
      'estimate_index',
      'contract',
      'split',
      'qr',
    ])
      key: row[key],
    'qty': _scaled(row['qty'], 3) / 1000,
    'price_cents': _scaled(row['price'], 2),
    'material': row['kind'] != 'service' && row['material'] == true,
    'amount_cents': amount,
    'receipt_cents': total,
    'personal_cents': personal,
    if (row['vat'] != '') 'vat_cents': _scaled(row['vat'], 2),
    if (row['original'] == 'paper') ...{
      'original_to': row['original_to'],
      'original_on': row['original_on'],
    },
  };
}

_Json _reviewed(_Json data, _Json row, int i) {
  final accepted = _scaled(data['accepted'], 2);
  final disputed = _scaled(data['disputed'], 2);
  final rejected = _int(row['amount_cents']) - accepted - disputed;
  if (rejected < 0) {
    throw AdvanceException('Строка ${i + 1}. Сумма превышает заявленную.');
  }
  if (accepted > 0 && data['verified'] != true) {
    throw AdvanceException('Строка ${i + 1}. Подтвердите проверку документов.');
  }
  if ((rejected > 0 || disputed > 0) && data['reason'].trim().isEmpty) {
    throw AdvanceException(
      'Строка ${i + 1}. Укажите причину отклонения или спора.',
    );
  }
  return {
    'accepted_cents': accepted,
    'disputed_cents': disputed,
    for (final key in ['reason', 'verification', 'verified', 'note'])
      key: data[key],
  };
}

extension _Rows on _ActionState {
  List<Widget> _editor() {
    final amounts = lines.map(_preview);
    final total = amounts.contains(null)
        ? null
        : amounts.fold<int>(0, (sum, v) => sum + (v ?? 0));
    return [
      if (report['return_reason'] != null)
        PurchaseNote('${report['return_reason']}', warning: true),
      if (total != null) ...[
        Text(
          'Расходы ${_rub(total)}',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        PurchaseNote(
          'Предварительно · ${_balance(balance - total)}. Окончательный расчёт после проверки и утверждения.',
        ),
      ],
      if (scope.state['report_due'] != null &&
          today.compareTo(scope.state['report_due']) > 0)
        PurchaseNote(
          'Срок подачи истёк ${_date(scope.state['report_due'])}. Укажите причину опоздания.',
          warning: true,
        ),
      const Text(
        'Проверьте цены и количество по чеку. При покупке от имени организации проверьте доверенность и реквизиты покупателя.',
      ),
      for (final (i, row) in lines.indexed)
        Card(
          key: ObjectKey(row),
          margin: EdgeInsets.zero,
          child: ExpansionTile(
            title: Text(
              '${i + 1}. ${row['name'] == '' ? 'Новая позиция' : row['name']}',
            ),
            subtitle: Text(
              _preview(row) == null ? 'Проверьте сумму' : _rub(_preview(row)),
            ),
            initiallyExpanded: i == 0 || row['new'] == true,
            maintainState: true,
            childrenPadding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: _row(row, i),
              ),
            ],
          ),
        ),
      Wrap(
        runSpacing: 8,
        spacing: 8,
        children: [
          _button(
            'Добавить позицию',
            Icons.add,
            lines.length >= 100
                ? null
                : () {
                    lines.add(_initial({})..['new'] = true);
                    _changed();
                  },
          ),
          if (lines.length > 1)
            _button(
              'Один чек на все позиции',
              Icons.copy_all,
              () => _copyReceipt(),
            ),
        ],
      ),
      _check(fields, 'final', 'Окончательный отчёт'),
      if (fields['final'] != true)
        const Text('После утверждения можно сдать следующий отчёт.'),
      const Text(
        'Поясните замену товара, покупку вне срока, утрату документа или перерасход.',
      ),
    ];
  }

  Future<void> _copyReceipt() async {
    final source = lines.first;
    if (source['file_id'] == null || source['total'] == '') {
      _message(context, 'В первой позиции укажите файл и полный итог чека.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Применить первый чек ко всем позициям?'),
        content: const Text(
          'Реквизиты чеков и прикреплённые документы остальных строк будут заменены.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Применить'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    for (final target in lines.skip(1)) {
      for (final key in [
        'kind',
        'seller',
        'date',
        'number',
        'original',
        'original_to',
        'original_on',
        'total',
        'personal',
        'file_id',
        'qr',
        'split',
        'contract',
      ]) {
        target[key] = source[key];
      }
      target['supporting_file_ids'] = [
        ...source['supporting_file_ids'] as List,
      ];
      target['scan'] = _int(target['scan']) + 1;
    }
    _changed();
  }

  List<Widget> _row(_Json row, int index) {
    final id = row['file_id'];
    final extra = row['supporting_file_ids'] as List;
    return [
      if ((report['row_indexes'] as List? ?? []).contains(index))
        const PurchaseNote('Исправьте эту позицию', warning: true),
      _field(row, 'name', 'Что купили'),
      _field(row, 'unit', 'Единица измерения'),
      _field(row, 'qty', 'Количество', decimal: true),
      _field(row, 'price', 'Цена за единицу, ₽', decimal: true),
      if (_preview(row) != null)
        Text(
          'Заявлено ${_rub(_preview(row))}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      _choice(row, 'kind', 'Вид документа', _kinds),
      if (row['kind'] != 'service')
        _check(row, 'material', 'Учитывать как материал'),
      _button(
        id == null ? 'Прикрепить документ' : 'Заменить файл № $id',
        Icons.attach_file,
        () => _upload(row),
      ),
      if (id != null)
        _button(
          'Прочитать QR на фото',
          Icons.qr_code_scanner,
          () => _scan(row, true),
        ),
      if (row['kind'] == 'receipt') ...[
        _field(
          row,
          'qr',
          'Текст QR, если есть',
          hint: 'Вставьте данные чека или считайте QR с фотографии.',
        ),
        if (row['qr'] != '')
          _button('Заполнить из QR', Icons.qr_code, () => _scan(row, false)),
        if (row['scan'] != null)
          const Text('Сверьте дату, номер и итог с оригиналом.'),
      ],
      _field(row, 'seller', 'Продавец'),
      _field(row, 'date', 'Дата покупки · ГГГГ-ММ-ДД'),
      _field(row, 'number', 'Номер документа'),
      _field(
        row,
        'total',
        'Полная сумма чека, ₽',
        decimal: true,
        hint: 'Для одной позиции можно оставить пустым.',
      ),
      _field(row, 'personal', 'Из них личные покупки, ₽', decimal: true),
      _field(
        row,
        'vat',
        'НДС по позиции, ₽',
        decimal: true,
        hint: 'При наличии',
      ),
      _check(row, 'split', 'Чек распределён по нескольким отчётам'),
      _choice(row, 'original', 'Подлинник', _originals),
      if (row['original'] == 'paper') ...[
        _field(row, 'original_to', 'Кому передан оригинал'),
        _field(row, 'original_on', 'Когда передан · ГГГГ-ММ-ДД'),
      ],
      if (row['original'] == 'lost' || row['original'] == 'photo')
        const PurchaseNote(
          'Запросите дубликат или передайте оригинал бухгалтеру. Одного фото для признания расхода недостаточно.',
        ),
      for (final file in extra)
        _button('Убрать приложение № $file', Icons.remove_circle_outline, () {
          extra.remove(file);
          _changed();
        }),
      _button(
        'Приложить подтверждение',
        Icons.note_add_outlined,
        extra.length >= 10 ? null : () => _upload(row, extra: true),
      ),
      _field(
        row,
        'contract',
        'ИНН и номер договора',
        hint: 'При оплате наличными по договору с поставщиком',
      ),
      _button('Удалить позицию', Icons.delete_outline, () {
        lines.removeAt(index);
        _changed();
      }),
    ];
  }

  List<Widget> _review() => [
    const PurchaseNote(
      'Сверьте фискальные данные в сервисе ФНС при наличии доступа. Зафиксируйте способ и результат проверки.',
    ),
    if (report['reason'] != '') Text('Пояснение мастера · ${report['reason']}'),
    if ((report['deviations'] as List? ?? []).isNotEmpty)
      PurchaseNote((report['deviations'] as List).join('\n'), warning: true),
    if (original.isEmpty)
      const Text(
        'Нулевой отчёт. Проверьте причину и документы возврата денег.',
      ),
    for (final (i, row) in original.indexed) ...[
      PurchaseHeading(
        '${i + 1}. ${row['name']} · ${_rub(row['amount_cents'])}',
      ),
      _evidence(scope, row),
      _field(lines[i], 'accepted', 'Принять, ₽', decimal: true),
      _field(
        lines[i],
        'disputed',
        'Оставить на рассмотрении, ₽',
        decimal: true,
      ),
      Text(_rejected(row, lines[i])),
      _field(lines[i], 'reason', 'Причина отказа или спора'),
      _choice(lines[i], 'verification', 'Способ проверки', _methods),
      _field(
        lines[i],
        'note',
        'Результат сверки',
        multiline: true,
        hint: 'Обязательно при совпадении чеков и альтернативных документах',
      ),
      _check(lines[i], 'verified', 'Документ и сумма проверены'),
      const Divider(),
    ],
  ];

  String _rejected(_Json row, _Json line) {
    try {
      final rest =
          _int(row['amount_cents']) -
          _scaled(line['accepted'], 2) -
          _scaled(line['disputed'], 2);
      return rest >= 0
          ? 'Отклонить ${_rub(rest)}'
          : 'Превышение ${_rub(-rest)}';
    } on AdvanceException {
      return 'Проверьте суммы';
    }
  }

  List<Widget> _refund() {
    final item = original[widget.index!];
    final banks = _rows(
      scope.contextData['accounts'],
    ).where((a) => a['kind'] == 'bank');
    return [
      PurchaseHeading('${item['name']} · ${_rub(item['accepted_cents'])}'),
      const PurchaseNote(
        'Вернуть можно только неиспользованный товар у покупателя. Если деньги получил мастер, их нужно сдать отдельно.',
      ),
      _field(fields, 'qty', 'Вернуть, ${item['unit']}', decimal: true),
      _field(fields, 'amount', 'Сумма возврата, ₽', decimal: true),
      _field(fields, 'date', 'Дата возврата · ГГГГ-ММ-ДД'),
      _field(fields, 'number', 'Номер документа возврата'),
      _button(
        fields['file_id'] == null
            ? 'Прикрепить документ'
            : 'Заменить файл № ${fields['file_id']}',
        Icons.attach_file,
        () => _upload(fields),
      ),
      if (scope.can('advance.bank'))
        _check(fields, 'direct', 'Продавец вернул на счёт организации'),
      if (fields['direct'] == true) ...[
        DropdownButtonFormField<int>(
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Счёт организации'),
          initialValue: fields['account'],
          items: [
            for (final bank in banks)
              DropdownMenuItem<int>(
                value: bank['id'],
                child: Text(bank['name']),
              ),
          ],
          onChanged: (v) {
            fields['account'] = v;
            _changed();
          },
        ),
        _field(
          fields,
          'entry',
          'Номер записи журнала',
          hint: 'Входящее зачисление, сверенное с выпиской',
        ),
      ] else
        const Text('Получатель возврата — мастер'),
    ];
  }
}
