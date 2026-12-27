part of 'management_registry_screen.dart';

const _issueStates = {
  'open': 'Открытые',
  'deferred': 'Нужны документы',
  'resolved': 'Закрытые',
  'all': 'Все состояния',
};

class _IssueFilters extends StatefulWidget {
  const _IssueFilters(
    this.category,
    this.status,
    this.source,
    this.categories,
    this.sources,
  );
  final String source;
  final RegistryData categories, sources;
  final String category, status;
  @override
  State<_IssueFilters> createState() => _IssueFiltersState();
}

class _IssueFiltersState extends State<_IssueFilters> {
  late String category = widget.category,
      status = widget.status,
      source = widget.source;

  Widget _select(
    String label,
    String value,
    Map<String, String> items,
    ValueChanged<String> onChanged,
  ) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: DropdownButtonFormField<String>(
      key: ValueKey((label, value)),
      initialValue: value,
      isExpanded: true,
      isDense: false,
      itemHeight: null,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      selectedItemBuilder: (context) => [
        for (final e in items.entries)
          if (e.key == value)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(e.value, softWrap: true),
            )
          else
            const SizedBox.shrink(),
      ],
      items: [
        for (final e in items.entries)
          DropdownMenuItem(
            value: e.key,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(e.value, softWrap: true),
            ),
          ),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final compact = MediaQuery.sizeOf(context).width < 420 * scale;
    final textActionStyle = ButtonStyle(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: 10),
      ),
    );
    final primaryActionStyle = ButtonStyle(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: compact ? 14 : 16, vertical: 10),
      ),
    );
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 24,
        vertical: compact ? 12 : 20,
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 16 : 24,
                compact ? 14 : 20,
                compact ? 16 : 24,
                compact ? 10 : 14,
              ),
              child: const Text(
                'Фильтры замечаний',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: _DialogScrollArea(
                padding: EdgeInsets.fromLTRB(
                  compact ? 16 : 24,
                  compact ? 4 : 8,
                  compact ? 14 : 24,
                  compact ? 14 : 18,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _select(
                      'Состояние',
                      status,
                      _issueStates,
                      (v) => setState(() => status = v),
                    ),
                    _select(
                      'Источник',
                      source,
                      {
                        '': 'Все источники',
                        for (final k in {
                          ..._reviewSources.keys,
                          ...widget.sources.keys,
                          if (source.isNotEmpty) source,
                        })
                          k: _reviewSource(k),
                      },
                      (v) => setState(() => source = v),
                    ),
                    _select(
                      'Тип записи',
                      category,
                      {
                        '': 'Все типы',
                        for (final k in {
                          ..._reviewCategories.keys,
                          ...widget.categories.keys,
                          if (category.isNotEmpty) category,
                        })
                          k: _cardLine([
                            _reviewCategories[k] ?? k,
                            if (source == widget.source &&
                                status == widget.status)
                              _text(widget.categories[k]),
                          ]),
                      },
                      (v) => setState(() => category = v),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 12 : 18,
                compact ? 8 : 10,
                compact ? 12 : 18,
                compact ? 10 : 12,
              ),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  TextButton(
                    style: textActionStyle,
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Отмена'),
                  ),
                  TextButton(
                    style: textActionStyle,
                    onPressed: () => Navigator.pop(context, ('', 'open', '')),
                    child: const Text('Сбросить'),
                  ),
                  FilledButton(
                    style: primaryActionStyle,
                    onPressed: () =>
                        Navigator.pop(context, (category, status, source)),
                    child: const Text('Применить'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

bool _canCurate(RegistryData row, RegistryAccess rights) =>
    rights.canPublish &&
    rights.allows('curate') &&
    rights.covers(_text(row['territory'])) &&
    (row['assigned'] != true || row['mine'] == true);

bool _canGroup(RegistryData row, RegistryAccess rights) =>
    (row['status'] ?? 'open') == 'open' &&
    _canCurate(row, rights) &&
    _text(row['category']).isNotEmpty &&
    _map(row['details'])['overlap'] != true;

Object _groupOf(RegistryData row) =>
    (row['category'], row['source'], row['territory']);

class _GroupAction extends StatelessWidget {
  const _GroupAction({
    required this.rows,
    required this.rights,
    required this.revision,
    required this.clear,
  });
  final List<RegistryData> rows;
  final RegistryAccess rights;
  final int revision;
  final VoidCallback clear;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      const SizedBox(width: 8),
      _badge('${rows.length}', AppTheme.accent(context)),
      Expanded(
        child: TextButton(
          onPressed: () async {
            final ok = await _dialog<bool>(
              context,
              _TextCommand(
                title: 'Закрыть замечания · ${rows.length}',
                route: '/issues/resolve-group',
                rights: rights,
                revision: revision,
                notice:
                    'Все перечисленные замечания будут закрыты с одним пояснением. Назначения УК сохранятся.',
                group: rows,
              ),
            );
            if (ok == true && context.mounted) {
              clear();
              _toast(context, 'Закрыто замечаний · ${rows.length}');
            }
          },
          child: const Text('Закрыть выбранные'),
        ),
      ),
      IconButton(
        onPressed: clear,
        icon: const Icon(Icons.close),
        tooltip: 'Снять выделение',
      ),
    ],
  );
}

Widget _chosenRows(BuildContext context, List<RegistryData> group) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    _gap,
    Text(
      [
        _text(group.first['category']),
        _source(group.first['source']),
        _text(group.first['territory']),
      ].where((s) => s.isNotEmpty).join(' · '),
      style: _strong,
    ),
    for (final item in group) ...[
      const Divider(),
      Text(
        [
          _Review(item).title,
          if (item['row'] != null) 'строка ${item['row']}',
        ].where((s) => s.isNotEmpty).join(' · '),
        style: _muted(context),
      ),
      Text(_Review(item).reason),
    ],
    _gap,
  ],
);

class _IssueClaim extends ConsumerStatefulWidget {
  const _IssueClaim({
    required this.issue,
    required this.rights,
    required this.revision,
    required this.standalone,
  });
  final RegistryData issue;
  final RegistryAccess rights;
  final int revision;
  final bool standalone;
  @override
  ConsumerState<_IssueClaim> createState() => _IssueClaimState();
}

class _IssueClaimState extends ConsumerState<_IssueClaim> {
  bool busy = false;
  Future<void> send() async {
    if (busy || !_canCurate(widget.issue, widget.rights)) return;
    final claim = widget.issue['mine'] != true;
    setState(() => busy = true);
    try {
      await ref.read(registryServiceProvider).submit(
        '/issues/${widget.issue['id']}/claim',
        {'claim': claim, 'revision': widget.revision},
        widget.rights,
      );
      if (!mounted) return;
      refreshRegistry(ref);
      _toast(
        context,
        claim
            ? 'Проверка закреплена за вами'
            : 'Проверка доступна другим кураторам',
      );
      if (widget.standalone) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      if (_accessChanged(e)) refreshRegistry(ref);
      _toast(context, _message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: busy ? null : send,
    icon: Icon(
      widget.issue['mine'] == true
          ? Icons.person_remove_alt_1_outlined
          : Icons.person_add_alt_1_outlined,
    ),
    label: Text(widget.issue['mine'] == true ? 'Освободить' : 'Взять в работу'),
  );
}
