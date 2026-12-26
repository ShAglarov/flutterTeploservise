part of 'management_registry_screen.dart';

String _publicationTime(dynamic value) {
  final time = DateTime.tryParse(_text(value));
  if (time == null || !_text(value).contains(':')) return _date(value);
  final local = time.isUtc ? time.add(const Duration(hours: 3)) : time;
  final hm = local.toIso8601String().substring(11, 16);
  return '${_date(local)} · $hm${time.isUtc ? ' мск' : ''}';
}

bool _canExport(PermissionSnapshot p) =>
    p.hasPermission(PermissionKey.managementCompanyRead) &&
    p.hasPermission(PermissionKey.managementCompanyExport) &&
    p.hasPermission(PermissionKey.dataExport);

Future<void> _exportHouses(
  BuildContext context,
  WidgetRef ref,
  RegistryData filters,
  List<String> labels,
  VoidCallback started,
) async {
  final service = ref.read(registryServiceProvider);
  bool allowed() {
    if (!context.mounted ||
        !ref.context.mounted ||
        ref.read(isOfflineProvider) ||
        ref.read(registryServiceProvider) != service) {
      return false;
    }
    final rights = ref.read(permissionStateProvider);
    return _canExport(rights) &&
        (filters['mine'] != true ||
            rights.hasPermission(PermissionKey.savedLocationRead));
  }

  if (!allowed()) return;
  final date = _date(filters['as_of']);
  final confirmed = await _confirm(
    context,
    'Выгрузить дома в Excel?',
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _values(context, {
          'На дату': date,
          'Поиск': filters['q'],
          'Выборка': labels.isEmpty ? 'Вся республика' : labels.join(' · '),
        }),
        const Text(
          'В книгу XLSX войдут все страницы этой выборки. Характеристики и заметки вашей организации сохранятся только в приложении.',
        ),
      ],
    ),
    accept: 'Выгрузить',
  );
  if (!confirmed || !context.mounted || !allowed()) return;
  try {
    started();
    final bytes = await service.exportHouses(filters);
    if (!context.mounted || !allowed()) return;
    await FileExportHelper.exportBytes(
      bytes: bytes,
      mimeType: RegistryService.xlsxType,
      fileName:
          'Управление МКД на $date — ${DateTime.now().millisecondsSinceEpoch}.xlsx',
    );
  } catch (e) {
    if (!context.mounted || !allowed()) return;
    if (_accessChanged(e)) refreshRegistry(ref);
    _toast(context, e is FormatException ? e.message : _message(e));
  }
}

class _RevisionHistory extends StatefulWidget {
  const _RevisionHistory();
  @override
  State<_RevisionHistory> createState() => _RevisionHistoryState();
}

class _RevisionHistoryState extends State<_RevisionHistory> {
  int offset = 0;
  static const limit = 25;
  int? earlier, later;
  @override
  Widget build(
    BuildContext context,
  ) => _tableDialog(context, 'История версий', [
    Expanded(
      child: _Load(
        request: registryRequest('/releases', {
          'limit': limit,
          'offset': offset,
        }),
        builder: (data) {
          final rows = _items(data['items']);
          final total = _integer(data['total']) ?? rows.length;
          if (rows.isEmpty) {
            return _empty(
              'Выпусков пока нет',
              'После первой публикации здесь появится история реестра.',
            );
          }
          final latest = _integer(rows.first['revision'])!;
          final after = later ?? latest;
          final before = earlier ?? after - 1;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                onPressed: () => _dialog<void>(
                  context,
                  _VersionDiff(before: before, after: after),
                ),
                child: Text('Сравнить версии $before и $after'),
              ),
              _Pager(
                total: total,
                offset: offset,
                limit: limit,
                onPage: (next) => setState(() {
                  earlier = before;
                  later = after;
                  offset = next;
                }),
              ),
              Expanded(
                child: ListView(
                  key: ValueKey(offset),
                  children: [
                    Text(
                      'Выберите «Было» и «Стало» у нужных выпусков. Версия 0 — пустой реестр.',
                      style: _muted(context),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: before == 0
                            ? null
                            : () => setState(() {
                                earlier = 0;
                                later = after;
                              }),
                        child: const Text('Сравнить с версией 0'),
                      ),
                    ),
                    for (final row in rows)
                      _release(context, row, before, after),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  ]);

  Widget _release(
    BuildContext context,
    RegistryData row,
    int before,
    int after,
  ) {
    final number = row['revision'] as int;
    final stats = _map(row['stats']);
    final selected = number == before || number == after;
    final description = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Версия $number · ${_source(row['source'])}', style: _strong),
        Text(
          [
            _publicationTime(row['created_at']),
            if (row['reverts'] != null) 'Отмена версии ${row['reverts']}',
            for (final e in stats.entries)
              if (e.value is num && e.value > 0 && _labels.containsKey(e.key))
                '${_labels[e.key]} · ${e.value}',
          ].where((s) => s.isNotEmpty).join(' · '),
          style: _muted(context),
        ),
        if (const {'merge', 'house_merge', 'archive'}.contains(row['source']))
          Consumer(
            builder: (context, ref, _) {
              final rights = ref.watch(registryAccessProvider).value;
              final revision = _integer(
                ref.watch(registryRevisionProvider).value?['revision'],
              );
              if (rights == null ||
                  !rights.canEditCompanies ||
                  !rights.allows('curate') ||
                  !rights.allows('revert') ||
                  revision == null) {
                return const SizedBox.shrink();
              }
              return TextButton.icon(
                icon: const Icon(Icons.undo, size: 18),
                label: Text('Проверить отмену версии $number'),
                onPressed: () async {
                  final ok = await _dialog<bool>(
                    context,
                    _TextCommand(
                      title: 'Отменить выпуск № $number',
                      rights: rights,
                      revision: revision,
                      revert: true,
                      route: '/releases/$number/revert',
                      notice:
                          'Отмена операции «${_source(row['source'])}» коснётся всех организаций. История сохраняется. Проверьте связанные изменения.',
                    ),
                  );
                  if (ok == true && context.mounted) {
                    _toast(context, 'Отмена выпуска опубликована.');
                  }
                },
              );
            },
          ),
      ],
    );
    final actions = Wrap(
      spacing: 6,
      children: [
        ChoiceChip(
          key: ValueKey('before-$number'),
          label: Text('Было', style: Theme.of(context).textTheme.labelLarge),
          selected: number == before,
          onSelected: number >= after
              ? null
              : (_) => setState(() {
                  earlier = number;
                  later = after;
                }),
        ),
        ChoiceChip(
          key: ValueKey('after-$number'),
          label: Text('Стало', style: Theme.of(context).textTheme.labelLarge),
          selected: number == after,
          onSelected: (_) => setState(() {
            later = number;
            earlier = before < number ? before : number - 1;
          }),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: selected ? AppTheme.accent(context).withAlpha(16) : null,
      ),
      child: LayoutBuilder(
        builder: (_, box) => box.maxWidth < 500
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [description, actions],
              )
            : Row(
                children: [
                  Expanded(child: description),
                  actions,
                ],
              ),
      ),
    );
  }
}

class _VersionDiff extends StatefulWidget {
  const _VersionDiff({
    required this.before,
    required this.after,
    this.query = '',
  });
  final int before, after;
  final String query;
  @override
  State<_VersionDiff> createState() => _VersionDiffState();
}

class _VersionDiffState extends State<_VersionDiff> {
  late final search = TextEditingController(text: widget.query);
  Timer? timer;
  late String q = widget.query;
  int offset = 0;
  static const limit = 50;

  void onSearch(String text) {
    timer?.cancel();
    setState(() {});
    timer = Timer(const Duration(milliseconds: 330), () {
      if (mounted) {
        setState(() {
          q = text.trim();
          offset = 0;
        });
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _tableDialog(
    context,
    'Версии ${widget.before} и ${widget.after}',
    [
      IosSearchBar(
        controller: search,
        onChanged: onSearch,
        onClear: () => onSearch(''),
        hintText: 'Адрес, организация или ИНН',
      ),
      Expanded(
        child: _Load(
          request: registryRequest('/diff', {
            'before': widget.before,
            'after': widget.after,
            'offset': offset,
            'limit': limit,
            if (q.isNotEmpty) 'q': q,
          }),
          builder: (data) {
            final rows = _items(data['items']);
            if (rows.isEmpty) {
              return _empty(
                'Нет изменений',
                q.isEmpty
                    ? 'Опубликованные сведения совпадают.'
                    : 'Попробуйте другой запрос.',
              );
            }
            return Column(
              children: [
                _Pager(
                  total: data['total'],
                  offset: offset,
                  limit: limit,
                  onPage: (next) => setState(() => offset = next),
                ),
                Expanded(
                  child: ListView.builder(
                    key: ValueKey((q, offset)),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: rows.length,
                    itemBuilder: (context, index) =>
                        _changeTile(context, rows[index], index, history: true),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ],
  );
}
