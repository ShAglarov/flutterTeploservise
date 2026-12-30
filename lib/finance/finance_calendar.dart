import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/permission_service.dart';
import 'finance_api.dart';
import 'finance_guide.dart';
import 'finance_links.dart';
import 'finance_sync.dart';
import 'route_arguments.dart';

typedef _Row = Map<String, dynamic>;

String _date(String day) => day.split('-').reversed.join('.');
String _money(int? value) => value == null ? 'Нет данных' : formatMoney(value);
Iterable<_Row> _rows(dynamic value) => (value as List).cast<_Row>();

class FinanceCalendar extends ConsumerWidget {
  const FinanceCalendar({super.key, this.initialDays = 7});
  final int initialDays;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(permissionStateProvider);
    if (!rights.isLoaded || !rights.hasPermission('finance.read')) {
      return const Scaffold(
        body: Center(child: Text('Нет доступа к прогнозу')),
      );
    }
    final api = ref.watch(financeApiProvider);
    return _Calendar(
      key: ValueKey((
        api,
        rights.hasPermission('payroll.read'),
        rights.hasPermission('purchase.read'),
      )),
      api: api,
      initialDays: initialDays,
    );
  }
}

class _Calendar extends StatefulWidget {
  const _Calendar({
    required super.key,
    required this.api,
    required this.initialDays,
  });
  final int initialDays;
  final FinanceApi api;
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> with FinanceLiveState<_Calendar> {
  int days = 7, revision = 0;
  bool scenario = false;
  _Row? data;
  String? error;

  @override
  void initState() {
    super.initState();
    load(widget.initialDays);
  }

  Future<void> load([int? next]) async {
    final ticket = ++revision;
    setState(() {
      days = next ?? days;
      data = null;
      error = null;
    });
    try {
      final result =
          await widget.api.getFresh('/calendar', query: {'days': days}) as _Row;
      if (mounted && ticket == revision) setState(() => data = result);
    } catch (e) {
      if (mounted && ticket == revision) {
        setState(() => error = financeError(e));
      }
    }
  }

  Future<void> open(String path, [Object? id]) async {
    await Navigator.of(context).pushNamed('/finance/$path', arguments: id);
    if (mounted) await load();
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, load);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Платёжный календарь'),
        actions: [
          IconButton(
            onPressed: load,
            tooltip: 'Обновить прогноз',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: RefreshIndicator(
              onRefresh: load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 7, label: Text('7 дней')),
                      ButtonSegment(value: 30, label: Text('30 дней')),
                    ],
                    selected: {days},
                    onSelectionChanged: (v) => load(v.single),
                  ),
                  const SizedBox(height: 12),
                  if (error != null) ...[
                    Text(error!),
                    OutlinedButton(
                      onPressed: load,
                      child: const Text('Повторить'),
                    ),
                  ] else if (data == null)
                    const LinearProgressIndicator()
                  else
                    ...content(data!),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> content(_Row value) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final result = scenario ? 'scenario_cents' : 'closing_cents';
    final shortage = value[scenario ? 'scenario_shortage' : 'first_shortage'];
    final timeline = _rows(value['timeline']);
    final riskDay = timeline.where((r) => r['day'] == shortage).firstOrNull;
    final int? low =
        riskDay?[scenario ? 'before_incoming_cents' : 'closing_cents'];
    final available = value['available_cents'];
    final warning = value['preliminary'] == true;
    final unknown = available == null;
    return [
      Card(
        margin: EdgeInsets.zero,
        color: riskDay == null
            ? colors.surfaceContainerHigh
            : colors.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${warning ? "Предварительно · " : ""}К ${_date(value["through"])}',
                style: theme.textTheme.titleSmall,
              ),
              Text(
                _money(value[result]),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (unknown)
                const Text(
                  'Подтвердите начальные остатки в разделе «Кассы и счета».',
                )
              else if (low != null)
                Text(
                  'Первая нехватка ${_date(shortage)} — ${_money(-low)}. Раскройте эту дату ниже, чтобы проверить платежи.',
                )
              else
                Text(
                  warning
                      ? 'По доступным данным нехватки нет.'
                      : 'На учтённые платежи денег хватает.',
                ),
              const Divider(height: 24),
              _line('Свободно сегодня', available),
              _line('Выплаты сверх резервов', value['expenses_cents']),
              if (scenario) _line('Ожидается', value['incoming_cents']),
            ],
          ),
        ),
      ),
      SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        value: scenario,
        title: const Text('Учесть ожидаемые поступления'),
        subtitle: Text(
          'В плане ${_money(value["incoming_cents"])}. Приход в день оплаты учитываем после расходов. Журнал не меняется.',
        ),
        onChanged: (v) => setState(() => scenario = v),
      ),
      if (warning) ...[
        if (value['limited'] == true)
          const Text(
            'Учтены только доступные вам разделы и договоры. Сверьте остальные выплаты с бухгалтером.',
          ),
        if (value['unopened'] > 0)
          const Text('Счета без подтверждённого остатка исключены.'),
      ],
      if (value['overdue_incoming_cents'] > 0)
        Text(
          'Просроченный приход ${_money(value["overdue_incoming_cents"])} исключён. Уточните дату в обязательствах.',
        ),
      for (final bank in _rows(value['bank_checks'])) _bank(bank),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Из чего складывается остаток'),
        children: [
          _line('Кассы и счета', value['balance_cents']),
          _line('Целевые средства', value['restricted_cents']),
          _line('Денежные резервы', value['reserved_cents']),
          const Text(
            'Средства в пути и под отчётом недоступны для новых платежей. Оплату из резерва повторно не вычитаем.',
          ),
          TextButton(
            onPressed: () => open('accounts'),
            child: const Text('Кассы и счета'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      FinanceGuide(
        topic: 'calendar',
        horizonDays: days,
        title: 'Как проверить прогноз',
        hint: 'Раскройте дату, чтобы перейти к источнику суммы.',
        steps: const [
          'Сначала проверьте остатки и полноту выписок. Просроченные выплаты перенесены на сегодня.',
          'При нехватке сверьте сроки в исходных документах. В реестре добавляйте только те обязательства, которых нет в других разделах.',
          'Включите ожидаемые поступления для сравнения. Они не увеличат фактический остаток.',
        ],
      ),
      Text('По датам', style: theme.textTheme.titleLarge),
      for (final row in timeline) _day(row, result, shortage),
      const SizedBox(height: 16),
      FinanceLink(
        title: 'Обязательства и поступления',
        hint: 'Уточнить сроки или добавить ожидаемый приход',
        icon: Icons.event_note_outlined,
        onTap: () => open('obligations'),
      ),
      FinanceLink(
        title: 'Сверка с РСО',
        hint: 'Сопоставить счета, начисления и оплаты',
        icon: Icons.apartment_outlined,
        onTap: () => open('rso'),
      ),
    ];
  }

  Widget _bank(_Row row) {
    final time = DateTime.tryParse(row['last_checked_at'] ?? '')?.toLocal();
    final checked = time == null
        ? 'Выписка ещё не сверена'
        : 'Сверено ${MaterialLocalizations.of(context).formatShortDate(time)} ${TimeOfDay.fromDateTime(time).format(context)}';
    final gaps = row['missing_days'];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(row['name']),
      subtitle: Text(gaps > 0 ? '$checked · Пропущено дней $gaps' : checked),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => open('bank'),
    );
  }

  Widget _line(String label, int? amount) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 8,
      children: [
        Text(label),
        Text(
          _money(amount),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );

  Widget _day(_Row day, String field, String? shortage) {
    final items = _rows(day['items']);
    final risk = day['day'] == shortage;
    return ExpansionTile(
      key: ValueKey((days, day['day'], scenario, risk)),
      initiallyExpanded: risk,
      tilePadding: EdgeInsets.zero,
      title: Text('${_date(day["day"])}${risk ? " · Нехватка" : ""}'),
      subtitle: Text('К концу дня ${_money(day[field])}'),
      children: [
        if (items.isEmpty) const Text('На этот день платежей нет.'),
        for (final event in items) _source(event),
      ],
    );
  }

  Widget _source(_Row event) {
    final (label, path) = switch (event['kind']) {
      'incoming' => ('Ожидаемое поступление', 'obligations'),
      'obligation' => ('Обязательство', 'obligations'),
      'purchase' => ('Закупка', 'purchase'),
      'rso' => ('Счёт РСО', 'rso'),
      'payroll' => ('Сотрудникам', 'payroll'),
      'withholding' => ('Удержания', 'payroll'),
      'contribution' => ('Взносы', 'payroll'),
      _ => ('Выплата', 'obligations'),
    };
    final int covered = event['covered_cents'];
    final id = event['source_id'];
    final payroll = PayrollSourceKind.values
        .where((k) => k.name == event['kind'])
        .firstOrNull;
    final target = id is! int || id <= 0
        ? null
        : payroll == null
        ? id
        : (kind: payroll, sourceId: id);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(event['title'] ?? label),
      subtitle: Text(
        [
          '${_date(event["due_on"])} · ${_money(event["amount_cents"])}',
          if (event['kind'] == 'incoming')
            scenario ? 'Учтено в сценарии' : 'Только в сценарии',
          if (covered > 0) 'Из резерва ${_money(covered)}',
        ].join('\n'),
      ),
      trailing: target == null ? null : const Icon(Icons.chevron_right),
      onTap: target == null ? null : () => open(path, target),
    );
  }
}
