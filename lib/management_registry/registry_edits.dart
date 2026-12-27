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
  RegistryData next, {
  Widget Function(BuildContext, Map<String, dynamic>) values = _values,
}) {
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
      values(context, {
        'Было': a[k] ?? 'Записи не было',
        'Будет': b[k] ?? 'Запись перестаёт действовать',
      }),
    ],
  ];
}

Widget _decisionConfirmValues(
  BuildContext context,
  Map<String, dynamic> fields,
) {
  final cs = Theme.of(context).colorScheme;
  final labelColor = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.28);
  return LayoutBuilder(
    builder: (context, box) {
      final stack =
          box.maxWidth < 310 * MediaQuery.textScalerOf(context).scale(1);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final e in fields.entries)
            if (_text(e.value).isNotEmpty)
              Padding(
                padding: EdgeInsets.only(bottom: stack ? 9 : 7),
                child: stack
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.key,
                            style: TextStyle(
                              color: labelColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          SelectableText(
                            _text(e.value),
                            style: const TextStyle(
                              fontSize: 13.5,
                              height: 1.4,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 4,
                            child: Text(
                              e.key,
                              style: TextStyle(
                                color: labelColor,
                                fontSize: 12.5,
                                height: 1.35,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 7,
                            child: SelectableText(
                              _text(e.value),
                              style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
        ],
      );
    },
  );
}

Future<bool> _decisionConfirm(
  BuildContext context,
  Widget details, {
  required String accept,
}) async =>
    await _dialog<bool>(
      context,
      Builder(
        builder: (ctx) {
          final scale = MediaQuery.textScalerOf(ctx).scale(1);
          final compact = MediaQuery.sizeOf(ctx).width < 420 * scale;
          return AlertDialog(
            insetPadding: EdgeInsets.symmetric(
              horizontal: compact ? 12 : 24,
              vertical: compact ? 14 : 24,
            ),
            titlePadding: EdgeInsets.fromLTRB(
              compact ? 16 : 24,
              compact ? 14 : 20,
              compact ? 16 : 24,
              compact ? 10 : 12,
            ),
            contentPadding: EdgeInsets.zero,
            actionsPadding: EdgeInsets.fromLTRB(
              compact ? 12 : 20,
              compact ? 8 : 10,
              compact ? 12 : 20,
              compact ? 10 : 14,
            ),
            clipBehavior: Clip.antiAlias,
            title: const Text(
              'Проверка решения',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            content: SizedBox(
              width: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(height: 1),
                  Flexible(
                    child: _DialogScrollArea(
                      padding: EdgeInsets.fromLTRB(
                        compact ? 16 : 24,
                        compact ? 10 : 12,
                        compact ? 16 : 24,
                        compact ? 14 : 16,
                      ),
                      child: details,
                    ),
                  ),
                  const Divider(height: 1),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Назад'),
              ),
              FilledButton(
                style: compact
                    ? FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      )
                    : null,
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(accept),
              ),
            ],
          );
        },
      ),
    ) ??
    false;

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
      final confirm = await _decisionConfirm(
        context,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_text(h['address']), style: _strong),
            _gap,
            _decisionConfirmValues(context, {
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
            ..._affected(context, h, next, values: _decisionConfirmValues),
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
    final cs = Theme.of(context).colorScheme;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final compact = MediaQuery.sizeOf(context).width < 420 * scale;
    final summaryStyle = TextStyle(
      color: Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22),
      fontSize: 13,
      height: 1.4,
    );
    return PopScope(
      canPop: !saving,
      child: AlertDialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 20,
          vertical: compact ? 12 : 18,
        ),
        titlePadding: EdgeInsets.fromLTRB(
          compact ? 16 : 24,
          compact ? 14 : 20,
          compact ? 16 : 24,
          compact ? 10 : 12,
        ),
        contentPadding: EdgeInsets.zero,
        actionsPadding: EdgeInsets.fromLTRB(
          compact ? 12 : 20,
          compact ? 8 : 10,
          compact ? 12 : 20,
          compact ? 10 : 14,
        ),
        clipBehavior: Clip.antiAlias,
        title: Text(
          widget.issueId != null
              ? 'Решение по вопросу № ${widget.issueId}'
              : 'Изменить управление',
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
        ),
        content: SizedBox(
          width: 490,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Divider(height: 1),
              Flexible(
                child: _DialogScrollArea(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 16 : 24,
                    compact ? 10 : 12,
                    compact ? 14 : 24,
                    compact ? 14 : 16,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AbsorbPointer(
                        absorbing: saving,
                        child: Form(
                          key: form,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(_text(h['address']), style: _strong),
                              const SizedBox(height: 3),
                              Text(_line(h), style: summaryStyle),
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
                                if (selected != null)
                                  _info(context, _evidence(selected!)),
                              ] else ...[
                                if (mode != 'basis') ...[
                                  _gap,
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: _accentText(context),
                                    ),
                                    onPressed: choose,
                                    icon: const Icon(Icons.search_rounded),
                                    label: Text(
                                      name.isEmpty
                                          ? 'Выбрать УО по названию или ИНН'
                                          : name,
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
                      if (error != null) _info(context, error!, warning: true),
                      if (saving) ...[_gap, const LinearProgressIndicator()],
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: saving || stale || blockers.isNotEmpty ? null : submit,
            child: Text(stale ? 'Сведения устарели' : 'Проверить'),
          ),
        ],
      ),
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
  final _listScroll = ScrollController();
  late String query = widget.inn ?? '';
  int offset = 0;
  Timer? timer;
  bool _canScroll = false, _syncScheduled = false;

  void _syncScroll() {
    if (!mounted || !_listScroll.hasClients) return;
    final pos = _listScroll.position;
    final next = pos.hasContentDimensions && pos.maxScrollExtent > 1;
    if (next != _canScroll) setState(() => _canScroll = next);
  }

  void _scheduleScrollSync() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      _syncScroll();
    });
  }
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
    _listScroll.dispose();
    search.dispose();
    super.dispose();
  }

  Widget _mergeTitle(BuildContext context, String name, TextStyle style) {
    final mergedStyle = DefaultTextStyle.of(context).style.merge(style);
    return LayoutBuilder(
      builder: (context, box) {
        final maxW = box.maxWidth;
        if (!maxW.isFinite || maxW <= 0 || !name.contains(' № ')) {
          return Text(name, style: mergedStyle);
        }
        final scaler = MediaQuery.textScalerOf(context);
        final dir = Directionality.of(context);
        final tp = TextPainter(
          textScaler: scaler,
          textDirection: dir,
        );
        double targetW = maxW;
        try {
          tp.text = TextSpan(text: name, style: mergedStyle);
          tp.layout(maxWidth: maxW);
          final metrics = tp.computeLineMetrics();
          if (metrics.length > 1) {
            final numIdx = name.lastIndexOf(' № ');
            if (numIdx > 0 && numIdx + 3 < name.length) {
              final symLine = tp.getLineBoundary(
                TextPosition(offset: numIdx + 1),
              );
              final valLine = tp.getLineBoundary(
                TextPosition(offset: numIdx + 3),
              );
              if (symLine.start != valLine.start) {
                final beforeSym = name
                    .substring(symLine.start, numIdx + 2)
                    .trimRight();
                if (beforeSym.isNotEmpty) {
                  tp.text = TextSpan(text: beforeSym, style: mergedStyle);
                  tp.layout();
                  final candidate = (tp.width - 2).clamp(maxW * 0.6, maxW);
                  tp.text = TextSpan(text: name, style: mergedStyle);
                  tp.layout(maxWidth: candidate);
                  final newSym = tp.getLineBoundary(
                    TextPosition(offset: numIdx + 1),
                  );
                  final newVal = tp.getLineBoundary(
                    TextPosition(offset: numIdx + 3),
                  );
                  if (newSym.start == newVal.start &&
                      tp.computeLineMetrics().length <= metrics.length) {
                    targetW = candidate;
                  }
                }
              }
            }
          }
        } finally {
          tp.dispose();
        }
        return Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: targetW),
            child: Text(name, style: mergedStyle),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mergeMode = widget.exclude != null && widget.inn != null;
    final accent = _accentText(context);
    final hintColor = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.5);
    final subtitleColor = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.35);
    final cardColor = isDark
        ? cs.surfaceContainerHigh
        : cs.surfaceContainerLow;
    final cardBorder = cs.outlineVariant.withAlpha(isDark ? 165 : 210);
    final mergeActiveBg = isDark
        ? cs.surfaceContainerHighest
        : cs.surface;
    final mergeActiveBorder = AppTheme.accent(
      context,
    ).withAlpha(isDark ? 105 : 85);
    final mergeDisabledBg = cs.onSurface.withAlpha(isDark ? 8 : 5);
    final mergeDisabledBorder = isDark
        ? Colors.white.withAlpha(24)
        : Colors.black.withAlpha(18);
    final mergeDisabledInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.32)!;
    final mergeDisabledSub = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.42)!;
    final tightKeyboard =
        MediaQuery.viewInsetsOf(context).bottom > 0 &&
        MediaQuery.sizeOf(context).height -
                MediaQuery.viewInsetsOf(context).bottom <
            420;
    final compactWidth = MediaQuery.sizeOf(context).width < 380;

    Widget reasonPill(String reason) {
      final (Color pillAccent, Color pillInk) = switch (reason) {
        'В архиве' => (
          AppTheme.orange(context),
          isDark ? const Color(0xFFFFBC52) : const Color(0xFF9A3412),
        ),
        'Другой ИНН' => (
          AppTheme.red(context),
          isDark ? const Color(0xFFFF7B72) : const Color(0xFFB91C1C),
        ),
        _ => (AppTheme.accent(context), accent),
      };
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: pillAccent.withAlpha(isDark ? 30 : 20),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: pillAccent.withAlpha(isDark ? 84 : 70),
            width: 0.8,
          ),
        ),
        child: Text(
          reason,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            height: 1.25,
            color: pillInk,
          ),
        ),
      );
    }

    return Dialog(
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
            if (mergeMode && !tightKeyboard) ...[
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 2, bottom: 6),
                padding: EdgeInsets.symmetric(
                  horizontal: compactWidth ? 8 : 10,
                  vertical: compactWidth ? 5 : 6,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.accent(context).withAlpha(isDark ? 26 : 16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.accent(context).withAlpha(isDark ? 76 : 56),
                  ),
                ),
                child: compactWidth
                    ? Text(
                        'Выберите карточку, которая останется в справочнике.',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          height: 1.24,
                          letterSpacing: -0.15,
                          color: cs.onSurface,
                        ),
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1.5),
                            child: Icon(
                              Icons.merge_rounded,
                              size: 16,
                              color: accent,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              'Выберите карточку, которая останется в справочнике.',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                height: 1.32,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ] else
              _gap,
            IosSearchBar(
              controller: search,
              onChanged: onSearch,
              onClear: () => onSearch(''),
              hintText: 'Название или ИНН',
              hintColor: hintColor,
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
            const Divider(height: 1),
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
                  Widget buildList() => ListView.separated(
                    controller: mergeMode ? _listScroll : null,
                    padding: mergeMode
                        ? EdgeInsets.fromLTRB(
                            0,
                            compactWidth ? 6 : 4,
                            _canScroll ? 9 : 0,
                            compactWidth ? 8 : 6,
                          )
                        : const EdgeInsets.fromLTRB(0, 4, 0, 8),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final item = items[index];
                      final allowed =
                          item['archived'] != true &&
                          item['id'] != widget.exclude &&
                          (widget.inn == null || item['inn'] == widget.inn);
                      if (mergeMode) {
                        final reasons = <String>[
                          if (item['id'] == widget.exclude) 'Текущая карточка',
                          if (item['archived'] == true) 'В архиве',
                          if (widget.inn != null && item['inn'] != widget.inn)
                            'Другой ИНН',
                        ];
                        final nameStyle = TextStyle(
                          fontSize: compactWidth ? 14.5 : 15,
                          fontWeight: FontWeight.w600,
                          height: 1.26,
                          letterSpacing: compactWidth ? -0.15 : 0,
                          color: allowed ? cs.onSurface : mergeDisabledInk,
                        );
                        return Material(
                          color: allowed ? mergeActiveBg : mergeDisabledBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: allowed
                                  ? mergeActiveBorder
                                  : mergeDisabledBorder,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            contentPadding: EdgeInsets.fromLTRB(
                              compactWidth ? 10 : 12,
                              2,
                              compactWidth ? 6 : 8,
                              2,
                            ),
                            horizontalTitleGap: compactWidth ? 4 : 8,
                            minVerticalPadding: 6,
                            title: _mergeTitle(
                              context,
                              _text(item['name']),
                              nameStyle,
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    'ИНН ${_text(item['inn'])} · № ${item['id']}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.3,
                                      color: allowed
                                          ? Color.lerp(
                                              cs.onSurface,
                                              cs.onSurfaceVariant,
                                              0.22,
                                            )
                                          : mergeDisabledSub,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  if (!allowed)
                                    for (final reason in reasons)
                                      reasonPill(reason),
                                ],
                              ),
                            ),
                            trailing: allowed
                                ? Icon(
                                    Icons.chevron_right_rounded,
                                    size: compactWidth ? 18 : 20,
                                    color: accent,
                                  )
                                : null,
                            enabled: allowed,
                            onTap: allowed
                                ? () => Navigator.pop(context, item)
                                : null,
                          ),
                        );
                      }
                      return Material(
                        color: allowed
                            ? cardColor
                            : cs.surfaceContainerHighest.withAlpha(110),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: allowed
                                ? cardBorder
                                : cs.outlineVariant.withAlpha(90),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          contentPadding: const EdgeInsets.fromLTRB(
                            12,
                            2,
                            8,
                            2,
                          ),
                          horizontalTitleGap: 8,
                          minVerticalPadding: 8,
                          title: Text(
                            _text(item['name']),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 1.25,
                              color: allowed
                                  ? cs.onSurface
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              'ИНН ${_text(item['inn'])} · № ${item['id']}',
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.3,
                                color: allowed
                                    ? subtitleColor
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                          trailing: allowed
                              ? Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: subtitleColor,
                                )
                              : null,
                          enabled: allowed,
                          onTap: allowed
                              ? () => Navigator.pop(context, item)
                              : null,
                        ),
                      );
                    },
                  );
                  return Column(
                    children: [
                      _Pager(
                        total: r['total'],
                        offset: offset,
                        limit: 30,
                        onPage: (v) => setState(() => offset = v),
                      ),
                      if (mergeMode)
                        Container(
                          height: 1,
                          color: isDark
                              ? Colors.white.withAlpha(38)
                              : Colors.black.withAlpha(26),
                        ),
                      Expanded(
                        child: mergeMode
                            ? NotificationListener<ScrollMetricsNotification>(
                                onNotification: (n) {
                                  if (n.depth != 0 ||
                                      n.metrics.axis != Axis.vertical) {
                                    return false;
                                  }
                                  final next = n.metrics.maxScrollExtent > 1;
                                  if (next != _canScroll) _scheduleScrollSync();
                                  return false;
                                },
                                child: ScrollbarTheme(
                                  data: ScrollbarThemeData(
                                    thumbColor: WidgetStatePropertyAll(
                                      isDark
                                          ? Colors.white.withAlpha(115)
                                          : Colors.black.withAlpha(95),
                                    ),
                                    trackColor: WidgetStatePropertyAll(
                                      isDark
                                          ? Colors.white.withAlpha(20)
                                          : Colors.black.withAlpha(14),
                                    ),
                                    trackVisibility: WidgetStatePropertyAll(
                                      _canScroll,
                                    ),
                                    thickness: const WidgetStatePropertyAll(4),
                                    radius: const Radius.circular(4),
                                    crossAxisMargin: 1,
                                    mainAxisMargin: 6,
                                  ),
                                  child: Scrollbar(
                                    controller: _listScroll,
                                    thumbVisibility: _canScroll,
                                    child: buildList(),
                                  ),
                                ),
                              )
                            : buildList(),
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
  Widget build(BuildContext context) {
    if (widget.route == '/organizations') {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final compact = MediaQuery.sizeOf(context).width < 420 * scale;
      final accent = AppTheme.accent(context);
      final cs = Theme.of(context).colorScheme;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final note = Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: accent.withAlpha(isDark ? 30 : 20),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: accent.withAlpha(isDark ? 70 : 45)),
        ),
        child: Text.rich(
          TextSpan(
            style: TextStyle(
              color: cs.onSurface,
              fontSize: 12.5,
              height: 1.32,
            ),
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Icon(
                    Icons.info_outline,
                    color: _accentText(context),
                    size: 16,
                  ),
                ),
              ),
              const TextSpan(
                text:
                    'УО появится в общем справочнике. Проверьте название и ИНН. Для назначения на дом нужно отдельное решение с основанием.',
              ),
            ],
          ),
        ),
      );
      return PopScope(
        canPop: !waiting,
        child: AlertDialog(
          insetPadding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 20,
            vertical: compact ? 12 : 18,
          ),
          titlePadding: EdgeInsets.fromLTRB(
            compact ? 16 : 24,
            compact ? 14 : 20,
            compact ? 16 : 24,
            compact ? 10 : 12,
          ),
          contentPadding: EdgeInsets.zero,
          actionsPadding: EdgeInsets.fromLTRB(
            compact ? 12 : 20,
            compact ? 8 : 10,
            compact ? 12 : 20,
            compact ? 10 : 14,
          ),
          clipBehavior: Clip.antiAlias,
          title: Text(
            widget.title,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 490,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(height: 1),
                Flexible(
                  child: _DialogScrollArea(
                    padding: EdgeInsets.fromLTRB(
                      compact ? 14 : 24,
                      compact ? 8 : 12,
                      compact ? 14 : 24,
                      compact ? 12 : 16,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Form(
                          key: form,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              note,
                              for (final e in widget.labels.entries)
                                _field(
                                  fields[e.key]!,
                                  e.value,
                                  required: {'name', 'inn'}.contains(e.key),
                                ),
                              _field(
                                fields['reason']!,
                                'Обоснование',
                                lines: 2,
                                max: 1000,
                              ),
                            ],
                          ),
                        ),
                        if (error != null) _info(context, error!, warning: true),
                        if (waiting) ...[_gap, const LinearProgressIndicator()],
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: waiting ? null : () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: waiting ? null : (stale ? null : submit),
              child: const Text('Проверить'),
            ),
          ],
        ),
      );
    }
    if (widget.route.startsWith('/organizations/') &&
        widget.route.endsWith('/corrections')) {
      final theme = Theme.of(context);
      final cs = theme.colorScheme;
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final compact = MediaQuery.sizeOf(context).width < 420 * scale;
      final labelInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.16)!;
      final accentInk = _accentText(context);
      final inputStyle = TextStyle(
        fontSize: 15,
        height: 1.3,
        color: cs.onSurface,
      );
      final labelStyle = TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
        color: labelInk,
      );
      final floatingLabelStyle = TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: accentInk,
      );
      final helperStyle = TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        height: 1.32,
        color: labelInk,
      );
      final counterStyle = TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        color: labelInk,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

      Widget editField(
        String key,
        String label, {
        required bool required,
        int lines = 1,
        int? max,
      }) {
        final ctrl = fields[key]!;
        final showOverflowHelper =
            lines == 1 && {'name', 'address'}.contains(key);
        if (!showOverflowHelper) {
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextFormField(
              controller: ctrl,
              minLines: lines,
              maxLines: lines > 1 ? 6 : 1,
              maxLength: max,
              style: inputStyle,
              decoration: InputDecoration(
                labelText: label,
                labelStyle: labelStyle,
                floatingLabelStyle: floatingLabelStyle,
                counterStyle: counterStyle,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                border: const OutlineInputBorder(),
                alignLabelWithHint: lines > 1,
              ),
              validator: (v) =>
                  required && _text(v).isEmpty ? 'Заполните поле' : null,
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: LayoutBuilder(
            builder: (context, box) {
              final maxTextWidth = (box.maxWidth - 28).clamp(40.0, 2000.0);
              final effectiveStyle = DefaultTextStyle.of(
                context,
              ).style.merge(inputStyle);
              final textScaler = MediaQuery.textScalerOf(context);
              final textDirection = Directionality.of(context);
              return ValueListenableBuilder<TextEditingValue>(
                valueListenable: ctrl,
                builder: (context, value, _) {
                  final current = value.text.trim();
                  var overflows = false;
                  if (current.isNotEmpty) {
                    final painter = TextPainter(
                      text: TextSpan(text: current, style: effectiveStyle),
                      maxLines: 1,
                      textDirection: textDirection,
                      textScaler: textScaler,
                    )..layout(maxWidth: maxTextWidth);
                    overflows = painter.didExceedMaxLines;
                    painter.dispose();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: ctrl,
                        minLines: 1,
                        maxLines: 1,
                        style: inputStyle,
                        decoration: InputDecoration(
                          labelText: label,
                          labelStyle: labelStyle,
                          floatingLabelStyle: floatingLabelStyle,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        validator: (v) =>
                            required && _text(v).isEmpty ? 'Заполните поле' : null,
                      ),
                      if (overflows)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 5, 12, 2),
                          child: Text(current, style: helperStyle),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        );
      }

      return PopScope(
        canPop: !waiting,
        child: AlertDialog(
          insetPadding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 24,
            vertical: compact ? 12 : 18,
          ),
          titlePadding: EdgeInsets.fromLTRB(
            compact ? 16 : 24,
            compact ? 14 : 20,
            compact ? 16 : 24,
            compact ? 10 : 12,
          ),
          contentPadding: EdgeInsets.zero,
          actionsPadding: EdgeInsets.fromLTRB(
            compact ? 12 : 20,
            compact ? 8 : 10,
            compact ? 12 : 20,
            compact ? 10 : 14,
          ),
          clipBehavior: Clip.antiAlias,
          title: Text(
            widget.title,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 490,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(height: 1),
                Flexible(
                  child: _DialogScrollArea(
                    padding: EdgeInsets.fromLTRB(
                      compact ? 14 : 24,
                      compact ? 6 : 10,
                      compact ? 14 : 24,
                      compact ? 12 : 16,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Form(
                          key: form,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final e in widget.labels.entries)
                                editField(
                                  e.key,
                                  e.value,
                                  required: {'name', 'inn'}.contains(e.key),
                                ),
                              editField(
                                'reason',
                                'Обоснование',
                                required: true,
                                lines: 2,
                                max: 1000,
                              ),
                            ],
                          ),
                        ),
                        if (error != null) _info(context, error!, warning: true),
                        if (waiting) ...[_gap, const LinearProgressIndicator()],
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: waiting ? null : () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: waiting ? null : (stale ? null : submit),
              child: const Text('Проверить'),
            ),
          ],
        ),
      );
    }
    if (widget.revert) {
      final theme = Theme.of(context);
      final cs = theme.colorScheme;
      final isDark = theme.brightness == Brightness.dark;
      final accent = _accentText(context);
      final labelInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.16);
      final guideInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.12);
      final warnAccent = AppTheme.orange(context);
      final warnInk = isDark
          ? const Color(0xFFFFBC52)
          : const Color(0xFFB45309);
      final guideBorder = isDark
          ? Colors.white.withAlpha(34)
          : Colors.black.withAlpha(22);

      const historyLead = 'История сохраняется.';
      final splitIdx = widget.notice.indexOf(historyLead);
      final warningText = splitIdx > 0
          ? widget.notice.substring(0, splitIdx).trimRight()
          : widget.notice;
      final guideText = splitIdx > 0
          ? widget.notice.substring(splitIdx).trim()
          : '';

      return _formDialog(
        context,
        widget.title,
        Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: warnAccent.withAlpha(isDark ? 34 : 22),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: warnAccent.withAlpha(isDark ? 128 : 96),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1.5),
                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: warnInk,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        warningText,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                          color: isDark
                              ? cs.onSurface
                              : const Color(0xFF7C2D12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (guideText.isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: cs.onSurface.withAlpha(isDark ? 10 : 5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: guideBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1.5),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          guideText,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            height: 1.35,
                            color: guideInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextFormField(
                  controller: fields['reason']!,
                  minLines: 2,
                  maxLines: 6,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    labelText: 'Обоснование',
                    labelStyle:
                        (theme.inputDecorationTheme.labelStyle ??
                                const TextStyle(fontSize: 15))
                            .copyWith(color: labelInk),
                    floatingLabelStyle: TextStyle(
                      color: cs.primary,
                      fontWeight: FontWeight.w600,
                    ),
                    counterStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: labelInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    border: const OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  validator: (v) => _text(v).isEmpty ? 'Заполните поле' : null,
                ),
              ),
            ],
          ),
        ),
        'Проверить',
        stale ? null : submit,
        error: error,
        waiting: waiting,
      );
    }
    if (widget.route.startsWith('/organizations/') &&
        widget.route.endsWith('/merge')) {
      final theme = Theme.of(context);
      final cs = theme.colorScheme;
      final isDark = theme.brightness == Brightness.dark;
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final compact = MediaQuery.sizeOf(context).width < 420 * scale;
      final accent = _accentText(context);
      final metaInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.2)!;
      final labelInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22);
      final warnAccent = AppTheme.orange(context);
      final warnInk = isDark
          ? const Color(0xFFFFBC52)
          : const Color(0xFFB45309);
      final srcBorder = isDark
          ? Colors.white.withAlpha(38)
          : Colors.black.withAlpha(24);
      final dstBorder = AppTheme.accent(
        context,
      ).withAlpha(isDark ? 128 : 96);

      const lead = 'В общем реестре «';
      const joiner = ' будет объединена с «';
      const tail =
          '. Проверьте ИНН и организацию, которая останется в справочнике.';
      String? sourceName, sourceId, inn, targetName, targetId;
      if (widget.notice.startsWith(lead) && widget.notice.endsWith(tail)) {
        final middle = widget.notice.substring(
          lead.length,
          widget.notice.length - tail.length,
        );
        final joinIdx = middle.lastIndexOf(joiner);
        if (joinIdx > 0) {
          final srcRaw = middle.substring(0, joinIdx);
          final dstRaw = middle.substring(joinIdx + joiner.length);
          final innIdx = srcRaw.lastIndexOf(' · ИНН ');
          final dstIdIdx = dstRaw.lastIndexOf('» № ');
          if (innIdx > 0 && dstIdIdx > 0) {
            final srcLeft = srcRaw.substring(0, innIdx);
            final srcIdIdx = srcLeft.lastIndexOf('» № ');
            if (srcIdIdx > 0) {
              sourceName = srcLeft.substring(0, srcIdIdx);
              sourceId = srcLeft.substring(srcIdIdx + 4).trim();
              inn = srcRaw.substring(innIdx + 7).trim();
              targetName = dstRaw.substring(0, dstIdIdx);
              targetId = dstRaw.substring(dstIdIdx + 4).trim();
            }
          }
        }
      }
      final parsed =
          sourceName != null &&
          sourceName.isNotEmpty &&
          sourceId != null &&
          sourceId.isNotEmpty &&
          inn != null &&
          inn.isNotEmpty &&
          targetName != null &&
          targetName.isNotEmpty &&
          targetId != null &&
          targetId.isNotEmpty;

      Widget nameLine(String name) {
        final style = DefaultTextStyle.of(context).style.merge(
          TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            height: 1.3,
            color: cs.onSurface,
          ),
        );
        return LayoutBuilder(
          builder: (context, box) {
            final maxW = box.maxWidth;
            if (!maxW.isFinite || maxW <= 0 || !name.contains(' № ')) {
              return Text(name, style: style);
            }
            final scaler = MediaQuery.textScalerOf(context);
            final dir = Directionality.of(context);
            final tp = TextPainter(textScaler: scaler, textDirection: dir);
            double targetW = maxW;
            try {
              tp.text = TextSpan(text: name, style: style);
              tp.layout(maxWidth: maxW);
              final metrics = tp.computeLineMetrics();
              if (metrics.length > 1) {
                final numIdx = name.lastIndexOf(' № ');
                if (numIdx > 0 && numIdx + 3 < name.length) {
                  final symLine = tp.getLineBoundary(
                    TextPosition(offset: numIdx + 1),
                  );
                  final valLine = tp.getLineBoundary(
                    TextPosition(offset: numIdx + 3),
                  );
                  if (symLine.start != valLine.start) {
                    final beforeSym = name
                        .substring(symLine.start, numIdx + 2)
                        .trimRight();
                    if (beforeSym.isNotEmpty) {
                      tp.text = TextSpan(text: beforeSym, style: style);
                      tp.layout();
                      final candidate = (tp.width - 2).clamp(
                        maxW * 0.6,
                        maxW,
                      );
                      tp.text = TextSpan(text: name, style: style);
                      tp.layout(maxWidth: candidate);
                      final newSym = tp.getLineBoundary(
                        TextPosition(offset: numIdx + 1),
                      );
                      final newVal = tp.getLineBoundary(
                        TextPosition(offset: numIdx + 3),
                      );
                      if (newSym.start == newVal.start &&
                          tp.computeLineMetrics().length <= metrics.length) {
                        targetW = candidate;
                      }
                    }
                  }
                }
              }
            } finally {
              tp.dispose();
            }
            return Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: targetW),
                child: Text(name, style: style),
              ),
            );
          },
        );
      }

      Widget companyBox({
        required String roleLabel,
        required String name,
        required String cardId,
        required String cardInn,
        required bool keep,
      }) => Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 7 : 9,
        ),
        decoration: BoxDecoration(
          color: keep
              ? AppTheme.accent(context).withAlpha(isDark ? 24 : 14)
              : cs.onSurface.withAlpha(isDark ? 10 : 5),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: keep ? dstBorder : srcBorder,
            width: keep ? 1.15 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  keep
                      ? Icons.check_circle_outline_rounded
                      : Icons.merge_rounded,
                  size: 15,
                  color: keep ? accent : metaInk,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    roleLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: keep ? FontWeight.w700 : FontWeight.w600,
                      height: 1.2,
                      color: keep ? accent : metaInk,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            nameLine(name),
            const SizedBox(height: 4),
            Wrap(
              spacing: 10,
              runSpacing: 2,
              children: [
                Text(
                  '№ $cardId',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.28,
                    color: metaInk,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  'ИНН $cardInn',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    height: 1.28,
                    color: metaInk,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ),
      );

      final warningText = parsed
          ? 'Проверьте ИНН и организацию, которая останется в справочнике.'
          : widget.notice;

      return PopScope(
        canPop: !waiting,
        child: AlertDialog(
          insetPadding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 20,
            vertical: compact ? 10 : 18,
          ),
          titlePadding: EdgeInsets.fromLTRB(
            compact ? 16 : 24,
            compact ? 12 : 20,
            compact ? 16 : 24,
            compact ? 8 : 12,
          ),
          contentPadding: EdgeInsets.zero,
          actionsPadding: EdgeInsets.fromLTRB(
            compact ? 12 : 20,
            compact ? 6 : 10,
            compact ? 12 : 20,
            compact ? 10 : 14,
          ),
          clipBehavior: Clip.antiAlias,
          title: Text(
            widget.title,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 490,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(height: 1),
                Flexible(
                  child: _DialogScrollArea(
                    padding: EdgeInsets.fromLTRB(
                      compact ? 14 : 24,
                      compact ? 8 : 12,
                      compact ? 14 : 24,
                      compact ? 10 : 14,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Form(
                          key: form,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (parsed) ...[
                                companyBox(
                                  roleLabel: 'Объединяемая карточка',
                                  name: sourceName,
                                  cardId: sourceId,
                                  cardInn: inn,
                                  keep: false,
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 2,
                                  ),
                                  child: Row(
                                    children: [
                                      const SizedBox(width: 6),
                                      Icon(
                                        Icons.arrow_downward_rounded,
                                        size: 16,
                                        color: accent,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'объединится с',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: metaInk,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                companyBox(
                                  roleLabel: 'Останется в справочнике',
                                  name: targetName,
                                  cardId: targetId,
                                  cardInn: inn,
                                  keep: true,
                                ),
                                const SizedBox(height: 8),
                              ],
                              Container(
                                width: double.infinity,
                                padding: EdgeInsets.symmetric(
                                  horizontal: compact ? 10 : 11,
                                  vertical: compact ? 7 : 9,
                                ),
                                decoration: BoxDecoration(
                                  color: warnAccent.withAlpha(isDark ? 32 : 20),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: warnAccent.withAlpha(
                                      isDark ? 122 : 92,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 1.5),
                                      child: Icon(
                                        Icons.warning_amber_rounded,
                                        size: 17,
                                        color: warnInk,
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        warningText,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          height: 1.32,
                                          color: isDark
                                              ? cs.onSurface
                                              : const Color(0xFF7C2D12),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.only(
                                  top: compact ? 10 : 12,
                                ),
                                child: TextFormField(
                                  controller: fields['reason']!,
                                  minLines: 2,
                                  maxLines: 6,
                                  maxLength: 1000,
                                  decoration: InputDecoration(
                                    labelText: 'Обоснование',
                                    labelStyle:
                                        (theme.inputDecorationTheme.labelStyle ??
                                                const TextStyle(fontSize: 15))
                                            .copyWith(color: labelInk),
                                    floatingLabelStyle: TextStyle(
                                      color: cs.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    counterStyle: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: labelInk,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                    border: const OutlineInputBorder(),
                                    alignLabelWithHint: true,
                                  ),
                                  validator: (v) => _text(v).isEmpty
                                      ? 'Заполните поле'
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (error != null) _info(context, error!, warning: true),
                        if (waiting) ...[_gap, const LinearProgressIndicator()],
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: waiting ? null : () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: waiting ? null : (stale ? null : submit),
              child: const Text('Проверить'),
            ),
          ],
        ),
      );
    }
    if (widget.route.startsWith('/organizations/') &&
        widget.route.endsWith('/archive')) {
      final theme = Theme.of(context);
      final cs = theme.colorScheme;
      final isDark = theme.brightness == Brightness.dark;
      final metaInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.2)!;
      final labelInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22);
      final warnAccent = AppTheme.orange(context);
      final warnInk = isDark
          ? const Color(0xFFFFBC52)
          : const Color(0xFFB45309);
      final cardBorder = isDark
          ? Colors.white.withAlpha(36)
          : Colors.black.withAlpha(24);
      const consequence = 'будет перенесена в архив для всех организаций.';
      const cardPrefix = 'Карточка ';
      final hasConsequence = widget.notice.endsWith(consequence);
      final subject = hasConsequence
          ? widget.notice
                .substring(0, widget.notice.length - consequence.length)
                .trimRight()
          : '';
      final warningText = hasConsequence
          ? 'Будет перенесена в архив для всех организаций.'
          : widget.notice;
      final innIndex = subject.indexOf(' · ИНН ');
      final idIndex = innIndex > 0 ? subject.lastIndexOf(' № ', innIndex) : -1;

      Widget subjectCard() {
        final hasPrefix = subject.startsWith(cardPrefix);
        final bodyStart = hasPrefix ? cardPrefix.length : 0;
        final hasSplit = idIndex > bodyStart && innIndex > idIndex;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: cs.onSurface.withAlpha(isDark ? 12 : 6),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: cardBorder),
          ),
          child: hasSplit
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        style: const TextStyle(fontSize: 13.5, height: 1.35),
                        children: [
                          if (hasPrefix)
                            TextSpan(
                              text: cardPrefix,
                              style: TextStyle(
                                color: metaInk,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          TextSpan(
                            text: subject.substring(bodyStart, idIndex),
                            style: TextStyle(
                              color: cs.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 10,
                      runSpacing: 2,
                      children: [
                        Text(
                          subject.substring(idIndex + 1, innIndex),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                            color: metaInk,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          subject.substring(innIndex + 3),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            height: 1.3,
                            color: metaInk,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              : Text.rich(
                  TextSpan(
                    style: const TextStyle(fontSize: 13.5, height: 1.38),
                    children: [
                      if (hasPrefix)
                        TextSpan(
                          text: cardPrefix,
                          style: TextStyle(
                            color: metaInk,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      TextSpan(
                        text: subject.substring(bodyStart),
                        style: TextStyle(
                          color: cs.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
        );
      }

      return _formDialog(
        context,
        widget.title,
        Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (subject.isNotEmpty) subjectCard(),
              Container(
                width: double.infinity,
                margin: EdgeInsets.only(top: subject.isNotEmpty ? 10 : 0),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: warnAccent.withAlpha(isDark ? 34 : 22),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: warnAccent.withAlpha(isDark ? 128 : 96),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1.5),
                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: warnInk,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        warningText,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                          color: isDark
                              ? cs.onSurface
                              : const Color(0xFF7C2D12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextFormField(
                  controller: fields['reason']!,
                  minLines: 2,
                  maxLines: 6,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    labelText: 'Обоснование',
                    labelStyle:
                        (theme.inputDecorationTheme.labelStyle ??
                                const TextStyle(fontSize: 15))
                            .copyWith(color: labelInk),
                    floatingLabelStyle: TextStyle(
                      color: cs.primary,
                      fontWeight: FontWeight.w600,
                    ),
                    counterStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: labelInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    border: const OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  validator: (v) => _text(v).isEmpty ? 'Заполните поле' : null,
                ),
              ),
            ],
          ),
        ),
        'Проверить',
        stale ? null : submit,
        error: error,
        waiting: waiting,
      );
    }
    if (widget.route.startsWith('/feedback/') &&
        widget.route.endsWith('/resolve')) {
      final theme = Theme.of(context);
      final cs = theme.colorScheme;
      final isDark = theme.brightness == Brightness.dark;
      final labelInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22);
      final accentInk = isDark
          ? const Color(0xFF9CD1FF)
          : const Color(0xFF0055B8);
      const ukNote = 'Назначение УК не изменится.';
      const addrPrefix = 'Укажите итог проверки по адресу ';
      final hasUkNote = widget.notice.endsWith(ukNote);
      final leadText = hasUkNote
          ? widget.notice
                .substring(0, widget.notice.length - ukNote.length)
                .trimRight()
          : widget.notice;
      final hasAddr = leadText.startsWith(addrPrefix);
      return _formDialog(
        context,
        widget.title,
        Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasAddr)
                Text.rich(
                  TextSpan(
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.38,
                      color: cs.onSurface,
                    ),
                    children: [
                      const TextSpan(text: addrPrefix),
                      TextSpan(
                        text: leadText.substring(addrPrefix.length),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                )
              else
                Text(
                  leadText,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.38,
                    color: cs.onSurface,
                  ),
                ),
              if (hasUkNote)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary.withAlpha(isDark ? 30 : 15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: cs.primary.withAlpha(isDark ? 115 : 75),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1.5),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: accentInk,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          ukNote,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextFormField(
                  controller: fields['reason']!,
                  minLines: 2,
                  maxLines: 6,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    labelText: 'Обоснование',
                    labelStyle: (theme.inputDecorationTheme.labelStyle ??
                            const TextStyle(fontSize: 15))
                        .copyWith(color: labelInk),
                    floatingLabelStyle: TextStyle(
                      color: cs.primary,
                      fontWeight: FontWeight.w600,
                    ),
                    counterStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: labelInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    border: const OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  validator: (v) => _text(v).isEmpty ? 'Заполните поле' : null,
                ),
              ),
            ],
          ),
        ),
        'Проверить',
        stale ? null : submit,
        error: error,
        waiting: waiting,
      );
    }
    return _formDialog(
      context,
      widget.title,
      Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.labels.isEmpty) Text(widget.notice),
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
}
