import 'package:flutter/material.dart';

import '../cash_read_recovery.dart';
import '../finance_api.dart' show formatMoney, parseMoney;
import '../finance_sync.dart';
import 'api.dart';
import 'desk_updates.dart';
import 'form_status.dart';

/// Управление кассами и сменами без перехода к финансам УК.
class AccessSection extends StatelessWidget {
  const AccessSection({super.key, required this.scope});

  final AdvanceScope scope;

  @override
  Widget build(BuildContext context) {
    if (scope.purchase != null ||
        !const [
          'advance.manage',
          'advance.cash',
          'advance.bank',
          'advance.account',
        ].any(scope.can)) {
      return const SizedBox.shrink();
    }
    return _Desk(scope: scope, key: ObjectKey(scope.api));
  }
}

typedef _Row = Map<String, dynamic>;

List<_Row> _rows(dynamic value) =>
    (value as List? ?? const []).map((r) => _Row.from(r as Map)).toList();

String _failure(Object error) => error is AdvanceException
    ? error.message
    : 'Не удалось получить подтверждение. Обновите список.';

class _Desk extends StatefulWidget {
  const _Desk({super.key, required this.scope});
  final AdvanceScope scope;

  @override
  State<_Desk> createState() => _DeskState();
}

class _DeskState extends State<_Desk>
    with
        WidgetsBindingObserver,
        FinanceLiveState<_Desk>,
        CashReadRecovery<_Desk>,
        AdvanceDeskUpdates<_Desk> {
  late Future<_Row> _data = _load();
  AdvanceScope get scope => widget.scope;
  DialogRoute<_Row>? _dialog;
  bool _sending = false;

  @override
  void dispose() {
    final dialog = _dialog;
    if (dialog != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (dialog.isActive) dialog.navigator?.removeRoute(dialog);
      });
    }
    super.dispose();
  }

  Future<_Row> _load() async =>
      _Row.from(await scope.api.get('/access/desk') as Map);

  @override
  void didUpdateWidget(_Desk oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(scope.contextData, oldWidget.scope.contextData)) {
      _data = _load();
    }
  }

  @override
  Future<void> readDesk(bool recovered) async {
    if (_sending || _dialog != null) return;
    final pending = _load();
    setState(() {
      _data = pending;
    });
    try {
      await pending;
    } catch (_) {
      // The FutureBuilder renders this failure and removes prior balances.
    }
  }

  void _reload() {
    final fresh = _load();
    setState(() {
      _data = fresh;
    });
  }

  Future<void> _download(_Row count) async {
    try {
      await scope.api.save('/files/${count['file_id']}', count['file_name']);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_failure(error))));
      }
    }
  }

  Future<void> _edit(String verb, _Row entry, _Row data) async {
    if (_sending || _dialog != null) return;
    final original = scope;
    final route = DialogRoute<_Row>(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          _Action(scope: original, verb: verb, row: entry, data: data),
    );
    _dialog = route;
    final result = await Navigator.of(context).push(route);
    _dialog = null;
    if (!mounted || result == null || !identical(original.api, scope.api)) {
      return;
    }
    setState(() => _sending = true);
    try {
      await scope.command('access.$verb', result);
      if (mounted) {
        if (identical(original.contextData, scope.contextData)) _reload();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Операция зарегистрирована')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_failure(error))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _button(String verb, _Row row, _Row data) => OutlinedButton(
    onPressed: _sending ? null : () => _edit(verb, row, data),
    child: Text(_actions[verb]!),
  );

  Widget _account(_Row account, _Row data) {
    final count = account['count'] as _Row?;
    final shift = account['shift'] as _Row?;
    final cash = account['kind'] == 'cash';
    final assigned = account['assigned'] == true;
    final started = account['started'] == true;
    final manage = scope.can('advance.manage');
    final assignees = _rows(data['operators']?[account['kind']])
        .where(
          (p) => (account['assignee_ids'] as List? ?? []).contains(p['id']),
        )
        .map((p) => p['name'])
        .join(', ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              cash ? 'Касса' : 'Банковский счёт',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            Text(
              account['name'],
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (manage)
              Text(
                assignees.isEmpty
                    ? 'Ответственные не назначены'
                    : 'Ответственные — $assignees',
              ),
            if (shift != null)
              Text(
                "Открыта ваша смена № ${shift['shift_id']}. По учёту ${formatMoney(shift['expected_cents'])}",
              )
            else if (cash && assigned && started && account['can_open'] != true)
              const Text(
                'Проверьте открытую смену кассира или занятость кассы.',
              ),
            if (!started && count == null)
              const Text('Начальный остаток ещё не подтверждён.'),
            if (count != null) ...[
              Text(
                "К проверке на ${count['date']} — ${formatMoney(count['opening_cents'])}",
              ),
              Text(count['reason']),
              if (count['file_id'] != null)
                TextButton(
                  onPressed: () => _download(count),
                  child: const Text('Скачать выписку'),
                ),
              if (account['can_confirm'] != true)
                const Text(
                  'Подтвердить начальный остаток должен другой сотрудник.',
                ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (manage) _button('assign', account, data),
                if (account['can_count'] == true)
                  _button('count', account, data),
                if (account['can_confirm'] == true)
                  _button('confirm', account, data),
                if (account['can_open'] == true) _button('open', account, data),
                if (shift != null) _button('close', account, data),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    watchDesk(scope.api.deskUpdates);
    return _desk();
  }

  Widget _desk() => FutureBuilder<_Row>(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done &&
          !snapshot.hasData) {
        return const LinearProgressIndicator();
      }
      if (!snapshot.hasData) {
        return Column(
          children: [
            Text(_failure(snapshot.error!)),
            TextButton(onPressed: _reload, child: const Text('Повторить')),
          ],
        );
      }
      final data = snapshot.requireData;
      final rows = _rows(data['accounts']);
      final reviews = _rows(data['reviews']);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            children: [
              if (scope.can('advance.manage'))
                _button('create', const {}, data),
              TextButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh),
                label: const Text('Обновить'),
              ),
            ],
          ),
          if (scope.can('advance.manage'))
            const Text(
              'Назначения действуют в подотчёте. Права сотрудников меняются в карточке пользователя.',
            ),
          if (rows.isEmpty && reviews.isEmpty)
            const Text('Нет доступных касс, счетов или смен для сверки.'),
          for (final review in reviews)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("${review['name']} · смена № ${review['shift_id']}"),
                    Text("${review['cashier']} · ${review['reason']}"),
                    Text(
                      "По учёту ${formatMoney(review['expected_cents'])}. Фактически ${formatMoney(review['counted_cents'])}.",
                    ),
                    _button('review', review, data),
                  ],
                ),
              ),
            ),
          for (final row in rows) _account(row, data),
        ],
      );
    },
  );
}

const _actions = {
  'create': 'Добавить кассу или счёт',
  'assign': 'Назначить ответственных',
  'count': 'Указать начальный остаток',
  'confirm': 'Подтвердить остаток',
  'open': 'Открыть смену',
  'close': 'Закрыть смену',
  'review': 'Завершить сверку',
};

class _Action extends StatefulWidget {
  const _Action({
    required this.scope,
    required this.verb,
    required this.row,
    required this.data,
  });
  final AdvanceScope scope;
  final String verb;
  final _Row row;
  final _Row data;

  @override
  State<_Action> createState() => _ActionState();
}

class _ActionState extends State<_Action> with AdvanceEditor<_Action> {
  _Row get row => widget.row;
  _Row get data => widget.data;
  String get verb => widget.verb;
  late String kind = row['kind'] ?? 'cash';
  late final ids = (row['assignee_ids'] as List? ?? []).cast<int>().toSet();
  String name = '', reason = '';
  String? error;
  int? amount, reviewer, proof;
  bool uploading = false;
  bool get mismatch =>
      verb == 'close' &&
      amount != null &&
      amount != row['shift']['expected_cents'];
  bool get needsReason => verb != 'open' && (verb != 'close' || mismatch);
  bool get statement => verb == 'count' && kind == 'bank';
  List<_Row> get operators => _rows(data['operators']?[kind]);

  Future<void> _upload() async {
    setState(() => uploading = true);
    try {
      final id = await widget.scope.upload('bank');
      if (mounted && id != null) {
        setState(() {
          proof = id;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = _failure(e));
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  void _submit() {
    void warn(String message) => setState(() => error = message);
    if (verb == 'create' && name.isEmpty) return warn('Укажите название.');
    if ((verb == 'count' || verb == 'close') && amount == null) {
      return warn('Введите сумму в рублях и копейках, например 1250,50.');
    }
    if (statement && proof == null) return warn('Приложите выписку банка.');
    if (mismatch && reviewer == null) {
      return warn('Выберите бухгалтера для сверки.');
    }
    if (needsReason && reason.isEmpty) {
      return warn('Укажите основание операции.');
    }
    Navigator.pop(context, <String, dynamic>{
      if (verb == 'create') ...{'name': name, 'kind': kind},
      if (row['id'] != null) 'account_id': row['id'],
      if (verb == 'create' || verb == 'assign')
        'assignee_ids': operators
            .where((person) => ids.contains(person['id']))
            .map((p) => p['id'])
            .toList(),
      if (verb == 'review') 'shift_id': row['shift_id'],
      if (verb != 'open' && verb != 'close' && verb != 'create')
        'version': row['version'],
      if (verb == 'count') 'opening_cents': amount,
      if (verb == 'confirm') 'opening_cents': row['count']['opening_cents'],
      if (statement) 'file_id': proof,
      if (verb == 'close') ...{
        ...row['shift'] as _Row,
        'counted_cents': amount,
        if (mismatch) 'reviewer_id': reviewer,
      },
      if (needsReason) 'reason': reason,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
    title: Text(_actions[verb]!),
    content: SizedBox(
      width: 420,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (row['name'] != null) Text(row['name']),
          if (verb == 'create') ...[
            DropdownButtonFormField<String>(
              initialValue: kind,
              isExpanded: true,
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('Касса')),
                DropdownMenuItem(value: 'bank', child: Text('Банковский счёт')),
              ],
              onChanged: (v) => setState(() {
                kind = v!;
                ids.clear();
              }),
            ),
            TextField(
              maxLength: 150,
              decoration: const InputDecoration(labelText: 'Название'),
              onChanged: (v) => name = v.trim(),
            ),
          ],
          if (verb == 'create' || verb == 'assign') ...[
            const Text('Кто работает с подотчётом'),
            if (operators.isEmpty)
              Text(
                kind == 'cash'
                    ? 'Сначала назначьте сотруднику право кассира подотчёта.'
                    : 'Сначала назначьте право банковских перечислений.',
              ),
            for (final p in operators)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: ids.contains(p['id']),
                title: Text(p['name']),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    ids.add(p['id']);
                  } else {
                    ids.remove(p['id']);
                  }
                }),
              ),
          ],
          if (verb == 'close')
            Text(
              "По учёту ${formatMoney(row['shift']['expected_cents'])}. Пересчитайте наличные.",
            ),
          if (verb == 'count' || verb == 'close')
            TextField(
              decoration: const InputDecoration(
                labelText: 'Сумма, ₽',
                hintText: '0,00',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (v) => setState(() => amount = parseMoney(v)),
            ),
          if (statement)
            TextButton(
              onPressed: uploading ? null : _upload,
              child: Text(
                proof == null ? 'Приложить выписку' : 'Заменить выписку',
              ),
            ),
          if (verb == 'confirm')
            Text(
              "Сверьте с документом остаток ${formatMoney(row['count']['opening_cents'])}. После подтверждения изменить его нельзя.",
            ),
          if (verb == 'review')
            const Text('Решение зафиксируется в смене. Остаток не изменится.'),
          if (mismatch) ...[
            Text(
              "Расхождение ${formatMoney(amount! - (row['shift']['expected_cents'] as int))}",
            ),
            if (_rows(data['reviewers']).isEmpty)
              const Text(
                'Попросите администратора назначить другого бухгалтера для сверки.',
              )
            else
              DropdownButtonFormField<int>(
                initialValue: reviewer,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Бухгалтер'),
                items: [
                  for (final p in _rows(data['reviewers']))
                    DropdownMenuItem<int>(
                      value: p['id'],
                      child: Text(p['name'], overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => reviewer = v),
              ),
          ],
          if (needsReason)
            TextField(
              key: const ValueKey('access-reason'),
              minLines: 1,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: verb == 'review'
                    ? 'Решение'
                    : mismatch
                    ? 'Пояснение'
                    : 'Основание',
              ),
              onChanged: (v) => reason = v.trim(),
            ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: uploading ? null : () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      FilledButton(
        onPressed: uploading ? null : _submit,
        child: const Text('Подтвердить'),
      ),
    ],
  );
}
