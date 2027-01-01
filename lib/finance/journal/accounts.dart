part of 'forms.dart';

const _kinds = {
  'cash': 'Касса',
  'bank': 'Расчётный счёт',
  'special': 'Специальные средства',
  'advance': 'Под отчётом',
};

const _details = {
  'location': 'Место хранения',
  'cash_register': 'Кассовый аппарат',
  'bank_name': 'Банк',
  'bank_account': 'Номер счёта',
  'purpose': 'Назначение',
  'recipient': 'Получатель',
  'due_date': 'Срок возврата',
  'restriction_reason': 'Основание ограничения',
};

String _stamp(String iso) => '${_day(iso)} · ${iso.substring(11, 16)} UTC';

String _staffMember(Map<int, String> staff, int id) =>
    staff[id] ?? 'Сотрудник № $id';

String _assignees(Map<int, String> staff, List ids) => ids.isEmpty
    ? 'не назначены'
    : ids.cast<int>().map((id) => _staffMember(staff, id)).join(', ');

bool _needsStatement(String kind) => kind == 'bank' || kind == 'special';

String _nextStep(String kind) => switch (kind) {
  'cash' =>
    'Пересчитайте наличные. Подтвердить остаток должен другой сотрудник с правом настройки счетов.',
  'bank' ||
  'special' => 'Прикрепите выписку, затем подтвердите начальный остаток.',
  _ => 'Подтвердите начальный остаток в карточке счёта.',
};

List<String> _summary(_Row account, Map<int, String> staff) {
  final details = account['details'] as Map? ?? {};
  final opened = account['opening_date'] != null;
  final count = details['opening_count'] as Map?;
  final transit = account['kind'] == 'transit';
  return [
    if (account['kind'] == 'bank') _rublesOnly,
    if (opened) ...[
      'На начало учёта · ${_day(account['opening_date'])} · ${formatMoney(account['opening_cents'])}',
      if (details['opening_document'] != null)
        'Основание · ${details['opening_document']}',
      if (details['opening_actor_id'] != null)
        'Подтвердил · ${_staffMember(staff, details['opening_actor_id'])}',
      if (account['balance_private'] == true)
        'Остаток скрыт для защиты данных об оплате труда.'
      else if (!transit) ...[
        'Свободно · ${formatMoney(account['available_cents'])}',
        'Ограничено · ${formatMoney(account['restricted_cents'])}',
        'Резервы · ${formatMoney(account['balance_cents'] - account['available_cents'] - account['restricted_cents'])}',
      ],
    ] else ...[
      'Остаток не задан',
      if (account['balance_cents'] is int)
        'Движения · ${formatMoney(account['balance_cents'])}',
    ],
    if (count != null) ...[
      'Пересчёт на ${_day(count['opening_date'])} · ${formatMoney(count['opening_cents'])}',
      'Пересчитал · ${_staffMember(staff, count['actor_id'])} · ${_stamp(count['created_at'])}',
      'Документ пересчёта · ${count['opening_document']}',
    ],
    if (!transit && account['assignee_ids'] != null)
      'Ответственные · ${_assignees(staff, account['assignee_ids'])}',
    if (account['reconciled_on'] != null)
      'Сверено по ${_day(account['reconciled_on'])}',
    for (final item in _details.entries)
      if (item.key != 'bank_account' && (details[item.key] ?? '').isNotEmpty)
        '${item.value} · ${item.key == 'due_date' ? _day(details[item.key]) : details[item.key]}',
  ];
}

/// A push may arrive during the initial request, a retry, or a route return.
/// Keep a single reader and repeat once for changes seen during that read.
mixin _LiveRead<T extends StatefulWidget, R> on State<T> {
  R? _data;
  Object? _loadError;
  Object? _reader;
  bool _again = false;

  bool get _canRead;
  bool get _retryInvalidatedRead => false;
  Future<R> _fetch();

  Future<void> _refresh() async {
    if (!_canRead) return;
    if (_reader != null) {
      _again = true;
      return;
    }
    final reader = _reader = Object();
    var retried = false;
    try {
      do {
        _again = false;
        try {
          final next = await _fetch();
          if (_reader != reader || !_canRead) return;
          setState(() {
            _data = next;
            _loadError = null;
          });
        } catch (error) {
          if (_reader != reader || !_canRead) return;
          // A /changes echo of our own POST can invalidate the directory GET
          // before the live permission check finishes. Coalesce any pending
          // refresh with one new authorized read. Never resubmit the form.
          if (error is FinanceReadInvalidated && _retryInvalidatedRead) {
            if (!retried) {
              retried = true;
              _again = true;
              continue;
            }
            setState(() {
              _data = null;
              _loadError = const FinanceOfflineException(
                'Список счетов снова изменился. Обновите список для сверки.',
              );
            });
            return;
          }
          final status = error is DioException
              ? error.response?.statusCode
              : null;
          setState(() {
            // A transient failure can leave the last snapshot on screen unless
            // we already know it is obsolete or access has been withdrawn.
            if (retried || status == 401 || status == 403 || status == 404) {
              _data = null;
            }
            _loadError = error;
          });
        }
      } while (_again && _canRead);
    } finally {
      if (_reader == reader) _reader = null;
    }
  }
}

Widget _protectedRead(FinanceApi api, Widget child) {
  final sync = financeSyncFor(api);
  if (sync == null) return child;
  return ListenableBuilder(
    listenable: sync,
    child: child,
    builder: (context, content) =>
        sync.denied ? ListView(children: [FinanceSyncBar(api: api)]) : content!,
  );
}

abstract class _DirectoryState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T>
    with FinanceLiveState<T>, _LiveRead<T, List<dynamic>> {
  late final FinanceApi _api = ref.read(financeApiProvider);
  // A directory may remain accessible with fewer rights, but its old rows
  // (other cashiers' drawers, individual balances) must no longer be visible.
  late final initialAccess = _scope(ref.read(permissionStateProvider));
  late final _version = ref.read(permissionStateProvider).version;
  (bool, bool, bool, bool, bool, bool) _scope(PermissionSnapshot access) => (
    access.hasPermission('finance.read'),
    access.hasPermission('finance.manage'),
    access.hasPermission('finance.cashier'),
    access.hasPermission('finance.close'),
    access.hasPermission('finance.reopen'),
    const [
      'payroll.read',
      'payroll.manage',
      'payroll.pay',
    ].any(access.hasPermission),
  );
  Map<int, String> staff = {};
  String? _notice;
  bool _inChild = false;
  late final _sync = financeSyncFor(_api);
  bool _denied = false;

  String get title;
  String get path;
  Iterable<String> get _readKeys => [path, '/staff'];
  String get empty;
  bool permitted(PermissionSnapshot access) =>
      access.hasPermission('finance.read') ||
      access.hasPermission('finance.manage') ||
      access.hasPermission('finance.close') ||
      (widget is PeriodsScreen && access.hasPermission('finance.reopen'));

  Widget? guide(PermissionSnapshot access) => null;
  Widget? action(PermissionSnapshot access) => null;
  Widget row(_Row data, _Records all, PermissionSnapshot access);

  @override
  bool get _canRead {
    if (!mounted || !identical(_api, ref.read(financeApiProvider))) {
      return false;
    }
    final access = ref.read(permissionStateProvider);
    return !_inChild &&
        permitted(access) &&
        access.version == _version &&
        initialAccess == _scope(access) &&
        financeSyncFor(_api)?.denied != true;
  }

  @override
  Future<List<dynamic>> _fetch() =>
      Future.wait([_api.get(path), _api.get('/staff')]);

  @override
  void initState() {
    super.initState();
    _denied = _sync?.denied ?? false;
    _sync?.addListener(_accessChanged);
    if (!_denied) _refresh();
  }

  void _accessChanged() {
    if (!mounted || _denied == _sync?.denied) return;
    setState(() {
      _denied = _sync!.denied;
      // Ignore even a late response that arrives after access is restored.
      _reader = null;
      _data = null;
      _loadError = null;
      _notice = null;
      staff = {};
    });
    if (!_denied) _refresh();
  }

  @override
  void dispose() {
    _sync?.removeListener(_accessChanged);
    super.dispose();
  }

  Future<void> open<R>(Widget screen, {String? success}) => _visit(
    () => Navigator.of(
      context,
    ).push<R>(MaterialPageRoute<R>(builder: (_) => screen)),
    success,
  );

  Future<void> _visit<R>(Future<R?> Function() push, [String? success]) async {
    if (!_canRead) return;
    _inChild = true;
    try {
      final result = await push();
      if (!mounted) return;
      _notice = result == null ? null : success;
    } finally {
      _inChild = false;
    }
    await _refresh();
  }

  bool get showPeriods => false;

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(permissionStateProvider);
    if (!identical(_api, ref.watch(financeApiProvider)) ||
        !permitted(access) ||
        access.version != _version ||
        initialAccess != _scope(access)) {
      return _sessionChanged;
    }
    watchFinance(_api, _refresh);
    final data = _data;
    final rows = data == null ? <_Row>[] : _rows(data.first);
    final mainAction = data == null ? null : action(access);
    staff = data == null ? {} : _names(_rows(data.last));
    // Preserve each expanded tile when a new period or history row is prepended.
    final indices = <Key, int>{
      for (var i = 0; i < rows.length; i++) ValueKey<int>(rows[i]['id']): i + 1,
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (showPeriods)
            IconButton(
              tooltip: 'Периоды',
              onPressed: () => open<void>(const PeriodsScreen()),
              icon: const Icon(Icons.date_range_outlined),
            ),
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Обновить',
          ),
        ],
      ),
      body: SafeArea(
        child: _bounded(
          _denied
              ? ListView(children: [FinanceSyncBar(api: _api)])
              : ListView.builder(
                  key: PageStorageKey(path),
                  padding: const EdgeInsets.all(12),
                  itemCount: rows.length + 1,
                  findChildIndexCallback: (key) => indices[key],
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FinanceSyncBar(api: _api, keys: _readKeys),
                          if (data != null) ...[
                            ?guide(access),
                            if (mainAction != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: mainAction,
                              ),
                          ],
                          if (_notice != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(_notice!),
                              ),
                            ),
                          if (_loadError != null)
                            _failure(_loadError!, _refresh)
                          else if (data == null)
                            const Center(child: CircularProgressIndicator())
                          else if (rows.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(24),
                              child: JournalHeading(
                                Icons.inbox_outlined,
                                empty,
                              ),
                            ),
                        ],
                      );
                    }
                    final item = rows[index - 1];
                    return KeyedSubtree(
                      key: ValueKey<int>(item['id']),
                      child: row(item, rows, access),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsState();
}

class _AccountsState extends _DirectoryState<AccountsScreen> {
  @override
  bool get _retryInvalidatedRead => !financeIsOffline(_api);

  @override
  bool permitted(PermissionSnapshot access) =>
      super.permitted(access) || access.hasPermission('finance.cashier');

  bool get _cashierOnly => !super.permitted(ref.read(permissionStateProvider));

  @override
  bool get showPeriods => !_cashierOnly;
  @override
  String get title => _cashierOnly ? 'Пересчёт наличных' : 'Кассы и счета';
  @override
  String get path => '/journal/accounts';
  @override
  Iterable<String> get _readKeys {
    final access = ref.read(permissionStateProvider);
    return [
      if (!_cashierOnly) ...super._readKeys,
      if (access.hasPermission('finance.cashier') &&
          !access.hasPermission('finance.manage'))
        '/journal/counts',
    ];
  }

  @override
  String get empty => _cashierOnly
      ? 'Нет назначенных касс без подтверждённого начального остатка'
      : 'Счетов пока нет';

  @override
  Future<List<dynamic>> _fetch() async {
    final access = ref.read(permissionStateProvider);
    if (!access.hasPermission('finance.cashier') ||
        access.hasPermission('finance.manage')) {
      return super._fetch();
    }
    // Кассиру без права обзора недоступны справочник сотрудников и чужие счета.
    // При совмещении обязанностей право пересчитать определяет тот же /counts.
    final ownOnly = _cashierOnly;
    final result = await Future.wait([
      _api.get('/journal/counts'),
      if (!ownOnly) ...[_api.get(path), _api.get('/staff')],
    ]);
    final assigned = _rows(result.first);
    if (ownOnly) return [assigned, []];
    final ids = {for (final item in assigned) item['id']};
    return [
      [
        for (final row in _rows(result[1]))
          {...row, 'assigned_for_count': ids.contains(row['id'])},
      ],
      result.last,
    ];
  }

  @override
  Widget guide(PermissionSnapshot access) {
    final manage = access.hasPermission('finance.manage');
    if (_cashierOnly) {
      return const FinanceGuide(
        topic: 'accounts',
        showAi: false,
        title: 'Как передать пересчёт',
        hint: 'Откройте назначенную кассу и укажите сумму по акту.',
        steps: [
          'Пересчитайте наличные на выбранную дату. Если денег нет, укажите ноль.',
          'Запишите номер акта и сохраните пересчёт.',
          'Другой сотрудник проверит и подтвердит начальный остаток.',
        ],
      );
    }
    return FinanceGuide(
      topic: 'accounts',
      title: manage ? 'С чего начать учёт' : 'Как проверить остаток',
      hint: manage
          ? 'Создайте счёт и откройте его для подтверждения остатка.'
          : 'Откройте счёт, чтобы увидеть доступную сумму и ограничения.',
      steps: [
        if (manage) ...[
          'Добавьте кассу или счёт. Назовите его так, чтобы сотрудники легко нашли нужный.',
          'Для кассы назначьте кассира. Начальный пересчёт подтверждает другой сотрудник.',
          'Для расчётного и специального счёта прикрепите выписку и проверьте дату начала учёта.',
        ] else
          'Раскройте карточку. Свободный остаток учитывает ограничения и резервы.',
        if (access.hasPermission('finance.read'))
          'Нажмите «Операции» для просмотра журнала по этому счёту.'
        else if (!manage)
          'Сверьте дату начала учёта с датой закрываемого периода.',
        if (_mayTransferCash(access))
          'Чтобы объединить наличные, закройте обе смены. В кассе, которую хотите обнулить, выберите «Передать весь остаток».',
      ],
    );
  }

  @override
  Widget? action(PermissionSnapshot access) =>
      access.hasPermission('finance.manage')
      ? FilledButton.icon(
          onPressed: () => open<int>(
            const _AccountEdit('create'),
            success:
                'Счёт создан. Откройте его карточку для подготовки начального остатка.',
          ),
          icon: const Icon(Icons.add),
          label: const Text('Добавить кассу или счёт'),
        )
      : null;

  @override
  Widget row(_Row data, _Records all, PermissionSnapshot access) {
    final kind = _cashierOnly ? 'cash' : data['kind'] as String;
    final active = _cashierOnly || data['active'] == true;
    final opened = data['opening_date'] != null;
    final details = data['details'] as Map? ?? {};
    final proof = details['opening_proof'] as Map?;
    final counted = details['opening_count'] != null;
    final manager = access.hasPermission('finance.manage');
    final editable = kind != 'transit' && details['system'] != true;
    final canTransfer =
        _mayTransferCash(access) &&
        _cashDrawer(data) &&
        data['balance_cents'] > 0 &&
        all.any((other) => other['id'] != data['id'] && _cashDrawer(other));
    final preparing = editable && active && !opened;
    final mayCount =
        preparing &&
        kind == 'cash' &&
        (manager || _cashierOnly || data['assigned_for_count'] == true);
    final mayOpen =
        preparing &&
        manager &&
        (kind != 'cash' || counted && data['can_confirm_count'] == true) &&
        (!_needsStatement(kind) || proof != null);
    final showBank =
        active &&
        opened &&
        _needsStatement(kind) &&
        (access.hasPermission('finance.read') ||
            access.hasPermission('finance.reconcile'));
    final bank = details['bank_account'] as String? ?? '';
    final suffix = bank.isEmpty || data['name'].endsWith(_shortNumber(bank))
        ? ''
        : ' · ${_shortNumber(bank)}';
    final label = _kinds[kind] ?? 'В пути';
    Widget edit(String action, String label) => OutlinedButton(
      onPressed: () => open<int>(
        _AccountEdit(action, account: data),
        success: switch (action) {
          'count' =>
            'Пересчёт сохранён. Другой сотрудник должен подтвердить начальный остаток.',
          'opening' => 'Начальный остаток подтверждён.',
          _ => null,
        },
      ),
      child: JournalLabel(switch (action) {
        'count' => Icons.calculate_outlined,
        'opening' => Icons.check_circle_outline_rounded,
        'archive' => Icons.archive_outlined,
        'restore' => Icons.unarchive_outlined,
        _ => Icons.tune_rounded,
      }, label),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: JournalIcon(
          !active
              ? Icons.archive_outlined
              : switch (kind) {
                  'cash' => Icons.point_of_sale_rounded,
                  'bank' => Icons.account_balance_rounded,
                  'special' => Icons.lock_outline_rounded,
                  'advance' => Icons.person_outline_rounded,
                  _ => Icons.swap_horiz_rounded,
                },
        ),
        key: PageStorageKey('account-${data['id']}'),
        title: Text("${data['name']}$suffix"),
        subtitle: Text(
          '$label${active ? '' : ' · В архиве'}\n'
          '${data['balance_private'] == true
              ? 'Скрыто'
              : opened
              ? formatMoney(data['balance_cents'])
              : 'Остаток не задан'}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final line in _summary(data, staff))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(line),
            ),
          if (preparing && (mayCount || manager)) ...[
            if (kind == 'cash' && counted && !mayOpen)
              const JournalNote(
                'Ждём подтверждения другим сотрудником. Повторный пересчёт заменит предыдущий.',
              )
            else if (!mayOpen)
              JournalNote(_nextStep(kind))
            else
              const JournalNote(
                'Проверьте документы и подтвердите начальный остаток.',
              ),
            const SizedBox(height: 8),
          ],
          if (showBank)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: JournalNote(
                'В разделе сверки выберите этот счёт, чтобы проверить операции по выписке.',
                icon: Icons.fact_check_outlined,
              ),
            ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (access.hasPermission('finance.read'))
                FilledButton.tonal(
                  onPressed: () =>
                      open<void>(JournalScreen(accountId: data['id'])),
                  child: const JournalLabel(
                    Icons.receipt_long_rounded,
                    'Операции',
                  ),
                ),
              if (canTransfer)
                _CashTransferButton(
                  _api,
                  () => open<int>(
                    _CashBalance(data['id']),
                    success:
                        'Остаток передан. Обе кассы доступны для новых операций.',
                  ),
                ),
              if (showBank)
                OutlinedButton(
                  onPressed: () => _visit<void>(
                    () =>
                        Navigator.of(context).pushNamed<void>('/finance/bank'),
                  ),
                  child: const JournalLabel(
                    Icons.fact_check_outlined,
                    'Сверка с банком',
                  ),
                ),
              if (mayCount)
                edit(
                  'count',
                  counted ? 'Пересчитать повторно' : 'Пересчитать наличные',
                ),
              if (manager && editable) ...[
                if (proof != null)
                  OutlinedButton.icon(
                    onPressed: () => open<void>(
                      _ProofView(_api, data['id'], proof, access.version),
                    ),
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('Открыть копию основания'),
                  )
                else if (active)
                  OutlinedButton.icon(
                    onPressed: () => open<int>(
                      _ProofUpload(data),
                      success: 'Копия основания прикреплена.',
                    ),
                    icon: const Icon(Icons.attach_file),
                    label: Text(
                      _needsStatement(kind) && !opened
                          ? 'Прикрепить выписку'
                          : 'Прикрепить копию основания',
                    ),
                  ),
                if (mayOpen) edit('opening', 'Подтвердить остаток'),
                if (active) edit('update', 'Настройки'),
                OutlinedButton(
                  onPressed: () => open<void>(_History(data['id'])),
                  child: const JournalLabel(
                    Icons.history_rounded,
                    'История изменений',
                  ),
                ),
                if (active)
                  edit('archive', 'В архив')
                else
                  edit('restore', 'Восстановить'),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _History extends ConsumerStatefulWidget {
  final int id;
  const _History(this.id);

  @override
  ConsumerState<_History> createState() => _HistoryState();
}

class _HistoryState extends _DirectoryState<_History> {
  @override
  bool permitted(PermissionSnapshot access) =>
      access.hasPermission('finance.manage');
  @override
  String get title => 'История изменений';
  @override
  String get path => '/journal/accounts/${widget.id}/history';
  @override
  String get empty => 'Нет записей о настройках';
  @override
  Widget guide(PermissionSnapshot access) => const Padding(
    padding: EdgeInsets.only(bottom: 12),
    child: JournalNote(
      'Откройте изменение, чтобы сравнить настройки до и после него.',
      icon: Icons.history_rounded,
    ),
  );

  @override
  Widget row(_Row data, _Records all, PermissionSnapshot access) {
    final details = data['details'] as _Row;
    final action = switch (data['action']) {
      'account.count' => 'Пересчитаны наличные',
      'account.proof' => 'Прикреплена копия основания',
      'account.opening' => 'Подтверждён остаток',
      'account.create' => 'Счёт создан',
      _ => 'Изменены настройки',
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        leading: const JournalIcon(Icons.history_rounded),
        key: PageStorageKey('history-${widget.id}-${data['id']}'),
        title: Text(action),
        subtitle: Text(
          '${_stamp(data['created_at'])} · ${_staffMember(staff, data['actor_id'])}',
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        childrenPadding: const EdgeInsets.all(16),
        children: [
          Text('Основание · ${details['reason']}'),
          for (final key in ['before', 'after'])
            if (details[key] != null) ...[
              const Divider(),
              Text(
                '${key == 'before' ? 'Было' : 'Стало'} · ${details[key]['name']}'
                '${details[key]['active'] == true ? '' : ' · В архиве'}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final line in _summary(details[key], staff)) Text(line),
            ],
        ],
      ),
    );
  }
}

class _AccountEdit extends ConsumerStatefulWidget {
  final String action;
  final _Row? account;
  const _AccountEdit(this.action, {this.account});

  @override
  ConsumerState<_AccountEdit> createState() => _AccountEditState();
}

class _AccountEditState extends _EditState<_AccountEdit> {
  @override
  Iterable<String> get readKeys => [
    '/context',
    if (_setup) '/staff',
    if (_account != null) '/journal/accounts',
  ];

  _Row? get _account => widget.account;
  bool get _create => widget.action == 'create';
  bool get _setup => _create || widget.action == 'update';
  bool get _activate =>
      widget.action == 'archive' || widget.action == 'restore';
  bool get _opening => widget.action == 'opening';
  bool get _count => widget.action == 'count';
  bool get _withAmount => _opening || _count;
  bool get _acceptCount => _opening && _kind == 'cash';
  String _kind = 'cash';
  int? _requisitesId;
  String? _suggestedName;
  final _assigneeIds = <int>{};
  Map<int, String> _staff = {};

  @override
  bool permitted(PermissionSnapshot access) =>
      access.hasPermission('finance.manage') ||
      (_count && access.hasPermission('finance.cashier'));

  @override
  String get confirmLabel => _count ? 'Сохранить пересчёт' : 'Подтвердить';

  @override
  String get title => switch (widget.action) {
    'count' => 'Пересчёт наличных',
    'opening' => 'Начальный остаток',
    'archive' => 'Перенести в архив',
    'restore' => 'Восстановить счёт',
    'update' => 'Настройки счёта',
    _ => 'Новая касса или счёт',
  };

  @override
  Future<void> load() async {
    final result = await Future.wait([
      api.get('/context'),
      if (_setup) api.get('/staff'),
    ]);
    if (!sessionActive) return;
    today = DateTime.parse(result.first['today']);
    if (_setup) _staff = _names(_rows(result.last));
    _kind = _account?['kind'] ?? 'cash';
    _assigneeIds.addAll((_account?['assignee_ids'] as List? ?? []).cast<int>());
    final details = _account?['details'] as Map? ?? {};
    final count = details['opening_count'] as Map?;
    fields.addAll({
      'name': _account?['name'] ?? '',
      'opening_date': _acceptCount ? count!['opening_date'] : _iso(today),
      if (_acceptCount) ...{
        'opening': _rubles(count!['opening_cents']),
        'opening_document': count['opening_document'],
      },
      'restricted': _rubles(_account?['restricted_cents'] ?? 0),
      for (final key in _details.keys) key: details[key] ?? '',
    });
  }

  @override
  String? reviewIssue;

  @override
  Future<void> refreshLive() async {
    if (!sessionActive) return;
    final account = _account;
    if (account != null) {
      // Кассиру можно проверять только собственные назначения. Версию,
      // с которой начали пересчёт или подтверждение, не подменяем.
      final manage = ref
          .read(permissionStateProvider)
          .hasPermission('finance.manage');
      final rows = _rows(
        await api.get(manage ? '/journal/accounts' : '/journal/counts'),
      );
      if (!sessionActive) return;
      final latest = rows
          .where((row) => row['id'] == account['id'])
          .firstOrNull;
      if (latest == null) {
        _revoked = true;
        return;
      }
      if (latest['version'] != account['version']) {
        reviewIssue =
            'Счёт уже изменился. Откройте его заново и проверьте данные перед подтверждением.';
      }
    }
    if (!_setup) return;
    final staff = _names(_rows(await api.get('/staff')));
    if (sessionActive) _staff = staff;
  }

  bool get _restriction =>
      _opening ||
      (widget.action == 'update' && _account?['opening_date'] != null);

  void _chooseRequisites(_Row item) => setState(() {
    _requisitesId = item['id'];
    fields['bank_name'] = item['bank_name'];
    fields['bank_account'] = item['bank_account'];
    if (value('name').isEmpty || value('name') == _suggestedName) {
      final bank = value('bank_name').characters.take(100);
      _suggestedName = '$bank · ${_shortNumber(value('bank_account'))}';
      fields['name'] = _suggestedName!;
    }
  });

  void _detachRequisites() {
    if (value('name') == _suggestedName) fields['name'] = '';
    _suggestedName = null;
    _requisitesId = null;
  }

  List<String> get _detailKeys => [
    if (_kind == 'cash') ...['location', 'cash_register'],
    if (_kind == 'bank') ...['bank_name', 'bank_account'],
    'purpose',
    if (_kind == 'advance' || _kind == 'special') 'recipient',
    if (_kind == 'advance') 'due_date',
    if (_restriction) 'restriction_reason',
  ];

  @override
  List<Widget> inputs() => [
    if (reviewIssue != null) Text(reviewIssue!),
    if (!_create)
      Text(
        '${_account!['name']} · ${_kinds[_kind]}',
        style: Theme.of(context).textTheme.titleMedium,
      ),
    if (_activate)
      Text(
        widget.action == 'archive'
            ? 'Остаток должен быть нулевым. Все операции сохранятся в журнале.'
            : 'Счёт снова будет доступен для операций.',
      ),
    if (_setup) ...[
      if (_create)
        choice<String>(
          'Вид счёта',
          _kind,
          _kinds,
          (v) => setState(() {
            if (v != 'bank') _detachRequisites();
            _kind = v!;
          }),
        ),
      if (_kind == 'bank') ...[
        const Text(_rublesOnly),
        if (_create && _requisitesId == null)
          _BankRequisites(api, _chooseRequisites),
        if (_requisitesId != null) ...[
          Text('Банк · ${value('bank_name')}'),
          Text('Номер счёта · ${value('bank_account')}'),
          TextButton(
            onPressed: () => setState(_detachRequisites),
            child: const JournalLabel(
              Icons.edit_outlined,
              'Изменить реквизиты',
            ),
          ),
        ],
      ],
      KeyedSubtree(
        key: ValueKey(_requisitesId),
        child: field('name', 'Название', limit: 150),
      ),
      for (final k in _detailKeys)
        if (k == 'due_date') ...[
          dateField('due_date', _details[k]!, future: true, optional: true),
          if (value(k).isNotEmpty)
            TextButton(
              onPressed: () => setState(() => fields[k] = ''),
              child: const Text('Убрать срок'),
            ),
        ] else if (k != 'restriction_reason' &&
            !(_requisitesId != null &&
                (k == 'bank_name' || k == 'bank_account')))
          field(
            k,
            _details[k]!,
            optional: true,
            hint: k == 'cash_register'
                ? 'Необязательно. Название или заводской номер аппарата.'
                : null,
            limit: switch (k) {
              'cash_register' => 120,
              'bank_account' => 64,
              'bank_name' => 200,
              'purpose' => 500,
              _ => 300,
            },
          ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        leading: const JournalIcon(Icons.people_outline_rounded),
        title: Text(_kind == 'cash' ? 'Назначить кассиров' : 'Ответственные'),
        subtitle: Text(_assignees(_staff, _assigneeIds.toList())),
        children: [
          if (_kind == 'cash')
            const JournalNote(
              'Отметьте сотрудников, которые работают с этой кассой. Для пересчёта им также нужны права кассира.',
            ),
          if (_staff.isEmpty) const Text('Нет действующих сотрудников'),
          for (final id in {..._staff.keys, ..._assigneeIds})
            CheckboxListTile(
              value: _assigneeIds.contains(id),
              title: Text(_staffMember(_staff, id)),
              subtitle: _staff.containsKey(id)
                  ? null
                  : const Text('Недоступен. Снимите назначение.'),
              onChanged: (v) => setState(
                () =>
                    v == true ? _assigneeIds.add(id) : _assigneeIds.remove(id),
              ),
            ),
        ],
      ),
    ],
    if (_create)
      JournalNote(_nextStep(_kind), icon: Icons.arrow_forward_rounded),
    if (_withAmount) ...[
      if (_acceptCount) ...[
        Text(
          'Пересчёт на ${_day(value('opening_date'))} · ${formatMoney(cents('opening'))}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const Text('Сумму и дату можно изменить только при новом пересчёте.'),
      ] else ...[
        dateField('opening_date', 'Начало учёта'),
        money(
          'opening',
          _count ? 'Пересчитано, ₽' : 'На начало учёта, ₽',
          allowZero: true,
        ),
      ],
      field(
        'opening_document',
        _count ? 'Документ пересчёта' : 'Документ о начале учёта',
        limit: 1000,
      ),
      Text(
        _count
            ? 'Пересчёт не изменит остаток. После него бухгалтер должен подтвердить сумму и дату.'
            : 'Стартовую сумму нельзя изменить после подтверждения. Не включайте сюда повторно учтённые поступления.',
      ),
    ],
    if (_restriction) ...[
      money('restricted', 'Ограничено, ₽', allowZero: true),
      field(
        'restriction_reason',
        'Основание ограничения',
        optional: true,
        limit: 1000,
        hint:
            'Укажите при ненулевом ограничении. Отдельные резервы сюда не включайте.',
      ),
    ],
    if (!_create && !_withAmount)
      field('reason', 'Причина изменения', limit: 1000),
  ];

  @override
  _Intent prepare() {
    final restricted = _restriction ? cents('restricted') : 0;
    if (restricted > 0 && value('restriction_reason').isEmpty) {
      throw const FormatException('Укажите основание ограничения');
    }
    if (_opening &&
        restricted >
            cents('opening') + (_account?['balance_cents'] as int? ?? 0)) {
      throw const FormatException('Ограничение превышает остаток');
    }
    final path = _create
        ? '/journal/accounts'
        : '/journal/accounts/${_account!['id']}';
    return _Intent(
      _withAmount ? '$path/${widget.action}' : path,
      {
        if (!_create) 'version': _account!['version'],
        if (_activate) 'active': widget.action == 'restore',
        if (_setup) ...{
          if (_create) 'kind': _kind,
          if (_create && _kind == 'bank' && _requisitesId != null)
            'bank_requisites_id': _requisitesId,
          'name': value('name'),
          'assignee_ids': _assigneeIds.toList(),
          'details': {
            if (_kind == 'bank') 'currency': 'RUB',
            for (final k in _detailKeys)
              if (k != 'cash_register' ||
                  value(k).isNotEmpty ||
                  _account?['details']?[k] != null)
                k: value(k),
          },
        },
        if (_restriction) 'restricted_cents': restricted,
        if (_withAmount) ...{
          'opening_date': value('opening_date'),
          'opening_cents': cents('opening'),
          'opening_document': value('opening_document'),
          if (_opening) 'restriction_reason': value('restriction_reason'),
        },
        if (!_create && !_withAmount) 'reason': value('reason'),
      },
      [
        '${_kinds[_kind]} · ${value('name')}',
        if (_kind == 'bank') _rublesOnly,
        if (_setup) ...[
          'Ответственные · ${_assignees(_staff, _assigneeIds.toList())}',
          for (final key in _detailKeys)
            if (value(key).isNotEmpty && key != 'restriction_reason')
              '${_details[key]} · ${value(key)}',
        ],
        if (_create) _nextStep(_kind),
        if (_withAmount) ...[
          if (_count) 'Требуется подтверждение другим сотрудником',
          'На начало учёта ${_day(value('opening_date'))} · ${formatMoney(cents('opening'))}',
          value('opening_document'),
        ],
        if (_restriction) 'Ограничено · ${formatMoney(restricted)}',
        if (restricted > 0) value('restriction_reason'),
        if (!_create && !_withAmount) value('reason'),
      ],
      patch: !_create && !_withAmount,
    );
  }
}

class PeriodsScreen extends ConsumerStatefulWidget {
  const PeriodsScreen({super.key});
  @override
  ConsumerState<PeriodsScreen> createState() => _PeriodsState();
}

class _PeriodsState extends _DirectoryState<PeriodsScreen> {
  @override
  String get title => 'Периоды';
  @override
  String get path => '/journal/periods';
  @override
  String get empty => 'Закрытых периодов пока нет';
  @override
  Widget guide(PermissionSnapshot access) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: JournalNote(
      access.hasPermission('finance.close')
          ? 'Сначала сверьте операции. После закрытия добавить запись за эти даты можно только при повторном открытии.'
          : 'Откройте период, чтобы увидеть итог по каждому счёту и основание закрытия.',
      icon: Icons.event_available_rounded,
    ),
  );
  @override
  Widget? action(PermissionSnapshot access) =>
      access.hasPermission('finance.close')
      ? FilledButton.icon(
          icon: const Icon(Icons.lock_outline),
          label: const Text('Закрыть период'),
          onPressed: () => open<int>(const _PeriodEdit()),
        )
      : null;
  @override
  Widget row(_Row data, _Records all, PermissionSnapshot access) {
    final active = data['active'] as bool;
    final details = data['details'];
    final later =
        all
            .where(
              (p) =>
                  p['active'] == true &&
                  (p['through'] as String).compareTo(data['through']) > 0,
            )
            .toList()
          ..sort((a, b) => (a['through'] as String).compareTo(b['through']));
    final control = details['control'] as _Row?;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        leading: JournalIcon(
          active ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
        ),
        key: PageStorageKey('period-${data['id']}'),
        title: Text('${_day(details['from'])} — ${_day(data['through'])}'),
        subtitle: Text(
          '${active ? 'Закрыт' : 'Открыт повторно'} · Итог № ${data['id']}\n'
          '${formatMoney(details['total_cents'])}',
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        childrenPadding: const EdgeInsets.all(16),
        children: [
          Text(
            'Закрыл · ${_staffMember(staff, data['actor_id'])} · ${_stamp(data['created_at'])}',
          ),
          Text('Основание · ${details['reason']}'),
          if (control != null) ...[
            const Divider(),
            Text('Проверено · ${_stamp(control['checked_at'])}'),
            ..._periodScope(control),
            for (final shift in _rows(control['reviewed_shifts'])) ...[
              Text(
                'Смена № ${shift['shift_id']} · решение принял ${_staffMember(staff, shift['reviewer_id'])}',
              ),
              if (access.hasPermission('finance.read') ||
                  access.hasPermission('finance.reconcile'))
                TextButton(
                  onPressed: () => _visit<void>(
                    () => Navigator.of(context).pushNamed<void>(
                      '/finance/shifts',
                      arguments: shift['shift_id'],
                    ),
                  ),
                  child: const JournalLabel(
                    Icons.point_of_sale_rounded,
                    'Открыть смену',
                  ),
                ),
            ],
            for (final move in _rows(control['carryovers'])) ...[
              const Divider(),
              Text(_movement(move)),
              Text(
                'Контроль до ${_day(move['due_date'])} · ${_staffMember(staff, move['responsible_id'])}',
              ),
              Text('Основание переноса · ${move['reason']}'),
            ],
          ],
          if (!active && details['reopened_by'] != null) ...[
            Text(
              'Открыл · ${_staffMember(staff, details['reopened_by'])} · ${_stamp(details['reopened_at'])}',
            ),
            Text('Причина · ${details['reopen_reason']}'),
            if (details['reopened_from_id'] != null &&
                details['reopened_from_id'] != data['id'])
              Text('Из-за исправления итога № ${details['reopened_from_id']}'),
            if (details['reopened_from_id'] == data['id'] &&
                (details['dependent_period_ids'] as List).isNotEmpty)
              Text(
                'Вместе с итогами № ${details['dependent_period_ids'].join(', ')}',
              ),
          ],
          const Divider(),
          const Text('Обороты включают собственные переводы.'),
          for (final account in _rows(details['accounts'])) ...[
            const Divider(),
            Text(
              account['name'],
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (account['balance_private'] == true)
              const Text(
                'Обороты счёта скрыты для защиты данных об оплате труда.',
              )
            else ...[
              Text('На начало · ${formatMoney(account['opening_cents'])}'),
              Text('Поступило · ${formatMoney(account['in_cents'])}'),
              Text('Выбыло · ${formatMoney(account['out_cents'])}'),
              Text('На конец · ${formatMoney(account['balance_cents'])}'),
            ],
            if (access.hasPermission('finance.read'))
              TextButton(
                onPressed: () => open<void>(
                  JournalScreen(
                    accountId: account['id'],
                    filters: {
                      'from_date': details['from'],
                      'to_date': data['through'],
                    },
                  ),
                ),
                child: const JournalLabel(
                  Icons.receipt_long_outlined,
                  'Посмотреть операции',
                ),
              ),
          ],
          if (active && access.hasPermission('finance.reopen'))
            OutlinedButton(
              onPressed: () => open<int>(_PeriodEdit(data, later)),
              child: JournalLabel(
                Icons.lock_open_rounded,
                later.isEmpty
                    ? 'Открыть повторно'
                    : 'Открыть с зависимыми периодами',
              ),
            ),
        ],
      ),
    );
  }
}

String _transferKey(_Row row) =>
    row['kind'] == 'payroll' ? 'payroll' : row['transfer_id'].toString();

String _transferTitle(_Row row) => row['kind'] == 'payroll'
    ? 'Оплата труда в пути'
    : 'Перевод № ${row['transfer_id']}';

String _movement(_Row row) => row['kind'] == 'payroll'
    ? _transferTitle(row)
    : '${_transferTitle(row)} · ${formatMoney(row['amount_cents'])} от ${_day(row['occurred_on'])}';

List<Widget> _periodScope(_Row data) => [
  Text('Местное время · ${data['timezone']}'),
  Text(
    'Счетов · ${data['account_count']}, касс · ${data['cash_count']}, смен · ${data['shift_count']}',
  ),
  if (data['previous_period_id'] != null)
    Text('Предыдущий итог № ${data['previous_period_id']}'),
  if ((data['replaces_ids'] as List).isNotEmpty)
    Text('Пересчёт итогов № ${data['replaces_ids'].join(', ')}'),
  for (final bank in _rows(data['bank']))
    Text(
      'Счёт № ${bank['account_id']} · сверено дней ${bank['matched']} из ${bank['required']}\n'
      '${_day(bank['from'])} — ${_day(bank['through'])}\n'
      '${bank['last_checked_at'] == null ? 'Полной сверки ещё не было' : 'Последняя сверка · ${_stamp(bank['last_checked_at'])}'}',
    ),
];

class _PeriodEdit extends ConsumerStatefulWidget {
  final _Row? period;
  final _Records dependents;
  const _PeriodEdit([this.period, this.dependents = const []]);
  @override
  ConsumerState<_PeriodEdit> createState() => _PeriodEditState();
}

class _PeriodEditState extends _EditState<_PeriodEdit> {
  _Row? _preview;
  Map<int, String> _staff = {};
  final _owners = <String, int>{};
  bool _agreed = false;
  String? _checkError;
  bool _checking = false;
  int _read = 0;

  bool get _reopen => widget.period != null;
  _Records get _transfers => _rows(_preview?['transfers'] ?? const []);
  bool get _ready =>
      !_checking &&
      _preview?['ready'] == true &&
      _preview?['through'] == value('through') &&
      _preview?['revision'] is String;
  @override
  bool get _allowed =>
      !financeIsOffline(api) &&
      (_reopen ? widget.dependents.isEmpty || _agreed : _ready);
  @override
  String get title => _reopen ? 'Открыть период повторно' : 'Закрыть период';
  @override
  bool permitted(PermissionSnapshot access) =>
      access.hasPermission(_reopen ? 'finance.reopen' : 'finance.close');
  @override
  String? get reviewIssue {
    if (financeIsOffline(api)) {
      return 'Для подтверждения подключитесь к серверу.';
    }
    if (!_reopen &&
        (!_ready || _pending?.data['revision'] != _preview?['revision'])) {
      return 'Условия закрытия изменились. Нажмите «Изменить» и проверьте период ещё раз.';
    }
    if (!_reopen &&
        _rows(
          _pending?.data['carryovers'] ?? const [],
        ).any((item) => !_staff.containsKey(item['responsible_id']))) {
      return 'Ответственный больше не доступен. Нажмите «Изменить» и выберите сотрудника.';
    }
    return null;
  }

  @override
  Future<void> load() async {
    final response = await api.get('/context');
    if (!sessionActive) return;
    today = DateTime.parse(response['today']);
    fields['through'] = widget.period?['through'] ?? _iso(today);
    if (!_reopen) await _check();
  }

  @override
  Future<void> refreshLive() async {
    if (!_reopen) await _check();
  }

  Future<void> _check([String? date]) async {
    if (!sessionActive) return;
    final id = ++_read;
    setState(() {
      if (date != null) {
        fields['through'] = date;
        _error = null;
        _preview = null;
      }
      _checking = true;
      _checkError = null;
    });
    final through = value('through');
    try {
      if (financeIsOffline(api)) {
        _preview = null;
        return;
      }
      final data =
          await api.getFresh(
                '/journal/periods/preview',
                query: {'through': through},
              )
              as _Row;
      if (!sessionActive || id != _read) return;
      if (through != data['through']) throw const FormatException();
      final staff = _rows(data['transfers']).isEmpty
          ? <int, String>{}
          : _names(_rows(await api.getFresh('/staff')));
      if (!sessionActive || id != _read) return;
      _preview = data;
      _staff = staff;
      _owners.removeWhere((_, owner) => !_staff.containsKey(owner));
    } catch (error) {
      if (!sessionActive || id != _read) return;
      final status = error is DioException ? error.response?.statusCode : null;
      _revoked = status == 401 || status == 403;
      _preview = null;
      _checkError = financeError(error);
    } finally {
      if (mounted && id == _read) setState(() => _checking = false);
    }
  }

  @override
  Future<void> _submit({bool checkOnly = false}) async {
    await super._submit(checkOnly: checkOnly);
    // Keep an uncertain request intact for /results. A definite refusal
    // requires a new preview and a new confirmation, preserving typed fields.
    if (!sessionActive ||
        _busy ||
        _stored ||
        _unknown ||
        _reopen ||
        checkOnly ||
        _error == null ||
        _pending == null) {
      return;
    }
    setState(() => _pending = null);
    await _check();
  }

  Future<void> _pickDay() async {
    final selected = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: today,
      initialDate: DateTime.parse(value('through')),
      currentDate: today,
    );
    if (sessionActive && selected != null) await _check(_iso(selected));
  }

  Widget _problem(_Row item) {
    final has = ref.read(permissionStateProvider).hasPermission;
    final read = has('finance.read');
    final shift =
        read ||
        has('finance.cashier') ||
        has('finance.correct') ||
        has('finance.reconcile');
    final (label, argument) = switch (item['target']) {
      'bank' when read || has('finance.reconcile') => (
        'Сверить с банком',
        item['resource_id'],
      ),
      'shifts' when shift => ('Проверить смену', item['resource_id']),
      'payment' when shift => ('Проверить оплату', item['resource_id']),
      'accounts' when read || has('finance.manage') => ('Кассы и счета', null),
      'journal' when read => ('Открыть журнал', item['account_id']),
      'payroll'
          when const [
            'payroll.read',
            'payroll.pay',
            'payroll.manage',
          ].any(has) =>
        ('Проверить ведомости', null),
      _ => (null, null),
    };
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text(
              item['message'],
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (item['day'] != null || item['account_id'] != null)
              Text(
                [
                  if (item['day'] != null) _day(item['day']),
                  if (item['account_id'] != null)
                    'Счёт № ${item['account_id']}',
                ].join(' · '),
              ),
            if (item['difference_cents'] is int &&
                item['difference_cents'] != 0)
              Text('Разница · ${formatMoney(item['difference_cents'])}'),
            if (item['prior_period_id'] != null) ...[
              Text(
                'Поздний документ относится к итогу № ${item['prior_period_id']}. Согласуйте исправление или повторное открытие.',
              ),
              if (has('finance.reopen'))
                OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const JournalLabel(
                    Icons.history_rounded,
                    'Вернуться к итогам',
                  ),
                ),
            ],
            if (item['code'] == 'repair_order')
              OutlinedButton(
                onPressed: () => _check(item['day']),
                child: const JournalLabel(
                  Icons.event_repeat_rounded,
                  'Перейти к пересчёту',
                ),
              ),
            if (label != null)
              OutlinedButton(
                onPressed: () async {
                  await Navigator.of(context).pushNamed(
                    '/finance/${item['target']}',
                    arguments: argument,
                  );
                  if (sessionActive) await _check();
                },
                child: JournalLabel(Icons.arrow_forward_rounded, label),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _transfer(_Row move) {
    final id = _transferKey(move);
    final end = DateTime.parse(value('through'));
    return [
      JournalHeading(
        Icons.swap_horiz_rounded,
        _movement(move),
        hint: id == 'payroll'
            ? 'Одно решение по организации. Не указывайте сотрудников и суммы выплат в основании.'
            : 'На дату закрытия деньги были в пути. Кто проверит поступление и когда?',
      ),
      field('carry_$id', 'Причина переноса', limit: 1000),
      KeyedSubtree(
        key: ValueKey('owner_$id'),
        child: choice<int>('Ответственный', _owners[id], _staff, (owner) {
          if (owner != null) setState(() => _owners[id] = owner);
        }),
      ),
      dateField(
        'due_$id',
        'Срок контроля',
        first: DateTime(end.year, end.month, end.day + 1),
        future: true,
        optional: true,
      ),
    ];
  }

  @override
  List<Widget> inputs() {
    final data = _preview;
    return [
      if (financeIsOffline(api))
        const JournalNote(
          'Чтобы проверить и подтвердить период, подключитесь к серверу.',
          warning: true,
        ),
      if (_reopen) ...[
        Text(
          'Период по ${_day(value('through'))}. Текущий итог № ${widget.period!['id']} сохранится в истории.',
        ),
        if (widget.dependents.isNotEmpty) ...[
          const JournalNote(
            'Откроются и следующие периоды. После исправления закройте их заново по очереди, начиная с самого раннего.',
            warning: true,
          ),
          for (final period in widget.dependents)
            Text('По ${_day(period['through'])} · итог № ${period['id']}'),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _agreed,
            onChanged: (v) => setState(() => _agreed = v == true),
            title: const Text(
              'Согласовано открытие всех перечисленных периодов',
            ),
          ),
        ],
      ] else ...[
        OutlinedButton(
          onPressed: _pickDay,
          child: JournalLabel(
            Icons.calendar_today_outlined,
            'Закрыть по ${_day(value('through'))} включительно',
          ),
        ),
        if (_checking) const LinearProgressIndicator(),
        if (_checkError != null) JournalNote(_checkError!, warning: true),
        if (data != null) ...[
          if (data['from'] != null) ...[
            JournalHeading(
              Icons.fact_check_outlined,
              '${_day(data['from'])} — ${_day(data['through'])}',
              hint: data['total_cents'] == null
                  ? null
                  : 'На конец · ${formatMoney(data['total_cents'])}',
            ),
            ..._periodScope(data),
          ],
          if (data['ready'] == false)
            const JournalNote(
              'Закрытие приостановлено. Устраните замечания и обновите проверку.',
              warning: true,
            )
          else if (!_checking && !financeIsOffline(api))
            JournalNote(
              _transfers.isEmpty
                  ? 'Проверка пройдена. После закрытия изменить период можно только через повторное открытие.'
                  : 'Укажите основание, ответственного и срок для каждого перевода в пути.',
            ),
          for (final issue in _rows(data['blockers'])) _problem(issue),
        ],
        OutlinedButton(
          onPressed: _checking || financeIsOffline(api) ? null : () => _check(),
          child: const JournalLabel(Icons.refresh_rounded, 'Обновить проверку'),
        ),
        for (final move in _transfers) ..._transfer(move),
      ],
      field(
        'reason',
        _reopen ? 'Причина и согласование' : 'Основание закрытия',
        limit: 1000,
      ),
    ];
  }

  @override
  _Intent prepare() {
    if (!_allowed) throw const FormatException('Проверьте условия закрытия.');
    final carryovers = <_Row>[];
    for (final move in _transfers) {
      final id = _transferKey(move);
      final due = value('due_$id');
      if (due.compareTo(value('through')) <= 0) {
        throw FormatException(
          '${_transferTitle(move)}. Укажите срок контроля после даты закрытия.',
        );
      }
      carryovers.add({
        if (id == 'payroll')
          'kind': 'payroll'
        else
          'transfer_id': move['transfer_id'],
        'responsible_id': _owners[id],
        'reason': value('carry_$id'),
        'due_date': due,
      });
    }
    return _Intent(
      _reopen
          ? '/journal/periods/${widget.period!['id']}/reopen'
          : '/journal/periods/close',
      {
        'reason': value('reason'),
        if (_reopen && widget.dependents.isNotEmpty)
          'dependent_period_ids': [for (final p in widget.dependents) p['id']],
        if (!_reopen) ...{
          'through': value('through'),
          'revision': _preview!['revision'],
          'carryovers': carryovers,
        },
      },
      [
        '$title · по ${_day(value('through'))} включительно',
        for (final period in widget.dependents)
          'Также откроется итог № ${period['id']} по ${_day(period['through'])}',
        if (_preview?['total_cents'] != null)
          'На конец · ${formatMoney(_preview!['total_cents'])}',
        for (final item in carryovers)
          '${_transferTitle(item)} · ${_staff[item['responsible_id']]} до ${_day(item['due_date'])} · ${item['reason']}',
        value('reason'),
      ],
    );
  }
}

const _maxProofLength = 5 * 1024 * 1024;
const _proofTypes = ['pdf', 'png', 'jpg', 'jpeg'];

final openingProofPickerProvider = Provider<Future<PlatformFile?> Function()>(
  (ref) => () async {
    final selection = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: _proofTypes,
      withReadStream: true,
    );
    return selection?.files.singleOrNull;
  },
);

Future<Uint8List> _proofBytes(PlatformFile file) async {
  const sizeError = FormatException('Размер файла должен быть не более 5 МБ');
  if (file.size > _maxProofLength) throw sizeError;
  final stream =
      file.readStream ??
      (file.bytes != null
          ? Stream<List<int>>.value(file.bytes!)
          : file.xFile.openRead());
  final buffer = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    if (chunk.length + buffer.length > _maxProofLength) throw sizeError;
    buffer.add(chunk);
  }
  if (buffer.isEmpty) throw const FormatException('Пустой файл');
  return buffer.takeBytes();
}

class _ProofUpload extends ConsumerStatefulWidget {
  final _Row account;
  const _ProofUpload(this.account);

  @override
  ConsumerState<_ProofUpload> createState() => _ProofUploadState();
}

class _ProofUploadState extends _EditState<_ProofUpload> {
  MultipartFile? _file;
  String? _name;
  @override
  String get title => 'Основание начального остатка';
  @override
  String get confirmLabel => 'Прикрепить копию';
  @override
  bool permitted(PermissionSnapshot access) =>
      access.hasPermission('finance.manage');
  @override
  Future<void> load() async {}

  Future<void> _select() async {
    if (_busy || !sessionActive) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await ref.read(openingProofPickerProvider)();
      if (!sessionActive || picked == null) return;
      final ext = picked.extension?.toLowerCase();
      if (!_proofTypes.contains(ext)) {
        throw const FormatException('Выберите PDF, PNG или JPEG');
      }
      final bytes = await _proofBytes(picked);
      if (!sessionActive) return;
      final type = ext == 'jpeg' ? 'jpg' : ext;
      _file = MultipartFile.fromBytes(
        bytes,
        filename: 'opening.$type',
        contentType: DioMediaType.parse(switch (type) {
          'pdf' => 'application/pdf',
          'png' => 'image/png',
          _ => 'image/jpeg',
        }),
      );
      _name = picked.name;
    } catch (error) {
      if (sessionActive) {
        _file = null;
        _name = null;
        _error = error is FormatException
            ? error.message
            : 'Не удалось прочитать файл';
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  List<Widget> inputs() => [
    Text(widget.account['name'], style: Theme.of(context).textTheme.titleLarge),
    const JournalNote(
      'Выберите одну копию. Поддерживаются PDF, PNG и JPEG до 5 МБ. После подтверждения её нельзя заменить.',
      icon: Icons.attach_file_rounded,
    ),
    if (_name != null)
      JournalHeading(
        Icons.description_outlined,
        _name!,
        hint: 'Перед подтверждением проверьте, что выбрали нужный документ.',
      ),
    OutlinedButton.icon(
      onPressed: _busy ? null : _select,
      icon: const Icon(Icons.attach_file),
      label: Text(_file == null ? 'Выбрать файл' : 'Выбрать другой файл'),
    ),
  ];

  @override
  _Intent prepare() {
    if (_file == null) throw const FormatException('Сначала выберите файл');
    final account = widget.account;
    return _Intent(
      '/journal/accounts/${account['id']}/proof',
      {'version': account['version']},
      [
        account['name'],
        if (account['opening_date'] != null)
          'На начало учёта · ${_day(account['opening_date'])} · ${formatMoney(account['opening_cents'])}'
        else
          'Начальный остаток ещё не подтверждён.',
        _name!,
        'Заменить копию после подтверждения нельзя.',
      ],
      attachment: _file,
    );
  }
}

/// Просмотр привязан к исходному сеансу. При переходе между организациями
/// Flutter удаляет из дерева и содержимое, и виджеты с растровыми страницами.
class _ProofView extends ConsumerWidget {
  final FinanceApi owner;
  final int id;
  final Map proof;
  final int version;
  const _ProofView(this.owner, this.id, this.proof, this.version);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(permissionStateProvider);
    if (!identical(owner, ref.watch(financeApiProvider)) ||
        version != access.version ||
        !access.hasPermission('finance.manage')) {
      return _sessionChanged;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Копия основания')),
      body: SafeArea(
        child: _protectedRead(owner, _ProofBody(owner, id, proof)),
      ),
    );
  }
}

class _ProofBody extends StatefulWidget {
  final FinanceApi api;
  final int id;
  final Map proof;
  const _ProofBody(this.api, this.id, this.proof);

  @override
  State<_ProofBody> createState() => _ProofBodyState();
}

class _ProofBodyState extends State<_ProofBody>
    with FinanceLiveState<_ProofBody>, _LiveRead<_ProofBody, Uint8List> {
  MemoryImage? _image;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  // The copy is immutable and every download is audited. Retry failures on
  // reconnect, but keep the loaded document and its current zoom in place.
  @override
  bool get _canRead =>
      mounted && _data == null && financeSyncFor(widget.api)?.denied != true;

  @override
  Future<Uint8List> _fetch() async {
    final bytes = await widget.api.bytes(
      '/journal/accounts/${widget.id}/proof',
    );
    if (!mounted ||
        bytes.isEmpty ||
        bytes.length > _maxProofLength ||
        sha256.convert(bytes).toString() != widget.proof['sha256']) {
      throw const FormatException();
    }
    return bytes;
  }

  @override
  void dispose() {
    _image?.evict();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, _refresh);
    final bytes = _data;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: FinanceSyncBar(api: widget.api)),
        if (_loadError != null)
          SliverToBoxAdapter(child: _failure(_loadError!, _refresh))
        else
          SliverFillRemaining(
            child: bytes == null
                ? const Center(child: CircularProgressIndicator())
                : _preview(bytes),
          ),
      ],
    );
  }

  Widget _preview(Uint8List bytes) {
    const failed = Center(child: Text('Не удалось показать копию документа'));
    if (widget.proof['type'] == 'pdf') {
      return PdfPreview(
        build: (_) async => bytes,
        useActions: false,
        allowPrinting: false,
        allowSharing: false,
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        onError: (_, _) => failed,
      );
    }
    _image ??= MemoryImage(bytes);
    return Center(
      child: InteractiveViewer(
        maxScale: 6,
        child: Image(
          image: _image!,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => failed,
        ),
      ),
    );
  }
}
