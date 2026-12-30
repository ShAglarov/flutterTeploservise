part of 'records.dart';

class _RecordDetail extends StatefulWidget {
  const _RecordDetail({
    super.key,
    required this.data,
    required this.scope,
    required this.onOpen,
    required this.onEdit,
    required this.onRelated,
  });
  final AdvanceJson data;
  final AdvanceScope scope;
  final Future<void> Function([int? id, int? version]) onOpen;
  final VoidCallback onEdit;
  final ValueChanged<String> onRelated;

  @override
  State<_RecordDetail> createState() => _RecordDetailState();
}

class _RecordDetailState extends State<_RecordDetail> {
  AdvanceJson get data => widget.data;
  AdvanceScope get scope => widget.scope;
  String? _failure;
  bool _busy = false;

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await task();
    } catch (e) {
      if (mounted) setState(() => _failure = _error(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _act(String verb) async {
    if (verb == 'revise') {
      widget.onEdit();
      return;
    }
    final result = await showDialog<AdvanceJson>(
      context: context,
      builder: (_) => _ActionDialog(scope: scope, verb: verb, data: data),
    );
    if (!mounted || result == null) return;
    await _run(() async {
      await scope.command(
        'records.$verb',
        {'record_id': data['id'], 'version': data['version'], ...result},
        purchaseId: data['purchase_id'],
        version: data['purchase_version'],
      );
      if (mounted) await widget.onOpen(data['id']);
    });
  }

  void _save(String format) {
    final gis = format == 'gis';
    final ext = gis
        ? (_list(data['attachments']).isEmpty ? 'xlsx' : 'zip')
        : format;
    _run(
      () => scope.api.save(
        '/records/${data["id"]}/${gis ? "gis" : "print"}',
        '${gis ? "GIS" : "Pulse"}-${data["id"]}-v${data["version"]}.$ext',
        query: {'version': data['version'], if (!gis) 'fmt': format},
      ),
    );
  }

  Widget _file(AdvanceJson file, String title) {
    final ext = switch (file['mime']) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'application/pdf' => 'pdf',
      _ => 'docx',
    };
    return TextButton.icon(
      onPressed: _busy
          ? null
          : () => _run(
              () => scope.api.save(
                '/files/${file["id"]}',
                'Pulse-${data["id"]}-${file["id"]}.$ext',
              ),
            ),
      icon: const Icon(Icons.file_download_outlined),
      label: Text('$title · ${file["name"]}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final versions = _list(data['versions']);
    final current =
        versions.isEmpty || versions.first['version'] == data['version'];
    final actions = List<String>.from(data['actions'] ?? []);
    final missing = List<String>.from(data['missing'] ?? []);
    final links = _list(data['links']);
    final needCase =
        data['purchase_id'] != null &&
        scope.purchase?['id'] != data['purchase_id'];
    final act = data['kind'] == 'act';
    final evidence = data['evidence'] as AdvanceJson? ?? {};
    final today = scope.contextData['today']?.toString() ?? '';
    const labels = {
      'sender': 'Отправитель',
      'recipient': 'Адресат',
      'source_number': 'Номер отправителя',
      'house': 'Дом',
      'incident': 'Инцидент',
      'contract': 'Договор',
      'contractor': 'Исполнитель работ',
      'performer': 'Представитель исполнителя',
      'contractor_authority': 'Основание исполнителя',
      'customer': 'Заказчик',
      'council': 'Совет дома',
      'representative': 'Представитель заказчика',
      'authority': 'Основание полномочий',
      'copies': 'Экземпляров',
      'method': 'Согласованный способ',
      'basis': 'Правило срока',
      'resolution': 'Резолюция',
      'executor': 'Исполнитель',
      'approver': 'Согласовал',
      'signer': 'Подписант',
      'storage': 'Хранение оригинала',
      'custodian': 'Ответственный за хранение',
      'channel': 'Канал',
      'delay': 'Причина просрочки',
      'refusal': 'Отказ',
      'customer_signer': 'Подпись заказчика',
      'dispute': 'Причина проверки',
      'change_reason': 'Основание редакции',
    };
    const dates = {
      'source_date': 'Дата отправителя',
      'contract_start': 'Начало договора',
      'contract_end': 'Окончание договора',
      'contract_due': 'Срок по договору',
      'authority_until': 'Полномочия до',
      'issue_due': 'Оформить до',
      'send_due': 'Направить до',
      'signed_on': 'Подписано',
      'sent_on': 'Отправлено',
      'received_on': 'Получено',
      'review_due': '10 дней · ответ до',
      'silence_due': '30 дней · окончание срока',
      'accepted_on': 'Принято',
      'refused_on': 'Отказ получен',
      'deemed_on': 'Считается оформленным с',
      'response_due': 'Ответить до',
      'due_date': 'Текущий срок',
    };
    const files = {
      'original_id': 'Подписанный оригинал',
      'dispatch_id': 'Подтверждение отправки',
      'receipt_id': 'Подтверждение получения',
      'refusal_id': 'Мотивированный отказ',
      'accepted_id': 'Экземпляр заказчика',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(data['title'], style: theme.textTheme.titleLarge),
        Text(
          '${data["number"] ?? "Без номера"}  ·  ${_date(data["date"])}  ·  Редакция ${data["version"]}',
        ),
        const SizedBox(height: 8),
        Text(
          data['status_label'],
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        if (!current)
          TextButton(
            onPressed: () => widget.onOpen(data['id']),
            child: const Text('Открыть текущую редакцию'),
          ),
        if (data['procedure'] == '761')
          const _Notice(
            'Форма № 761/пр · два экземпляра. Сроки 10 и 30 дней отсчитываются от подтверждённого получения.',
          ),
        if (data['subject'] != '')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(data['subject'], style: theme.textTheme.titleMedium),
          ),
        if ((data['text'] ?? '') != '')
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: SelectableText(data['text']),
          ),
        for (final f in labels.entries)
          if ((data[f.key] ?? '') != '')
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${f.value} — ${data[f.key]}'),
            ),
        for (final x in _list(data['lines']))
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_date(x["date"])}  ·  ${x["name"]}',
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    '${x["qty"]} ${x["unit"]}  ·  ${x["price"] == null ? "по смете" : "цена ${x["price"]} ₽"}',
                  ),
                  Text(_money(x['amount_cents'])),
                ],
              ),
            ),
          ),
        if (data['amount_cents'] != null)
          Text(
            'Итого ${_money(data["amount_cents"])}',
            style: theme.textTheme.titleMedium,
          ),
        const SizedBox(height: 10),
        for (final f in dates.entries)
          if (data[f.key] != null)
            Text(
              '${f.value}  ·  ${_date(data[f.key])}',
              style: f.key == 'due_date'
                  ? theme.textTheme.titleSmall?.copyWith(
                      color: today.compareTo(data[f.key]) > 0
                          ? theme.colorScheme.error
                          : theme.colorScheme.primary,
                    )
                  : null,
            ),
        if (missing.isNotEmpty)
          _Notice(
            'Для регистрации заполните или проверьте\n${missing.join("\n")}',
            error: true,
          ),
        if (_failure != null) _Notice(_failure!, error: true),
        if (_busy) const LinearProgressIndicator(),
        if (needCase)
          FilledButton(
            onPressed: () => Navigator.pushNamed(
              context,
              '/finance/advances/${data["purchase_id"]}',
              arguments: {'section': 'records', 'record_id': data['id']},
            ),
            child: Text('Открыть в заявке № ${data["purchase_id"]}'),
          )
        else if (current) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final action in actions)
                FilledButton.tonal(
                  onPressed:
                      _busy || (action == 'register' && missing.isNotEmpty)
                      ? null
                      : () => _act(action),
                  child: Text(_actions[action] ?? 'Подтвердить'),
                ),
            ],
          ),
          if (data['number'] != null)
            Wrap(
              spacing: 8,
              children: [
                if (data['direction'] == 'incoming')
                  TextButton(
                    onPressed: () => widget.onRelated('reply'),
                    child: const Text('Подготовить ответ'),
                  ),
                if (data['incident_id'] != null)
                  TextButton(
                    onPressed: () => widget.onRelated('gis'),
                    child: const Text('Ответ ГИС'),
                  ),
                TextButton(
                  onPressed: () => widget.onRelated('director'),
                  child: const Text('Письмо директору'),
                ),
                if (act)
                  TextButton(
                    onPressed: () => widget.onRelated('remarks'),
                    child: const Text('Акт замечаний'),
                  ),
                if (data['status'] == 'refused')
                  TextButton(
                    onPressed: () => widget.onRelated('act'),
                    child: const Text('Исправленный акт'),
                  ),
              ],
            ),
        ],
        const Divider(),
        Text('Скачать редакцию', style: theme.textTheme.titleMedium),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final e in const {
              'docx': 'Word',
              'pdf': 'PDF',
              'gis': 'Файл ГИС',
            }.entries)
              if (e.key != 'gis' || data['can_gis'] == true)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _save(e.key),
                  icon: const Icon(Icons.download_outlined),
                  label: Text(e.value),
                ),
          ],
        ),
        if (data['type'] == 'gis')
          const _Notice(
            'Выгрузка не отправляет ответ и не закрывает обращение. В шаблоне ГИС отключена автоматическая отправка.',
          ),
        if (data['returned_word'] != null)
          _file(data['returned_word'], 'Возвращённая редакция'),
        for (final a in _list(data['attachments'])) _file(a, 'Приложение'),
        for (final f in files.entries)
          if (evidence[f.key] != null) _file(evidence[f.key], f.value),
        if (links.isNotEmpty) ...[
          const Divider(),
          Text('Связанные документы', style: theme.textTheme.titleMedium),
          for (final link in links)
            TextButton(
              onPressed: () => widget.onOpen(link['id']),
              child: Text(
                '${link["title"]} · ${link["number"] ?? "Черновик"} · ${link["status"]}',
              ),
            ),
        ],
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('История изменений (${versions.length})'),
          children: [
            for (final v in versions)
              ListTile(
                title: Text('№ ${v["version"]} · ${_date(v["date"])}'),
                subtitle: Text(
                  '${_actions[v["action"]] ?? v["action"]} · сотрудник № ${v["actor_id"]}${v["reason"] == null ? "" : "\n${v["reason"]}"}',
                ),
                onTap: () => widget.onOpen(data['id'], v['version']),
              ),
          ],
        ),
      ],
    );
  }
}

class _ActionDialog extends StatefulWidget {
  const _ActionDialog({
    required this.scope,
    required this.verb,
    required this.data,
  });
  final AdvanceScope scope;
  final String verb;
  final AdvanceJson data;
  @override
  State<_ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<_ActionDialog> {
  final AdvanceJson _fields = {};
  bool _uploading = false;
  String? _failure;
  @override
  void initState() {
    super.initState();
    if (widget.verb == 'resolve') _fields['due_date'] = widget.data['due_date'];
    if (widget.verb == 'send') _fields['channel'] = widget.data['method'];
    if (const {
      'sign',
      'send',
      'receive',
      'accept',
      'refuse',
    }.contains(widget.verb)) {
      _fields['date'] = widget.scope.contextData['today'];
    }
  }

  Future<void> _attach() async {
    setState(() {
      _uploading = true;
      _failure = null;
    });
    try {
      final id = await widget.scope.upload('record');
      if (mounted && id != null) _fields['file_id'] = id;
    } catch (e) {
      if (mounted) _failure = _error(e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Widget _field(String key, String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextFormField(
      initialValue: _fields[key],
      decoration: InputDecoration(labelText: label),
      onChanged: (v) => _fields[key] = v.trim(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final verb = widget.verb;
    final proof = _fields.containsKey('date');
    final special = widget.data['procedure'] == '761';
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
      scrollable: true,
      title: Text(_actions[verb]!),
      content: SizedBox(
        width: 430,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.data['subject']),
            if (verb == 'register')
              const Text('Документ получит номер в реестре организации.'),
            if (verb == 'approve')
              const Text(
                'Подтвердите проверку текста, полномочий и приложений.',
              ),
            if (verb == 'send')
              const _Notice(
                'Зафиксируйте уже выполненную отправку. Pulse не отправляет документы адресату.',
              ),
            if (proof) _field('date', 'Дата · ГГГГ-ММ-ДД'),
            if (verb == 'resolve') ...[
              DropdownButtonFormField<int>(
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Исполнитель'),
                items: [
                  for (final p in _list(widget.scope.contextData['people']))
                    DropdownMenuItem<int>(
                      value: p['id'],
                      child: Text(p['name'], overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => _fields['executor_id'] = v,
              ),
              _field('resolution', 'Резолюция'),
              _field('due_date', 'Срок · ГГГГ-ММ-ДД'),
            ],
            if (verb == 'sign' || verb == 'accept')
              _field('signer', 'Должность и ФИО подписанта'),
            if (verb == 'sign') _field('storage', 'Место хранения оригинала'),
            if (verb == 'sign' && special)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Подписаны два экземпляра'),
                value: _fields['copies'] == 2,
                onChanged: (v) =>
                    setState(() => _fields['copies'] = v == true ? 2 : null),
              ),
            if (verb == 'send') _field('channel', 'Канал передачи'),
            if (verb == 'send' && special)
              _field('reason', 'Причина при просрочке'),
            if (verb == 'refuse' || verb == 'dispute')
              _field(
                'reason',
                verb == 'refuse' ? 'Мотивы отказа' : 'Описание спора',
              ),
            if (verb == 'silence')
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Нет ответа и спора. Получение подтверждено.',
                ),
                value: _fields['confirmed'] == true,
                onChanged: (v) => setState(() => _fields['confirmed'] = v),
              ),
            if (proof)
              OutlinedButton.icon(
                onPressed: _uploading ? null : _attach,
                icon: const Icon(Icons.attach_file),
                label: Text(
                  _fields['file_id'] == null
                      ? (verb == 'sign' || verb == 'accept'
                            ? 'Подписанный экземпляр'
                            : 'Приложить доказательство')
                      : 'Файл № ${_fields["file_id"]}',
                ),
              ),
            if (_failure != null) _Notice(_failure!, error: true),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed:
              _uploading ||
                  (proof && _fields['file_id'] == null) ||
                  (verb == 'sign' && special && _fields['copies'] != 2) ||
                  (verb == 'silence' && _fields['confirmed'] != true)
              ? null
              : () => Navigator.pop(context, _fields),
          child: const Text('Подтвердить'),
        ),
      ],
    );
  }
}
