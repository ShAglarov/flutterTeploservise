import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/permission_service.dart';
import '../utils/money_format.dart' show formatDateRu;
import 'cash_read_recovery.dart';
import 'finance_api.dart';
import 'finance_sync.dart';
import 'finance_widgets.dart';
import 'receipts/receipt_ui.dart';
import 'route_arguments.dart';

typedef CashJournalTarget = ({int desk, FinancePeriod period});

typedef _Row = Map<String, dynamic>;
typedef _Choice = ({int bank, int? desk, int revision, String label});

const _routing = '/cash-desks/routing';
const _summary = '/cash-desks/summary';
const _separate = 'Банковская касса';

class CashDesksScreen extends ConsumerStatefulWidget {
  const CashDesksScreen({super.key, this.settings = false, this.initial});

  final bool settings;
  final FinancePeriod? initial;

  @override
  ConsumerState<CashDesksScreen> createState() => _CashDesksState();
}

class _CashDesksState extends ConsumerState<CashDesksScreen>
    with FinanceLiveState<CashDesksScreen>, CashReadRecovery<CashDesksScreen> {
  late final FinanceApi api = ref.read(financeApiProvider);
  _Row? data;
  late FinancePeriod? period = widget.initial;
  _Choice? choice;
  String? error;
  bool busy = false;
  bool queued = false;
  bool saving = false;
  int readId = 0;

  String get path => widget.settings ? _routing : _summary;
  List<String> get keys => [financeReadKey(path, query: period?.filters)];
  bool get offline =>
      financeIsOffline(api) || financeSyncFor(api)?.snapshotFor(keys) != null;
  bool get active =>
      mounted &&
      identical(ref.read(financeApiProvider), api) &&
      financeSyncFor(api)?.denied != true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool recovered = false}) async {
    if (!active) return;
    if (saving || (busy && !recovered)) {
      queued = true;
      return;
    }
    queued = false;
    final id = ++readId;
    setState(() => busy = true);
    try {
      final result = await api.get(path, query: period?.filters);
      if (!active || id != readId) return;
      setState(() {
        data = _Row.from(result as Map);
        error = null;
      });
    } catch (e) {
      if (active && id == readId) setState(() => error = financeError(e));
    } finally {
      if (id == readId) finish();
    }
  }

  void finish() {
    if (!active) return;
    setState(() => busy = saving = false);
    if (queued) {
      queued = false;
      load();
    }
  }

  Future<void> save(_Choice change) async {
    if (!active ||
        busy ||
        offline ||
        error != null ||
        data?['revision'] != change.revision) {
      return;
    }
    setState(() => busy = saving = true);
    try {
      final result = await api.put(_routing, {
        'organization_id': data!['organization_id'],
        'revision': change.revision,
        'bank_id': change.bank,
        'desk_id': change.desk,
      });
      if (!mounted || !active) return;
      final updated = _Row.from(result as Map);
      final bank = (updated['accounts'] as List)
          .whereType<Map>()
          .where((a) => a['id'] == change.bank)
          .firstOrNull;
      if (updated['organization_id'] != data!['organization_id'] ||
          bank == null ||
          bank['desk_id'] != change.desk ||
          bank['needs_review'] == true) {
        throw const FormatException();
      }
      setState(() {
        data = updated;
        choice = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Настройка сохранена для новых поступлений'),
        ),
      );
    } catch (e) {
      if (active) setState(() => error = financeError(e));
    } finally {
      finish();
    }
  }

  Future<void> navigate(String target, [Object? id]) async {
    await Navigator.of(context).pushNamed(target, arguments: id);
    if (active) await load();
  }

  void dates(FinancePeriod? next) {
    if (!active || busy) return;
    setState(() {
      period = next;
      data = null;
      error = null;
    });
    load();
  }

  Future<void> selectPeriod(_Row row) async {
    final today = DateTime.parse(row['today']);
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: today,
      currentDate: today,
      initialDateRange: DateTimeRange(
        start: DateTime.parse(row['from_date']),
        end: DateTime.parse(row['to_date']),
      ),
      helpText: 'Период до 366 дней',
      saveText: 'Показать',
    );
    if (!mounted || !active || selected == null) return;
    if (DateUtils.dateOnly(
          selected.end,
        ).difference(DateUtils.dateOnly(selected.start)).inDays >
        365) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Выберите не более 366 дней')),
      );
      return;
    }
    dates(FinancePeriod.range(selected.start, selected.end));
  }

  @override
  Widget build(BuildContext context) {
    watchCashReads(api, (recovered) => load(recovered: recovered));
    final rights = ref.watch(permissionStateProvider);
    final sync = financeSyncFor(api);
    Widget content() => Scaffold(
      appBar: AppBar(
        title: Text(widget.settings ? 'Поступления банка' : 'Кассы и кассиры'),
        actions: [
          IconButton(
            onPressed: busy ? null : load,
            tooltip: 'Обновить',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: RefreshIndicator(
              onRefresh: load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(14),
                children: [
                  FinanceSyncBar(api: api, keys: keys),
                  if (busy) const LinearProgressIndicator(),
                  if (error != null)
                    FinancePanel(
                      spacing: 8,
                      children: [
                        Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        if (data != null)
                          const Text(
                            'Данные могли измениться. Обновите список.',
                          ),
                        OutlinedButton(
                          onPressed: busy ? null : load,
                          child: const Text('Повторить'),
                        ),
                        if (data == null && period != null)
                          TextButton(
                            onPressed: busy ? null : () => dates(null),
                            child: const Text('Текущий месяц'),
                          ),
                      ],
                    ),
                  if (data case final row?)
                    if (widget.settings)
                      ...settings(row)
                    else
                      ...summary(row, rights.hasPermission('finance.manage')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (sync == null) return content();
    return ListenableBuilder(listenable: sync, builder: (_, _) => content());
  }

  Widget get accounts => OutlinedButton(
    onPressed: saving ? null : () => navigate('/finance/accounts'),
    child: const FinanceButtonLabel(
      Icons.point_of_sale_rounded,
      'Кассы и счета',
    ),
  );

  List<Widget> settings(_Row row) {
    final all = (row['accounts'] as List).cast<_Row>();
    final banks = all.where((a) => a['kind'] == 'bank');
    final options = <int?, String>{
      null: _separate,
      for (final a in all)
        if (a['kind'] == 'cash' && a['ready'] == true)
          a['id']: [a['name'], ?a['register']].join(' · '),
    };
    final change = choice;
    final outdated =
        change != null &&
        (row['revision'] != change.revision ||
            options[change.desk] != change.label ||
            !banks.any((b) => b['id'] == change.bank));
    final disabled = busy || offline || error != null;
    return [
      const FinancePanel(
        spacing: 8,
        children: [
          ReceiptLabel(
            'Где показать безналичную оплату',
            tone: ReceiptTone.bank,
          ),
          Text(
            'По умолчанию поступления с расчётных счетов собраны в «Банковской кассе». Можно показывать их рядом с нужной кассой.',
          ),
          Text(
            'Деньги остаются на счёте. Они не увеличивают наличные и выручку кассира. Настройка действует с момента проведения новых записей в журнале. Возврат следует за исходной оплатой.',
          ),
        ],
      ),
      if (offline)
        const Text(
          'Чтобы изменить правило, подключитесь к сети и обновите данные.',
        ),
      if (outdated)
        FinancePanel(
          children: [
            const Text(
              'Счета или настройки изменились. Проверьте выбор заново.',
            ),
            TextButton(
              onPressed: saving ? null : () => setState(() => choice = null),
              child: const Text('Сбросить выбор'),
            ),
          ],
        ),
      for (final bank in banks)
        FinancePanel(
          spacing: 10,
          children: [
            ReceiptLabel(bank['name'], tone: ReceiptTone.bank),
            Text('Сейчас · ${options[bank['desk_id']] ?? _separate}'),
            if (bank['needs_review'] == true)
              const Text(
                'Прежняя касса недоступна. Новые поступления идут в банковскую кассу. Выберите правило заново.',
              ),
            if (bank['ready'] != true)
              const Text(
                'Для проведения поступлений подтвердите начальный остаток счёта.',
              ),
            if (change == null || change.bank == bank['id'] && !outdated)
              for (final option in options.entries)
                OutlinedButton(
                  onPressed:
                      disabled ||
                          bank['desk_id'] == option.key &&
                              bank['needs_review'] != true
                      ? null
                      : () => setState(
                          () => choice = (
                            bank: bank['id'] as int,
                            desk: option.key,
                            revision: row['revision'] as int,
                            label: option.value,
                          ),
                        ),
                  child: FinanceButtonLabel(
                    change != null && change.desk == option.key
                        ? Icons.check_circle_rounded
                        : option.key == null
                        ? Icons.account_balance_outlined
                        : Icons.point_of_sale_rounded,
                    option.value,
                  ),
                ),
            if (change != null && !outdated && change.bank == bank['id']) ...[
              Text('Новые поступления · ${change.label}'),
              FilledButton(
                onPressed: disabled ? null : () => save(change),
                child: const Text('Сохранить выбор'),
              ),
              TextButton(
                onPressed: saving ? null : () => setState(() => choice = null),
                child: const Text('Отмена'),
              ),
            ],
          ],
        ),
      if (banks.isEmpty || options.length == 1)
        const Text(
          'Добавьте расчётный счёт с реквизитами из выписки и нужные кассы в разделе «Кассы и счета». Подтвердите начальные остатки.',
        ),
      accounts,
    ];
  }

  List<Widget> summary(_Row row, bool manager) {
    final today = DateTime.parse(row['today']);
    final desks = (row['desks'] as List).cast<_Row>();
    return [
      FinancePanel(
        spacing: 8,
        children: [
          OutlinedButton(
            onPressed: busy ? null : () => selectPeriod(row),
            child: FinanceButtonLabel(
              Icons.date_range_rounded,
              "${formatDateRu(row['from_date'])} — ${formatDateRu(row['to_date'])}",
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: busy
                    ? null
                    : () => dates(FinancePeriod.range(today, today)),
                child: const Text('Сегодня'),
              ),
              TextButton(
                onPressed: busy ? null : () => dates(null),
                child: const Text('Текущий месяц'),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => dates(
                        FinancePeriod.range(DateTime(today.year), today),
                      ),
                child: const Text('С начала года'),
              ),
            ],
          ),
          const Text(
            'По проведённым записям журнала. Переводы между кассами меняют остатки и не входят в доход.',
          ),
          if (row['payroll_hidden'] == true)
            const Text(
              'Выплаты сотрудникам исключены. По связанным кассам остатки скрыты.',
            ),
        ],
      ),
      if (desks.isEmpty)
        const Text('Добавьте по одной кассе на каждый аппарат.'),
      for (final desk in desks)
        FinancePanel(
          spacing: 8,
          children: [
            ReceiptLabel(desk['name'], tone: ReceiptTone.cash),
            if (desk['active'] != true) const Text('В архиве'),
            if (desk['register'] != null) Text('Аппарат · ${desk['register']}'),
            if (desk['since'] == null)
              const Text('Начальный остаток ещё не подтверждён.')
            else if ((desk['since'] as String).compareTo(row['from_date']) > 0)
              Text('Учёт с ${formatDateRu(desk['since'])}'),
            if (desk['opening_cents'] != null)
              amount(
                desk['since'] != null &&
                        (desk['since'] as String).compareTo(row['from_date']) >
                            0
                    ? 'При открытии'
                    : 'На начало',
                desk['opening_cents'],
              ),
            ...cashIncomeLines(desk),
            amount('Расходы', desk['expense_cents']),
            if (desk['refund_expense_cents'] != 0)
              amount('Возврат расходов', desk['refund_expense_cents']),
            amount('Переведено в кассу', desk['transfer_in_cents']),
            amount('Переведено из кассы', desk['transfer_out_cents']),
            if (desk['closing_cents'] != null)
              amount('Наличные на конец', desk['closing_cents'], bold: true),
            if ((desk['cashiers'] as List).isNotEmpty) ...[
              const Divider(),
              const Text('Оплаты жителей по кассирам за вычетом возвратов'),
              for (final cashier in desk['cashiers'])
                amount(
                  cashier['name'] ?? 'Кассир не установлен',
                  cashier['amount_cents'],
                ),
            ],
            if (desk['bank_income_cents'] != 0 ||
                desk['bank_refund_cents'] != 0) ...[
              const Divider(),
              const ReceiptLabel(
                'Безналично в отчёте кассы',
                tone: ReceiptTone.bank,
              ),
              ...bankLines(desk),
              amount(
                'Все поступления кассы за вычетом возвратов',
                // Gross credits minus reversals already include signed corrections.
                (desk['income_cents'] as int) -
                    (desk['refund_income_cents'] as int) +
                    (desk['bank_income_cents'] as int) -
                    (desk['bank_refund_cents'] as int),
                bold: true,
              ),
            ],
            TextButton(
              onPressed: () => navigate('/finance/journal', (
                desk: desk['id'] as int,
                period: FinancePeriod.range(
                  DateTime.parse(row['from_date']),
                  DateTime.parse(row['to_date']),
                ),
              )),
              child: const Text('Журнал наличных за период'),
            ),
          ],
        ),
      FinancePanel(
        spacing: 8,
        children: [
          const ReceiptLabel(_separate, tone: ReceiptTone.bank),
          const Text('Здесь поступления без привязки к наличной кассе.'),
          ...bankLines(row['separate_bank']),
          if (desks.any(
            (desk) =>
                desk['bank_income_cents'] != 0 ||
                desk['bank_refund_cents'] != 0,
          )) ...[
            const Divider(),
            const Text('Всего по банку, включая суммы в отчётах касс'),
            ...bankLines(row['bank_total']),
          ],
          if (manager)
            OutlinedButton(
              onPressed: () => navigate('/finance/bank-routing'),
              child: const FinanceButtonLabel(
                Icons.settings_outlined,
                'Настроить поступления банка',
              ),
            ),
        ],
      ),
      if (manager)
        const Text(
          'В разделе «Кассы и счета» укажите аппарат и ответственных. Перед приёмом наличных откройте смену. Для объединения закройте смены и переведите весь остаток из одной кассы в другую.',
        ),
      accounts,
    ];
  }

  List<Widget> cashIncomeLines(_Row desk) {
    // Older servers and saved snapshots combine cancellations with refunds.
    final split = desk['cash_movements'] as _Row?;
    final cash = split ?? desk;
    final correction = cash['correction_cents'] as int? ?? 0;
    return [
      amount(
        split == null ? 'Поступления и восстановления' : 'Наличные поступления',
        cash['income_cents'],
      ),
      if (correction != 0) amount('Исправления без выдачи', correction),
      if (cash['refund_income_cents'] != 0)
        amount(
          split == null ? 'Возвраты и отмены' : 'Возврат поступлений',
          cash['refund_income_cents'],
        ),
    ];
  }

  List<Widget> bankLines(_Row bank) => [
    amount('Поступило', bank['bank_income_cents']),
    amount('Возвращено', bank['bank_refund_cents']),
    amount(
      'За вычетом возвратов',
      (bank['bank_income_cents'] as int) - (bank['bank_refund_cents'] as int),
      bold: true,
    ),
  ];

  Widget amount(String label, int cents, {bool bold = false}) {
    final style = bold
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyMedium;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 8,
      children: [
        Text(label, style: style),
        Text(
          formatMoney(cents),
          style: style?.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
