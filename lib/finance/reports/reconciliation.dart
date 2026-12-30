part of 'screens.dart';

class _Reconciliation extends StatefulWidget {
  const _Reconciliation(
    this.report, {
    required this.rights,
    required this.api,
    required this.drill,
  });
  final _Report report;
  final FinanceApi api;
  final PermissionSnapshot rights;
  final _Drill drill;

  @override
  State<_Reconciliation> createState() => _ReconciliationState();
}

class _ReconciliationState extends State<_Reconciliation> {
  bool _issuesOnly = false;

  bool _hasDifference(_Account account) =>
      account.difference != null && account.difference != 0;

  List<Widget> _balances(_Balance data) => [
    _Amount('На начало', data.opening),
    if (data.added != 0) _Amount('Старт новых счетов', data.added),
    _Amount('Изменение за период', data.change, signed: true),
    _Amount('На конец периода', data.closing, strong: true),
    const Divider(),
    _Amount('Сейчас', data.current),
    _Amount('Целевые средства сейчас', data.restricted),
    _Amount('Зарезервировано сейчас', data.reserved),
    if (data.difference == null)
      _Hint(
        'Для сверки подтвердите начальный остаток.',
        icon: Icons.pending_outlined,
        colour: _flowColour(context, false),
      )
    else if (data is _Check &&
        data.difference == 0 &&
        data.accounts.any((a) => a.difference != 0))
      _Hint(
        'Итог сходится только за счёт взаимной компенсации расхождений.',
        icon: Icons.error_outline_rounded,
        colour: _flowColour(context, false),
      )
    else if (data.difference == 0)
      _Hint(
        'Текущий остаток сходится с журналом.',
        icon: Icons.check_circle_outline_rounded,
        colour: _flowColour(context, true),
      )
    else
      _Amount(
        'Расхождение с журналом',
        data.difference,
        icon: Icons.error_outline_rounded,
        colour: _flowColour(context, false),
        signed: true,
        strong: true,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final check = report.check;
    final rights = widget.rights;
    final mismatched = check.accounts.where(_hasDifference).length;
    final issuesOnly = _issuesOnly && mismatched > 0;
    final accounts = [
      ...check.accounts.where(_hasDifference),
      if (!issuesOnly) ...check.accounts.where((a) => !_hasDifference(a)),
    ];
    final missing = check.accounts.where((a) => a.openingDate == null).length;
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: _Panel(
            title: 'Сверка остатков',
            icon: Icons.fact_check_outlined,
            children: [
              if (mismatched > 0) ...[
                Text(
                  'Счетов с расхождениями · $mismatched',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const _Hint(
                  'Откройте операции проблемного счёта и сравните их с выпиской.',
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _Action(
                    issuesOnly ? 'Все счета' : 'Только расхождения',
                    () => setState(() => _issuesOnly = !issuesOnly),
                    icon: Icons.filter_alt_outlined,
                    selected: issuesOnly,
                    hint: 'Отфильтровать список счетов, сохранив общий итог',
                  ),
                ),
              ],
              if (missing > 0) Text('Без начального остатка · $missing'),
              if (report.privacyNote case final note?)
                _Hint(note, icon: Icons.lock_outline_rounded),
              if (check.filtered)
                const Text(
                  'Здесь учтены все движения по выбранным счетам за период. Фильтры по операциям не применяются.',
                ),
              if (check.accounts.isEmpty)
                const _Hint(
                  'Нет счетов для сверки. Проверьте выбранный счёт и его тип в фильтрах.',
                )
              else ...[
                ..._balances(check),
                Text(
                  'Расхождение проверяется по всей истории счёта на текущий момент.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: _Panel(
            title: 'Банковские строки для проверки',
            icon: Icons.account_balance_outlined,
            children: [
              _Amount('Ожидают сверки · ${check.pending}', check.pendingAmount),
              _Amount('Расхождения · ${check.conflicts}', check.conflictAmount),
              if (check.undated > 0)
                _Amount(
                  'Без даты, вне периода · ${check.undated}',
                  check.undatedAmount,
                ),
              const _Hint(
                'Показаны несверенные остатки без учёта знака. Они не входят в обороты.',
              ),
              if (rights.hasPermission('finance.reconcile'))
                _Action(
                  'Открыть сверку банка',
                  () => Navigator.of(context).pushNamed('/finance/bank'),
                  icon: Icons.compare_arrows_rounded,
                  hint: 'Сопоставить строки выписки с операциями',
                ),
            ],
          ),
        ),
        SliverList.builder(
          itemCount: accounts.length,
          itemBuilder: (context, index) {
            final account = accounts[index];
            return _Panel(
              title: account.name,
              icon: account.kind == 'bank'
                  ? Icons.account_balance_outlined
                  : Icons.account_balance_wallet_outlined,
              children: [
                Text(_accountKinds[account.kind] ?? account.kind),
                Text(
                  account.openingDate == null
                      ? 'Начальный остаток не задан'
                      : 'Начало учёта ${_date(account.openingDate!)}',
                ),
                if (account.reconciled != null)
                  Text('Сверено по ${_date(account.reconciled!)}')
                else if (account.kind == 'bank')
                  const Text('Нет подтверждения по выписке'),
                ..._balances(account),
                const SizedBox(height: 8),
                _Action(
                  check.filtered ? 'Операции с фильтрами' : 'Операции счёта',
                  () => widget.drill({'account_id': account.id}),
                  icon: Icons.receipt_long_outlined,
                  hint: 'Открыть операции этого счёта за выбранный период',
                ),
              ],
            );
          },
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                if (_PurchaseReport.canRead(rights))
                  _Action(
                    'Смета и факт закупок',
                    () => _showPurchases(context, widget.api, report),
                    icon: Icons.shopping_bag_outlined,
                    hint: 'Сравнить сметы, лимиты и фактическую стоимость',
                  ),
                if (_canReadPayroll(rights))
                  _Action(
                    'Расчёты с сотрудниками',
                    () => Navigator.of(context).pushNamed('/finance/payroll'),
                    icon: Icons.people_outline_rounded,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
