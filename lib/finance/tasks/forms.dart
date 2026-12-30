part of 'screens.dart';

Color _ink(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xff93caff)
    : const Color(0xff075cb3);

Color _alert(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xffff9a95)
    : const Color(0xffb02827);

class _Notice extends StatelessWidget {
  const _Notice(
    this.text, {
    this.icon = Icons.info_outline_rounded,
    this.warning = false,
  });
  final String text;
  final IconData icon;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final color = warning ? _alert(context) : _ink(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(10),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One scrollable area keeps actions reachable above the keyboard and at large text sizes.
class _TaskDialog extends StatelessWidget {
  const _TaskDialog({
    required this.icon,
    required this.title,
    required this.children,
  });
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.dialogCornerRadius),
      ),
      backgroundColor: theme.colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 470,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                children: [
                  IosSquircleIcon(
                    icon: icon,
                    color: AppTheme.accent(context),
                    size: 36,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _DialogActions extends StatelessWidget {
  const _DialogActions(
    this.label,
    this.icon,
    this.submit, {
    this.saving = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? submit;
  final bool saving;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.end,
    spacing: 12,
    runSpacing: 10,
    children: [
      OutlinedButton(
        onPressed: saving ? null : () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      FilledButton.icon(
        onPressed: saving ? null : submit,
        icon: saving
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(icon, size: 19),
        label: Text(label),
      ),
    ],
  );
}

class _Lookup extends StatefulWidget {
  const _Lookup(this.changed, this.offline);
  final bool changed, offline;
  @override
  State<_Lookup> createState() => _LookupState();
}

class _LookupState extends State<_Lookup> {
  String input = '';

  @override
  Widget build(BuildContext context) {
    final number = RegExp(r'^[0-9]+$').hasMatch(input)
        ? int.tryParse(input)
        : null;
    final valid = number != null && number >= 1 && number <= 2147483647;
    final submit = valid && !widget.offline
        ? () => Navigator.pop(context, number)
        : null;
    final theme = Theme.of(context);
    return _TaskDialog(
      icon: Icons.manage_search_rounded,
      title: 'Найти оплату',
      children: [
        if (widget.changed) const _Notice(_changed),
        if (widget.offline)
          const _Notice(_onlineOnly, icon: Icons.cloud_off_rounded),
        const Text(
          'Откройте нужную смену. В «Движениях кассы» найдите номер рядом с приходом.',
        ),
        Text('Номер операции кассы', style: theme.textTheme.titleSmall),
        Semantics(
          label: 'Номер операции кассы',
          child: TextField(
            key: const ValueKey('task-operation-number'),
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixText: '№ ',
              hintText: 'Например, 72',
              errorText: input.isNotEmpty && !valid
                  ? 'Укажите целый номер больше нуля. Сверьте цифры с приходом.'
                  : null,
              errorMaxLines: 5,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.fieldCornerRadius),
              ),
            ),
            onChanged: (value) => setState(() => input = value.trim()),
            onSubmitted: (_) => submit?.call(),
          ),
        ),
        Text(
          'Проверка откроет карточку оплаты. Если ответ задержался, не передавайте деньги повторно.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        _DialogActions('Проверить', Icons.search_rounded, submit),
      ],
    );
  }
}
