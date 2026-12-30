import 'dart:convert';

import 'package:flutter/material.dart';

import '../../utils/constants.dart';
import '../../services/tenant_service.dart';
import '../finance_api.dart' show formatMoney, parseMoney;
import '../finance_vault.dart';
import 'api.dart';
import 'form_status.dart';
import 'forms.dart' show openAdvanceForms;

part 'purchases_editor.dart';
part 'purchases_decision.dart';

typedef _Map = Map<String, dynamic>;
const _methods = {
  'cash': 'Наличные из кассы',
  'bank': 'Перевод на счёт',
  'personal': 'Согласовать личную покупку',
};
const _directions = {'uk': 'УК', 'rso': 'РСО', 'common': 'Общие расходы'};
const _why = {
  'return': 'Вернуть на доработку',
  'reject': 'Отказать',
  'cancel': 'Отменить заявку',
  'revoke': 'Отозвать поручение',
  'reissue': 'Перевыпустить бланк',
  'correct': 'Связанное исправление',
  'exception': 'Согласовать перерасход бюджета',
};

List<_Map> _list(Object? data) =>
    (data as List? ?? const []).map((r) => _Map.from(r as Map)).toList();
_Map _map(Object? value) => _Map.from((value as Map?) ?? const {});
_Map _panel(AdvanceScope s) => _map(s.purchase?['panels']?['purchases']);
String _day(Object? value) {
  final date = DateTime.tryParse('$value');
  if (date == null) return '—';
  return '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';
}

String _rub(int cents) =>
    '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';
String _money(dynamic cents) => formatMoney((cents as int?) ?? 0);
String _error(Object e) => e is AdvanceException
    ? e.message
    : 'Не удалось выполнить действие. Проверьте подключение и откройте актуальную заявку.';
void _check(bool ok, String message) {
  if (!ok) throw AdvanceException(message);
}

int _price(String raw) {
  final cents = parseMoney(raw);
  _check(
    cents != null && cents > 0 && cents <= 1000000000000,
    'Укажите сумму в рублях, например 300,50.',
  );
  return cents!;
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.icon, this.children, {super.key});
  final String title;
  final IconData icon;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          ...children,
        ],
      ),
    ),
  );
}

Widget _button(
  String label,
  IconData icon,
  VoidCallback? press, {
  bool primary = false,
}) => primary
    ? FilledButton.icon(onPressed: press, icon: Icon(icon), label: Text(label))
    : OutlinedButton.icon(
        onPressed: press,
        icon: Icon(icon),
        label: Text(label),
      );

Widget _field(
  String label,
  String initial,
  ValueChanged<String> onChanged, {
  String? hint,
  int lines = 1,
  bool number = false,
  Key? key,
}) => TextFormField(
  key: key,
  initialValue: initial,
  onChanged: onChanged,
  maxLines: lines,
  keyboardType: number
      ? const TextInputType.numberWithOptions(decimal: true)
      : null,
  decoration: InputDecoration(
    labelText: label,
    helperText: hint,
    helperMaxLines: 6,
    border: const OutlineInputBorder(),
  ),
);

Widget _pick<T>(
  String label,
  T? value,
  Map<T, String> values,
  ValueChanged<T> change, {
  String? hint,
}) => DropdownButtonFormField<T>(
  key: ValueKey((label, value)),
  initialValue: values.containsKey(value) ? value : null,
  isExpanded: true,
  isDense: false,
  itemHeight: null,
  decoration: InputDecoration(
    labelText: label,
    helperText: hint,
    helperMaxLines: 5,
  ),
  items: [
    for (final option in values.entries)
      DropdownMenuItem(
        value: option.key,
        child: Text(option.value, maxLines: 4, overflow: TextOverflow.ellipsis),
      ),
  ],
  onChanged: (v) {
    if (v != null) change(v);
  },
);

Widget _date(
  BuildContext context,
  String label,
  String? current,
  ValueChanged<String> change, {
  String? from,
  String? until,
}) => _button(
  '$label · ${_day(current)}',
  Icons.calendar_today_outlined,
  () async {
    final first = DateTime.tryParse('$from') ?? DateTime(2000);
    final last = DateTime.tryParse('$until') ?? DateTime(2100);
    final day = DateTime.tryParse('$current') ?? first;
    final picked = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate: day.isBefore(first)
          ? first
          : day.isAfter(last)
          ? last
          : day,
    );
    if (picked != null && context.mounted) {
      change(picked.toIso8601String().substring(0, 10));
    }
  },
);

class _Form extends StatefulWidget {
  const _Form(this.title, this.fields, this.label, this.submit, {this.info});
  final String title, label;
  final List<Widget> fields;
  final Future<void> Function()? submit;
  final String? info;
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> with AdvanceEditor<_Form> {
  bool busy = false;
  String? error;
  Future<void> send() async {
    if (busy || widget.submit == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.submit!();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = _error(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: LayoutBuilder(
              builder: (context, box) => Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.all(12),
                      child: AbsorbPointer(
                        absorbing: busy,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: widget.fields,
                        ),
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: box.maxHeight * .45),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: [
                          if (widget.info != null) Text(widget.info!),
                          if (error != null)
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                error!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          _button(
                            busy ? 'Отправляем…' : widget.label,
                            Icons.check_circle_outline,
                            busy || widget.submit == null ? null : send,
                            primary: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class PurchasesSection extends StatefulWidget {
  const PurchasesSection({super.key, required this.scope});
  final AdvanceScope scope;
  @override
  State<PurchasesSection> createState() => _PurchasesSectionState();
}

class _PurchasesSectionState extends State<PurchasesSection> {
  AdvanceScope get scope => widget.scope;
  Future<void> show(Widget page) async {
    final api = scope.api;
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    if (!mounted || api != scope.api || result == true) return;
    try {
      await scope.refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_error(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = scope;
    final p = s.purchase;
    if (p == null) {
      if (!s.can('advance.create') && !s.can('advance.manage')) {
        return const SizedBox.shrink();
      }
      final incident = s.contextData['incident_id'];
      return _Section(
        incident == null ? 'Мои заявки' : 'Инцидент № $incident',
        Icons.request_quote_outlined,
        [
          if (s.can('advance.create')) ...[
            Text(
              incident == null
                  ? 'Для хознужд укажите подразделение и статью. Для работ в доме выберите адрес.'
                  : 'Проверьте дом и добавьте позиции. Смета останется связана с инцидентом.',
            ),
            _button(
              incident == null ? 'Новая заявка' : 'Запросить деньги',
              Icons.add_circle_outline,
              () => show(_Editor(s)),
              primary: true,
            ),
          ],
          if (s.can('advance.manage') && incident == null)
            _button(
              'Продолжить нумерацию',
              Icons.pin_outlined,
              () => show(_Numbering(s)),
            ),
        ],
      );
    }
    final data = _map(p['data']), state = s.state, note = _map(p['statement']);
    final order = _map(state['order']), panel = _panel(s);
    final id = s.contextData['user_id'];
    final author = s.can('advance.create') && p['author_id'] == id;
    final buyer = s.can('advance.buy') && p['buyer_id'] == id;
    final manager =
        s.can('advance.approve') &&
        panel['can_approve'] == true &&
        id != p['author_id'] &&
        id != p['buyer_id'];
    final draft = const ['draft', 'returned', 'revoked'].contains(p['status']);
    final pending = p['status'] == 'submitted';
    final active = p['status'] == 'approved';
    final personal = data['method'] == 'personal';
    final signed = order['status'] == 'signed';
    final application = order['kind'] == 'statement';
    final batch = order['kind'] == 'batch';
    final waiting = state['awaiting_confirmation'] == true;
    final debt = _map(panel['debts']);
    final prices = panel['prices'] as List?;
    final history = _list(state['request_history']);
    void form(String code) => show(_Decision(s, code));
    Widget action(
      String code,
      String title,
      IconData icon, {
      bool primary = false,
    }) => _button(title, icon, () => form(code), primary: primary);
    void documents() => Navigator.of(context, rootNavigator: true).pushNamed(
      '/finance/advances/${p['id']}',
      arguments: {'section': 'forms'},
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          'Смета · ${_money(data['total_cents'])}',
          Icons.receipt_long_outlined,
          [
            Text('${data['purpose']}'),
            Text(
              [
                    data['address'],
                    data['object_name'],
                    data['article'],
                    if (p['incident_id'] != null)
                      'Инцидент № ${p['incident_id']}',
                  ]
                  .whereType<String>()
                  .where((s) => s.isNotEmpty)
                  .toSet()
                  .join(' · '),
            ),
            Text(
              'Получатель · ${data['buyer_name']}\n${_methods[data['method']]} · к ${_day(data['needed_on'])}',
            ),
            for (final (i, row) in _list(data['items']).indexed) ...[
              const Divider(height: 1),
              Text(
                '${row['name']} ${row['model'] ?? ''}\n${row['qty']} ${row['unit']} × ${_money(row['price_cents'])} = ${_money(row['amount_cents'])}',
              ),
              if ((row['note'] ?? '') != '') Text(row['note']),
              if (prices != null && i < prices.length && prices[i] != null)
                Text('Прежняя цена · ${_money(prices[i])}'),
            ],
            for (final part in _list(data['allocations']))
              Text(
                'Дом № ${part['house_id']} · ${part['percent']}% · ${_money(part['amount_cents'])}',
              ),
            if (debt.isNotEmpty)
              Text(
                'Другие авансы · ${_money(debt['open_cents'])}\nПросрочено · ${_money(debt['overdue_cents'])}',
              ),
            if (state['reason'] != null) Text('Причина · ${state['reason']}'),
            for (final other in _list(panel['similar']))
              _button(
                'Похожая заявка · ${other['title']}',
                Icons.content_copy,
                other['id'] == null ? null : () => s.open(other['id']),
              ),
            if (author && draft) ...[
              _button(
                'Изменить смету',
                Icons.edit_outlined,
                () => show(_Editor(s)),
              ),
              action(
                'submit',
                'Направить руководителю',
                Icons.send_outlined,
                primary: true,
              ),
            ],
            _button('Документы и печать', Icons.print_outlined, documents),
            if (author && (draft || pending))
              action('cancel', _why['cancel']!, Icons.cancel_outlined),
          ],
        ),
        if (pending && manager)
          _Section('Решение руководителя', Icons.assignment_turned_in_outlined, [
            Text(
              'По прежним ценам · ${_money(panel['recommended_cents'])}\nДругие резервы · ${_money(panel['reserved_cents'])}',
            ),
            for (final b in _list(panel['budgets']))
              Text(
                "${b['house_name']} · ${b['article']}\nСвободно ${_money(b['available_cents'])}",
              ),
            action(
              'approve',
              'Согласовать ${_money(data['total_cents'])}',
              Icons.task_alt,
              primary: true,
            ),
            action('return', _why['return']!, Icons.undo),
            action('reject', _why['reject']!, Icons.block),
          ]),
        if (pending && s.can('advance.approve') && !manager)
          Text(
            author || buyer
                ? 'Для своей заявки нужен другой согласующий.'
                : 'Проверьте срок, сумму и подразделение в полномочиях.',
          ),
        if (!draft &&
            (active || order.isNotEmpty || p['decision']?['actor_id'] != null))
          _Section(
            personal
                ? 'Личная покупка'
                : application
                ? 'Письменное заявление'
                : batch
                ? 'Сводный приказ'
                : 'Поручение',
            Icons.description_outlined,
            [
              if (order.isNotEmpty)
                Text("№ ${order['number']} от ${_day(order['date'])}"),
              Text(
                "Решение · ${p['decision']?['actor_name']}\nЛимит · ${_money(p['limit_cents'])}",
              ),
              if ((p['decision']?['reason'] ?? '') != '')
                Text(p['decision']['reason']),
              if (p['decision']?['changed'] == true) ...[
                Text(
                  'Изначально · ${_money(note['total_cents'])} · ${note['buyer_name']} · ${_methods[note['method']]}',
                ),
                for (final r in _list(note['items']))
                  Text(
                    "${r['name']} · ${r['qty']} × ${_money(r['price_cents'])}",
                  ),
              ],
              if (!personal) Text("Выдача до ${_day(state['issue_due'])}"),
              Text(
                "Использовать до ${_day(p['deadline'])}\nОтчёт до ${_day(state['report_due'])}\nВернуть до ${_day(state['return_due'])}",
              ),
              for (final row in _list(order['rows']))
                Text(
                  "Строка ${row['line']} · ${_money(row['amount_cents'])} · до ${_day(row['issue_due'])}",
                ),
              if (waiting) ...[
                const Text(
                  'Поручение изменилось. Получателю нужно сверить новые условия.',
                ),
                if (buyer)
                  action(
                    'confirm',
                    'Подтвердить изменения',
                    Icons.task_alt,
                    primary: true,
                  ),
              ],
              if (active && state['waiting_batch'] == true) ...[
                const Text(
                  'Заявка ждёт включения в свод. Индивидуальный приказ не выпущен.',
                ),
                if (manager && id == p['decision']?['actor_id'])
                  action(
                    'batch',
                    'Собрать сводный приказ',
                    Icons.layers_outlined,
                    primary: true,
                  ),
              ],
              if (order['status'] == 'pending') ...[
                Text(
                  application
                      ? 'Получатель прикладывает своё заявление с резолюцией. Руководитель проверяет основание.'
                      : 'Распечатайте приказ и подпишите на бумаге. Зарегистрируйте скан перед выдачей.',
                ),
                _button(
                  'Открыть и распечатать',
                  Icons.print_outlined,
                  () => openAdvanceForms(
                    context,
                    s,
                    kind: application
                        ? 'application'
                        : batch && buyer
                        ? 'extract'
                        : 'order',
                  ),
                ),
                if (application && buyer && !waiting)
                  action(
                    'acknowledge',
                    'Приложить своё заявление',
                    Icons.upload_file,
                  ),
                if (manager &&
                    order['signer_id'] == id &&
                    (!application || state['application'] != null))
                  action(
                    'sign',
                    application
                        ? 'Проверить резолюцию'
                        : 'Зарегистрировать подпись',
                    Icons.draw_outlined,
                  ),
                if (manager && !application)
                  action('reissue', _why['reissue']!, Icons.refresh),
              ],
              if (signed) ...[
                Text(
                  'Подписано · ${_day(order['signed_on'])} · ${order['signer_name']}',
                ),
                if (batch && buyer)
                  _button(
                    'Моя выписка',
                    Icons.receipt_outlined,
                    () => openAdvanceForms(context, s, kind: 'extract'),
                  ),
                if (manager)
                  action('correct', _why['correct']!, Icons.file_copy_outlined),
              ],
              if (active &&
                  manager &&
                  (state['issued_cents'] ?? 0) == 0 &&
                  _list(state['movements']).isEmpty)
                action('revoke', _why['revoke']!, Icons.undo),
              if (active && manager && _list(state['budget_holds']).isNotEmpty)
                action('exception', _why['exception']!, Icons.price_check),
            ],
          ),
        if (history.isNotEmpty)
          ExpansionTile(
            title: const Text('Редакции и решения'),
            children: [
              for (final h in history.reversed)
                ListTile(
                  title: Text(
                    "Ред. ${h['revision']} · ${h['actor_name']} · ${_day(h['date'])}",
                  ),
                  subtitle: Text(
                    [_money(h['amount_cents']), h['reason']]
                        .whereType<String>()
                        .where((v) => v.isNotEmpty)
                        .join(' · '),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
