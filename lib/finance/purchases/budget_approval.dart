part of 'screens.dart';

/// Mirrors split_total for the preview. The server recomputes every share.
Map<int, int> _budgetShares(_Json order, int cents) {
  final rows = _rows(order['allocations']);
  if (rows.isEmpty) return {order['house_id']: cents};
  final parts = <int, int>{};
  final fractions = <({int id, int index, int fraction})>[];
  var extra = cents;
  for (final (index, row) in rows.indexed) {
    final id = row['house_id'] as int;
    final value = cents * (row['percent'] as int);
    parts[id] = value ~/ 100;
    extra -= value ~/ 100;
    fractions.add((id: id, index: index, fraction: value % 100));
  }
  fractions.sort(
    (a, b) => a.fraction == b.fraction
        ? a.index.compareTo(b.index)
        : b.fraction.compareTo(a.fraction),
  );
  for (final part in fractions.take(extra)) {
    parts[part.id] = parts[part.id]! + 1;
  }
  return parts;
}

class _ApprovalBudgets {
  _ApprovalBudgets(this.order) {
    for (final row in _rows(order['budget_options'])) {
      (_byHouse[row['house_id']] ??= []).add(row);
    }
    for (final entry in _byHouse.entries) {
      if (entry.value.length == 1) _chosen[entry.key] = entry.value.single;
    }
  }

  final _Json order;
  final _byHouse = <int, List<_Json>>{};
  final _chosen = <int, _Json>{};
  final _decisions = <int, _Json>{};
  bool get enabled => _byHouse.isNotEmpty;
  void clearDecisions() => _decisions.clear();

  List<_Json> payload(int limit) {
    final shares = _budgetShares(order, limit);
    final items = <_Json>[];
    for (final house in _byHouse.keys) {
      final row = _chosen[house];
      if (row == null) {
        throw const _Validation('Выберите статью бюджета для каждого дома.');
      }
      final excess = shares[house]! - (row['available_cents'] as int);
      final special = _decisions[house];
      if (excess > 0 && special?['excess_cents'] != excess) {
        throw const _Validation(
          'Для превышения нужно отдельное решение генерального директора.',
        );
      }
      items.add({
        'budget_id': row['id'],
        'version': row['version'],
        if (excess > 0) 'exception': special,
      });
    }
    return items;
  }

  Widget panel(
    BuildContext context,
    _Session session,
    int limit, {
    required bool enabled,
    required void Function(VoidCallback) update,
  }) {
    final shares = _budgetShares(order, limit);
    return _Section('Бюджет дома', [
      Text('Статья на дату потребности · ${_day(order['needed_on'])}'),
      for (final entry in _byHouse.entries) ...[
        Text(
          '${entry.value.first['house_name']} · ${formatMoney(shares[entry.key]!)}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        _Choice<int>(
          'Статья',
          _chosen[entry.key]?['id'],
          {for (final row in entry.value) row['id']: row['article']},
          (id) => update(() {
            _chosen[entry.key] = entry.value.firstWhere((r) => r['id'] == id);
            _decisions.remove(entry.key);
          }),
          key: ValueKey(('budget', entry.key)),
        ),
        if (_chosen[entry.key] case final row?)
          ..._details(
            context,
            session,
            row,
            shares[entry.key]!,
            enabled,
            update,
          ),
      ],
      const Text(
        'Бюджет ограничивает расходы по статье. Свободные деньги на счёте проверяются отдельно.',
      ),
    ], icon: Icons.account_balance_wallet_outlined);
  }

  List<Widget> _details(
    BuildContext context,
    _Session session,
    _Json row,
    int amount,
    bool enabled,
    void Function(VoidCallback) update,
  ) {
    final id = row['house_id'] as int;
    final free = row['available_cents'] as int;
    final decision = _decisions[id];
    final excess = amount - free;
    return [
      Text(
        'Версия ${row['version']} · ${_day(row['starts_on'])} – ${_day(row['ends_on'])}',
      ),
      Text(
        'Бюджет ${formatMoney(row['amount_cents'])} · свободно ${formatMoney(free)}',
      ),
      if (excess <= 0)
        _Hint('После согласования останется ${formatMoney(-excess)}.')
      else ...[
        _Hint('Превышение бюджета · ${formatMoney(excess)}', warning: true),
        if (row['can_exceed'] != true)
          const Text(
            'Передайте заявление генеральному директору для отдельного решения.',
          )
        else ...[
          if (decision != null)
            Text(
              '${decision['kind'] == 'emergency' ? 'Аварийное исключение' : 'Отдельное решение'} · ${decision['reason']}'
              "${decision['review_on'] == null ? '' : ' · разбор до ${_day(decision['review_on'])}'}",
            ),
          OutlinedButton.icon(
            onPressed: !enabled
                ? null
                : () async {
                    final result = await _open<_Json>(
                      context,
                      _Overrun(session, order, row, excess, decision),
                    );
                    if (context.mounted &&
                        result != null &&
                        identical(_chosen[id], row)) {
                      update(() => _decisions[id] = result);
                    }
                  },
            icon: const Icon(Icons.rule_rounded),
            label: Text(
              decision == null ? 'Рассмотреть превышение' : 'Изменить решение',
            ),
          ),
        ],
      ],
    ];
  }
}

/// Explicit second decision. It is submitted atomically with the approval.
/// Leaving this page never posts an operation or occupies part of a budget.
class _Overrun extends StatefulWidget {
  const _Overrun(
    this.session,
    this.order,
    this.row,
    this.excess,
    this.previous,
  );
  final _Session session;
  final _Json order;
  final _Json row;
  final int excess;
  final _Json? previous;

  @override
  State<_Overrun> createState() => _OverrunState();
}

class _OverrunState extends State<_Overrun> with FinanceLiveState<_Overrun> {
  late bool emergency = widget.previous?['kind'] == 'emergency';
  late String reason = widget.previous?['reason'] ?? '';
  late String? review = widget.previous?['review_on'];
  String? _notice;
  bool _denied = false;

  Future<void> _live() async {
    final api = widget.session.api;
    if (_budgetOffline(api)) {
      setState(() {});
      return;
    }
    try {
      final current = await widget.session.liveOrder(widget.order['id']);
      if (!mounted) return;
      final same =
          current['version'] == widget.order['version'] &&
          (current['actions'] as List?)?.contains('approve') == true &&
          _rows(current['budget_options']).any((r) => mapEquals(r, widget.row));
      setState(() {
        _notice = same
            ? null
            : 'Закупка или остаток бюджета изменились. Откройте карточку заново и проверьте сумму.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _denied = _mustHide(api, error);
        _notice = financeError(error);
      });
    }
  }

  Future<_Json> _accept() async {
    if (_budgetOffline(widget.session.api)) {
      throw const _Validation('Для решения нужна связь с сервером.');
    }
    if (reason.trim().isEmpty) {
      throw const _Validation('Объясните, почему нельзя отложить расход.');
    }
    if (emergency && review == null) {
      throw const _Validation('Назначьте дату разбора аварийной закупки.');
    }
    return {
      'kind': emergency ? 'emergency' : 'exception',
      'excess_cents': widget.excess,
      'reason': reason.trim(),
      'confirmed': true,
      if (emergency) 'review_on': review,
    };
  }

  @override
  Widget build(BuildContext context) {
    final api = widget.session.api;
    watchFinance(api, _live);
    if (_denied) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Доступ к закупке изменился.')),
      );
    }
    final row = widget.row;
    return _FormPage(
      'Отдельное решение',
      [
        FinanceSyncBar(api: api),
        if (_notice != null) _Hint(_notice!, warning: true),
        _Section(row['house_name'], [
          Text('${row['article']} · версия ${row['version']}'),
          _Hint('Сверх бюджета · ${formatMoney(widget.excess)}', warning: true),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Аварийные работы'),
            value: emergency,
            onChanged: (v) => setState(() => emergency = v),
          ),
          _Field('Причина превышения', reason, (v) => reason = v, lines: 3),
          if (emergency)
            _Date(
              'Разобрать до',
              review,
              (v) => setState(() => review = v),
              first: widget.order['today'] ?? widget.session.today,
            ),
          const Text(
            'Решение вступит в силу после согласования заявки. Оно не увеличивает остаток на счёте.',
          ),
        ], icon: Icons.rule_rounded),
      ],
      'Разрешить превышение',
      _budgetOffline(api) || _notice != null ? null : _accept,
    );
  }
}
