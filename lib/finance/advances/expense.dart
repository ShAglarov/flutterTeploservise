import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/server_manager.dart';
import '../../services/tenant_service.dart';
import '../../widgets/private_document_viewer.dart';
import 'forms.dart' show openAdvanceForms;
import '../finance_vault.dart';
import '../purchases/presentation.dart';
import 'api.dart';
import 'form_status.dart';

part 'expense_form.dart';
part 'expense_rows.dart';

typedef _Json = Map<String, dynamic>;

List<_Json> _rows(dynamic value) =>
    (value as List? ?? const []).whereType<_Json>().toList();

int _int(dynamic value) => value is int ? value : 0;

String _decimal(int cents) =>
    '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';

String _rub(dynamic value) {
  final cents = _int(value);
  final parts = _decimal(cents.abs()).split(',');
  final whole = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ' ',
  );
  return '${cents < 0 ? '−' : ''}$whole${parts.last == '00' ? '' : ',${parts.last}'} ₽';
}

String _date(dynamic value) =>
    value == null ? '—' : value.toString().split('-').reversed.join('.');

String _qty(dynamic value) => value == null
    ? ''
    : '$value'.replaceFirst(RegExp(r'\.0$'), '').replaceAll('.', ',');

String _balance(int value) => value > 0
    ? 'Осталось вернуть ${_rub(value)}'
    : value < 0
    ? 'К возмещению ${_rub(-value)}'
    : 'Сальдо 0 ₽';

const _states = {
  'submitted': 'В бухгалтерии',
  'received': 'На проверке',
  'disputed': 'Есть спорные суммы',
  'checked': 'На утверждении',
  'returned': 'Нужны исправления',
  'approved': 'Утверждён',
};

const _originals = {
  'photo': 'Только фото',
  'paper': 'Оригинал передан',
  'electronic': 'Электронный оригинал',
  'lost': 'Документ утрачен',
};

const _kinds = {
  'receipt': 'Кассовый чек',
  'goods': 'Товарный чек',
  'invoice': 'Накладная',
  'upd': 'УПД',
  'service': 'Акт услуг',
  'other': 'Другой документ',
};

const _methods = {
  'manual': 'Ручная проверка',
  'fns': 'Сверено в сервисе ФНС',
  'alternative': 'Иные подтверждения',
};

String _error(Object error) => error is AdvanceException
    ? error.message
    : 'Действие не завершено. Проверьте соединение и обновите заявку.';

void _message(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Widget _button(
  String label,
  IconData icon,
  VoidCallback? tap, {
  bool primary = false,
}) {
  final content = PurchaseButtonLabel(icon, label);
  return primary
      ? FilledButton(onPressed: tap, child: content)
      : OutlinedButton(onPressed: tap, child: content);
}

bool _buyer(AdvanceScope scope, _Json p) =>
    scope.can('advance.buy') && p['buyer_id'] == scope.contextData['user_id'];

bool _viewer(AdvanceScope scope, _Json p) =>
    _buyer(scope, p) ||
    scope.can('advance.account') ||
    scope.can('advance.read') ||
    scope.can('advance.approve');

bool _canSubmit(AdvanceScope scope, _Json p) {
  final state = p['state'] as _Json;
  return _buyer(scope, p) &&
      const {'approved', 'reimbursement'}.contains(p['status']) &&
      state['final_report'] != true &&
      state['awaiting_confirmation'] != true &&
      (_int(state['issued_cents']) > 0 || state['method'] == 'personal') &&
      _rows(
        state['reports'],
      ).every((r) => const {'approved', 'returned'}.contains(r['status']));
}

class ExpenseSection extends StatelessWidget {
  const ExpenseSection({super.key, required this.scope});
  final AdvanceScope scope;

  @override
  Widget build(BuildContext context) {
    final p = scope.purchase;
    if (p == null) return _Queue(scope: scope);
    if (!_viewer(scope, p)) {
      return const PurchaseNote(
        'Документы доступны получателю, бухгалтеру, руководителю и аудитору.',
      );
    }
    final state = scope.state;
    final reports = _rows(state['reports']);
    final current = reports.lastOrNull;
    final returned = current?['status'] == 'returned';
    final balance = _int(state['balance_cents']);
    final shortage = _int(p['panels']?['expense']?['shortage_cents']);
    final preview =
        current != null && !returned && current['status'] != 'approved';
    final estimated =
        balance -
        _int(
          current?[current['status'] == 'checked'
              ? 'accepted_cents'
              : 'amount_cents'],
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (state['money_closed'] == true)
          const PurchaseNote(
            'Денежный расчёт закрыт',
            icon: Icons.check_circle_outline,
          )
        else if (preview)
          PurchaseNote(
            'Предварительно · ${_balance(estimated)}\nДо утверждения расчёт может измениться.',
          ),
        if (state['method'] == 'personal')
          const Text(
            'Покупка за свои деньги. Возмещение требует отдельного решения.',
          ),
        if (state['report_due'] != null)
          Text(
            'Отчитаться до ${_date(state['report_due'])} · вернуть до ${_date(state['return_due'])}',
          ),
        if (_canSubmit(scope, p)) ...[
          _button(
            returned ? 'Исправить отчёт' : 'Отчитаться',
            Icons.receipt_long_outlined,
            () => _edit(
              context,
              scope,
              'submit',
              report: returned ? current : null,
            ),
            primary: true,
          ),
          if (!returned)
            _button(
              reports.isEmpty
                  ? 'Покупка не состоялась'
                  : 'Завершить без новых расходов',
              Icons.money_off,
              () => _edit(context, scope, 'zero'),
            ),
        ] else if (reports.isEmpty)
          Text(
            state['awaiting_confirmation'] == true
                ? 'Сначала нужно подтвердить изменение поручения.'
                : 'Здесь появится отчёт после покупки. Для аванса нужно подтверждение выдачи.',
          ),
        if (_int(state['disputed_cents']) > 0)
          PurchaseNote(
            'Ожидает решения ${_rub(state['disputed_cents'])}. Выплата заблокирована.',
            warning: true,
          ),
        if (state['final_report'] == true && state['money_closed'] != true)
          PurchaseNote(
            balance > 0
                ? '${_balance(balance)}. Сдайте остаток в кассу или подтвердите перевод бухгалтеру.'
                : balance < 0
                ? '${_balance(balance)}. Выплату оформляют через кассу или банк.'
                : 'Суммы сошлись. До закрытия проверьте документы и ожидающие операции.',
          ),
        if (shortage > 0)
          PurchaseNote(
            'Недостача ${_rub(shortage)} входит в остаток. Удержания из зарплаты нет.',
            warning: true,
          ),
        if (balance > 0 &&
            state['final_report'] == true &&
            scope.can('advance.account') &&
            p['buyer_id'] != scope.contextData['user_id'])
          _button(
            shortage > 0 ? 'Уточнить недостачу' : 'Зафиксировать недостачу',
            Icons.money_off,
            () => _edit(context, scope, 'shortage'),
          ),
        if (_rows(state['disputes']).isNotEmpty)
          ExpansionTile(
            title: const Text('История недостачи'),
            children: [
              for (final mark in _rows(state['disputes']).reversed)
                ListTile(
                  title: Text(
                    '${_date(mark['date'])} · ${_rub(mark['amount_cents'])}',
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${mark['reason']}'),
                      if (mark['file_id'] != null)
                        _file(scope, mark['file_id'], mark['file_type']),
                    ],
                  ),
                ),
            ],
          ),
        for (final report in reports.reversed)
          _Report(scope: scope, report: report),
        for (final refund in _rows(state['goods_returns']).reversed)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    'Возврат продавцу № ${refund['number']} · ${_date(refund['date'])}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    'Отчёт ${refund['report_id']} · строка ${_int(refund['row_index']) + 1} · ${_qty(refund['qty'])}',
                  ),
                  Text(
                    '${_rub(refund['amount_cents'])} · ${refund['account_id'] == null ? 'получил мастер' : 'на счёт организации'}',
                  ),
                  Text('${refund['reason']}'),
                  _file(scope, refund['file_id'], refund['file_type']),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Queue extends StatefulWidget {
  const _Queue({required this.scope});
  final AdvanceScope scope;
  @override
  State<_Queue> createState() => _QueueState();
}

class _QueueState extends State<_Queue> {
  late Future<dynamic> data = widget.scope.api.get('');
  @override
  void didUpdateWidget(_Queue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scope != widget.scope) data = widget.scope.api.get('');
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: data,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      if (snap.hasError) {
        return _button(
          'Обновить список',
          Icons.refresh,
          () => setState(() => data = widget.scope.api.get('')),
        );
      }
      final cards = _rows(snap.data?['purchases'])
          .where(
            (p) =>
                _viewer(widget.scope, p) &&
                (_canSubmit(widget.scope, p) ||
                    _rows(p['state']?['reports']).isNotEmpty),
          )
          .toList();
      cards.sort(
        (a, b) => (a['state']['money_closed'] == true ? 1 : 0).compareTo(
          b['state']['money_closed'] == true ? 1 : 0,
        ),
      );
      if (cards.isEmpty) {
        return const PurchaseEmpty(
          'Нет отчётов',
          'Здесь появятся поручения после выдачи и согласованные личные покупки.',
        );
      }
      return Column(
        children: [
          for (final p in cards)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${p['state']['number'] ?? p['id']} · ${p['data']['purpose']}',
              ),
              subtitle: Text(
                '${p['data']['buyer_name'] ?? ''}\n${p['state']['money_closed'] == true
                    ? 'Расчёт закрыт'
                    : _canSubmit(widget.scope, p)
                    ? 'Отчитаться'
                    : _states[_rows(p['state']['reports']).lastOrNull?['status']] ?? 'Посмотреть'}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                try {
                  await Navigator.pushNamed(
                    context,
                    '/finance/advances/${p['id']}',
                    arguments: {'section': 'expense'},
                  );
                } catch (e) {
                  if (context.mounted) _message(context, _error(e));
                }
              },
            ),
        ],
      );
    },
  );
}

Future<void> _privateRoute(BuildContext context, Widget page) async {
  final session = TenantService.sessionGeneration;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => Consumer(
        builder: (_, ref, _) {
          if (ref.watch(tenantSessionProvider) != session) {
            return Scaffold(
              appBar: AppBar(),
              body: const Center(
                child: Text('Сеанс изменился. Откройте заявку заново.'),
              ),
            );
          }
          return page;
        },
      ),
    ),
  );
}

Widget _file(
  AdvanceScope scope,
  dynamic id,
  dynamic type, [
  String label = 'Документ',
]) => Builder(
  builder: (context) =>
      _button('$label № $id', Icons.visibility_outlined, () async {
        try {
          await _privateRoute(
            context,
            PrivateDocumentViewerScreen(
              title: '$label № $id',
              filename: 'Документ-$id.${type ?? 'pdf'}',
              mimeType: switch (type) {
                'jpg' => 'image/jpeg',
                'png' => 'image/png',
                _ => 'application/pdf',
              },
              loadBytes: () => scope.api.bytes('/files/$id'),
            ),
          );
        } catch (e) {
          if (context.mounted) _message(context, _error(e));
        }
      }),
);

class _Report extends StatelessWidget {
  const _Report({
    required this.scope,
    required this.report,
    this.archive = false,
  });
  final AdvanceScope scope;
  final _Json report;
  final bool archive;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final status = r['status'];
    final p = scope.purchase!;
    final uid = scope.contextData['user_id'];
    final accountant =
        !archive && scope.can('advance.account') && uid != p['buyer_id'];
    final director =
        !archive &&
        scope.can('advance.approve') &&
        uid != p['buyer_id'] &&
        uid != p['author_id'] &&
        p['panels']?['staff']?['can_approve'] != false &&
        p['panels']?['expense']?['can_approve'] != false;
    final receipt = r['receipt'];
    final rows = _rows(r['rows']);
    final theme = Theme.of(context);
    void action(String verb, [int? index]) =>
        _edit(context, scope, verb, report: r, index: index);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text(
              'АО № ${r['number']} · ${_date(r['date'])}',
              style: theme.textTheme.titleMedium,
            ),
            Text(
              '${_states[status] ?? 'Отчёт'} · ред. ${r['revision']} · ${r['final'] == true ? 'окончательный' : 'промежуточный'}',
            ),
            Text(
              'Заявлено ${_rub(r['amount_cents'])}',
              style: theme.textTheme.titleLarge,
            ),
            if (r['checked_on'] != null)
              Text(
                'Принято ${_rub(r['accepted_cents'])}\nОтклонено ${_rub(r['rejected_cents'])} · Спор ${_rub(r['disputed_cents'])}',
              ),
            if (receipt != null)
              Text(
                'Расписка № ${receipt['number']} от ${_date(receipt['date'])} · документов ${receipt['documents']}',
              ),
            if (status == 'received' || status == 'disputed')
              Text('Проверить до ${_date(r['check_due'])}'),
            if (status == 'checked')
              Text('Утвердить до ${_date(r['approval_due'])}'),
            if (status == 'approved')
              Text(
                'Утверждено ${_date(r['approved_on'])} · расчёт до ${_date(r['settlement_due'])}',
              ),
            if ((r['deviations'] as List? ?? []).isNotEmpty)
              PurchaseNote((r['deviations'] as List).join('\n'), warning: true),
            for (final key in ['reason', 'review_reason', 'approval_reason'])
              if ((r[key] ?? '') != '') Text('${r[key]}'),
            if (status == 'returned')
              PurchaseNote(
                'На доработку. ${r['return_reason']}',
                warning: true,
              ),
            for (final (i, row) in rows.indexed)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 12),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                title: Text(
                  '${i + 1}. ${row['name']} · ${_rub(row['amount_cents'])}',
                ),
                subtitle: Text(
                  '${_originals[row['original']]} · ${row['seller']}',
                ),
                children: [
                  if ((r['row_indexes'] as List? ?? []).contains(i))
                    const PurchaseNote('Позиция возвращена', warning: true),
                  _evidence(scope, row),
                  if (accountant &&
                      status == 'approved' &&
                      row['material'] == true &&
                      _int(row['accepted_cents']) > 0)
                    _button(
                      'Возврат товара',
                      Icons.assignment_return_outlined,
                      () => action('refund', i),
                    ),
                ],
              ),
            if (accountant && status == 'submitted')
              _button(
                'Принять на проверку',
                Icons.task_alt,
                () => action('receive'),
                primary: true,
              ),
            if (accountant && (status == 'received' || status == 'disputed'))
              _button(
                status == 'disputed' ? 'Разобрать спор' : 'Проверить строки',
                Icons.fact_check_outlined,
                () => action('review'),
                primary: true,
              ),
            if (director && status == 'checked')
              _button(
                'Утвердить ${_rub(r['accepted_cents'])}',
                Icons.done_all,
                () => action('approve'),
                primary: true,
              ),
            if ((accountant &&
                    const {
                      'submitted',
                      'received',
                      'disputed',
                    }.contains(status)) ||
                (director && status == 'checked'))
              _button(
                'Вернуть на доработку',
                Icons.undo,
                () => action('return'),
              ),
            if (!archive)
              _button('АО-1 и приложения', Icons.print_outlined, () async {
                try {
                  await openAdvanceForms(
                    context,
                    scope,
                    kind: 'ao1',
                    ref: r['id'].toString(),
                  );
                } catch (e) {
                  if (context.mounted) _message(context, _error(e));
                }
              }),
            if (_rows(r['history']).isNotEmpty)
              ExpansionTile(
                title: const Text('Прежние редакции'),
                tilePadding: EdgeInsets.zero,
                children: [
                  for (final old in _rows(r['history']))
                    _Report(scope: scope, report: old, archive: true),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

Widget _evidence(AdvanceScope scope, _Json row) {
  final check = row['review'];
  final fiscal = row['fiscal'] ?? {};
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Text(
        '${_qty(row['qty'])} ${row['unit']} × ${_rub(row['price_cents'])} · ${row['object_name'] ?? ''}',
      ),
      Text(
        '${_kinds[row['kind']]} № ${row['number']} от ${_date(row['date'])} · ${row['seller']}',
      ),
      Text(
        '${_originals[row['original']]}${row['original_on'] == null ? '' : ' · ${row['original_to']}, ${_date(row['original_on'])}'}',
      ),
      Text(
        'Итого по документу ${_rub(row['receipt_cents'])} · личное ${_rub(row['personal_cents'])}',
      ),
      if (row['vat_cents'] != null) Text('НДС ${_rub(row['vat_cents'])}'),
      if ((row['contract'] ?? '') != '')
        Text('Наличный расчёт по договору ${row['contract']}'),
      if (fiscal['fn'] != null)
        SelectableText(
          'ФН ${fiscal['fn']} · ФД ${fiscal['fd']} · ФП ${fiscal['fp']}',
        ),
      if (row['duplicate'] == true || row['possible_duplicate'] == true)
        PurchaseNote(
          row['duplicate'] == true
              ? 'Чек разделён между отчётами. Проверьте долю.'
              : 'Совпали дата и итог другого чека. Сверьте реквизиты.',
          warning: true,
        ),
      if (check != null) ...[
        Text(
          'Принято ${_rub(row['accepted_cents'])} · спор ${_rub(row['disputed_cents'])} · отказ ${_rub(row['rejected_cents'])}',
        ),
        if (check['verified'] == true)
          Text(_methods[check['verification']] ?? 'Проверено'),
        if (check['note'] != '') Text('${check['note']}'),
        if (check['reason'] != '') Text('${check['reason']}'),
      ],
      if (row['file_id'] != null)
        _file(scope, row['file_id'], row['file_type']),
      for (final id in row['supporting_file_ids'] ?? [])
        _file(scope, id, row['supporting_types']?['$id'], 'Приложение'),
    ],
  );
}
