import 'package:flutter/material.dart';

/// Shared by the purchase workspace, the incident card and private documents.
class PurchaseHeading extends StatelessWidget {
  const PurchaseHeading(this.title, {super.key, this.icon, this.trailing});

  final String title;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        if (icon != null) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: .11),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: Icon(icon, size: 19, color: colors.primary),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class PurchaseNote extends StatelessWidget {
  const PurchaseNote(this.text, {super.key, this.warning = false, this.icon});
  final String text;
  final bool warning;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tint = warning ? colors.error : colors.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        color: tint.withValues(alpha: .085),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon ?? (warning ? Icons.error_outline : Icons.info_outline),
              size: 19,
              color: tint,
            ),
            const SizedBox(width: 9),
            Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}

class PurchaseEmpty extends StatelessWidget {
  const PurchaseEmpty(
    this.title,
    this.hint, {
    super.key,
    this.action,
    this.icon = Icons.search_rounded,
  });
  final String title;
  final String hint;
  final Widget? action;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          Icon(icon, color: theme.colorScheme.primary, size: 30),
          Text(
            title,
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Allow action names to wrap at accessibility text sizes.
class PurchaseButtonLabel extends StatelessWidget {
  const PurchaseButtonLabel(this.icon, this.label, {super.key});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: 8,
    children: [
      Icon(icon, size: 19),
      Flexible(child: Text(label, textAlign: TextAlign.center)),
    ],
  );
}
