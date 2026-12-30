part of 'screens.dart';

class _Archive extends ConsumerStatefulWidget {
  const _Archive({
    required this.report,
    required this.api,
    required this.busy,
    required this.offline,
    required this.onRefresh,
    required this.onExport,
  });

  final _Report report;
  final FinanceApi api;
  final bool busy, offline;
  final Future<void> Function() onRefresh;
  final void Function(int, int)? onExport;

  @override
  ConsumerState<_Archive> createState() => _ArchiveState();
}

class _ArchiveState extends ConsumerState<_Archive> {
  final _reason = TextEditingController();
  final _exception = TextEditingController();
  _Report? _draft;
  String? _requestId, _error, _notice;
  List<_Json>? _history;
  _Json? _detail, _comparison;
  _Report? _archived;
  bool _open = false, _loading = false, _pending = false;

  _Report get data => widget.report;
  bool get _blocked => _loading || widget.busy;
  bool get _stale =>
      _draft != null &&
      (_draft!.snapshot != data.snapshot ||
          _draft!.latestVersion != data.latestVersion ||
          _draft!.year != data.year);

  @override
  void dispose() {
    _reason.dispose();
    _exception.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_Archive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report.snapshot != data.snapshot) _comparison = null;
    if (oldWidget.report.year != data.year) {
      _detail = _comparison = null;
      _archived = null;
      _notice = _error = null;
    }
    if (oldWidget.report.year != data.year ||
        oldWidget.report.latestVersion != data.latestVersion) {
      _history = null;
      if (_open) _pending = true;
    }
    if (_pending && !_blocked) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pending && !_blocked) _list();
      });
    }
  }

  bool _allowed({bool issue = false}) {
    if (!mounted ||
        financeSyncFor(widget.api)?.denied == true ||
        ref.read(currentOrganizationProvider) != data.org ||
        !ref.read(currentOrganizationFunctionProvider).hasUk ||
        !identical(ref.read(financeApiProvider), widget.api)) {
      return false;
    }
    final rights = ref.read(permissionStateProvider);
    return rights.hasPermission('finance.read') &&
        (!issue ||
            (rights.hasPermission('finance.manage') &&
                !financeIsOffline(widget.api)));
  }

  void _validate(_Json item, int year) {
    if (item['organization_id'] != data.org ||
        item['year'] != year ||
        item['version'] is! int ||
        item['id'] is! int) {
      throw const FormatException();
    }
  }

  Future<void> _run(Future<void> Function(int) action) async {
    if (!_allowed() || _blocked) return;
    final year = data.year;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await action(year);
    } catch (e) {
      if (!_allowed() || year != data.year) return;
      final status = e is DioException ? e.response?.statusCode : null;
      if (status == 403 || status == 401) {
        _detail = _comparison = null;
        _archived = _draft = null;
        _history = null;
        _reason.clear();
        _exception.clear();
      }
      _error = financeError(e);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        if (_pending && !_blocked) _list();
      }
    }
  }

  Future<void> _list() => _run((year) async {
    _pending = false;
    final result = await widget.api.get(
      '/activity/versions',
      query: {'year': year},
    );
    if (!_allowed() || year != data.year) return;
    final rows = (result as List).cast<_Json>();
    for (final item in rows) {
      _validate(item, year);
    }
    _history = rows;
  });

  Future<void> _select(_Json row) => _run((year) async {
    final result = await widget.api.get('/activity/versions/${row['id']}');
    if (!_allowed() || year != data.year) return;
    final item = result as _Json;
    _validate(item, year);
    final archived = _Report(item['report']);
    if (archived.year != year ||
        archived.org != data.org ||
        item['id'] != row['id'] ||
        item['version'] != row['version'] ||
        archived.snapshot != item['snapshot'] ||
        item['snapshot'] != row['snapshot']) {
      throw const FormatException();
    }
    _detail = item;
    _archived = archived;
    _comparison = null;
  });

  Future<void> _compare([_Json? other]) => _run((year) async {
    final row = _detail!;
    final result =
        await widget.api.getFresh(
              '/activity/versions/${row['id']}/compare',
              query: other == null ? null : {'other_id': other['id']},
            )
            as _Json;
    if (!_allowed() || year != data.year || row != _detail) return;
    if (result['organization_id'] != data.org ||
        result['year'] != year ||
        result['version'] != row['version'] ||
        result['other_version'] != other?['version']) {
      throw const FormatException();
    }
    if (result['snapshot'] != (other?['snapshot'] ?? data.snapshot)) {
      _error =
          'Исходные данные изменились. Обновите отчёт и повторите сравнение.';
      return;
    }
    _comparison = result;
  });

  void _edit(_Report? draft) {
    setState(() {
      _draft = draft;
      _requestId = null;
      _error = _notice = null;
      if (draft == null) {
        _reason.clear();
        _exception.clear();
      }
    });
  }

  Future<void> _issue() async {
    if (_stale || _draft == null || _blocked || !_allowed(issue: true)) return;
    final reason = _reason.text.trim();
    final exception = _exception.text.trim();
    if (reason.length < 3 || (exception.isNotEmpty && exception.length < 3)) {
      setState(
        () => _error =
            'Введите не менее трёх символов в каждом заполненном поле.',
      );
      return;
    }
    final source = _draft!;
    final body = {
      'request_id': _requestId ??= const Uuid().v4(),
      'year': source.year,
      'snapshot': source.snapshot,
      'expected_version': source.latestVersion,
      'reason': reason,
      'exceptions': [if (exception.isNotEmpty) exception],
    };
    await _run((year) async {
      final result = await widget.api.post('/activity/versions', body) as _Json;
      if (!_allowed(issue: true)) return;
      _validate(result, year);
      if (result['snapshot'] != source.snapshot ||
          result['version'] != source.latestVersion! + 1) {
        throw const FormatException();
      }
      _edit(null);
      if (year != data.year) return;
      _notice = 'Версия № ${result['version']} сохранена за $year год.';
      await widget.onRefresh();
      if (!_allowed() || year != data.year) return;
      _pending = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final canManage = ref
        .watch(permissionStateProvider)
        .hasPermission('finance.manage');
    final latest = data.latestVersion!;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Action(
              icon: CupertinoIcons.archivebox,
              label: _open ? 'Свернуть историю' : 'Версии отчёта · $latest',
              onPressed: _blocked
                  ? null
                  : () {
                      setState(() => _open = !_open);
                      if (_open) _list();
                    },
            ),
            if (_open) ...[
              const SizedBox(height: 8),
              Text(
                'Архив за ${data.year} год. Сохранённые расчёты и PDF не меняются при исправлении журнала.',
              ),
              if (_loading) const LinearProgressIndicator(),
              if (_notice != null) Text(_notice!),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                TextButton(
                  onPressed: _blocked
                      ? null
                      : () async {
                          await widget.onRefresh();
                          if (mounted && !_blocked) _list();
                        },
                  child: const Text('Обновить данные'),
                ),
              ],
              if (widget.offline)
                const Text(
                  'Для выпуска, сравнения и выгрузки подключитесь к сети.',
                ),
              if (canManage)
                if (_draft == null)
                  _Action(
                    icon: CupertinoIcons.plus_circle,
                    label: 'Зафиксировать версию',
                    onPressed: _blocked || widget.offline
                        ? null
                        : () => _edit(data),
                  )
                else
                  _editor(),
              if (_history case final rows?)
                for (final row in rows)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Версия № ${row['version']}'),
                    subtitle: Text(
                      '${_date(row['created_at'])} · Автор № ${row['actor_id']}\n${row['reason']}',
                    ),
                    trailing: const Icon(
                      CupertinoIcons.chevron_right,
                      size: 18,
                    ),
                    selected: row['id'] == _detail?['id'],
                    onTap: _blocked ? null : () => _select(row),
                  ),
              if (_history?.isEmpty == true)
                const Text('За этот год выпусков пока нет.'),
              if (_detail != null) _version(_detail!, _archived!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _editor() {
    final source = _draft!;
    Widget input(String label, TextEditingController controller) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextField(
        controller: controller,
        enabled: !_loading,
        maxLength: 500,
        onChanged: (_) => _requestId = null,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Text(
          '${source.year} год · версия № ${source.latestVersion! + 1}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        _Amount('Поступления', source.totals.income),
        _Amount('Выплаты', source.totals.expense),
        _Periods(source),
        for (final warning in source.warnings) Text('• $warning'),
        const Text(
          'Основание и исключение войдут в PDF. Не указывайте персональные данные.',
        ),
        input('Основание выпуска', _reason),
        input('Исключение, если есть', _exception),
        if (_stale) ...[
          Text(
            source.year == data.year
                ? 'Данные изменились. Сверьте новый расчёт перед выпуском.'
                : 'Вернитесь в ${source.year} год или отмените ввод.',
          ),
          if (source.year == data.year)
            TextButton(
              onPressed: _blocked ? null : () => _edit(data),
              child: const Text('Принять новый расчёт'),
            ),
        ],
        _Action(
          icon: CupertinoIcons.check_mark_circled,
          label: 'Подтвердить выпуск',
          primary: true,
          onPressed: _blocked || _stale || widget.offline ? null : _issue,
        ),
        TextButton(
          onPressed: _blocked ? null : () => _edit(null),
          child: const Text('Отменить ввод'),
        ),
      ],
    );
  }

  Widget _version(_Json row, _Report report) => Column(
    key: ValueKey(row['id']),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(),
      Text(
        'Архив · ${report.year} год · версия № ${row['version']}',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      Text('${report.updated} · Автор № ${row['actor_id']}'),
      Text(row['reason']),
      _Amount('Поступления', report.totals.income),
      _Amount('Выплаты', report.totals.expense),
      _Periods(report),
      if (row['version'] == data.latestVersion && !widget.offline)
        _Action(
          icon: Icons.auto_awesome_outlined,
          label: 'Pulse AI по сохранённой версии',
          onPressed: _blocked
              ? null
              : () {
                  final request = FinanceInsightRequest(
                    'activity',
                    year: report.year,
                    reportVersion: row['version'] as int,
                  );
                  if (_allowed() &&
                      request.allowed(ref.read(permissionStateProvider))) {
                    Navigator.of(context).pushNamed(
                      FinanceInsightRequest.route,
                      arguments: request,
                    );
                  }
                },
        ),
      for (final note in row['exceptions'] as List) Text('• $note'),
      if (widget.onExport != null)
        _Action(
          icon: CupertinoIcons.arrow_down_doc,
          label: 'Сохранить архивный PDF',
          onPressed: _blocked || widget.offline
              ? null
              : () => widget.onExport!(row['id'], row['version']),
        ),
      if (row['previous_id'] != null)
        _changes('С предыдущей версией', row['changes']),
      _Action(
        icon: CupertinoIcons.arrow_right_arrow_left,
        label: 'Сравнить с текущим расчётом',
        onPressed: _blocked || widget.offline ? null : _compare,
      ),
      if ((_history?.length ?? 0) > 1)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Сравнить с другой версией'),
          children: [
            for (final other in _history!)
              if (other['id'] != row['id'])
                TextButton(
                  onPressed: _blocked || widget.offline
                      ? null
                      : () => _compare(other),
                  child: Text(
                    'Версия № ${row['version']} → № ${other['version']}',
                  ),
                ),
          ],
        ),
      if (_comparison case final current?)
        _changes(
          current['other_version'] == null
              ? 'С текущим расчётом'
              : 'С версией № ${current['other_version']}',
          current['changes'],
        ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Итоги и источники версии'),
        children: [_Summary(report)],
      ),
      for (final (label, groups) in [
        ('Месяцы', report.months),
        ('Статьи', report.categories),
        ('Направления', report.directions),
      ])
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('$label · архив'),
          children: [
            for (final item in groups)
              _Panel(item.label, _flows(item), icon: CupertinoIcons.doc_text),
          ],
        ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Дома · архив'),
        children: [for (final h in report.houses) _HouseCard(h)],
      ),
    ],
  );

  Widget _changes(String title, dynamic rows) {
    final lines = _rows(rows);
    String amount(int? cents) => cents == null ? '—' : formatMoney(cents);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text('$title · ${lines.length}'),
      children: [
        if (lines.isEmpty) const Text('Суммы совпадают.'),
        _MoreRows(
          lines,
          (line) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              '${line['label']}\n${amount(line['before'])} → ${amount(line['after'])}',
            ),
          ),
        ),
      ],
    );
  }
}
