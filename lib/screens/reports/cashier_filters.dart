import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/cashier_attribution.dart';
import '../../models/permission_key.dart';
import '../../services/base_api_service.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';

export '../../models/cashier_attribution.dart';

bool canSeeCashAccounts(PermissionSnapshot p) => const {
  PermissionKey.financeRead,
  PermissionKey.financeCorrect,
  PermissionKey.financeReconcile,
  PermissionKey.financeCashier,
}.any(p.hasPermission);

/// Fetch the server-scoped directory only when the picker is opened. Reopening
/// picks up new operators and desks without fetching them on every list update.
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

class _CashierPickerState extends ConsumerState<_CashierPicker> {
  late int? _cashier = widget.initial.cashierId;
  late int? _desk = widget.initial.cashAccountId;
  late Future<Map> _directory = _load();

  Future<Map> _load() async {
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
    if (ref.watch(tenantSessionProvider) != widget.session ||
        ref.watch(currentOrganizationProvider) != widget.org ||
        ref.watch(permissionStateProvider) != widget.rights) {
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
                    onPressed: () => setState(() => _directory = _load()),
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
            if (widget.initial.active)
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
              onPressed: !ready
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
