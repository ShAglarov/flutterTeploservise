import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'api.dart';

typedef _Map = Map<String, dynamic>;

List<_Map> _list(Object? data) => (data as List? ?? const []).cast<_Map>();

String _day(Object? value) {
  final date = DateTime.tryParse('$value');
  if (date == null) return '—';
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(date.day)}.${two(date.month)}.${date.year}';
}

String _sum(int amount) {
  final raw = BigInt.from(amount).abs().toString().padLeft(3, '0');
  final rubles = raw
      .substring(0, raw.length - 2)
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');
  return '${amount < 0 ? '−' : ''}$rubles,${raw.substring(raw.length - 2)} ₽';
}

const _kinds = {
  'issue': 'Выдача',
  'return': 'Возврат',
  'expense': 'Принято',
  'reimburse': 'Возмещение',
  'refund': 'Возврат товара',
  'fee': 'Комиссия',
  'cash': 'Кассовый ордер',
  'bank': 'Платёж',
  'order': 'Основание',
  'report': 'Авансовый отчёт',
};
const _states = {
  'signed': 'Подписан',
  'approved': 'Утверждён',
  'prepared': 'Подготовлен',
  'executed': 'Исполнен',
  'pending': 'Ожидает',
  'cancelled': 'Аннулирован',
  'partial': 'Частично',
  'submitted': 'Подан',
  'received': 'Получен',
  'checked': 'Проверен',
  'disputed': 'Есть спор',
  'returned': 'Возвращён',
  'rejected': 'Отклонён',
  'review': 'Проверка',
};

/// The hub owns scrolling and session changes. No local copies of financial data.
class AnnualSection extends StatefulWidget {
  const AnnualSection({super.key, required this.scope});
  final AdvanceScope scope;

  @override
  State<AnnualSection> createState() => _AnnualState();
}

class _AnnualState extends State<AnnualSection> {
  AdvanceScope get scope => widget.scope;
  bool get allowed => scope.can('advance.read') || scope.can('advance.account');
  int? get purchase => scope.purchase?['id'];
  DateTime get today => DateUtils.dateOnly(
    DateTime.tryParse('${scope.contextData['today']}') ?? DateTime.now(),
  );
  DateTime endOf(int year) =>
      year == today.year ? today : DateTime(year, 12, 31);
  late DateTime day;
  int ticket = 0, shown = 20;
  bool busy = false, onlyOpen = false, history = false;
  int? selected;
  _Map? data;
  List<_Map> versions = [];
  String? error;
  bool archives = false;

  @override
  void initState() {
    super.initState();
    day = today;
    if (allowed) unawaited(_load());
  }

  @override
  void didUpdateWidget(AnnualSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.scope;
    final reset =
        old.api != scope.api ||
        old.purchase?['id'] != purchase ||
        [
          'organization_id',
          'user_id',
          'rights',
        ].any((k) => '${old.contextData[k]}' != '${scope.contextData[k]}');
    if (reset) {
      ++ticket;
      data = null;
      error = null;
      versions = [];
      archives = history = onlyOpen = busy = false;
      selected = null;
      day = today;
    }
    if (allowed &&
        (reset ||
            old.contextData != scope.contextData ||
            old.purchase?['version'] != scope.purchase?['version'])) {
      unawaited(_load());
    }
  }

  void _failure(Object e) {
    if (e is AdvanceException && const {401, 403, 404}.contains(e.statusCode)) {
      data = null;
      versions = [];
      selected = null;
      archives = history = false;
    }
    error = e is AdvanceException
        ? e.message
        : 'Не удалось получить данные. Проверьте соединение и повторите.';
  }

  Future<void> _load() async {
    final current = ++ticket;
    final id = selected;
    final year = day.year;
    setState(() {
      error = null;
      busy = true;
      data = null;
      versions = [];
    });
    try {
      final result =
          await scope.api.get(
                id != null
                    ? '/annual/archive/$id'
                    : history
                    ? '/annual/archive'
                    : '/annual/statement',
                query: id != null
                    ? null
                    : {
                        'year': year,
                        if (!history)
                          'as_of': day.toIso8601String().split('T').first,
                      },
              )
              as _Map;
      if (!mounted || current != ticket || !allowed) return;
      if (result['organization_id'] != scope.contextData['organization_id'] ||
          result['year'] != year ||
          (id != null && result['bundle']?['id'] != id) ||
          (!history &&
              result['as_of'] != day.toIso8601String().split('T').first)) {
        throw const AdvanceException(
          'Изменились организация или дата. Обновите раздел.',
          statusCode: 403,
        );
      }
      if (history && id == null) {
        versions = _list(result['versions']);
      } else {
        data = result;
        if (!history) archives = result['archive_access'] == true;
      }
    } catch (e) {
      if (mounted && ticket == current) _failure(e);
    } finally {
      if (mounted && ticket == current) setState(() => busy = false);
    }
  }

  void _switch({DateTime? date, bool archive = false, int? id}) {
    if (busy) return;
    day = date ?? day;
    history = archive;
    selected = id;
    shown = 20;
    onlyOpen = false;
    unawaited(_load());
  }

  Future<void> _chooseDate() async {
    final current = ticket;
    final result = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(2025),
      lastDate: today,
      helpText: 'Остатки на конец дня',
    );
    if (mounted && current == ticket && result != null) _switch(date: result);
  }

  Future<void> _save(String ext) async {
    if (busy ||
        !allowed ||
        data?['can_export'] != true ||
        !scope.can('advance.export')) {
      return;
    }
    final row = data!['bundle'];
    final current = ticket;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final draft = row['status'] == 'draft' ? '_черновик' : '';
      await scope.api.save(
        '/annual/archive/${row['id']}/files/$ext',
        'Подотчёт_${day.year}_версия_${row['version']}$draft.$ext',
      );
    } catch (e) {
      if (mounted && ticket == current) _failure(e);
    } finally {
      if (mounted && ticket == current) setState(() => busy = false);
    }
  }

  Widget _group(List<Widget> children) => Card(
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 12),
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Widget _hint(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _actions(List<Widget> children) =>
      Wrap(spacing: 10, runSpacing: 8, children: children);
  Widget _button(String label, IconData icon, VoidCallback run) =>
      OutlinedButton.icon(
        onPressed: busy ? null : run,
        icon: Icon(icon, size: 18),
        label: Text(label),
      );

  Widget _amount(String label, int value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 10,
      children: [
        Text(label),
        Text(_sum(value), style: Theme.of(context).textTheme.titleSmall),
      ],
    ),
  );

  Widget _heading(String label) =>
      Text(label, style: Theme.of(context).textTheme.titleMedium);

  Widget _toolbar() => _group([
    _heading(history ? 'Архив годовых комплектов' : 'Подотчёт на дату'),
    _hint(
      history
          ? 'Приложения из сохранённых версий. Новые расчёты их не меняют.'
          : 'Выберите год для среза на 31 декабря или укажите точный день. Для текущего года доступен срез на сегодня.',
    ),
    _actions([
      PopupMenuButton<int>(
        enabled: !busy,
        tooltip: 'Выбрать год',
        initialValue: day.year,
        onSelected: (year) => _switch(date: endOf(year), archive: history),
        itemBuilder: (_) => [
          for (int y = today.year; y >= 2025; y--)
            PopupMenuItem(value: y, child: Text('$y год')),
        ],
        child: Chip(
          avatar: const Icon(CupertinoIcons.calendar, size: 18),
          label: Text('${day.year} год ▾'),
        ),
      ),
      if (!history)
        _button(
          _day(day.toIso8601String()),
          CupertinoIcons.calendar_today,
          _chooseDate,
        ),
      if (!history && archives && purchase == null)
        _button(
          'Архив версий',
          CupertinoIcons.archivebox,
          () => _switch(archive: true),
        ),
      if (history)
        _button(
          selected == null ? 'К расчёту' : 'К версиям',
          CupertinoIcons.arrow_left,
          () => _switch(archive: selected != null),
        ),
      _button('Обновить', CupertinoIcons.refresh, _load),
    ]),
    if (busy) const LinearProgressIndicator(),
    if (error != null)
      Text(
        error!,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
  ]);

  String _version(_Map v) =>
      'Версия ${v['version']} · ${v['status'] == 'draft' ? 'Черновик' : 'Выпущен'}';

  Widget _saved(_Map row) => _group([
    _heading(_version(row)),
    _hint(
      'Срез на ${_day(row['as_of'])} · сохранён ${_day(row['created_at'])}',
    ),
    _button(
      'Открыть версию ${row['version']}',
      CupertinoIcons.doc_text,
      () => _switch(archive: true, id: row['id']),
    ),
  ]);

  Widget _archive(_Map result) {
    final row = result['bundle'] as _Map;
    final marks = row['marks'] as List? ?? const [];
    return _group([
      _heading(_version(row)),
      _hint(
        'На ${_day(result['as_of'])} · автор № ${row['actor_id']} · ${_day(row['created_at'])}',
      ),
      if (marks.contains('signed')) const Text('Есть отметка о подписании'),
      if (marks.contains('transmitted')) const Text('Есть отметка о передаче'),
      if (result['can_export'] == true && scope.can('advance.export')) ...[
        _hint(
          'PDF для печати. Excel и Word можно редактировать отдельно от архива.',
        ),
        _actions([
          for (final file in const {
            'pdf': 'PDF',
            'xlsx': 'Excel',
            'docx': 'Word',
          }.entries)
            _button(
              'Скачать ${file.value}',
              CupertinoIcons.arrow_down_to_line,
              () => _save(file.key),
            ),
        ]),
      ] else
        _hint('Для файлов нужны права выгрузки подотчёта и финансов.'),
    ]);
  }

  Widget _totals(_Map t) => _group([
    _heading('Остатки на ${_day(data?['as_of'])}'),
    _amount('Вернуть организации', t['due_to_org_cents']),
    _amount('Возместить сотрудникам', t['due_to_employee_cents']),
    _hint(
      'Открыто заявок — ${t['open_count']}. Долги разных людей не вычитаются друг из друга.',
    ),
    ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('С начала года'),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _amount('На 1 января · вернуть', t['opening_to_org_cents']),
        _amount('На 1 января · возместить', t['opening_to_employee_cents']),
        _amount('Выдано', t['issued_cents']),
        _amount('Принято за вычетом возвратов', t['accepted_cents']),
        _amount('Возвращено', t['returned_cents']),
        _amount('Возмещено', t['reimbursed_cents']),
        const Divider(),
        _amount('Выдано из кассы', t['cash_out_cents']),
        _amount('Внесено в кассу', t['cash_in_cents']),
      ],
    ),
    for (final issue in _list(data?['blockers'])) _hint(issue['message']),
    if (_list(data?['blockers']).isEmpty)
      _hint(
        'Подтверждённый остаток переносится на следующий период автоматически.',
      ),
    if (!history && archives)
      _hint(
        'Для фиксации откройте «Годовые отчёты» → «Общий комплект за год». Расшифровка войдёт в версию автоматически.',
      ),
  ]);

  Widget _case(_Map row) => _group([
    _heading('Заявка № ${row['number']}'),
    _hint(
      'Получатель № ${row['buyer_id'] ?? '—'} · срок расчёта ${_day(row['due'])}',
    ),
    if (row['report_due'] != null)
      _hint('Срок отчёта · ${_day(row['report_due'])}'),
    for (final issue
        in (row['controls'] as List? ?? const []).whereType<String>())
      Text(issue, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    if (row['overdue_days'] > 0)
      Text('Дней просрочки — ${row['overdue_days']}'),
    if (row['disputed_cents'] > 0)
      _amount('Оспаривается', row['disputed_cents']),
    if (row['due_to_org_cents'] > 0)
      _amount('К возврату', row['due_to_org_cents'])
    else if (row['due_to_employee_cents'] > 0)
      _amount('К возмещению', row['due_to_employee_cents'])
    else
      Text(
        row['open'] == true
            ? 'Сальдо нулевое, расчёт на контроле'
            : 'Долга нет',
      ),
    ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Расчёт и документы'),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _amount('На начало года', row['opening_cents']),
        _amount('Выдано', row['issued_cents']),
        _amount('Принято', row['accepted_cents']),
        _amount('Возвращено', row['returned_cents']),
        _amount('Возмещено', row['reimbursed_cents']),
        for (final move in _list(row['movements']))
          _hint(
            '${_day(move['date'])} · ${_kinds[move['kind']] ?? 'Операция'} № ${move['number']} · ${_sum(move['amount_cents'])}',
          ),
        if (_list(row['documents']).isNotEmpty) _heading('Опись документов'),
        for (final doc in _list(row['documents']))
          _hint(
            '${_kinds[doc['kind']] ?? 'Документ'} № ${doc['number']} · ${_day(doc['date'])} · ${_states[doc['status']] ?? 'В описи'}',
          ),
      ],
    ),
    if (purchase == null)
      _button(
        'Текущая карточка',
        CupertinoIcons.arrow_up_right_square,
        () async {
          try {
            await scope.open(row['purchase_id']);
          } catch (e) {
            if (mounted) setState(() => _failure(e));
          }
        },
      ),
  ]);

  @override
  Widget build(BuildContext context) {
    if (!allowed) return const SizedBox.shrink();
    final rows = _list(data?['rows'])
        .where(
          (r) =>
              (purchase == null || r['purchase_id'] == purchase) &&
              (!onlyOpen ||
                  r['open'] == true ||
                  (r['issues'] as List).isNotEmpty),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toolbar(),
        if (history && selected == null && !busy && error == null) ...[
          if (versions.isEmpty)
            _hint('Сохранённых приложений за этот год пока нет.'),
          for (final version in versions) _saved(version),
        ],
        if (data != null) ...[
          if (history) _archive(data!),
          if (purchase == null) _totals(data!['totals']),
          if (purchase == null && _list(data?['rows']).isNotEmpty)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Только открытые и спорные'),
              value: onlyOpen,
              onChanged: (value) => setState(() {
                onlyOpen = value == true;
                shown = 20;
              }),
            ),
          if (rows.isEmpty)
            _hint(
              onlyOpen
                  ? 'Нет открытых или спорных заявок.'
                  : 'На выбранную дату операций подотчёта нет.',
            ),
          for (final row in rows.take(shown)) _case(row),
          if (rows.length > shown)
            _button(
              'Показать ещё',
              CupertinoIcons.chevron_down,
              () => setState(() => shown += 20),
            ),
        ],
      ],
    );
  }
}
