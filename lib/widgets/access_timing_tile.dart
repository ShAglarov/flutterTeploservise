import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/access_timings.dart';

/// Диагностика по запросу. Открытие не инициирует проверку или отправку.
class AccessTimingTile extends ConsumerWidget {
  const AccessTimingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timings = ref.watch(accessTimingsProvider);
    if (!timings.hadDelay) return const SizedBox.shrink();
    return ExpansionTile(
      leading: const Icon(Icons.timer_outlined),
      title: const Text('Время проверки доступа'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Этапы в миллисекундах от начала каждой проверки. Новые проверки сверху. Данные хранятся только в этом сеансе.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        for (final row in timings.snapshot())
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(row, style: Theme.of(context).textTheme.bodyMedium),
          ),
      ],
    );
  }
}
