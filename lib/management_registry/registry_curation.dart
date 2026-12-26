part of 'management_registry_screen.dart';

const _issueStates = {
  'open': 'Открытые',
  'deferred': 'Нужны документы',
  'resolved': 'Закрытые',
  'all': 'Все вопросы',
};

class _IssueFilters extends StatefulWidget {
  const _IssueFilters(this.category, this.status);
  final String category, status;
  @override
  State<_IssueFilters> createState() => _IssueFiltersState();
}

class _IssueFiltersState extends State<_IssueFilters> {
  late String category = widget.category, status = widget.status;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Отбор вопросов'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _dropdown(
            'Состояние',
            status,
            _issueStates,
            (v) => setState(() => status = v),
          ),
          _dropdown('Категория', category, const {
            '': 'Все категории',
            'Компания': 'Компания',
            'Лицензия': 'Лицензия',
            'Адрес': 'Адрес',
            'Срок': 'Срок',
            'Разные УК': 'Разные УК',
            'Разные основания': 'Разные основания',
            'Пропала строка': 'Пропала строка',
            'Сводка': 'Сводка не сходится',
          }, (v) => setState(() => category = v)),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, ('', 'open')),
        child: const Text('Сбросить'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, (category, status)),
        child: const Text('Применить'),
      ),
    ],
  );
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
                title: 'Закрыть вопросы · ${rows.length}',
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
              _toast(context, 'Закрыто вопросов · ${rows.length}');
            }
          },
          child: const Text('Закрыть с пояснением'),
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
          '№ ${item['id']}',
          if (item['row'] != null) 'строка ${item['row']}',
          _text(item['address']),
        ].where((s) => s.isNotEmpty).join(' · '),
        style: _muted(context),
      ),
      Text(_text(item['message'])),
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
      _toast(context, claim ? 'Вопрос принят в работу' : 'Вопрос освобождён');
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
