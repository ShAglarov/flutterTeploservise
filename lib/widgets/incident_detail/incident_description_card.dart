import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../utils/appeal_brief.dart';
import '../../utils/app_theme.dart';
import '../base_card.dart';
import '../ios_ui.dart';
import 'appeal_topic.dart';

class IncidentDescriptionCard extends StatelessWidget {
  final String? description;

  final String? topic;
  final String? summary;
  final String? source;
  final String? original;
  final VoidCallback? onOpenOriginal;
  final Widget? action;

  const IncidentDescriptionCard({
    super.key,
    this.description,
    this.topic,
    this.summary,
    this.source,
    this.original,
    this.onOpenOriginal,
    this.action,
  });

  void _copy(BuildContext context, String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final topicColor = isDark
        ? const Color(0xFF93C5FD)
        : const Color(0xFF0055B3);
    final sourceColor = isDark
        ? const Color(0xFFCDD4E0)
        : const Color(0xFF474E5D);
    final isAppeal =
        original != null || topic != null || summary != null || source != null;
    final brief = appealBrief(
      isAppeal: isAppeal,
      description: description,
      original: original,
      summary: summary,
      source: source,
    );
    final primary = isAppeal ? brief.summary : brief.note;

    return BaseCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IosSquircleIcon(
                icon: Icons.description_rounded,
                color: AppTheme.systemPurple,
                size: 32,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isAppeal ? 'Суть обращения' : 'Описание',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: cs.onSurface,
                  ),
                ),
              ),
              if (primary.isNotEmpty)
                IosCircleIconButton(
                  icon: Icons.copy_rounded,
                  tooltip: isAppeal
                      ? 'Копировать суть обращения'
                      : 'Копировать описание',
                  size: 32,
                  iconSize: 16,
                  onPressed: () => _copy(
                    context,
                    primary,
                    isAppeal
                        ? 'Суть обращения скопирована'
                        : 'Описание скопировано',
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(
            height: 0.75,
            thickness: 0.75,
            color: AppTheme.glassBorder(context),
          ),
          const SizedBox(height: 12),
          if (brief.label case final status?) ...[
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (topic case final label? when label.isNotEmpty)
                  Theme(
                    data: theme.copyWith(
                      colorScheme: cs.copyWith(primary: topicColor),
                    ),
                    child: AppealTopic(label),
                  ),
                Text(
                  status,
                  style: TextStyle(
                    color: sourceColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            if (primary.isNotEmpty) const SizedBox(height: 10),
          ],
          if (primary.isNotEmpty)
            SelectableText(
              primary,
              style: TextStyle(
                fontSize: 14.5,
                color: cs.onSurface,
                height: 1.45,
              ),
            ),
          if (onOpenOriginal != null || action != null) ...[
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (ctx, box) {
                final fullWidth =
                    box.maxWidth <
                    360 * MediaQuery.textScalerOf(ctx).scale(1.0);
                final originalStyle = OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  backgroundColor: AppTheme.subtleFill(ctx),
                  side: BorderSide(
                    color: AppTheme.glassBorder(ctx),
                    width: 0.9,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  minimumSize: Size(fullWidth ? double.infinity : 0, 42),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (onOpenOriginal != null)
                      OutlinedButton.icon(
                        style: originalStyle,
                        icon: const Icon(Icons.article_outlined, size: 18),
                        label: const Text('Открыть исходный текст'),
                        onPressed: onOpenOriginal,
                      ),
                    if (onOpenOriginal != null && action != null)
                      const SizedBox(height: 8),
                    ?action,
                  ],
                );
              },
            ),
          ],
          if (isAppeal && brief.note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: AppTheme.glassBorder(context)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Заметка сотрудника',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                IosCircleIconButton(
                  icon: Icons.copy_rounded,
                  tooltip: 'Копировать заметку сотрудника',
                  size: 32,
                  iconSize: 16,
                  onPressed: () =>
                      _copy(context, brief.note, 'Заметка скопирована'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SelectableText(
              brief.note,
              style: TextStyle(
                fontSize: 14.5,
                color: cs.onSurface,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
