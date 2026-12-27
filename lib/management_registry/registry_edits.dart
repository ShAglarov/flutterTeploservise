part of 'management_registry_screen.dart';

bool _canDecide(RegistryAccess rights, RegistryData h) =>
    rights.canDecideFor(h);

bool _currentGrant(
  WidgetRef ref,
  RegistryService service,
  RegistryAccess rights,
) {
  final access = ref.read(registryAccessProvider);
  return !access.isLoading &&
      !access.hasError &&
      rights.sameGrant(access.value) &&
      service == ref.read(registryServiceProvider) &&
      !ref.read(isOfflineProvider) &&
      ref
          .read(permissionStateProvider)
          .hasPermission(PermissionKey.managementCompanyRead);
}

Future<void> _editHouse(
  BuildContext context,
  RegistryAccess access,
  RegistryData h, {
  RegistryData? issue,
}) async {
  if (!_canDecide(access, h)) return;
  final id = access.allows('curate') ? _integer(issue?['id']) : null;
  final action = await _dialog<String>(context, _DecisionForm(access, h, id));
  if (action != null && context.mounted) {
    _toast(
      context,
      action == 'terminate'
          ? 'Прекращение опубликовано. Новую УО назначьте отдельным решением в обновлённой карточке.'
          : 'Решение опубликовано. Сведения на картах обновляются.',
    );
  }
}

class _DecisionForm extends ConsumerStatefulWidget {
  const _DecisionForm(this.rights, this.house, this.issueId);
  final RegistryAccess rights;
  final RegistryData house;
  final int? issueId;
  @override
  ConsumerState<_DecisionForm> createState() => _DecisionFormState();
}

const _operations = {
  'assign': 'Назначить управление',
  'change': 'Сменить УО',
  'basis': 'Изменить основание той же УО',
  'plan': 'Запланировать смену',
  'correct': 'Исправить ошибку',
  'extend': 'Продлить',
  'terminate': 'Завершить управление',
};

String _evidence(RegistryData row) => [
  if (row['void'] == true) 'Отменено',
  _line(row),
  _text(row['issuer']),
  _text(row['end_condition']),
  if (row['control_date'] != null) 'Контроль ${_date(row['control_date'])}',
  _text(row['document_url']),
  if (_map(row['termination']).isNotEmpty)
    'Акт о прекращении ${_terminationDetails(row)}',
].where((s) => s.isNotEmpty).join(' · ');

// Compare by record key. Two orders may share a number and have different issuers.
List<Widget> _affected(
  BuildContext context,
  RegistryData old,
  RegistryData next,
) {
  Map<String, String> facts(RegistryData h) => {
    for (final item in _items(h['history']))
      _text(item['fact_key'], _evidence(item)): _evidence(item),
  };
  final a = facts(old), b = facts(next);
  final keys = {...a.keys, ...b.keys}.where((key) => a[key] != b[key]);
  if (keys.isEmpty) return [];
  return [
    _gap,
    const Text('Затронутые периоды', style: _strong),
    for (final k in keys) ...[
      const Divider(),
      _values(context, {
        'Было': a[k] ?? 'Записи не было',
        'Будет': b[k] ?? 'Запись перестаёт действовать',
      }),
    ],
  ];
}

class _DecisionFormState extends ConsumerState<_DecisionForm> {
  final form = GlobalKey<FormState>();
  final number = TextEditingController(),
      issuer = TextEditingController(),
      reason = TextEditingController(),
      url = TextEditingController(),
      condition = TextEditingController();
  late String basis, start, name;
  late RegistryData h = widget.house;
  String? docDate, end, control, target, error;
  int? company;
  String mode = 'assign';
  bool saving = false, stale = false, conditional = false;
  bool get close => mode == 'terminate';
  bool get extend => mode == 'extend';
  bool get addressed => close || extend || mode == 'correct';
  bool get changed =>
      !addressed && h['company_id'] != null && company != h['company_id'];
  bool get fixed => close || extend;
  bool get association => basis == 'association';
  bool get license => basis == 'license_registry';
  List<RegistryData> records(String action) => _items(h['history'])
      .where(
        (e) =>
            e['void'] != true &&
            (action == 'terminate' || e['can_correct'] != false) &&
            _text(e['fact_key']).isNotEmpty &&
            e['company_id'] != null &&
            widget.rights.source(_text(e['basis'])) &&
            (action != 'extend' || _documentEnd(e) != null),
      )
      .toList();
  RegistryData? get selected =>
      records(mode).where((e) => e['fact_key'] == target).firstOrNull;

  // The register uses [start, end). A new appointment on the first day
  // outside the old term is valid without a second termination.
  List<RegistryData> get overlaps {
    if (addressed || (company == null && mode != 'change')) return [];
    final until = basis == 'temporary_order' ? null : _exclusive(end);
    final entries = [..._items(h['history'])];
    if (h['company_id'] != null &&
        !entries.any(
          (e) =>
              e['void'] != true &&
              e['company_id'] == h['company_id'] &&
              e['basis'] == h['basis'] &&
              e['start'] == h['start'] &&
              e['number'] == h['number'],
        )) {
      entries.add(h);
    }
    return entries.where((e) {
      final effectiveEnd = _effectiveEnd(e);
      return e['void'] != true &&
          e['company_id'] != null &&
          e['company_id'] != company &&
          (company != null || e['company_id'] == h['company_id']) &&
          (effectiveEnd == null || start.compareTo(effectiveEnd) < 0) &&
          (until == null || _text(e['start']).compareTo(until) < 0);
    }).toList();
  }

  bool get needsExtract =>
      license &&
      !close &&
      !_items(h['history']).any(
        (e) =>
            e['void'] != true &&
            e['company_id'] == company &&
            e['basis'] == basis &&
            _text(e['number']) == number.text.trim() &&
            e['start'] == start &&
            e['end'] == _exclusive(end) &&
            (e['source'] == 'gji' || _text(e['document_url']).isNotEmpty),
      );
  String get preferred => widget.rights.source(_text(h['basis']))
      ? h['basis']
      : widget.rights.source('association') &&
            _items(h['gis']).any((g) => g['gis_only_association'] == true)
      ? 'association'
      : widget.rights.allows('admin')
      ? 'competition'
      : 'license_registry';

  @override
  void initState() {
    super.initState();
    operation('assign');
  }

  void operation(String value, {String? record}) {
    mode = value;
    error = null;
    reason.clear();
    target = null;
    if (addressed) {
      final options = records(mode);
      final act = options
          .where(
            (e) =>
                e['basis'] == h['basis'] &&
                e['company_id'] == h['company_id'] &&
                e['start'] == h['start'] &&
                e['number'] == h['number'] &&
                e['issuer'] == h['issuer'],
          )
          .toList();
      target = record ?? act.singleOrNull?['fact_key'];
    }
    final row = addressed ? selected : h;
    company = value == 'change' ? null : _integer(row?['company_id']);
    name = company == null ? '' : _text(row?['company_name']);
    basis = addressed && row != null ? row['basis'] : preferred;
    if (mode == 'basis') {
      basis = _bases.keys.firstWhere(
        (b) => widget.rights.source(b) && b != h['basis'],
      );
    }
    document(addressed || mode == 'assign' && basis == h['basis'] ? row : null);
  }

  void document(RegistryData? r, {bool keepPeriod = false}) {
    // Termination is a different legal act, never copy the appointment.
    number.text = close ? '' : _text(r?['number']);
    issuer.text = close
        ? ''
        : _text(
            r?['issuer'],
            association ? 'Общее собрание собственников' : '',
          );
    docDate = close ? null : r?['document_date'];
    url.text = close || license ? '' : _text(r?['document_url']);
    if (!keepPeriod) {
      start = close ? '' : _text(r?['start'], _today());
      final last = DateTime.tryParse(_text(_documentEnd(r)));
      end = close || last == null
          ? null
          : _iso(DateTime.utc(last.year, last.month, last.day - 1));
    }
    control = r?['control_date'];
    condition.text = _text(r?['end_condition']);
    conditional =
        !close &&
        !extend &&
        basis == 'temporary_order' &&
        condition.text.isNotEmpty &&
        end == null;
  }

  @override
  void dispose() {
    for (final c in [number, issuer, reason, url, condition]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<RegistryData?> addCompany() async {
    final revision = h['revision'] as int;
    final created = await _editCompany(context, widget.rights, null, revision);
    if (!mounted || created == null) return null;
    // The creation used the house draft's exact revision, so it is safe to
    // advance it by this one company-only release, never by unrelated edits.
    if (created['revision'] != revision + 1 || created['id'] is! int) {
      setState(() {
        stale = true;
        error = 'УО создана. Обновите карточку дома и выберите организацию.';
      });
      return null;
    }
    setState(() => h = {...h, 'revision': created['revision']});
    return created;
  }

  Future<void> choose() async {
    final result = await _dialog<RegistryData>(
      context,
      _CompanyPicker(
        exclude: mode == 'change' ? h['company_id'] : null,
        create: widget.rights.canEditCompanies && h['revision'] is int
            ? addCompany
            : null,
      ),
    );
    if (mounted && result != null && company != result['id']) {
      setState(() {
        error = null;
        company = result['id'];
        name = result['name'];
        if (!addressed &&
            mode != 'basis' &&
            widget.rights.source('association') &&
            RegExp(
              r'^(тсж|тсн|жск|жк|жнк|тсжн|товарищество собственников (жилья|недвижимости)|жилищный кооператив|жилищно[- ]строительный кооператив)(?:[^а-яёa-z0-9]|$)',
            ).hasMatch(name.trim().toLowerCase())) {
          basis = 'association';
        }
        document(
          mode == 'assign' && basis == h['basis'] && !changed ? h : null,
          keepPeriod: mode == 'change' || mode == 'plan',
        );
      });
    }
  }

  String? validate() {
    if (addressed && selected == null) {
      return 'Выберите конкретную запись в истории дома.';
    }
    if (company == null) return 'Выберите управляющую организацию.';
    if (overlaps.isNotEmpty) {
      return 'Сначала завершите пересекающиеся назначения другой УО.';
    }
    if (close) {
      if (start.isEmpty) return 'Выберите первый день без управления.';
      final until = _effectiveEnd(selected!);
      if (start.compareTo(_text(selected?['start'])) < 0 ||
          (until != null && start.compareTo(until) >= 0)) {
        return 'На выбранную дату основание должно ещё действовать.';
      }
    }
    if (mode == 'plan' && start.compareTo(_today()) <= 0) {
      return 'Для будущей смены укажите дату позже сегодняшней.';
    }
    if (docDate == null) return 'Укажите дату документа.';
    if (conditional && (control == null || control!.compareTo(start) < 0)) {
      return 'Укажите контрольную дату не раньше начала управления.';
    }
    if (!close && !conditional && basis == 'temporary_order' && end == null) {
      return 'Укажите срок по постановлению или условие прекращения и дату проверки.';
    }
    if (!close && !conditional && end != null && end!.compareTo(start) < 0) {
      return 'Срок не может закончиться до начала управления.';
    }
    if (extend &&
        (end == null ||
            _exclusive(end)!.compareTo(_text(_documentEnd(selected))) <= 0)) {
      return 'Укажите более поздний срок.';
    }
    final link = url.text.trim();
    if (needsExtract && link.isEmpty) {
      return 'Приложите ссылку HTTPS на выписку ГЖИ о включении этого дома на указанный период.';
    }
    if (link.isNotEmpty) {
      final uri = Uri.tryParse(link);
      if (uri == null ||
          !uri.isScheme('https') ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          RegExp(r'\s').hasMatch(link)) {
        return 'Укажите ссылку HTTPS без логина и пароля.';
      }
    }
    return null;
  }

  Future<void> conflict(RegistryService service, Object e) async {
    final fresh = await service.get('/houses/${h['id']}');
    if (!mounted) return;
    if (fresh['revision'] == h['revision']) {
      setState(() {
        error = _message(e);
        saving = false;
      });
      return;
    }
    final old = h;
    setState(() => saving = false);
    final ok = await _confirm(
      context,
      'Версия реестра изменилась',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _values(context, {
            'Версия ${old['revision']}': _line(old),
            'Версия ${fresh['revision']}': _line(fresh),
          }),
          ..._affected(context, old, fresh),
          _info(
            context,
            'Прежде чем публиковать, заново проверьте документ и период на новой версии. Текущий черновик будет сброшен.',
            warning: true,
          ),
        ],
      ),
      accept: 'Проверить заново',
    );
    if (!mounted) return;
    refreshRegistry(ref);
    if (!ok ||
        !_canDecide(widget.rights, fresh) ||
        (widget.issueId != null &&
            !_items(fresh['issues']).any((i) => i['id'] == widget.issueId))) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      h = fresh;
      saving = false;
      reason.clear();
      operation('assign');
    });
  }

  Future<void> submit() async {
    if (saving || stale) return;
    setState(() => error = validate());
    if (!form.currentState!.validate() || error != null) return;
    final value = <String, dynamic>{
      'action': addressed ? mode : 'assign',
      if (addressed) 'target_key': target,
      'company_id': company,
      'basis': basis,
      'number': number.text.trim(),
      'document_date': docDate,
      'start': start,
      if (!close && !conditional && end != null) 'end': _exclusive(end),
      if (conditional) ...{
        'control_date': control,
        'end_condition': condition.text.trim(),
      },
      if (url.text.trim().isNotEmpty) 'document_url': url.text.trim(),
      if (issuer.text.trim().isNotEmpty) 'issuer': issuer.text.trim(),
      'reason': reason.text.trim(),
      'revision': h['revision'],
      if (!close) 'issue_id': ?widget.issueId,
    };
    if ((value['reason'] as String).length > 1000) {
      setState(() => error = 'Обоснование не должно превышать 1000 символов.');
      return;
    }
    final service = ref.read(registryServiceProvider);
    final route = '/houses/${h['id']}/decisions';
    if (!_currentGrant(ref, service, widget.rights)) {
      setState(() => error = 'Проверьте права и подключение к реестру.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => saving = true);
    try {
      final next = await service.submit(route, {
        ...value,
        'preview': true,
      }, widget.rights);
      if (!mounted) return;
      if (next['preview'] != true ||
          next['id'] != h['id'] ||
          next['revision'] != h['revision']) {
        setState(() {
          saving = false;
          stale = true;
          error = 'Проверка не подтверждена сервером. Обновите сведения.';
        });
        refreshRegistry(ref);
        return;
      }
      setState(() => saving = false);
      final confirm = await _confirm(
        context,
        'Проверка решения',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_text(h['address']), style: _strong),
            _gap,
            _values(context, {
              'Действие': _operations[mode],
              'Было': _line(h),
              if (close) ...{
                'Выбранное основание': _evidence(selected!),
                'Акт о прекращении': _doc(value),
                'Выдал': value['issuer'],
                'Ссылка на акт': value['document_url'],
              },
              'Решение': close
                  ? 'Завершить выбранное основание с ${_date(start)}'
                  : _evidence({
                      ...value,
                      'company_name': name,
                      if (basis == 'temporary_order' &&
                          (!addressed || selected?['auto_renew'] == true))
                        'auto_renew': true,
                    }),
              'Будет на сегодня': _line(next),
              'Источник': association
                  ? 'Решение собственников'
                  : license
                  ? 'ГЖИ'
                  : 'Администрация',
              'Причина': value['reason'],
            }),
            if (close)
              _info(
                context,
                'Прекратится только выбранное основание. Для передачи дома другой УО потребуется отдельное решение в обновлённой карточке.',
                warning: true,
              ),
            if (next['in_registry'] == true &&
                h['in_registry'] == true &&
                !changed &&
                !license)
              _info(
                context,
                'Подтверждение ГЖИ о включении этого дома у той же УО сохраняется.',
              ),
            if (start.compareTo(_today()) < 0 && !extend)
              _info(
                context,
                'Решение затрагивает прошлый период. Проверьте историю дома.',
                warning: true,
              ),
            ..._affected(context, h, next),
            if ({'conflict', 'basis_review'}.contains(next['status']))
              _info(
                context,
                'После публикации сохранится спор. Проверьте пересечения оснований.',
                warning: true,
              ),
            _info(
              context,
              'Изменение коснётся этого дома во всех организациях. Местные характеристики и заметки сохранятся.',
              warning: true,
            ),
          ],
        ),
        accept: close ? 'Опубликовать прекращение' : 'Опубликовать',
      );
      if (!mounted) return;
      if (!confirm) {
        setState(() => saving = false);
        return;
      }
      if (!_currentGrant(ref, service, widget.rights)) {
        setState(() {
          saving = false;
          stale = true;
          error = 'Сеанс изменён. Проверьте права.';
        });
        return;
      }
      setState(() => saving = true);
      await service.submit(route, value, widget.rights);
      if (!mounted) return;
      refreshRegistry(ref);
      Navigator.pop(context, mode);
    } catch (e) {
      if (!mounted) return;
      if (e is DioException && e.response?.statusCode == 409) {
        try {
          await conflict(service, e);
          return;
        } catch (_) {
          if (!mounted) return;
        }
      }
      stale = _accessChanged(e);
      if (stale) refreshRegistry(ref);
      setState(() {
        saving = false;
        error = _message(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rights = widget.rights;
    final blockers = overlaps;
    final terminable = records('terminate').map((e) => e['fact_key']).toSet();
    final allowed = _bases.keys
        .where((b) => rights.source(b) && (mode != 'basis' || b != h['basis']))
        .toSet();
    final known = h['company_id'] != null;
    final ops = <String>{
      'assign',
      'plan',
      if (known) 'change',
      if (known && _bases.keys.any((b) => b != h['basis'] && rights.source(b)))
        'basis',
      for (final m in ['extend', 'correct', 'terminate'])
        if (records(m).isNotEmpty) m,
    };
    return _formDialog(
      context,
      widget.issueId != null
          ? 'Решение по вопросу № ${widget.issueId}'
          : 'Изменить управление',
      AbsorbPointer(
        absorbing: saving,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_text(h['address']), style: _strong),
              Text(_line(h), style: _muted(context)),
              _dropdown(
                'Действие',
                mode,
                _operations,
                (v) => setState(() => operation(v)),
                allowed: ops,
              ),
              if (addressed) ...[
                _dropdown(
                  'Запись в истории',
                  target ?? '',
                  {
                    '': 'Выберите решение',
                    for (final e in records(mode))
                      _text(e['fact_key']): _evidence(e),
                  },
                  (v) => setState(() {
                    target = v;
                    error = null;
                    reason.clear();
                    final r = selected;
                    company = _integer(r?['company_id']);
                    name = _text(r?['company_name']);
                    basis = r?['basis'] ?? preferred;
                    document(r);
                  }),
                  allowed: records(
                    mode,
                  ).map((e) => _text(e['fact_key'])).toSet(),
                ),
                if (selected != null) _info(context, _evidence(selected!)),
              ] else ...[
                if (mode != 'basis') ...[
                  _gap,
                  OutlinedButton.icon(
                    onPressed: choose,
                    icon: const Icon(Icons.search_rounded),
                    label: Text(
                      name.isEmpty ? 'Выбрать УО по названию или ИНН' : name,
                    ),
                  ),
                ],
                _dropdown(
                  'Основание',
                  basis,
                  {for (final key in allowed) key: _bases[key]!},
                  (v) => setState(() {
                    basis = v;
                    document(
                      mode == 'assign' && v == h['basis'] && !changed
                          ? h
                          : null,
                      keepPeriod: mode == 'change' || mode == 'plan',
                    );
                  }),
                ),
              ],
              if (blockers.isNotEmpty) ...[
                _info(
                  context,
                  blockers.any((e) => e['auto_renew'] == true)
                      ? 'Сроки пересекаются. Временное управление продолжается после срока постановления. Для передачи дома сначала отдельно оформите прекращение.'
                      : 'Сроки пересекаются. Сначала опубликуйте прекращение прежнего управления, затем назначьте новую УО в обновлённой карточке. Если окончание уже указано, можно выбрать начало после последнего дня управления.',
                  warning: true,
                ),
                for (final e in blockers) ...[
                  Text(_evidence(e), style: _strong),
                  if (terminable.contains(e['fact_key']))
                    OutlinedButton.icon(
                      onPressed: () => setState(
                        () => operation('terminate', record: e['fact_key']),
                      ),
                      icon: const Icon(Icons.event_busy_outlined),
                      label: const Text('Оформить прекращение'),
                    )
                  else
                    Text(
                      'Для завершения этой записи обратитесь к оператору с допуском к источнику «${{'license_registry', 'association'}.contains(e['basis']) ? 'ГЖИ' : 'Администрация'}».',
                      style: _muted(context),
                    ),
                  _gap,
                ],
              ],
              if (close)
                _info(
                  context,
                  'Укажите реквизиты отдельного акта о прекращении. Выбранная запись перестанет действовать с первого дня без управления.',
                ),
              if (basis == 'temporary_order' &&
                  blockers.isEmpty &&
                  (!addressed || selected?['auto_renew'] == true))
                _info(
                  context,
                  close
                      ? 'Первый день без управления может быть позже срока по постановлению.'
                      : 'После срока по постановлению управление продлевается автоматически до отдельного решения о прекращении. Для продления срока самого документа выберите «Продлить».',
                ),
              if (association && !close)
                _info(
                  context,
                  'Укажите номер и дату протокола о выборе ТСЖ, ТСН или кооператива. Номер лицензии не нужен.',
                ),
              if (blockers.isEmpty) ...[
                _field(
                  number,
                  close
                      ? 'Номер акта о прекращении'
                      : license
                      ? 'Номер лицензии'
                      : basis == 'competition' || association
                      ? 'Номер протокола'
                      : 'Номер постановления',
                  enabled: !extend || _text(selected?['number']).isEmpty,
                ),
                if (!extend || selected?['document_date'] == null)
                  _day(
                    context,
                    close
                        ? 'Дата акта о прекращении'
                        : license
                        ? 'Дата документа ГЖИ'
                        : 'Дата документа',
                    docDate,
                    (v) => setState(() => docDate = v),
                  ),
                if (close ||
                    (!license &&
                        (!extend || _text(selected?['issuer']).isEmpty)))
                  _field(
                    issuer,
                    close
                        ? 'Орган, выдавший акт'
                        : association
                        ? 'Кто принял решение'
                        : basis == 'competition'
                        ? 'Организатор конкурса'
                        : 'Орган администрации',
                  ),
                if (license && !close)
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: number,
                    builder: (context, _, _) {
                      final required = needsExtract;
                      return Column(
                        children: [
                          _info(
                            context,
                            required
                                ? 'Подтвердите выпиской ГЖИ включение этого дома в лицензию выбранной УО на весь указанный период.'
                                : 'Включение этого дома в лицензию на указанный период уже подтверждено. Повторно прикладывать ссылку не требуется.',
                          ),
                          _field(
                            url,
                            'Ссылка на выписку ГЖИ',
                            hint: 'https://…',
                            required: required,
                          ),
                        ],
                      );
                    },
                  )
                else
                  _field(
                    url,
                    close
                        ? 'Ссылка на акт о прекращении'
                        : 'Ссылка на документ',
                    hint: 'https://…',
                    required: false,
                  ),
              ],
              if (!extend)
                _day(
                  context,
                  close
                      ? 'Первый день без управления'
                      : license
                      ? 'Дата включения'
                      : 'Начало управления',
                  start.isEmpty ? null : start,
                  (v) => setState(() {
                    start = v!;
                    error = null;
                  }),
                ),
              if (!fixed && basis == 'temporary_order')
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Прекращение по условию'),
                  value: conditional,
                  onChanged: (v) => setState(() => conditional = v),
                ),
              if (conditional) ...[
                _field(condition, 'Условие прекращения', lines: 2),
                _day(
                  context,
                  'Контрольная дата',
                  control,
                  (v) => setState(() => control = v),
                ),
              ] else if (!close)
                _day(
                  context,
                  basis == 'temporary_order'
                      ? 'Срок по постановлению включительно'
                      : 'Последний день включительно',
                  end,
                  (v) => setState(() => end = v),
                  clear: !extend,
                ),
              if (blockers.isEmpty)
                _field(
                  reason,
                  'Обоснование решения',
                  lines: 2,
                  hint: 'Что изменилось и почему',
                ),
            ],
          ),
        ),
      ),
      stale ? 'Сведения устарели' : 'Проверить',
      stale || blockers.isNotEmpty ? null : submit,
      error: error,
      waiting: saving,
    );
  }
}

bool _accessChanged(Object e) =>
    e is DioException && {403, 409}.contains(e.response?.statusCode);

class _CompanyPicker extends ConsumerStatefulWidget {
  const _CompanyPicker({this.inn, this.exclude, this.create});
  final String? inn;
  final int? exclude;
  final Future<RegistryData?> Function()? create;
  @override
  ConsumerState<_CompanyPicker> createState() => _CompanyPickerState();
}

class _CompanyPickerState extends ConsumerState<_CompanyPicker> {
  late final search = TextEditingController(text: widget.inn);
  late String query = widget.inn ?? '';
  int offset = 0;
  Timer? timer;
  void onSearch(String v) {
    timer?.cancel();
    setState(() {});
    timer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          query = v.trim();
          offset = 0;
        });
      }
    });
  }

  Future<void> create() async {
    FocusScope.of(context).unfocus();
    final created = await widget.create!();
    if (mounted && created != null) Navigator.pop(context, created);
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(14),
    child: Container(
      width: 480,
      height: 550,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(child: Text('Выбрать УО', style: _strong)),
              if (widget.create != null &&
                  MediaQuery.viewInsetsOf(context).bottom > 0)
                IconButton(
                  onPressed: create,
                  icon: const Icon(Icons.add_business_outlined),
                  tooltip: 'Добавить УО',
                ),
              CloseButton(onPressed: () => Navigator.pop(context)),
            ],
          ),
          _gap,
          IosSearchBar(
            controller: search,
            onChanged: onSearch,
            onClear: () => onSearch(''),
            hintText: 'Название или ИНН',
          ),
          if (widget.create != null &&
              MediaQuery.viewInsetsOf(context).bottom == 0)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: create,
                icon: const Icon(Icons.add_business_outlined, size: 18),
                label: const Text('Добавить УО'),
              ),
            ),
          Expanded(
            child: _Load(
              request: registryRequest('/organizations', {
                'q': query,
                'offset': offset,
                'limit': 30,
              }),
              builder: (r) {
                final items = _items(r['items']);
                if (items.isEmpty) {
                  return _empty(
                    'Организация не найдена',
                    'Проверьте название или ИНН.',
                  );
                }
                return Column(
                  children: [
                    _Pager(
                      total: r['total'],
                      offset: offset,
                      limit: 30,
                      onPage: (v) => setState(() => offset = v),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (_, index) {
                          final item = items[index];
                          final allowed =
                              item['archived'] != true &&
                              item['id'] != widget.exclude &&
                              (widget.inn == null || item['inn'] == widget.inn);
                          return ListTile(
                            title: Text(_text(item['name'])),
                            subtitle: Text(
                              'ИНН ${_text(item['inn'])} · № ${item['id']}',
                            ),
                            enabled: allowed,
                            onTap: allowed
                                ? () => Navigator.pop(context, item)
                                : null,
                          );
                        },
                      ),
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

Future<RegistryData?> _editCompany(
  BuildContext context,
  RegistryAccess rights,
  RegistryData? company,
  int revision,
) async {
  if (!rights.canEditCompanies) return null;
  final id = company?['id'];
  RegistryData? saved;
  final ok = await _dialog<bool>(
    context,
    _TextCommand(
      title: id == null ? 'Добавить УО' : 'Изменить реквизиты',
      route: id == null ? '/organizations' : '/organizations/$id/corrections',
      rights: rights,
      revision: revision,
      labels: {
        'name': 'Наименование',
        if (id == null) ...{'inn': 'ИНН', 'ogrn': 'ОГРН или ОГРНИП'},
        'address': 'Адрес',
        'phone': 'Телефон',
        'email': 'Эл. почта',
      },
      initial: company ?? const {},
      onSaved: (result) => saved = result,
      notice:
          'Сведения об организации обновятся в общем справочнике. Назначения домов сохранятся.',
    ),
  );
  if (ok == true && context.mounted) {
    _toast(context, 'Сведения об УО сохранены');
    return saved;
  }
  return null;
}

Future<void> _companyAction(
  BuildContext context,
  RegistryAccess rights,
  RegistryData row,
  String mode,
) async {
  if (!rights.canEditCompanies || !rights.allows('curate')) return;
  final merge = mode == 'merge';
  final destination = merge
      ? await _dialog<RegistryData>(
          context,
          _CompanyPicker(inn: _text(row['inn']), exclude: row['id']),
        )
      : null;
  if (!context.mounted ||
      (merge &&
          (destination == null ||
              destination['inn'] != row['inn'] ||
              destination['id'] == row['id']))) {
    return;
  }
  final label = '«${row['name']}» № ${row['id']} · ИНН ${row['inn']}';
  final ok = await _dialog<bool>(
    context,
    _TextCommand(
      title: merge ? 'Объединить карточки УО' : 'Перенести УО в архив',
      rights: rights,
      route: '/organizations/${row['id']}/$mode',
      revision: row['revision'],
      extra: {if (merge) 'target_id': destination!['id']},
      notice: merge
          ? 'В общем реестре $label будет объединена с «${destination!['name']}» № ${destination['id']}. Проверьте ИНН и организацию, которая останется в справочнике.'
          : 'Карточка $label будет перенесена в архив для всех организаций.',
    ),
  );
  if (ok == true && context.mounted) {
    _toast(context, 'Общий справочник обновлён.');
  }
}

class _TextCommand extends ConsumerStatefulWidget {
  const _TextCommand({
    required this.title,
    required this.rights,
    required this.route,
    required this.revision,
    required this.notice,
    this.labels = const {},
    this.initial = const {},
    this.extra = const {},
    this.group = const [],
    this.revert = false,
    this.onSaved,
  });
  final String title, route, notice;
  final RegistryAccess rights;
  final int revision;
  final Map<String, String> labels;
  final RegistryData initial, extra;
  final List<RegistryData> group;
  final bool revert;
  final ValueChanged<RegistryData>? onSaved;
  @override
  ConsumerState<_TextCommand> createState() => _TextCommandState();
}

class _TextCommandState extends ConsumerState<_TextCommand> {
  final form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> fields;
  bool waiting = false, stale = false;
  String? error;
  @override
  void initState() {
    super.initState();
    fields = {
      for (final key in widget.labels.keys)
        key: TextEditingController(text: _text(widget.initial[key])),
      'reason': TextEditingController(),
    };
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (waiting || stale || !form.currentState!.validate()) return;
    final service = ref.read(registryServiceProvider);
    if (!_currentGrant(ref, service, widget.rights)) {
      setState(() => error = 'Проверьте права и подключение к реестру.');
      return;
    }
    if (fields.containsKey('inn') &&
        !RegExp(r'^\d{10}(\d{2})?$').hasMatch(fields['inn']!.text.trim())) {
      setState(() => error = 'Укажите ИНН из 10 или 12 цифр.');
      return;
    }
    final values = <String, dynamic>{
      ...widget.extra,
      for (final e in fields.entries)
        if (e.value.text.trim() != _text(widget.initial[e.key]))
          e.key: e.value.text.trim(),
      'revision': widget.revision,
      if (widget.group.isNotEmpty)
        'ids': [for (final row in widget.group) row['id']],
    };
    if (widget.labels.isNotEmpty && values.length == 2) {
      setState(() => error = 'Измените хотя бы одно поле карточки.');
      return;
    }
    setState(() {
      waiting = true;
      error = null;
    });
    try {
      final preview = widget.revert
          ? await service.submit(widget.route, {
              ...values,
              'preview': true,
            }, widget.rights)
          : null;
      if (!mounted) return;
      setState(() => waiting = false);
      final accept = await _confirm(
        context,
        widget.title,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (preview != null) ..._stats(context, preview),
            if (widget.group.isNotEmpty) _chosenRows(context, widget.group),
            _values(context, {
              for (final e in widget.labels.entries)
                if (values.containsKey(e.key) &&
                    values[e.key] != widget.initial[e.key])
                  e.value:
                      '${_text(widget.initial[e.key], '—')} → ${_text(values[e.key], '—')}',
              'Причина': values['reason'],
            }),
            _info(context, widget.notice, warning: true),
          ],
        ),
      );
      if (!mounted) return;
      if (!accept) return;
      if (!_currentGrant(ref, service, widget.rights)) {
        setState(() {
          stale = true;
          error = 'Сеанс изменён. Проверьте права.';
        });
        return;
      }
      setState(() => waiting = true);
      final result = await service.submit(widget.route, {
        ...values,
        if (widget.revert) 'preview': false,
      }, widget.rights);
      if (!mounted) return;
      widget.onSaved?.call(result);
      refreshRegistry(ref);
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      stale = _accessChanged(e);
      if (stale) refreshRegistry(ref);
      setState(() {
        waiting = false;
        error = _message(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => _formDialog(
    context,
    widget.title,
    Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.labels.isEmpty) Text(widget.notice),
          if (widget.route == '/organizations')
            _info(
              context,
              'УО появится в общем справочнике. Проверьте название и ИНН. Для назначения на дом нужно отдельное решение с основанием.',
            ),
          if (widget.group.isNotEmpty) _chosenRows(context, widget.group),
          for (final e in widget.labels.entries)
            _field(
              fields[e.key]!,
              e.value,
              required: {'name', 'inn'}.contains(e.key),
            ),
          _field(fields['reason']!, 'Обоснование', lines: 2, max: 1000),
        ],
      ),
    ),
    'Проверить',
    stale ? null : submit,
    error: error,
    waiting: waiting,
  );
}
