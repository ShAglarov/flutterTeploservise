part of 'screens.dart';

const _bundlePath = '/annual/bundles';

class AnnualBundleScreen extends ConsumerWidget {
  const AnnualBundleScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final org = ref.watch(currentOrganizationProvider);
    final access = _session(ref);
    Widget denied() => Scaffold(
      appBar: AppBar(title: const Text('Комплект за год')),
      body: const SafeArea(
        child: _Notice(
          'Для просмотра нужна действующая УК и право чтения финансов.',
        ),
      ),
    );
    if (org == null ||
        !ref.watch(currentOrganizationFunctionProvider).hasUk ||
        !access.read) {
      return denied();
    }
    final sync = financeSyncFor(access.api);
    Widget page() =>
        _BundlePage(key: ValueKey((org, access)), org: org, session: access);
    return sync == null
        ? page()
        : ListenableBuilder(
            listenable: sync,
            builder: (_, _) => sync.denied ? denied() : page(),
          );
  }
}

class _BundlePage extends ConsumerStatefulWidget {
  const _BundlePage({super.key, required this.org, required this.session});
  final int org;
  final _Session session;
  @override
  ConsumerState<_BundlePage> createState() => _BundleState();
}

class _Composition {
  _Composition(this.base, _Json source)
    : account = source['account_id'],
      activity = source['activity_id'],
      register = source['register_source'] ?? '',
      questions = source['questions'] ?? '',
      reason = source['reason'] ?? '',
      request = source['request_id'] ?? const Uuid().v4(),
      houses = {
        for (final row in _rows(source['houses'] ?? []))
          row['house_id'] as int: {...row},
      };

  _Json base;
  int? account, activity;
  String register, questions, reason, request;
  final Map<int, _Json> houses;

  _Json get selection => {
    'account_id': account,
    'activity_id': activity,
    'request_id': request,
    'register_source': register,
    'reason': reason,
    'questions': questions,
    'houses': [
      for (final house in houses.values) {...house},
    ],
  };

  String? validate(int year) {
    if (reason.trim().isEmpty) return 'Укажите причину создания версии.';
    for (final house in houses.values) {
      for (final field in ['from_date', 'to_date']) {
        final value = house[field] as String?;
        if (value == null) continue;
        final day = DateTime.tryParse(value);
        if (day == null ||
            day.year != year ||
            day.toIso8601String().split('T').first != value) {
          return 'Дом № ${house['house_id']}. Укажите даты за $year год в формате ГГГГ-ММ-ДД.';
        }
      }
      final start = house['from_date'] as String?;
      final end = house['to_date'] as String?;
      if (start != null && end != null && start.compareTo(end) > 0) {
        return 'Дом № ${house['house_id']}. Начало управления позже окончания.';
      }
    }
    return null;
  }
}

class _BundleState extends ConsumerState<_BundlePage>
    with FinanceLiveState<_BundlePage> {
  _Session get session => widget.session;
  FinanceApi get api => session.api;
  FinanceSync? get sync => financeSyncFor(api);
  bool get offline => financeIsOffline(api);
  bool get _active =>
      mounted &&
      session == _session(ref, watch: false) &&
      sync?.denied != true &&
      ref.read(currentOrganizationProvider) == widget.org &&
      ref.read(currentOrganizationFunctionProvider).hasUk;
  _Json? info, detail, recovered, comparison, fresh;
  _Composition? input;
  _DraftSlot? _slot;
  bool busy = false, dirty = false, localSaved = false, blocked = false;
  bool _queued = false, _visible = true, _refreshing = false;
  int _revision = 0;
  String? error, draftError;
  String search = '';
  String? _lastStatus;

  bool get editable =>
      session.manage && info?['token'] != null && !blocked && recovered == null;
  bool get stale =>
      input != null &&
      (input!.base['token'] != info!['token'] ||
          input!.base['base_id'] != info!['base_id']);
  void _update(VoidCallback change) => setState(change);
  _Json _base(_Json data) => {
    'token': data['token'],
    'base_id': data['base_id'],
  };

  @override
  void initState() {
    super.initState();
    unawaited(_run(() => _load(null)));
  }

  void _failure(Object e) {
    if (!_active) return;
    setState(() {
      error = financeError(e);
      if (e is DioException &&
          const {401, 403}.contains(e.response?.statusCode)) {
        info = detail = recovered = null;
        input = null;
        _slot = null;
      }
    });
  }

  Future<void> _run(Future<void> Function() task) async {
    if (busy || !_active) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await task();
    } catch (e) {
      _failure(e);
    } finally {
      if (mounted) setState(() => busy = false);
      if (_active && _queued && _visible) unawaited(_refresh());
    }
  }

  Future<_Json> _catalog(int? year) async {
    final data = await api.get(_bundlePath, query: {'year': ?year}) as _Json;
    if (data['organization_id'] != widget.org ||
        year != null && data['year'] != year) {
      throw const FormatException();
    }
    return data;
  }

  _Composition _initial(_Json data) {
    final selection = data['selection'] as _Json?;
    final account = _rows(data['accounts']).firstOrNull;
    return _Composition(_base(data), {
      'account_id': account?['id'],
      'register_source': selection?['account_id'] == account?['id']
          ? (selection?['register_source'])
          : '',
      'houses': selection?['houses'] ?? [],
    });
  }

  Future<void> _load(int? year) async {
    final data = await _catalog(year);
    if (!_active) return;
    final vault = sync;
    final slot = vault == null || !session.manage
        ? null
        : _DraftSlot.bundle(vault, widget.org, data['year']);
    _Json? pending;
    String? warning;
    try {
      pending = await slot?.read();
      if (pending != null) _Composition(pending['base'], pending['local']);
    } catch (_) {
      warning =
          'Не удалось прочитать черновик комплекта. Обновите данные перед правками.';
      pending = null;
    }
    if (!_active) return;
    setState(() {
      _revision++;
      _slot = slot;
      info = data;
      input = _initial(data);
      dirty = localSaved = false;
      recovered = pending;
      blocked = warning != null;
      draftError = warning;
      search = '';
      detail = comparison = fresh = null;
    });
  }

  Future<void> _refresh() async {
    if (!_active) return;
    _queued = true;
    if (busy || _refreshing || !_visible) return;
    _refreshing = true;
    try {
      while (_queued && _active && !busy && _visible) {
        _queued = false;
        final current = info;
        if (current == null || blocked && !dirty && detail == null) {
          if (!offline) await _run(() => _load(current?['year']));
          break;
        }
        final updated = await _catalog(current['year']);
        if (!_active) return;
        if (busy || !_visible || current != info) {
          _queued = true;
          continue;
        }
        final old = detail;
        setState(() {
          info = updated;
          error = null;
          if (!dirty &&
              recovered == null &&
              (stale || current['base_id'] != updated['base_id'])) {
            input = _initial(updated);
          }
        });
        if (old != null && !offline) {
          final copy = await _read(old['id']);
          if (_active && !busy && detail == old) {
            setState(() {
              detail = copy;
              fresh = null;
            });
            await _checkFresh(copy);
          }
        }
      }
    } catch (e) {
      _failure(e);
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _persist() async {
    final slot = _slot;
    final form = input;
    if (slot == null || form == null || !editable || !_active) return;
    final rev = ++_revision;
    try {
      await slot.writeSnapshot({
        'schema': 1,
        'organization_id': widget.org,
        'year': info!['year'],
        'base_id': form.base['base_id'],
        'base': form.base,
        'local': form.selection,
      });
      if (!_active || rev != _revision || _slot != slot) return;
      setState(() {
        localSaved = true;
        draftError = null;
      });
    } catch (_) {
      if (_active && rev == _revision && _slot == slot) {
        setState(
          () => draftError =
              'Не удалось сохранить правки на устройстве. Проверьте другой открытый черновик и повторите.',
        );
      }
    }
  }

  void _change([VoidCallback? apply]) {
    if (!editable || !_active || busy) return;
    setState(() {
      apply?.call();
      input!.request = const Uuid().v4();
      dirty = true;
      localSaved = false;
      error = null;
    });
    unawaited(_persist());
  }

  Future<bool> _confirm(String title, String hint, String action) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => _Scoped(
        session,
        AlertDialog(
          insetPadding: const EdgeInsets.all(14),
          scrollable: true,
          actionsOverflowButtonSpacing: 10,
          title: Text(title),
          content: Text(hint),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ),
    );
    return _active && answer == true;
  }

  Future<bool> _leave() async {
    if (!dirty || localSaved) return true;
    await _persist();
    if (!_active) return false;
    return localSaved ||
        await _confirm(
          'Правки не сохранены',
          'Выбранные версии и введённые данные будут потеряны.',
          'Уйти без сохранения',
        );
  }

  Future<void> _remove() async {
    final slot = _slot;
    ++_revision;
    try {
      await slot?.remove();
      if (_active) {
        setState(() {
          recovered = null;
          localSaved = false;
          draftError = null;
        });
      }
    } catch (_) {
      if (_active) {
        setState(() {
          blocked = true;
          draftError =
              'Не удалось удалить локальную копию. Обновите данные и сверьте черновик.';
        });
      }
    }
  }

  Future<_Json> _read(int id) async {
    final data = await api.get('$_bundlePath/$id') as _Json;
    if (data['organization_id'] != widget.org ||
        data['year'] != info?['year'] ||
        data['id'] != id) {
      throw const FormatException();
    }
    return data;
  }

  Future<void> _checkFresh(_Json data) async {
    if (offline || info?['token'] == null) return;
    final result = await api.get('$_bundlePath/${data['id']}/current') as _Json;
    if (_active && detail == data && !offline) setState(() => fresh = result);
  }

  Future<void> _open(int id) => _run(() async {
    final data = await _read(id);
    if (!_active) return;
    setState(() {
      detail = data;
      comparison = fresh = null;
    });
    await _checkFresh(data);
  });

  void _back() => setState(() {
    detail = comparison = fresh = null;
    error = null;
  });

  Future<void> _save(String status) async {
    final form = input!;
    if (busy || offline || !editable || stale || !_active) return;
    final message = form.validate(info!['year']);
    if (message != null) {
      setState(() => error = message);
      return;
    }
    if (status == 'released' &&
        !await _confirm(
          'Зафиксировать выпуск?',
          'Сохранится версия комплекта за ${info!['year']} год. Подпись и передачу оформите отдельно.',
          'Зафиксировать выпуск',
        )) {
      return;
    }
    if (!_active || offline || stale || form != input) return;
    if (_lastStatus != null && _lastStatus != status) {
      form.request = const Uuid().v4();
    }
    _lastStatus = status;
    await _run(() async {
      final result =
          await api.post(_bundlePath, {
                'organization_id': widget.org,
                'year': info!['year'],
                ...form.base,
                ...form.selection,
                'status': status,
              })
              as _Json;
      if (!_active || offline) return;
      if (result['id'] is! int ||
          result['organization_id'] != widget.org ||
          result['year'] != info!['year'] ||
          result['status'] != status) {
        throw const FormatException();
      }
      setState(() {
        detail = result;
        comparison = fresh = null;
        dirty = false;
        localSaved = false;
        input = _initial(info!);
      });
      await _remove();
      _queued = true;
    });
  }

  Future<void> _mark(String event) async {
    if (!session.manage || offline || !_active || busy) return;
    final record = detail!;
    final signed = event == 'signed';
    var reference = '';
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => _Scoped(
        session,
        StatefulBuilder(
          builder: (context, setDialog) => AlertDialog(
            insetPadding: const EdgeInsets.all(14),
            scrollable: true,
            actionsOverflowButtonSpacing: 10,
            title: Text(signed ? 'Отметить подписание' : 'Отметить передачу'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Только запись о действии вне Pulse. Сервис не подписывает и не отправляет документы.',
                ),
                const SizedBox(height: 12),
                TextField(
                  maxLength: 500,
                  maxLines: 2,
                  decoration: _input(
                    context,
                    hint: signed
                        ? 'Номер и дата документа'
                        : 'Номер и дата квитанции',
                  ),
                  onChanged: (v) => setDialog(() => reference = v.trim()),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: reference.isEmpty
                    ? null
                    : () => Navigator.pop(context, true),
                child: const Text('Записать отметку'),
              ),
            ],
          ),
        ),
      ),
    );
    if (answer != true ||
        !_active ||
        offline ||
        detail?['id'] != record['id']) {
      return;
    }
    await _run(() async {
      final result = await api.post('$_bundlePath/${record['id']}/events', {
        'organization_id': widget.org,
        'event': event,
        'reference': reference,
        'request_id': const Uuid().v4(),
      });
      if (_active && !offline) {
        setState(() => detail = {...record, 'events': _rows(result)});
      }
    });
  }

  Future<void> _download(String source, String ext, {int? house}) async {
    if (busy || !session.export || offline || !_active) return;
    final record = detail!;
    await _run(() async {
      final bytes = await api.bytes(
        source == 'advances'
            ? '/advances/annual/archive/${record['id']}/files/$ext'
            : '$_bundlePath/${record['id']}/files/$source/$ext',
        query: {'house_id': ?house},
      );
      if (!_active ||
          offline ||
          !_visible ||
          detail != record ||
          !mounted ||
          ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      final title = house != null
          ? 'Дом_$house'
          : source == 'account'
          ? 'Бухгалтерия'
          : source == 'advances'
          ? 'Подотчёт'
          : 'ФХД';
      final draft = record['status'] == 'draft' ? '_черновик' : '';
      final name =
          '${title}_${record['year']}_комплект_${record['version']}$draft.$ext';
      if (kIsWeb) {
        await triggerWebDownload(
          bytes,
          name,
          mimeType: ext == 'pdf'
              ? 'application/pdf'
              : ext == 'docx'
              ? 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
              : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        );
      } else {
        final path = await FilePicker.saveFile(
          dialogTitle: 'Сохранить отчёт',
          fileName: name,
          type: FileType.custom,
          allowedExtensions: [ext],
          bytes: bytes,
        );
        if (path == null) return;
      }
      if (_active && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(kIsWeb ? 'Файл передан браузеру.' : 'Файл сохранён.'),
          ),
        );
      }
      _queued = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(api, _refresh);
    final now = ModalRoute.isCurrentOf(context) != false;
    if (!_visible && now && _queued) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    }
    _visible = now;
    return PopScope(
      canPop: !busy && detail == null && (!dirty || localSaved),
      onPopInvokedWithResult: (popped, _) async {
        if (popped || busy) return;
        if (detail != null) {
          _back();
          return;
        }
        if (await _leave() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              detail == null
                  ? 'Общий комплект за год'
                  : 'Версия ${detail!['version']} · ${detail!['year']}',
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Обновить источники',
              onPressed: busy ? null : _refresh,
              icon: const Icon(CupertinoIcons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: Column(
                children: [
                  if (busy) const LinearProgressIndicator(),
                  if (error != null || draftError != null)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * .21,
                      ),
                      child: SingleChildScrollView(
                        primary: false,
                        child: _Notice(error ?? draftError!, error: true),
                      ),
                    ),
                  Expanded(
                    child: AbsorbPointer(
                      absorbing: busy,
                      child: ExcludeFocus(
                        excluding: busy,
                        child: ListView(
                          key: ValueKey((info?['year'], detail?['id'])),
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: _insets(context),
                          children: [
                            FinanceSyncBar(api: api),
                            if (detail != null)
                              ..._archive(detail!)
                            else if (info != null)
                              ..._editor(info!)
                            else if (!busy)
                              TextButton(
                                onPressed: _refresh,
                                child: const Text('Повторить загрузку'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
