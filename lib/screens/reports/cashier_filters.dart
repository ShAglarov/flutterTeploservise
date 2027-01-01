import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/finance_api.dart';
import '../../finance/finance_sync.dart';
import '../../models/cashier_attribution.dart';
import '../../models/permission_key.dart';
import '../../services/base_api_service.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../utils/realtime_screen_mixin.dart';

export '../../models/cashier_attribution.dart';

bool _allCashAccounts(PermissionSnapshot p) => const {
  PermissionKey.financeRead,
  PermissionKey.financeCorrect,
  PermissionKey.financeReconcile,
}.any(p.hasPermission);

bool canSeeCashAccounts(PermissionSnapshot p) =>
    _allCashAccounts(p) || p.hasPermission(PermissionKey.financeCashier);

// При переходе от всех касс к назначенным предыдущая выборка уже не годится.
bool cashDeskAccessReduced(
  PermissionSnapshot? previous,
  PermissionSnapshot next,
) =>
    previous != null &&
    (_allCashAccounts(previous)
        ? !_allCashAccounts(next)
        : canSeeCashAccounts(previous) && !canSeeCashAccounts(next));

CashierAttribution removeUnavailableDesk(
  BuildContext context,
  CashierAttribution value,
) {
  if (value.cashAccountId == null) return value;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    const SnackBar(content: Text('Касса недоступна. Фильтр по кассе снят.')),
  );
  return CashierAttribution(
    cashierId: value.cashierId,
    cashierName: value.cashierName,
  );
}

/// Назначение уже принятой оплаты и состав доступных касс меняют только
/// финансовую ревизию. Используем общий канал сессии, без второго опроса.
/// Один сигнал на пачку, в том числе если экран перекрыт диалогом.
mixin CashierDeskUpdates<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final _deskSession = TenantService.sessionGeneration;
  StreamSubscription<void>? _changes;
  FinanceSync? _sync;
  Timer? _timer;
  bool _dirty = false;
  bool _visible = false;
  VoidCallback? _refresh;
  VoidCallback? _deny;

  bool get cashDeskDenied => _sync?.denied == true;

  void watchDeskChanges({
    required bool enabled,
    required VoidCallback refresh,
    required VoidCallback onDenied,
  }) {
    _refresh = enabled ? refresh : null;
    _deny = onDenied;
    _visible = ModalRoute.isCurrentOf(context) ?? true;
    final listen =
        enabled &&
        ref.watch(tenantSessionProvider) == _deskSession &&
        canSeeCashAccounts(ref.watch(permissionStateProvider)) &&
        ref.watch(currentOrganizationFunctionProvider).hasUk;
    final api = listen ? ref.watch(financeApiProvider) : null;
    final sync = api == null ? null : financeSyncFor(api);
    if (!enabled) clearDeskChanges();
    if (!identical(_sync, sync)) {
      _changes?.cancel();
      _sync = sync;
      _changes = sync?.changes.listen((_) {
        if (!mounted ||
            !identical(sync, _sync) ||
            TenantService.sessionGeneration != _deskSession) {
          return;
        }
        if (cashDeskDenied) {
          clearDeskChanges();
          _deny?.call();
        } else {
          markDeskChanged();
        }
      });
      api?.startFinanceSync();
    }
    if (_dirty && _visible) markDeskChanged();
  }

  void markDeskChanged() {
    if (_refresh == null || cashDeskDenied) return;
    _dirty = true;
    if (!_visible) return;
    _timer ??= Timer(const Duration(milliseconds: 150), () {
      _timer = null;
      if (!mounted ||
          !_visible ||
          !_dirty ||
          cashDeskDenied ||
          TenantService.sessionGeneration != _deskSession) {
        return;
      }
      _dirty = false;
      _refresh?.call();
    });
  }

  // Полное чтение с сервера уже учитывает ожидающий сигнал.
  void clearDeskChanges() {
    _dirty = false;
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    clearDeskChanges();
    _changes?.cancel();
    super.dispose();
  }
}

/// Справочник перечитывается только в открытом диалоге.
class CashierFilterChip extends ConsumerWidget {
  const CashierFilterChip({
    super.key,
    required this.value,
    required this.onChanged,
    this.documents = false,
  });
  final CashierAttribution value;
  final ValueChanged<CashierAttribution> onChanged;
  final bool documents;

  bool _allowed(PermissionSnapshot p) => documents
      ? p.hasPermission(PermissionKey.accountRead)
      : p.hasReportAccess;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(permissionStateProvider);
    if (!_allowed(rights)) return const SizedBox.shrink();
    final desks = canSeeCashAccounts(rights);
    final label = desks ? 'Кассир и касса' : 'Кассир';
    return ActionChip(
      key: const Key('cashier_filter'),
      avatar: Icon(
        value.active ? Icons.filter_alt : Icons.badge_outlined,
        size: 17,
      ),
      backgroundColor: value.active
          ? Theme.of(context).colorScheme.secondaryContainer
          : null,
      tooltip: value.active ? value.label : 'Выбрать кассовые оплаты',
      label: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .53,
        ),
        child: Text(
          value.active ? value.label : label,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      onPressed: () async {
        final session = TenantService.sessionGeneration;
        final org = ref.read(currentOrganizationProvider);
        final result = await showDialog<CashierAttribution>(
          context: context,
          builder: (_) => _CashierPicker(value, rights, session, org),
        );
        if (!context.mounted ||
            result == null ||
            session != TenantService.sessionGeneration ||
            ref.read(currentOrganizationProvider) != org ||
            ref.read(permissionStateProvider) != rights ||
            !_allowed(rights)) {
          return;
        }
        onChanged(result);
      },
    );
  }
}

class _CashierPicker extends ConsumerStatefulWidget {
  const _CashierPicker(this.initial, this.rights, this.session, this.org);
  final CashierAttribution initial;
  final PermissionSnapshot rights;
  final int session;
  final int? org;

  @override
  ConsumerState<_CashierPicker> createState() => _CashierPickerState();
}

class _CashierPickerState extends ConsumerState<_CashierPicker>
    with
        RealtimeScreenMixin<_CashierPicker>,
        CashierDeskUpdates<_CashierPicker> {
  late int? _cashier = widget.initial.cashierId;
  late int? _desk = widget.initial.cashAccountId;
  late Future<Map> _directory = _load();

  bool _reading = false;
  bool _again = false;

  @override
  void initState() {
    super.initState();
    subscribeRealtime(
      const {'cashier_operation', 'payment_document', 'receipt_reconcile'},
      readsFromServer: true,
      onEvents: (_) => markDeskChanged(),
    );
  }

  bool get _current =>
      mounted &&
      !cashDeskDenied &&
      TenantService.sessionGeneration == widget.session &&
      ref.read(currentOrganizationProvider) == widget.org &&
      ref.read(permissionStateProvider) == widget.rights;

  void _reload() {
    if (!_current) return;
    if (_reading) {
      _again = true;
      return;
    }
    setState(() {
      _directory = _load();
    });
  }

  Future<Map> _load() async {
    _reading = true;
    _again = false;
    try {
      final response = await ref
          .read(dioProvider)
          .get('/payment-documents/cashier-filters');
      final data = response.data;
      if (data is! Map ||
          data['cashiers'] is! List ||
          data['cash_accounts'] is! List) {
        throw const FormatException();
      }
      return data;
    } finally {
      _reading = false;
      if (_again && _current) _reload();
    }
  }

  Map<int, String> _options(List rows) {
    final result = <int, String>{};
    final count = <String, int>{};
    for (final row in rows.whereType<Map>()) {
      final id = CashierAttribution.id(row['id']);
      if (id == null) continue;
      final name = row['name']?.toString().trim() ?? '';
      result[id] = name.isEmpty ? '№$id' : name;
      count[name] = (count[name] ?? 0) + 1;
    }
    result.updateAll(
      (id, name) => (count[name] ?? 0) > 1 ? '$name · №$id' : name,
    );
    return result;
  }

  Widget _choices(
    String title,
    Map<int, String> values,
    int? selected,
    ValueChanged<int?> change,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final item in <int?, String>{null: 'Все', ...values}.entries)
            ChoiceChip(
              selected: item.key == selected,
              label: Text(item.value, softWrap: true),
              onSelected: (yes) =>
                  setState(() => change(yes ? item.key : null)),
            ),
        ],
      ),
      const SizedBox(height: 12),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final allowed =
        ref.watch(tenantSessionProvider) == widget.session &&
        ref.watch(currentOrganizationProvider) == widget.org &&
        ref.watch(permissionStateProvider) == widget.rights;
    watchDeskChanges(
      enabled: allowed,
      refresh: _reload,
      onDenied: () => setState(() {}),
    );
    if (!allowed || cashDeskDenied) {
      return AlertDialog(
        title: const Text('Доступ изменился'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
        ],
      );
    }
    return FutureBuilder<Map>(
      future: _directory,
      builder: (context, snap) {
        final people = _options(snap.data?['cashiers'] ?? const []);
        final desks = canSeeCashAccounts(widget.rights)
            ? _options(snap.data?['cash_accounts'] ?? const [])
            : <int, String>{};
        final ready =
            snap.hasData &&
            (_cashier == null || people.containsKey(_cashier)) &&
            (_desk == null || desks.containsKey(_desk));
        return AlertDialog(
          scrollable: true,
          title: const Text('Кассовые оплаты'),
          content: SizedBox(
            width: 420,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Оба условия относятся к одной оплате. Банк, QR и реестры XLS в выборку не входят.',
                ),
                const SizedBox(height: 16),
                if (snap.hasError) ...[
                  const Text(
                    'Список недоступен. Проверьте подключение и повторите попытку.',
                  ),
                  TextButton(
                    onPressed: _reload,
                    child: const Text('Повторить'),
                  ),
                ] else if (!snap.hasData)
                  const LinearProgressIndicator()
                else ...[
                  if (people.isNotEmpty)
                    _choices('Кассир', people, _cashier, (v) => _cashier = v),
                  if (desks.isNotEmpty)
                    _choices('Касса', desks, _desk, (v) => _desk = v),
                  if (people.isEmpty && desks.isEmpty)
                    const Text('Доступных кассовых оплат пока нет.'),
                  if (!ready)
                    const Text('Выбор больше недоступен. Сбросьте фильтр.'),
                ],
              ],
            ),
          ),
          actions: [
            if (widget.initial.active ||
                (!ready && (_cashier != null || _desk != null)))
              TextButton(
                onPressed: () =>
                    Navigator.pop(context, const CashierAttribution()),
                child: const Text('Сбросить'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: !ready || snap.connectionState != ConnectionState.done
                  ? null
                  : () => Navigator.pop(
                      context,
                      CashierAttribution(
                        cashierId: _cashier,
                        cashierName: people[_cashier],
                        cashAccountId: _desk,
                        cashAccountName: desks[_desk],
                      ),
                    ),
              child: const Text('Применить'),
            ),
          ],
        );
      },
    );
  }
}
