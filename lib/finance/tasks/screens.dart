import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/offline_outbox_repository.dart';
import '../../screens/sync_queue_screen.dart';
import '../../services/permission_service.dart';
import '../finance_api.dart';
import '../payroll/screens.dart';
import '../payroll/payments.dart';

part 'schedule.dart';
part 'summary.dart';

typedef _Row = Map<String, dynamic>;
const _hint = 'Требуется ваше решение в Teploservis';

class FinanceTasksScreen extends ConsumerWidget {
  const FinanceTasksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(financeApiProvider);
    return _Desk(api, key: ObjectKey(api));
  }
}

class _Desk extends ConsumerStatefulWidget {
  const _Desk(this.api, {super.key});
  final FinanceApi api;

  @override
  ConsumerState<_Desk> createState() => _DeskState();
}

class _DeskState extends ConsumerState<_Desk> with WidgetsBindingObserver {
  late final Timer _timer;
  _Row? _data;
  String? _error;
  String? _decision;
  int _revision = 0;
  bool _busy = false;
  bool _active = true;
  _Filter _filter = _Filter.all;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_active && !_busy && ModalRoute.of(context)?.isCurrent == true) {
        _load();
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _active = true;
      _load();
    } else {
      ++_revision;
      setState(() {
        _busy = _active = false;
        _data = null;
        _decision = _error = null;
      });
    }
  }

  bool _current(int revision) =>
      mounted &&
      _active &&
      revision == _revision &&
      identical(widget.api, ref.read(financeApiProvider));

  // Rebuild the entire queue before navigation. Never follow a cached link or
  // trust a route from a reminder. A version change requires a fresh selection.
  Future<void> _load({_Row? open, _Row? settings}) async {
    if (_busy || !_active) return;
    final revision = ++_revision;
    setState(() {
      _busy = true;
      _error = _decision = null;
    });
    try {
      if (settings != null) {
        await widget.api.put('/tasks/settings', settings);
        if (!_current(revision)) return;
      }
      final local = open?['source'] == 'device';
      final fresh =
          await widget.api.get(
                '/tasks',
                query: open == null || local ? null : {'check': open['id']},
              )
              as _Row;
      if (!_current(revision)) return;
      final entries = (fresh['items'] as List).cast<_Row>();
      setState(() => _data = fresh);
      if (open == null) return;
      final sameOwner =
          fresh['owner_id'] == open['owner_id'] &&
          fresh['organization_id'] == open['organization_id'];
      final task = local
          ? _deviceTask(fresh, watch: false)
          : entries.where((t) => t['id'] == open['id']).firstOrNull;
      if (!sameOwner || task == null || task['id'] != open['id']) {
        setState(() {
          _decision = sameOwner ? fresh['decision'] as String? : null;
          _decision ??= 'Задача выполнена, передана или больше недоступна.';
        });
        return;
      }
      await _openSource(task);
      if (!mounted ||
          !_active ||
          !identical(widget.api, ref.read(financeApiProvider))) {
        return;
      }
      // The app may have resumed while a source screen was on top.
      if (_current(revision)) _busy = false;
      await _load();
    } catch (error) {
      if (_current(revision)) {
        setState(() {
          _data = null;
          _error = financeError(error);
        });
      }
    } finally {
      if (_current(revision)) setState(() => _busy = false);
    }
  }

  Future<void> _openSource(_Row row) async {
    final id = row['source_id'] as int;
    final navigator = Navigator.of(context);
    final route = switch (row['source']) {
      'purchase' => '/finance/purchase',
      'receipt' => '/finance/payment',
      'bank' || 'issue' => '/finance/bank',
      'shift' => '/finance/shifts',
      _ => null,
    };
    if (route != null) {
      await navigator.pushNamed(
        route,
        arguments: row['source'] == 'issue' ? row['candidate_id'] as int? : id,
      );
      return;
    }
    // The payroll entry point supports a specific employee or payment. A
    // contractor's own acts are listed on the unfiltered personal page only.
    final page = switch (row['source']) {
      'period' || 'accrual' => PayrollScreen(userId: row['user_id'] as int?),
      'payment' => PayrollScreen(paymentId: id),
      'payment_review' => PaymentReviewScreen(reviewId: id),
      'device' => const SyncQueueScreen(),
      _ => throw const FormatException(),
    };
    final api = widget.api;
    await navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => Consumer(
          builder: (_, ref, _) => identical(api, ref.watch(financeApiProvider))
              ? page
              : Scaffold(
                  appBar: AppBar(),
                  body: const Center(
                    child: Text('Сеанс или права изменились.'),
                  ),
                ),
        ),
      ),
    );
  }

  _Row? _deviceTask(_Row data, {required bool watch}) {
    if (data['cashier'] != true) return null;
    final scope = watch
        ? ref.watch(outboxActorScopeProvider)
        : ref.read(outboxActorScopeProvider);
    if (scope.userId != data['owner_id'] ||
        scope.organizationId != data['organization_id']) {
      return null;
    }
    final queue = watch
        ? ref.watch(outboxActiveItemsProvider)
        : ref.read(outboxActiveItemsProvider);
    final items = queue.asData?.value.where(
      (item) =>
          item.userId == scope.userId &&
          item.organizationId == scope.organizationId &&
          item.status != OutboxStatus.synced &&
          OutboxOperationType.isCashierOperation(item.operationType),
    );
    if (items == null || items.isEmpty) return null;
    final failed = items.any((i) => i.status == OutboxStatus.failedNeedsReview);
    return {
      'id': 'device-${items.first.id}-${items.length}',
      'source': 'device',
      'source_id': items.first.id,
      'owner_id': scope.userId,
      'urgent': true,
      'due_on': data['today'],
      'title': failed
          ? 'Результат операции кассы пока неизвестен'
          : 'Есть неотправленные операции кассы',
      'note': 'На этом устройстве · ${items.length}',
      'action': failed
          ? 'Проверить очередь отправки'
          : 'Синхронизировать и сверить',
    };
  }

  Future<void> _edit() async {
    final data = _data!;
    final result = await showDialog<_Row>(
      context: context,
      builder: (_) =>
          _Schedule(data['settings'] as _Row, data['timezone'] as String),
    );
    if (!mounted ||
        result == null ||
        !identical(widget.api, ref.read(financeApiProvider))) {
      return;
    }
    await _load(settings: result);
  }

  Future<void> _operation() async {
    final number = await showDialog<int>(
      context: context,
      builder: (_) => const _Lookup(),
    );
    if (number == null || !mounted || _busy || !_active) return;
    final revision = ++_revision;
    setState(() => _busy = true);
    try {
      final result =
          await widget.api.get('/receipts/operation/$number') as _Row;
      if (!mounted || !_current(revision)) return;
      await Navigator.of(
        context,
      ).pushNamed('/finance/payment', arguments: result['payment_id'] as int);
    } catch (error) {
      if (_current(revision)) {
        setState(() {
          _data = null;
          _error = financeError(error);
        });
      }
      return;
    } finally {
      if (_current(revision)) setState(() => _busy = false);
    }
    if (_current(revision)) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final permissions = ref.watch(permissionStateProvider);
    final lookup =
        permissions.hasPermission('finance.reconcile') ||
        permissions.hasPermission('finance.cashier');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Мои задачи'),
        actions: [
          if (lookup)
            IconButton(
              tooltip: 'Проверить операцию по номеру',
              onPressed: _busy || data == null ? null : _operation,
              icon: const Icon(Icons.manage_search),
            ),
          IconButton(
            tooltip: 'Рабочие часы',
            onPressed: _busy || data == null ? null : _edit,
            icon: const Icon(Icons.schedule),
          ),
          IconButton(
            tooltip: 'Обновить',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: !_active
                ? const SizedBox.shrink()
                : _error != null
                ? ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(24),
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Обновить очередь'),
                      ),
                    ],
                  )
                : data == null
                ? const CircularProgressIndicator()
                : _list(data),
          ),
        ),
      ),
    );
  }

  Widget _list(_Row data) {
    final local = _deviceTask(data, watch: true);
    final unchecked =
        data['cashier'] == true &&
        ref.watch(outboxActiveItemsProvider).asData == null;
    final items = [?local, ...(data['items'] as List).cast<_Row>()];
    final today = data['today'] as String;
    final visible = items
        .where((r) => _filter.includes(r['due_on'], today))
        .toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
        itemCount: 1 + (visible.isEmpty ? 1 : visible.length),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_busy) const LinearProgressIndicator(),
                _Summary(
                  data,
                  local != null,
                  _filter,
                  (value) => setState(() => _filter = value),
                ),
                if (unchecked)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Очередь кассы на этом устройстве ещё не проверена',
                    ),
                  ),
                if (_decision != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(_decision!),
                      ),
                    ),
                  ),
              ],
            );
          }
          if (visible.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                items.isEmpty
                    ? (unchecked
                          ? 'На сервере нет открытых задач'
                          : 'Открытых задач нет')
                    : 'Нет задач за выбранный срок',
                textAlign: TextAlign.center,
              ),
            );
          }
          final row = visible[index - 1];
          return _TaskCard(
            row,
            today,
            _busy
                ? null
                : () => _load(
                    open: {...row, 'organization_id': data['organization_id']},
                  ),
          );
        },
      ),
    );
  }
}

class _Lookup extends StatefulWidget {
  const _Lookup();
  @override
  State<_Lookup> createState() => _LookupState();
}

class _LookupState extends State<_Lookup> {
  int? number;
  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Проверить результат'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Если ответ не получен, сверьте статус оплаты. Не передавайте деньги повторно.',
        ),
        TextField(
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Номер операции кассы'),
          onChanged: (value) => setState(() => number = int.tryParse(value)),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      FilledButton(
        onPressed: number == null || number! < 1 || number! > 2147483647
            ? null
            : () => Navigator.pop(context, number),
        child: const Text('Проверить'),
      ),
    ],
  );
}
