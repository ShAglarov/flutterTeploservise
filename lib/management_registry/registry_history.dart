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
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final compact = MediaQuery.sizeOf(context).width < 420 * scale;
    final hPad = compact ? 14.0 : 18.0;
    final cs = Theme.of(context).colorScheme;
    final hintStyle = TextStyle(
      color: Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.25),
      fontSize: 13,
      height: 1.4,
    );
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 16,
        vertical: compact ? 14 : 18,
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 760,
        height: 740,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                hPad,
                compact ? 8 : 10,
                compact ? 6 : 10,
                compact ? 6 : 8,
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'История версий',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const CloseButton(),
                ],
              ),
            ),
            const Divider(height: 1),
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
                      Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 2),
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 42),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => _dialog<void>(
                            context,
                            _VersionDiff(before: before, after: after),
                          ),
                          child: Text('Сравнить версии $before и $after'),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 2 : 6,
                        ),
                        child: _Pager(
                          total: total,
                          offset: offset,
                          limit: limit,
                          onPage: (next) => setState(() {
                            earlier = before;
                            later = after;
                            offset = next;
                          }),
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: _DialogScrollArea(
                          key: ValueKey(offset),
                          padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Выберите «Было» и «Стало» у нужных выпусков. Версия 0 — пустой реестр.',
                                style: hintStyle,
                              ),
                              const SizedBox(height: 2),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 6,
                                    ),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: before == 0
                                      ? null
                                      : () => setState(() {
                                          earlier = 0;
                                          later = after;
                                        }),
                                  child: const Text('Сравнить с версией 0'),
                                ),
                              ),
                              const SizedBox(height: 6),
                              for (final row in rows)
                                _release(context, row, before, after),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _release(
    BuildContext context,
    RegistryData row,
    int before,
    int after,
  ) {
    final number = row['revision'] as int;
    final stats = _map(row['stats']);
    final isBefore = number == before;
    final isAfter = number == after;
    final beforeDisabled = number >= after;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final afterAccent = isDark
        ? const Color(0xFF0A74E8)
        : const Color(0xFF0066D6);
    final beforeAccent = isDark
        ? const Color(0xFF734AE8)
        : const Color(0xFF6236CC);
    final cardColor = isAfter
        ? afterAccent.withAlpha(isDark ? 36 : 20)
        : isBefore
        ? beforeAccent.withAlpha(isDark ? 36 : 20)
        : cs.onSurface.withAlpha(isDark ? 12 : 7);
    final cardBorder = isAfter
        ? afterAccent.withAlpha(isDark ? 200 : 165)
        : isBefore
        ? beforeAccent.withAlpha(isDark ? 200 : 165)
        : isDark
        ? Colors.white.withAlpha(28)
        : Colors.black.withAlpha(22);
    final metaStyle = TextStyle(
      color: Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22),
      fontSize: 13,
      height: 1.4,
    );
    final baseLabel =
        Theme.of(context).textTheme.labelLarge ?? const TextStyle(fontSize: 14);
    final unselectedBg = isDark ? const Color(0xFF222B40) : Colors.white;
    final unselectedBorder = isDark
        ? Colors.white.withAlpha(82)
        : Colors.black.withAlpha(70);
    final disabledBorder = isDark
        ? Colors.white.withAlpha(42)
        : Colors.black.withAlpha(42);
    final disabledText = cs.onSurface.withAlpha(isDark ? 128 : 125);
    final description = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Версия $number · ${_source(row['source'])}', style: _strong),
        const SizedBox(height: 4),
        Text(
          [
            _publicationTime(row['created_at']),
            if (row['reverts'] != null) 'Отмена версии ${row['reverts']}',
            for (final e in stats.entries)
              if (e.value is num && e.value > 0 && _labels.containsKey(e.key))
                '${_labels[e.key]} · ${e.value}',
          ].where((s) => s.isNotEmpty).join(' · '),
          style: metaStyle,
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
      spacing: 8,
      runSpacing: 6,
      children: [
        ChoiceChip(
          key: ValueKey('before-$number'),
          showCheckmark: true,
          checkmarkColor: Colors.white,
          selectedColor: beforeAccent,
          backgroundColor: unselectedBg,
          disabledColor: Colors.transparent,
          side: BorderSide(
            color: isBefore
                ? beforeAccent
                : beforeDisabled
                ? disabledBorder
                : unselectedBorder,
            width: isBefore ? 1.2 : 1,
          ),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          label: Text(
            'Было',
            style: baseLabel.copyWith(
              color: isBefore
                  ? Colors.white
                  : beforeDisabled
                  ? disabledText
                  : cs.onSurface,
              fontWeight: isBefore ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          selected: isBefore,
          onSelected: beforeDisabled
              ? null
              : (_) => setState(() {
                  earlier = number;
                  later = after;
                }),
        ),
        ChoiceChip(
          key: ValueKey('after-$number'),
          showCheckmark: true,
          checkmarkColor: Colors.white,
          selectedColor: afterAccent,
          backgroundColor: unselectedBg,
          side: BorderSide(
            color: isAfter ? afterAccent : unselectedBorder,
            width: isAfter ? 1.2 : 1,
          ),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          label: Text(
            'Стало',
            style: baseLabel.copyWith(
              color: isAfter ? Colors.white : cs.onSurface,
              fontWeight: isAfter ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          selected: isAfter,
          onSelected: (_) => setState(() {
            later = number;
            earlier = before < number ? before : number - 1;
          }),
        ),
      ],
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: cardColor,
        border: Border.all(
          color: cardBorder,
          width: isBefore || isAfter ? 1.4 : 1,
        ),
      ),
      child: LayoutBuilder(
        builder: (_, box) => box.maxWidth < 500
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [description, const SizedBox(height: 8), actions],
              )
            : Row(
                children: [
                  Expanded(child: description),
                  const SizedBox(width: 12),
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
