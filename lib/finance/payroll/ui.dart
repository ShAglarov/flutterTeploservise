import 'package:flutter/material.dart';

import '../../utils/app_theme.dart';

/// Small, stretchable section headers shared by private cards and payments.
class PayrollHeading extends StatelessWidget {
  const PayrollHeading(
    this.icon,
    this.title, {
    super.key,
    this.hint,
    this.large = false,
  });
  final IconData icon;
  final String title;
  final String? hint;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppTheme.accent(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: accent.withAlpha(
              theme.brightness == Brightness.dark ? 42 : 22,
            ),
            borderRadius: BorderRadius.circular(large ? 14 : 11),
          ),
          child: Padding(
            padding: EdgeInsets.all(large ? 10 : 7),
            child: Icon(icon, size: large ? 24 : 20, color: accent),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: hint == null ? 5 : 0),
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style:
                        (large
                                ? theme.textTheme.titleLarge
                                : theme.textTheme.titleMedium)
                            ?.copyWith(
                              fontWeight: FontWeight.w600,
                              height: 1.24,
                            ),
                  ),
                ),
              ),
              if (hint != null && hint!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    hint!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.32,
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

class PayrollNote extends StatelessWidget {
  const PayrollNote(
    this.message, {
    super.key,
    this.icon = Icons.info_outline_rounded,
    this.warning = false,
  });
  final String message;
  final IconData icon;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = warning ? theme.colorScheme.error : AppTheme.accent(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: accent.withAlpha(theme.brightness == Brightness.dark ? 30 : 16),
        borderRadius: BorderRadius.circular(AppTheme.fieldCornerRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 19, color: accent),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Explicit label and an independent 48-point tap target, even on a small phone.
class PayrollAction extends StatelessWidget {
  const PayrollAction(
    this.icon,
    this.label,
    this.onPressed, {
    super.key,
    this.hint,
  });
  final IconData icon;
  final String label;
  final String? hint;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = AppTheme.accent(context);
    return Material(
      color: AppTheme.subtleFill(context),
      borderRadius: BorderRadius.circular(AppTheme.fieldCornerRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.fieldCornerRadius),
        onTap: onPressed,
        child: Semantics(
          button: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(icon, size: 21, color: tint),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (hint != null)
                          Text(
                            hint!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PayrollButtonLabel extends StatelessWidget {
  const PayrollButtonLabel(this.icon, this.label, {super.key});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(icon, size: 19),
      const SizedBox(width: 8),
      Flexible(child: Text(label, textAlign: TextAlign.center)),
    ],
  );
}

InputDecoration payrollField(
  String label, {
  String? hint,
  String? suffix,
  IconData? icon,
}) => InputDecoration(
  labelText: label,
  helperText: hint,
  helperMaxLines: 5,
  errorMaxLines: 4,
  counterText: '',
  suffixText: suffix,
  prefixIcon: icon == null ? null : Icon(icon, size: 21),
  filled: true,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppTheme.fieldCornerRadius),
    borderSide: BorderSide.none,
  ),
);
