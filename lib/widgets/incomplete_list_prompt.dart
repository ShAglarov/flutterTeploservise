import 'package:flutter/material.dart';

/// Сервер сообщил о большем числе записей, но страница не дала новых строк.
class IncompleteListPrompt extends StatelessWidget {
  const IncompleteListPrompt({super.key, required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          const Text('Загружены не все записи', textAlign: TextAlign.center),
          OutlinedButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Обновить список'),
          ),
        ],
      ),
    );
  }
}
