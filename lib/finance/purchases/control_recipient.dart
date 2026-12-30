import 'package:flutter/material.dart';

import '../finance_api.dart';
import '../finance_sync.dart';

/// Eligible controllers belong to one purchase and one authenticated session.
class ControlRecipient extends StatefulWidget {
  const ControlRecipient({
    super.key,
    required this.api,
    required this.purchaseId,
    required this.onChanged,
    this.enabled = true,
  });

  final FinanceApi api;
  final int purchaseId;
  final ValueChanged<int?> onChanged;
  final bool enabled;

  @override
  State<ControlRecipient> createState() => _ControlRecipientState();
}

class _ControlRecipientState extends State<ControlRecipient>
    with FinanceLiveState<ControlRecipient> {
  Map<int, String>? _choices;
  String? _warning;
  int? _selected;
  int _generation = 0;

  bool get _offline =>
      financeIsOffline(widget.api) ||
      financeSyncFor(
            widget.api,
          )?.snapshotFor(['/purchases/${widget.purchaseId}/controllers']) !=
          null;
  bool get _denied => financeSyncFor(widget.api)?.denied ?? false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final generation = ++_generation;
    Map<int, String>? next;
    String? warning;
    if (!_denied && !_offline) {
      try {
        next = await _fetch();
      } catch (error) {
        warning = financeError(error);
      }
    }
    if (!mounted || generation != _generation) return;
    if (_denied || _offline) next = null;
    final removed =
        _selected != null && next != null && !next.containsKey(_selected);
    final invalidate = _selected != null && (removed || next == null);
    setState(() {
      _choices = next;
      if (invalidate) _selected = null;
      if (removed) {
        _warning =
            'Полномочия сотрудника изменились. Выберите другого ответственного.';
      } else if (warning != null || _selected != null || next == null) {
        _warning = warning;
      }
    });
    if (invalidate) widget.onChanged(null);
  }

  Future<Map<int, String>> _fetch() async {
    final rows =
        await widget.api.get('/purchases/${widget.purchaseId}/controllers')
            as List;
    return {
      for (final person in rows.cast<Map<String, dynamic>>())
        person['id'] as int: [
          person['name'],
          if ((person['position'] ?? '').trim().isNotEmpty) person['position'],
          '№ ${person['id']}',
        ].join(' · '),
    };
  }

  @override
  void didUpdateWidget(ControlRecipient oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(widget.api, oldWidget.api) &&
        widget.purchaseId == oldWidget.purchaseId) {
      return;
    }
    _choices = null;
    _selected = null;
    _warning = null;
    _reload();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _selected == null) widget.onChanged(null);
    });
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, _reload);
    final sync = financeSyncFor(widget.api);
    if (sync == null) return _field();
    return ListenableBuilder(listenable: sync, builder: (_, _) => _field());
  }

  Widget _field() {
    if (_denied) {
      return const Text('Доступ изменился. Откройте закупку заново.');
    }
    if (_offline) {
      return const Text('Для проверки ответственного подключитесь к сети.');
    }
    final choices = _choices;
    final warning = _warning;
    if (choices == null && warning == null) {
      return const LinearProgressIndicator();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (warning != null)
          Text(
            warning,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (choices == null || choices.isEmpty) ...[
          if (choices != null)
            const Text(
              'Нет сотрудников, которым можно передать эту закупку на контроль.',
            ),
          TextButton(
            onPressed: widget.enabled ? _reload : null,
            child: const Text('Повторить'),
          ),
        ] else ...[
          if (_selected != null) const Text('Ответственный за контроль'),
          DropdownButtonFormField<int>(
            key: ValueKey((
              widget.purchaseId,
              choices.keys.join(','),
              _selected,
            )),
            initialValue: _selected,
            isDense: false,
            decoration: InputDecoration(
              label: _selected == null
                  ? const Text('Ответственный за контроль', maxLines: 5)
                  : null,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 6,
              ),
              helperText:
                  'Выберите бухгалтера, которому передаёте эту закупку.',
              helperMaxLines: 8,
            ),
            isExpanded: true,
            itemHeight: null,
            items: [
              for (final entry in choices.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: widget.enabled
                ? (id) {
                    if (!mounted ||
                        !widget.enabled ||
                        _denied ||
                        _offline ||
                        _choices?.containsKey(id) != true) {
                      return;
                    }
                    setState(() {
                      _selected = id;
                      _warning = null;
                    });
                    widget.onChanged(id);
                  }
                : null,
          ),
        ],
      ],
    );
  }
}
