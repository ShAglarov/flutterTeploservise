import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../database/offline_identity.dart';
import '../../services/permission_service.dart';
import '../../services/secure_storage_service.dart';
import '../../services/tenant_service.dart';
import '../finance_api.dart';
import '../finance_sync.dart';
import 'ui.dart';

part 'payment_draft.dart';
part 'payment_action.dart';
part 'payment_review.dart';
part 'payment_recovery.dart';

typedef _Json = Map<String, dynamic>;
typedef _Rows = List<_Json>;
typedef _Submit = void Function(String path, _Json body);

_Rows _rows(dynamic value) => (value as List).cast<_Json>();
String _date(String iso) => iso.split('-').reversed.join('.');
String _amountText(int cents) =>
    '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';
String _money(_Json row, String key) => formatMoney(row[key] as int);
String _timestamp(DateTime date) {
  final time = date.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(time.day)}.${two(time.month)}.${time.year} ${two(time.hour)}:${two(time.minute)}';
}

const _paymentsPath = '/payroll/payments';
const _accountsPath = '/payroll/payment-accounts';

bool _online(FinanceApi api, [Iterable<String> keys = const []]) {
  final sync = financeSyncFor(api);
  return sync == null ||
      (!sync.offline && !sync.denied && sync.snapshotFor(keys) == null);
}

const _networkRequired =
    'Для подтверждения нужен ответ сервера. Проверьте связь.';

Widget _access(FinanceApi api, Widget Function() build) {
  final sync = financeSyncFor(api);
  if (sync == null) return build();
  return ListenableBuilder(
    listenable: sync,
    builder: (context, _) => sync.denied
        ? Scaffold(
            appBar: AppBar(),
            body: _List(api: api, children: const []),
          )
        : build(),
  );
}

/// С договором открывается подготовка, с номером выплаты — её карточка.
class PayrollPaymentsScreen extends ConsumerWidget {
  const PayrollPaymentsScreen({
    super.key,
    this.userId,
    this.contractId,
    this.paymentId,
    this.entryId,
    this.readOnly = false,
  });

  final int? userId;
  final int? contractId;
  final int? paymentId;
  final bool readOnly;

  /// Номер операции журнала. Общее списание может объединять несколько выдач.
  final int? entryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(financeApiProvider);
    final has = ref.watch(permissionStateProvider).hasPermission;
    final prepare = has('payroll.manage') || has('payroll.pay');
    final organization = ref.watch(currentOrganizationProvider);
    final scope = readOnly || !(has('payroll.pay') || has('finance.cashier'))
        ? null
        : _receiptScope(ref.watch(offlineIdentityProvider), organization);
    if (!prepare && !has('payroll.read') && !has('finance.cashier')) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Доступ к выплатам закрыт')),
      );
    }
    return _Desk(
      key: ValueKey((
        api,
        userId,
        contractId,
        paymentId,
        entryId,
        readOnly,
        scope,
        prepare,
        has('payroll.pay'),
        has('finance.cashier'),
        has('payroll.read'),
        has('finance.read'),
        has('payroll.manage'),
      )),
      api: api,
      scope: this,
      receipts: scope == null
          ? null
          : _Receipts(scope, ref.watch(payrollStorageLockProvider), api),
      organization: organization,
      canPrepare: prepare && !readOnly,
      canPay: has('payroll.pay') && !readOnly,
      cashier: has('finance.cashier') && !readOnly,
      journal: has('finance.read'),
      register: has('payroll.read') || has('payroll.manage'),
      reconcile: has('finance.reconcile'),
    );
  }
}

class _Desk extends StatefulWidget {
  const _Desk({
    super.key,
    required this.api,
    required this.scope,
    required this.receipts,
    required this.organization,
    required this.canPrepare,
    required this.canPay,
    required this.cashier,
    required this.journal,
    required this.register,
    required this.reconcile,
  });
  final FinanceApi api;
  final PayrollPaymentsScreen scope;
  final _Receipts? receipts;
  final int? organization;
  final bool canPrepare, canPay, cashier, journal, reconcile;
  final bool register;

  // The server checks assignments. Cached rows must also respect the
  // current viewer's permissions and a read-only navigation context.
  bool allows(_Json row, String action) {
    if (scope.readOnly || !(row['actions'] as List).contains(action)) {
      return false;
    }
    final cash = row['kind'] == 'cash';
    return switch (action) {
      'paid' => canPay || cashier && cash,
      'absent' => cash && (canPay || cashier),
      'refund' => canPay,
      'cancelled' => canPrepare,
      'transit' || 'rejected' => canPay && row['kind'] == 'bank',
      _ => false,
    };
  }

  @override
  State<_Desk> createState() => _DeskState();
}

class _DeskState extends State<_Desk> with FinanceLiveState<_Desk> {
  var _historyLoader = GlobalKey<_LoadState<_Rows>>();
  bool _checkQueued = false;
  bool _foundByKey = false;
  bool _querying = false;
  bool _visible = true;

  // A live event can inform the operator but must never dismiss recovery or
  // consume the secure receipt. Only explicit online verification can do that.
  Future<void> _refreshPending() async {
    final command = _pending;
    if (command == null || _reported || _foundByKey) return;
    if (_querying || _unknown == null || !_visible || !_online(widget.api)) {
      _checkQueued = true;
      return;
    }
    _querying = true;
    _checkQueued = false;
    try {
      final rows = _rows(
        await widget.api.getFresh(
          _paymentsPath,
          query: {'request_key': command.body['request_key']},
        ),
      );
      if (!mounted ||
          command != _pending ||
          _unknown == null ||
          _reported ||
          !_online(widget.api)) {
        return;
      }
      if (rows.isNotEmpty) {
        setState(() {
          _foundByKey = true;
          _unknown =
              'Сервер нашёл запись. Проверьте результат по исходному номеру.';
          _notFound = false;
          _checkedAt = _timestamp(DateTime.now());
        });
      }
    } catch (error) {
      if (mounted &&
          error is DioException &&
          [401, 403].contains(error.response?.statusCode)) {
        setState(() => _denied = true);
      }
    } finally {
      _querying = false;
      if (mounted && _checkQueued && command == _pending) _refreshPending();
    }
  }

  late bool _draft =
      widget.canPrepare &&
      widget.scope.contractId != null &&
      widget.scope.paymentId == null &&
      widget.scope.entryId == null;
  bool _leaveDraft = true;
  _Json? _retry;
  _Json? _selected;
  String? _action;
  Set<int> _focus = {};
  int _revision = 0;
  bool _denied = false;

  // Восстановленная проверка не содержит ни пути отправки, ни тела платежа.
  ({String? path, _Json body, _Receipt? receipt})? _pending;
  String? _unknown;
  bool _notFound = false;
  bool _reported = false;
  String? _error;
  String? _checkedAt;

  void _history([_Rows? changed]) {
    setState(() {
      _leaveDraft = _draft = false;
      _pending = null;
      _unknown = _error = _checkedAt = null;
      _checkQueued = _notFound = _reported = _foundByKey = false;
      _selected = _retry = null;
      _action = null;
      _focus = {for (final row in changed ?? const <_Json>[]) row['id'] as int};
      _historyLoader = GlobalKey<_LoadState<_Rows>>();
      _revision++;
    });
  }

  void _compose([_Json? retry]) => setState(() {
    _leaveDraft = false;
    _retry = retry;
    _draft = true;
  });

  void _restore(_Receipt receipt) {
    // A prior receipt can appear during reserve. Adopt its original key even
    // if connectivity disappeared while secure storage was locked.
    _pending = (
      path: null,
      body: {
        'request_key': receipt.key,
        'version': receipt.version,
        'action': 'paid',
      },
      receipt: receipt,
    );
    _unknown = '';
    _send(check: true);
  }

  void _submit(String path, _Json body) async {
    if (_pending != null || !_online(widget.api)) return;
    FocusScope.of(context).unfocus();
    final data = {'request_key': const Uuid().v4(), ...body};
    final _Receipt? receipt = body['action'] == 'paid'
        ? (
            payment: _selected!['id'] as int,
            version: data['version'] as int,
            key: data['request_key'] as String,
          )
        : null;
    setState(() => _pending = (path: path, body: data, receipt: receipt));
    if (receipt != null) {
      try {
        final storage = widget.receipts;
        if (storage == null) throw const FormatException();
        final prior = await storage.reserve(receipt);
        if (!mounted) return;
        if (prior != null) {
          _restore(prior);
          return;
        }
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _pending = null;
          _error =
              'Не удалось защитить номер запроса на устройстве. Выплата не отправлена. Проверьте сеанс и защищённое хранилище.';
        });
        return;
      }
    }
    _send();
  }

  Future<void> _send({bool check = false, bool report = false}) async {
    if (_pending == null || ((check || report) && _unknown == null)) return;
    if (!_online(widget.api)) {
      setState(() {
        _unknown = _networkRequired;
        _checkedAt = _timestamp(DateTime.now());
      });
      return;
    }
    final command = _pending!;
    final storage = widget.receipts;
    if (!check && !report && command.path == null) return;
    final receipt = command.receipt;
    if (report && (!_notFound || command.body['action'] != 'paid')) return;
    setState(() {
      _unknown = _error = null;
      _notFound = _foundByKey = false;
    });
    try {
      if (report) {
        final response =
            await widget.api.post('$_paymentsPath/${receipt!.payment}/review', {
                  'request_key': command.body['request_key'],
                  'version': command.body['version'],
                })
                as _Json;
        if (!mounted) return;
        if (!_online(widget.api)) throw const FormatException();
        if (response['payment_id'] != receipt.payment ||
            !const {'recorded', 'open', 'closed'}.contains(response['state'])) {
          throw const FormatException();
        }
        await storage!.clear(receipt);
        if (!mounted) return;
        if (!_online(widget.api)) throw const FormatException();
        setState(() {
          _checkedAt = _timestamp(DateTime.parse(response['checked_at']));
          _reported = true;
          _unknown = switch (response['state']) {
            'recorded' =>
              'Запись найдена по исходному номеру. Проверьте ведомость.',
            'open' =>
              'Задача передана ответственному бухгалтеру. До завершения сверки выдача заблокирована.',
            'closed' => 'Бухгалтер уже завершил сверку. Проверьте ведомость.',
            _ => throw const FormatException(),
          };
        });
        return;
      }
      final result = check
          ? await widget.api.getFresh(
              _paymentsPath,
              query: {'request_key': command.body['request_key']},
            )
          : await widget.api.post(command.path!, command.body);
      if (!mounted) return;
      if (!_online(widget.api)) throw const FormatException();
      final rows = result is List ? _rows(result) : [result as _Json];
      if (receipt != null &&
          (!check || rows.isNotEmpty) &&
          (rows.length != 1 ||
              rows.single['id'] != receipt.payment ||
              rows.single['entry_id'] == null ||
              !const {'paid', 'returned'}.contains(rows.single['status']))) {
        throw const FormatException();
      }
      if (check && rows.isEmpty) {
        setState(() {
          _checkedAt = _timestamp(DateTime.now());
          _unknown =
              'Запись пока не найдена. Сверьте документы и исходный номер запроса.';
          _notFound = true;
        });
      } else {
        if (receipt != null) await storage!.clear(receipt);
        if (!mounted) return;
        if (!_online(widget.api)) throw const FormatException();
        _history(rows);
      }
    } catch (error) {
      if (!mounted) return;
      final status = error is DioException ? error.response?.statusCode : null;
      if (_online(widget.api) &&
          !check &&
          !report &&
          receipt != null &&
          const [400, 401, 403, 404, 409, 422, 429].contains(status)) {
        await storage!.clear(receipt);
        if (!mounted) return;
      }
      setState(() {
        if (status == 401 || status == 403) {
          _denied = true;
          _pending = null;
        } else if (_online(widget.api) &&
            !check &&
            !report &&
            [400, 404, 409, 422, 429].contains(status)) {
          _error = financeError(error);
          _pending = null;
        } else {
          _checkedAt = _timestamp(DateTime.now());
          _unknown = _online(widget.api)
              ? financeError(error)
              : _networkRequired;
        }
      });
    }
  }

  Widget _checking() {
    if (_unknown == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return _List(
      api: widget.api,
      children: [
        const PayrollHeading(
          Icons.sync_problem_rounded,
          'Не передавайте деньги повторно',
          large: true,
          hint:
              'Проверьте результат по исходному номеру. Сверьте его с документом о выдаче.',
        ),
        Text(_unknown!),
        if ((_pending?.receipt?.payment ?? _selected?['id']) case final int id)
          Text('Выплата № $id'),
        SelectableText('Код запроса ${_pending!.body['request_key']}'),
        Text('Последняя проверка · $_checkedAt по времени устройства'),
        if (!_reported)
          FilledButton(
            onPressed: _online(widget.api) ? () => _send(check: true) : null,
            child: const PayrollButtonLabel(
              Icons.find_in_page_outlined,
              'Проверить результат',
            ),
          ),
        if (_notFound && _pending!.body['action'] == 'paid')
          OutlinedButton(
            onPressed: _online(widget.api) ? () => _send(report: true) : null,
            child: const PayrollButtonLabel(
              Icons.manage_accounts_outlined,
              'Передать бухгалтеру на сверку',
            ),
          ),
        TextButton(
          onPressed: _history,
          child: const PayrollButtonLabel(
            Icons.receipt_long_outlined,
            'К списку для сверки',
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, _refreshPending);
    _visible = ModalRoute.isCurrentOf(context) != false;
    return _access(widget.api, _desk);
  }

  Widget _desk() {
    if (_checkQueued &&
        _visible &&
        _pending != null &&
        _unknown != null &&
        !_reported &&
        !_querying &&
        _online(widget.api)) {
      _checkQueued = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshPending();
      });
    }
    if (_denied) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Доступ к выплатам закрыт')),
      );
    }
    final history = !_draft && _selected == null;
    final canPop = _pending == null && (history || (_draft && _leaveDraft));
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _pending == null && !canPop) _history();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: canPop,
          leading: !canPop && _pending == null
              ? BackButton(onPressed: _history)
              : null,
          title: Text(
            history
                ? 'Выплаты и ведомости'
                : _draft
                ? 'Подготовка ведомости'
                : 'Выплата № ${_selected!['id']}',
          ),
          actions: [
            if (history && _pending == null)
              IconButton(
                onPressed: () => _historyLoader.currentState?.refresh(),
                icon: const Icon(Icons.refresh),
                tooltip: 'Проверить результат',
              ),
          ],
        ),
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              TickerMode(
                enabled: _pending == null,
                child: Offstage(
                  offstage: _pending != null,
                  child: Column(
                    children: [
                      if (history && _focus.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            _focus.length == 1
                                ? 'Выплата № ${_focus.single} сохранена'
                                : 'Сохранено строк · ${_focus.length}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      if (_error != null)
                        MaterialBanner(
                          content: Text(_error!),
                          actions: [
                            TextButton(
                              onPressed: () => setState(() => _error = null),
                              child: const Text('Исправить'),
                            ),
                            TextButton(
                              onPressed: _history,
                              child: const Text('Обновить'),
                            ),
                          ],
                        ),
                      Expanded(
                        child: history
                            ? _History(
                                key: ValueKey(_revision),
                                desk: widget,
                                loader: _historyLoader,
                                focus: _focus,
                                onDraft: _compose,
                                onRecovery: _restore,
                                onAction: (row, action) => setState(() {
                                  _selected = row;
                                  _action = action;
                                }),
                              )
                            : _draft
                            ? _Draft(
                                api: widget.api,
                                contractId:
                                    _retry?['contract_id'] ??
                                    widget.scope.contractId,
                                userId: widget.scope.userId,
                                retry: _retry,
                                submit: _submit,
                              )
                            : _Action(
                                desk: widget,
                                original: _selected!,
                                action: _action!,
                                submit: _submit,
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_pending != null) _checking(),
            ],
          ),
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({
    super.key,
    required this.api,
    required this.children,
    this.readKeys = const [],
  });
  final Iterable<String> readKeys;
  final FinanceApi api;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView.separated(
          cacheExtent: MediaQuery.sizeOf(context).height,
          padding: const EdgeInsets.all(16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          itemCount: children.length + 1,
          separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 0 : 12),
          itemBuilder: (_, i) => i == 0
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: FinanceSyncBar(api: api, keys: readKeys),
                )
              : children[i - 1],
        ),
      ),
    );
  }
}

class _Load<T> extends StatefulWidget {
  const _Load({
    super.key,
    required this.api,
    required this.load,
    required this.child,
    this.paused = false,
  });
  final FinanceApi api;
  final Future<T> Function() load;
  final Widget Function(T data) child;
  final bool paused;

  @override
  State<_Load<T>> createState() => _LoadState<T>();
}

/// Coalesce changes while loading, editing a dialog or awaiting a payment.
/// Keep the existing list subtree mounted during background reads.
class _LoadState<T> extends State<_Load<T>> with FinanceLiveState<_Load<T>> {
  T? _data;
  Object? _error;
  bool _busy = false, _queued = false, _visible = true;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    if (_busy ||
        !_visible ||
        widget.paused ||
        financeSyncFor(widget.api)?.denied == true) {
      _queued = true;
      return;
    }
    _busy = true;
    try {
      do {
        _queued = false;
        try {
          final data = await widget.load();
          if (!mounted) return;
          setState(() {
            _data = data;
            _error = null;
          });
        } catch (error) {
          if (!mounted) return;
          setState(() {
            if (_data == null ||
                error is DioException &&
                    [401, 403, 404].contains(error.response?.statusCode)) {
              _data = null;
              _error = error;
            }
          });
        }
      } while (_queued &&
          _visible &&
          !widget.paused &&
          financeSyncFor(widget.api)?.denied != true);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, refresh);
    _visible =
        ModalRoute.isCurrentOf(context) != false &&
        TickerMode.valuesOf(context).enabled;
    if (_queued && !_busy && !widget.paused && _visible) {
      _queued = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) refresh();
      });
    }
    if (_data != null) return widget.child(_data as T);
    if (_error != null) {
      return _List(
        api: widget.api,
        children: [
          Text(financeError(_error!)),
          OutlinedButton(onPressed: refresh, child: const Text('Повторить')),
        ],
      );
    }
    return const Center(child: CircularProgressIndicator());
  }
}

String _status(_Json row) => switch (row['status']) {
  'prepared' => 'Подготовлено',
  'paid' when (row['refunded_cents'] ?? 0) > 0 => 'Частично возвращено',
  'paid' => row['kind'] == 'cash' ? 'Выдано' : 'Исполнено банком',
  'transit' => 'В пути',
  'absent' => 'Не получено',
  'rejected' => 'Отклонено банком',
  'returned' => 'Возвращено',
  'cancelled' => 'Отменено',
  _ => 'Ожидает',
};

String _person(_Json row) =>
    '${row['name']} · сотрудник № ${row['user_id']}'
    '${row['number'] == null ? '' : '\nДоговор № ${row['number']}'}';

String _sourceName(_Json row) =>
    '${row['account_name']}'
    '${row['cashier_name'] == null ? '' : ' · кассир ${row['cashier_name']}'}';

class _History extends StatefulWidget {
  const _History({
    super.key,
    required this.desk,
    required this.focus,
    required this.onDraft,
    required this.loader,
    required this.onRecovery,
    required this.onAction,
  });
  final _Desk desk;
  final Set<int> focus;
  final GlobalKey<_LoadState<_Rows>> loader;
  final void Function([_Json?]) onDraft;
  final void Function(_Receipt receipt) onRecovery;
  final void Function(_Json row, String action) onAction;

  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  Map<int, _Receipt> _receipts = {};
  bool _storageUnavailable = false;
  String _search = '';
  bool _openOnly = false;
  final _sheets = <int>{};

  _Json get _query {
    final scope = widget.desk.scope;
    return {
      if (scope.entryId != null) 'entry_id': scope.entryId,
      if (scope.paymentId != null)
        'payment_id': widget.focus.length == 1
            ? widget.focus.single
            : scope.paymentId,
      if (scope.userId != null) 'user_id': scope.userId,
      if (scope.contractId != null) 'contract_id': scope.contractId,
    };
  }

  Future<_Rows> _load() async {
    final scope = widget.desk.scope;
    try {
      _receipts = await widget.desk.receipts?.load() ?? {};
      _storageUnavailable = false;
    } catch (_) {
      _storageUnavailable = true;
    }
    if (!mounted) return [];
    final rows = _rows(await widget.desk.api.get(_paymentsPath, query: _query));
    if (mounted &&
        rows.isEmpty &&
        scope.entryId != null &&
        scope.contractId == null &&
        scope.userId == null &&
        scope.paymentId == null &&
        widget.desk.register &&
        widget.desk.journal) {
      return _rows(
        await widget.desk.api.get(
          '/payroll/obligations/by-entry/${scope.entryId}',
        ),
      );
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) => _Load<_Rows>(
    key: widget.loader,
    api: widget.desk.api,
    load: _load,
    child: (rows) {
      final journal = widget.desk.scope.entryId != null;
      if (journal && rows.length == 1 && rows.single['kind'] == 'obligation') {
        final item = rows.single;
        final line = item['line'];
        return _List(
          api: widget.desk.api,
          children: [
            PayrollHeading(
              Icons.receipt_long_outlined,
              item['refund_of_id'] == null
                  ? 'Платёж по обязательству'
                  : 'Возврат по обязательству',
              hint:
                  'Договор № ${item['number']} · ${_date(item['month']).substring(3)} · версия ${item['revision']}',
            ),
            Text(item['basis']),
            Text('${line['label']} · ${line['recipient']}'),
            Text(
              'По ведомости ${_money(line, 'amount_cents')} · срок ${_date(line['due_on'])}',
            ),
            if (line['rate'] != null)
              Text('Ставка по документу · ${line['rate']}'),
            PayrollNote(
              'Факт ${_money(item, 'amount_cents')} · ${_date(item['occurred_on'])} · документ ${item['document']}',
            ),
          ],
        );
      }
      final single =
          widget.desk.scope.paymentId != null || journal && rows.length <= 1;
      final sheets = {
        for (final row in rows) row['sheet_id'] as int: row['account_name'],
      };
      final visible = rows.where((row) {
        if (_sheets.isNotEmpty && !_sheets.contains(row['sheet_id'])) {
          return false;
        }
        if (_openOnly && !['prepared', 'transit'].contains(row['status'])) {
          return false;
        }
        return [
          row['name'],
          row['number'],
          row['sheet_id'],
          row['id'],
          row['entry_id'],
          row['document'],
          row['period'],
          row['account_name'],
          _status(row),
        ].whereType<Object>().any(
          (v) => v.toString().toLowerCase().contains(_search),
        );
      }).toList();
      final groups = <int, _Rows>{};
      for (final row in visible) {
        (groups[row['account_id'] as int] ??= []).add(row);
      }
      final focused = visible.where((row) => widget.focus.contains(row['id']));
      return _List(
        api: widget.desk.api,
        readKeys: [financeReadKey(_paymentsPath, query: _query)],
        children: [
          if (!single && !journal)
            PayrollHeading(
              Icons.receipt_long_outlined,
              'Ведомости',
              hint: widget.desk.canPrepare
                  ? 'Подготовка резервирует сумму. Выдачу подтверждают отдельно по документу.'
                  : widget.desk.cashier
                  ? 'Откройте назначенную выплату. Подтверждайте выдачу только после передачи денег.'
                  : 'Откройте строку для просмотра статуса и документа.',
            ),
          if (_storageUnavailable)
            const PayrollNote(
              warning: true,
              'Не удалось проверить сохранённые номера выдач. Проверьте защищённое хранилище и обновите список.',
            ),
          if (widget.desk.canPrepare && !single && !journal)
            FilledButton.icon(
              onPressed: widget.onDraft,
              icon: const Icon(Icons.add),
              label: Text(
                widget.desk.scope.userId == null &&
                        widget.desk.scope.contractId == null
                    ? 'Новая ведомость'
                    : widget.desk.canPay
                    ? 'Выплатить'
                    : 'Подготовить выплату',
              ),
            ),
          if (!single && rows.isNotEmpty) ...[
            TextFormField(
              initialValue: _search,
              decoration: payrollField(
                'Получатель, статус, счёт или номер',
                icon: Icons.search,
              ),
              onChanged: (text) =>
                  setState(() => _search = text.toLowerCase().trim()),
            ),
            if (sheets.length > 1) ...[
              DropdownButton<int>(
                isExpanded: true,
                itemHeight: null,
                hint: Text(
                  _sheets.isEmpty ? 'Все ведомости' : 'Добавить ведомость',
                ),
                items: [
                  for (final entry in sheets.entries)
                    if (!_sheets.contains(entry.key))
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(
                          'Ведомость № ${entry.key} · ${entry.value}',
                        ),
                      ),
                ],
                onChanged: (v) => setState(() => _sheets.add(v!)),
              ),
              if (_sheets.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final id in _sheets)
                      InputChip(
                        label: Text('№ $id'),
                        onDeleted: () => setState(() => _sheets.remove(id)),
                      ),
                    TextButton(
                      onPressed: () => setState(_sheets.clear),
                      child: const Text('Все ведомости'),
                    ),
                  ],
                ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Только ожидающие и в пути'),
              value: _openOnly,
              onChanged: (v) => setState(() => _openOnly = v),
            ),
            if (visible.isNotEmpty) ...[
              Text(
                'По выбранным строкам · ${visible.length}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              _Totals(rows: visible),
              if (groups.length > 1)
                for (final group in groups.values)
                  _Totals(rows: group, account: group.first['account_name']),
            ],
          ],
          if (visible.isEmpty)
            Center(
              child: Text(single ? 'Выплата недоступна' : 'Выплат не найдено'),
            ),

          for (final row in [
            ...focused,
            ...visible.where((r) => !widget.focus.contains(r['id'])),
          ])
            _tile(
              row,
              single ||
                  (widget.focus.length == 1 &&
                      widget.focus.contains(row['id'])),
            ),
        ],
      );
    },
  );

  Widget _tile(_Json row, bool expand) {
    final receipt = _receipts[row['id']];
    final actions =
        widget.desk.scope.readOnly ||
            receipt != null ||
            (_storageUnavailable &&
                const {'prepared', 'transit'}.contains(row['status']))
        ? const <String>[]
        : (row['actions'] as List).cast<String>().where(
            (action) => widget.desk.allows(row, action),
          );
    final retry =
        receipt == null &&
        widget.desk.canPrepare &&
        widget.desk.scope.entryId == null &&
        row['contract_id'] != null &&
        ['rejected', 'absent'].contains(row['status']);
    return Card(
      key: ValueKey(row['id']),
      margin: EdgeInsets.zero,
      elevation: 0,
      child: ExpansionTile(
        initiallyExpanded: expand || receipt != null,
        title: Text(_person(row)),
        subtitle: Text(
          '№ ${row['id']} · ${_status(row)} · ${_money(row, 'amount_cents')}\n'
          '${_sourceName(row)} · ведомость № ${row['sheet_id']}',
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (receipt != null) ...[
            const PayrollNote(
              warning: true,
              'Сохранён номер прежнего запроса. Не передавайте деньги повторно.',
            ),
            SelectableText('Код запроса ${receipt.key}'),
            FilledButton(
              onPressed: _online(widget.desk.api)
                  ? () => widget.onRecovery(receipt)
                  : null,
              child: const PayrollButtonLabel(
                Icons.find_in_page_outlined,
                'Проверить выдачу по номеру',
              ),
            ),
          ],
          if (row['review'] == 'review')
            const PayrollNote(
              warning: true,
              'Выдача на сверке у бухгалтера. Не передавайте деньги повторно.',
            ),
          if (row['review'] == 'document')
            const PayrollNote(
              icon: Icons.receipt_long_outlined,
              'Деньги уже переданы. Оформите только запись по документу.',
            ),
          _Breakdown(row: row, links: widget.desk.journal),
          if (actions.contains('paid') && actions.contains('transit'))
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: PayrollNote(
                'Выберите выдачу одному получателю или списание всей ведомости по выписке.',
              ),
            ),
          for (final action in actions)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: action == 'paid'
                  ? FilledButton(
                      onPressed: () => widget.onAction(row, action),
                      child: PayrollButtonLabel(
                        _actionIcons[action]!,
                        row['review'] == 'document'
                            ? 'Оформить запись по документу'
                            : _titles[action]!,
                      ),
                    )
                  : OutlinedButton(
                      onPressed: () => widget.onAction(row, action),
                      child: PayrollButtonLabel(
                        _actionIcons[action]!,
                        _titles[action]!,
                      ),
                    ),
            ),
          if (retry)
            TextButton(
              onPressed: () => widget.onDraft(row),
              child: const PayrollButtonLabel(
                Icons.replay_rounded,
                'Проверить долг и подготовить повторно',
              ),
            ),
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.rows, this.account});
  final _Rows rows;
  final String? account;

  @override
  Widget build(BuildContext context) {
    int sum(String key, Iterable<_Json> items) =>
        items.fold(0, (total, row) => total + (row[key] as int));
    final prepared = sum('amount_cents', rows);
    final paid = sum('paid_cents', rows);
    final transit = sum(
      'amount_cents',
      rows.where((r) => r['status'] == 'transit'),
    );
    return PayrollNote(
      [
        ?account,
        'Подготовлено ${formatMoney(prepared)}',
        'Выплачено ${formatMoney(paid)}',
        'Не исполнено ${formatMoney(prepared - paid)}',
        if (transit > 0) 'Из них в пути ${formatMoney(transit)}',
      ].join(' · '),
    );
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown({
    required this.row,
    this.links = false,
    this.project = false,
  });
  final _Json row;
  final bool links;
  final bool project;

  Widget _entry(BuildContext context, int id) => links
      ? TextButton(
          onPressed: () => Navigator.of(
            context,
            rootNavigator: true,
          ).pushNamed('/finance/entry', arguments: id),
          child: Text('Операция № $id'),
        )
      : Text('Операция № $id');

  @override
  Widget build(BuildContext context) {
    final amount = row['amount_cents'] as int;
    final debt = row['debt_cents'] as int?;
    final advance = row['advance'] == true;
    final balance = row['balance_cents'] as int?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (advance)
          Text(
            row['period'] == null
                ? 'Предоплата'
                : 'Предоплата за ${_date(row['period'])}',
          ),
        if ((row['basis'] ?? '').isNotEmpty)
          Text('Основание · ${row['basis']}'),
        if ((row['reason'] ?? '').isNotEmpty)
          Text('Причина · ${row['reason']}'),
        if (debt != null) Text('Долг ${formatMoney(debt)}'),
        if (project) ...[
          Text(
            'К выдаче ${formatMoney(amount)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (debt != null && !advance)
            Text('Останется ${formatMoney(debt - amount)}'),
          if (balance != null &&
              row['status'] != 'transit' &&
              row['status'] != 'preview')
            Text(
              'Остаток источника до и после строки\n${formatMoney(balance)} → ${formatMoney(balance - amount)}',
            ),
        ],
        for (final item in _rows(row['allocations'] ?? []))
          Text(
            '${_date(item['period'])} · срок ${_date(item['due_on'])} · ${_money(item, 'amount_cents')}'
            '${(item['refunded_cents'] ?? 0) > 0 ? ' · возврат ${_money(item, 'refunded_cents')}' : ''}',
          ),
        if (row['transit_entry_id'] != null) ...[
          Text(
            'Списание по ведомости ${_date(row['transit_on'])} · ${row['transit_document']}',
          ),
          _entry(context, row['transit_entry_id']),
        ],
        if (row['occurred_on'] != null)
          Text('Дата факта ${_date(row['occurred_on'])}'),
        if (row['document'] != null) Text('Документ · ${row['document']}'),
        if (row['entry_id'] != null) _entry(context, row['entry_id']),
        if ((row['refunded_cents'] ?? 0) > 0)
          Text(
            'Возвращено ${_money(row, 'refunded_cents')} · Чистая выдача ${_money(row, 'paid_cents')}',
          ),
        for (final refund in _rows(row['refunds'] ?? [])) ...[
          Text(
            'Возврат ${_date(refund['occurred_on'])} · ${_money(refund, 'amount_cents')} · ${refund['document']}',
          ),
          if (refund['entry_id'] != null) _entry(context, refund['entry_id']),
        ],
      ],
    );
  }
}
