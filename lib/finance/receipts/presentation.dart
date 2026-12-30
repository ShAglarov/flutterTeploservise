part of 'screens.dart';

double _toolbarHeight(BuildContext context) => MediaQuery.textScalerOf(
  context,
).scale(38).clamp(kToolbarHeight, double.infinity).toDouble();

Widget _pageTitle(BuildContext context, String title) => Text(
  title,
  maxLines: 2,
  overflow: TextOverflow.ellipsis,
  style: Theme.of(
    context,
  ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.15),
);

class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 20),
      const SizedBox(width: 8),
      Flexible(child: Text(text, textAlign: TextAlign.center)),
    ],
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.children,
    this.tone,
    this.onTap,
    this.spacing = 6,
  });
  final List<Widget> children;
  final ReceiptTone? tone;
  final VoidCallback? onTap;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final ink = tone?.ink(context);
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
        side: BorderSide(
          color: ink?.withAlpha(55) ?? AppTheme.glassBorder(context),
        ),
      ),
      elevation: 0,
      color: ink == null
          ? theme.colorScheme.surface
          : Color.alphaBlend(ink.withAlpha(14), theme.colorScheme.surface),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.cardPadding),
          child: Column(
            spacing: spacing,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _Fields extends StatelessWidget {
  const _Fields({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: children,
    ),
  );
}

Widget _heading(BuildContext context, String label) => Semantics(
  header: true,
  child: Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 6),
    child: Text(
      label,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
  ),
);

Widget _total(BuildContext context, int cents) => Text(
  formatMoney(cents),
  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
    fontWeight: FontWeight.w600,
    fontFeatures: const [FontFeature.tabularFigures()],
  ),
);

Widget _amount(
  String label,
  int? cents, {
  bool bold = false,
  IconData? icon,
  ReceiptTone? tone,
}) => LayoutBuilder(
  builder: (context, box) {
    final theme = Theme.of(context);
    final compact = box.maxWidth < MediaQuery.textScalerOf(context).scale(280);
    final caption = Text(
      label,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final value = Text(
      cents == null ? 'Остаток не задан' : formatMoney(cents),
      textAlign: compact ? TextAlign.start : TextAlign.end,
      style: theme.textTheme.bodyLarge?.copyWith(
        color: tone?.ink(context),
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 19,
              color: tone?.ink(context) ?? theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
          ],
          if (compact)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [caption, value],
              ),
            )
          else ...[
            Expanded(child: caption),
            const SizedBox(width: 8),
            Flexible(child: value),
          ],
        ],
      ),
    );
  },
);

Widget _choices(
  String label,
  List<_Row> rows,
  int? selected,
  ValueChanged<int?> onChanged,
) => Column(
  spacing: 8,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    Text(label),
    for (final item in rows)
      ReceiptChoice(
        text: '${item['name']}',
        hint: item['hint'],
        selected: item['id'] == selected,
        onTap: () => onChanged(item['id'] == selected ? null : item['id']),
      ),
  ],
);

Widget _delta(int cents) => ReceiptLabel(
  _difference(cents),
  tone: cents == 0 ? ReceiptTone.cash : ReceiptTone.review,
  icon: cents == 0 ? Icons.check_rounded : Icons.compare_arrows_rounded,
);

class _DraftActions extends StatelessWidget {
  const _DraftActions({
    required this.busy,
    this.restore,
    this.save,
    this.delete,
  });
  final bool busy;
  final VoidCallback? restore, save, delete;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 8,
    children: [
      if (restore != null)
        OutlinedButton.icon(
          onPressed: busy ? null : restore,
          icon: const Icon(Icons.restore),
          label: const Text('Восстановить черновик'),
        ),
      if (save != null)
        OutlinedButton.icon(
          onPressed: busy ? null : save,
          icon: const Icon(Icons.save_outlined),
          label: const Text('Сохранить черновик'),
        ),
      if (delete != null)
        TextButton.icon(
          onPressed: busy ? null : delete,
          icon: const Icon(Icons.delete_outline),
          label: const Text('Удалить черновик'),
        ),
    ],
  );
}
