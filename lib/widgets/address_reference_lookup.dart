import 'dart:async';

import 'package:flutter/material.dart';

import '../models/address_matcher_models.dart';
import '../utils/app_theme.dart';
import '../utils/network_errors.dart';

typedef ReferencePage = ({List<MatcherReferenceItem> items, int total});
typedef ReferenceSearch =
    Future<ReferencePage> Function(String query, int offset, int limit);

/// Search the entire session reference, independently of the ranked suggestions.
/// A row change, edit or clear invalidates even requests already on the wire.
class AddressReferenceLookup extends StatefulWidget {
  const AddressReferenceLookup({
    super.key,
    required this.source,
    required this.search,
    required this.onPick,
    required this.busy,
    this.confirm = false,
    this.reverse = false,
    this.hint = 'Поиск по улице или дому...',
  });

  final String source, hint;
  final ReferenceSearch search;
  final ValueChanged<MatcherReferenceItem> onPick;
  final bool confirm, busy, reverse;

  @override
  State<AddressReferenceLookup> createState() => _AddressReferenceLookupState();
}

class _AddressReferenceLookupState extends State<AddressReferenceLookup> {
  static const _limit = 25;
  final _query = TextEditingController();
  Timer? _timer;
  int _revision = 0, _offset = 0;
  bool _loading = false, _confirming = false;
  ReferencePage? _page;
  String? _error;

  @override
  void dispose() {
    _timer?.cancel();
    _query.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(AddressReferenceLookup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.source != oldWidget.source) {
      _query.clear();
      _reset(0);
    }
  }

  void _reset(int offset) {
    _timer?.cancel();
    ++_revision;
    _error = null;
    _page = null;
    _loading = _query.text.trim().isNotEmpty;
    _offset = offset;
  }

  void _search(int offset, {bool debounce = false}) {
    setState(() => _reset(offset));
    if (!_loading) return;
    final token = _revision;
    final query = _query.text.trim();
    Future<void> run() async {
      try {
        final page = await widget.search(query, offset, _limit);
        if (!mounted || token != _revision) return;
        setState(() {
          _loading = false;
          _page = page;
        });
      } catch (e) {
        if (!mounted || token != _revision) return;
        setState(() {
          _loading = false;
          _error = humanizeError(e);
        });
      }
    }

    if (debounce) {
      _timer = Timer(const Duration(milliseconds: 240), run);
    } else {
      run();
    }
  }

  String? _houseId(MatcherReferenceItem item) {
    if (widget.reverse) {
      final source = item.meta['source'] as MatcherRowItem;
      final line = source.originalRow['Строка'] ?? (source.rowIndex + 1);
      return 'В реестре · строка $line${source.effectiveRefRaw == null ? '' : ' · Текущая пара: ${source.effectiveRefRaw}'}';
    }
    final id = item.meta['ID дома'] ?? item.meta['location_id'];
    return id == null ? null : 'Дом на карте № $id';
  }

  Widget _addressBlock(
    BuildContext context, {
    required String label,
    required String address,
    required IconData icon,
    required bool highlighted,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final labelInk = highlighted
        ? (isDark ? accent : Color.lerp(accent, cs.onSurface, 0.22)!)
        : Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.28)!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: highlighted
            ? accent.withAlpha(isDark ? 30 : 16)
            : (isDark ? cs.surfaceContainerHigh : cs.surfaceContainerLow),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlighted
              ? accent.withAlpha(isDark ? 120 : 85)
              : cs.outlineVariant.withAlpha(isDark ? 150 : 190),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: labelInk),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: labelInk,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            address,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
              height: 1.35,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pick(MatcherReferenceItem item) async {
    if (_confirming || widget.busy || _loading) return;
    if (widget.confirm) {
      final token = _revision;
      _confirming = true;
      FocusManager.instance.primaryFocus?.unfocus();
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) {
          final cs = Theme.of(context).colorScheme;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final orange = AppTheme.orange(context);
          final warningIconColor = isDark
              ? orange
              : Color.lerp(orange, cs.onSurface, 0.25)!;
          final dividerInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.4);
          return AlertDialog(
            scrollable: true,
            title: const Text(
              'Сопоставить адреса?',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _addressBlock(
                    context,
                    label: widget.reverse ? 'На карте' : 'В реестре',
                    address: widget.source,
                    icon: widget.reverse
                        ? Icons.location_on_outlined
                        : Icons.description_outlined,
                    highlighted: false,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Divider(
                            height: 1,
                            color: cs.outlineVariant.withAlpha(170),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Icon(
                            Icons.south_rounded,
                            size: 16,
                            color: dividerInk,
                          ),
                        ),
                        Expanded(
                          child: Divider(
                            height: 1,
                            color: cs.outlineVariant.withAlpha(170),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _addressBlock(
                    context,
                    label: _houseId(item) ?? 'На карте',
                    address: item.refRaw,
                    icon: widget.reverse
                        ? Icons.description_outlined
                        : Icons.location_on_outlined,
                    highlighted: true,
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: orange.withAlpha(isDark ? 36 : 24),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: orange.withAlpha(isDark ? 150 : 120),
                        width: 1.1,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.warning_amber_rounded,
                            size: 19,
                            color: warningIconColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Проверьте населённый пункт, номер, корпус и литеру. Выбор сохранится для одной строки сверки.',
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Сопоставить'),
              ),
            ],
          );
        },
      );
      _confirming = false;
      if (!mounted || ok != true || token != _revision || widget.busy) return;
    }
    widget.onPick(item);
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final cs = Theme.of(context).colorScheme;
    final subtitleInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('address-reference-query'),
          controller: _query,
          enabled: !widget.busy,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(0),
          onChanged: (_) => _search(0, debounce: true),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: TextStyle(fontSize: 13, color: subtitleInk),
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 19),
            suffixIcon: _query.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Очистить поиск по справочнику',
                    icon: const Icon(Icons.clear, size: 18),
                    onPressed: () {
                      _query.clear();
                      _search(0);
                    },
                  ),
          ),
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) ...[
          Text(
            'Поиск не выполнен. $_error',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          TextButton(
            onPressed: () => _search(_offset),
            child: const Text('Повторить поиск'),
          ),
        ],
        if (page != null) ...[
          if (page.items.isEmpty)
            const Text('Адресов не найдено. Уточните улицу или номер дома.'),
          if (page.total > _limit)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_offset + 1}–${_offset + page.items.length} из ${page.total}',
                  ),
                ),
                IconButton(
                  tooltip: 'Предыдущие адреса',
                  onPressed: widget.busy || _offset == 0
                      ? null
                      : () => _search(_offset - _limit),
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  tooltip: 'Следующие адреса',
                  onPressed: widget.busy || _offset + _limit >= page.total
                      ? null
                      : () => _search(_offset + _limit),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          if (page.items.isNotEmpty)
            ConstrainedBox(
              constraints: widget.reverse
                  ? const BoxConstraints.tightFor(height: 220)
                  : const BoxConstraints(maxHeight: 230),
              child: ListView.separated(
                key: ValueKey(_revision),
                primary: false,
                shrinkWrap: true,
                itemCount: page.items.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final item = page.items[i];
                  final id = widget.confirm ? _houseId(item) : null;
                  return ListTile(
                    key: ValueKey('address-reference-${item.refIndex}'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    dense: true,
                    title: Text(
                      item.refRaw,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: id == null
                        ? null
                        : Text(
                            id,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: subtitleInk,
                            ),
                          ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: subtitleInk,
                    ),
                    onTap: widget.busy ? null : () => _pick(item),
                  );
                },
              ),
            ),
        ],
      ],
    );
  }
}
