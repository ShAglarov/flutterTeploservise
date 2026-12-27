part of 'management_registry_screen.dart';

enum _CompanyTab {
  houses('Дома', Icons.apartment_rounded),
  licenses('Лицензии', Icons.description_outlined),
  profile('Реквизиты', Icons.badge_outlined),
  history('История', Icons.history_rounded);

  const _CompanyTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

String _houseCount(int count) {
  final plural = switch (count % 100) {
    >= 11 && <= 14 => 'домов',
    _ => switch (count % 10) {
      1 => 'дом',
      2 || 3 || 4 => 'дома',
      _ => 'домов',
    },
  };
  return '$count $plural';
}

class _CompanyCard extends StatefulWidget {
  const _CompanyCard({
    required this.row,
    required this.rights,
    required this.canSeeLocal,
    this.asOf,
    this.knownAt,
    this.territory,
  });
  final RegistryData row;
  final RegistryAccess rights;
  final bool canSeeLocal;
  final String? asOf, knownAt, territory;
  @override
  State<_CompanyCard> createState() => _CompanyCardState();
}

class _CompanyCardState extends State<_CompanyCard> {
  final _scroll = ScrollController(keepScrollOffset: false);
  final _search = TextEditingController();
  Timer? _debounce;
  _CompanyTab tab = _CompanyTab.houses;
  bool showFilters = false, expanded = false, mine = false;
  bool _canScroll = false, _hasMoreBelow = false, _syncScheduled = false;
  String query = '';
  String get city => _text(widget.territory);
  Set<String> get numbers => _items(
    widget.row['licenses'],
  ).map((l) => _text(l['number'])).where((v) => v.isNotEmpty).toSet();

  int offset = 0;
  String basis = '', license = '', state = '', order = 'address';
  bool get writable =>
      widget.row['archived'] != true &&
      widget.asOf == null &&
      widget.knownAt == null &&
      widget.rights.canEditCompanies &&
      widget.row['revision'] != null;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncScrollFromController);
    _scheduleScrollSync();
  }

  @override
  void didUpdateWidget(covariant _CompanyCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.territory != oldWidget.territory) offset = 0;
    if ((mine && !widget.canSeeLocal) ||
        (license.isNotEmpty && !numbers.contains(license))) {
      if (!widget.canSeeLocal) mine = false;
      if (!numbers.contains(license)) license = '';
      offset = 0;
    }
    _scheduleScrollSync();
  }

  @override
  void dispose() {
    _scroll.removeListener(_syncScrollFromController);
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scheduleScrollSync() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      _syncScrollFromController();
    });
  }

  void _syncScrollFromController() {
    if (!mounted || !_scroll.hasClients || !_scroll.position.hasContentDimensions) {
      return;
    }
    final metrics = _scroll.position;
    if (metrics.axis != Axis.vertical) return;
    final canScroll = metrics.maxScrollExtent > 1;
    final hasBelow = canScroll && metrics.pixels < metrics.maxScrollExtent - 2;
    if (canScroll != _canScroll || hasBelow != _hasMoreBelow) {
      setState(() {
        _canScroll = canScroll;
        _hasMoreBelow = hasBelow;
      });
    }
  }

  void _goTo(_CompanyTab page) {
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      tab = page;
      expanded = false;
    });
    _scheduleScrollSync();
  }

  void _resetHouses({String number = ''}) {
    _debounce?.cancel();
    _search.clear();
    setState(() {
      query = basis = state = '';
      mine = showFilters = false;
      license = number;
      order = 'address';
      offset = 0;
    });
  }

  void _find(String value, {bool now = false}) {
    _debounce?.cancel();
    void apply() => setState(() {
      query = value.trim();
      offset = 0;
    });
    if (now || value.isEmpty) {
      apply();
    } else {
      _debounce = Timer(const Duration(milliseconds: 350), apply);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final compact = box.maxWidth < 440;
      final pad = compact ? 13.0 : 20.0;
      final nav = _tabs(context);
      // A sliver keeps navigation close at hand for a long list, but a
      // keyboard or an enlarged font must still leave room for the content.
      final pin =
          box.maxHeight > 280 * MediaQuery.textScalerOf(context).scale(1);
      final showScrollCue =
          tab == _CompanyTab.licenses ||
          tab == _CompanyTab.history ||
          (tab == _CompanyTab.houses && showFilters);
      return IosGlassCard(
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) {
              if (n.depth != 0 || n.metrics.axis != Axis.vertical) {
                return false;
              }
              _scheduleScrollSync();
              return false;
            },
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: showScrollCue && _canScroll,
              thickness: showScrollCue ? 4 : 0,
              radius: const Radius.circular(4),
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) {
                  if (!showScrollCue || !_hasMoreBelow) {
                    return const LinearGradient(
                      colors: [Colors.black, Colors.black],
                    ).createShader(bounds);
                  }
                  final h = bounds.height <= 0 ? 1.0 : bounds.height;
                  final bStop = (1.0 - 20.0 / h).clamp(0.85, 1.0);
                  return LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const [
                      Colors.black,
                      Colors.black,
                      Colors.transparent,
                    ],
                    stops: [0.0, bStop, 1.0],
                  ).createShader(bounds);
                },
                child: CustomScrollView(
                  controller: _scroll,
                  primary: false,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          pad,
                          compact ? 11 : 16,
                          pad,
                          compact ? 5 : 6,
                        ),
                        child: _identity(context, compact: compact),
                      ),
                    ),
                    if (pin)
                      PinnedHeaderSliver(child: nav)
                    else
                      SliverToBoxAdapter(child: nav),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          pad,
                          compact ? 12 : 16,
                          pad,
                          20,
                        ),
                        child: switch (tab) {
                          _CompanyTab.houses => _houses(context),
                          _CompanyTab.licenses => _licenses(context),
                          _CompanyTab.profile => _profile(context),
                          _CompanyTab.history => _CompanyHistory(
                            company: widget,
                            openHouse: (id) => _open(
                              context,
                              houseId: id,
                              asOf: widget.asOf,
                              knownAt: widget.knownAt,
                              territory: widget.territory,
                            ),
                          ),
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _identity(BuildContext context, {required bool compact}) {
    final r = widget.row;
    final accent = _accentText(context);
    final cs = Theme.of(context).colorScheme;
    final subColor = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.25);
    final counts = _map(r['counts']);
    final total = _integer(counts['total']);
    final linked = widget.canSeeLocal ? _integer(counts['mine']) : null;
    final innText = _text(r['inn']);
    final title = compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  _text(r['name'], 'Организация № ${r['id']}'),
                  style: _strong.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.22,
                  ),
                ),
              ),
              if (innText.isNotEmpty) ...[
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(Icons.business_rounded, color: accent, size: 15),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'ИНН $innText',
                        style: TextStyle(
                          color: subColor,
                          fontSize: 12.5,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          )
        : Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: accent.withAlpha(25),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(11),
                  child: Icon(Icons.business_rounded, color: accent, size: 25),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        _text(r['name'], 'Организация № ${r['id']}'),
                        style: _strong.copyWith(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (innText.isNotEmpty)
                      Text(
                        'ИНН $innText',
                        style: _muted(context).copyWith(fontSize: 13),
                      ),
                  ],
                ),
              ),
            ],
          );
    // The company endpoint always reports region-wide totals. City and
    // filter counts come exclusively from the paged house response.
    final summary = Semantics(
      expanded: expanded,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => expanded = !expanded),
        child: Ink(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 6 : 8,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: cs.onSurface.withAlpha(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'По всей республике',
                      style: compact
                          ? TextStyle(
                              color: subColor,
                              fontSize: 12,
                              height: 1.25,
                            )
                          : _muted(context),
                    ),
                    Text(
                      _cardLine([
                        if (total != null) _houseCount(total),
                        if (linked != null) '$linked на моей карте',
                      ]),
                      style: _strong.copyWith(
                        fontSize: compact ? 13.5 : 14,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: compact ? 6 : 10),
              Icon(
                expanded ? Icons.expand_less : Icons.expand_more,
                size: 20,
                color: accent,
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            if (total == null) return title;
            final scale = MediaQuery.textScalerOf(context).scale(1);
            if (box.maxWidth < 540 * scale) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  title,
                  SizedBox(height: compact ? 6 : 10),
                  summary,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: title),
                const SizedBox(width: 14),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .47),
                  child: summary,
                ),
              ],
            );
          },
        ),
        if (expanded) ...[
          SizedBox(height: compact ? 8 : 10),
          _summaryDetails(context, counts, linked, compact: compact),
        ],
        if (widget.asOf != null)
          _info(context, 'Дома на ${_date(widget.asOf)}'),
        if (widget.knownAt != null)
          _info(
            context,
            'Было известно на ${_date(widget.knownAt)}. Изменения отключены.',
          ),
        if (r['archived'] == true)
          _info(
            context,
            'Архивная карточка. Назначение новых домов недоступно.',
          ),
        if (r['merged_into'] != null)
          OutlinedButton(
            onPressed: () => _open(
              context,
              companyId: r['merged_into'],
              asOf: widget.asOf,
              knownAt: widget.knownAt,
              territory: widget.territory,
            ),
            child: const Text('Открыть объединённую карточку'),
          ),
      ],
    );
  }

  Widget _summaryDetails(
    BuildContext context,
    RegistryData counts,
    int? linked, {
    required bool compact,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final labelInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.14)!;
    final zeroInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.3)!;
    final dividerColor = isDark
        ? Colors.white.withAlpha(32)
        : Colors.black.withAlpha(24);
    final borderColor = isDark
        ? Colors.white.withAlpha(40)
        : Colors.black.withAlpha(28);
    final items = <(String, String)>[
      for (final e in {
        for (final e in _bases.entries) e.value: counts[e.key],
        if ((_integer(counts['basis_review']) ?? 0) > 0)
          'Основание уточняется': counts['basis_review'],
      }.entries)
        if (_text(e.value).isNotEmpty) (e.key, _text(e.value)),
    ];
    if (items.isEmpty && linked == null) return const SizedBox.shrink();
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 5 : 8,
      ),
      decoration: BoxDecoration(
        color: cs.onSurface.withAlpha(isDark ? 14 : 7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Container(height: 1, color: dividerColor),
              Padding(
                padding: EdgeInsets.symmetric(vertical: compact ? 3.5 : 5.5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        items[i].$1,
                        style: TextStyle(
                          fontSize: compact ? 13 : 13.5,
                          fontWeight: FontWeight.w500,
                          height: 1.25,
                          color: labelInk,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: 24,
                        maxWidth: box.maxWidth * 0.35,
                      ),
                      child: SelectableText(
                        items[i].$2,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: compact ? 13.5 : 14.5,
                          fontWeight: items[i].$2 == '0'
                              ? FontWeight.w600
                              : FontWeight.w700,
                          height: 1.25,
                          color: items[i].$2 == '0' ? zeroInk : cs.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (linked != null) ...[
              if (items.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(
                    top: compact ? 3 : 6,
                    bottom: compact ? 5 : 7,
                  ),
                  child: Container(height: 1, color: dividerColor),
                ),
              Text(
                '«На моей карте» означает, что адрес связан с карточкой дома вашей организации. Сверка с ГИС ЖКХ проводится отдельно.',
                style: TextStyle(
                  fontSize: compact ? 12 : 12.5,
                  fontWeight: FontWeight.w500,
                  height: 1.32,
                  color: labelInk,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tabs(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = _accentText(context);
    return Material(
      color: colors.surface,
      child: LayoutBuilder(
        builder: (context, box) {
          final width =
              box.maxWidth / MediaQuery.textScalerOf(context).scale(1);
          final columns = width < 333 ? 2 : 4;
          final icons = width >= 500;
          return Column(
            children: [
              for (var start = 0; start < 4; start += columns)
                Row(
                  children: [
                    for (final item
                        in _CompanyTab.values.skip(start).take(columns))
                      Expanded(
                        flex: columns == 2
                            ? 10
                            : switch (item) {
                                _CompanyTab.houses => 8,
                                _CompanyTab.profile => 12,
                                _ => 10,
                              },
                        child: Semantics(
                          selected: item == tab,
                          button: true,
                          child: InkWell(
                            onTap: () => _goTo(item),
                            child: Container(
                              constraints: BoxConstraints(
                                minHeight: columns == 2 ? 40 : 48,
                              ),
                              padding: EdgeInsets.symmetric(
                                vertical: columns == 2 ? 6 : 9,
                                horizontal: 4,
                              ),
                              decoration: BoxDecoration(
                                color: item == tab
                                    ? accent.withAlpha(16)
                                    : null,
                                border: Border(
                                  bottom: BorderSide(
                                    color: item == tab
                                        ? accent
                                        : colors.onSurface.withAlpha(28),
                                    width: item == tab ? 2.5 : 1,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (icons) ...[
                                    Icon(
                                      item.icon,
                                      size: 18,
                                      color: item == tab
                                          ? accent
                                          : colors.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Flexible(
                                    child: Text(
                                      item.label,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 1.25,
                                        fontWeight: item == tab
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: item == tab
                                            ? accent
                                            : colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _heading(String label) => Semantics(
    header: true,
    child: Text(
      label,
      style: _strong.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
    ),
  );

  Widget _profile(BuildContext context) {
    final r = widget.row;
    final dates = _map(r['dates']);
    final summaries = _items(r['summaries']);
    final originals =
        widget.rights.allows('originals') &&
        widget.rights.territories.isEmpty &&
        widget.knownAt == null;
    final curate = writable && widget.rights.allows('curate');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading('Сведения об организации'),
        _gap,
        if (r['full_name'] != null && r['full_name'] != r['name']) ...[
          SelectableText(
            _text(r['full_name']),
            style: _strong.copyWith(fontSize: 14),
          ),
          _gap,
        ],
        _values(context, {
          if (r['aliases'] is List)
            'Прежние названия': (r['aliases'] as List).join(', '),
          'ИНН': r['inn'],
          'Правовая форма': r['legal_form'],
          'ОГРН / ОГРНИП': r['ogrn'],
          'Адрес': r['address'],
          'Телефон': r['phone'],
          'Эл. почта': r['email'],
        }),
        if (writable)
          OutlinedButton.icon(
            onPressed: () =>
                _editCompany(context, widget.rights, r, r['revision']),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Изменить реквизиты'),
          ),
        if (dates.isNotEmpty || originals) ...[
          const Divider(height: 32),
          _heading('Источники сведений'),
          _gap,
          if (dates.isNotEmpty) _sourceDates(context, dates),
          if (originals) ...[
            if (dates.isNotEmpty) const SizedBox(height: 6),
            TextButton.icon(
              icon: const Icon(Icons.table_rows_outlined),
              label: const Text('Строки из загруженных файлов'),
              onPressed: () =>
                  _dialog<void>(context, _OriginalRows(row: r, company: true)),
            ),
          ],
        ],
        if (summaries.isNotEmpty) _gjiSummaries(context, summaries),
        if (curate) ...[
          const Divider(height: 32),
          _archiveMenu(context, r),
        ],
      ],
    );
  }

  Widget _archiveMenu(BuildContext context, RegistryData r) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final hasInn = _text(r['inn']).isNotEmpty;
    final menuBg = isDark ? cs.surfaceContainerHighest : cs.surface;
    final menuBorder = isDark
        ? Colors.white.withAlpha(56)
        : Colors.black.withAlpha(42);
    final dividerColor = isDark
        ? Colors.white.withAlpha(32)
        : Colors.black.withAlpha(24);
    final archiveAccent = AppTheme.orange(context);
    final archiveInk = isDark
        ? const Color(0xFFFFB340)
        : const Color(0xFFB45309);
    final mergeAccent = AppTheme.accent(context);
    final mergeInk = _accentText(context);

    Widget itemContent({
      required IconData icon,
      required String label,
      required Color accent,
      required Color ink,
    }) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: accent.withAlpha(isDark ? 36 : 22),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: accent.withAlpha(isDark ? 80 : 60),
              width: 0.8,
            ),
          ),
          child: Icon(icon, size: 18, color: ink),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: ink,
            ),
          ),
        ),
      ],
    );

    return PopupMenuButton<String>(
      tooltip: 'Архив и дубликаты',
      color: menuBg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      menuPadding: const EdgeInsets.symmetric(vertical: 6),
      constraints: const BoxConstraints(minWidth: 232, maxWidth: 296),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: menuBorder, width: 1),
      ),
      onSelected: (mode) => _companyAction(context, widget.rights, r, mode),
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          value: 'archive',
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: itemContent(
            icon: Icons.archive_outlined,
            label: 'Перенести в архив',
            accent: archiveAccent,
            ink: archiveInk,
          ),
        ),
        if (hasInn)
          PopupMenuDivider(
            height: 9,
            thickness: 0.8,
            indent: 12,
            endIndent: 12,
            color: dividerColor,
          ),
        if (hasInn)
          PopupMenuItem<String>(
            value: 'merge',
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: itemContent(
              icon: Icons.merge_rounded,
              label: 'Объединить дубликаты',
              accent: mergeAccent,
              ink: mergeInk,
            ),
          ),
      ],
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Архив и дубликаты'),
            Icon(Icons.arrow_drop_down_rounded, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _sourceDates(BuildContext context, RegistryData dates) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final labelInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.14)!;
    final dividerColor = isDark
        ? Colors.white.withAlpha(32)
        : Colors.black.withAlpha(24);
    final borderColor = isDark
        ? Colors.white.withAlpha(40)
        : Colors.black.withAlpha(28);
    final items = <(String, String)>[
      for (final e in dates.entries)
        if (_text(_date(e.value)).isNotEmpty) (_source(e.key), _date(e.value)),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: cs.onSurface.withAlpha(isDark ? 14 : 7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Container(height: 1, color: dividerColor),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        items[i].$1,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                          color: labelInk,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: box.maxWidth * 0.48,
                      ),
                      child: SelectableText(
                        items[i].$2,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          color: cs.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _gjiSummaries(BuildContext context, List<RegistryData> summaries) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final labelInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.14)!;
    final zeroInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.3)!;
    final dividerColor = isDark
        ? Colors.white.withAlpha(32)
        : Colors.black.withAlpha(24);
    final borderColor = isDark
        ? Colors.white.withAlpha(40)
        : Colors.black.withAlpha(28);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      title: const Text('Сводка реестра организаций', style: _strong),
      children: [
        Text(
          'Здесь указаны итоги из файла ГЖИ на дату документа. Список конкретных адресов смотрите во вкладке «Дома».',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            height: 1.38,
            color: labelInk,
          ),
        ),
        const SizedBox(height: 10),
        for (var idx = 0; idx < summaries.length; idx++) ...[
          if (idx > 0) const SizedBox(height: 10),
          Builder(
            builder: (context) {
              final s = summaries[idx];
              final title = [
                _text(s['territory']),
                _date(s['as_of']),
              ].where((v) => v.isNotEmpty).join(' · ');
              final metrics = <(String, String)>[
                for (final e in {
                  'По лицензии': s['licensed'],
                  'Временно': s['temporary'],
                  'Всего по сводке': s['total'],
                  'Площадь, м²': s['area'],
                  'Подтверждено на дату документа': s['matched_total'],
                  'Разница со сводкой': s['difference'],
                }.entries)
                  if (_text(e.value).isNotEmpty) (e.key, _text(e.value)),
              ];
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: cs.onSurface.withAlpha(isDark ? 14 : 7),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: LayoutBuilder(
                  builder: (context, box) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (title.isNotEmpty) ...[
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                            color: cs.onSurface,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (metrics.isNotEmpty) const SizedBox(height: 6),
                      ],
                      for (var i = 0; i < metrics.length; i++) ...[
                        if (i > 0) Container(height: 1, color: dividerColor),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5.5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Expanded(
                                child: Text(
                                  metrics[i].$1,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                    height: 1.3,
                                    color: labelInk,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  minWidth: 24,
                                  maxWidth: box.maxWidth * 0.45,
                                ),
                                child: SelectableText(
                                  metrics[i].$2,
                                  textAlign: TextAlign.end,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: metrics[i].$2 == '0'
                                        ? FontWeight.w600
                                        : FontWeight.w700,
                                    height: 1.28,
                                    color: metrics[i].$2 == '0'
                                        ? zeroInk
                                        : cs.onSurface,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (metrics.isNotEmpty || title.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 7),
                          child: Container(height: 1, color: dividerColor),
                        ),
                      Text(
                        s['difference'] == null
                            ? 'Нет сопоставимых данных на дату документа.'
                            : 'Разница показывает, на сколько подтверждённых адресов больше или меньше, чем в сводке ГЖИ.',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          height: 1.38,
                          color: labelInk,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _licenses(BuildContext context) {
    final licenses = _items(widget.row['licenses']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading('Лицензии организации · ${licenses.length}'),
        _gap,
        if (licenses.isEmpty)
          Text('Сведения о лицензиях не поступали.', style: _muted(context)),

        for (final entry in licenses)
          _license(context, entry, single: licenses.length == 1),
      ],
    );
  }

  Widget _license(
    BuildContext context,
    RegistryData entry, {
    required bool single,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusRaw = _text(entry['status']);
    final isTerminated = statusRaw == 'Прекращена';
    final statusLabel = statusRaw == 'Без отметки о прекращении'
        ? 'В реестре нет сведений о прекращении'
        : statusRaw;
    final statusWidget = statusRaw.isEmpty
        ? null
        : isTerminated
        ? _badge(statusLabel, AppTheme.orange(context))
        : DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              color: cs.onSurface.withAlpha(isDark ? 24 : 12),
              border: Border.all(
                color: isDark
                    ? Colors.white.withAlpha(64)
                    : Colors.black.withAlpha(42),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Text(
                statusLabel,
                style: TextStyle(
                  color: cs.onSurface.withAlpha(isDark ? 240 : 230),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
          );
    final keyStyle = TextStyle(
      color: Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.22),
      fontSize: 13,
      height: 1.4,
    );
    final fields = <String, dynamic>{
      'Выдана': _date(entry['issued_on']),
      'Кем выдана': entry['authority'],
      'Номер приказа': entry['order_number'],
      'Дата приказа': _date(entry['order_date']),
      'Сведения на': _date(entry['as_of']),
      'Прекращена': _date(entry['terminated_on']),
      'Продлена до': _date(entry['renewed_until']),
      'Переоформлена': _date(entry['reissued_on']),
      'Решение': entry['decision'],
    };
    final title = Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('№ ${_text(entry['number'], 'не указан')}', style: _strong),
        ?statusWidget,
      ],
    );
    final details = <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final e in fields.entries)
            if (_text(e.value).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 4, child: Text(e.key, style: keyStyle)),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 7,
                      child: SelectableText(
                        _text(e.value),
                        style: const TextStyle(fontSize: 13.5, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
      for (final event in _items(entry['events']))
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: SelectableText(
            [
              _date(event['date']),
              switch (event['type']) {
                'reissue' => 'Переоформление',
                'duplicate' => 'Выдан дубликат',
                'court' => 'Решение суда',
                'termination' => 'Прекращение',
                'renewal' => 'Продление',
                _ => _text(event['type']),
              },
              if (_text(event['number']).isNotEmpty) '№ ${event['number']}',
              _text(event['description']),
            ].where((s) => s.isNotEmpty).join(' · '),
          ),
        ),
      if (_text(entry['number']).isNotEmpty)
        TextButton.icon(
          icon: const Icon(Icons.apartment_rounded, size: 18),
          onPressed: () {
            _resetHouses(number: _text(entry['number']));
            _goTo(_CompanyTab.houses);
          },
          label: const Text('Показать дома этой лицензии'),
        ),
    ];
    if (single) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [title, _gap, ...details],
      );
    }
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: title,
      children: details,
    );
  }

  static const _statuses = {
    '': 'Действующие дома',
    'future': 'Будущие назначения',
    'excluded': 'Исключённые дома',
    'conflict': 'Спорные назначения',
  };

  Widget _houseToolbar(BuildContext context, bool active) {
    final accent = _accentText(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hintColor = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.28);
    final fieldBorder = isDark
        ? Colors.white.withAlpha(72)
        : Colors.black.withAlpha(65);
    return LayoutBuilder(
      builder: (context, box) {
        final full =
            box.maxWidth >= 405 * MediaQuery.textScalerOf(context).scale(1);
        void toggle() {
          FocusScope.of(context).unfocus();
          setState(() => showFilters = !showFilters);
        }

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _search,
                  builder: (context, value, _) => TextField(
                    key: const ValueKey('company-house-search'),
                    controller: _search,
                    onChanged: _find,
                    onSubmitted: (v) => _find(v, now: true),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: cs.onSurface.withAlpha(isDark ? 16 : 8),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 21,
                        color: hintColor,
                      ),
                      hintText: full
                          ? 'Адрес дома или номер документа'
                          : 'Найти адрес',
                      hintStyle: TextStyle(color: hintColor),
                      hintMaxLines: 1,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: fieldBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: accent, width: 1.5),
                      ),
                      suffixIcon: value.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              tooltip: 'Очистить поиск по домам',
                              onPressed: () {
                                _search.clear();
                                _find('');
                              },
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'Фильтры домов',
                child: Semantics(
                  expanded: showFilters,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: accent,
                      minimumSize: const Size(48, 48),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      side: BorderSide(
                        color: accent.withAlpha(
                          active || showFilters ? 160 : 95,
                        ),
                      ),
                      backgroundColor: accent.withAlpha(
                        active || showFilters ? 30 : 12,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: toggle,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.tune_rounded, size: 20),
                        if (full) ...[
                          const SizedBox(width: 6),
                          Text(showFilters ? 'Скрыть' : 'Фильтры'),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _houseSelect(
    BuildContext context,
    String label,
    String value,
    Map<String, String> items,
    ValueChanged<String> onChanged,
  ) {
    final accent = _accentText(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark
        ? Colors.white.withAlpha(65)
        : Colors.black.withAlpha(55);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: DropdownButtonFormField<String>(
        key: ValueKey((label, value)),
        initialValue: value,
        isExpanded: true,
        isDense: false,
        itemHeight: null,
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          floatingLabelStyle: TextStyle(
            color: accent,
            fontSize: 16.5,
            fontWeight: FontWeight.w600,
          ),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 11,
          ),
          constraints: const BoxConstraints(minHeight: 48),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: accent, width: 1.5),
          ),
        ),
        selectedItemBuilder: (context) => [
          for (final e in items.entries)
            if (e.key == value)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  e.value,
                  softWrap: true,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: cs.onSurface,
                  ),
                ),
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
  }

  Widget _filters(List<Widget> fields) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final twoColumns =
          width >= 460 * MediaQuery.textScalerOf(context).scale(16) / 16;
      return Wrap(
        spacing: 12,
        children: [
          for (final field in fields)
            SizedBox(
              width: twoColumns ? (width - 12) / 2 : width,
              child: field,
            ),
        ],
      );
    },
  );

  Widget _houses(BuildContext context) {
    final choices = numbers;
    final options = [
      if (license.isNotEmpty) 'Лицензия № $license',
      if (basis.isNotEmpty) _bases[basis]!,
      if (state.isNotEmpty) _statuses[state]!,
      if (mine) 'На моей карте',
      if (order != 'address') _sortNames[order]!,
    ];
    final hasCriteria = query.isNotEmpty || options.isNotEmpty;
    final heading = switch (state) {
      'future' => 'Предстоящие назначения',
      'excluded' => 'Дома, которыми УК управляла раньше',
      'conflict' => 'Спорные назначения',
      _ => 'Дома в управлении',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(heading),
        _gap,
        _houseToolbar(context, options.isNotEmpty),
        if (showFilters) ...[
          _filters([
            _houseSelect(
              context,
              'Управление',
              state,
              _statuses,
              (v) => setState(() {
                state = v;
                offset = 0;
              }),
            ),
            _houseSelect(
              context,
              'Основание',
              basis,
              {'': 'Все основания', ..._bases},
              (v) => setState(() {
                basis = v;
                if (basis.isNotEmpty && basis != 'license_registry') {
                  license = '';
                }
                offset = 0;
              }),
            ),
            if (choices.isNotEmpty)
              _houseSelect(
                context,
                'Лицензия',
                license,
                {
                  '': 'Все лицензии',
                  for (final n in choices) n: 'Лицензия № $n',
                },
                (v) => setState(() {
                  license = v;
                  if (license.isNotEmpty) basis = '';
                  offset = 0;
                }),
              ),
            _houseSelect(
              context,
              'Сортировка по домам',
              order,
              _sortNames,
              (v) => setState(() {
                order = v;
                offset = 0;
              }),
            ),
          ]),
          if (widget.canSeeLocal)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: mine,
              onChanged: (v) => setState(() {
                mine = v == true;
                offset = 0;
              }),
              title: const Text('Только дома на моей карте'),
            ),
        ],
        if (hasCriteria)
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!showFilters && options.isNotEmpty)
                Text(_cardLine(options), style: _strong.copyWith(fontSize: 13)),
              TextButton.icon(
                onPressed: _resetHouses,
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('Сбросить условия'),
              ),
            ],
          ),
        _gap,
        _Load(
          request: registryRequest('/houses', {
            'company_id': widget.row['id'],
            if (city.isNotEmpty) ...{
              'territory': city,
              'territory_exact': true,
            },
            'limit': 12,
            'offset': offset,
            'as_of': ?widget.asOf,
            'known_at': ?widget.knownAt,
            if (license.isNotEmpty) 'license_number': license,
            if (state.isNotEmpty) 'status': state,
            if (basis.isNotEmpty) 'basis': basis,
            if (query.isNotEmpty) 'q': query,
            if (mine && widget.canSeeLocal) 'mine': true,
            'sort': order,
          }),
          builder: (response) {
            final items = _items(response['items']);
            final total = _integer(response['total']) ?? items.length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: _accentText(context),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        _cardLine([
                          city.isNotEmpty ? city : 'Все города',
                          _houseCount(total),
                        ]),
                        style: _strong.copyWith(color: _accentText(context)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                if (items.isEmpty) ...[
                  Text(
                    offset > 0
                        ? 'Список изменился. Вернитесь на первую страницу.'
                        : hasCriteria
                        ? 'По вашим условиям ничего не найдено. Измените запрос или сбросьте условия.'
                        : city.isEmpty
                        ? 'В реестре пока нет домов под управлением этой организации.'
                        : 'Здесь у организации нет домов в управлении. Выберите другой город в списке организаций.',
                    style: _muted(context).copyWith(fontSize: 14),
                  ),
                  if (offset > 0)
                    TextButton(
                      onPressed: () => setState(() => offset = 0),
                      child: const Text('К началу'),
                    ),
                ] else ...[
                  Text(
                    'Выберите адрес, чтобы увидеть документы и историю управления.',
                    style: _muted(context),
                  ),
                  const SizedBox(height: 10),
                  for (final h in items) ...[
                    const Divider(height: 1),
                    _houseRow(context, h),
                  ],
                ],
                if (total > 12)
                  _Pager(
                    offset: offset,
                    total: total,
                    limit: 12,
                    onPage: (v) {
                      setState(() => offset = v);
                      _goTo(_CompanyTab.houses);
                    },
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _houseRow(BuildContext context, RegistryData h) {
    final selected = _map(h['selected_period']);
    final period = selected.isNotEmpty ? selected : h;
    final label = switch (state) {
      'future' => 'Будущее назначение',
      'excluded' => 'Завершённое управление',
      'conflict' => 'Спорное назначение',
      _ => '',
    };

    final linked = (h['location_ids'] as List?)?.isNotEmpty == true;
    final document = _doc(period);
    final type = switch (period['basis']) {
      'license_registry' => 'Лицензия',
      'temporary_order' => 'Постановление',
      'association' => 'Протокол собственников',
      _ => 'Документ',
    };
    final details = _cardLine([
      if (document.isNotEmpty) '$type $document',
      _period(period),
    ]);
    return Semantics(
      button: true,
      hint: 'Открыть карточку дома',
      child: InkWell(
        onTap: () => _open(
          context,
          houseId: h['id'],
          asOf: widget.asOf,
          knownAt: widget.knownAt,
          territory: widget.territory,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _text(h['address'], 'Адрес уточняется'),
                      style: _strong.copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (selected.isNotEmpty && label.isNotEmpty)
                          _badge(
                            label,
                            state == 'conflict'
                                ? AppTheme.orange(context)
                                : Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                          ),
                        _badge(_basis(period), _color(context, period)),
                        if (widget.canSeeLocal)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                linked
                                    ? Icons.map_outlined
                                    : Icons.link_off_rounded,
                                size: 15,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  linked
                                      ? 'На моей карте'
                                      : 'Не связан с картой',
                                  style: _muted(context),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    if (details.isNotEmpty) _rowMeta(context, details),
                    if (selected.isNotEmpty &&
                        (state.isNotEmpty || h['basis'] != period['basis']))
                      _rowMeta(
                        context,
                        _cardLine([
                          'На дату просмотра — ${_name(h)}',
                          if (h['basis'] != null ||
                              h['status'] == 'basis_review')
                            _basis(h),
                        ]),
                        icon: Icons.event_outlined,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Tooltip(
                message: 'Открыть карточку дома',
                child: Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
