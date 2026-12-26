part of 'management_registry_screen.dart';

/// The selected area is a viewing preference, independent of temporary filters
/// and of the territories in the operator's grant.
class _CityBar extends StatelessWidget {
  const _CityBar({
    required this.current,
    required this.onPressed,
    required this.hint,
  });
  final String? current;
  final VoidCallback onPressed;
  final Widget hint;

  @override
  Widget build(BuildContext context) {
    final color = _accentText(context);
    return LayoutBuilder(
      builder: (context, box) {
        final inline =
            box.maxWidth >= 540 * MediaQuery.textScalerOf(context).scale(1);
        final button = OutlinedButton(
          key: const ValueKey('registry-city'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            side: BorderSide(
              color: color.withAlpha(current == null ? 68 : 150),
            ),
            backgroundColor: color.withAlpha(current == null ? 10 : 24),
            foregroundColor: color,
            minimumSize: const Size(0, 40),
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
          padding: const EdgeInsets.only(top: 4),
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
              if (inline) ...[const SizedBox(width: 8), Expanded(child: hint)],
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
  String query = '';

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String _term(String s) => s
      .trim()
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'[\s.\-]+'), '');

  Widget _option(String name, {int? count}) {
    final active = (widget.current ?? '') == name;
    final accent = _accentText(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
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

  Widget _list(RegistryData version) {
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
    return ListView(
      key: ValueKey(query),
      primary: false,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      children: [
        if (query.trim().isEmpty) _option(''),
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
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 3),
              child: Row(
                children: [
                  Expanded(child: Text(group.value, style: _strong)),
                  if (hasCounts) Text('Домов', style: _muted(context)),
                ],
              ),
            ),
            for (final item in matches)
              if (item['kind'] == group.key)
                _option(_text(item['name']), count: _integer(item['count'])),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final version = ref.watch(registryRevisionProvider);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
                  padding: const EdgeInsets.fromLTRB(20, 6, 6, 2),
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
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: IosSearchBar(
                    controller: search,
                    hintText: 'Поиск по названию',
                    hintColor: Theme.of(context).colorScheme.onSurfaceVariant,
                    onChanged: (v) => setState(() => query = v),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: version.when(
                    data: _list,
                    loading: _busy,
                    error: (error, _) => ListView(
                      children: [
                        _option(''),
                        _error(
                          error,
                          () => ref.invalidate(registryRevisionProvider),
                        ),
                      ],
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
