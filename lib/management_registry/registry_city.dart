part of 'management_registry_screen.dart';

/// The selected area is a viewing preference, independent of temporary filters
/// and of the territories in the operator's grant.
class _CityBar extends StatelessWidget {
  const _CityBar({
    required this.current,
    required this.onPressed,
    this.hint,
  });
  final String? current;
  final VoidCallback onPressed;
  final Widget? hint;

  @override
  Widget build(BuildContext context) {
    final color = _accentText(context);
    return LayoutBuilder(
      builder: (context, box) {
        final inline =
            box.maxWidth >= 540 * MediaQuery.textScalerOf(context).scale(1);
        final tight = hint == null ||
            MediaQuery.textScalerOf(context).scale(1) > 1.35;
        final button = OutlinedButton(
          key: const ValueKey('registry-city'),
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: tight ? 5 : 8,
            ),
            side: BorderSide(
              color: color.withAlpha(current == null ? 68 : 150),
            ),
            backgroundColor: color.withAlpha(current == null ? 10 : 24),
            foregroundColor: color,
            minimumSize: const Size(0, 40),
            tapTargetSize: tight
                ? MaterialTapTargetSize.shrinkWrap
                : MaterialTapTargetSize.padded,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
          onPressed: onPressed,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_on_outlined, size: 19),
              const SizedBox(width: 7),
              Flexible(
                fit: inline ? FlexFit.loose : FlexFit.tight,
                child: Text(
                  current ?? 'Все города',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.expand_more_rounded, size: 19),
            ],
          ),
        );
        return Padding(
          padding: EdgeInsets.only(top: tight ? 2 : 4),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: inline ? box.maxWidth * .42 : box.maxWidth,
                ),
                child: Tooltip(
                  message: 'Выбрать город или район',
                  child: button,
                ),
              ),
              if (inline && hint != null) ...[
                const SizedBox(width: 8),
                Expanded(child: hint!),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _RegistryCityPicker extends ConsumerStatefulWidget {
  const _RegistryCityPicker({required this.current});
  final String? current;

  @override
  ConsumerState<_RegistryCityPicker> createState() =>
      _RegistryCityPickerState();
}

class _RegistryCityPickerState extends ConsumerState<_RegistryCityPicker> {
  final search = TextEditingController();
  final _listController = ScrollController();
  String query = '';
  bool _canScroll = false;
  bool _hasMoreAbove = false;
  bool _hasMoreBelow = false;
  bool _syncScheduled = false;

  @override
  void initState() {
    super.initState();
    _listController.addListener(_syncFromController);
    _scheduleSync();
  }

  @override
  void dispose() {
    _listController.removeListener(_syncFromController);
    _listController.dispose();
    search.dispose();
    super.dispose();
  }

  void _scheduleSync() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      _syncFromController();
    });
  }

  void _syncMetrics(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical) return;
    final canScroll = metrics.maxScrollExtent > 1;
    final hasAbove = canScroll && metrics.pixels > 2;
    final hasBelow = canScroll && metrics.pixels < metrics.maxScrollExtent - 2;
    if (canScroll != _canScroll ||
        hasAbove != _hasMoreAbove ||
        hasBelow != _hasMoreBelow) {
      if (mounted) {
        setState(() {
          _canScroll = canScroll;
          _hasMoreAbove = hasAbove;
          _hasMoreBelow = hasBelow;
        });
      }
    }
  }

  void _syncFromController() {
    if (!mounted ||
        !_listController.hasClients ||
        !_listController.position.hasContentDimensions) {
      return;
    }
    _syncMetrics(_listController.position);
  }

  String _term(String s) => s
      .trim()
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'[\s.\-]+'), '');

  Widget _option(String name, {int? count, bool compact = false}) {
    final active = (widget.current ?? '') == name;
    final accent = _accentText(context);
    return ListTile(
      dense: compact,
      visualDensity: compact
          ? const VisualDensity(vertical: -2)
          : VisualDensity.standard,
      contentPadding: EdgeInsets.symmetric(
        horizontal: 10,
        vertical: compact ? 0 : 2,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      selected: active,
      selectedTileColor: accent.withAlpha(20),
      selectedColor: accent,
      leading: Icon(
        active
            ? Icons.check_circle_rounded
            : name.isEmpty
            ? Icons.public_rounded
            : Icons.radio_button_unchecked_rounded,
        size: 21,
      ),
      minLeadingWidth: 22,
      horizontalTitleGap: 10,
      title: Text(
        name.isEmpty ? 'Все города' : name,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: name.isEmpty
          ? const Text('Вся республика, включая районы')
          : null,
      trailing: count == null ? null : Text('$count', style: _muted(context)),
      onTap: () => Navigator.pop(context, name),
    );
  }

  Widget _list(RegistryData version, {required bool compact}) {
    final options = _items(version['territory_options']);
    // Older servers only returned a list of names.
    final values = options.isNotEmpty
        ? options
        : [
            for (final name
                in (version['territories'] as List? ?? const [])
                    .whereType<String>())
              if (name.trim().isNotEmpty)
                <String, dynamic>{'name': name.trim(), 'kind': 'city'},
          ];
    final hasCounts = values.any((r) => r['count'] != null);
    final matches = values
        .where((r) => _term(_text(r['name'])).contains(_term(query)))
        .toList();
    const groups = {
      'city': 'Города',
      'district': 'Районы',
      'other': 'Другие населённые пункты',
    };
    final missing =
        widget.current != null &&
        !values.any((r) => r['name'] == widget.current);
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) {
        if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
        _scheduleSync();
        return false;
      },
      child: Scrollbar(
        controller: _listController,
        thumbVisibility: _canScroll,
        thickness: 4,
        radius: const Radius.circular(4),
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) {
            if (!_hasMoreAbove && !_hasMoreBelow) {
              return const LinearGradient(
                colors: [Colors.black, Colors.black],
              ).createShader(bounds);
            }
            final h = bounds.height <= 0 ? 1.0 : bounds.height;
            final tStop = _hasMoreAbove ? (12.0 / h).clamp(0.0, 0.18) : 0.0;
            final bStop =
                _hasMoreBelow ? (1.0 - 20.0 / h).clamp(0.8, 1.0) : 1.0;
            return LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                if (_hasMoreAbove) Colors.transparent else Colors.black,
                Colors.black,
                Colors.black,
                if (_hasMoreBelow) Colors.transparent else Colors.black,
              ],
              stops: [0.0, tStop, bStop, 1.0],
            ).createShader(bounds);
          },
          child: ListView(
            controller: _listController,
            primary: false,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              12,
              compact ? 2 : 4,
              _canScroll ? 14 : 12,
              compact ? 8 : 14,
            ),
            children: [
              if (query.trim().isEmpty) _option('', compact: compact),
              if (missing && query.trim().isEmpty)
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    'В текущем реестре нет записей для «${widget.current}». Можете выбрать другую территорию.',
                    style: _muted(context),
                  ),
                ),
              for (final group in groups.entries)
                if (matches.any((row) => row['kind'] == group.key)) ...[
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      10,
                      compact ? 6 : 14,
                      10,
                      compact ? 2 : 3,
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Text(group.value, style: _strong)),
                        if (hasCounts) Text('Домов', style: _muted(context)),
                      ],
                    ),
                  ),
                  for (final item in matches)
                    if (item['kind'] == group.key)
                      _option(
                        _text(item['name']),
                        count: _integer(item['count']),
                        compact: compact,
                      ),
                ],
              if (matches.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    values.isEmpty
                        ? 'В реестре пока нет территорий.'
                        : 'Совпадений нет. Попробуйте часть названия.',
                    style: _muted(context),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final version = ref.watch(registryRevisionProvider);
    final mq = MediaQuery.of(context);
    final availH = mq.size.height - mq.viewInsets.bottom;
    final tightInset = availH < 360;
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: tightInset ? 6 : 12,
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 475,
        height: 610,
        child: LayoutBuilder(
          builder: (context, box) {
            final short = box.maxHeight < 380;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    short ? 16 : 20,
                    short ? 2 : 6,
                    short ? 4 : 6,
                    short ? 0 : 2,
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Город или район',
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
                if (!short)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Text(
                      'Вкладки «Дома» и «Организации» запомнят ваш выбор на этом устройстве.',
                      style: _muted(context),
                    ),
                  ),
                Padding(
                  key: const ValueKey('registry-city-search'),
                  padding: EdgeInsets.fromLTRB(
                    14,
                    0,
                    14,
                    short ? 6 : 8,
                  ),
                  child: IosSearchBar(
                    controller: search,
                    height: short ? 40 : 44,
                    hintText: 'Поиск по названию',
                    hintColor: Theme.of(context).colorScheme.onSurfaceVariant,
                    onChanged: (v) {
                      setState(() => query = v);
                      if (_listController.hasClients) {
                        _listController.jumpTo(0);
                      }
                      _scheduleSync();
                    },
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: short ? 6 : 10),
                    child: version.when(
                      data: (v) => _list(v, compact: short),
                      loading: _busy,
                      error: (error, _) => ListView(
                        children: [
                          _option('', compact: short),
                          _error(
                            error,
                            () => ref.invalidate(registryRevisionProvider),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
