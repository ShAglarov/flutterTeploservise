part of 'screens.dart';

class _LoadError extends StatelessWidget {
  const _LoadError({
    required this.error,
    required this.retryYear,
    required this.offline,
    required this.onRetry,
  });

  final String error;
  final int? retryYear;
  final bool offline;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(error, style: TextStyle(color: colors.error)),
              if (offline && retryYear != null)
                const Text(
                  'Выберите ранее открытый год или подключитесь к сети.',
                ),
              const SizedBox(height: 8),
              _Action(
                icon: CupertinoIcons.refresh,
                label: retryYear == null
                    ? 'Обновить'
                    : 'Повторить за $retryYear год',
                onPressed: onRetry,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _YearPicker extends StatelessWidget {
  const _YearPicker(this.report, this.onYear);
  final _Report report;
  final ValueChanged<int>? onYear;

  @override
  Widget build(BuildContext context) {
    final year = report.year;
    final theme = Theme.of(context);
    final picker = DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(AppTheme.fieldCornerRadius),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          isExpanded: true,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          icon: const Icon(CupertinoIcons.chevron_down, size: 18),
          borderRadius: BorderRadius.circular(AppTheme.cardCornerRadius),
          value: year,
          menuMaxHeight: 360,
          itemHeight: null,
          style: theme.textTheme.titleMedium,
          items: [
            for (var y = report.lastYear; y >= 1900; y--)
              DropdownMenuItem(
                value: y,
                alignment: Alignment.center,
                child: Text('$y год', textAlign: TextAlign.center),
              ),
          ],
          onChanged: onYear == null
              ? null
              : (y) {
                  if (y != null && y != year) onYear!(y);
                },
        ),
      ),
    );
    Widget step(int delta) {
      final next = year + delta;
      return IconButton.filledTonal(
        tooltip: delta < 0 ? 'Предыдущий год' : 'Следующий год',
        style: IconButton.styleFrom(
          backgroundColor: AppTheme.subtleFill(context),
          foregroundColor: theme.colorScheme.onSurface,
          minimumSize: const Size.square(46),
        ),
        icon: Icon(
          delta < 0
              ? CupertinoIcons.chevron_left
              : CupertinoIcons.chevron_right,
          size: 19,
        ),
        onPressed: onYear == null || next < 1900 || next > report.lastYear
            ? null
            : () => onYear!(next),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            step(-1),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(label: 'Выбрать год', child: picker),
            ),
            const SizedBox(width: 8),
            step(1),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          report.period,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (year == report.lastYear) ...[
          const SizedBox(height: 4),
          Text(
            'Текущий год. Итоги предварительные.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ],
    );
  }
}

class _Preparation extends StatefulWidget {
  const _Preparation(
    this.report, {
    required this.onYear,
    required this.onSource,
    required this.onSave,
    required this.canExport,
    required this.offline,
    required this.saved,
  });

  final _Report report;
  final ValueChanged<int>? onYear;
  final ValueChanged<String>? onSource;
  final VoidCallback? onSave;
  final bool canExport, offline;
  final (int, String)? saved;

  @override
  State<_Preparation> createState() => _PreparationState();
}

class _PreparationState extends State<_Preparation> {
  bool _checking = false;

  String get _exportHint {
    if (!widget.canExport) {
      return 'Для сохранения PDF нужно право выгрузки отчётов.';
    }
    if (widget.offline) return 'Для сохранения PDF подключитесь к сети.';
    final saved = widget.saved;
    if (saved != null && saved.$1 == widget.report.year) {
      if (saved.$2 != widget.report.snapshot) {
        return 'После выгрузки данные изменились. Проверьте и сохраните PDF заново.';
      }
      return kIsWeb
          ? 'Проверьте файл в загрузках браузера. Подпись и публикация выполняются отдельно.'
          : 'Откройте сохранённый файл, проверьте его и подпишите перед публикацией.';
    }
    return 'PDF включает все разделы. Подпись и публикация выполняются отдельно.';
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.report;
    final theme = Theme.of(context);
    final caution =
        !data.complete || data.hasMismatch || data.warnings.isNotEmpty;
    final small = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(data.name, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            _YearPicker(data, widget.onYear),
            const Divider(height: 24),
            Row(
              children: [
                Icon(
                  caution
                      ? CupertinoIcons.exclamationmark_circle
                      : CupertinoIcons.check_mark_circled,
                  color: caution
                      ? AppTheme.orange(context)
                      : AppTheme.green(context),
                  size: 21,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    data.complete
                        ? 'Полная кассовая история'
                        : 'Неполная кассовая история',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (data.hasMismatch) const Text('Есть расхождения по счетам.'),
            if (data.warnings.isEmpty && !data.complete)
              Text(
                'Часть данных отсутствует. Сверьте счета и журнал.',
                style: small,
              ),
            for (final warning
                in _checking ? data.warnings : data.warnings.take(1))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(warning, style: small),
              ),
            if (!_checking && data.warnings.length > 1)
              Text(
                'Всего замечаний — ${data.warnings.length}. Раскройте проверку.',
                style: small,
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                Semantics(
                  expanded: _checking,
                  child: _Action(
                    icon: _checking
                        ? CupertinoIcons.chevron_up
                        : CupertinoIcons.doc_text_search,
                    label: _checking ? 'Свернуть проверку' : 'Проверить данные',
                    onPressed: () => setState(() => _checking = !_checking),
                  ),
                ),
                if (widget.canExport)
                  _Action(
                    icon: CupertinoIcons.arrow_down_doc,
                    label: 'Сохранить PDF',
                    primary: true,
                    onPressed: widget.onSave,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Semantics(liveRegion: true, child: Text(_exportHint, style: small)),
            if (_checking) _SourceChecks(data, widget.onSource),
          ],
        ),
      ),
    );
  }
}

class _SourceChecks extends StatelessWidget {
  const _SourceChecks(this.data, this.onSource);
  final _Report data;
  final ValueChanged<String>? onSource;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balancesMissing = data.opening == null || data.closing == null;
    final balances = switch ((
      data.hasMismatch,
      balancesMissing,
      data.difference,
    )) {
      (true, _, _) =>
        'Сверьте остаток по каждому счёту с выпиской и операциями.',
      (_, true, _) =>
        'Проверьте начальные остатки в карточках счетов. Пропуски не считаются нулями.',
      (_, _, null) =>
        'Сверка недоступна. Проверьте начальные остатки и операции по счетам.',
      _ =>
        'На дату формирования отчёта общий остаток совпал с расчётом за всю историю счетов.',
    };
    Widget check(String title, String hint) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(hint),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 24),
        check('Остатки организации', balances),
        check(
          'Журнал за ${data.year} год',
          !data.hasMovements
              ? 'Нет движений. Проверьте год и даты операций в журнале.'
              : data.complete
              ? 'Пропусков в кассовой истории не выявлено. Сверьте суммы с выписками и кассой.'
              : 'В журнале могут отсутствовать операции. Сверьте даты и суммы с выписками и кассой.',
        ),
        check(
          'Начисления по домам',
          data.accrued == null
              ? 'Суммы нет. Проверьте платёжные документы за выбранный год.'
              : 'В разделе «Дома» раскройте начисления по видам услуг и проверьте месяцы с документами.',
        ),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            _Action(
              label: 'Кассы и счета',
              icon: CupertinoIcons.creditcard,
              onPressed: onSource == null
                  ? null
                  : () => onSource!('/finance/accounts'),
            ),
            _Action(
              label: 'Журнал операций',
              icon: CupertinoIcons.list_bullet,
              onPressed: onSource == null
                  ? null
                  : () => onSource!('/finance/journal'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Buttons keep their own hit target and let the label wrap at large text sizes.
class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.primary = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final blue = dark ? const Color(0xff93caff) : const Color(0xff075cb3);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 46),
        foregroundColor: primary ? Colors.white : blue,
        backgroundColor: primary ? const Color(0xff075cb3) : blue.withAlpha(23),
        disabledBackgroundColor: AppTheme.subtleFill(context),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.fieldCornerRadius),
        ),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 6),
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}
