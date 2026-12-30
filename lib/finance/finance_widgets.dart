import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import '../widgets/ios_ui.dart';

/// The button supplies the action. Its text is the only spoken label.
class FinanceButtonLabel extends StatelessWidget {
  const FinanceButtonLabel(this.icon, this.label, {super.key});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: 8,
    children: [
      ExcludeSemantics(child: Icon(icon, size: 19)),
      Flexible(child: Text(label, textAlign: TextAlign.center)),
    ],
  );
}

/// Screen-specific headings, help buttons and fields stay in [children].
class FinancePanel extends StatelessWidget {
  const FinancePanel({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.all(AppTheme.cardPadding),
    this.margin = const EdgeInsets.only(bottom: 12),
    this.spacing = 0,
    this.tintColor,
    this.onTap,
    this.mainAxisSize = MainAxisSize.max,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double spacing;
  final Color? tintColor;
  final VoidCallback? onTap;
  final MainAxisSize mainAxisSize;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: mainAxisSize,
      spacing: spacing,
      children: children,
    );
    return IosGlassCard(
      padding: padding,
      margin: margin,
      tintColor: tintColor,
      onTap: onTap,
      // Tappable cards already provide a Material for their ink effects.
      child: onTap == null
          ? Material(type: MaterialType.transparency, child: content)
          : content,
    );
  }
}
