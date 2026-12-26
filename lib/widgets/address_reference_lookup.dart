import 'dart:async';

import 'package:flutter/material.dart';

import '../models/address_matcher_models.dart';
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

  Future<void> _pick(MatcherReferenceItem item) async {
    if (_confirming || widget.busy || _loading) return;
    if (widget.confirm) {
      final token = _revision;
      _confirming = true;
      FocusManager.instance.primaryFocus?.unfocus();
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Сопоставить адреса?'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.reverse ? 'На карте' : 'В реестре',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              Text(widget.source),
              const SizedBox(height: 12),
              Text(
                _houseId(item) ?? 'На карте',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              Text(item.refRaw),
              const SizedBox(height: 12),
              const Text(
                'Проверьте населённый пункт, номер, корпус и литеру. Выбор сохранится для одной строки сверки.',
              ),
            ],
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
        ),
      );
      _confirming = false;
      if (!mounted || ok != true || token != _revision || widget.busy) return;
    }
    widget.onPick(item);
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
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
                    subtitle: id == null ? null : Text(id),
                    trailing: const Icon(Icons.chevron_right_rounded, size: 20),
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
