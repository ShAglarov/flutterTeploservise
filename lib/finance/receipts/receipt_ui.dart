import 'package:flutter/material.dart';

import '../../utils/app_theme.dart';
import '../../widgets/ios_ui.dart' show IosSquircleIcon;

enum ReceiptTone {
  cash(Icons.payments_outlined),
  bank(Icons.account_balance_outlined),
  review(Icons.fact_check_outlined),
  info(Icons.info_outline_rounded);

  const ReceiptTone(this.icon);
  final IconData icon;

  Color ink(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (this) {
      cash => dark ? const Color(0xff79e6bc) : const Color(0xff087252),
      bank || info => dark ? const Color(0xff99ceff) : const Color(0xff075cb3),
      review => dark ? const Color(0xffffca76) : const Color(0xff914900),
    };
  }
}

/// Цвет дублирует текст и пиктограмму. Способ оплаты виден и без цвета.
class ReceiptLabel extends StatelessWidget {
  const ReceiptLabel(
    this.text, {
    super.key,
    this.tone = ReceiptTone.info,
    this.icon,
  });
  final String text;
  final ReceiptTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IosSquircleIcon(
        icon: icon ?? tone.icon,
        color: tone.ink(context),
        soft: true,
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          text,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: tone.ink(context),
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ],
  );
}

class ReceiptHint extends StatelessWidget {
  const ReceiptHint(
    this.text, {
    super.key,
    this.icon = Icons.info_outline,
    this.tone = ReceiptTone.info,
  });
  final String text;
  final IconData icon;
  final ReceiptTone tone;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: tone.ink(context)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.33,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Отдельная область нажатия с переносом длинного имени или действия.
class ReceiptChoice extends StatelessWidget {
  const ReceiptChoice({
    super.key,
    required this.text,
    required this.selected,
    required this.onTap,
    this.hint,
  });
  final String text;
  final String? hint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = ReceiptTone.info.ink(context);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? ink.withAlpha(19) : theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: selected ? ink : AppTheme.glassBorder(context),
            width: selected ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(AppTheme.fieldCornerRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked,
                  color: selected ? ink : theme.colorScheme.onSurfaceVariant,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        text,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (hint != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          hint!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
