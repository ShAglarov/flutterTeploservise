import 'package:flutter/material.dart';

/// Суммы одного направления имеют одинаковые цвета в списке и карточке.
/// Знак и стрелка сохраняют смысл без цветового различия.
Color movementColor(BuildContext context, int amount) {
  final theme = Theme.of(context);
  if (amount == 0) return theme.colorScheme.onSurface;
  final dark = theme.brightness == Brightness.dark;
  if (amount > 0) {
    return dark ? const Color(0xff66e2ac) : const Color(0xff08734e);
  }
  return dark ? const Color(0xffffae97) : const Color(0xffa4422e);
}

class JournalIcon extends StatelessWidget {
  const JournalIcon(this.icon, {super.key, this.tint, this.size = 34});
  final IconData icon;
  final Color? tint;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = tint ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(size * .34),
        ),
        color: color.withValues(alpha: .12),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * .58, color: color),
    );
  }
}

/// Не фиксируем высоту кнопки. Длинные названия остаются читаемы при увеличении шрифта.
class JournalLabel extends StatelessWidget {
  const JournalLabel(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(icon, size: 19),
      const SizedBox(width: 8),
      Flexible(child: Text(text, textAlign: TextAlign.center)),
    ],
  );
}

class JournalHeading extends StatelessWidget {
  const JournalHeading(this.icon, this.title, {super.key, this.hint});
  final IconData icon;
  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        JournalIcon(icon),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    hint!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class JournalNote extends StatelessWidget {
  const JournalNote(
    this.text, {
    super.key,
    this.icon = Icons.info_outline_rounded,
    this.warning = false,
  });
  final String text;
  final IconData icon;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = warning
        ? (theme.brightness == Brightness.dark
              ? const Color(0xffffbe60)
              : const Color(0xff965100))
        : theme.colorScheme.primary;
    return Container(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

/// Подробности открываются по запросу и не удлиняют форму.
class JournalHelp extends StatelessWidget {
  const JournalHelp(this.title, this.explanation, {super.key});
  final String title;
  final String explanation;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Подсказка · $title',
    icon: const Icon(Icons.help_outline_rounded, size: 21),
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              JournalHeading(Icons.lightbulb_outline_rounded, title),
              const SizedBox(height: 14),
              Text(explanation, style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Понятно'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Длинная форма может быть прокручена далеко от ошибки.
bool validateJournalFields(FormState form) {
  final invalid = form.validateGranularly();
  if (invalid.isEmpty) return true;
  final first = invalid.first;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (first.mounted) {
      Scrollable.ensureVisible(
        first.context,
        alignment: .14,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  });
  return false;
}
