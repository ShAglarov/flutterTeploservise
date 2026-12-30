part of 'activity.dart';

class _Summary extends StatefulWidget {
  const _Summary({super.key, required this.scope});
  final AdvanceScope scope;
  @override
  State<_Summary> createState() => _SummaryState();
}

class _SummaryState extends State<_Summary> {
  AdvanceScope get scope => widget.scope;
  AdvanceJson get ctx => scope.contextData;
  int get current => DateTime.parse(ctx['today']).year;
  late int year;
  int? house;
  int serial = 0;
  bool loading = false;
  String? error;
  AdvanceJson? data;

  @override
  void initState() {
    super.initState();
    year = current;
    if (_rows(ctx['houses']).any((h) => h['id'] == ctx['house_id'])) {
      house = ctx['house_id'];
    }
    _load();
  }

  @override
  void didUpdateWidget(_Summary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.scope.contextData, ctx)) {
      if (!_rows(ctx['houses']).any((h) => h['id'] == house)) house = null;
      _load();
    }
  }

  Future<void> _load() async {
    final id = ++serial;
    setState(() {
      loading = true;
      data = null;
      error = null;
    });
    try {
      final result = await scope.api.get(
        '/activity/summary',
        query: {'year': year, if (house != null) 'house_id': house},
      );
      if (!mounted || id != serial) return;
      if (result is! Map ||
          result['organization_id'] != ctx['organization_id'] ||
          result['year'] != year ||
          (house != null &&
              _rows(result['houses']).any((g) => g['house_id'] != house))) {
        throw const AdvanceException(
          'Сводка не соответствует выбранной организации, дому или году.',
        );
      }
      setState(() => data = Map<String, dynamic>.from(result));
    } catch (e) {
      if (mounted && id == serial) setState(() => error = _error(e));
    } finally {
      if (mounted && id == serial) setState(() => loading = false);
    }
  }

  Future<void> _open(int id) async {
    try {
      await scope.open(id);
    } catch (e) {
      if (mounted) setState(() => error = _error(e));
    }
  }

  List<Widget> _stock(AdvanceJson row) => [
    _pair('На 1 января', _money(row['opening_cents'])),
    _pair('Куплено', _money(row['purchased_cents'])),
    _pair('Установлено', _money(row['installed_cents'])),
    _pair('Списано', _money(row['written_off_cents'])),
    _pair('Возвращено продавцу', _money(row['returned_cents'])),
    _pair('Остаток', _money(row['remaining_cents'])),
    if ((row['pending_cents'] ?? 0) > 0)
      _pair('В том числе у покупателя', _money(row['pending_cents'])),
  ];

  Widget _house(AdvanceJson group, List<AdvanceJson> rows) => _box(context, [
    _title(context, group['label']),
    _pair('Использовано', _money(group['used_cents'])),
    _pair('Остаток', _money(group['remaining_cents'])),
    ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Расшифровка по закупкам'),
      children: [
        _stack([
          ..._stock(group),
          for (final r in rows) ...[
            const Divider(),
            _title(context, r['name']),
            if (group['house_id'] == null)
              Text(_location(scope, r))
            else if ((r['object_name'] ?? '') != '' &&
                r['object_name'] != group['label'])
              Text(r['object_name']),
            Text(switch (r['direction']) {
              'uk' => 'Управляющая компания',
              'rso' => 'Ресурсоснабжение',
              _ => 'Общие материалы',
            }),
            if ((r['opening_qty'] ?? 0) > 0)
              _pair('На 1 января', _volume(r, 'opening')),
            if ((r['purchased_qty'] ?? 0) > 0)
              _pair('Куплено', _volume(r, 'purchased')),
            if ((r['received_qty'] ?? 0) > 0)
              _pair('Получено', _volume(r, 'received')),
            if ((r['transferred_qty'] ?? 0) > 0)
              _pair('Передано', _volume(r, 'transferred')),
            if ((r['sent_back_qty'] ?? 0) > 0)
              _pair('Возвращено покупателю', _volume(r, 'sent_back')),
            if ((r['installed_qty'] ?? 0) > 0)
              _pair('Установлено', _volume(r, 'installed')),
            if ((r['written_off_qty'] ?? 0) > 0)
              _pair('Списано', _volume(r, 'written_off')),
            if ((r['returned_qty'] ?? 0) > 0)
              _pair('Возвращено продавцу', _volume(r, 'returned')),
            _pair('Остаток', _volume(r, 'remaining')),
            _button(
              'Заявка ${r['number'] ?? r['purchase_id']}',
              CupertinoIcons.arrow_right_circle,
              () => _open(r['purchase_id']),
            ),
          ],
        ]),
      ],
    ),
  ]);

  Widget _settlements(List<AdvanceJson> accounts) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: const Text('Расчёты с сотрудниками'),
    children: [
      for (final s in _rows(data?['employees']))
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _box(context, [
            _title(context, s['buyer_name'] ?? _who(scope, s['buyer_id'])),
            _pair('На 1 января', _money(s['opening_cents'])),
            _pair('Выдано', _money(s['issued_cents'])),
            _pair('Принято к отчёту', _money(s['accepted_cents'])),
            _pair('Возвращено', _money(s['returned_cents'])),
            _pair('Возмещено', _money(s['reimbursed_cents'])),
            _pair('Сальдо', _money(s['balance_cents'])),
            if (s['to_return_cents'] > 0)
              _pair('Вернуть организации', _money(s['to_return_cents'])),
            if (s['to_reimburse_cents'] > 0)
              _pair('Возместить сотруднику', _money(s['to_reimburse_cents'])),
            for (final request in accounts.where(
              (r) => r['buyer_id'] == s['buyer_id'],
            ))
              _button(
                'Заявка ${request['number'] ?? request['purchase_id']} · ${_money(request['balance_cents'])}',
                CupertinoIcons.arrow_right_circle,
                () => _open(request['purchase_id']),
              ),
          ]),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final groups = _rows(data?['houses']);
    final rows = _rows(data?['rows']);
    final accounts = _rows(data?['settlements']);
    final houses = _rows(ctx['houses']);
    return _stack([
      _title(context, 'Материалы по объектам'),
      _hint(
        context,
        'Выберите год и дом. В расшифровке откройте заявку, чтобы принять материал или отметить установку.',
      ),
      _actionsRow([
        _button(
          '${year - 1}',
          CupertinoIcons.chevron_left,
          year > 1900
              ? () {
                  year--;
                  _load();
                }
              : null,
        ),
        _button(
          '$year · обновить',
          CupertinoIcons.refresh,
          loading ? null : _load,
          primary: true,
        ),
        if (year < current)
          _button('${year + 1}', CupertinoIcons.chevron_right, () {
            year++;
            _load();
          }),
      ]),
      if (houses.isNotEmpty)
        ExpansionTile(
          key: ValueKey(house),
          tilePadding: EdgeInsets.zero,
          title: Text(
            house == null
                ? 'Все объекты'
                : _location(scope, {'house_id': house}),
          ),
          children: [
            if (house != null)
              ListTile(
                title: const Text('Все объекты'),
                onTap: () {
                  house = null;
                  _load();
                },
              ),
            for (final h in houses)
              if (h['id'] != house)
                ListTile(
                  title: Text(h['name']),
                  onTap: () {
                    house = h['id'];
                    _load();
                  },
                ),
          ],
        ),
      if (loading) const LinearProgressIndicator(),
      if (error != null) _hint(context, error!, error: true),
      if (data != null) ...[
        if (groups.isEmpty)
          const Text(
            'За выбранный период нет материалов и переходящих остатков.',
          )
        else ...[
          _box(context, [
            _title(context, 'На ${_date(data!['as_of'])}'),
            ..._stock(data!['totals']),
            if (rows.any((r) => (r['remaining_qty'] ?? 0) > 0))
              Text(
                'Позиций с остатком · ${rows.where((r) => (r['remaining_qty'] ?? 0) > 0).length}',
              ),
            _hint(
              context,
              'Для ФХД и годового отчёта дома. Использование материалов не создаёт повторный расход или начисление жителям.',
            ),
          ]),
          for (final g in groups)
            _house(
              g,
              rows.where((r) => r['house_id'] == g['house_id']).toList(),
            ),
        ],
        if (accounts.isNotEmpty && house == null) _settlements(accounts),
        if (scope.can('advance.account') || scope.can('advance.read'))
          _ReportLinks(org: ctx['organization_id']),
      ],
    ]);
  }
}

class _ReportLinks extends ConsumerWidget {
  const _ReportLinks({required this.org});
  final int org;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(currentOrganizationProvider) != org ||
        !ref.watch(currentOrganizationFunctionProvider).hasUk ||
        !ref.watch(permissionStateProvider).hasPermission('finance.read')) {
      return const SizedBox.shrink();
    }
    return _actionsRow([
      _button(
        'Открыть ФХД',
        CupertinoIcons.chart_bar,
        () => Navigator.pushNamed(context, '/finance/activity'),
      ),
      _button(
        'Годовой отчёт дома',
        CupertinoIcons.house,
        () => Navigator.pushNamed(context, '/finance/building-year'),
      ),
    ]);
  }
}
