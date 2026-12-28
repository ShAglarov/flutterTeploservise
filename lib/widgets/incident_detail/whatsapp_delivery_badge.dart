import 'package:flutter/material.dart';

import '../../services/incident_whatsapp_delivery.dart';

/// Одинаковые габариты от локальной очереди до прочтения в группе.
/// До подтверждения от сервера не показываем вымышленный статус.
class WhatsappDeliverySlot extends StatelessWidget {
  const WhatsappDeliverySlot({
    super.key,
    required this.summary,
    required this.onAccent,
  });

  final WhatsappDeliverySummary? summary;
  final bool onAccent;

  @override
  Widget build(BuildContext context) {
    final status = summary;
    final font = MediaQuery.textScalerOf(context).scale(11);
    return SizedBox(
      width: 220,
      height: 10 + font * 2.6,
      child: status == null
          ? null
          : Align(
              alignment: Alignment.centerRight,
              child: WhatsappDeliveryBadge(
                summary: status,
                onAccent: onAccent,
                compact: true,
              ),
            ),
    );
  }
}

/// Статусы отправки копий сообщения в WhatsApp, отдельно от очереди Pulse.
class WhatsappDeliveryBadge extends StatelessWidget {
  const WhatsappDeliveryBadge({
    super.key,
    required this.summary,
    required this.onAccent,
    this.compact = false,
  });

  final WhatsappDeliverySummary summary;
  final bool onAccent;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final total = summary.total;
    if (total == 0) return const SizedBox.shrink();

    // У каждого адресата ровно один статус. Показываем, сколько дошли
    // до самого позднего этапа, и отмечаем частичную ошибку отдельно.
    final rows = [
      if (summary.read > 0) ('Прочитано', Icons.done_all_rounded, summary.read),
      if (summary.delivered > 0)
        ('Доставлено', Icons.done_all_rounded, summary.delivered),
      if (summary.sent > 0) ('Отправлено', Icons.done_rounded, summary.sent),
      if (summary.failed > 0)
        ('Ошибка отправки', Icons.error_outline_rounded, summary.failed),
      if (summary.sending > 0)
        ('Отправляется', Icons.send_rounded, summary.sending),
      if (summary.queued > 0)
        ('В очереди', Icons.schedule_rounded, summary.queued),
      if (summary.cancelled > 0)
        ('Отменено', Icons.block_rounded, summary.cancelled),
    ];
    final (label, icon, count) = rows.first;
    final progress = total == 1 ? label : '$label $count/$total';
    final group = summary.groupProgress;
    final people = group == null
        ? null
        : 'Доставлено ${group.delivered}/${group.total} · '
              'Прочитано ${group.read}/${group.total}';
    final badge = switch (group) {
      null => progress,
      _ when total > 1 => 'Чаты · $progress\nВ группах · $people',
      _ when group.delivered == 0 => '$progress\n$people',
      _ => people,
    };
    final colors = Theme.of(context).colorScheme;
    final hasError = summary.failed > 0;
    final partialError = hasError && icon != Icons.error_outline_rounded;
    final (ink, fill) = switch ((hasError, summary.read > 0, onAccent)) {
      (true, _, _) => (colors.onErrorContainer, colors.errorContainer),
      (_, true, true) => (const Color(0xff005994), const Color(0xffdff4ff)),
      (_, true, false) =>
        colors.brightness == Brightness.dark
            ? (const Color(0xff89d6ff), const Color(0xff133954))
            : (const Color(0xff005994), const Color(0xffdff4ff)),
      (_, _, true) => (Colors.white, Colors.black.withAlpha(56)),
      _ => (colors.onSurfaceVariant, colors.surfaceContainerHigh),
    };

    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Tooltip(
        message: [
          'Статус в WhatsApp',
          if (people != null) 'Участники групп · $people',
          if (people != null) 'Чаты',
          for (final (name, _, amount) in rows) '$name · $amount',
        ].join('\n'),
        child: TextButton(
          style: TextButton.styleFrom(
            foregroundColor: ink,
            backgroundColor: fill,
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            minimumSize: const Size(0, 26),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              scrollable: true,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              title: const Text('Статус в WhatsApp'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (people != null) ...[
                    Text(
                      'Участники групп',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(people),
                    const Divider(height: 24),
                    Text('Чаты', style: Theme.of(context).textTheme.titleSmall),
                  ],
                  for (final (name, symbol, amount) in rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Icon(symbol, size: 18),
                          const SizedBox(width: 8),
                          Expanded(child: Text(name)),
                          const SizedBox(width: 8),
                          Text('$amount'),
                        ],
                      ),
                    ),
                  const Divider(height: 24),
                  Text(
                    people == null
                        ? 'Группа считается одним адресатом. Если WhatsApp не передаёт '
                              'подтверждение прочтения, отметка «Прочитано» не появится.'
                        : 'Верхние счётчики учитывают группы с известным составом. '
                              'Прочитавшие входят в число получивших сообщение. '
                              'Для всего чата отметка меняется после подтверждения от каждого участника.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Закрыть'),
                ),
              ],
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  'WhatsApp · $badge',
                  maxLines: compact ? 2 : null,
                  overflow: compact ? TextOverflow.ellipsis : null,
                  style: compact ? const TextStyle(height: 1.3) : null,
                ),
              ),
              if (partialError) ...[
                const SizedBox(width: 4),
                const Icon(Icons.error_outline_rounded, size: 15),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
