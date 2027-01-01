import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/cashier_detail_models.dart';
import '../../providers/connectivity_provider.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../utils/money_format.dart' show formatDateRu;
import '../finance_api.dart';
import '../finance_sync.dart';
import 'receipt_ui.dart';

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
  bool serverPaused = false;

  @override
  bool build() {
    ref.watch(cashierSessionProvider);
    serverPaused = false;
    ref.listen(_sourceReviewProvider, (_, review) {
      state = serverPaused || review;
    });
    return ref.read(_sourceReviewProvider);
  }

  void updateFrom(Map data) {
    if (data['enabled'] is bool) {
      serverPaused = data['enabled'] == false;
      state = serverPaused || ref.read(_sourceReviewProvider);
    }
  }
}

// Панель сверяет cashierPausedProvider перед любой отправкой, включая
// горячую клавишу. Подтверждение нового выбора не снимает паузу организации.
class _SourceReview extends Notifier<bool> {
  Object? _owner;

  @override
  bool build() {
    ref.watch(financeApiProvider);
    return false;
  }

  void requireCheck(Object owner) {
    _owner = owner;
    state = true;
  }

  void clear([Object? owner]) {
    if (!ref.mounted || owner != null && !identical(_owner, owner)) return;
    _owner = null;
    state = false;
  }
}

final _sourceReviewProvider = NotifierProvider<_SourceReview, bool>(
  _SourceReview.new,
);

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

  int _read = 0;

  void select(int? id) {
    _read++;
    state = id;
  }

  // Старый ответ из другой вкладки не должен вернуть закрытую смену.
  // Снимки без сети не являются подтверждением номера смены.
  void Function(Map data) startRead() {
    final read = ++_read;
    return (data) {
      if (ref.mounted && read == _read) confirm(data);
    };
  }

  void confirm(Map data) {
    // Только свою действующую смену кассир может закрыть. В списке
    // также видны чужие смены и смены, которые ещё предстоит принять.
    bool own(Map row) =>
        row['can_close'] == true && row['status'] == 'open' && row['id'] is int;
    final shifts = data['shifts'];
    if (shifts is List) {
      final active = shifts.whereType<Map>().where(own);
      select(active.length == 1 ? active.single['id'] as int : null);
    } else if (own(data)) {
      select(data['id'] as int);
    } else if (data['id'] == state && data['can_close'] == false) {
      select(null);
    }
  }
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
    this.cashierName,
    this.shifts = const {},
    this.banks = const {},
    this.shiftAccounts = const {},
    this.transfers = const [],
    this.today,
    this.firstPayment = false,
  });

  final String? cashierName;
  final Map<int, String> shifts;
  final Map<int, String> banks;
  final Map<int, int?> shiftAccounts;
  final List<PaymentAllocation> transfers;
  final String? today;
  final bool firstPayment;

  factory PaymentSources.fromJson(Map data) {
    Map<int, String> names(String key) => {
      for (final item in data[key] as List)
        item['id'] as int: item['name'] as String,
    };
    return PaymentSources(
      cashierName: data['cashier_name'] as String?,
      shifts: {
        for (final item in data['shifts'] as List)
          item['id'] as int: [
            item['name'],
            if (item['register'] != null) 'Аппарат ${item['register']}',
          ].join(' · '),
      },
      banks: names('banks'),
      shiftAccounts: {
        for (final item in data['shifts'] as List)
          item['id'] as int: item['account_id'] as int?,
      },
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
  if (financeIsOffline(api) || financeSyncFor(api)?.denied == true) {
    throw StateError('Источники оплаты недоступны');
  }
  final data = await api.getFresh('/receipts/sources') as Map;
  if (!ref.mounted ||
      financeIsOffline(api) ||
      financeSyncFor(api)?.denied == true) {
    throw StateError('Источники оплаты недоступны');
  }
  final sources = PaymentSources.fromJson(data);
  ref.read(cashierPausedProvider.notifier).updateFrom(data);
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

class PaymentSourcePicker extends ConsumerStatefulWidget {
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
  ConsumerState<PaymentSourcePicker> createState() =>
      _PaymentSourcePickerState();
}

class _PaymentSourcePickerState extends ConsumerState<PaymentSourcePicker>
    with FinanceLiveState<PaymentSourcePicker> {
  PaymentSources? _previous;
  final _owner = Object();
  late final _SourceReview _review;

  @override
  void initState() {
    super.initState();
    _review = ref.read(_sourceReviewProvider.notifier);
  }

  @override
  void dispose() {
    // Riverpod запрещает менять соседний виджет внутри dispose.
    Future.microtask(() => _review.clear(_owner));
    super.dispose();
  }

  Future<void> _refresh(FinanceApi api) async {
    if (ref.read(isOfflineProvider)) return;
    final previous = _previous;
    final next = await ref.refresh(paymentSourcesProvider.future);
    if (!mounted ||
        ref.read(financeApiProvider) != api ||
        ref.read(isOfflineProvider) ||
        financeIsOffline(api) ||
        !identical(ref.read(paymentSourcesProvider).asData?.value, next)) {
      return;
    }
    _previous = next;
    if (previous == null ||
        ref.read(cashierPausedProvider.notifier).serverPaused) {
      return;
    }
    final changed = widget.allocation != null
        ? !next.transfers.contains(widget.allocation)
        : widget.bank
        ? !mapEquals(previous.banks, next.banks)
        : !mapEquals(previous.shifts, next.shifts) ||
              !mapEquals(previous.shiftAccounts, next.shiftAccounts);
    if (changed ||
        previous.firstPayment != next.firstPayment ||
        previous.today != next.today) {
      _review.requireCheck(_owner);
    }
  }

  @override
  Widget build(BuildContext context) {
    final PaymentSourcePicker(
      :bank,
      :selected,
      :onSelect,
      :busy,
      :paymentDate,
      :allocation,
      :onAllocate,
    ) = widget;
    final api = ref.watch(financeApiProvider);
    watchFinance(api, () => _refresh(api));
    final result = ref.watch(paymentSourcesProvider);
    final offline = ref.watch(isOfflineProvider);
    ref.listen(isOfflineProvider, (_, offline) {
      if (offline) _review.clear(_owner);
    });
    final review = ref.watch(_sourceReviewProvider);
    ref.watch(cashierPausedProvider);
    if (!offline && !result.isLoading && result.asData != null) {
      _previous = result.asData!.value;
    }
    if (ref.read(cashierPausedProvider.notifier).serverPaused) {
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
        spacing: 8,
        children: [
          ReceiptLabel(
            current != null
                ? 'Перенос оплаты'
                : bank
                ? 'Безналичная оплата'
                : 'Наличные',
            tone: current != null
                ? ReceiptTone.info
                : bank
                ? ReceiptTone.bank
                : ReceiptTone.cash,
            icon: current != null ? Icons.swap_horiz : null,
          ),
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
                itemHeight: null,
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
          if (!bank && current == null && data?.cashierName != null)
            Text('Кассир · ${data!.cashierName}'),
          if (!bank &&
              current == null &&
              selected != null &&
              options.containsKey(selected))
            Text('Касса · ${options[selected]}'),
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
                  : 'Нет открытой смены. Откройте её в «Кассовых сменах». Без смены сумма попадёт в кассу только после сверки.',
            )
          else
            DropdownButtonFormField<int>(
              key: ValueKey((bank, selected)),
              initialValue: options.containsKey(selected) ? selected : null,
              isExpanded: true,
              itemHeight: null,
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
          if (review) ...[
            Text(
              'Источники оплаты изменились. Проверьте кассу, счёт или чек для переноса. Введённые суммы сохранены.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(
              key: const Key('cashier_confirm_sources'),
              onPressed:
                  busy ||
                      offline ||
                      result.isLoading ||
                      data == null ||
                      stale ||
                      financeIsOffline(api) ||
                      financeSyncFor(api)?.denied == true ||
                      (current == null &&
                          options.isNotEmpty &&
                          !options.containsKey(selected))
                  ? null
                  : () {
                      if (!ref.read(paymentSourcesProvider).isLoading &&
                          identical(
                            ref.read(paymentSourcesProvider).asData?.value,
                            data,
                          ) &&
                          !financeIsOffline(api) &&
                          financeSyncFor(api)?.denied != true) {
                        _review.clear();
                      }
                    },
              child: const Text('Выбор проверен'),
            ),
          ],
          if (bank)
            const ReceiptHint(
              'Бухгалтер сверит оплату с выпиской. Наличные не изменятся. '
              'Для подтверждения откройте «Чек» → «Карточка оплаты».',
              icon: Icons.account_balance_outlined,
              tone: ReceiptTone.bank,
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
              spacing: 10,
              runSpacing: 8,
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
                TextButton.icon(
                  label: const Text('Обновить'),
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
