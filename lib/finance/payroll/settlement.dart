part of 'screens.dart';

/// Состояние окончательного расчёта по одному договору. Подготовленные
/// выплаты уже входят в долг, ожидаемые акты пока не являются долгом.
class _Settlement extends StatelessWidget {
  const _Settlement(
    this.data,
    this.card, {
    required this.onVisit,
    this.closing = false,
  });

  final _Data data;
  final _Row card;
  final void Function(Widget) onVisit;
  final bool closing;

  @override
  Widget build(BuildContext context) {
    final payments = _rows(
      card['open_payments'],
    ).where((row) => const {'prepared', 'transit'}.contains(row['status']));
    final acts = _rows(card['periods']).where(
      (p) =>
          p['part'] == 'act' &&
          const {'waiting', 'partial', 'closed'}.contains(p['status']),
    );
    final finalReview =
        closing ||
        card['end_reason'] != null ||
        card['ends_on'] != null && data.today.compareTo(card['ends_on']) >= 0;
    if (!data.scope.report ||
        !finalReview && payments.isEmpty && acts.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        PayrollHeading(
          Icons.fact_check_outlined,
          finalReview ? 'Окончательный расчёт' : 'Незавершённые выплаты и акты',
          hint: payments.isEmpty && acts.isEmpty
              ? null
              : 'Откройте строку для проверки документа или статуса.',
        ),
        if (closing)
          _Totals({
            'Долг по договору': card['debt_cents'],
            'Из него подготовлено': card['reserved_cents'],
            'Доступно к выдаче': card['available_cents'],
            if (card['advance_cents'] > 0)
              'Предоплата к зачёту': card['advance_cents'],
            if (card['overpaid_cents'] > 0)
              'Переплата на проверку': card['overpaid_cents'],
          }),
        if (payments.isEmpty && acts.isEmpty)
          const Text('Незавершённых выплат и актов нет'),
        for (final payment in payments)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Выплата № ${payment['id']} · ведомость № ${payment['sheet_id']}',
            ),
            subtitle: Text(
              [
                if (payment['advance'] == true) 'Предоплата',
                payment['status'] == 'transit' ? 'В пути' : 'Подготовлено',
                formatMoney(payment['amount_cents']),
              ].join(' · '),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                onVisit(PayrollPaymentsScreen(paymentId: payment['id'])),
          ),
        for (final period in acts)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Приёмка ГПХ · ${_month(period['month'])}'),
            subtitle: Text(
              [
                _statuses[period['status']],
                period['gross_only'] == true
                    ? 'До удержаний'
                    : 'Ожидает приёмки',
                formatMoney(period['remaining_cents']),
              ].join(' · '),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                onVisit(_ReviewPage(data, card, periodId: period['id'])),
          ),
      ],
    );
  }
}

/// Перед завершением и после возврата из выплаты или приёмки перечитываем
/// договор. При смене прав старые суммы и версия не участвуют в подтверждении.
class _ReviewPage extends StatefulWidget {
  const _ReviewPage(this.data, this.card, {this.periodId});
  final _Data data;
  final _Row card;
  final int? periodId;

  @override
  State<_ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<_ReviewPage>
    with FinanceLiveState<_ReviewPage>, _PayrollRead<_ReviewPage, _Data> {
  bool _covered = false;
  final _draft = <String, dynamic>{};

  @override
  Future<_Data> _load() async {
    final scope = widget.data.scope;
    final result = await scope.api.get(
      '/payroll/cards',
      query: {'user_id': widget.card['user_id']},
    );
    return _Data(scope, result, userId: widget.card['user_id']);
  }

  Future<void> _visit(Widget page) async {
    _covered = true;
    try {
      await _open<void>(context, page);
    } finally {
      _covered = false;
      if (mounted) await _refresh(clear: widget.periodId == null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = widget.data.scope.api;
    watchFinance(api, () async {
      // A visible editor checks its baseline without replacing the draft.
      // A child route or file picker performs its own trailing read.
      if (!_covered &&
          ModalRoute.of(context)?.isCurrent != false &&
          (widget.periodId != null || _result == null)) {
        await _refresh();
      }
    });
    final data = _result;
    final card = data?.cards
        .where((row) => row['id'] == widget.card['id'])
        .firstOrNull;
    if (data == null ||
        card == null ||
        !data.scope.report ||
        _rows(card['terms']).isEmpty ||
        widget.periodId == null && !data.scope.manage) {
      return Scaffold(
        appBar: AppBar(),
        body: data == null
            ? _readState(api)
            : const Center(child: Text('Договор недоступен')),
      );
    }
    if (widget.periodId == null) {
      if (card['ends_on'] != null &&
          data.today.compareTo(card['ends_on']) >= 0) {
        return Scaffold(
          appBar: AppBar(title: const Text('Окончательный расчёт')),
          body: const Center(
            child: Text('Дата завершения уже наступила. Проверьте карточку.'),
          ),
        );
      }
      return _changeForm(
        data,
        card,
        _Change.end,
        draft: _draft,
        onVisit: _visit,
      );
    }
    final period = _rows(card['periods'])
        .where((p) => p['id'] == widget.periodId && p['part'] == 'act')
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Приёмка ГПХ')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            FinanceSyncBar(api: api, keys: [data.readKey]),
            _Panel([
              PayrollHeading(
                Icons.description_outlined,
                '${_person(card)} · ${_contractLabel(card)}',
              ),
              if (period != null)
                _period(
                  data,
                  card,
                  period,
                  _rows(card['accruals']),
                  onVisit: _visit,
                  onRefresh: _refresh,
                )
              else
                const Text('Период услуг недоступен'),
            ]),
          ],
        ),
      ),
    );
  }
}
