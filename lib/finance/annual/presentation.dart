part of 'screens.dart';

EdgeInsets _insets(BuildContext context) {
  final side = AppTheme.pageHorizontalPadding(MediaQuery.sizeOf(context).width);
  return EdgeInsets.fromLTRB(side, 14, side, 28);
}

IconData _formIcon(String key) => switch (key) {
  'balance' => CupertinoIcons.equal_square,
  'results' => CupertinoIcons.chart_bar,
  'capital' => CupertinoIcons.layers,
  'cashflow' => CupertinoIcons.arrow_right_arrow_left,
  _ => CupertinoIcons.doc_text,
};

String _formName(_Json section) => switch (section['key']) {
  'balance' => 'Баланс',
  'results' => 'Результаты',
  'capital' => 'Капитал',
  'cashflow' => 'ДДС',
  _ => section['title'] as String,
};

class _Panel extends StatelessWidget {
  const _Panel({required this.children, this.tinted = false});
  final List<Widget> children;
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tinted
            ? Color.alphaBlend(AppTheme.accent(context).withAlpha(15), surface)
            : surface,
        borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
        border: Border.all(
          color: AppTheme.glassBorder(context),
          width: AppTheme.cardBorderWidth,
        ),
        boxShadow: AppTheme.cardShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.icon, this.title, {this.subtitle, this.color});
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? AppTheme.accent(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: ink.withAlpha(25),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, size: 21, color: ink),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                _Caption(subtitle!),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        height: 1.35,
      ),
    );
  }
}

// Каждый вариант формы и переход имеет собственную область нажатия.
// В узком окне и при увеличении шрифта плитки идут друг под другом.
class _Tiles extends StatelessWidget {
  const _Tiles(this.children);
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final paired =
            box.maxWidth >= MediaQuery.textScalerOf(context).scale(540);
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final child in children)
              SizedBox(
                width: paired ? (box.maxWidth - 10) / 2 : box.maxWidth,
                child: child,
              ),
          ],
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(
    this.title, {
    required this.onTap,
    this.hint,
    this.icon,
    this.selected,
  });
  final String title;
  final VoidCallback? onTap;
  final String? hint;
  final IconData? icon;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final active = selected == true;
    final ink = AppTheme.accent(context);
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(AppTheme.fieldCornerRadius);
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      child: Material(
        color: active ? ink.withAlpha(19) : AppTheme.subtleFill(context),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: active ? ink : AppTheme.glassBorder(context)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 21, color: ink),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      if (hint != null) ...[
                        const SizedBox(height: 3),
                        _Caption(hint!),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected == null
                      ? CupertinoIcons.chevron_right
                      : active
                      ? CupertinoIcons.check_mark_circled_solid
                      : CupertinoIcons.circle,
                  size: selected == null ? 16 : 22,
                  color: active ? ink : theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration _input(
  BuildContext context, {
  String? hint,
  bool counter = false,
}) {
  final radius = BorderRadius.circular(AppTheme.fieldCornerRadius);
  return InputDecoration(
    isDense: true,
    filled: true,
    fillColor: AppTheme.subtleFill(context),
    contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
    counterText: counter ? null : '',
    hintText: hint,
    errorMaxLines: 5,
    border: OutlineInputBorder(borderRadius: radius),
    enabledBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: AppTheme.glassBorder(context)),
    ),
  );
}

class _Status extends StatelessWidget {
  const _Status({required this.title, required this.actions});
  final String title;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            ...actions,
          ],
        ),
      ),
    );
  }
}
