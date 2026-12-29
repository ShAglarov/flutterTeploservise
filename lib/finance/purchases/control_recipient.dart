import 'package:flutter/material.dart';

import '../finance_api.dart';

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

class _ControlRecipientState extends State<ControlRecipient> {
  late Future<Map<int, String>> _choices = _fetch();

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
    final next = _choices = _fetch();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && identical(next, _choices)) widget.onChanged(null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final request = _choices;
    return FutureBuilder<Map<int, String>>(
      key: ObjectKey(request),
      future: request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        final choices = snapshot.data;
        if (choices == null || choices.isEmpty) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                snapshot.hasError
                    ? financeError(snapshot.error!)
                    : 'Нет сотрудников, которым можно передать эту закупку на контроль.',
              ),
              TextButton(
                onPressed: widget.enabled
                    ? () => setState(() {
                        _choices = _fetch();
                      })
                    : null,
                child: const Text('Повторить'),
              ),
            ],
          );
        }
        return DropdownButtonFormField<int>(
          decoration: const InputDecoration(
            labelText: 'Ответственный за контроль',
          ),
          isExpanded: true,
          itemHeight: null,
          items: [
            for (final entry in choices.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: widget.enabled
              ? (id) {
                  if (mounted &&
                      widget.enabled &&
                      identical(request, _choices)) {
                    widget.onChanged(id);
                  }
                }
              : null,
        );
      },
    );
  }
}
