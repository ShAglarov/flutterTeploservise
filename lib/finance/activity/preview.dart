part of 'screens.dart';

enum _View {
  summary('Итоги', CupertinoIcons.chart_pie),
  months('Месяцы', CupertinoIcons.calendar),
  categories('Статьи', CupertinoIcons.list_bullet),
  houses('Дома', CupertinoIcons.house),
  directions('Направления', CupertinoIcons.square_grid_2x2);

  const _View(this.title, this.icon);
  final String title;
  final IconData icon;
}

class _Preview extends StatefulWidget {
  const _Preview(
    this.data, {
    required this.status,
    required this.archive,
    required this.onYear,
    required this.onSource,
    required this.canExport,
    required this.offline,
    required this.saved,
    required this.onSave,
  });

  final _Report data;
  final Widget status;
  final Widget? archive;
  final ValueChanged<int>? onYear;
  final ValueChanged<String>? onSource;
  final bool canExport, offline;
  final (int, String)? saved;
  final VoidCallback? onSave;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  _View _view = _View.summary;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.data;
    final theme = Theme.of(context);
    final small = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final groups = switch (_view) {
      _View.directions => report.directions,
      _View.categories => report.categories,
      _View.months => report.months,
      _ => const <_Group>[],
    };
    final byHouse = _view == _View.houses;
    final query = _search.text.trim().toLowerCase();
    final houses = !byHouse || query.isEmpty
        ? report.houses
        : report.houses
              .where((h) => h.label.toLowerCase().contains(query))
              .toList();
    final rows = byHouse ? houses.length : groups.length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                widget.status,
                Semantics(
                  header: true,
                  child: Text(
                    'Финансово-хозяйственная деятельность',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _Preparation(
                  report,
                  onYear: widget.onYear,
                  onSource: widget.onSource,
                  onSave: widget.onSave,
                  canExport: widget.canExport,
                  offline: widget.offline,
                  saved: widget.saved,
                ),
                ?widget.archive,
                FinanceGuide(
                  topic: 'activity',
                  year: report.year,
                  title: 'Предпросмотр за ${report.year} год',
                  hint:
                      'Здесь Pulse AI разберёт текущий расчёт. Для сохранённой версии откройте историю.',
                  steps: const [
                    'Выберите год по дате организации. За текущий год показаны операции по указанную дату.',
                    'Нажмите «Проверить данные». Сверьте остатки по счетам и операции в журнале.',
                    'В предпросмотре сравните месяцы и статьи. Раскройте «Обороты и возвраты», чтобы увидеть исходные суммы.',
                    'Сохраните PDF и проверьте реквизиты. Подпишите файл и разместите его самостоятельно. Приложение не отправляет отчёт в ГИС ЖКХ.',
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final view in _View.values)
                      Semantics(
                        selected: _view == view,
                        child: _Action(
                          label: view.title,
                          icon: view.icon,
                          primary: _view == view,
                          onPressed: () => setState(() => _view = view),
                        ),
                      ),
                  ],
                ),
                if (_view != _View.summary) ...[
                  const SizedBox(height: 10),
                  if (byHouse || _view == _View.directions)
                    Text(
                      'Оплата труда входит в общие расходы организации. По домам и направлениям её не распределяем.',
                      style: small,
                    ),
                  if (rows > 0)
                    Text(switch (_view) {
                      _View.houses =>
                        'У каждого дома своя доля операции. Начисления показаны отдельно.',
                      _View.directions =>
                        'В каждом направлении учтена только его доля после возвратов.',
                      _View.months =>
                        'Поступления и выплаты за вычетом возвратов могут быть отрицательными.',
                      _ => 'Суммы по статьям уже учитывают возвраты.',
                    }, style: small),
                  if (byHouse &&
                      (report.houses.length > 1 ||
                          _search.text.isNotEmpty)) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Найти дом',
                        prefixIcon: const Icon(CupertinoIcons.search),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Очистить поиск',
                                icon: const Icon(
                                  CupertinoIcons.xmark_circle_fill,
                                ),
                                onPressed: () => setState(_search.clear),
                              ),
                      ),
                    ),
                    if (query.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Поиск действует только в предпросмотре.',
                          style: small,
                        ),
                      ),
                  ],
                  if (rows == 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        byHouse && query.isNotEmpty
                            ? 'Дом не найден. Попробуйте часть адреса.'
                            : 'За период нет данных. Проверьте год и журнал операций.',
                      ),
                    ),
                ],
                const SizedBox(height: 6),
                if (_view == _View.summary) _Summary(report),
              ],
            ),
          ),
          if (_view != _View.summary)
            SliverList.builder(
              key: ValueKey((_view, report.year)),
              itemCount: rows,
              itemBuilder: (_, index) {
                if (byHouse) {
                  final house = houses[index];
                  return _HouseCard(
                    house,
                    key: ValueKey(house.id ?? house.label),
                  );
                }
                final group = groups[index];
                return _Panel(group.label, _flows(group), icon: _view.icon);
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.data);
  final _Report data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      children: [
        _Panel('Движение денег', [
          Text(
            'Кассовый метод. Поступления и выплаты указаны после возвратов. Изменение денег не является бухгалтерской прибылью.',
            style: small,
          ),
          if (!data.hasMovements) const Text('За период нет движений.'),
          const Divider(),
          ..._flows(data.totals, summary: true),
        ], icon: CupertinoIcons.arrow_right_arrow_left),
        _Panel('Остатки организации и сверка', [
          _Amount('На начало периода', data.opening),
          _Amount('Начальные остатки новых счетов', data.added),
          _Amount('Изменение с переводами', data.totals.change),
          const Divider(),
          _Amount('На конец периода', data.closing, strong: true),
          _Amount('Расхождение на дату сверки', data.difference),
          Text(
            data.hasMismatch
                ? 'Сверьте операции и выписки по каждому счёту, даже если общий итог совпал.'
                : 'Сверка охватывает всю историю счетов по дату формирования отчёта.',
            style: small,
          ),
        ], icon: CupertinoIcons.creditcard),
        _Panel('Начисления', [
          _Amount('По платёжным документам', data.accrued, strong: true),
          Text('Начисления не прибавляются к поступлениям.', style: small),
          Text(data.accrualNote, style: small),
        ], icon: CupertinoIcons.doc_text),
        _Panel('Сведения об отчёте', [
          if (data.requisites.isNotEmpty) Text(data.requisites),
          Text('Сформирован ${data.updated} по времени организации.'),
        ], icon: CupertinoIcons.info_circle),
        if (data.unallocated != null) _Evidence(data),
      ],
    );
  }
}

List<Widget> _flows(_Flow flow, {bool summary = false}) => [
  _Amount('Поступления', flow.income),
  _Amount('Выплаты', flow.expense),
  if (flow is _Month)
    _Amount('В том числе оплата труда по организации', flow.payroll),
  if (summary || flow.incoming != 0 || flow.outgoing != 0) ...[
    _Amount('Внутренние переводы на счета', flow.incoming),
    _Amount('Внутренние переводы со счетов', flow.outgoing),
  ],
  _Amount('Изменение денег', flow.change, strong: true),
  ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: const Text('Обороты и возвраты'),
    children: [
      _Amount('Поступило до возвратов', flow.grossIncome),
      _Amount('Вернули плательщикам', flow.refundIncome),
      _Amount('Выплатили до возвратов', flow.grossExpense),
      _Amount('Получили обратно', flow.refundExpense),
    ],
  ),
];

class _HouseCard extends StatelessWidget {
  const _HouseCard(this.house, {super.key});
  final _House house;

  @override
  Widget build(BuildContext context) => _Panel(house.label, [
    ..._flows(house.totals),
    if (house.maintenance.grossIncome != 0 ||
        house.maintenance.refundIncome != 0)
      _Amount(
        'В том числе ТО по чекам без направления',
        house.maintenance.income,
      ),
    _Amount('Начислено отдельно от движения денег', house.accrued),
    if (house.accruals.isNotEmpty)
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: const Text('Начисления по видам услуг'),
        children: [
          for (final charge in house.accruals) ...[
            Text(
              '${charge.label} · месяцев с документами — ${charge.months}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            for (final item in charge.amounts.entries)
              _Amount(item.key, item.value),
            _Amount('С учётом перерасчётов', charge.total, strong: true),
            const Divider(),
          ],
        ],
      ),
    for (final (label, items) in [
      ('Направления', house.directions),
      ('В том числе услуги УК', house.services),
    ])
      if (items.isNotEmpty)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          title: Text(label),
          children: [
            for (final item in items) ...[
              Text(item.label, style: Theme.of(context).textTheme.titleSmall),
              _Amount('Поступления', item.income),
              _Amount('Выплаты', item.expense),
              const Divider(),
            ],
          ],
        ),
  ], icon: CupertinoIcons.house);
}

class _Panel extends StatelessWidget {
  const _Panel(this.title, this.children, {required this.icon});
  final String title;
  final List<Widget> children;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(vertical: 6),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: AppTheme.accent(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );
}

class _Amount extends StatelessWidget {
  const _Amount(this.label, this.cents, {this.strong = false});

  final String label;
  final int? cents;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            label,
            style: strong ? Theme.of(context).textTheme.titleSmall : null,
          ),
          Text(
            cents == null ? 'Нет данных' : formatMoney(cents!),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: cents == null
                  ? Theme.of(context).colorScheme.onSurfaceVariant
                  : null,
              fontFeatures: const [FontFeature.tabularFigures()],
              fontWeight: strong ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ],
      ),
    ),
  );
}
