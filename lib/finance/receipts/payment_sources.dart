import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/cashier_detail_models.dart';
import '../../providers/connectivity_provider.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../utils/money_format.dart' show formatDateRu;
import '../finance_api.dart';

// У документа и чека могут быть одинаковые номера в разных организациях.
final cashierSessionProvider = Provider.autoDispose(
  (ref) => (
    ref.watch(currentOrganizationProvider),
    ref.watch(tenantSessionProvider),
  ),
);

final cashierFinanceEnabledProvider = Provider.autoDispose<bool>((ref) {
  return ref.watch(currentOrganizationFunctionProvider).hasUk &&
      ref.watch(permissionStateProvider).hasPermission('finance.cashier');
});

const cashierStartNotice =
    'Для всей организации начнётся учёт платежей в финансовом журнале. '
    'После этого принимать оплату смогут только кассиры с доступом к документам и приёму денег. '
    'Сначала сверьте очереди всех устройств.';

const cashierPauseNotice =
    'Учёт приостановлен. Не принимайте и не выдавайте деньги повторно. '
    'После возобновления обновите данные и проверьте очередь отправки, чеки и остаток кассы.';

// Сохраняем только известную паузу в текущем сеансе. Потеря связи сама по себе
// не снимает паузу и не мешает автономной работе остальных кассиров.
class _CashierPaused extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(cashierSessionProvider);
    return false;
  }

  void updateFrom(Map data) {
    if (data['enabled'] is bool) state = data['enabled'] == false;
  }
}

final cashierPausedProvider = NotifierProvider<_CashierPaused, bool>(
  _CashierPaused.new,
);

final canInspectReceiptProvider = Provider.autoDispose<bool>((ref) {
  final permissions = ref.watch(permissionStateProvider);
  return ref.watch(currentOrganizationFunctionProvider).hasUk &&
      const [
        'finance.cashier',
        'finance.read',
        'finance.reconcile',
        'finance.correct',
      ].any(permissions.hasPermission);
});

// Только номер смены на время сеанса. Если связь пропала между приёмами,
// передаём его вместе с платежом. Сервер сверит кассира и время приёма.
class _SelectedShift extends Notifier<int?> {
  @override
  int? build() {
    ref.watch(financeApiProvider);
    return null;
  }

  void select(int? id) => state = id;
}

final selectedShiftProvider = NotifierProvider<_SelectedShift, int?>(
  _SelectedShift.new,
);

typedef PaymentAllocation = ({
  int id,
  int version,
  int cents,
  String date,
  String account,
});

final canAllocatePaymentProvider = Provider.autoDispose<bool>((ref) {
  return ref.watch(cashierFinanceEnabledProvider) &&
      ref.watch(permissionStateProvider).hasPermission('finance.correct');
});

class PaymentSources {
  const PaymentSources({
    this.shifts = const {},
    this.banks = const {},
    this.transfers = const [],
    this.today,
    this.firstPayment = false,
  });

  final Map<int, String> shifts;
  final Map<int, String> banks;
  final List<PaymentAllocation> transfers;
  final String? today;
  final bool firstPayment;

  factory PaymentSources.fromJson(Map data) {
    Map<int, String> names(String key) => {
      for (final item in data[key] as List)
        item['id'] as int: item['name'] as String,
    };
    return PaymentSources(
      shifts: names('shifts'),
      banks: names('banks'),
      transfers: [
        for (final item in data['transfers'] as List? ?? const [])
          (
            id: item['id'] as int,
            version: item['version'] as int,
            cents: item['amount_cents'] as int,
            date: item['payment_date'] as String,
            account: item['account_number']?.toString() ?? '—',
          ),
      ],
      today: data['today'] as String?,
      firstPayment: data['cashier_started'] == false,
    );
  }
}

final paymentSourcesProvider = FutureProvider.autoDispose<PaymentSources>((
  ref,
) async {
  final api = ref.watch(financeApiProvider);
  if (ref.watch(isOfflineProvider)) return const PaymentSources();
  final data = await api.get('/receipts/sources') as Map;
  final sources = PaymentSources.fromJson(data);
  if (ref.mounted) ref.read(cashierPausedProvider.notifier).updateFrom(data);
  return sources;
}, retry: (count, error) => null);

/// Применяем то же ограничение, что и /pay-auto. Аванс по одной услуге
/// не уменьшает сумму положительных долгов по остальным услугам.
int acceptedCashierCents(
  int offered, {
  required bool capToDebt,
  required List<CashierServiceRow> services,
}) {
  if (!capToDebt) return offered;
  var debt = 0;
  for (final service in services) {
    if (service.hasDebt) {
      final cents = parseMoney(service.debtEnd.toStringAsFixed(2));
      if (cents == null) {
        throw const FormatException('Проверьте долг по услуге');
      }
      debt += cents;
    }
  }
  return offered < debt ? offered : debt;
}

class PaymentSourcePicker extends ConsumerWidget {
  const PaymentSourcePicker({
    super.key,
    required this.bank,
    required this.selected,
    required this.onSelect,
    required this.busy,
    required this.paymentDate,
    required this.allocation,
    required this.onAllocate,
  });

  final bool bank;
  final int? selected;
  final ValueChanged<int?> onSelect;
  final bool busy;
  final String paymentDate;
  final PaymentAllocation? allocation;
  final ValueChanged<PaymentAllocation?> onAllocate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(paymentSourcesProvider);
    final offline = ref.watch(isOfflineProvider);
    if (ref.watch(cashierPausedProvider)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            cashierPauseNotice,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          if (!offline)
            TextButton.icon(
              onPressed: busy || result.isLoading
                  ? null
                  : () => ref.invalidate(paymentSourcesProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('Проверить возобновление'),
            ),
        ],
      );
    }
    final data = result.asData?.value;
    final options =
        (bank ? data?.banks : data?.shifts) ?? const <int, String>{};
    final today = data?.today;
    final canAllocate =
        !bank && !offline && ref.watch(canAllocatePaymentProvider);
    final choices = canAllocate
        ? data?.transfers ?? const <PaymentAllocation>[]
        : const <PaymentAllocation>[];
    final current = allocation;
    final stale = current != null && !choices.contains(current);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (data?.firstPayment == true)
            const Text(
              'Это первый приём через новый модуль. $cashierStartNotice',
            ),
          if (choices.isNotEmpty && !stale)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DropdownButtonFormField<int>(
                key: ValueKey(('allocation', current?.id)),
                initialValue: current?.id ?? 0,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Перенос без нового приёма',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem(value: 0, child: Text('Новая оплата')),
                  for (final item in choices)
                    DropdownMenuItem(
                      value: item.id,
                      child: Text(
                        '№${item.id} · ЛС ${item.account} · ${formatMoney(item.cents)} · ${formatDateRu(item.date)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (id) => onAllocate(
                        choices.where((item) => item.id == id).firstOrNull,
                      ),
              ),
            ),
          if (stale) ...[
            const Text(
              'Перенос недоступен. Проверьте связь и обновите список чеков.',
            ),
            TextButton(
              onPressed: busy ? null : () => onAllocate(null),
              child: const Text('Вернуться к приёму денег'),
            ),
          ] else if (current != null)
            Text(
              'Сумма должна совпасть с исходным чеком №${current.id} — ${formatMoney(current.cents)}. Касса не изменится.',
            )
          else if (offline)
            Text(
              selected == null
                  ? 'Без связи источник не выбран. После синхронизации нужна сверка.'
                  : 'Без связи · ${bank ? "Счёт" : "Смена"} №$selected. Ожидает синхронизации.',
            )
          else if (result.isLoading)
            const LinearProgressIndicator()
          else if (result.hasError)
            Text(financeError(result.error!))
          else if (options.isEmpty)
            Text(
              bank
                  ? 'Нет доступного счёта. Платёж поступит на сверку.'
                  : 'Нет открытой смены. До сверки сумма не попадёт в остаток кассы.',
            )
          else
            DropdownButtonFormField<int>(
              key: ValueKey((bank, selected)),
              initialValue: options.containsKey(selected) ? selected : null,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: bank ? 'Счёт получателя' : 'Касса и смена',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                for (final entry in options.entries)
                  DropdownMenuItem(
                    value: entry.key,
                    child: Text(
                      '${entry.value} · №${entry.key}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: busy ? null : onSelect,
            ),
          if (bank && options.isNotEmpty)
            const Text(
              'Зачисление подтвердит бухгалтер по выписке. Наличные не изменятся. '
              'Чтобы приложить подтверждение, после оплаты откройте «Чек» → «Карточка оплаты».',
              style: TextStyle(fontSize: 12),
            ),
          if (current == null &&
              today != null &&
              paymentDate.compareTo(today) > 0)
            Text(
              'Указана будущая дата. Сумма будет недоступна до проверки.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (!offline)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          final api = ref.read(financeApiProvider);
                          final shiftId =
                              !bank &&
                                  current == null &&
                                  options.containsKey(selected)
                              ? selected
                              : null;
                          await Navigator.of(
                            context,
                          ).pushNamed('/finance/shifts', arguments: shiftId);
                          if (!context.mounted ||
                              ref.read(financeApiProvider) != api) {
                            return;
                          }
                          ref.invalidate(paymentSourcesProvider);
                        },
                  icon: const Icon(Icons.point_of_sale_outlined),
                  label: const Text('Кассовые смены'),
                ),
                IconButton(
                  tooltip: 'Обновить источники',
                  onPressed: busy || result.isLoading
                      ? null
                      : () => ref.invalidate(paymentSourcesProvider),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
