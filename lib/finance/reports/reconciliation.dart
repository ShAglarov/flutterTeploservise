part of 'screens.dart';

class _Reconciliation extends StatelessWidget {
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
      const Text('Для сверки подтвердите начальный остаток.')
    else if (data is _Check &&
        data.difference == 0 &&
        data.accounts.any((a) => a.difference != 0))
      const Text(
        'Итог сходится только за счёт взаимной компенсации расхождений.',
      )
    else if (data.difference == 0)
      const Text('Текущий остаток сходится с журналом.')
    else
      _Amount(
        'Расхождение с журналом',
        data.difference,
        signed: true,
        strong: true,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final check = report.check;
    final mismatched = check.accounts
        .where((a) => a.difference != null && a.difference != 0)
        .length;
    final missing = check.accounts.where((a) => a.openingDate == null).length;
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: _Panel(
            title: 'Сверка остатков',
            children: [
              if (report.privacyNote case final note?) Text(note),
              if (check.filtered)
                const Text(
                  'Здесь учтены все движения по выбранным счетам за период. Фильтры по операциям не применяются.',
                ),
              if (check.accounts.isEmpty)
                const Text('Нет счетов для сверки.')
              else ...[
                ..._balances(check),
                if (mismatched > 0)
                  Text('Счетов с расхождениями · $mismatched'),
                if (missing > 0) Text('Без начального остатка · $missing'),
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
            children: [
              _Amount('Ожидают сверки · ${check.pending}', check.pendingAmount),
              _Amount('Расхождения · ${check.conflicts}', check.conflictAmount),
              if (check.undated > 0)
                _Amount(
                  'Без даты, вне периода · ${check.undated}',
                  check.undatedAmount,
                ),
              const Text(
                'Показаны несверенные остатки без учёта знака. Они не входят в обороты.',
              ),
              if (rights.hasPermission('finance.reconcile'))
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).pushNamed('/finance/bank'),
                  child: const Text('Открыть сверку банка'),
                ),
            ],
          ),
        ),
        SliverList.builder(
          itemCount: check.accounts.length,
          itemBuilder: (context, index) {
            final account = check.accounts[index];
            return _Panel(
              title: account.name,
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
                TextButton(
                  onPressed: () => drill({'account_id': account.id}),
                  child: Text(
                    check.filtered ? 'Операции с фильтрами' : 'Операции счёта',
                  ),
                ),
              ],
            );
          },
        ),
        SliverToBoxAdapter(
          child: Wrap(
            alignment: WrapAlignment.center,
            children: [
              if (_PurchaseReport.canRead(rights))
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _Scoped(
                        api,
                        _PurchaseReport(
                          api: api,
                          query: report.query,
                          report: report,
                        ),
                      ),
                    ),
                  ),
                  child: const Text('Смета и факт закупок'),
                ),
              if (_canReadPayroll(rights))
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).pushNamed('/finance/payroll'),
                  child: const Text('Расчёты с сотрудниками'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
