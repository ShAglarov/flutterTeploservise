part of 'staff.dart';

class _Editor extends StatefulWidget {
  const _Editor({
    required this.scope,
    required this.data,
    required this.desk,
    required this.verb,
    required this.close,
  });
  final AdvanceScope scope;
  final _Row data, desk;
  final String verb;
  final ValueChanged<bool> close;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> with AdvanceEditor<_Editor> {
  final form = GlobalKey<FormState>();
  late final _Row fields;
  late final AdvanceScope initial;
  bool saving = false;
  bool revealAccount = false;
  String? error;
  String get verb => widget.verb;
  int get version => widget.data['version'] ?? 0;
  bool get changed {
    if (verb == 'exception' || verb == 'resolution') {
      return initial.purchase?['version'] != widget.scope.purchase?['version'];
    }
    if (verb == 'policy') {
      return widget.desk['policy']?['version'] != version ||
          widget.desk['policy']?['assignment_token'] !=
              widget.data['assignment_token'];
    }
    final a = verb == 'authority';
    final item = _rows(widget.desk[a ? 'authorities' : 'accounts'])
        .where(
          (r) =>
              r['user_id'] == fields['user_id'] &&
              (!a || r['role'] == fields['role']),
        )
        .firstOrNull;
    return (item?['version'] ?? 0) != version;
  }

  @override
  void initState() {
    super.initState();
    initial = widget.scope;
    fields = {
      'active': true,
      'role': 'buyer',
      'confirmed': false,
      ...widget.data,
    };
    if (fields['limit_cents'] != null) {
      fields['amount'] = _money(fields['limit_cents']).split('₽').first.trim();
    }
    for (final name in ['holidays', 'workdays']) {
      fields[name] = (fields[name] as List? ?? []).join(', ');
    }
  }

  List<String> _dates(String name) => fields[name]
      .toString()
      .trim()
      .split(RegExp(r'[,\s]+'))
      .where((s) => s.isNotEmpty)
      .toList();
  _Row _body() {
    final f = fields;
    final mandate = verb == 'authority' || f['deputy_id'] != null;
    final target = {'version': version, 'user_id': f['user_id']};
    final terms = {
      'starts_on': f['starts_on'],
      'ends_on': f['ends_on'],
      'department': f['department'] ?? '',
      'limit_cents': parseMoney(f['amount'] ?? ''),
    };
    return switch (verb) {
      'policy' => {
        'version': version,
        if (mandate) ...terms,
        if (f['assignment_token'] != null)
          'assignment_token': f['assignment_token'],
        for (final k in [
          'basis',
          'director_id',
          'deputy_id',
          'mode',
          'accounting',
          'bank_enabled',
          'budget_rule',
          'open_rule',
          'overdue_rule',
        ])
          k: f[k],
        for (final k in _days.keys) k: int.parse(f[k].toString()),
        for (final k in ['holidays', 'workdays']) k: _dates(k),
      },
      'authority' => {
        ...target,
        ...terms,
        'basis': f['basis'],
        'role': f['role'],
        'active': f['active'],
        if (f['role'] == 'buyer') 'contract_id': f['contract_id'],
      },
      'resolution' => {
        for (final k in ['basis', 'ends_on', 'file_id', 'confirmed', 'user_id'])
          k: f[k],
      },
      'revoke' => target,
      'account' || 'verify' => {
        'version': version,
        'account': f['account'],
        'bic': f['bic'],
        'confirmed': f['confirmed'],
        if (verb == 'verify') 'user_id': f['user_id'] else 'bank': f['bank'],
      },
      _ => {'reason': f['reason']},
    };
  }

  Future<void> _submit() async {
    if (saving || changed || !form.currentState!.validate()) return;
    if (verb == 'resolution' && fields['file_id'] == null) {
      setState(() => error = 'Прикрепите подписанное решение.');
      return;
    }
    if (['account', 'verify', 'resolution'].contains(verb) &&
        fields['confirmed'] != true) {
      setState(() => error = 'Подтвердите проверку по документу.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final command = widget.scope.purchase != null ? initial : widget.scope;
      await command.command('staff.$verb', _body());
      if (mounted) widget.close(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = _error(e);
        });
      }
    }
  }

  Future<void> _attach() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final id = await initial.upload('order');
      if (mounted && id != null) fields['file_id'] = id;
    } catch (e) {
      if (mounted) error = _error(e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  bool _validDate(String d) =>
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d) &&
      DateTime.tryParse(d)?.toIso8601String().split('T').first == d;
  Widget _field(
    String k,
    String label, {
    String? hint,
    bool optional = false,
    int? digits,
    bool day = false,
    bool dates = false,
  }) {
    final numeric = digits != null || _days.containsKey(k);
    return TextFormField(
      key: ValueKey(k),
      initialValue: fields[k]?.toString() ?? '',
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        helperMaxLines: 4,
        suffixIcon: k == 'account'
            ? IconButton(
                tooltip: revealAccount ? 'Скрыть номер' : 'Показать номер',
                onPressed: () => setState(() => revealAccount = !revealAccount),
                icon: Icon(
                  revealAccount
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              )
            : null,
        errorMaxLines: 3,
      ),
      enabled: !saving,
      obscureText: k == 'account' && !revealAccount,
      enableIMEPersonalizedLearning: false,
      enableSuggestions: false,
      autocorrect: false,
      keyboardType: numeric
          ? TextInputType.number
          : k == 'amount'
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      inputFormatters: numeric
          ? [FilteringTextInputFormatter.digitsOnly]
          : null,
      onChanged: (v) => fields[k] = v.trim(),
      validator: (v) {
        final t = v?.trim() ?? '';
        if (t.isEmpty) return optional ? null : 'Заполните поле';
        if (day && !_validDate(t)) return 'Укажите дату в формате ГГГГ-ММ-ДД';
        if (k == 'ends_on' && t.compareTo(fields['starts_on'] ?? '') < 0) {
          return 'Проверьте последовательность дат';
        }
        if (dates && !_dates(k).every(_validDate)) {
          return 'Проверьте даты в списке';
        }
        if (digits != null && t.length != digits) return 'Нужно $digits цифр';
        if (k == 'amount' && (parseMoney(t) ?? 0) <= 0) {
          return 'Укажите рубли и копейки';
        }
        if (_days.containsKey(k) && (int.tryParse(t) ?? 366) > 365) {
          return 'От 0 до 365 дней';
        }
        return null;
      },
    );
  }

  Widget _select(
    String key,
    String label,
    Map<dynamic, String> choices, {
    bool optional = false,
  }) {
    final value = fields[key];
    return DropdownButtonFormField<dynamic>(
      key: ValueKey('$key/$value'),
      initialValue: choices.containsKey(value) ? value : null,
      isExpanded: true,
      itemHeight: null,
      decoration: InputDecoration(labelText: label, errorMaxLines: 3),
      items: [
        if (optional)
          const DropdownMenuItem(value: 0, child: Text('Без назначения')),
        for (final e in choices.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: saving
          ? null
          : (v) => setState(() {
              fields[key] = v == 0 ? null : v;
              if (key == 'role') fields['user_id'] = null;
              if (key == 'role' || key == 'user_id') {
                fields['contract_id'] = null;
              }
              if (key == 'director_id' && v == fields['deputy_id']) {
                fields['deputy_id'] = null;
              }
            }),
      validator: (_) => value == null && optional
          ? null
          : choices.containsKey(value)
          ? null
          : choices.isEmpty
          ? 'Сначала назначьте сотруднику нужное право'
          : 'Сделайте выбор',
    );
  }

  Widget _confirm(String key, String title) => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    value: fields[key] == true,
    onChanged: saving ? null : (v) => setState(() => fields[key] = v == true),
    title: Text(title),
  );
  Map<int, String> _people(String permission, {int? exclude}) => {
    for (final r in _rows(widget.desk['staff']))
      if (r[permission] == true && r['id'] != exclude) r['id']: r['name'],
  };
  List<Widget> _terms() => [
    _field('starts_on', 'Действует с', day: true, hint: 'ГГГГ-ММ-ДД'),
    _field(
      'ends_on',
      'Действует по',
      day: true,
      hint: 'Включительно, ГГГГ-ММ-ДД',
    ),
    _field(
      'amount',
      'Лимит, ₽',
      hint: verb == 'authority' && fields['role'] == 'buyer'
          ? 'Включая прежний невозвращённый остаток.'
          : 'На всю сумму поручения.',
    ),
    _field(
      'department',
      'Подразделение',
      optional: true,
      hint: 'Оставьте пустым для всех подразделений.',
    ),
  ];
  List<Widget> _policy() => [
    _heading(context, 'Правила организации'),
    const Text(
      'Руководитель и заместитель общие с обычными закупками. Утвердите положение отдельно.',
    ),
    _select('director_id', 'Руководитель', _people('approve')),
    _select(
      'deputy_id',
      'Заместитель',
      _people('approve', exclude: fields['director_id']),
      optional: true,
    ),
    if (_rows(widget.desk['staff']).any(
      (person) =>
          person['ordinary_approve'] == false &&
          [fields['director_id'], fields['deputy_id']].contains(person['id']),
    ))
      const Text(
        'У выбранного сотрудника нет согласования обычных закупок. Если используете их, назначьте это право отдельно.',
      ),
    if (fields['deputy_id'] != null) ..._terms(),
    _field(
      'basis',
      'Основание',
      hint: 'Реквизиты утверждённого положения и документа о замещении.',
    ),
    _select('accounting', 'Учёт', {
      'commercial': 'Коммерческий',
      'budget': 'Бюджетный',
    }),
    if (fields['accounting'] == 'budget')
      const Text('Стандартный комплект не заменяет бюджетные формы.'),
    _select('mode', 'Основание выдачи', {
      'order': 'Приказ',
      'application': 'Заявление получателя',
    }),
    _confirm('bank_enabled', 'Разрешить перевод на проверенный счёт'),
    _heading(context, 'Ограничения'),
    _select('open_rule', 'Открытый аванс', _rules),
    _select('overdue_rule', 'Просроченный аванс', _rules),
    _select(
      'budget_rule',
      'Превышение бюджета',
      Map.of(_rules)..remove('warn'),
    ),
    _heading(context, 'Рабочие дни'),
    const Text('Ноль означает день события. Укажите сроки в рабочих днях.'),
    for (final e in _days.entries) _field(e.key, e.value),
    _field(
      'holidays',
      'Дополнительные выходные',
      optional: true,
      dates: true,
      hint: 'Даты ГГГГ-ММ-ДД через запятую.',
    ),
    _field(
      'workdays',
      'Рабочие выходные',
      optional: true,
      dates: true,
      hint: 'Например, рабочие субботы в формате ГГГГ-ММ-ДД.',
    ),
  ];
  List<Widget> _authority() {
    final buyer = fields['role'] == 'buyer';
    final contracts = _rows(
      widget.desk['contracts'],
    ).where((r) => r['user_id'] == fields['user_id']);
    return [
      _heading(context, 'Полномочия сотрудника'),
      if (version == 0) ...[
        _select('role', 'Роль', {
          'buyer': 'Получатель',
          'approver': 'Согласующий',
        }),
        _select('user_id', 'Сотрудник', _people(buyer ? 'buy' : 'approve')),
      ] else ...[
        Text(
          '${_name(widget.desk, fields['user_id'])} · ${buyer ? 'Получатель' : 'Согласующий'}',
        ),
        _confirm('active', 'Полномочия действуют'),
      ],
      if (buyer && fields['user_id'] != null && fields['active'] == true) ...[
        const Text(
          'Для ГПХ выберите действующий договор. Срок полномочий должен укладываться в срок договора.',
        ),
        _select(
          'contract_id',
          'Договор',
          {for (final c in contracts) c['id']: _contract(c)},
          optional:
              contracts.isEmpty || contracts.any((r) => r['kind'] == 'staff'),
        ),
      ],
      ..._terms(),
      _field(
        'basis',
        'Основание',
        hint: 'Например, номер и дата приказа или доверенности.',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final selecting = verb == 'account';
    return _box([
      Form(
        key: form,
        child: _stack([
          if (verb == 'policy')
            ..._policy()
          else if (verb == 'authority')
            ..._authority()
          else if (verb == 'resolution') ...[
            _heading(context, 'Разовое назначение'),
            const Text(
              'Полномочие действует только для этой заявки. Изменение сметы потребует новой проверки.',
            ),
            _select('user_id', 'Согласующий', {
              for (final r in _rows(widget.desk['nominees']))
                r['id']: r['name'],
            }),
            _field(
              'basis',
              'Основание',
              hint: 'Кем принято решение, дата и номер протокола.',
            ),
            _field(
              'ends_on',
              'Действует по',
              day: true,
              hint: 'Включительно, ГГГГ-ММ-ДД',
            ),
            _action(
              fields['file_id'] == null
                  ? 'Прикрепить решение'
                  : 'Заменить вложение',
              Icons.attach_file,
              saving ? null : _attach,
            ),
            _confirm('confirmed', 'Проверены подпись, получатель и сумма'),
          ] else if (verb == 'exception') ...[
            _heading(context, 'Исключение по прежнему авансу'),
            const Text(
              'Решение останется в журнале. Личный лимит по-прежнему действует.',
            ),
            _field('reason', 'Обоснование решения'),
          ] else ...[
            _heading(context, _name(widget.desk, fields['user_id'])),
            if (verb == 'revoke')
              Text(
                'Отозвать счёт ${fields['mask']}? Переводы будут недоступны до нового выбора и проверки.',
              )
            else ...[
              Text(
                selecting
                    ? 'Введите реквизиты своего банковского счёта. Номер карты, коды и пароли не нужны. Смена счёта приостановит переводы до сверки.'
                    : 'Введите счёт и БИК из документа сотрудника. Система сверит их с его выбором ${fields['mask']}.',
              ),
              if (selecting) _field('bank', 'Название банка'),
              _field('account', 'Номер счёта', digits: 20, hint: '20 цифр'),
              _field('bic', 'БИК', digits: 9, hint: '9 цифр'),
              _confirm(
                'confirmed',
                selecting
                    ? 'Выбираю этот счёт для переводов'
                    : 'Проверены документ и получатель',
              ),
            ],
          ],
          if (changed)
            Text(
              verb == 'authority' && version == 0
                  ? 'Полномочие уже есть. Найдите сотрудника и измените его запись.'
                  : 'Данные изменились. Закройте форму и проверьте актуальную версию.',
            ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          FilledButton.icon(
            onPressed: saving || changed ? null : _submit,
            icon: const Icon(Icons.check),
            label: Text(
              saving
                  ? 'Сохранение…'
                  : switch (verb) {
                      'account' => 'Подтвердить выбор',
                      'verify' => 'Подтвердить сверку',
                      'revoke' => 'Подтвердить отзыв',
                      'resolution' => 'Подтвердить решение',
                      'exception' => 'Разрешить исключение',
                      _ => 'Сохранить',
                    },
            ),
          ),
          _action(
            'Отмена',
            Icons.close,
            saving ? null : () => widget.close(false),
          ),
        ]),
      ),
    ]);
  }
}
