import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/permission_service.dart';
import '../../utils/app_theme.dart';
import '../../widgets/ios_ui.dart';
import '../destinations.dart';
import '../finance_api.dart';
import '../finance_sync.dart';

part 'live.dart';
part 'widgets.dart';
part 'statement.dart';
part 'detail.dart';
part 'confirmation.dart';
part 'holds.dart';
part 'split.dart';

const _sources = {'statement': 'Выписка', 'cashier': 'Кассир', 'xls': 'Реестр'};
const _statuses = {
  'pending': 'Ждёт сверки',
  'conflict': 'Расхождение',
  'matched': 'Сопоставлено',
  'ignored': 'Исключено',
};
const _pageSize = 50;

typedef _Session = ({
  FinanceApi api,
  bool read,
  bool accountRead,
  bool canOpenReceipt,
  bool canOpenAccounts,
  bool purchaseRead,
  bool payrollRead,
  bool reconcile,
  bool correct,
  bool post,
  bool export,
});

_Session _session(WidgetRef ref) {
  final rights = ref.watch(permissionStateProvider);
  final has = rights.hasPermission;
  return (
    api: ref.watch(financeApiProvider),
    read: has('finance.read'),
    accountRead: has('account.read'),
    canOpenReceipt: MoneyPage.shifts.allowed(rights),
    canOpenAccounts: MoneyPage.accounts.allowed(rights),
    purchaseRead: MoneyPage.purchases.allowed(rights),
    payrollRead: MoneyPage.payroll.allowed(rights),
    reconcile: has('finance.reconcile'),
    correct: has('finance.correct'),
    post: has('finance.post'),
    export: has('finance.export'),
  );
}

// Маршрут формы живёт дольше исходного экрана. Закрываем и его, если
// пользователь сменил организацию или у него отозвали право на действие.
Future<T?> _open<T>(BuildContext context, _Session session, Widget page) async {
  var revoked = false;
  final navigator = Navigator.of(context);
  late final MaterialPageRoute<T> route;
  route = MaterialPageRoute<T>(
    builder: (_) => Consumer(
      builder: (_, ref, _) {
        final same = _session(ref) == session;
        Widget close() {
          revoked = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (route.isActive && navigator.mounted) {
              navigator.removeRoute(route);
            }
          });
          return const SizedBox.shrink();
        }

        if (!same) return close();
        return _syncState(
          session.api,
          () => financeSyncFor(session.api)?.denied == true ? close() : page,
        );
      },
    ),
  );
  final result = await navigator.push(route);
  // Nested routes are removed together on logout. Let Flutter dispose the
  // former account's card before its editor can request a refresh.
  if (revoked) await WidgetsBinding.instance.endOfFrame;
  return result;
}

class BankScreen extends ConsumerWidget {
  const BankScreen({super.key, this.candidateId});
  final int? candidateId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = _session(ref);
    if (!session.read && !session.reconcile) {
      return Scaffold(
        appBar: AppBar(title: const Text('Банк и сверка')),
        body: const Center(child: Text('Нет доступа к банковским операциям')),
      );
    }
    return _syncState(session.api, () {
      if (financeSyncFor(session.api)?.denied == true) {
        return Scaffold(
          appBar: AppBar(title: const Text('Банк и сверка')),
          body: SafeArea(
            child: ListView(children: [FinanceSyncBar(api: session.api)]),
          ),
        );
      }
      return _BankHome(
        key: ValueKey((session, candidateId)),
        session: session,
        candidateId: candidateId,
      );
    });
  }
}

class _BankHome extends StatefulWidget {
  const _BankHome({super.key, required this.session, this.candidateId});
  final int? candidateId;
  final _Session session;
  @override
  State<_BankHome> createState() => _BankHomeState();
}

class _BankHomeState extends State<_BankHome>
    with SingleTickerProviderStateMixin, FinanceLiveState<_BankHome> {
  _Session get session => widget.session;
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
  }

  final _search = TextEditingController();
  final _scroll = ScrollController();
  _Json query = {};
  int? selected;
  String? day;
  int offset = 0;
  bool exporting = false;
  late Future<dynamic> request = _fetch();
  final directory = ValueNotifier<_Directory?>(null);
  int generation = 0;
  bool keepData = false;

  int? get accountId => query['account_id'] as int?;

  Future<dynamic> _fetch() async {
    final current = ++generation;
    final data = await session.api.get(
      '/bank',
      query: {
        ...query,
        'offset': offset,
        'limit': widget.candidateId == null ? _pageSize : 1,
      },
    );
    if (mounted && current == generation) {
      directory.value = (
        accounts: _rows(data['accounts']),
        today: data['today'] as String,
      );
    }
    return data;
  }

  Future<void> _refresh() {
    final prior = request;
    return _afterRequest(prior, () => mounted && identical(request, prior), () {
      _reload();
      return request;
    });
  }

  @override
  void dispose() {
    directory.dispose();
    _tabs.dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _reload() => setState(() {
    keepData = true;
    request = _fetch();
  });

  void _apply(_Json filters, {int start = 0}) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      query = filters;
      if (_search.text != (filters['q'] ?? '')) {
        _search.text = filters['q'] ?? '';
      }
      selected = null;
      offset = start;
      keepData = false;
      request = _fetch();
    });
  }

  Future<void> _export() async {
    if (_unavailable(session.api)) return;
    setState(() => exporting = true);
    try {
      final bytes = await session.api.bytes('/bank/export.xlsx', query: query);
      if (!mounted || _unavailable(session.api)) return;
      await FilePicker.saveFile(
        bytes: bytes,
        fileName: 'Банк_${DateTime.now().microsecondsSinceEpoch}.xlsx',
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );
    } catch (e) {
      if (mounted) _message(context, financeError(e));
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  Future<void> _statement(_Json data, bool upload) async {
    final message = await _open<_Imported>(
      context,
      session,
      _Statement(
        session: session,
        accounts: _rows(data['accounts']),
        today: data['today'],
        accountId: accountId,
        upload: upload,
      ),
    );
    if (!mounted) return;
    if (message == null) {
      await _refresh();
    } else {
      _message(context, message.message);
      _tabs.animateTo(0);
      _apply({'account_id': message.accountId, 'source': 'statement'});
    }
  }

  Future<void> _detail(_Json data, int id) async {
    await _openDetail(context, session, id, directory, accountId: accountId);
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(session.api, _refresh);
    return Scaffold(
      appBar: AppBar(
        title: widget.candidateId == null
            ? const Text('Банк и сверка')
            : Text('Операция № ${widget.candidateId}'),
        actions: [
          if (session.export && widget.candidateId == null)
            IconButton(
              tooltip: 'Выгрузить отобранные операции в Excel',
              onPressed: exporting || _unavailable(session.api)
                  ? null
                  : _export,
              icon: const Icon(Icons.file_download_outlined),
            ),
          IconButton(
            onPressed: _reload,
            tooltip: 'Обновить',
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: widget.candidateId != null
            ? null
            : TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: const [
                  Tab(text: 'Операции'),
                  Tab(text: 'Версии реестров'),
                  Tab(text: 'Расхождения'),
                  Tab(text: 'Сверка дня'),
                ],
              ),
      ),
      body: SafeArea(
        child: _BankPage(
          api: session.api,
          child: _Result(
            keepData: keepData,
            future: request,
            reload: _reload,
            builder: (data) {
              final accounts = _rows(data['accounts']);
              if (widget.candidateId case final int id) {
                return _Detail(
                  key: ValueKey(id),
                  directory: directory,
                  session: session,
                  id: id,
                  accounts: accounts,
                  accountId: null,
                  today: data['today'],
                );
              }
              final account = accounts
                  .where((a) => a['id'] == accountId)
                  .firstOrNull;
              final versions = _rows(data['versions']);
              final issues = _rows(data['issues']);
              return Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: AppTheme.pageHorizontalPadding(
                    MediaQuery.sizeOf(context).width,
                  ),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: _Choice<int>(
                              'Расчётный счёт',
                              {
                                0: 'Все счета',
                                for (final a in accounts) a['id']: a['name'],
                              },
                              account?['id'] ?? 0,
                              (id) {
                                _apply(
                                  {...query}
                                    ..remove('version_id')
                                    ..remove('account_id')
                                    ..addAll({if (id != 0) 'account_id': id}),
                                );
                              },
                              key: ValueKey(accountId),
                            ),
                          ),
                          if (session.reconcile &&
                              accounts.any((a) => a['active'] == true))
                            PopupMenuButton<bool>(
                              tooltip: 'Добавить выписку',
                              onSelected: (upload) => _statement(data, upload),
                              icon: const Icon(Icons.add_circle_outline),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: false,
                                  child: Text('Ввести строку вручную'),
                                ),
                                PopupMenuItem(
                                  value: true,
                                  child: Text('Загрузить выписку CSV'),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: _tabs,
                        children: [
                          _operations(data, account),
                          _list(
                            versions,
                            'Реестров пока нет. После импорта оплат 2BD9 здесь появятся версии и изменения.',
                            (v) => _version(v, accounts),
                          ),
                          _list(
                            issues,
                            'Нет зарегистрированных расхождений',
                            (i) => _issue(i, data),
                          ),
                          _DayCheck(
                            key: ValueKey((
                              account?['id'],
                              day ?? data['today'],
                            )),
                            day: day ?? data['today'],
                            onDay: (s) => setState(() => day = s),
                            session: session,
                            account: account,
                            today: data['today'],
                            onSaved: _reload,
                            openCandidate: (id) => _detail(data, id),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _list(List<_Json> rows, String hint, Widget Function(_Json) item) =>
      rows.isEmpty
      ? Center(child: _Notice(hint))
      : ListView.builder(
          itemCount: rows.length,
          itemBuilder: (_, index) => item(rows[index]),
        );

  Widget _operations(_Json data, _Json? account) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 940;
      final rows = _rows(data['rows']);
      final total = data['total'] as int;
      final list = ListView.builder(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: rows.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) return _tools(data, account, total);
          if (index == rows.length + 1) {
            return Column(
              children: [
                if (rows.isEmpty)
                  const _Notice('По выбранным условиям операций нет'),
                Wrap(
                  spacing: 16,
                  children: [
                    if (offset > 0)
                      OutlinedButton(
                        onPressed: () =>
                            _apply(query, start: offset - _pageSize),
                        child: const Text('Назад'),
                      ),
                    if (offset + rows.length < total)
                      FilledButton(
                        onPressed: () =>
                            _apply(query, start: offset + _pageSize),
                        child: const Text('Далее'),
                      ),
                  ],
                ),
              ],
            );
          }
          final row = rows[index - 1];
          return _RowCard(
            row,
            accounts: _rows(data['accounts']),
            selected: wide && row['id'] == selected,
            onTap: () {
              if (wide) {
                setState(() => selected = row['id']);
              } else {
                _detail(data, row['id']);
              }
            },
          );
        },
      );
      if (!wide) return list;
      return Row(
        children: [
          Expanded(flex: 5, child: list),
          const VerticalDivider(width: 28),
          Expanded(
            flex: 6,
            child: selected == null
                ? const Center(child: _Notice('Выберите операцию для сверки'))
                : _Detail(
                    key: ValueKey(selected),
                    directory: directory,
                    session: session,
                    id: selected!,
                    accounts: _rows(data['accounts']),
                    accountId: accountId,
                    today: data['today'],
                    onChanged: _reload,
                  ),
          ),
        ],
      );
    },
  );

  Widget _tools(_Json data, _Json? account, int total) {
    final accounts = _rows(data['accounts']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (account != null)
          _balance(account)
        else if (accounts.isEmpty)
          const _Notice('Расчётные счета не заведены')
        else if (accounts.length == 1)
          _balance(accounts.single)
        else
          ExpansionTile(
            title: Text('Состояние счетов (${accounts.length})'),
            subtitle: accounts.any((a) => a['reconciled_on'] == null)
                ? const Text('Неполные данные банка')
                : null,
            tilePadding: EdgeInsets.zero,
            children: [for (final a in accounts) _balance(a)],
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _search,
                maxLength: 150,
                decoration: InputDecoration(
                  labelText: 'Номер, контрагент, ЛС',
                  counterText: '',
                  prefixIcon: IconButton(
                    tooltip: 'Найти',
                    icon: const Icon(Icons.search),
                    onPressed: _find,
                  ),
                ),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _find(),
              ),
            ),
            IconButton(
              tooltip: 'Фильтры',
              icon: const Icon(Icons.tune),
              onPressed: () async {
                final next = await _open<_Json>(
                  context,
                  session,
                  _Filters(today: data['today'], initial: query),
                );
                if (!mounted) return;
                if (next != null) {
                  _apply(next);
                } else {
                  await _refresh();
                }
              },
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Найдено $total'),
            for (final e in query.entries.where((e) => e.key != 'account_id'))
              InputChip(
                label: Text(switch (e.key) {
                  'source' => _sources[e.value]!,
                  'status' => _statuses[e.value]!,
                  'date_from' => 'С ${_date(e.value)}',
                  'date_to' => 'По ${_date(e.value)}',
                  'version_id' => 'Реестр № ${e.value}',
                  _ => '${e.value}',
                }),
                onDeleted: () => _apply({...query}..remove(e.key)),
              ),
            if (query.isNotEmpty)
              TextButton(
                onPressed: () => _apply({}),
                child: const Text('Сбросить'),
              ),
          ],
        ),
      ],
    );
  }

  void _find() {
    final q = _search.text.trim();
    _apply(
      {...query}
        ..remove('q')
        ..addAll({if (q.isNotEmpty) 'q': q}),
    );
  }

  Widget _balance(_Json a) => _Section(a['name'], [
    if (a['opening_date'] == null)
      const Text('Остаток не задан')
    else if (a['balance_cents'] != null)
      _Fact('По журналу', formatMoney(a['balance_cents'])),
    if (a['opening_date'] != null && a['available_cents'] is int)
      _Fact('Доступно к расходованию', formatMoney(a['available_cents'])),
    if (a['reconciled_on'] != null)
      Text('Сверено по выписке за ${_date(a['reconciled_on'])}'),
    if (a['reconciled_on'] == null) const Text('Неполные данные банка'),
    if (a['active'] != true) const Text('Счёт в архиве'),
  ]);

  void _byVersion(int id) {
    _tabs.animateTo(0);
    _apply({'version_id': id});
  }

  Widget _version(_Json v, List<_Json> accounts) {
    final changes = v['details'] as _Json;
    return _Section('${v['period']} · версия ${v['version']} · № ${v['id']}', [
      Text('${v['filename']} · ${_date(v['created_at'])}'),
      if (v['actor_id'] != null) Text('Загрузил сотрудник № ${v['actor_id']}'),
      Text(_accountName(accounts, v['account_id'])),
      _Fact('Строк ${v['row_count']}', formatMoney(v['total_cents'])),
      Text(
        'Добавлено ${changes['added']} • исключено ${changes['removed']} • без изменений ${changes['unchanged']}',
      ),
      Wrap(
        spacing: 8,
        children: [
          FilledButton.tonal(
            onPressed: () => _byVersion(v['id']),
            child: const Text('Строки реестра'),
          ),
          if (v['previous_id'] != null)
            TextButton(
              onPressed: () => _byVersion(v['previous_id']),
              child: const Text('Предыдущая версия'),
            ),
        ],
      ),
    ]);
  }

  Widget _issue(_Json issue, _Json data) {
    final open = issue['status'] == 'open';
    final reserve = issue['kind'] == 'unallocated';
    return _Section(
      '№ ${issue['id']} · ${open ? 'Требует проверки' : 'Закрыто'}',
      [
        if (reserve && open)
          const Text(
            'Поступление до выяснения. Чтобы закрыть расхождение, распределите деньги или снимите резерв в карточке.',
          ),
        Text(issue['description']),
        Text(
          '${_date(issue['created_at'])} · ${_accountName(_rows(data['accounts']), issue['account_id'])}',
        ),
        if (issue['actor_id'] != null) Text('Сотрудник № ${issue['actor_id']}'),
        if (_present(issue['reason'])) Text('Решение — ${issue['reason']}'),
        if (issue['resolved_by'] != null)
          Text('Закрыл сотрудник № ${issue['resolved_by']}'),
        Wrap(
          spacing: 8,
          children: [
            if (issue['candidate_id'] != null)
              TextButton(
                onPressed: () => _detail(data, issue['candidate_id']),
                child: Text(
                  reserve
                      ? 'Резерв по операции № ${issue['candidate_id']}'
                      : 'Операция № ${issue['candidate_id']}',
                ),
              ),
            if (issue['previous_id'] != null)
              TextButton(
                onPressed: () => _byVersion(issue['previous_id']),
                child: Text('Было · № ${issue['previous_id']}'),
              ),
            if (issue['version_id'] != null)
              TextButton(
                onPressed: () => _byVersion(issue['version_id']),
                child: Text('Стало · № ${issue['version_id']}'),
              ),
            if (open && !reserve && session.reconcile)
              FilledButton.tonal(
                onPressed: () async {
                  await _open<bool>(
                    context,
                    session,
                    _Reason(
                      title: 'Закрыть расхождение № ${issue['id']}',
                      description: issue['description'],
                      save: (reason) => session.api.post(
                        '/bank/issues/${issue['id']}/resolve',
                        {'reason': reason},
                      ),
                    ),
                  );
                  if (mounted) await _refresh();
                },
                child: const Text('Закрыть с пояснением'),
              ),
          ],
        ),
      ],
      tint: open ? AppTheme.orange(context) : null,
    );
  }
}
