part of 'obligations.dart';

class _Editor extends ConsumerStatefulWidget {
  const _Editor({
    required this.api,
    required this.data,
    required this.action,
    required this.kind,
    this.linkId,
  });
  final FinanceApi api;
  final _Map data;
  final String action, kind;
  final int? linkId;
  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor>
    with FinanceLiveState<_Editor> {
  final fields = <String, TextEditingController>{};
  final form = GlobalKey<FormState>();
  late int owner = widget.data['owner_id'] ?? widget.data['actor_id'];
  late String day = widget.data['due_on'] ?? widget.data['today'];
  late final String draftKey = _draftKey(widget.kind, widget.data['id']);
  late bool loading = terms || linking;
  String? error;
  bool saving = false, changed = false, draft = false, unreadable = false;
  String? previous, request;
  List<_Map> options = [];
  _Map? entry;
  bool get creating => widget.action == 'create';
  bool get terms => creating || widget.action == 'change';
  bool get linking => widget.action == 'link';
  String get source => creating ? _root : '$_root/${widget.data['id']}';
  String get title => creating
      ? widget.kind == 'incoming'
            ? 'Ожидаемое поступление'
            : 'Новое обязательство'
      : _titles[widget.action]!;
  bool get active =>
      mounted &&
      identical(widget.api, ref.read(financeApiProvider)) &&
      ref.read(permissionStateProvider).hasPermission('finance.read') &&
      ref.read(permissionStateProvider).hasPermission('finance.manage') &&
      financeSyncFor(widget.api)?.denied != true;
  TextEditingController field(String key) =>
      fields.putIfAbsent(key, TextEditingController.new);
  String read(String key) => field(key).text.trim();

  @override
  void initState() {
    super.initState();
    if (terms) {
      field('remind_days').text = '${widget.data['remind_days'] ?? 3}';
      _readDraft();
    }
    if (linking) _find();
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _readDraft() async {
    try {
      final draftData = await financeSyncFor(widget.api)?.readDraft(draftKey);
      if (!active || draftData == null) return;
      draft = true;
      if (draftData['version'] != widget.data['version']) {
        changed = true;
      }
      day = draftData['due_on'];
      owner = draftData['owner_id'];
      for (final key in [
        'remind_days',
        'contract',
        'recipient',
        'document',
        'basis',
        'reason',
      ]) {
        if (draftData[key] != null) field(key).text = '${draftData[key]}';
      }
      if (draftData['amount_cents'] != null) {
        field('amount').text = _amountText(draftData['amount_cents']);
      }
      request = draftData['request_id'];
      previous = jsonEncode({...draftData}..remove('request_id'));
    } catch (e) {
      unreadable = true;
      error =
          'Не удалось прочитать черновик. Закройте форму и попробуйте снова.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _find() async {
    final query = read('entry');
    final number = int.tryParse(query);
    if (query.isNotEmpty &&
        (number == null || number <= 0 || number > 2147483647)) {
      setState(() => error = 'Проверьте номер движения.');
      return;
    }
    setState(() {
      error = null;
      entry = null;
      loading = true;
      options = [];
    });
    try {
      final response =
          await widget.api.getFresh(
                '$source/entries',
                query: number == null ? null : {'entry_id': number},
              )
              as _Map;
      if (!active) return;
      if (response['version'] != widget.data['version']) {
        error = 'Запись изменилась. Вернитесь в реестр и проверьте остаток.';
        return;
      }
      options = _rows(response['items']);
      if (options.isEmpty) {
        error =
            'Подходящих движений нет. Сверьте номер, договор и свободный остаток в журнале.';
      }
    } catch (e) {
      error = financeError(e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _date() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(day),
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
      helpText: 'Срок по документу',
      cancelText: 'Отмена',
      confirmText: 'Готово',
    );
    if (active && date != null) {
      setState(() => day = date.toIso8601String().substring(0, 10));
    }
  }

  void _select(_Map option) {
    final max = widget.data['remaining_cents'] as int;
    final free = option['available_cents'] as int;
    setState(() {
      entry = option;
      field('amount').text = _amountText(max < free ? max : free);
    });
  }

  _Map _body() => {
    if (!creating) 'version': widget.data['version'],
    if (creating) ...{
      'kind': widget.kind,
      for (final key in ['recipient', 'contract', 'document', 'basis'])
        key: read(key),
    },
    if (terms) ...{
      'due_on': day,
      'owner_id': owner,
      'remind_days': int.parse(read('remind_days')),
    },
    if (creating || linking) 'amount_cents': parseMoney(read('amount')),
    if (linking) 'entry_id': entry!['entry_id'],
    if (widget.linkId != null) 'link_id': widget.linkId,
    if (!creating && !linking) 'reason': read('reason'),
  };

  Future<void> _save({bool discard = false}) async {
    if (loading || saving || !active) return;
    if (!discard &&
        (!form.currentState!.validate() || (linking && entry == null))) {
      return;
    }
    final api = widget.api;
    final sync = financeSyncFor(api);
    setState(() {
      saving = true;
      error = null;
    });
    var applied = false;
    try {
      if (discard) {
        await sync!.deleteDraft(draftKey);
        if (mounted && active) Navigator.pop(context, 'Черновик удалён.');
        return;
      }
      final body = _body();
      final intent = jsonEncode(body);
      if (request == null || previous != intent) request = const Uuid().v4();
      previous = intent;
      body['request_id'] = request;
      if (financeIsOffline(api)) {
        if (!terms) {
          error = 'Для сверки с журналом нужна сеть.';
          return;
        }
        await sync!.saveDraft(draftKey, body);
        if (mounted && active) {
          Navigator.pop(
            context,
            'Черновик на устройстве. После подключения проверьте его и сохраните.',
          );
        }
        return;
      }
      final fresh = await api.getFresh(source) as _Map;
      if (!active) return;
      if (fresh['organization_id'] != widget.data['organization_id'] ||
          fresh['actor_id'] != widget.data['actor_id'] ||
          fresh['can_manage'] != true) {
        error = _blocked;
        return;
      }
      if (!creating && fresh['version'] != widget.data['version']) {
        error =
            'Запись изменилась. Вернитесь в реестр и проверьте новую версию.';
        return;
      }
      if (financeIsOffline(api)) {
        error = 'Связь прервалась. Изменения не подтверждены.';
        return;
      }
      final result = await api.post(
        creating ? source : '$source/${widget.action}',
        body,
      );
      if (!active) return;
      if (result is! Map ||
          result['version'] == null ||
          financeIsOffline(api)) {
        error = 'Сервер не подтвердил изменение. Проверьте историю записи.';
        return;
      }
      applied = true;
      if (draft) await sync!.deleteDraft(draftKey);
      if (mounted && active) {
        Navigator.pop(
          context,
          'Сохранено в реестре. Движения денег не изменились.',
        );
      }
    } catch (e) {
      if (applied && mounted && active) {
        Navigator.pop(
          context,
          'Запись сохранена. Не удалось удалить локальный черновик.',
        );
      } else {
        error = financeError(e);
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _input(
    String key,
    String label, {
    String? hint,
    int limit = 180,
    bool numeric = false,
  }) => TextFormField(
    key: ValueKey('obligation-$key'),
    controller: field(key),
    enabled: !saving,
    maxLength: limit,
    keyboardType: numeric
        ? TextInputType.numberWithOptions(decimal: key == 'amount')
        : TextInputType.text,
    decoration: InputDecoration(
      labelText: label,
      helperText: hint,
      helperMaxLines: 5,
      errorMaxLines: 4,
      counterText: '',
    ),
    validator: (raw) {
      final value = raw?.trim() ?? '';
      if (value.isEmpty) return 'Заполните поле';
      if (key == 'amount') {
        final cents = parseMoney(value);
        if (cents == null || cents <= 0 || cents > 9000000000000000) {
          return 'Укажите сумму в рублях и копейках';
        }
        if (linking &&
            (cents > widget.data['remaining_cents'] ||
                cents > entry!['available_cents'])) {
          return 'Сумма больше доступного остатка';
        }
      }
      if (key == 'remind_days') {
        final days = int.tryParse(value);
        if (days == null || days < 0 || days > 90) {
          return 'Введите число от 0 до 90';
        }
      }
      return null;
    },
  );

  List<Widget> _terms() {
    final owners = _rows(widget.data['owners']);
    return [
      if (creating) ...[
        Text(
          widget.kind == 'incoming'
              ? 'До сверки поступление влияет только на сценарий прогноза.'
              : 'Укажите подтверждённый расход. Счета РСО, закупки и ведомости учитываются отдельно.',
        ),
        _input(
          'recipient',
          widget.kind == 'incoming' ? 'Плательщик' : 'Получатель',
        ),
        _input('contract', 'Договор', hint: 'Укажите номер и дату договора.'),
        _input(
          'document',
          'Документ',
          hint:
              'Например, счёт № 12 от 5 апреля. Для каждого периода нужен свой документ.',
        ),
        _input(
          'basis',
          'Основание',
          limit: 500,
          hint: 'Например, аренда офиса за апрель.',
        ),
        _input('amount', 'Сумма, ₽', numeric: true, limit: 24),
      ] else ...[
        Text(
          '${widget.data['document']} · остаток ${_rub(widget.data['remaining_cents'])}',
        ),
        _input('reason', 'Причина изменения', limit: 500),
      ],
      OutlinedButton.icon(
        onPressed: saving ? null : _date,
        icon: const Icon(Icons.event_outlined),
        label: Text('Срок · ${_day(day)}'),
      ),
      DropdownButtonFormField<int>(
        isExpanded: true,
        initialValue: owners.any((o) => o['id'] == owner) ? owner : null,
        decoration: const InputDecoration(labelText: 'Ответственный'),
        items: [
          for (final o in owners)
            DropdownMenuItem<int>(
              value: o['id'],
              child: Text(
                '${o['name']} · № ${o['id']}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: saving ? null : (value) => setState(() => owner = value!),
        validator: (value) => value == null ? 'Выберите ответственного' : null,
      ),
      _input(
        'remind_days',
        'Дней до срока',
        numeric: true,
        limit: 2,
        hint:
            'От 0 до 90. При нуле задача появится в день срока. Часы задаются в «Моих задачах».',
      ),
    ];
  }

  List<Widget> _entries() => [
    Text('${widget.data['recipient']} · ${widget.data['document']}'),
    Text(
      'Осталось ${_rub(widget.data['remaining_cents'])}. Выберите уже проведённую операцию. Списание или приход повторно не создаются.',
    ),
    TextField(
      controller: field('entry'),
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(
        labelText: 'Номер движения',
        helperText:
            'Номер есть в журнале. Без номера показаны последние подходящие операции.',
        helperMaxLines: 6,
      ),
      onSubmitted: (_) => _find(),
    ),
    OutlinedButton.icon(
      onPressed: loading || saving ? null : _find,
      icon: const Icon(Icons.search),
      label: const Text('Найти в журнале'),
    ),
    if (entry == null)
      for (final r in options)
        _Panel(
          onTap: () => _select(r),
          children: [
            Text('Движение № ${r['entry_id']} · ${_day(r['occurred_on'])}'),
            Text(
              [r['category'], r['document']].whereType<String>().join(' · '),
            ),
            Text(
              'Доступно ${_rub(r['available_cents'])} из ${_rub(r['amount_cents'])}',
            ),
          ],
        )
    else ...[
      Text(
        'Выбрано движение № ${entry!['entry_id']} · ${_day(entry!['occurred_on'])}',
      ),
      _input(
        'amount',
        'Зачесть, ₽',
        numeric: true,
        limit: 24,
        hint:
            'Доступно ${_rub(entry!['available_cents'])}. Можно зачесть часть суммы.',
      ),
      TextButton(
        onPressed: saving ? null : () => setState(() => entry = null),
        child: const Text('Выбрать другое движение'),
      ),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, () => setState(() => changed = true));
    final sync = financeSyncFor(widget.api);
    Widget content() {
      final offline = financeIsOffline(widget.api);
      return PopScope(
        canPop: !saving,
        child: Scaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 590),
                child: Form(
                  key: form,
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      FinanceSyncBar(api: widget.api),
                      if (loading) const LinearProgressIndicator(),
                      if (changed)
                        const _Info(
                          'Данные изменились. Сверьте актуальный срок и остаток перед сохранением.',
                        ),
                      if (draft)
                        const _Info(
                          'Открыт локальный черновик. Проверьте данные перед отправкой.',
                        ),
                      if (!loading && !unreadable)
                        _Panel(
                          children: [
                            if (terms)
                              ..._terms()
                            else if (linking)
                              ..._entries()
                            else ...[
                              Text(
                                '${widget.data['document']} · ${_rub(widget.data['amount_cents'])}',
                              ),
                              Text(
                                widget.action == 'cancel'
                                    ? 'Запись уйдёт из прогноза. Документ и история сохранятся.'
                                    : 'Остаток пересчитается. Движение в журнале останется на месте.',
                              ),
                              _input('reason', 'Основание', limit: 500),
                            ],
                            if (offline)
                              Text(
                                terms
                                    ? 'Черновик останется на устройстве до ручной проверки.'
                                    : 'Для этого действия нужна сеть.',
                              ),
                            if (draft)
                              TextButton.icon(
                                onPressed: saving
                                    ? null
                                    : () => _save(discard: true),
                                icon: const Icon(Icons.delete_outline),
                                label: const Text('Удалить черновик'),
                              ),
                            if (saving) const LinearProgressIndicator(),
                            FilledButton.icon(
                              onPressed:
                                  saving ||
                                      (linking && entry == null) ||
                                      (offline && !terms)
                                  ? null
                                  : _save,
                              icon: const Icon(Icons.check_rounded),
                              label: Text(
                                offline && terms
                                    ? 'Сохранить черновик'
                                    : terms
                                    ? 'Сохранить'
                                    : linking
                                    ? 'Подтвердить связь'
                                    : widget.action == 'unlink'
                                    ? 'Подтвердить снятие'
                                    : 'Подтвердить отмену',
                              ),
                            ),
                          ],
                        ),
                      if (error != null) _Info(error!, warning: true),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return sync == null
        ? content()
        : ListenableBuilder(listenable: sync, builder: (_, _) => content());
  }
}
