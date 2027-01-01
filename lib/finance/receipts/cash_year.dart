part of 'screens.dart';

Map<int, String> _yearAccounts(_Row data) {
  final annual = data['year_accounts'];
  // Только старый API не возвращал отдельный список доступных касс.
  return {
    for (final item in _rows(annual ?? data['accounts']))
      if (item['id'] is int && item['name'] is String) item['id']: item['name'],
    if (annual == null)
      for (final shift in _rows(data['shifts']))
        if (shift['account_id'] is int && shift['name'] is String)
          shift['account_id']: shift['name'],
  };
}

class CashYearScreen extends ConsumerWidget {
  const CashYearScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(financeApiProvider);
    final rights = ref.watch(permissionStateProvider);
    if (!rights.isLoaded ||
        !const [
          'finance.cashier',
          'finance.read',
          'finance.reconcile',
        ].any(rights.hasPermission)) {
      return _unavailable();
    }
    return _CashYear(api, key: ObjectKey(api));
  }
}

/// Annual turnover is a read-only view over the same continuous cash account.
/// A null selection follows the organization's current year, even across midnight.
class _CashYear extends StatefulWidget {
  const _CashYear(this.api, {super.key});
  final FinanceApi api;
  @override
  State<_CashYear> createState() => _CashYearState();
}

class _CashYearState extends State<_CashYear> {
  int? account;
  int? selected;

  // Запоминаем только показанную кассу. Порядок справочника может
  // измениться, а ответ запроса, начатого до обрыва, может опоздать.
  int? displayed;
  int lookup = 0;

  void choose(int id) => setState(() {
    account = id;
    selected = null;
  });

  @override
  Widget build(BuildContext context) => _Page(
    key: ValueKey((account, selected)),
    api: widget.api,
    title: 'Касса за год',
    load: () async {
      final current = ++lookup;
      final requested = account ?? displayed;
      final year = selected;
      final directory = await widget.api.getFresh(_shiftPath) as _Row;
      // После восстановления связи уже мог прийти новый список назначений.
      if (!mounted ||
          current != lookup ||
          financeSyncFor(widget.api)?.denied == true) {
        return null;
      }
      final accounts = _yearAccounts(directory);
      if (accounts.isEmpty) return null;
      final chosen = requested ?? accounts.keys.first;
      if (!accounts.containsKey(chosen)) return (available: accounts);
      final result =
          await widget.api.getFresh(
                '/receipts/cash-year',
                query: {'account_id': chosen, 'year': ?year},
              )
              as _Row;
      if (result['account_id'] != chosen ||
          year != null && result['year'] != year) {
        throw StateError('Касса или период изменились');
      }
      return <String, dynamic>{...result, 'directory': accounts};
    },
    content: (value, reload) {
      if (value == null) {
        return ListView(
          padding: const EdgeInsets.all(14),
          children: const [
            ReceiptHint(
              'Нет доступных касс. Проверьте назначение кассира и начальные остатки в разделе «Кассы и счета».',
              icon: Icons.point_of_sale_outlined,
            ),
          ],
        );
      }
      if (value case (available: Map<int, String> choices)) {
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            FinanceSyncBar(api: widget.api),
            const ReceiptHint(
              'Выбранная касса больше недоступна. Выберите другую кассу для отчёта.',
              icon: Icons.point_of_sale_outlined,
            ),
            for (final entry in choices.entries)
              ListTile(
                title: Text(entry.value),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => choose(entry.key),
              ),
          ],
        );
      }
      final row = value as _Row;
      displayed = row['account_id'] as int;
      final accounts = row['directory'] as Map<int, String>;
      final int year = row['year'];
      final int current = row['current_year'];
      final int? first = row['first_year'];
      final bool restricted = row['restricted'] == true;
      return ListView(
        padding: const EdgeInsets.all(14),
        children: [
          FinanceSyncBar(api: widget.api),
          if (accounts.length > 1)
            DropdownButtonFormField<int>(
              decoration: const InputDecoration(labelText: 'Касса'),
              initialValue: row['account_id'],
              isExpanded: true,
              items: [
                for (final entry in accounts.entries)
                  DropdownMenuItem(
                    value: entry.key,
                    child: Text(entry.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (next) {
                if (next != null && next != row['account_id']) {
                  choose(next);
                }
              },
            )
          else
            _heading(context, row['name']),
          const SizedBox(height: 12),
          if (first == null)
            const ReceiptHint(
              'Начальный остаток ещё не подтверждён. Откройте «Касса и смены» и выберите «Пересчёт наличных».',
              icon: Icons.calculate_outlined,
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text('С начала $current года'),
                  selected: year == current,
                  onSelected: (_) => setState(() => selected = null),
                ),
                if (first < current)
                  ChoiceChip(
                    label: Text('${current - 1} год'),
                    selected: year == current - 1,
                    onSelected: (_) => setState(() => selected = current - 1),
                  ),
                if (first < current - 1)
                  PopupMenuButton<int>(
                    tooltip: 'Выбрать другой год',
                    onSelected: (y) => setState(() => selected = y),
                    itemBuilder: (_) => [
                      for (int i = current - 2; i >= first; i--)
                        PopupMenuItem(value: i, child: Text('$i год')),
                    ],
                    child: Chip(
                      avatar: const Icon(Icons.history),
                      label: Text(year < current - 1 ? '$year год' : 'Ранее'),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            _Panel(
              spacing: 10,
              children: [
                _heading(
                  context,
                  '${_stamp(row["from_date"])} – ${_stamp(row["to_date"])}',
                ),
                if (row['opening_cents'] != null)
                  _amount('На начало периода', row['opening_cents']),
                if (restricted)
                  const ReceiptHint(
                    'Часть сумм скрыта по правам доступа. Для полной сверки обратитесь к бухгалтеру.',
                    icon: Icons.visibility_off_outlined,
                  ),
                for (final (key, label) in const [
                  ('income_cents', 'Поступления наличными'),
                  ('refund_cents', 'Возвраты плательщикам'),
                  ('expense_cents', 'Расходы'),
                  ('expense_refund_cents', 'Возвраты расходов'),
                  ('correction_cents', 'Исправления'),
                  ('transfer_in_cents', 'Получено переводами'),
                  ('transfer_out_cents', 'Передано из кассы'),
                ])
                  if (row[key] != null) _amount(label, row[key]),
                const Divider(),
                if (row['closing_cents'] != null)
                  _amount(
                    year == current
                        ? 'Остаток на сегодня'
                        : 'Остаток на конец года',
                    row['closing_cents'],
                    bold: true,
                  ),
                if (year != current && row['balance_cents'] != null)
                  _amount('В кассе сегодня', row['balance_cents']),
              ],
            ),
          ],
          const SizedBox(height: 12),
          const _Panel(
            spacing: 10,
            children: [
              ReceiptLabel(
                'Как перейти в новый год',
                tone: ReceiptTone.cash,
                icon: Icons.calendar_month_outlined,
              ),
              Text(
                '1 января сборы за новый год начинаются с нуля. Деньги остаются в кассе, а чеки, долги и прошлые смены сохраняются.',
              ),
              Text(
                'В конце смены пересчитайте наличные и укажите фактическую сумму. Если вы сдаёте выручку, оформите «Свой перевод» в карточке смены.',
              ),
              Text(
                'В новой смене сверьте перенесённый остаток. Повторно вводить его как приход не нужно. Переводы по QR учитываются в банке.',
              ),
            ],
          ),
        ],
      );
    },
  );
}
