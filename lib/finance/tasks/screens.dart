import 'dart:async';

import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/offline_edit_permission.dart';
import '../../repositories/offline_outbox_repository.dart';
import '../../screens/sync_queue_screen.dart';
import '../../services/permission_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/gis_dictionaries.dart' show gisTimezones;
import '../../utils/network_errors.dart';
import '../../widgets/ios_ui.dart';
import '../destinations.dart';
import '../finance_api.dart';
import '../finance_guide.dart';
import '../finance_sync.dart';
import '../payroll/screens.dart';
import '../payroll/payments.dart';

part 'forms.dart';
part 'schedule.dart';
part 'summary.dart';

typedef _Row = Map<String, dynamic>;
const _scheduleKey = 'ui/tasks/schedule';
const _onlineOnly =
    'Для проверки прав и открытия документа нужна связь с сервером.';
const _changed =
    'Данные изменились. Проверьте введённые значения перед продолжением.';
const _hint = 'Требуется ваше решение в Teploservis';

class FinanceTasksScreen extends ConsumerWidget {
  const FinanceTasksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(financeApiProvider);
    final sync = financeSyncFor(api);
    if (sync == null) return _Desk(api, key: ObjectKey(api));
    return ListenableBuilder(
      listenable: sync,
      builder: (_, _) => _Desk(api, key: ObjectKey(api)),
    );
  }
}

class _Desk extends ConsumerStatefulWidget {
  const _Desk(this.api, {super.key});
  final FinanceApi api;

  @override
  ConsumerState<_Desk> createState() => _DeskState();
}

class _DeskState extends ConsumerState<_Desk>
    with WidgetsBindingObserver, FinanceLiveState<_Desk> {
  bool _pending = false;
  bool _missingSnapshot = false;
  ValueNotifier<int>? _dialogChanged;
  _Row? _scheduleDraft;
  String? _draftError;
  FinanceSync? get _sync => financeSyncFor(widget.api);
  bool get _offline => financeIsOffline(widget.api);
  bool get _denied =>
      _sync?.denied == true ||
      !MoneyPage.tasks.allowed(ref.read(permissionStateProvider));
  bool get _snapshot =>
      _offline || _sync?.snapshotFor(const ['/tasks']) != null;

  Future<void> _live() async {
    _dialogChanged?.value++;
    if (_denied) {
      _revision++;
      setState(() {
        _data = _scheduleDraft = null;
        _busy = _pending = false;
        _error = _decision = _draftError = null;
      });
      return;
    }
    if (!_active || _busy || _dialogChanged != null) {
      _pending = true;
      return;
    }
    await _load();
  }

  final _scroll = ScrollController();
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
      if (_active &&
          !_busy &&
          !_offline &&
          _dialogChanged == null &&
          ModalRoute.of(context)?.isCurrent == true) {
        _load();
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _scroll.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() => _active = true);
      if (_dialogChanged == null) _load();
    } else {
      ++_revision;
      setState(() {
        _busy = _active = false;
        _data = _scheduleDraft = null;
        _decision = _error = _draftError = null;
      });
    }
  }

  bool _current(int revision) =>
      mounted &&
      _active &&
      revision == _revision &&
      identical(widget.api, ref.read(financeApiProvider));

  Future<void> _finish(int revision) async {
    if (!_current(revision)) return;
    setState(() => _busy = false);
    if (_pending && _dialogChanged == null && !_denied) await _load();
  }

  void _reportDecision(String message) {
    setState(() => _decision = message);
    // Keep an expired task's result visible even when the user selected it
    // far down the queue. Live refreshes leave the scroll position alone.
    if (_scroll.hasClients && _scroll.offset > 0) _scroll.jumpTo(0);
  }

  // A snapshot is suitable for the list, never proof of current source access.
  Future<void> _load({_Row? open}) async {
    if (_busy || !_active || _denied) return;
    final local = open?['source'] == 'device';
    if (open != null && !local && _offline) {
      _reportDecision(_onlineOnly);
      return;
    }
    final revision = ++_revision;
    _pending = false;
    setState(() {
      _busy = true;
      _error = _decision = null;
      _missingSnapshot = false;
    });
    try {
      if (local && _offline) {
        final task = _deviceTask(_data, watch: false);
        if (task != null &&
            task['id'] == open!['id'] &&
            task['owner_id'] == open['owner_id'] &&
            task['organization_id'] == open['organization_id']) {
          await _openSource(task);
        }
        if (_current(revision)) _pending = true;
        return;
      }
      final fresh =
          (open == null
                  ? await widget.api.get('/tasks')
                  : await widget.api.getFresh(
                      '/tasks',
                      query: local ? null : {'check': open['id']},
                    ))
              as _Row;
      if (!_current(revision) || _denied) return;
      if (open != null &&
          !local &&
          (_offline ||
              _sync?.snapshotFor([
                    financeReadKey('/tasks', query: {'check': open['id']}),
                  ]) !=
                  null)) {
        _reportDecision(_onlineOnly);
        return;
      }
      final entries = (fresh['items'] as List).cast<_Row>();
      setState(() => _data = fresh);
      if (open == null) {
        try {
          final draft = await _sync?.readDraft(_scheduleKey);
          if (!_current(revision) || _denied) return;
          setState(() {
            _scheduleDraft = draft;
            _draftError = null;
          });
        } catch (_) {
          if (_current(revision)) {
            setState(
              () => _draftError =
                  'Не удалось прочитать черновик расписания. Обновите очередь.',
            );
          }
        }
        return;
      }
      final sameOwner =
          fresh['owner_id'] == open['owner_id'] &&
          fresh['organization_id'] == open['organization_id'];
      final task = local
          ? _deviceTask(fresh, watch: false)
          : entries.where((t) => t['id'] == open['id']).firstOrNull;
      if (!sameOwner || task == null || task['id'] != open['id']) {
        final result = sameOwner ? fresh['decision'] as String? : null;
        _reportDecision(
          result ?? 'Задача выполнена, передана или больше недоступна.',
        );
        return;
      }
      // A newer signal arrived during verification. Read the queue again,
      // without silently opening a replacement task.
      if (_pending) return;
      if (task['source'] == 'rso' &&
          !ref.read(permissionStateProvider).hasPermission('finance.read')) {
        _reportDecision('Доступ к сверке изменился. Обновите список задач.');
        return;
      }
      await _openSource(task);
      if (!mounted ||
          !_active ||
          !identical(widget.api, ref.read(financeApiProvider))) {
        return;
      }
      if (_current(revision)) {
        _pending = true;
      } else {
        await _live();
      }
    } catch (error) {
      if (_current(revision)) {
        if (open != null && !_denied && isNetworkError(error)) {
          _reportDecision(_onlineOnly);
          return;
        }
        setState(() {
          if (_offline && !_denied && isNetworkError(error)) {
            _missingSnapshot = _data == null;
            if (_missingSnapshot) {
              _error =
                  'На устройстве пока нет сводки. Обновите её при подключении.';
            }
          } else {
            _missingSnapshot =
                _offline &&
                !_denied &&
                error is FinanceOfflineException &&
                ref.read(canReadOfflineProvider);
            _data = _scheduleDraft = null;
            _error = financeError(error);
          }
        });
      }
    } finally {
      await _finish(revision);
    }
  }

  Future<void> _openSource(_Row row) async {
    final id = row['source_id'] as int;
    final navigator = Navigator.of(context);
    final route = switch (row['source']) {
      'rso' => '/finance/rso',
      'obligation' => '/finance/obligations',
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
    final sync = _sync;
    await navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => Consumer(
          builder: (_, ref, _) {
            final same = identical(api, ref.watch(financeApiProvider));
            final rights = ref.watch(permissionStateProvider);
            final device = row['source'] == 'device';
            final actor = same && device
                ? ref.watch(outboxActorScopeProvider)
                : null;
            final allowed =
                same &&
                rights.isLoaded &&
                (device
                    ? rights.hasPermission('finance.cashier') &&
                          actor?.userId == row['owner_id'] &&
                          actor?.organizationId == row['organization_id']
                    : MoneyPage.payroll.allowed(rights));
            Widget guarded() => allowed && sync?.denied != true
                ? page
                : Scaffold(
                    appBar: AppBar(),
                    body: const Center(
                      child: Text('Сеанс или права изменились.'),
                    ),
                  );
            if (!allowed || sync == null) return guarded();
            return ListenableBuilder(
              listenable: sync,
              builder: (_, _) => guarded(),
            );
          },
        ),
      ),
    );
  }

  _Row? _deviceTask(_Row? data, {required bool watch}) {
    if ((data != null && data['cashier'] != true) ||
        !ref.read(permissionStateProvider).hasPermission('finance.cashier')) {
      return null;
    }
    final scope = watch
        ? ref.watch(outboxActorScopeProvider)
        : ref.read(outboxActorScopeProvider);
    if (scope.userId <= 0 ||
        scope.organizationId <= 0 ||
        (data != null &&
            (scope.userId != data['owner_id'] ||
                scope.organizationId != data['organization_id']))) {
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
      'organization_id': scope.organizationId,
      'urgent': true,
      'due_on': data?['today'],
      'title': failed
          ? 'Результат операции кассы пока неизвестен'
          : 'Есть неотправленные операции кассы',
      'note': 'На этом устройстве · ${items.length}',
      'action': failed || _offline
          ? 'Проверить очередь отправки'
          : 'Синхронизировать и сверить',
    };
  }

  Future<T?> _dialog<T>(Widget Function(bool changed) content) async {
    final changed = _dialogChanged = ValueNotifier(0);
    final api = widget.api;
    final sync = _sync;
    final updates = Listenable.merge([changed, sync]);
    try {
      return await showDialog<T>(
        context: context,
        builder: (context) => Consumer(
          builder: (_, ref, _) {
            final same =
                identical(api, ref.watch(financeApiProvider)) &&
                MoneyPage.tasks.allowed(ref.watch(permissionStateProvider));
            return ListenableBuilder(
              listenable: updates,
              builder: (_, _) {
                if (!mounted || !same || sync?.denied == true) {
                  return _TaskDialog(
                    icon: Icons.lock_outline_rounded,
                    title: 'Проверка доступа',
                    children: [
                      const Text('Доступ изменился. Откройте раздел заново.'),
                      FilledButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Закрыть'),
                      ),
                    ],
                  );
                }
                return content(changed.value > 0);
              },
            );
          },
        ),
      );
    } finally {
      _dialogChanged = null;
      changed.dispose();
    }
  }

  Future<void> _edit() async {
    final data = _data!;
    final api = widget.api;
    final draft = _scheduleDraft;
    await _dialog<void>(
      (changed) => _Schedule(
        api,
        draft ?? data['settings'] as _Row,
        data['timezone'] as String,
        changed: changed,
        draft: draft != null,
      ),
    );
    if (mounted && identical(api, ref.read(financeApiProvider))) await _load();
  }

  Future<void> _operation() async {
    final api = widget.api;
    final number = await _dialog<int>(
      (changed) => _Lookup(changed, financeIsOffline(api)),
    );
    if (!mounted ||
        !_active ||
        _denied ||
        !identical(widget.api, ref.read(financeApiProvider))) {
      return;
    }
    if (number == null || _offline || _data == null) {
      await _load();
      return;
    }
    final revision = ++_revision;
    _pending = false;
    setState(() => _busy = true);
    try {
      final result =
          await widget.api.getFresh('/receipts/operation/$number') as _Row;
      if (!mounted || !_current(revision) || _denied) return;
      if (_offline ||
          _sync?.snapshotFor(['/receipts/operation/$number']) != null) {
        _reportDecision(_onlineOnly);
        return;
      }
      if (!_pending) {
        await Navigator.of(
          context,
        ).pushNamed('/finance/payment', arguments: result['payment_id'] as int);
      }
      if (_current(revision)) _pending = true;
    } catch (error) {
      if (_current(revision)) {
        if (!_denied && isNetworkError(error)) {
          _reportDecision(_onlineOnly);
        } else if (!_denied &&
            error is DioException &&
            error.response?.statusCode == 404) {
          _reportDecision(
            'Оплата не найдена. Сверьте номер прихода в «Движениях кассы» и нажмите «Найти оплату» ещё раз.',
          );
        } else {
          setState(() {
            _data = null;
            _error = financeError(error);
          });
        }
      }
    } finally {
      await _finish(revision);
    }
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, _live);
    final permissions = ref.watch(permissionStateProvider);
    final data = _denied ? null : _data;
    final deviceOnly = _missingSnapshot && _offline && !_denied
        ? _deviceTask(null, watch: true)
        : null;
    final lookup =
        permissions.hasPermission('finance.reconcile') ||
        permissions.hasPermission('finance.cashier');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Мои задачи'),
        actions: [
          if (!_denied)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: IosCircleIconButton(
                tooltip: 'Обновить',
                onPressed: _busy ? null : _load,
                icon: Icons.refresh_rounded,
                size: 44,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: !_active
                ? const SizedBox.shrink()
                : _error != null || _denied
                ? ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(24),
                    children: [
                      FinanceSyncBar(api: widget.api, keys: const ['/tasks']),
                      if (_sync?.denied != true)
                        _Notice(
                          _denied
                              ? 'Недостаточно прав для этой операции.'
                              : _error!,
                          icon: _denied
                              ? Icons.lock_outline_rounded
                              : Icons.info_outline_rounded,
                          warning: !_missingSnapshot,
                        ),
                      if (deviceOnly != null)
                        _DeviceQueueCard(
                          deviceOnly,
                          _busy ? null : () => _load(open: deviceOnly),
                        ),
                      if (!_denied)
                        OutlinedButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Обновить очередь'),
                        ),
                    ],
                  )
                : data == null
                ? const CircularProgressIndicator()
                : _list(data, lookup: lookup),
          ),
        ),
      ),
    );
  }

  Widget _list(_Row data, {required bool lookup}) {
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
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
        itemCount: 1 + (visible.isEmpty ? 1 : visible.length),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FinanceSyncBar(api: widget.api, keys: const ['/tasks']),
                if (_busy) const LinearProgressIndicator(),
                if (_decision != null) _Notice(_decision!),
                if (_draftError != null) _Notice(_draftError!, warning: true),
                if (_scheduleDraft != null && _draftError == null)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _edit,
                    icon: const Icon(Icons.edit_calendar_outlined),
                    label: const Text('Проверить черновик расписания'),
                  ),
                const FinanceGuide(
                  topic: 'tasks',
                  title: 'Что требует решения',
                  hint: 'Откройте задачу, чтобы перейти к источнику.',
                  steps: [
                    'Выберите срок. Начните с просроченных задач.',
                    'Нажмите на карточку и проверьте данные в открывшемся разделе. Для проверки прав нужна сеть.',
                    'Выполните действие и вернитесь назад. Список обновится, а решённая задача исчезнет.',
                    'Нажмите «Напоминания», чтобы выбрать рабочие дни и время сводки.',
                  ],
                ),
                _Summary(
                  _snapshot
                      ? {...data, 'daily': false, 'in_hours': false}
                      : data,
                  local != null,
                  _filter,
                  (value) => setState(() => _filter = value),
                  edit: _busy || _draftError != null ? null : _edit,
                  lookup: lookup,
                  findPayment: _busy || _offline ? null : _operation,
                  offline: _offline,
                ),
                if (unchecked)
                  const _Notice(
                    'Очередь кассы на этом устройстве ещё не проверена',
                    icon: Icons.sync_rounded,
                  ),
              ],
            );
          }
          if (visible.isEmpty) {
            return _EmptyQueue(
              title: items.isEmpty
                  ? (unchecked
                        ? 'На сервере нет открытых задач'
                        : 'Открытых задач нет')
                  : 'Нет задач за выбранный срок',
              snapshot: _snapshot,
              showAll: items.isEmpty
                  ? null
                  : () => setState(() => _filter = _Filter.all),
            );
          }
          final row = visible[index - 1];
          final open = _busy
              ? null
              : () => _load(
                  open: {...row, 'organization_id': data['organization_id']},
                );
          if (row['source'] == 'device') return _DeviceQueueCard(row, open);
          return _TaskCard(row, today, open, requiresNetwork: _offline);
        },
      ),
    );
  }
}
