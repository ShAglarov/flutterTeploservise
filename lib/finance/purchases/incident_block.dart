import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/connectivity_provider.dart';
import '../../models/permission_key.dart';
import '../../providers/incident_providers.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../finance_api.dart';
import '../finance_sync.dart';
import 'control_recipient.dart';
import 'presentation.dart';
import 'screens.dart';

typedef _Order = Map<String, dynamic>;
typedef _Review = ({List<_Order> orders, bool blocked});

String _ordersKey(int id) =>
    financeReadKey('/purchases', query: {'incident_id': id});

bool _snapshot(FinanceApi api, int id) =>
    financeIsOffline(api) ||
    financeSyncFor(api)?.snapshotFor([_ordersKey(id)]) != null;

bool _denied(FinanceApi api) => financeSyncFor(api)?.denied ?? false;

// Ignore server time, unread badges and row order when checking a decision.
Map<int, Record> _decisions(_Review review) => {
  for (final p in review.orders)
    p['id'] as int: (
      p['version'],
      p['status'],
      p['title'],
      p['control_id'],
      p['control_name'],
      p['unresolved'],
      (p['actions'] as List?)?.join(','),
    ),
};

Future<_Review> _review(FinanceApi api, int incidentId) async {
  final data = await api.getFresh(
    '/purchases/incidents/$incidentId/completion',
  );
  return (
    orders: (data['orders'] as List).map((e) => _Order.from(e as Map)).toList(),
    blocked: data['blocked'] as bool,
  );
}

String _controller(_Order p) => [
  'На отдельном контроле',
  if (p['control_name'] != null) p['control_name'],
  '№ ${p['control_id']}',
].join(' · ');

bool _pending(_Order p) => p['unresolved'] == true && p['control_id'] == null;

bool _hasAccess(PermissionSnapshot rights) => const [
  'purchase.read',
  'purchase.create',
  'purchase.approve',
  'purchase.buy',
].any(rights.hasPermission);

Future<List<_Order>> _orders(FinanceApi api, int incidentId) async {
  final list = await api.get('/purchases', query: {'incident_id': incidentId});
  return (list as List).map((e) => _Order.from(e as Map)).toList();
}

bool _unavailable(Object? e) =>
    e is DioException && const [403, 404].contains(e.response?.statusCode);

/// Private data is deliberately not part of IncidentResponse, its print sheet
/// or the sync repository. A role or session change drops the entire subtree.
class IncidentPurchaseBlock extends ConsumerWidget {
  const IncidentPurchaseBlock({
    super.key,
    required this.incidentId,
    required this.closed,
    required this.refreshToken,
    this.onComplete,
  });

  final int incidentId;
  final bool closed;
  final int refreshToken;
  final VoidCallback? onComplete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(permissionStateProvider);
    final mode = ref.watch(currentOrganizationFunctionProvider);
    final request =
        !closed &&
        incidentId > 0 &&
        rights.hasPermission('incident.read') &&
        PermissionKey.effectiveAdvanceRights(
          rights.permissions,
          mode.apiValue,
        ).contains('advance.create');
    final advance = request
        ? Padding(
            padding: const EdgeInsets.only(top: 12),
            child: OutlinedButton.icon(
              onPressed: () =>
                  Navigator.of(context, rootNavigator: true).pushNamed(
                    '/finance/advances',
                    arguments: {
                      'incident_id': incidentId,
                      'section': 'purchases',
                    },
                  ),
              icon: const Icon(Icons.request_quote_outlined),
              label: const Text('Запросить деньги'),
            ),
          )
        : const SizedBox.shrink();
    if (!_hasAccess(rights) || !mode.hasUk) {
      return advance;
    }
    final api = ref.watch(financeApiProvider);
    final sync = financeSyncFor(api);
    final offline = ref.watch(isOfflineProvider);
    final canCreate = rights.hasPermission('purchase.create') && !closed;
    String? localUuid;
    if (incidentId < 0 &&
        sync != null &&
        canCreate &&
        rights.hasPermission('incident.read') &&
        !sync.denied) {
      final state = ref.watch(allIncidentsProvider);
      final incidents = state.asData?.value;
      final matches = incidents?.where((i) => i.id == incidentId);
      if (!state.isLoading && matches != null && matches.length == 1) {
        final uuid = matches.single.localUUID?.trim();
        if (uuid != null &&
            uuid.isNotEmpty &&
            incidents!.where((i) => i.localUUID?.trim() == uuid).length == 1) {
          localUuid = uuid;
        }
      }
    }
    if ((incidentId <= 0 && localUuid == null) || (offline && sync == null)) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Text(
          incidentId <= 0
              ? 'Закупки доступны после синхронизации инцидента.'
              : 'Для проверки закупок подключитесь к сети.',
        ),
      );
    }
    final card = _OrdersCard(
      key: ValueKey((api, incidentId, rights, localUuid)),
      offline: offline,
      refreshToken: refreshToken,
      api: api,
      incidentId: incidentId,
      closed: closed,
      canCreate: canCreate,
      onComplete: onComplete,
    );
    if (!request) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [card, advance],
    );
  }
}

class _OrdersCard extends StatefulWidget {
  const _OrdersCard({
    super.key,
    required this.api,
    required this.incidentId,
    required this.closed,
    required this.canCreate,
    required this.offline,
    required this.refreshToken,
    this.onComplete,
  });
  final FinanceApi api;
  final int incidentId;
  final bool closed;
  final bool canCreate;
  final bool offline;
  final int refreshToken;
  final VoidCallback? onComplete;

  @override
  State<_OrdersCard> createState() => _OrdersCardState();
}

class _OrdersCardState extends State<_OrdersCard>
    with FinanceLiveState<_OrdersCard> {
  List<_Order>? _rows;
  Object? _error;
  bool _loading = false;
  bool _again = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(_OrdersCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken ||
        oldWidget.closed != widget.closed ||
        oldWidget.offline != widget.offline) {
      _reload();
    }
  }

  Future<void> _reload() async {
    if (_loading) {
      _again = true;
      return;
    }
    _loading = true;
    try {
      do {
        _again = false;
        final api = widget.api;
        try {
          final rows = widget.incidentId < 0 || _denied(api)
              ? const <_Order>[]
              : await _orders(api, widget.incidentId);
          if (!mounted) return;
          setState(() {
            _rows = _denied(api) ? null : rows;
            _error = null;
          });
        } catch (error) {
          if (!mounted) return;
          setState(() {
            _rows = null;
            _error = error;
          });
        }
      } while (_again);
    } finally {
      _loading = false;
    }
  }

  Future<void> _open({int? purchaseId, bool create = false}) async {
    if (_denied(widget.api)) return;
    final incidentId = widget.incidentId;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => PurchasesScreen(
          incidentId: incidentId,
          purchaseId: purchaseId,
          create: create,
        ),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, _reload);
    final sync = financeSyncFor(widget.api);
    if (sync == null) return _card();
    return ListenableBuilder(listenable: sync, builder: (_, _) => _card());
  }

  Widget _card() {
    if (_denied(widget.api)) return FinanceSyncBar(api: widget.api);
    final snapshot = widget.offline || _snapshot(widget.api, widget.incidentId);
    if (_unavailable(_error) || (_rows == null && _error == null)) {
      return const SizedBox.shrink();
    }
    final rows = _rows ?? const <_Order>[];
    if (rows.isEmpty && !widget.canCreate && _error == null && !snapshot) {
      return const SizedBox.shrink();
    }
    final hasPurchase = rows.any((p) => p['status'] == 'purchased');
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PurchaseHeading(
                widget.closed ? 'Закупки в архиве инцидента' : 'Закупки',
                icon: Icons.shopping_bag_outlined,
                trailing: IconButton(
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Обновить закупки',
                ),
              ),
              FinanceSyncBar(
                api: widget.api,
                keys: [_ordersKey(widget.incidentId)],
              ),
              if (_error != null)
                PurchaseNote(financeError(_error!), warning: true),
              if (_error == null) ...[
                if (widget.incidentId < 0)
                  const Text(
                    'Черновик можно подготовить до синхронизации инцидента.',
                  )
                else if (rows.isEmpty && widget.canCreate) ...[
                  const Text('Для ремонта требуется оборудование?'),
                  Text(
                    'Добавьте смету к этому инциденту.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                for (final p in rows)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('№ ${p['id']} · ${p['title']}'),
                    subtitle: Text(_description(p)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(purchaseId: p['id'] as int),
                  ),
              ],
              if (widget.canCreate && (_error == null || snapshot)) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _open(create: true),
                  icon: const Icon(Icons.add),
                  label: const Text('Добавить закупку'),
                ),
              ],
              if (hasPurchase &&
                  !snapshot &&
                  !widget.closed &&
                  widget.onComplete != null) ...[
                const Divider(height: 24),
                const Text(
                  'Завершайте инцидент после монтажа и проверки результата.',
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: widget.onComplete,
                  child: PurchaseButtonLabel(
                    Icons.task_alt_rounded,
                    rows.any(_pending)
                        ? 'Проверить поручения'
                        : 'Завершить инцидент',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _description(_Order p) {
    final actual = p['actual_cents'] as int? ?? 0;
    final limit = p['limit_cents'] as int?;
    final date = (p['actual'] as Map?)?['occurred_on'] ?? p['occurred_on'];
    final day = DateTime.tryParse('$date');
    return [
      [
        p['status_label'],
        if (actual > 0) formatMoney(actual),
        if (day != null)
          '${day.day.toString().padLeft(2, '0')}.${day.month.toString().padLeft(2, '0')}.${day.year}',
      ].join(' · '),
      if (p['status'] == 'approved') ...[
        if (limit != null) 'Разрешено до ${formatMoney(limit)}',
        p['has_act'] == true ? 'Акт приложен' : 'Нужен акт',
      ],
      if (p['buyer_name'] != null) p['buyer_name'],
      if (p['account_name'] != null) p['account_name'],
      if (p['control_id'] != null) _controller(p),
      if (p['blocked'] != p['status_label'] &&
          p['status'] != 'purchased' &&
          p['blocked'] != null)
        p['blocked'],
    ].where((s) => s.toString().trim().isNotEmpty).join('\n');
  }
}

/// Prevent a visible archive from disappearing into the standard delete queue.
/// Offline and for users without purchase access the server remains authoritative.
Future<bool> canDeleteIncidentWithPurchases(
  BuildContext context,
  WidgetRef ref,
  int incidentId,
) async {
  if (incidentId <= 0 ||
      !_hasAccess(ref.read(permissionStateProvider)) ||
      !ref.read(currentOrganizationFunctionProvider).hasUk ||
      ref.read(isOfflineProvider)) {
    return true;
  }
  final api = ref.read(financeApiProvider);
  if (_denied(api)) return false;
  if (_snapshot(api, incidentId)) return true;
  final List<_Order> rows;
  try {
    rows = await _orders(api, incidentId);
  } catch (_) {
    return context.mounted && identical(api, ref.read(financeApiProvider));
  }
  if (!context.mounted || !identical(api, ref.read(financeApiProvider))) {
    return false;
  }
  if (rows.isEmpty) return true;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text(
        'Сохраните инцидент в архиве. С ним связаны документы закупок.',
      ),
    ),
  );
  return false;
}

Future<bool> _emergency(BuildContext context, String title) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      actionsOverflowButtonSpacing: 8,
      insetPadding: const EdgeInsets.all(16),
      title: Text(title),
      content: const Text(
        'Для обычного завершения проверьте все поручения при подключении к сети. '
        'При аварийном завершении деньги и резервы сохранятся. '
        'Когда сервер получит статус, он направит открытые вопросы в бухгалтерию.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Продолжить работы'),
        ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Завершить аварийно'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Manual completion only. No accounting command is ever queued with the
/// offline status update. The server independently flags unresolved work.
Future<bool> reviewIncidentPurchases(
  BuildContext context,
  WidgetRef ref,
  int incidentId,
) async {
  final rights = ref.read(permissionStateProvider);
  if (incidentId <= 0 ||
      !_hasAccess(rights) ||
      !ref.read(currentOrganizationFunctionProvider).hasUk) {
    return true;
  }
  final api = ref.read(financeApiProvider);
  bool current() =>
      context.mounted &&
      !_denied(api) &&
      ref.read(currentOrganizationFunctionProvider).hasUk &&
      identical(api, ref.read(financeApiProvider)) &&
      identical(rights, ref.read(permissionStateProvider));

  if (!current()) return false;
  if (ref.read(isOfflineProvider) || _snapshot(api, incidentId)) {
    return await _emergency(context, 'Нет связи для проверки закупок') &&
        current();
  }
  final _Review review;
  try {
    review = await _review(api, incidentId);
  } catch (e) {
    if (!context.mounted || !current()) return false;
    if (e is DioException && (e.response?.statusCode ?? 500) < 500) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(financeError(e))));
      return false;
    }
    return await _emergency(context, 'Не удалось проверить закупки') &&
        current();
  }
  if (!context.mounted || !current()) return false;
  if (ref.read(isOfflineProvider) || _snapshot(api, incidentId)) {
    return await _emergency(context, 'Нет связи для проверки закупок') &&
        current();
  }
  if (review.orders.isEmpty && !review.blocked) return true;
  final proceed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _Completion(
      api: api,
      incidentId: incidentId,
      review: review,
      rights: rights,
    ),
  );
  return proceed == true && current();
}

class _Completion extends ConsumerStatefulWidget {
  const _Completion({
    required this.api,
    required this.incidentId,
    required this.review,
    required this.rights,
  });
  final FinanceApi api;
  final int incidentId;
  final _Review review;
  final PermissionSnapshot rights;

  @override
  ConsumerState<_Completion> createState() => _CompletionState();
}

class _CompletionState extends ConsumerState<_Completion>
    with FinanceLiveState<_Completion> {
  late _Review _state = widget.review;
  final _summary = TextEditingController();
  String? _error;
  bool _sending = false;
  bool _refreshing = false;
  bool _refreshAfterSend = false;
  bool _needsRefresh = false;
  bool _lostAccess = false;
  int? _selected;
  int? _controlId;
  String? _action;
  final _reason = TextEditingController();

  @override
  void dispose() {
    _summary.dispose();
    _reason.dispose();
    super.dispose();
  }

  bool get _blocked =>
      _needsRefresh || _state.blocked || _state.orders.any(_pending);

  static const _actions = {
    'control': 'Передать на контроль',
    'cancel': 'Отменить заявку',
    'revoke': 'Отозвать поручение',
  };

  bool get _offline =>
      ref.read(isOfflineProvider) || _snapshot(widget.api, widget.incidentId);
  bool get _current =>
      mounted &&
      !_lostAccess &&
      !_denied(widget.api) &&
      identical(ref.read(financeApiProvider), widget.api) &&
      identical(ref.read(permissionStateProvider), widget.rights) &&
      ref.read(currentOrganizationFunctionProvider).hasUk;

  void _failure(Object error) {
    setState(() {
      _lostAccess = _unavailable(error);
      _error = financeError(error);
      _needsRefresh = true;
    });
  }

  Future<void> _liveUpdate() async {
    if (!_current || _offline) {
      if (mounted) setState(() => _needsRefresh = true);
      return;
    }
    if (_sending) {
      _refreshAfterSend = true;
      return;
    }
    setState(() => _refreshing = true);
    try {
      await _refresh(live: true);
    } catch (error) {
      if (mounted) _failure(error);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_sending || _refreshing || !_current || _offline) return;
    setState(() {
      _error = null;
      _sending = true;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) _failure(error);
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        if (_refreshAfterSend && ModalRoute.of(context)?.isCurrent == true) {
          _refreshAfterSend = false;
          await _liveUpdate();
        }
      }
    }
  }

  Future<void> _refresh({bool live = false, bool applied = false}) async {
    _refreshAfterSend = false;
    final next = await _review(widget.api, widget.incidentId);
    if (!mounted) return;
    if (!_current || _offline) {
      setState(() => _needsRefresh = true);
      return;
    }
    if (!live && next.orders.isEmpty && !next.blocked) {
      Navigator.pop(context, false);
      return;
    }
    final changed =
        _state.blocked != next.blocked ||
        !mapEquals(_decisions(_state), _decisions(next));
    if (live && !changed) return;
    final keepDecision =
        !applied &&
        next.orders.any(
          (p) =>
              p['id'] == _selected &&
              _pending(p) &&
              (p['actions'] as List).contains(_action),
        );
    setState(() {
      _state = next;
      _needsRefresh = live;
      _error = live ? 'Закупки изменились. Проверьте поручения заново.' : null;
      if (!keepDecision) {
        _selected = null;
        _controlId = null;
        _action = null;
      }
      if (applied) _reason.clear();
    });
  }

  Future<void> _save([_Order? order]) async {
    if (_needsRefresh || _refreshing || (order == null && _blocked)) return;
    if (order == null && _summary.text.trim().isEmpty) {
      setState(() => _error = 'Укажите итог работ');
      return;
    }
    if (order != null && _reason.text.trim().isEmpty) {
      setState(() => _error = 'Укажите причину решения');
      return;
    }
    if (order != null && _action == 'control' && _controlId == null) {
      setState(() => _error = 'Выберите ответственного за контроль');
      return;
    }
    await _run(() async {
      if (order == null) {
        await widget.api.post(
          '/purchases/incidents/${widget.incidentId}/completion',
          {
            'summary': _summary.text.trim(),
            'versions': {
              for (final p in _state.orders) '${p['id']}': p['version'],
            },
          },
        );
        if (!_current || _offline) {
          if (mounted) setState(() => _needsRefresh = true);
          return;
        }
        if (mounted) Navigator.pop(context, true);
      } else {
        await widget.api.post('/purchases/${order['id']}/$_action', {
          'version': order['version'],
          'reason': _reason.text.trim(),
          if (_action == 'control') 'control_id': _controlId,
        });
        if (!_current || _offline) {
          if (mounted) setState(() => _needsRefresh = true);
          return;
        }
        await _refresh(applied: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, _liveUpdate);
    if (_lostAccess ||
        !identical(widget.api, ref.watch(financeApiProvider)) ||
        !identical(widget.rights, ref.watch(permissionStateProvider)) ||
        !ref.watch(currentOrganizationFunctionProvider).hasUk) {
      final route = ModalRoute.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && route?.isActive == true) {
          Navigator.of(context).removeRoute(route!);
        }
      });
      return const SizedBox.shrink();
    }

    final offline = ref.watch(isOfflineProvider);
    final sync = financeSyncFor(widget.api);
    if (sync == null) return _content(offline);
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) => sync.denied
          ? AlertDialog(
              scrollable: true,
              content: FinanceSyncBar(
                api: widget.api,
                keys: [_ordersKey(widget.incidentId)],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Закрыть'),
                ),
              ],
            )
          : _content(offline || _snapshot(widget.api, widget.incidentId)),
    );
  }

  Widget _content(bool offline) {
    return PopScope(
      canPop: !_sending,
      child: AlertDialog(
        scrollable: true,
        actionsOverflowButtonSpacing: 8,
        insetPadding: const EdgeInsets.all(16),
        title: Text('Завершение инцидента № ${widget.incidentId}'),
        content: SizedBox(
          width: 440,
          child: Column(
            spacing: 8,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (offline)
                const Text(
                  'Нет связи. Подключитесь к сети, чтобы проверить поручения.',
                ),
              if (_state.blocked)
                const Text(
                  'Есть нерешённые вопросы вне вашего доступа. Обратитесь к ответственному сотруднику.',
                ),
              if (!_state.blocked && !offline && _state.orders.any(_pending))
                const PurchaseNote(
                  'Выберите решение для каждого открытого поручения. Итог работ можно заполнить ниже.',
                  icon: Icons.checklist_rounded,
                ),
              for (final p in _state.orders) ...[
                Text(
                  'Закупка № ${p['id']} · ${p['title']}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  p['control_id'] != null ? _controller(p) : p['status_label'],
                ),
                if (_pending(p))
                  KeyedSubtree(
                    key: ValueKey(p['id']),
                    child: _decision(
                      p,
                      offline || _needsRefresh || _refreshing,
                    ),
                  ),
                const Divider(),
              ],
              if (_state.orders.isNotEmpty)
                TextField(
                  controller: _summary,
                  minLines: 2,
                  maxLines: 6,
                  maxLength: 1000,
                  enabled: !_sending,
                  decoration: const InputDecoration(
                    labelText: 'Итог работ',
                    helperText:
                        'Сохранится в истории закупок. В ответ жильцу не попадёт.',
                    helperMaxLines: 8,
                  ),
                ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (!offline && (_needsRefresh || _state.blocked))
                TextButton(
                  onPressed: _sending || _refreshing
                      ? null
                      : () => _run(() => _refresh()),
                  child: const Text('Проверить заново'),
                ),
              if (_sending) const LinearProgressIndicator(),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _sending ? null : () => Navigator.pop(context, false),
            child: const Text('Продолжить работы'),
          ),
          if (_blocked || offline)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: _sending
                  ? null
                  : () async {
                      final ok = await _emergency(
                        context,
                        'Аварийное завершение инцидента',
                      );
                      if (!mounted) return;
                      if (ok && _current) Navigator.pop(context, true);
                    },
              child: const Text('Аварийное завершение'),
            )
          else
            FilledButton(
              onPressed: _sending || _refreshing ? null : () => _save(),
              child: const Text('Завершить инцидент'),
            ),
        ],
      ),
    );
  }

  Widget _decision(_Order p, bool offline) {
    final choices = _actions.keys.where(
      (key) => (p['actions'] as List).contains(key),
    );
    if (choices.isEmpty) {
      return const Text(
        'Для передачи на контроль обратитесь к ответственному.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        for (final key in choices)
          OutlinedButton(
            onPressed:
                _sending || offline || (_selected == p['id'] && _action == key)
                ? null
                : () => setState(() {
                    _selected = p['id'];
                    _action = key;
                    _controlId = null;
                    _reason.clear();
                    _error = null;
                  }),
            child: PurchaseButtonLabel(
              _selected == p['id'] && _action == key
                  ? Icons.check_circle_outline
                  : key == 'control'
                  ? Icons.person_outline
                  : Icons.block_outlined,
              _actions[key]!,
            ),
          ),
        if (_selected == p['id']) ...[
          if (_action == 'control')
            ControlRecipient(
              key: ValueKey(p['id']),
              api: widget.api,
              purchaseId: p['id'],
              enabled: !_sending && !offline,
              onChanged: (id) => _controlId = id,
            ),
          TextField(
            controller: _reason,
            enabled: !_sending,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: 'Причина решения',
              helperText: _action == 'control'
                  ? 'Укажите, что осталось проверить после завершения работ.'
                  : 'Объясните, почему работы по заявке прекращаются.',
              helperMaxLines: 8,
            ),
          ),
          FilledButton(
            onPressed: _sending || offline ? null : () => _save(p),
            child: Text('Подтвердить «${_actions[_action]}»'),
          ),
        ],
      ],
    );
  }
}
