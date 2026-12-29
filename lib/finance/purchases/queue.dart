part of 'screens.dart';

class _Queue extends StatefulWidget {
  const _Queue(
    this.session, {
    required this.back,
    required this.incidentId,
    required this.create,
  });
  final _Session session;
  final Widget back;
  final int? incidentId;
  final bool create;

  @override
  State<_Queue> createState() => _QueueState();
}

class _QueueState extends State<_Queue> {
  _Session get session => widget.session;
  bool get _canCreate =>
      session.can('purchase.create') &&
      session.rights.hasPermission('incident.read');
  int _generation = 0;
  Object? _error;
  List<_Json>? _list;
  String _query = '';
  String _filter = 'all';
  int? _selected;
  int _refreshId = 0;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.create && _canCreate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _add();
      });
    }
  }

  Future<void> _load({bool force = false}) async {
    final generation = ++_generation;
    try {
      final rows = _rows(
        await session.api.get(
          '/purchases',
          query: {
            if (widget.incidentId != null) 'incident_id': widget.incidentId,
          },
        ),
      ).toList();
      if (!mounted || generation != _generation) return;
      rows.sort((a, b) {
        final score = _priority(a).compareTo(_priority(b));
        if (score != 0) return score;
        return '${a['needed_on']}'.compareTo('${b['needed_on']}');
      });
      setState(() {
        _list = rows;
        _error = null;
        if (force) _refreshId++;
        if (!rows.any((p) => p['id'] == _selected)) _selected = null;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = e;
        _list = null;
      });
    }
  }

  int _priority(_Json p) {
    final overdue =
        p['unresolved'] == true &&
        '${p['needed_on']}'.compareTo(p['today'] ?? session.today) < 0;
    return (p['unresolved'] == true ? 0 : 4) +
        (p['urgent'] == true ? 0 : 1) +
        (overdue ? 0 : 2);
  }

  bool _include(_Json p) {
    final matches = switch (_filter) {
      'unread' => p['unread'] == true,
      'open' => p['unresolved'] == true,
      'mine' => p['on_my_control'] == true,
      'exception' =>
        p['exception'] == true ||
            p['correction'] != null ||
            (p['pending_refund_cents'] ?? 0) > 0,
      'all' => true,
      _ => _filter == p['status'],
    };
    return matches &&
        [
          p['id'],
          p['incident_id'],
          p['title'],
          p['author_name'],
          p['buyer_name'],
          p['control_name'],
          p['address'],
          p['object_name'],
          p['supplier'],
          p['status_label'],
        ].join(' ').toLowerCase().contains(_query);
  }

  Future<void> _openDetail(int id) async {
    if (MediaQuery.sizeOf(context).width >= 980 &&
        _list != null &&
        _list!.any((p) => p['id'] == id)) {
      setState(() => _selected = id);
      return;
    }
    await _open<void>(context, _Detail(session, id));
    if (mounted) _load();
  }

  Future<void> _add() async {
    final id =
        widget.incidentId ?? await _open<int>(context, const _IncidentPicker());
    if (!mounted || id == null) return;
    final created = await _open<_Json>(context, _Editor(session, id));
    if (!mounted || created == null) return;
    await _load();
    if (mounted) _openDetail(created['id']);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 980;
    final filtered = _list?.where(_include).toList();
    final count = _list?.where((p) => p['unread'] == true).length ?? 0;
    final list = Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Дом, товар, сотрудник, номер',
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            spacing: 8,
            children: [
              for (final entry in {
                'all': 'Все',
                'unread': 'Уведомления · $count',
                if (_filter == 'mine' ||
                    (_list?.any((p) => p['on_my_control'] == true) ?? false))
                  'mine': 'На моём контроле',
                'submitted': 'На согласовании',
                'approved': 'Поручено',
                'returned': 'На доработке',
                'open': 'В работе',
                'exception': 'Требуют проверки',
                'purchased': 'Куплено',
              }.entries)
                ChoiceChip(
                  selected: entry.key == _filter,
                  label: Text(entry.value),
                  onSelected: (_) => setState(() => _filter = entry.key),
                ),
            ],
          ),
        ),
        Expanded(
          child: filtered == null
              ? _Loading(_error, _load)
              : RefreshIndicator(
                  onRefresh: () => _load(force: true),
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: filtered.isEmpty ? 1 : filtered.length,
                    itemBuilder: (_, index) {
                      if (filtered.isEmpty) {
                        return const _Hint('Закупок по этому запросу нет.');
                      }
                      final p = filtered[index];
                      final selected = wide && p['id'] == _selected;
                      return Card(
                        color: selected
                            ? Theme.of(context).colorScheme.primaryContainer
                            : null,
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          onTap: () => _openDetail(p['id']),
                          contentPadding: const EdgeInsets.all(14),
                          title: Text('№ ${p['id']} · ${p['title']}'),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 5,
                            children: [
                              Text(
                                'Инцидент № ${p['incident_id']} · ${p['address'] ?? p['object_name']}',
                              ),
                              Text(
                                '${p['author_name']} · к ${_day(p['needed_on'])}',
                              ),
                              if (p['control_name'] != null)
                                Text(
                                  'На контроле · ${p['control_name']} · № ${p['control_id']}',
                                ),
                              Text(
                                [
                                  if (p['unread'] == true) '● Новое',
                                  if (p['urgent'] == true) 'Срочно',
                                  if (_priority(p) < 2) 'Просрочено',
                                  p['status_label'],
                                ].join(' · '),
                              ),
                              Text(
                                formatMoney(
                                  p['actual_cents'] ?? p['total_cents'],
                                ),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
    final pane = Scaffold(
      appBar: AppBar(
        leading: widget.back,
        title: Text(
          widget.incidentId == null
              ? 'Закупки'
              : 'Закупки · № ${widget.incidentId}',
        ),
        actions: [
          IconButton(
            tooltip: 'Обновить',
            onPressed: () => _load(force: true),
            icon: const Icon(Icons.refresh),
          ),
          PopupMenuButton<String>(
            onSelected: (action) async {
              if (action == 'catalog') {
                _open<_Json>(context, _Catalog(session, choose: false));
              } else {
                final updated = await _open<_Json>(context, _Settings(session));
                if (mounted && updated != null) _load(force: true);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'catalog',
                child: Text('Каталог товаров'),
              ),
              if (session.can('finance.manage'))
                const PopupMenuItem(
                  value: 'settings',
                  child: Text('Директор и замещение'),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(child: list),
      floatingActionButton: _canCreate
          ? FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text('Добавить закупку'),
            )
          : null,
    );
    if (!wide) return pane;
    return Row(
      children: [
        SizedBox(width: 398, child: pane),
        const VerticalDivider(width: 1),
        Expanded(
          child: _selected == null || _list == null
              ? const Scaffold(
                  body: Center(child: Text('Выберите закупку для просмотра')),
                )
              : _Detail(
                  session,
                  _selected!,
                  key: ValueKey((_selected, _refreshId)),
                  inline: true,
                  onChanged: _load,
                ),
        ),
      ],
    );
  }
}

class _IncidentPicker extends ConsumerStatefulWidget {
  const _IncidentPicker();
  @override
  ConsumerState<_IncidentPicker> createState() => _IncidentPickerState();
}

class _IncidentPickerState extends ConsumerState<_IncidentPicker> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(allIncidentsProvider);
    final list = state.value
        ?.where(
          (i) =>
              i.id > 0 &&
              i.localPendingAck != true &&
              i.status != IncidentStatus.closed &&
              i.status != IncidentStatus.resolved &&
              '${i.id} ${i.title} ${i.gisAddress}'.toLowerCase().contains(
                query,
              ),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Открытые инциденты')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                onChanged: (value) =>
                    setState(() => query = value.toLowerCase().trim()),
                decoration: const InputDecoration(
                  labelText: 'Номер или название',
                ),
              ),
            ),
            Expanded(
              child: list == null
                  ? _Loading(
                      state.error,
                      () => ref.invalidate(allIncidentsProvider),
                    )
                  : list.isEmpty
                  ? const Center(
                      child: Text('Нет синхронизированных открытых инцидентов'),
                    )
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, index) {
                        final incident = list[index];
                        return ListTile(
                          title: Text(
                            '№ ${incident.id} · ${incident.title ?? incident.gisAddress ?? 'Инцидент'}',
                          ),
                          onTap: () => Navigator.pop(context, incident.id),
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

class _Settings extends StatefulWidget {
  const _Settings(this.session);
  final _Session session;
  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  FinanceApi get api => widget.session.api;
  late Future<void> _load = _init();
  late Map<int, String> _approvers;
  int? director, deputy;
  String? from, until;
  String limit = '';
  bool reserve = true;

  Future<void> _init() async {
    final results = await Future.wait([
      api.get('/purchases/settings'),
      api.get('/purchases/staff'),
    ]);
    final settings = results[0] as _Json;
    _approvers = _staff(_rows(results[1]), right: 'can_approve');
    director = settings['director_id'];
    deputy = settings['deputy_id'];
    from = settings['starts_on'];
    until = settings['ends_on'];
    limit = settings['limit_cents'] == null
        ? ''
        : _rubles(settings['limit_cents']);
    reserve = settings['reserve'];
  }

  Future<_Json> _save() async {
    if (!_approvers.containsKey(director)) {
      throw const _Validation(
        'Назначьте генерального директора с правом согласования.',
      );
    }
    if (deputy != null &&
        (director == deputy ||
            !_approvers.containsKey(deputy) ||
            from == null ||
            until == null ||
            from!.compareTo(until!) > 0)) {
      throw const _Validation(
        'Укажите другого согласующего и корректный срок замещения.',
      );
    }
    await api.put('/purchases/settings', {
      'director_id': director,
      'deputy_id': deputy,
      'starts_on': deputy == null ? null : from,
      'ends_on': deputy == null ? null : until,
      'limit_cents': deputy == null
          ? null
          : _amount(limit, label: 'предел полномочий'),
      'reserve': reserve,
    });
    return {};
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _load,
    builder: (context, snap) {
      if (snap.hasError || snap.connectionState != ConnectionState.done) {
        return Scaffold(
          appBar: AppBar(),
          body: _Loading(snap.error, () => setState(() => _load = _init())),
        );
      }
      return _FormPage(
        'Правила закупок',
        [
          _Section('Согласование', [
            if (_approvers.isEmpty)
              const _Hint(
                'Назначьте сотрудникам право согласования закупок.',
                warning: true,
              ),
            _Choice<int>(
              'Генеральный директор',
              director,
              _approvers,
              (v) => setState(() => director = v),
            ),
            _Choice<int>(
              'Заместитель',
              deputy ?? 0,
              {0: 'Без замещения', ..._approvers},
              (v) => setState(() => deputy = v == 0 ? null : v),
            ),
            if (deputy != null) ...[
              _Date('Начало', from, (v) => setState(() => from = v)),
              _Date('Окончание', until, (v) => setState(() => until = v)),
              _Field('Лимит заместителя', limit, (v) => limit = v, money: true),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Резервировать деньги при согласовании'),
              value: reserve,
              onChanged: (v) => setState(() => reserve = v),
            ),
          ]),
        ],
        'Сохранить',
        _save,
      );
    },
  );
}
