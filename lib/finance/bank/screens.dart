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
import '../finance_guide.dart';
import '../finance_sync.dart';
import '../finance_widgets.dart';

part 'live.dart';
part 'widgets.dart';
part 'statement.dart';
part 'coverage.dart';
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
  bool openIssuesOnly = false;
  late Future<dynamic> request = _fetch();
  final directory = ValueNotifier<_Directory?>(null);
  int generation = 0;
  bool keepData = false;

  int? get accountId => query['account_id'] as int?;

  Map<String, dynamic> get _params => {
    ...query,
    'offset': offset,
    'limit': widget.candidateId == null ? _pageSize : 1,
  };

  Future<dynamic> _fetch() async {
    final current = ++generation;
    final data = await session.api.get('/bank', query: _params);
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
      ),
      body: SafeArea(
        child: _BankPage(
          api: session.api,
          keys: [financeReadKey('/bank', query: _params)],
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
                    _BankSections(_tabs),
                    _accountPicker(data, accounts, account),
                    Expanded(
                      child: TabBarView(
                        controller: _tabs,
                        children: [
                          _operations(data, account),
                          _list(
                            versions,
                            'Здесь появятся версии реестра и изменения строк после импорта оплат 2BD9.',
                            (v) => _version(v, accounts),
                          ),
                          _issues(issues, data),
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

  Widget _accountPicker(_Json data, List<_Json> accounts, _Json? account) {
    final theme = Theme.of(context);
    final compact =
        MediaQuery.sizeOf(context).width < 420 &&
        MediaQuery.textScalerOf(context).scale(14) > 20;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        spacing: 10,
        children: [
          Expanded(
            child: _Choice<int>(
              'Расчётный счёт',
              {0: 'Все счета', for (final a in accounts) a['id']: a['name']},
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
          if (session.reconcile && accounts.any((a) => a['active'] == true))
            PopupMenuButton<bool>(
              tooltip: 'Добавить выписку',
              onSelected: (upload) => _statement(data, upload),
              borderRadius: BorderRadius.circular(14),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: false,
                  child: _Label(
                    Icons.edit_note_rounded,
                    'Ввести строку вручную',
                  ),
                ),
                PopupMenuItem(
                  value: true,
                  child: _Label(
                    Icons.upload_file_rounded,
                    'Загрузить выписку CSV',
                  ),
                ),
              ],
              child: Ink(
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withAlpha(23),
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: compact ? 6 : 13,
                ),
                child: IconTheme.merge(
                  data: IconThemeData(color: theme.colorScheme.primary),
                  child: DefaultTextStyle(
                    style: theme.textTheme.labelLarge!.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                    child: compact
                        ? const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.add_circle_outline_rounded, size: 19),
                              Text('Выписка'),
                            ],
                          )
                        : const _Label(
                            Icons.add_circle_outline_rounded,
                            'Выписка',
                          ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _list(List<_Json> rows, String hint, Widget Function(_Json) item) =>
      rows.isEmpty
      ? Center(child: SingleChildScrollView(child: _Notice(hint)))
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
        cacheExtent: 720,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: rows.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) return _tools(data, account, total);
          if (index == rows.length + 1) {
            return Column(
              children: [
                if (rows.isEmpty)
                  _Notice(
                    query.keys.any((key) => key != 'account_id')
                        ? 'По выбранным условиям операций нет. Сбросьте фильтры или измените период.'
                        : session.reconcile &&
                              _active(_rows(data['accounts'])).isNotEmpty
                        ? 'Операций пока нет. Нажмите «Выписка» и выберите ручной ввод или файл CSV.'
                        : 'Здесь появятся строки банка, реестров и оплат через кассира.',
                  ),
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
    final compact =
        MediaQuery.sizeOf(context).height < 900 ||
        MediaQuery.textScalerOf(context).scale(14) > 20;
    final only = account ?? (accounts.length == 1 ? accounts.single : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        FinanceGuide(
          topic: 'bank',
          title: 'Как сверить выписку',
          hint: 'Ищите платёж по номеру банка или ЛС.',
          steps: session.reconcile
              ? const [
                  'Выберите счёт. В меню «Выписка» можно ввести строку или загрузить CSV.',
                  'Откройте платёж и сравните номер, дату, сумму и контрагента с журналом.',
                  'Если движение уже есть, свяжите его со строкой. Перед новым проведением проверьте, как изменится остаток.',
                  'Разберите повторы в «Расхождениях». Затем сравните остатки в «Сверке дня».',
                ]
              : const [
                  'Выберите счёт и найдите платёж по номеру банка, лицевому счёту или контрагенту.',
                  'Если движение уже есть, проверьте его сумму и дату в журнале.',
                  'Откройте «Расхождения» и передайте номер спорной операции сотруднику с правом сверки.',
                ],
        ),
        if (accounts.isEmpty)
          const _Notice('Расчётные счета не заведены')
        else if (only != null && !compact)
          _balance(only)
        else if (only != null)
          ExpansionTile(
            key: ValueKey(only['id']),
            title: const Text('Остаток и сверка'),
            subtitle: only['coverage']?['complete'] == false
                ? const Text('Выписка неполная')
                : _rows(only['incoming_sync']?['gaps']).isNotEmpty
                ? const Text('Пропуски в поступлениях QR')
                : null,
            leading: const Icon(Icons.account_balance_wallet_outlined),
            tilePadding: EdgeInsets.zero,
            children: [_balance(only)],
          )
        else
          ExpansionTile(
            title: Text('Состояние счетов (${accounts.length})'),
            subtitle:
                accounts.any(
                  (a) =>
                      a['coverage']?['complete'] != true ||
                      _rows(a['incoming_sync']?['gaps']).isNotEmpty,
                )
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
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            spacing: 8,
            children: [
              Text(
                'Найдено $total',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              if (query['source'] == null && query['version_id'] == null)
                ActionChip(
                  avatar: const Icon(Icons.account_balance_outlined, size: 17),
                  label: const Text('Из выписки'),
                  onPressed: () => _quick('source', 'statement'),
                ),
              if (query['status'] == null)
                ActionChip(
                  avatar: const Icon(Icons.schedule_rounded, size: 17),
                  label: const Text('Ждут сверки'),
                  onPressed: () => _quick('status', 'pending'),
                ),
              for (final e in query.entries.where((e) => e.key != 'account_id'))
                InputChip(
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Text(switch (e.key) {
                      'source' => _sources[e.value]!,
                      'status' => _statuses[e.value]!,
                      'date_from' => 'С ${_date(e.value)}',
                      'date_to' => 'По ${_date(e.value)}',
                      'version_id' => 'Реестр № ${e.value}',
                      _ => '${e.value}',
                    }, overflow: TextOverflow.ellipsis),
                  ),
                  onDeleted: () => _apply({...query}..remove(e.key)),
                ),
              if (query.isNotEmpty)
                TextButton(
                  onPressed: () => _apply({}),
                  child: const _Label(Icons.restart_alt_rounded, 'Сбросить'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  void _find() => _quick();

  void _quick([String? key, String? value]) {
    final q = _search.text.trim();
    _apply(
      {...query}
        ..remove('q')
        ..addAll({if (q.isNotEmpty) 'q': q, ?key: value}),
    );
  }

  Widget _balance(_Json a) => _Section(a['name'], [
    if (a['opening_date'] == null)
      const Text('Остаток не задан')
    else if (a['balance_cents'] != null)
      _Fact('По журналу', formatMoney(a['balance_cents'])),
    if (a['opening_date'] != null && a['available_cents'] is int)
      _Fact('Доступно к расходованию', formatMoney(a['available_cents'])),
    if (a['coverage'] is _Json)
      _Coverage(a, (start) {
        setState(() => day = start);
        _tabs.animateTo(3);
        if (accountId != a['id']) {
          _apply({...query, 'account_id': a['id']}..remove('version_id'));
        }
      })
    else ...[
      if (a['reconciled_on'] != null)
        Text('Последняя сверка за ${_date(a['reconciled_on'])}'),
      const _Label(Icons.schedule_rounded, 'Неполные данные банка'),
    ],
    if (session.canOpenAccounts &&
        a['active'] == true &&
        (a['coverage']?['complete'] == false ||
            _rows(a['incoming_sync']?['gaps']).isNotEmpty))
      TextButton(
        onPressed: () async {
          await Navigator.of(context).pushNamed('/finance/accounts');
          if (mounted) await _refresh();
        },
        child: const _Label(Icons.group_outlined, 'Счета и ответственные'),
      ),
    if (a['active'] != true) const Text('Счёт в архиве'),
  ], icon: Icons.account_balance_wallet_outlined);

  void _byVersion(int id) {
    _tabs.animateTo(0);
    _apply({'version_id': id});
  }

  Widget _version(_Json v, List<_Json> accounts) {
    final changes = v['details'] as _Json;
    final period = v['period'].toString();
    return _Section(
      '${period.length == 10 ? _date(period) : period} · версия ${v['version']} · № ${v['id']}',
      [
        Text('${v['filename']} · ${_date(v['created_at'])}'),
        if (v['actor_id'] != null)
          Text('Загрузил сотрудник № ${v['actor_id']}'),
        Text(_accountName(accounts, v['account_id'])),
        _Fact('Строк ${v['row_count']}', formatMoney(v['total_cents'])),
        _Fact('Добавлено строк', '${changes['added']}'),
        _Fact('Исчезло строк', '${changes['removed']}'),
        _Fact('Без изменений', '${changes['unchanged']}'),
        if ((changes['removed'] ?? 0) > 0)
          const _Cue(
            'Сравните с предыдущей версией. Пропавшие строки проверьте в «Расхождениях».',
            warning: true,
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonal(
              onPressed: () => _byVersion(v['id']),
              child: const _Label(Icons.table_rows_outlined, 'Строки реестра'),
            ),
            if (v['previous_id'] != null)
              TextButton(
                onPressed: () => _byVersion(v['previous_id']),
                child: const _Label(Icons.history_rounded, 'Предыдущая версия'),
              ),
          ],
        ),
      ],
      icon: Icons.history_rounded,
    );
  }

  Widget _issues(List<_Json> issues, _Json data) {
    final open = issues.where((i) => i['status'] == 'open').toList();
    final filtered = openIssuesOnly ? open : issues;
    if (issues.isEmpty) {
      return const Center(
        child: SingleChildScrollView(
          child: _Notice('Нет зарегистрированных расхождений'),
        ),
      );
    }
    return ListView.builder(
      key: ValueKey(openIssuesOnly),
      itemCount: filtered.length + 1,
      itemBuilder: (_, index) {
        if (index != 0) return _issue(filtered[index - 1], data);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Text(
                open.isEmpty
                    ? 'Все расхождения закрыты'
                    : 'Открыто · ${open.length}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (openIssuesOnly || open.length != issues.length)
                OutlinedButton(
                  onPressed: () =>
                      setState(() => openIssuesOnly = !openIssuesOnly),
                  child: _Label(
                    openIssuesOnly
                        ? Icons.list_rounded
                        : Icons.filter_alt_outlined,
                    openIssuesOnly ? 'Показать все' : 'Только открытые',
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _issue(_Json issue, _Json data) {
    final open = issue['status'] == 'open';
    final reserve = issue['kind'] == 'unallocated';
    final (title, next) = switch (issue['kind']) {
      'duplicate' => (
        'Возможный повтор',
        session.reconcile && issue['candidate_id'] != null
            ? 'Сравните номер банка, контрагента и сумму. Подтверждённый повтор исключите с пояснением в карточке операции.'
            : 'Сверьте номер банка, контрагента и сумму с журналом.',
      ),
      'missing' || 'missing_row' => (
        'Строка пропала',
        'Сравните «Было» и «Стало». Проверьте, осталось ли движение в журнале.',
      ),
      'recipient_mismatch' => (
        'Проверьте получателя',
        'Сверьте реквизиты. Если деньги получила другая организация, исключите её долю в карточке операции.',
      ),
      'unallocated' => (
        'До выяснения',
        'Чтобы закрыть расхождение, распределите деньги или снимите резерв в карточке.',
      ),
      'balance' => (
        'Разница остатков',
        'Проверьте остатки и операции за эту дату в «Сверке дня».',
      ),
      'invalid_row' => (
        'Ошибка в строке',
        'Сравните строку с исходным документом банка.',
      ),
      _ => ('Расхождение', null),
    };
    return _Section(
      '$title № ${issue['id']}',
      [
        _Label(
          open ? Icons.schedule_rounded : Icons.check_circle_outline,
          open ? 'Требует проверки' : 'Закрыто',
        ),
        Text(issue['description']),
        if (open && next != null) _Cue(next, icon: Icons.manage_search_rounded),
        Text(
          '${_date(issue['created_at'])} · ${_accountName(_rows(data['accounts']), issue['account_id'])}',
        ),
        if (issue['actor_id'] != null) Text('Сотрудник № ${issue['actor_id']}'),
        if (_present(issue['reason'])) Text('Решение — ${issue['reason']}'),
        if (issue['resolved_by'] != null)
          Text('Закрыл сотрудник № ${issue['resolved_by']}'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (issue['candidate_id'] != null)
              TextButton(
                onPressed: () => _detail(data, issue['candidate_id']),
                child: _Label(
                  reserve
                      ? Icons.lock_outline_rounded
                      : Icons.receipt_long_outlined,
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
                      description:
                          '${issue['description']}\nЗакроется только расхождение. Строка операции и остаток по счёту не изменятся.',
                      save: (reason) => session.api.post(
                        '/bank/issues/${issue['id']}/resolve',
                        {'reason': reason},
                      ),
                    ),
                  );
                  if (mounted) await _refresh();
                },
                child: const _Label(
                  Icons.task_alt_rounded,
                  'Закрыть с пояснением',
                ),
              ),
          ],
        ),
      ],
      icon: open ? Icons.fact_check_outlined : Icons.task_alt_rounded,
      tint: open ? AppTheme.orange(context) : null,
    );
  }
}
