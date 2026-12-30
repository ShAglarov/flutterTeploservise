import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../finance_api.dart' show formatMoney, parseMoney;
import 'api.dart';
import 'form_status.dart';

part 'staff_editor.dart';

typedef _Row = Map<String, dynamic>;

List<_Row> _rows(dynamic value) =>
    (value as List? ?? const []).whereType<_Row>().toList();
String _name(_Row desk, int? id) =>
    _rows(desk['staff']).where((r) => r['id'] == id).firstOrNull?['name'] ??
    (id == null ? 'Не назначен' : 'Сотрудник № $id');
String _money(dynamic cents) => formatMoney((cents ?? 0) as int);
String _date(dynamic value) => value == null
    ? 'без срока'
    : value.toString().split('-').reversed.join('.');
String _contract(_Row r) =>
    '${r['kind'] == 'gph' ? 'ГПХ' : 'Штат'} № ${r['id']} · с ${_date(r['starts_on'])}${r['ends_on'] == null ? '' : ' до ${_date(r['ends_on'])}'}';
String _error(Object e) => e is AdvanceException
    ? e.message
    : 'Не удалось получить подтверждение. Проверьте соединение и обновите данные.';
String _session(AdvanceScope s) => [
  s.contextData['organization_id'],
  s.contextData['user_id'],
  s.contextData['rights'],
  s.purchase?['id'],
  identityHashCode(s.api),
].join('/');
const _rules = {
  'warn': 'Предупредить',
  'exception': 'Требовать решения',
  'block': 'Запретить',
};
const _days = {
  'report_days': 'На отчёт',
  'return_days': 'На возврат остатка',
  'check_days': 'На проверку',
  'approval_days': 'На утверждение',
  'settlement_days': 'На расчёт',
  'reminder_days': 'Напомнить за',
  'escalation_days': 'Сообщить руководителю через',
};
Widget _heading(BuildContext context, String title) => Text(
  title,
  style: Theme.of(
    context,
  ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
);
Widget _stack(List<Widget> children) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  spacing: 10,
  children: children,
);
Widget _box(List<Widget> children) => Card.filled(
  margin: EdgeInsets.zero,
  child: Padding(padding: const EdgeInsets.all(14), child: _stack(children)),
);
Widget _action(String label, IconData icon, VoidCallback? onTap) =>
    OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 19),
      label: Text(label),
    );

class StaffSection extends StatelessWidget {
  const StaffSection({super.key, required this.scope});
  final AdvanceScope scope;
  @override
  Widget build(BuildContext context) {
    final s = scope;
    if (s.purchase != null) {
      return _PermissionPanel(key: ValueKey(_session(s)), scope: s);
    }
    if (![
      'manage',
      'read',
      'account',
      'bank',
      'approve',
      'buy',
    ].any((k) => s.can('advance.$k'))) {
      return const SizedBox.shrink();
    }
    return _Desk(key: ValueKey(_session(s)), scope: s);
  }
}

class _PermissionPanel extends StatefulWidget {
  const _PermissionPanel({super.key, required this.scope});
  final AdvanceScope scope;
  @override
  State<_PermissionPanel> createState() => _PermissionPanelState();
}

class _PermissionPanelState extends State<_PermissionPanel> {
  bool editing = false;
  bool certifying = false;
  @override
  Widget build(BuildContext context) {
    final s = widget.scope, p = s.purchase!;
    final d = (p['panels']?['staff'] as _Row?) ?? {};
    final uid = s.contextData['user_id'];
    final self = uid == p['buyer_id'] || uid == p['author_id'];
    final allowed =
        s.can('advance.approve') && !self && d['can_approve'] == true;
    final debts = d['debts'] as _Row?;
    final hasDebt = (debts?['count'] ?? 0) > 0;
    final bank =
        d.containsKey('bank_ready') &&
        (s.state['method'] == 'bank' || p['data']?['method'] == 'bank');
    final canView =
        p['buyer_id'] is int &&
        (allowed ||
            s.can('advance.account') ||
            s.can('advance.read') ||
            (uid == p['buyer_id'] && s.can('advance.buy')));
    if (!s.can('advance.approve') && !canView && !bank && !hasDebt) {
      return const SizedBox.shrink();
    }
    return _box([
      _heading(context, 'Получатель и полномочия'),
      if (s.can('advance.approve') && !allowed)
        Text(
          self
              ? 'Передайте заявку другому согласующему. Автор и получатель не могут её утвердить.'
              : d['approval_hint'] ?? 'Проверьте срок и лимит полномочий.',
        ),
      if (bank)
        Text(
          d['bank_ready'] == true
              ? 'Счёт ${d['mask']} проверен'
              : 'Перевод недоступен. Проверьте правила и выбор счёта в разделе сотрудников.',
        ),
      if (s.can('advance.account') && d['nominees'] != null) ...[
        const Text(
          'Получатель — руководитель. Для разового назначения проверьте решение компетентного органа.',
        ),
        if (_rows(d['nominees']).isEmpty)
          const Text(
            'Нет независимого согласующего. Проверьте права сотрудников.',
          )
        else if (!certifying)
          _action(
            'Проверить решение',
            Icons.assignment_ind_outlined,
            () => setState(() => certifying = true),
          )
        else
          _Editor(
            scope: s,
            verb: 'resolution',
            data: const {},
            desk: d,
            close: (_) => setState(() => certifying = false),
          ),
      ],
      if (hasDebt) ...[
        Text(
          'Прежний подотчёт · ${_money(debts?['open_cents'])}\nПросрочено · ${_money(debts?['overdue_cents'])}',
        ),
        Text(switch (d['rule']) {
          'block' => 'Сначала нужно закрыть предыдущий аванс.',
          'exception' =>
            d['exception'] == true
                ? 'Руководитель разрешил исключение.'
                : 'Для выдачи требуется отдельное решение руководителя.',
          _ =>
            'Проверьте сроки прежних авансов. Правила разрешают новую выдачу.',
        }),
        if (allowed && d['can_except'] == true && d['rule'] == 'exception')
          if (!editing)
            _action(
              'Обосновать исключение',
              Icons.rule_outlined,
              () => setState(() => editing = true),
            )
          else
            _Editor(
              scope: s,
              verb: 'exception',
              data: const {},
              desk: const {},
              close: (_) => setState(() => editing = false),
            ),
      ],
      if (canView) StaffPersonButton(scope: s, userId: p['buyer_id']),
    ]);
  }
}

class _Desk extends StatefulWidget {
  const _Desk({super.key, required this.scope});
  final AdvanceScope scope;
  @override
  State<_Desk> createState() => _DeskState();
}

class _DeskState extends State<_Desk> {
  _Row? desk;
  String? error, edit, success;
  _Row source = {};
  String search = '';
  int ticket = 0;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_Desk old) {
    super.didUpdateWidget(old);
    if (old.scope.contextData != widget.scope.contextData) {
      _load();
    }
  }

  Future<void> _load() async {
    final current = ++ticket;
    busy = true;
    try {
      final res = await widget.scope.api.get('/staff/desk') as _Row;
      if (mounted && current == ticket) {
        setState(() {
          desk = res;
          error = null;
          busy = false;
        });
      }
    } catch (e) {
      if (mounted && current == ticket) {
        setState(() {
          error = _error(e);
          busy = false;
          if (e is AdvanceException && [401, 403, 404].contains(e.statusCode)) {
            desk = null;
            edit = null;
            source = {};
            success = null;
          }
        });
      }
    }
  }

  void _edit(String verb, _Row item) => setState(() {
    edit = verb;
    source = item;
    success = null;
  });
  void _close(bool saved) {
    setState(() {
      if (saved) {
        success = switch (edit) {
          'account' =>
            'Счёт выбран. Передайте реквизиты бухгалтеру для сверки.',
          'verify' => 'Счёт проверен.',
          'revoke' => 'Счёт отозван. Для переводов нужен новый выбор.',
          'authority' => 'Полномочия обновлены.',
          _ => 'Правила сохранены.',
        };
      }
      edit = null;
      source = {};
    });
    _load();
  }

  Widget _account(_Row r, {required bool own}) {
    final title = own ? 'Мой счёт' : _name(desk!, r['user_id']);
    final status = switch (r['status']) {
      'pending' => 'Ожидает проверки',
      'verified' => 'Проверен ${_date(r['verified_on'])}',
      'revoked' => 'Отозван',
      _ => 'Ещё не выбран',
    };
    return _box([
      _heading(context, title),
      Text([if (r['mask'] != null) r['mask'], status].join(' · ')),
      if (own)
        _action(
          r['mask'] == null ? 'Выбрать счёт' : 'Сменить счёт',
          Icons.account_balance_outlined,
          () => _edit('account', r),
        ),
      if (!own && r['can_verify'] == true && r['status'] == 'pending')
        _action(
          'Сверить по документу',
          Icons.fact_check_outlined,
          () => _edit('verify', r),
        ),
      if (r['mask'] != null && (own || r['can_verify'] == true))
        _action('Отозвать счёт', Icons.block, () => _edit('revoke', r)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scope, d = desk, uid = s.contextData['user_id'];
    final manager = s.can('advance.manage');
    final accounts = _rows(d?['accounts']);
    final own = accounts.where((r) => r['user_id'] == uid).firstOrNull;
    final others =
        accounts
            .where((r) => r['user_id'] != uid && r['status'] != 'revoked')
            .toList()
          ..sort((a, b) => a['status'].compareTo(b['status']));
    final policy = d?['policy'] as _Row?;
    final authorities = _rows(d?['authorities']);
    final people = _rows(
      d?['staff'],
    ).where((r) => r['personal'] == true && r['id'] != uid).toList();
    bool match(int id) => _name(d!, id).toLowerCase().contains(search);
    return _stack([
      _heading(context, 'Сотрудники и подотчёт'),
      if (error != null)
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      if (success != null) Text(success!),
      if (busy) const LinearProgressIndicator(),
      if (d != null && edit != null)
        _Editor(scope: s, verb: edit!, data: source, desk: d, close: _close)
      else ...[
        _action(
          'Обновить список',
          Icons.refresh,
          busy
              ? null
              : () => setState(() {
                  _load();
                }),
        ),
        if (d != null) ...[
          if (s.can('advance.buy') && d['bank_enabled'] == false)
            const Text('Организация отключила переводы на личные счета.'),
          if (s.can('advance.buy')) ...[
            StaffPersonButton(scope: s, userId: uid, label: 'Мой подотчёт'),
            _account(own ?? {'user_id': uid, 'version': 0}, own: true),
          ],
          if (policy != null && (manager || s.can('advance.read')))
            _box([
              _heading(context, 'Правила организации'),
              Text('Руководитель · ${_name(d, policy['director_id'])}'),
              if (policy['deputy_id'] != null)
                Text(
                  'Замещает · ${_name(d, policy['deputy_id'])}\n${_date(policy['starts_on'])} — ${_date(policy['ends_on'])} · до ${_money(policy['limit_cents'])}',
                ),
              if (policy['deputy_id'] != null && policy['delegated'] != true)
                const Text(
                  'Подтвердите замещение после изменения обычных закупок.',
                ),
              Text(
                'Открытый аванс · ${_rules[policy['open_rule']]}\nПросрочка · ${_rules[policy['overdue_rule']]}\nСверх бюджета · ${_rules[policy['budget_rule']]}',
              ),
              if (policy['version'] != 0)
                Text('Редакция ${policy['version']} · ${policy['basis']}'),
              Text(
                'Основание выдачи · ${policy['mode'] == 'application' ? 'Заявление' : 'Приказ'}\nПереводы · ${policy['bank_enabled'] == true ? 'Разрешены' : 'Отключены'}',
              ),
              if (policy['accounting'] == 'budget')
                const Text('Для бюджетного учёта нужны специальные формы.'),
              if (manager)
                _action(
                  'Настроить правила',
                  Icons.tune,
                  () => _edit('policy', policy),
                ),
            ]),
          if (manager)
            _action(
              'Назначить полномочия',
              Icons.person_add_alt,
              () => _edit('authority', {'version': 0}),
            ),
          if (people.isNotEmpty || authorities.isNotEmpty || others.isNotEmpty)
            TextField(
              decoration: const InputDecoration(
                labelText: 'Найти сотрудника',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => search = v.toLowerCase().trim()),
            ),
          if (s.can('advance.bank') || s.can('advance.account')) ...[
            _heading(context, 'Сверка счетов'),
            if (others.isEmpty)
              const Text('Выбранные сотрудниками счета появятся здесь.'),
            for (final r in others.where((r) => match(r['user_id'])))
              _account(r, own: false),
          ],
          if (authorities.isNotEmpty) ...[
            _heading(context, 'Полномочия'),
            for (final a in authorities.where((r) => match(r['user_id'])))
              _box([
                Text(
                  '${_name(d, a['user_id'])} · ${a['role'] == 'buyer' ? 'Получение' : 'Согласование'}',
                ),
                Text(
                  '${_date(a['starts_on'])} — ${_date(a['ends_on'])} · до ${_money(a['limit_cents'])}',
                ),
                if ((a['department'] ?? '') != '') Text(a['department']),
                if (a['contract_id'] != null)
                  Text('Договор № ${a['contract_id']}'),
                Text(a['basis']),
                if (a['active'] != true)
                  const Text('Прекращены')
                else if (a['ends_on'].compareTo(d['today']) < 0)
                  const Text('Срок истёк')
                else if (a['starts_on'].compareTo(d['today']) > 0)
                  const Text('Ещё не вступили в силу'),
                if (manager)
                  _action(
                    'Изменить полномочия',
                    Icons.edit_outlined,
                    () => _edit('authority', a),
                  ),
              ]),
          ],
          if (people.isNotEmpty) ...[
            _heading(context, 'Расчёты с сотрудниками'),
            for (final r in people.where((r) => match(r['id'])))
              StaffPersonButton(
                key: ValueKey(r['id']),
                scope: s,
                userId: r['id'],
                label: r['name'],
              ),
          ],
        ],
      ],
    ]);
  }
}

class StaffPersonButton extends StatelessWidget {
  const StaffPersonButton({
    super.key,
    required this.scope,
    required this.userId,
    this.label = 'Карточка сотрудника',
  });
  final AdvanceScope scope;
  final int userId;
  final String label;
  @override
  Widget build(BuildContext context) =>
      _Person(key: ValueKey('${_session(scope)}/$userId'), button: this);
}

class _Person extends StatefulWidget {
  const _Person({super.key, required this.button});
  final StaffPersonButton button;
  @override
  State<_Person> createState() => _PersonState();
}

class _PersonState extends State<_Person> {
  Future<_Row>? request;
  Future<_Row> _details() async =>
      await widget.button.scope.api.get('/staff/person/${widget.button.userId}')
          as _Row;
  @override
  void didUpdateWidget(_Person old) {
    super.didUpdateWidget(old);
    if (request != null &&
        old.button.scope.contextData != widget.button.scope.contextData) {
      request = _details();
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.button;
    return _stack([
      _action(
        b.label,
        request == null ? Icons.person_outline : Icons.expand_less,
        () => setState(() {
          request = request == null ? _details() : null;
        }),
      ),
      if (request != null)
        FutureBuilder<_Row>(
          future: request,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) return Text(_error(snapshot.error!));
            final d = snapshot.requireData;
            return _box([
              _heading(context, d['name']),
              for (final r in _rows(d['contracts'])) Text(_contract(r)),
              for (final e in const {
                'issued_cents': 'Выдано',
                'accepted_cents': 'Принято к отчёту',
                'returned_cents': 'Возвращено',
                'reimbursed_cents': 'Возмещено',
                'advance_cents': 'Осталось под отчётом',
                'reimbursement_cents': 'К возмещению',
                'disputed_cents': 'На рассмотрении',
                'balance_cents': 'Сальдо подотчёта',
                'payroll_cents': 'Начисления к выплате',
              }.entries)
                if (d[e.key] != null) Text('${e.value} · ${_money(d[e.key])}'),
              const Text(
                'Зарплата и подотчёт учитываются отдельно. Спорные расходы требуют решения.',
              ),
              for (final row in _rows(d['purchases'])) ...[
                const Divider(height: 1),
                Text(
                  'Под отчётом ${_money(row['advance_cents'])} · К возмещению ${_money(row['reimbursement_cents'])}',
                ),
                if (row['report_due'] != null)
                  Text('Отчёт до ${_date(row['report_due'])}'),
                if (row['return_due'] != null)
                  Text('Возврат до ${_date(row['return_due'])}'),
                if (row['id'] != b.scope.purchase?['id'])
                  _action(
                    'Заявка ${row['number'] ?? row['id']}',
                    Icons.open_in_new,
                    () async {
                      try {
                        await b.scope.open(row['id']);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.maybeOf(
                            context,
                          )?.showSnackBar(SnackBar(content: Text(_error(e))));
                        }
                      }
                      if (mounted && request != null) {
                        setState(() {
                          request = _details();
                        });
                      }
                    },
                  ),
              ],
            ]);
          },
        ),
    ]);
  }
}
