import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/connectivity_provider.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../finance_api.dart';
import 'control_recipient.dart';
import 'screens.dart';

typedef _Order = Map<String, dynamic>;
typedef _Review = ({List<_Order> orders, bool blocked});

Future<_Review> _review(FinanceApi api, int incidentId) async {
  final data = await api.get('/purchases/incidents/$incidentId/completion');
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
    if (!_hasAccess(rights) ||
        !ref.watch(currentOrganizationFunctionProvider).hasUk) {
      return const SizedBox.shrink();
    }
    if (incidentId <= 0 || ref.watch(isOfflineProvider)) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Text(
          incidentId <= 0
              ? 'Закупки доступны после синхронизации инцидента.'
              : 'Для проверки закупок подключитесь к сети.',
        ),
      );
    }
    final api = ref.watch(financeApiProvider);
    return _OrdersCard(
      key: ValueKey((api, incidentId, rights, refreshToken, closed)),
      api: api,
      incidentId: incidentId,
      closed: closed,
      canCreate: rights.hasPermission('purchase.create') && !closed,
      onComplete: onComplete,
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
    this.onComplete,
  });
  final FinanceApi api;
  final int incidentId;
  final bool closed;
  final bool canCreate;
  final VoidCallback? onComplete;

  @override
  State<_OrdersCard> createState() => _OrdersCardState();
}

class _OrdersCardState extends State<_OrdersCard> {
  late Future<List<_Order>> _rows = _orders(widget.api, widget.incidentId);

  void _reload() =>
      setState(() => _rows = _orders(widget.api, widget.incidentId));

  Future<void> _open({int? purchaseId, bool create = false}) async {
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
  Widget build(BuildContext context) => FutureBuilder<List<_Order>>(
    future: _rows,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done ||
          _unavailable(snapshot.error)) {
        return const SizedBox.shrink();
      }
      final rows = snapshot.data ?? const <_Order>[];
      if (rows.isEmpty && !widget.canCreate && !snapshot.hasError) {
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
                Row(
                  children: [
                    const Icon(Icons.shopping_bag_outlined),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.closed
                            ? 'Закупки в архиве инцидента'
                            : 'Закупки',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      onPressed: _reload,
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Обновить закупки',
                    ),
                  ],
                ),
                if (snapshot.hasError)
                  Text(financeError(snapshot.error!))
                else ...[
                  if (rows.isEmpty)
                    const Text('Для ремонта требуется оборудование?'),
                  for (final p in rows)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('№ ${p['id']} · ${p['title']}'),
                      subtitle: Text(_description(p)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open(purchaseId: p['id'] as int),
                    ),
                  if (widget.canCreate)
                    TextButton.icon(
                      onPressed: () => _open(create: true),
                      icon: const Icon(Icons.add),
                      label: const Text('Добавить закупку'),
                    ),
                  if (hasPurchase &&
                      !widget.closed &&
                      widget.onComplete != null) ...[
                    const Divider(),
                    const Text(
                      'Завершайте инцидент после монтажа и проверки результата.',
                    ),
                    OutlinedButton(
                      onPressed: widget.onComplete,
                      child: Text(
                        rows.any(_pending)
                            ? 'Проверить поручения'
                            : 'Завершить инцидент',
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      );
    },
  );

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
        TextButton(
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
      ref.read(currentOrganizationFunctionProvider).hasUk &&
      identical(api, ref.read(financeApiProvider)) &&
      identical(rights, ref.read(permissionStateProvider));

  if (ref.read(isOfflineProvider)) {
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

class _CompletionState extends ConsumerState<_Completion> {
  late _Review _state = widget.review;
  final _summary = TextEditingController();
  String? _error;
  bool _sending = false;
  bool _needsRefresh = false;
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

  Future<void> _run(Future<void> Function() action) async {
    if (_sending ||
        ref.read(isOfflineProvider) ||
        !identical(ref.read(financeApiProvider), widget.api) ||
        !identical(ref.read(permissionStateProvider), widget.rights)) {
      return;
    }
    setState(() {
      _error = null;
      _sending = true;
    });
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = financeError(error);
        _needsRefresh = true;
      });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _refresh() async {
    final next = await _review(widget.api, widget.incidentId);
    if (!mounted) return;
    if (next.orders.isEmpty && !next.blocked) {
      Navigator.pop(context, false);
      return;
    }
    setState(() {
      _state = next;
      _needsRefresh = false;
      _selected = null;
      _controlId = null;
      _reason.clear();
    });
  }

  Future<void> _save([_Order? order]) async {
    if (order == null && _blocked) return;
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
        if (mounted) Navigator.pop(context, true);
      } else {
        await widget.api.post('/purchases/${order['id']}/$_action', {
          'version': order['version'],
          'reason': _reason.text.trim(),
          if (_action == 'control') 'control_id': _controlId,
        });
        if (!mounted) return;
        await _refresh();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!identical(widget.api, ref.watch(financeApiProvider)) ||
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
    return PopScope(
      canPop: !_sending,
      child: AlertDialog(
        scrollable: true,
        title: Text('Завершение инцидента № ${widget.incidentId}'),
        content: SizedBox(
          width: 440,
          child: Column(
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
              for (final p in _state.orders) ...[
                Text('Закупка № ${p['id']} · ${p['title']}'),
                Text(
                  p['control_id'] != null ? _controller(p) : p['status_label'],
                ),
                if (_pending(p) && !_needsRefresh) _decision(p, offline),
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
                    helperMaxLines: 3,
                  ),
                ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (!offline && (_needsRefresh || _state.blocked))
                TextButton(
                  onPressed: _sending ? null : () => _run(_refresh),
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
            TextButton(
              onPressed: _sending
                  ? null
                  : () async {
                      final ok = await _emergency(
                        context,
                        'Аварийное завершение инцидента',
                      );
                      if (ok && context.mounted) Navigator.pop(context, true);
                    },
              child: const Text('Аварийное завершение'),
            )
          else
            FilledButton(
              onPressed: _sending ? null : () => _save(),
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
      children: [
        Wrap(
          children: [
            for (final key in choices)
              TextButton(
                onPressed:
                    _sending ||
                        offline ||
                        (_selected == p['id'] && _action == key)
                    ? null
                    : () => setState(() {
                        _selected = p['id'];
                        _action = key;
                        _controlId = null;
                        _reason.clear();
                        _error = null;
                      }),
                child: Text(_actions[key]!),
              ),
          ],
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
            decoration: const InputDecoration(labelText: 'Причина решения'),
          ),
          OutlinedButton(
            onPressed: _sending || offline ? null : () => _save(p),
            child: Text('Подтвердить «${_actions[_action]}»'),
          ),
        ],
      ],
    );
  }
}
