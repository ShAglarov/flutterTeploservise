part of 'management_registry_screen.dart';

Future<int?> _startUpload(
  BuildContext context,
  RegistryAccess rights, {
  RegistryData? correction,
}) => _dialog<int>(context, _Upload(rights, correction: correction));

class _Upload extends ConsumerStatefulWidget {
  const _Upload(this.rights, {this.correction});
  final RegistryAccess rights;
  final RegistryData? correction;
  @override
  ConsumerState<_Upload> createState() => _UploadState();
}

class _UploadState extends ConsumerState<_Upload> {
  late String source;
  String? stamp;
  final _top = GlobalKey();
  final city = TextEditingController();
  PlatformFile? file;
  bool full = false, busy = false, recheck = false, historyOnly = false;
  bool downloading = false;
  double? progress;
  String? error, templateError;
  String get extension => source == 'docx' ? 'docx' : 'xlsx';

  // A date in the filename is only a suggestion. The operator must select it.
  String? get suggestedDate {
    if (source == 'docx' || stamp != null || file == null) return null;
    final matches = RegExp(
      r'(?<!\d)(\d{2})\.(\d{2})\.(20\d{2})(?!\d)',
    ).allMatches(file!.name);
    if (matches.length != 1) return null;
    final m = matches.single;
    final iso = '${m[3]}-${m[2]}-${m[1]}';
    final day = DateTime.tryParse(iso);
    if (day == null || !day.toIso8601String().startsWith(iso)) return null;
    return iso;
  }

  @override
  void initState() {
    super.initState();
    source = widget.rights.canUploadGji ? 'gji' : 'admin';
    city.text = widget.rights.territories.firstOrNull ?? '';
    final old = widget.correction;
    if (old != null &&
        widget.rights.source(_text(old['source'])) &&
        (old['source'] == 'admin' || widget.rights.canUploadGji)) {
      source = old['source'] as String;
      final area = _text(old['territory']);
      if (widget.rights.covers(area)) city.text = area;
      stamp = old['as_of'];
      historyOnly = old['history_only'] == true;
      full = !historyOnly && old['full'] == true;
    }
  }

  @override
  void dispose() {
    city.dispose();
    super.dispose();
  }

  Future<void> downloadTemplate() async {
    final grant = widget.rights;
    if (busy || downloading || source != 'admin' || !grant.allows('admin')) {
      return;
    }
    final service = ref.read(registryServiceProvider);
    bool allowed() => mounted && _currentGrant(ref, service, grant);
    if (!allowed()) return;
    setState(() {
      downloading = true;
      templateError = null;
    });
    try {
      final bytes = await service.adminTemplate(grant);
      if (!allowed() || source != 'admin') return;
      await FileExportHelper.exportBytes(
        bytes: bytes,
        fileName: 'registry_oms.xlsx',
        mimeType: RegistryService.xlsxType,
        subject: 'Шаблон ОМС для конкурсов и постановлений',
      );
    } catch (e) {
      if (!mounted) return;
      if (_accessChanged(e)) refreshRegistry(ref);
      setState(
        () => templateError =
            'Не удалось скачать шаблон. ${e is FormatException ? e.message : _message(e)}',
      );
    } finally {
      if (mounted) setState(() => downloading = false);
    }
  }

  Future<void> pick() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: [extension],
        withData: kIsWeb,
      );
      final f = result?.files.singleOrNull;
      if (!mounted || f == null) return;
      setState(() {
        error = !f.name.toLowerCase().endsWith('.$extension')
            ? 'Выберите файл .$extension'
            : f.size > 32 * 1024 * 1024 || f.size == 0
            ? 'Нужен непустой файл до 32 МБ.'
            : null;
        file = error == null ? f : null;
      });
    } catch (e) {
      if (mounted) setState(() => error = _message(e));
    }
  }

  Future<void> send() async {
    final f = file;
    if (f == null || busy || downloading) return;
    if (source != 'docx' && stamp == null) {
      setState(() => error = 'Выберите дату сведений из реестра.');
      return;
    }
    final service = ref.read(registryServiceProvider);
    setState(() {
      busy = true;
      progress = null;
      error = null;
    });
    try {
      final part = f.bytes != null
          ? MultipartFile.fromBytes(f.bytes!, filename: f.name)
          : await MultipartFile.fromFile(f.path!, filename: f.name);
      if (!mounted) return;
      if (!_currentGrant(ref, service, widget.rights) ||
          !widget.rights.source(source)) {
        setState(() {
          error = 'Проверьте допуск к источнику и подключение к реестру.';
          busy = false;
        });
        return;
      }
      final result = await service.submit(
        '/imports',
        {
          'source': source,
          'as_of': ?stamp,
          'full': historyOnly ? false : full,
          if (historyOnly && source != 'docx') 'history_only': true,
          'background': true,
          if (recheck) 'recheck': true,
          if (city.text.trim().isNotEmpty) 'territory': city.text.trim(),
        },
        widget.rights,
        file: part,
        progress: (a, b) {
          if (mounted && b > 0) setState(() => progress = a / b);
        },
      );
      if (!mounted) return;
      ref.invalidate(registryPageProvider);
      if (result['duplicate'] == true) {
        _toast(
          context,
          'Этот файл уже загружен. Открыта загрузка № ${result['id']}.',
        );
      }
      Navigator.pop(context, result['id']);
    } catch (e) {
      if (!mounted) return;
      if (_accessChanged(e)) refreshRegistry(ref);
      setState(() {
        error = _message(e);
        busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rights = widget.rights;
    final narrow =
        MediaQuery.sizeOf(context).width <
        400 * MediaQuery.textScalerOf(context).scale(1);
    final selected = file;
    final needsDate = source != 'docx' && stamp == null;
    if (busy) {
      return _formDialog(
        context,
        'Проверить файл',
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(selected!.name, style: _strong),
            _gap,
            Text(
              progress == null || progress! >= 1
                  ? 'Сервер проверяет данные…'
                  : 'Загружено ${(progress! * 100).floor()} %',
              style: _muted(context),
            ),
          ],
        ),
        'Предпросмотр',
        null,
        waiting: true,
      );
    }
    return _formDialog(
      context,
      'Проверить файл',
      IgnorePointer(
        ignoring: downloading,
        child: Column(
          key: _top,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _dropdown(
              'Источник',
              source,
              {
                if (widget.correction?['source'] != 'admin' &&
                    rights.canUploadGji) ...{
                  'gji': 'Реестр лицензий ГЖИ · XLSX',
                  'docx': 'Реестр организаций ГЖИ · DOCX',
                },
                if (rights.allows('admin'))
                  'admin': 'Конкурсы и постановления · XLSX',
              },
              (v) => setState(() {
                if (source == v) return;
                source = v;
                file = null;
                stamp = null;
                full = false;
                historyOnly = false;
                recheck = false;
                error = null;
                templateError = null;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  final top = _top.currentContext;
                  if (top != null) Scrollable.ensureVisible(top);
                });
              }),
              multiline: narrow,
            ),
            _gap,
            if (widget.correction != null &&
                source == widget.correction!['source'])
              _info(
                context,
                'Выберите исправленную копию «${widget.correction!['filename']}». Проверьте дату и территорию перед новой сверкой.',
              ),
            if (source != 'admin') ...[
              Text(
                source == 'docx'
                    ? 'Проверим организации и реквизиты. Назначения УК по домам сохранятся.'
                    : 'Книга с листом «Обновленная». Сначала сверим адреса, затем покажем изменения УК.',
                style: _muted(context),
              ),
              _gap,
            ],
            if (selected == null)
              FilledButton.tonalIcon(
                onPressed: pick,
                icon: const Icon(Icons.upload_file_rounded),
                label: Text('Выбрать файл .$extension до 32 МБ'),
              )
            else ...[
              Row(
                children: [
                  Icon(
                    source == 'docx'
                        ? Icons.description_outlined
                        : Icons.table_chart_outlined,
                    color: _accentText(context),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(selected.name, style: _strong)),
                ],
              ),
              TextButton.icon(
                onPressed: pick,
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Заменить файл'),
              ),
            ],
            if (error != null) _info(context, error!, warning: true),
            if (source == 'admin' && rights.allows('admin')) ...[
              TextButton.icon(
                onPressed: downloading || busy ? null : downloadTemplate,
                icon: downloading
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_outlined),
                label: Text(
                  downloading ? 'Получаем шаблон…' : 'Скачать шаблон ОМС',
                ),
              ),
              if (templateError != null)
                _info(context, templateError!, warning: true),
              Text(
                'Заполните лист «Временное управление», «Конкурс» или оба. Одна строка — один дом по одному решению.',
                style: _muted(context),
              ),
              _AdminHelp(canCreate: rights.canEditCompanies),
            ],
            _day(
              context,
              stamp != null
                  ? 'Дата сведений'
                  : source == 'docx'
                  ? 'Дата сведений · необязательно'
                  : 'Дата сведений · обязательно',
              stamp,
              (v) => setState(() => stamp = v),
              clear: true,
            ),
            if (suggestedDate case final day?)
              TextButton.icon(
                icon: const Icon(Icons.event_available, size: 18),
                onPressed: () => setState(() => stamp = day),
                label: Text('Взять дату из имени файла · ${_date(day)}'),
              ),
            Text(
              selected != null && needsDate
                  ? 'Укажите дату, на которую составлен реестр.'
                  : 'Предпросмотр не меняет реестр и карту.',
              style: _muted(context),
            ),
            if (rights.territories.isEmpty) ...[
              _field(
                city,
                'Территория',
                required: false,
                hint: 'Вся республика',
              ),
              Text(
                'Для всей республики оставьте поле пустым.',
                style: _muted(context),
              ),
            ] else
              _dropdown('Территория', city.text, {
                for (final t in rights.territories) t: t,
              }, (v) => setState(() => city.text = v)),
            const Divider(height: 24),
            const Text('Параметры проверки', style: _strong),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: full,
              onChanged: historyOnly
                  ? null
                  : (v) => setState(() => full = v == true),
              title: const Text('Полный срез'),
              subtitle: historyOnly
                  ? null
                  : const Text(
                      'Только если в файле весь реестр выбранной территории.',
                    ),
            ),
            if (source != 'docx')
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: historyOnly,
                onChanged: (v) => setState(() {
                  historyOnly = v == true;
                  if (historyOnly) full = false;
                }),
                title: const Text('Дополнить только историю'),
                subtitle: Text(
                  historyOnly
                      ? 'Добавим пропущенные закрытые периоды без пересечений. Текущие записи и связи карты сохранятся.'
                      : 'Для старого среза с закрытыми периодами.',
                ),
              ),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: recheck,
              onChanged: (v) => setState(() => recheck = v == true),
              title: const Text('Новая сверка для повторного файла'),
              subtitle: Text(
                !recheck
                    ? 'По умолчанию для такого же файла с теми же параметрами откроется прежняя проверка.'
                    : source == 'docx'
                    ? 'Снова сравним реквизиты и сводку. В журнале появится отдельная проверка.'
                    : _newAddressCheckHint,
              ),
            ),
          ],
        ),
      ),
      'Предпросмотр',
      selected == null || downloading || needsDate ? null : send,
    );
  }
}

class _AdminHelp extends StatelessWidget {
  const _AdminHelp({required this.canCreate});
  final bool canCreate;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    dense: true,
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 12),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    title: const Text('Как заполнить шаблон', style: _strong),
    children: [
      const Text(
        'В колонках со звёздочкой укажите ИНН, муниципалитет, населённый пункт, улицу, дом, номер и дату документа, орган и начало управления. Для нового ИНН добавьте название УК.',
      ),
      if (!canCreate)
        _info(
          context,
          'Если ИНН ещё нет в реестре, попросите регионального оператора с правами «Реквизиты УО» и «Публикация» добавить организацию.',
        ),
      _gap,
      const Text('Временное управление', style: _strong),
      const Text(
        'Заполните «По включительно» или укажите условие прекращения вместе с датой проверки. Временное управление продолжается до явного прекращения. Для конкурса срок можно оставить пустым.',
      ),
      _gap,
      const Text('Действие', style: _strong),
      const Text(
        'Для новой записи оставьте «Назначить». Чтобы продлить срок, выберите «Продлить», сохраните исходное начало и укажите новый последний день в «По включительно».',
      ),
      _gap,
      Text(
        'Листы «Инструкция» и «Примеры» помогают заполнить книгу. Сведения из них в реестр не попадут.',
        style: _muted(context),
      ),
    ],
  );
}

const _labels = {
  'sheet': 'Лист',
  'row': 'Строка',
  'warnings': 'Предупреждения',
  'license_row': 'Строка лицензии',
  'document_url': 'Ссылка на документ',
  'termination': 'Акт о прекращении',
  'archived': 'В архиве',
  'merged_into': 'Объединено с',
  'selected_in': 'Основное основание выбрано в выпуске',
  'aliases': 'Варианты названия',
  'source_dates': 'Даты источников',
  'events': 'События',
  'history': 'История',
  'year_built': 'Год постройки',
  'authority': 'Выдал',
  'external_id': 'Номер записи',
  'full_name': 'Полное наименование',
  'end_rule': 'Срок по документу',
  'prior_document': 'Предыдущий документ',
  'changed': 'Изменились',
  'terminated': 'Завершены документом',
  'transfer': 'Перешли в другую УО',
  'absent': 'Пропали из среза',
  'errors': 'Ошибки',
  'issuer': 'Орган',
  'license_number': 'Лицензия',
  'control_date': 'Контрольная дата',
  'end_condition': 'Условие прекращения',
  'contract_end': 'По постановлению включительно',
  'auto_renew': 'До явного прекращения',
  'prolonged': 'Пролонгировано',
  'new': 'Новые',
  'added': 'Добавлено',
  'updated': 'Изменены',
  'removed': 'Удалены',
  'legal_form': 'Правовая форма',
  'ogrn': 'ОГРН / ОГРНИП',
  'territory': 'Территория',
  'document_date': 'Дата документа',
  'order_number': 'Номер приказа',
  'order_date': 'Дата приказа',
  'as_of': 'Сведения на',
  'void': 'Отменено',
  'ended': 'Завершены',
  'missing': 'Без подтверждения',
  'older': 'Более старые',
  'changes': 'Изменений',
  'issues': 'Вопросов',
  'houses': 'Проверено домов',
  'unchanged': 'Без изменений',
  'rows': 'Исходных строк',
  'companies': 'УО в файле',
  'unique_inns': 'Уникальных ИНН',
  'valid_inns': 'ИНН прошли проверку',
  'licenses': 'Лицензий',
  'facts': 'Назначений из файла',
  'summaries': 'Сводок',
  'company': 'Организация',
  'issue': 'Проверка',
  'source': 'Источник',
  'license': 'Лицензия',
  'fact': 'Назначение',
  'house': 'Дом',
  'summary': 'Сводка',
  'name': 'Наименование',
  'inn': 'ИНН',
  'phone': 'Телефон',
  'email': 'Эл. почта',
  'address': 'Адрес',
  'number': 'Номер',
  'issued_on': 'Выдана',
  'terminated_on': 'Прекращена',
  'licensed': 'По лицензии',
  'temporary': 'Временно',
  'total': 'Всего',
  'area': 'Площадь',
  'company_name': 'УО',
  'basis': 'Основание',
  'start': 'Начало',
  'end': 'По включительно',
  'overlap': 'Пересечение периодов',
  'from': 'С даты',
  'reverted': 'Отменяется',
  'skipped': 'Не изменено',
};
Map<String, dynamic> _fields(RegistryData row) => {
  for (final e in row.entries)
    if (e.key != 'company_id' &&
        e.key != 'license_key' &&
        e.value != null &&
        !(e.key == 'end' &&
            row['auto_renew'] == true &&
            row['contract_end'] != null))
      (e.key == 'issues' && e.value is List
          ? 'Замечания'
          : _labels[e.key] ?? e.key): switch (e.key) {
        'basis' => _bases[e.value] ?? e.value,
        'termination' => _terminationDetails(row),
        'source_dates' =>
          _map(e.value).entries
              .map((item) => '${_source(item.key)} · ${_date(item.value)}')
              .join('\n'),
        'end' || 'contract_end' => _date(e.value, end: true),
        'start' ||
        'issued_on' ||
        'terminated_on' ||
        'from' ||
        'as_of' ||
        'document_date' ||
        'order_date' => _date(e.value),
        _ =>
          e.value is bool
              ? (e.value ? 'Да' : 'Нет')
              : e.value is List
              ? (e.value as List).map(_text).join('\n')
              : e.value,
      },
};
List<Widget> _stats(
  BuildContext context,
  RegistryData row, {
  bool compact = false,
}) {
  final stats = _map(row['stats']);
  final summary = <String, int>{};
  if (compact) {
    for (final k in [
      row['source'] == 'docx' ? 'companies' : 'houses',
      'changes',
      'issues',
      'errors',
      'absent',
      'transfer',
      'terminated',
    ]) {
      final n = _integer(stats[k]);
      if (n != null && (n > 0 || k == 'changes')) {
        summary[_labels[k]!] = n;
      }
    }
  }
  final details = {
    if (stats.isNotEmpty && !stats.keys.any(_labels.containsKey))
      ..._fields(stats),
    for (final k in [
      'terminated',
      'transfer',
      'absent',
      'errors',
      'changes',
      'houses',
      'issues',
      'added',
      'updated',
      'unchanged',
      'missing',
      'older',
      'rows',
      'companies',
      'unique_inns',
      'licenses',
      'summaries',
      'facts',
      'reverted',
      'skipped',
      'company',
      'license',
      'house',
      'summary',
      'fact',
      'issue',
      'source',
    ])
      if (stats[k] != null && !summary.containsKey(_labels[k]))
        _labels[k]!: stats[k],
  };
  return [
    if (summary.isNotEmpty) ...[_importMetrics(summary), _gap],
    if (compact && details.isNotEmpty)
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        dense: true,
        title: const Text('Подробные показатели', style: _strong),
        children: [_values(context, details)],
      )
    else if (details.isNotEmpty)
      _values(context, details),
    for (final s in (row['warnings'] as List? ?? const []))
      _info(context, _text(s), warning: true),
  ];
}

class _ImportCard extends ConsumerStatefulWidget {
  const _ImportCard({
    required this.row,
    required this.rights,
    this.reviewRequest,
  });
  final _ReviewRequest? reviewRequest;
  final RegistryData row;
  final RegistryAccess rights;
  @override
  ConsumerState<_ImportCard> createState() => _ImportCardState();
}

class _ImportCardState extends ConsumerState<_ImportCard> {
  bool busy = false;
  bool outdated = false;
  String? error;
  Timer? poll;
  bool get processing =>
      {'queued', 'processing'}.contains(widget.row['status']);
  bool get reduction =>
      _map(widget.row['stats'])['requires_confirmation'] == true;
  bool get unchanged =>
      widget.row['status'] == 'review' &&
      widget.row['registry_unchanged'] == true &&
      !reduction;
  @override
  void initState() {
    super.initState();
    schedulePoll();
    final request = widget.reviewRequest;
    if (request != null && !request.handled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || request.handled) return;
        request.handled = true;
        if (request.session == check['session_id'] &&
            widget.row['status'] == 'addresses' &&
            check['can_open'] == true &&
            _currentGrant(ref, request.service, widget.rights)) {
          addresses(confirm: true);
        }
      });
    }
  }

  void schedulePoll() {
    poll?.cancel();
    if (!processing) return;
    poll = Timer(const Duration(seconds: 3), () {
      if (!mounted || ref.read(isOfflineProvider)) return;
      if (busy) {
        schedulePoll();
        return;
      }
      ref.invalidate(
        registryPageProvider(
          registryRequest('/imports/${widget.row['id']}/preview'),
        ),
      );
    });
  }

  @override
  void dispose() {
    poll?.cancel();
    super.dispose();
  }

  bool get requiresAddresses =>
      const {'admin', 'gji'}.contains(widget.row['source']);
  bool get anotherOperator =>
      widget.row['can_cancel'] == false &&
      const {
        'review',
        'addresses',
        'queued',
        'processing',
      }.contains(widget.row['status']);
  bool get canCheck =>
      !anotherOperator &&
      widget.rights.covers(_text(widget.row['territory'])) &&
      widget.rights.source(_text(widget.row['source']));
  RegistryData get check => _map(widget.row['address_check']);
  RegistryData get validation => widget.row['source'] == 'admin'
      ? _map(widget.row['admin_validation'])
      : const {};
  bool get blocked => validation['blocked'] == true;

  @override
  void didUpdateWidget(_ImportCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.row, oldWidget.row)) {
      schedulePoll();
      if (!processing &&
          {'queued', 'processing'}.contains(oldWidget.row['status'])) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ref.invalidate(
              registryPageProvider(
                registryRequest('/imports', {'limit': 40, 'offset': 0}),
              ),
            );
          }
        });
      }
    }
    if (outdated &&
        _map(oldWidget.row['address_check'])['token'] != check['token']) {
      outdated = false;
      error = null;
    }
  }

  Future<void> addresses({bool confirm = false, bool open = false}) async {
    if (busy || !canCheck || !requiresAddresses || (blocked && !open)) return;
    final service = ref.read(registryServiceProvider);
    final r = widget.row;
    final session = _text(check['session_id']);
    if (open && (check['can_open'] != true || session.isEmpty)) return;
    if (confirm &&
        (check['ready'] != true || _text(check['token']).isEmpty || outdated)) {
      return;
    }
    final keep =
        !confirm &&
        !open &&
        r['status'] == 'review' &&
        !outdated &&
        session.isNotEmpty;
    if (!confirm &&
        !open &&
        !keep &&
        (outdated ||
            session.isNotEmpty &&
                ((_integer(check['manual']) ?? 0) > 0 ||
                    (_integer(check['manual_unavailable']) ?? 0) > 0))) {
      final reset = await _confirm(
        context,
        'Начать новую сверку?',
        const Text('Исходный файл сохранится. $_newAddressCheckHint'),
        accept: 'Начать заново',
      );
      if (!mounted ||
          !reset ||
          ref.read(registryServiceProvider) != service ||
          widget.row['revision'] != r['revision'] ||
          _text(check['session_id']) != session ||
          blocked ||
          !canCheck) {
        return;
      }
    }
    setState(() {
      busy = !open;
      error = null;
    });
    try {
      if (open) {
        final grant = widget.rights;
        final proceed = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => AddressCompareScreen(
              initialSessionId: session,
              registryComparison: true,
              canProceedToRegistry:
                  !blocked &&
                  !outdated &&
                  check['ready'] == true &&
                  r['status'] == 'addresses' &&
                  r['revision'] != null,
            ),
          ),
        );
        if (!mounted || service != ref.read(registryServiceProvider)) return;
        if (proceed == true) {
          setState(() => busy = true);
          // A manual choice changes the token. Never confirm the old preview
          // or carry a decision across a replaced session, grant or account.
          final fresh = await service.get('/imports/${r['id']}/preview');
          if (!mounted || service != ref.read(registryServiceProvider)) return;
          final latest = _map(fresh['address_check']);
          if (_currentGrant(ref, service, grant) &&
              canCheck &&
              !blocked &&
              !outdated &&
              widget.row['id'] == r['id'] &&
              check['session_id'] == session &&
              fresh['id'] == r['id'] &&
              fresh['revision'] == r['revision'] &&
              fresh['status'] == 'addresses' &&
              fresh['can_cancel'] != false &&
              fresh['source'] == r['source'] &&
              _map(fresh['admin_validation'])['blocked'] != true &&
              latest['session_id'] == session &&
              latest['ready'] == true &&
              latest['can_open'] == true &&
              _text(latest['token']).isNotEmpty) {
            await service.submit('/imports/${r['id']}/confirm-addresses', {
              'revision': r['revision'],
              'token': latest['token'],
            }, grant);
          } else {
            _toast(
              context,
              'Сверка или права изменились. Проверьте обновлённую загрузку.',
            );
          }
        }
      } else {
        final action = confirm ? 'confirm-addresses' : 'compare-addresses';
        final params = keep ? '?keep_session=true' : '';
        await service.submit('/imports/${r['id']}/$action$params', {
          'revision': r['revision'],
          if (confirm) 'token': check['token'],
        }, widget.rights);
      }
      if (!mounted || ref.read(registryServiceProvider) != service) return;
      setState(() {
        outdated = false;
        busy = true;
      });
      // Include edits made inside the existing comparison screen, and keep
      // the upload list and the detail card on the same step.
      ref.invalidate(registryPageProvider);
      // The old card remains visible while Riverpod refreshes the preview.
      // Keep its controls disabled until the new step is actually available.
      await ref.read(
        registryPageProvider(
          registryRequest('/imports/${r['id']}/preview'),
        ).future,
      );
    } catch (e) {
      if (mounted) failed(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void failed(Object e) {
    final stale =
        e is DioException && e.response?.statusCode == 409 && requiresAddresses;
    if (stale) ref.invalidate(registryPageProvider);
    final message = stale
        ? 'Сверка или данные реестра изменились. Проверьте обновлённые сведения перед продолжением.'
        : _message(e);
    if (_accessChanged(e)) {
      _toast(context, message);
      refreshRegistry(ref);
    }
    setState(() {
      outdated = stale;
      error = message;
    });
  }

  Future<void> job(String action) async {
    if (busy || !canCheck) return;
    final r = widget.row, grant = widget.rights;
    final retry = action == 'retry';
    final ok = await _confirm(
      context,
      retry ? 'Повторить обработку?' : 'Отменить загрузку?',
      Text(
        retry
            ? 'Сервер заново проверит файл «${r['filename']}». '
                  '${requiresAddresses ? _newAddressCheckHint : 'Проверьте результаты перед публикацией.'}'
            : 'Публикации файла «${r['filename']}» не будет. Сведения реестра и карта сохранятся.',
      ),
      accept: retry ? 'Запустить повторно' : 'Отменить загрузку',
    );
    if (!ok ||
        !mounted ||
        widget.row['status'] != r['status'] ||
        !grant.sameGrant(widget.rights)) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final service = ref.read(registryServiceProvider);
      final version = (await service.get('/version'))['revision'];
      if (!mounted ||
          !canCheck ||
          !_currentGrant(ref, service, grant) ||
          widget.row['id'] != r['id'] ||
          widget.row['status'] != r['status'] ||
          widget.row[retry ? 'can_retry' : 'can_cancel'] != true) {
        return;
      }
      await service.submit('/imports/${r['id']}/$action', {
        'revision': version,
      }, grant);
      if (mounted) refreshRegistry(ref);
    } catch (e) {
      if (mounted) failed(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> publish() async {
    final r = widget.row;
    final checkedToken = check['token'];
    final grant = widget.rights.version;
    if (busy ||
        blocked ||
        outdated ||
        r['status'] != 'review' ||
        !canCheck ||
        !widget.rights.canPublish) {
      return;
    }
    final service = ref.read(registryServiceProvider);
    final confirmReduction = reduction;
    if (confirmReduction) {
      final verified = await _confirm(
        context,
        'Число домов резко сократилось',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_text(r['filename']), style: _strong),
            ..._stats(context, r),
            const Text(
              'Сверьте дату, территорию и полноту файла. Если часть строк не попала в файл, вернитесь к проверке.',
            ),
          ],
        ),
        accept: 'Охват проверен',
      );
      if (!mounted || !verified) return;
    }
    final confirmed = await _confirm(
      context,
      unchanged ? 'Завершить проверку?' : 'Опубликовать выпуск?',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_text(r['filename']), style: _strong),
          _gap,
          if (r['history_only'] == true)
            _info(
              context,
              'Пополнится только история. Текущее управление и связи карты сохранятся.',
            ),
          if (requiresAddresses && check.isNotEmpty) ...[
            const _ImportStages('published'),
            _gap,
            ..._addressNotices(context, check),
            if (r['history_only'] != true &&
                (_integer(check['manual']) ?? 0) > 0)
              const Text(
                'Ручные привязки сохраняются только на карте вашей организации. При следующих сверках учтём те из них, которые удалось применить.',
              ),
            if (r['history_only'] != true && !unchanged)
              Text(
                'После публикации организация на карте обновится. Для своих МКД сверяйте её с загруженной выгрузкой ГИС ЖКХ.',
                style: _muted(context),
              ),
            _gap,
          ],
          ..._stats(context, r),
          _info(
            context,
            unchanged
                ? 'Изменений в общем реестре нет. Сервер повторно проверит данные и сохранит результат в журнале.'
                : 'Сведения изменятся для всех организаций. Спорные строки останутся на проверке.',
            warning: !unchanged,
          ),
        ],
      ),
      accept: unchanged ? 'Завершить' : 'Опубликовать',
    );
    if (!mounted || !confirmed) return;
    if (checkedToken != check['token'] ||
        blocked ||
        !_currentGrant(ref, service, widget.rights) ||
        reduction != confirmReduction ||
        grant != widget.rights.version ||
        widget.row['status'] != 'review' ||
        widget.row['revision'] != r['revision'] ||
        !widget.rights.canPublish ||
        !canCheck) {
      _toast(context, 'Данные изменились. Проверьте выпуск ещё раз.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await service.submit('/imports/${r['id']}/publish', {
        'revision': r['revision'],
        if (confirmReduction) 'confirm_reduction': true,
      }, widget.rights);
      if (!mounted) return;
      _toast(
        context,
        result['unchanged'] == true
            ? 'Проверка завершена. Общий реестр не изменился.'
            : result['duplicate'] == true
            ? 'Выпуск уже был опубликован.'
            : r['history_only'] == true
            ? 'История дополнена. Выпуск ${result['revision']}. Действующее управление и карта сохранены.'
            : 'Выпуск ${result['revision']} опубликован. Сведения на картах обновляются.',
      );
      refreshRegistry(ref);
    } catch (e) {
      if (mounted) failed(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> original() async {
    if (busy) return;
    final r = widget.row;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final grant = widget.rights;
      final bytes = await ref.read(registryServiceProvider).original(r['id']);
      if (!mounted ||
          !grant.sameGrant(ref.read(registryAccessProvider).value) ||
          ref.read(isOfflineProvider)) {
        return;
      }
      await FileExportHelper.exportBytes(bytes: bytes, fileName: r['filename']);
    } catch (e) {
      if (mounted) {
        if (_accessChanged(e)) refreshRegistry(ref);
        setState(() => error = _message(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> revert() async {
    if (busy) return;
    final r = widget.row;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final version = await ref.read(registryServiceProvider).get('/version');
      if (!mounted) return;
      setState(() => busy = false);
      final ok = await _dialog<bool>(
        context,
        _TextCommand(
          title: 'Отменить выпуск № ${r['revision']}',
          rights: widget.rights,
          route: '/releases/${r['revision']}/revert',
          revision: version['revision'],
          notice:
              'Проверьте состав обратного изменения для всех организаций. История сохраняется.',
          revert: true,
        ),
      );
      if (ok == true && mounted) {
        _toast(context, 'Отмена выпуска опубликована.');
      }
    } catch (e) {
      if (mounted) setState(() => error = _message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget validationPanel(BuildContext context) {
    final errors = _items(validation['errors']);
    final invalid = _integer(validation['invalid_rows']);
    final total = _integer(validation['total_rows']);
    return _panel('Ошибки заполнения ОМС', [
      if (invalid != null)
        Text(
          'Строк с ошибками · $invalid${total == null ? '' : ' из $total'}',
          style: _strong,
        ),
      _info(
        context,
        'Подтверждение адресов и публикация недоступны. Исправьте строки в Excel и загрузите исправленный файл.',
        warning: true,
      ),
      for (final item in errors.take(3)) ...[
        _gap,
        Text(_sheetRow(item), style: _strong),
        SelectableText(_text(item['message'])),
      ],
      if (errors.isNotEmpty) ...[
        _gap,
        if (errors.length >= 100 || (invalid ?? 0) > errors.length)
          Text(
            'В списке доступны первые ${errors.length} сообщений. После исправления проверьте файл ещё раз.',
            style: _muted(context),
          ),
        OutlinedButton.icon(
          onPressed: () => _dialog<void>(
            context,
            _Changes(rows: errors, issues: true, validation: true),
          ),
          icon: const Icon(Icons.manage_search_outlined),
          label: Text('Найти ошибку · ${errors.length}'),
        ),
      ],
      if (widget.rights.allows('admin') && !anotherOperator)
        FilledButton.icon(
          onPressed: busy
              ? null
              : () async {
                  final id = await _startUpload(
                    context,
                    widget.rights,
                    correction: widget.row,
                  );
                  if (id != null && context.mounted) {
                    _open(context, importId: id);
                  }
                },
          icon: const Icon(Icons.upload_file_rounded),
          label: const Text('Загрузить исправленный файл'),
        ),
    ]);
  }

  Widget fileHeader(String filename, List<Widget> children) => IosGlassCard(
    padding: const EdgeInsets.all(16),
    margin: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Tooltip(
          message: filename,
          child: Text(
            filename,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 4),
        ...children,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = widget.row, rights = widget.rights;
    final permissions = ref.watch(permissionStateProvider);
    final canCompare =
        permissions.hasPermission(PermissionKey.savedLocationRead) &&
        permissions.hasPermission(PermissionKey.managementCompanyRead);
    final changes = _items(r['changes']), issues = _items(r['issues']);
    final canApply = canCheck && rights.canPublish;
    final originals = rights.territories.isEmpty && rights.allows('originals');
    final compare =
        requiresAddresses &&
        (r['status'] == 'addresses' || (r['status'] == 'review' && outdated));
    final review = r['status'] == 'review' && !compare;
    final workflow =
        requiresAddresses &&
        (compare || (review || r['status'] == 'published') && check.isNotEmpty);
    final canRetry =
        !blocked &&
        canCheck &&
        r['can_retry'] == true &&
        {'failed', 'stale', 'cancelled'}.contains(r['status']);
    final coverage = r['history_only'] == true
        ? 'Дополнить только историю'
        : r['full'] == true
        ? 'Полный срез'
        : 'Изменения';
    final description = [
      '№ ${r['id']}',
      _source(r['source']),
      if (r['as_of'] != null) 'Сведения на ${_date(r['as_of'])}',
      _text(r['territory'], 'Вся республика'),
      if (r['full'] == true || r['history_only'] == true) coverage,
    ].join(' · ');
    final addressPanel = _AddressCheckPanel(
      check: check,
      compare: compare,
      blocked: blocked,
      outdated: outdated,
      warnings: (r['warnings'] as List? ?? const []).map(_text).toList(),
      canRun: canCheck && !busy && r['revision'] != null,
      canReturn: r['status'] == 'review',
      open: () => addresses(open: true),
      confirm: () => addresses(confirm: true),
      restart: () => addresses(),
    );
    final progress = _integer(_map(r['stats'])['progress'])?.clamp(0, 100);
    return _page(context, [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          fileHeader(_text(r['filename']), [
            Text(description, style: _muted(context)),
            _gap,
            if (workflow && !blocked)
              _ImportStages(compare ? 'addresses' : r['status']),
            if (!workflow || blocked || r['status'] == 'published')
              _badge(
                blocked
                    ? 'Исправьте файл'
                    : _stages[r['status']] ?? _text(r['status']),
                blocked || {'failed', 'stale'}.contains(r['status'])
                    ? AppTheme.orange(context)
                    : AppTheme.accent(context),
              ),
            if (error != null) _info(context, error!, warning: true),
            if (anotherOperator)
              _info(
                context,
                'Загрузку начал другой оператор. Для продолжения под своей учётной записью загрузите файл с новой сверкой.',
              ),
            if (r['history_only'] == true && (compare || review))
              _info(
                context,
                'Только закрытые периоды. Результаты этой сверки не изменят связи с домами на карте.',
              ),
            if (processing) ...[
              _gap,
              if (progress != null)
                LinearProgressIndicator(value: progress / 100)
              else if (r['status'] == 'processing')
                const LinearProgressIndicator(),
              _info(
                context,
                'Сервер обрабатывает файл${progress != null ? ' · $progress %' : ''}. Статус обновится автоматически. Можно закрыть окно и вернуться в «Загрузки» к № ${r['id']}.',
                icon: Icons.schedule_rounded,
              ),
            ],
            if (r['status'] == 'unchanged')
              _info(
                context,
                'Проверка завершена. Общий реестр не изменился. Новый выпуск не создан.',
              ),
            if (unchanged && !compare && !blocked)
              _info(
                context,
                !canApply
                    ? 'Новых изменений в общем реестре нет. Завершить проверку может автор с правом публикации.'
                    : r['history_only'] != true &&
                          (_integer(check['manual']) ?? 0) > 0
                    ? 'Новых изменений в общем реестре нет. Завершите проверку, чтобы сохранить доступные ручные привязки на своей карте.'
                    : 'Новых изменений в общем реестре нет. Проверьте итог и завершите проверку.',
              ),
            if (r['status'] == 'failed' && _map(r['stats'])['error'] != null)
              _info(context, _text(_map(r['stats'])['error']), warning: true),
            if (canRetry) ...[
              _gap,
              Text(
                'Проверим этот же файл по текущей версии реестра. Повторно загружать его не нужно.',
                style: _muted(context),
              ),
              _gap,
              FilledButton.icon(
                onPressed: busy ? null : () => job('retry'),
                icon: const Icon(Icons.refresh),
                label: const Text('Повторить обработку'),
              ),
            ],
            if (!blocked &&
                r['status'] == 'stale' &&
                canCheck &&
                (r['source'] == 'admin' || rights.canUploadGji))
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () async {
                        final id = await _startUpload(
                          context,
                          rights,
                          correction: r,
                        );
                        if (id != null && context.mounted) {
                          _open(context, importId: id);
                        }
                      },
                child: const Text('Выбрать файл заново'),
              ),
            if (busy) ...[
              const LinearProgressIndicator(),
              if (compare) const Text('Проверяем результат сверки…'),
            ],
          ]),
          if (blocked && !processing) validationPanel(context),
          if (compare) addressPanel,
          if (!compare && !processing && !blocked)
            resultPanel(context, changes, issues, canCompare, canApply),
          if (!compare &&
              (workflow || (r['status'] == 'unchanged' && check.isNotEmpty)))
            addressPanel,
          if (blocked && !compare)
            for (final warning in (r['warnings'] as List? ?? const []))
              _info(context, _text(warning), warning: true),
          _panel('Файл и проверка', [
            ExpansionTile(
              title: const Text('Сведения о загрузке', style: _strong),
              dense: true,
              tilePadding: EdgeInsets.zero,
              children: [
                _values(context, {
                  'Загрузка': '№ ${r['id']}',
                  'Файл': r['filename'],
                  'Источник': _source(r['source']),
                  'Дата данных': _date(r['as_of']),
                  'Охват': coverage,
                  'Территория': _text(r['territory'], 'Вся республика'),
                  'Принято': _publicationTime(r['created_at']),
                  'Автор': r['author'],
                  'Версия': r['revision'],
                }),
              ],
            ),
            if (originals && !processing)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (!{'cancelled', 'failed'}.contains(r['status']))
                    OutlinedButton.icon(
                      onPressed: () =>
                          _dialog<void>(context, _OriginalRows(row: r)),
                      icon: const Icon(Icons.table_rows_outlined),
                      label: const Text('Исходные строки'),
                    ),
                  TextButton.icon(
                    onPressed: busy ? null : original,
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Скачать оригинал'),
                  ),
                ],
              ),
            if (canCheck &&
                r['can_cancel'] == true &&
                (processing ||
                    {
                      'addresses',
                      'review',
                      'stale',
                      'failed',
                    }.contains(r['status'])))
              TextButton.icon(
                onPressed: busy ? null : () => job('cancel'),
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Отменить загрузку'),
              ),
          ]),
        ],
      ),
    ]);
  }

  Widget resultPanel(
    BuildContext context,
    List<RegistryData> changes,
    List<RegistryData> issues,
    bool canCompare,
    bool canApply,
  ) {
    final r = widget.row, rights = widget.rights;
    final review = r['status'] == 'review';
    final previous = {'failed', 'stale', 'cancelled'}.contains(r['status']);
    return _panel(
      review
          ? (requiresAddresses ? 'Назначения УК' : 'Сверка организаций')
          : previous
          ? 'Прошлая проверка'
          : 'Результат',
      [
        if (review && !anotherOperator && !unchanged) ...[
          Text(
            !canApply
                ? 'С текущими правами можно проверить результат без публикации.'
                : requiresAddresses
                ? 'Сравните изменения перед публикацией. После подтверждения их увидят все организации.'
                : 'Публикация обновит организации и их реквизиты. Назначения УК по домам сохранятся.',
            style: _muted(context),
          ),
          _gap,
        ],
        ..._stats(context, r, compact: true),
        if (review && requiresAddresses && check.isNotEmpty)
          ..._addressNotices(context, check),
        if (review && reduction)
          _info(
            context,
            'Резкое сокращение числа домов. До публикации нужно подтвердить охват файла.',
            warning: true,
          ),
        if (r['source'] == 'admin' && review)
          _info(
            context,
            'Временное управление продлевается автоматически. Для прекращения выберите в книге «Прекратить» и укажите исходное начало и фактический последний день в «По включительно».',
          ),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (changes.isNotEmpty)
              OutlinedButton(
                onPressed: () =>
                    _dialog<void>(context, _Changes(rows: changes)),
                child: Text('Сравнить · ${changes.length}'),
              ),
            if (issues.isNotEmpty)
              OutlinedButton(
                onPressed: () => _dialog<void>(
                  context,
                  _Changes(rows: issues, issues: true),
                ),
                child: Text('На проверке · ${issues.length}'),
              ),
            if (canApply && review && r['revision'] != null)
              FilledButton.icon(
                onPressed: busy ? null : publish,
                icon: Icon(unchanged ? Icons.done : Icons.publish),
                label: Text(unchanged ? 'Завершить проверку' : 'Опубликовать'),
              ),
          ],
        ),
        if (changes.isNotEmpty && review)
          Wrap(
            spacing: 8,
            children: [
              for (final entry in _groupedChanges(changes).entries)
                ActionChip(
                  label: Text(
                    '${_labels[entry.key] ?? entry.key} · ${entry.value.length}',
                  ),
                  onPressed: () =>
                      _dialog<void>(context, _Changes(rows: entry.value)),
                ),
            ],
          ),
        if (r['status'] == 'published' && (_integer(r['revision']) ?? 0) > 0)
          OutlinedButton.icon(
            onPressed: () => _dialog<void>(
              context,
              _VersionDiff(
                before: (r['revision'] as int) - 1,
                after: r['revision'],
              ),
            ),
            icon: const Icon(Icons.difference_outlined),
            label: const Text('Сравнить с предыдущей'),
          ),
        if (canCompare && requiresAddresses && r['status'] == 'published')
          TextButton.icon(
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => const RegistryGisReportScreen(),
              ),
            ),
            icon: const Icon(Icons.compare_arrows_rounded),
            label: const Text('Сверка с ГИС ЖКХ'),
          ),
        if (canApply &&
            rights.allows('revert') &&
            rights.territories.isEmpty &&
            r['status'] == 'published' &&
            r['revision'] != null)
          OutlinedButton.icon(
            onPressed: busy ? null : revert,
            icon: const Icon(Icons.undo),
            label: const Text('Проверить отмену выпуска'),
          ),
      ],
    );
  }
}

Map<String, List<RegistryData>> _groupedChanges(List<RegistryData> rows) {
  final groups = <String, List<RegistryData>>{};
  for (final row in rows) {
    final action = _text(row['action'], 'Прочие');
    (groups[action] ??= []).add(row);
  }
  return groups;
}

String _sheetRow(RegistryData row) => [
  if (_text(row['sheet']).isNotEmpty) _text(row['sheet']),
  if (row['row'] != null) 'Строка ${row['row']}',
].join(' · ');

class _Changes extends StatefulWidget {
  const _Changes({
    required this.rows,
    this.issues = false,
    this.validation = false,
  });
  final List<RegistryData> rows;
  final bool issues, validation;
  @override
  State<_Changes> createState() => _ChangesState();
}

class _ChangesState extends State<_Changes> {
  String filter = '', query = '';
  @override
  Widget build(BuildContext context) {
    final options = widget.rows
        .map((r) => _text(r['action']))
        .where((v) => v.isNotEmpty)
        .toSet();
    final matches = widget.rows
        .where(
          (r) =>
              (filter.isEmpty || r['action'] == filter) &&
              (query.isEmpty ||
                  [
                    r['label'],
                    r['address'],
                    r['sheet'],
                    r['row'],
                    r['message'],
                  ].join(' ').toLowerCase().contains(query)),
        )
        .toList();
    return _tableDialog(
      context,
      widget.validation
          ? 'Ошибки в файле'
          : widget.issues
          ? 'Вопросы'
          : 'Изменения',
      [
        TextField(
          onChanged: (v) => setState(() => query = v.toLowerCase().trim()),
          decoration: InputDecoration(
            hintText: widget.validation
                ? 'Лист, строка или ошибка'
                : 'Название, адрес или строка',
            prefixIcon: const Icon(Icons.search),
          ),
        ),
        if (options.isNotEmpty && MediaQuery.viewInsetsOf(context).bottom == 0)
          _dropdown('Показать', filter, {
            '': 'Все изменения',
            for (final k in options) k: _labels[k] ?? k,
          }, (v) => setState(() => filter = v)),
        _gap,
        Text(
          'Найдено ${matches.length} из ${widget.rows.length}',
          style: _muted(context),
        ),
        Expanded(
          child: ListView.builder(
            key: ValueKey((filter, query)),
            itemCount: matches.length,
            itemBuilder: (context, index) {
              final item = matches[index];
              if (widget.validation) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_sheetRow(item), style: _strong),
                      SelectableText(_text(item['message'])),
                    ],
                  ),
                );
              }
              return _changeTile(context, item, index, issue: widget.issues);
            },
          ),
        ),
      ],
    );
  }
}

Widget _changeTile(
  BuildContext context,
  RegistryData row,
  int index, {
  bool issue = false,
  bool history = false,
}) {
  return ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: Text(
      _text(
        row['label'] ?? row['address'],
        _text(row['message'], 'Запись № ${index + 1}'),
      ),
      style: _strong,
    ),
    subtitle: Text(
      [
        if (_sheetRow(row).isNotEmpty) _sheetRow(row),
        ?_labels[row['kind']],
        ?_labels[row['action']],
        if (row['address'] != null) _text(row['message']),
      ].join(' · '),
    ),
    children: [
      if (issue)
        _info(context, _text(row['message']), warning: true)
      else
        for (final key in ['before', 'after'])
          if (row[key] != null)
            _panel(
              key == 'before'
                  ? 'Было'
                  : history
                  ? 'Стало'
                  : 'После обработки',
              [
                row[key] is Map
                    ? _values(context, _fields(_map(row[key])))
                    : Text(_text(row[key])),
              ],
            ),
    ],
  );
}

Widget _tableDialog(
  BuildContext context,
  String title,
  List<Widget> children,
) => Dialog(
  insetPadding: const EdgeInsets.all(14),
  child: Container(
    padding: const EdgeInsets.all(14),
    width: 760,
    height: 740,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const CloseButton(),
          ],
        ),
        ...children,
      ],
    ),
  ),
);

class _OriginalRows extends ConsumerStatefulWidget {
  const _OriginalRows({required this.row, this.company = false});
  final RegistryData row;
  final bool company;
  @override
  ConsumerState<_OriginalRows> createState() => _OriginalRowsState();
}

class _OriginalRowsState extends ConsumerState<_OriginalRows> {
  String q = '', sheet = '';
  final names = <String>{};
  String? license;
  bool skipped = false, grouped = false;
  int offset = 0;
  Timer? timer;
  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sheets = {..._map(_map(widget.row['stats'])['sheets'])};
    for (final name in names) {
      sheets.putIfAbsent(name, () => null);
    }
    final hideFilters =
        MediaQuery.viewInsetsOf(context).bottom != 0 ||
        MediaQuery.sizeOf(context).height < 450;
    final grant = ref.watch(registryAccessProvider).value;
    if (grant == null ||
        !grant.allows('originals') ||
        grant.territories.isNotEmpty) {
      return AlertDialog(
        title: const Text('Доступ к исходным строкам закрыт'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
        ],
      );
    }
    return _tableDialog(context, 'Исходные данные', [
      TextField(
        decoration: const InputDecoration(
          hintText: 'Найти в строках',
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: (v) {
          timer?.cancel();
          timer = Timer(const Duration(milliseconds: 350), () {
            if (mounted) {
              setState(() {
                offset = 0;
                q = v.trim();
              });
            }
          });
        },
      ),
      if (sheets.isNotEmpty && !hideFilters)
        _dropdown(
          widget.row['source'] == 'docx' ? 'Раздел' : 'Лист',
          sheet,
          {
            '': widget.row['source'] == 'docx' ? 'Все разделы' : 'Все листы',
            for (final s in sheets.keys)
              if (s.isNotEmpty) s: sheets[s] == null ? s : '$s · ${sheets[s]}',
          },
          (v) => setState(() {
            sheet = v;
            offset = 0;
          }),
        ),
      if (!hideFilters)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                label: const Text('Только пропущенные'),
                selected: skipped,
                onSelected: (v) => setState(() {
                  skipped = v;
                  offset = 0;
                }),
              ),
              if (widget.company || widget.row['source'] == 'gji') ...[
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('По лицензиям'),
                  selected: grouped,
                  onSelected: (v) => setState(() {
                    grouped = v;
                    offset = 0;
                  }),
                ),
              ],
              if (license != null) ...[
                const SizedBox(width: 8),
                InputChip(
                  label: Text('Лицензия № $license'),
                  onDeleted: () => setState(() {
                    license = null;
                    offset = 0;
                  }),
                ),
              ],
            ],
          ),
        ),
      Expanded(
        child: _Load(
          request: registryRequest(
            '/${widget.company ? 'organizations' : 'imports'}/${widget.row['id']}/rows',
            {
              'limit': 30,
              'offset': offset,
              if (grouped) 'group': 'license',
              if (skipped) 'skipped': true,
              'license_number': ?license,
              if (q.isNotEmpty) 'q': q,
              if (sheet.isNotEmpty) 'sheet': sheet,
            },
          ),
          builder: (r) {
            final items = _items(r['items']);
            final sections = (r['sheets'] as List? ?? const [])
                .map(_text)
                .where((s) => s.isNotEmpty)
                .toSet();
            if (!names.containsAll(sections)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => names.addAll(sections));
              });
            }
            return Column(
              children: [
                if (!hideFilters)
                  _Pager(
                    total: r['total'],
                    offset: offset,
                    limit: 30,
                    onPage: (next) => setState(() => offset = next),
                  ),
                Expanded(
                  child: items.isEmpty
                      ? const Center(
                          child: Text('Строк по выбранным условиям нет.'),
                        )
                      : ListView.builder(
                          key: ValueKey((
                            q,
                            sheet,
                            offset,
                            skipped,
                            grouped,
                            license,
                          )),
                          itemCount: items.length,
                          itemBuilder: (context, index) {
                            final row = items[index],
                                cells = _map(row['values']);
                            final coordinates = _map(row['cells']);
                            final number = _text(row['license_number']);
                            final parsed = _map(row['parsed']);
                            final header =
                                grouped &&
                                (index == 0 ||
                                    _text(items[index - 1]['license_number']) !=
                                        number);
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (header) ...[
                                  _gap,
                                  _badge(
                                    number.isEmpty
                                        ? 'Без номера лицензии'
                                        : 'Лицензия № $number',
                                    AppTheme.accent(context),
                                  ),
                                ],
                                if (widget.company)
                                  Text(
                                    _text(row['filename']),
                                    style: _muted(context),
                                  ),
                                ExpansionTile(
                                  tilePadding: EdgeInsets.zero,
                                  title: Text(
                                    '${_text(row['sheet'], 'Таблица')} · строка ${row['row']}${row['skipped'] == true ? ' · Пропущена' : ''}',
                                    style: _strong,
                                  ),
                                  subtitle: Text(
                                    cells.values
                                        .where((v) => _text(v).isNotEmpty)
                                        .take(4)
                                        .join(' · '),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  children: [
                                    if (widget.company &&
                                        row['import_id'] != null)
                                      TextButton(
                                        onPressed: () => _open(
                                          context,
                                          importId: row['import_id'],
                                        ),
                                        child: Text(
                                          'Открыть загрузку № ${row['import_id']}',
                                        ),
                                      ),
                                    if (number.isNotEmpty && number != license)
                                      TextButton(
                                        onPressed: () => setState(() {
                                          license = number;
                                          offset = 0;
                                        }),
                                        child: Text(
                                          'Все строки лицензии № $number',
                                        ),
                                      ),
                                    if (row['hidden'] == true)
                                      _info(
                                        context,
                                        'Скрытая строка исходного файла',
                                      ),
                                    if (row['skipped'] == true ||
                                        row['message'] != null)
                                      _info(
                                        context,
                                        _text(
                                          row['message'],
                                          'Строка не вошла в назначения.',
                                        ),
                                        warning: true,
                                      ),
                                    if (parsed.isNotEmpty)
                                      _panel('Распознанные значения', [
                                        _values(
                                          context,
                                          _fields({
                                            for (final e in parsed.entries)
                                              if (e.value is! Map)
                                                e.key: e.value,
                                          }),
                                        ),
                                        for (final e in parsed.entries)
                                          if (e.value is Map) ...[
                                            Text(
                                              _labels[e.key] ?? e.key,
                                              style: _strong,
                                            ),
                                            _values(
                                              context,
                                              _fields(_map(e.value)),
                                            ),
                                          ],
                                      ]),
                                    _panel('Исходные значения', [
                                      _values(context, {
                                        for (final e in cells.entries)
                                          _text(coordinates[e.key], e.key):
                                              e.value,
                                      }),
                                    ]),
                                    for (final field in const {
                                      'links': 'Ссылки',
                                      'comments': 'Комментарии',
                                      'formulas': 'Формулы',
                                      'errors': 'Ошибки ячеек',
                                      'auto_numbers': 'Нумерация',
                                    }.entries)
                                      if (_map(row[field.key]).isNotEmpty)
                                        _panel(field.value, [
                                          _values(
                                            context,
                                            _map(row[field.key]),
                                          ),
                                        ]),
                                    for (final entry in _map(
                                      row['inherited'],
                                    ).entries)
                                      _values(context, {
                                        'Ячейка ${entry.key} из строки ${_map(entry.value)['row']}':
                                            _map(entry.value)['value'],
                                      }),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    ]);
  }
}

void _issuePage(
  BuildContext context,
  RegistryData row,
  RegistryAccess rights,
  int? revision,
) {
  final service = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(registryServiceProvider);
  Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Проверка')),
        body: _IssueCard(
          issue: row,
          rights: rights,
          revision: revision,
          standalone: true,
          originalScope: service,
        ),
      ),
    ),
  );
}

class _IssueCard extends ConsumerWidget {
  const _IssueCard({
    super.key,
    required this.issue,
    required this.rights,
    this.revision,
    this.standalone = false,
    this.originalScope,
  });
  final RegistryData issue;
  final RegistryAccess rights;
  final int? revision;
  final bool standalone;
  final RegistryService? originalScope;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(registryAccessProvider).value;
    if ((standalone && ref.watch(registryServiceProvider) != originalScope) ||
        !ref
            .watch(permissionStateProvider)
            .hasPermission(PermissionKey.managementCompanyRead) ||
        !rights.sameGrant(current)) {
      return _empty('Доступ изменился', 'Вернитесь в реестр.');
    }
    final house = _integer(issue['house_id']);
    final open = (issue['status'] ?? 'open') == 'open';
    final detail = _map(issue['details']);
    final canResolve =
        open &&
        _canCurate(issue, rights) &&
        revision != null &&
        _map(issue['details'])['overlap'] != true;
    return _page(context, [
      _panel(_text(issue['address'], 'Вопрос № ${issue['id']}'), [
        _info(context, _text(issue['message']), warning: true),
        _values(context, {
          'Категория': issue['category'],
          'Дней в очереди': issue['age_days'],
          'Решение': issue['resolution'],
          'Пояснение': issue['status_reason'],
          'Время решения': _publicationTime(issue['status_changed_at']),
          'Территория': issue['territory'],
          'Источник': _source(issue['source']),
          'Строка': issue['row'],
          ..._fields({
            for (final e in detail.entries)
              if (!{'before', 'after', 'facts'}.contains(e.key)) e.key: e.value,
          }),
        }),
        if (issue['batch'] != null &&
            rights.canImport &&
            rights.source(_text(issue['source'])))
          TextButton(
            onPressed: () => _open(context, importId: issue['batch']),
            child: Text('Открыть загрузку № ${issue['batch']}'),
          ),
        for (final k in ['before', 'after'])
          if (detail[k] != null)
            _panel(
              k == 'before' ? 'Прежнее значение' : 'Предложение источника',
              [
                if (detail[k] is Map)
                  _values(context, _fields(_map(detail[k])))
                else
                  Text(_text(detail[k])),
              ],
            ),
        if (house != null)
          _Load(
            request: registryRequest('/houses/$house'),
            builder: (r) {
              final history = _items(
                r['history'],
              ).where((f) => f['void'] != true).toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('На карте · ${_line(r)}', style: _strong),
                  for (final entry in history)
                    _info(
                      context,
                      '${_source(entry['source'])} · ${_evidence(entry)}',
                      icon: Icons.description_outlined,
                    ),
                  if (detail['overlap'] == true)
                    Text(
                      'Проверьте документы и сроки. При передаче дома другой УО сначала отдельно завершите пересекающиеся назначения. Затем откройте обновлённую карточку для нового решения.',
                      style: _muted(context),
                    ),
                ],
              );
            },
          ),
        if (issue['assigned'] == true && issue['mine'] != true)
          _info(context, 'В работе у другого куратора.')
        else if (open && _canCurate(issue, rights) && revision != null)
          _IssueClaim(
            issue: issue,
            rights: rights,
            revision: revision!,
            standalone: standalone,
          ),
        if (house != null)
          FilledButton.icon(
            onPressed: () => _open(
              context,
              houseId: house,
              issueId: open && _canCurate(issue, rights)
                  ? _integer(issue['id'])
                  : null,
            ),
            icon: const Icon(Icons.apartment),
            label: const Text('Открыть дом'),
          ),
        if (canResolve)
          OutlinedButton(
            onPressed: () async {
              final ok = await _dialog<bool>(
                context,
                _TextCommand(
                  title: 'Закрыть вопрос',
                  rights: rights,
                  route: '/issues/${issue['id']}/resolve',
                  revision: revision!,
                  notice:
                      'Вопрос будет закрыт без изменения управления. Для назначения выберите дом и проверьте его документы.',
                ),
              );
              if (ok == true && context.mounted) {
                _toast(context, 'Вопрос закрыт');
                if (standalone) Navigator.pop(context);
              }
            },
            child: const Text('Закрыть без назначения'),
          ),
        if (revision != null && _canCurate(issue, rights))
          TextButton(
            onPressed: () async {
              final ok = await _dialog<bool>(
                context,
                _TextCommand(
                  title: open
                      ? 'Отложить до получения документов'
                      : 'Открыть вопрос повторно',
                  rights: rights,
                  route: '/issues/${issue['id']}/${open ? "defer" : "reopen"}',
                  revision: revision!,
                  notice: open
                      ? 'Укажите недостающие документы. Вопрос перейдёт в список «Нужны документы». Назначение останется прежним.'
                      : 'Опишите новые сведения. Повторное открытие вопроса не меняет управление домом.',
                ),
              );
              if (ok == true && standalone && context.mounted) {
                Navigator.pop(context);
              }
            },
            child: Text(open ? 'Нужны документы' : 'Открыть повторно'),
          ),
      ]),
    ]);
  }
}
