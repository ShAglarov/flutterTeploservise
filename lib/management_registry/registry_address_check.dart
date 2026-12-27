part of 'management_registry_screen.dart';

const _newAddressCheckHint =
    'В новой сверке учтём ручные привязки вашей организации, сохранённые при публикации или завершении проверки. Черновые решения сбросятся.';

class _ImportStages extends StatelessWidget {
  const _ImportStages(this.status);
  final String status;

  @override
  Widget build(BuildContext context) {
    final active = switch (status) {
      'addresses' => 0,
      'review' => 1,
      _ => 2,
    };
    const headings = [
      '1. Сверка адресов',
      '2. Назначения УК',
      '3. Публикация и ГИС ЖКХ',
    ];
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeInk = isDark
        ? const Color(0xFF9CD1FF)
        : const Color(0xFF0055B8);
    final activeBg = isDark
        ? const Color(0xFF0A84FF).withAlpha(44)
        : const Color(0xFF007AFF).withAlpha(26);
    final activeBorder = isDark
        ? const Color(0xFF83C5FF).withAlpha(140)
        : const Color(0xFF0066D6).withAlpha(110);
    final doneInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.2)!;
    final pendingInk = Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.3)!;
    final inactiveBg = isDark
        ? cs.onSurface.withAlpha(14)
        : cs.surfaceContainerLow;
    final inactiveBorder = cs.outlineVariant.withAlpha(isDark ? 120 : 170);

    Widget stepChip(int index) {
      final isActive = index == active;
      final isDone = index < active;
      final ink = isActive ? activeInk : (isDone ? doneInk : pendingInk);
      return Semantics(
        selected: isActive,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: isActive ? activeBg : inactiveBg,
            border: Border.all(
              color: isActive ? activeBorder : inactiveBorder,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: Center(
                    child: Icon(
                      isDone
                          ? Icons.check_circle_rounded
                          : isActive
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 15,
                      color: ink,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    headings[index],
                    style: TextStyle(
                      color: ink,
                      fontSize: 13,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final inline = box.maxWidth >= 520 * scale;
        return Wrap(
          spacing: inline ? 6 : 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (var index = 0; index < headings.length; index++) ...[
              if (inline && index > 0)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 17,
                  color: pendingInk,
                ),
              stepChip(index),
            ],
          ],
        );
      },
    );
  }
}

String _formatMetricValue(dynamic value) {
  final n = value is int ? value : int.tryParse('$value');
  if (n == null) return '$value';
  final neg = n < 0;
  final digits = n.abs().toString();
  if (digits.length < 4) return neg ? '-$digits' : digits;
  final buf = StringBuffer(neg ? '-' : '');
  final lead = digits.length % 3;
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (i - lead) % 3 == 0) buf.write('\u00A0');
    buf.write(digits[i]);
  }
  return buf.toString();
}

typedef _MetricAccent = ({Color color, IconData? icon, bool emphasize});

Widget _importMetrics(
  Map<String, dynamic> values, {
  bool prominent = false,
  Map<String, _MetricAccent> accents = const {},
  Set<String> quietWhenZero = const {},
}) => LayoutBuilder(
  builder: (context, box) {
    final width = box.maxWidth / MediaQuery.textScalerOf(context).scale(1);
    final columns = width < 310
        ? 1
        : width < 525
        ? 2
        : 3;
    final compact = columns == 1;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!prominent) {
      final rowLabelStyle = TextStyle(
        color: Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.25),
        fontSize: 13.5,
        height: 1.35,
      );
      final rowValueStyle = _strong.copyWith(
        color: cs.onSurface,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
      final quietValueStyle = rowValueStyle.copyWith(
        color: Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.45),
        fontWeight: FontWeight.w600,
      );
      final entries = [
        for (final entry in values.entries)
          if (entry.value != null) entry,
      ];
      Color accentInk(Color c) => isDark
          ? Color.lerp(c, Colors.white, 0.2)!
          : Color.lerp(c, cs.onSurface, 0.28)!;
      BoxDecoration tileBox(_MetricAccent? accent, bool quiet) {
        if (accent != null) {
          return BoxDecoration(
            color: accent.color.withAlpha(
              accent.emphasize ? (isDark ? 34 : 22) : (isDark ? 22 : 14),
            ),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: accent.color.withAlpha(
                accent.emphasize ? (isDark ? 150 : 125) : (isDark ? 95 : 70),
              ),
              width: accent.emphasize ? 1.25 : 1,
            ),
          );
        }
        return BoxDecoration(
          color: cs.onSurface.withAlpha(
            quiet ? (isDark ? 11 : 7) : (isDark ? 18 : 12),
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark
                ? Colors.white.withAlpha(quiet ? 18 : 26)
                : Colors.black.withAlpha(quiet ? 14 : 22),
          ),
        );
      }

      Widget buildRowContent(
        MapEntry<String, dynamic> entry, {
        required bool inCard,
      }) {
        final numVal = entry.value is int
            ? entry.value as int
            : int.tryParse('${entry.value}');
        final isZero = numVal == 0;
        final accent = !isZero ? accents[entry.key] : null;
        final quiet = isZero && quietWhenZero.contains(entry.key);
        final ink = accent == null ? null : accentInk(accent.color);
        final labelStyle = accent != null && accent.emphasize
            ? rowLabelStyle.copyWith(
                color: ink,
                fontWeight: FontWeight.w600,
              )
            : rowLabelStyle;
        final valueStyle = accent != null
            ? rowValueStyle.copyWith(color: ink)
            : (quiet ? quietValueStyle : rowValueStyle);
        final row = Row(
          children: [
            if (accent?.icon != null) ...[
              Icon(accent!.icon, size: 15, color: ink),
              const SizedBox(width: 6),
            ],
            Expanded(child: Text(entry.key, style: labelStyle)),
            const SizedBox(width: 8),
            Text(_formatMetricValue(entry.value), style: valueStyle),
          ],
        );
        if (inCard) {
          return Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
            decoration: tileBox(accent, quiet),
            child: row,
          );
        }
        if (accent != null && accent.emphasize) {
          return Container(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
            decoration: tileBox(accent, false),
            child: row,
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: row,
        );
      }

      if (compact) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < entries.length; i++) ...[
              if (i > 0) const SizedBox(height: 4),
              buildRowContent(entries[i], inCard: false),
            ],
          ],
        );
      }
      final rows = <List<MapEntry<String, dynamic>>>[];
      for (var i = 0; i < entries.length; i += columns) {
        final end = (i + columns).clamp(0, entries.length);
        rows.add(entries.sublist(i, end));
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var r = 0; r < rows.length; r++) ...[
            if (r > 0) const SizedBox(height: 8),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var c = 0; c < columns; c++) ...[
                    if (c > 0) const SizedBox(width: 8),
                    if (c < rows[r].length)
                      Expanded(child: buildRowContent(rows[r][c], inCard: true))
                    else
                      const Expanded(child: SizedBox()),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    }
    final entries = [
      for (final entry in values.entries)
        if (entry.value != null) entry,
    ];
    final cardDecoration = BoxDecoration(
      color: cs.onSurface.withAlpha(isDark ? 18 : 12),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: isDark
            ? Colors.white.withAlpha(28)
            : Colors.black.withAlpha(24),
      ),
    );
    final labelStyle = TextStyle(
      color: Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.3),
      fontSize: compact ? 13.5 : 13,
      fontWeight: FontWeight.w500,
      height: 1.3,
    );
    final valueStyle = TextStyle(
      color: cs.onSurface,
      fontSize: compact ? 16 : 20,
      fontWeight: FontWeight.w700,
      height: 1.2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: cardDecoration,
              child: Row(
                children: [
                  Expanded(child: Text(entries[i].key, style: labelStyle)),
                  const SizedBox(width: 10),
                  Text(
                    _formatMetricValue(entries[i].value),
                    style: valueStyle,
                  ),
                ],
              ),
            ),
          ],
        ],
      );
    }
    final rows = <List<MapEntry<String, dynamic>>>[];
    for (var i = 0; i < entries.length; i += columns) {
      final end = (i + columns).clamp(0, entries.length);
      rows.add(entries.sublist(i, end));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) const SizedBox(width: 10),
                  if (c < rows[r].length)
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: cardDecoration,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(rows[r][c].key, style: labelStyle),
                            const SizedBox(height: 6),
                            Text(
                              _formatMetricValue(rows[r][c].value),
                              style: valueStyle,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    const Expanded(child: SizedBox()),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  },
);

List<Widget> _addressNotices(
  BuildContext context,
  RegistryData check, {
  bool outdated = false,
  bool showManualFilter = false,
}) {
  final manual = _integer(check['manual']);
  final reused = _integer(check['reused']) ?? 0;
  final unavailable = _integer(check['manual_unavailable']) ?? 0;
  final message = _text(check['message']);
  return [
    if (reused > 0) ...[
      Text(
        'Ранее подтверждено вручную в вашей организации · $reused'
        '${manual != null && manual >= reused ? ' из $manual' : ''}',
        style: _strong,
      ),
      if (showManualFilter)
        Text(
          'Чтобы уточнить выбор, откройте сравнение адресов и выберите фильтр «Исправлено вручную».',
          style: _muted(context),
        ),
      _gap,
    ],
    if (unavailable > 0)
      Text(
        'Ручные привязки, которые не будут применены · $unavailable',
        style: _strong,
      ),
    if (message.isNotEmpty)
      _info(
        context,
        message,
        warning: unavailable > 0 || outdated || check['ready'] != true,
      ),
  ];
}

class _AddressCheckPanel extends StatelessWidget {
  const _AddressCheckPanel({
    required this.check,
    required this.compare,
    required this.blocked,
    required this.outdated,
    required this.warnings,
    required this.canRun,
    required this.canReturn,
    required this.open,
    required this.confirm,
    required this.restart,
  });
  final RegistryData check;
  final bool compare, blocked, outdated, canRun, canReturn;
  final List<String> warnings;
  final VoidCallback open, confirm, restart;

  @override
  Widget build(BuildContext context) {
    final ready =
        !outdated && check['ready'] == true && _text(check['token']).isNotEmpty;
    final canOpen =
        check['can_open'] == true && _text(check['session_id']).isNotEmpty;
    final unresolved = [
      'disputed',
      'missing',
      'blocked',
    ].any((key) => (_integer(check[key]) ?? 0) > 0);
    final counts = {
      'Всего адресов': check['total'],
      'Совпало': check['matched'],
      'Вручную': check['manual'],
      'Спорных': check['disputed'],
      'Не найдено': check['missing'],
      'Заблокировано': check['blocked'],
    };
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bodyHintStyle = TextStyle(
      color: Color.lerp(cs.onSurface, cs.onSurfaceVariant, 0.25),
      fontSize: 13.5,
      height: 1.45,
    );
    final secondaryActionStyle = OutlinedButton.styleFrom(
      foregroundColor: _accentText(context),
      side: BorderSide(
        color: isDark
            ? const Color(0xFF83C5FF).withAlpha(120)
            : const Color(0xFF0656AD).withAlpha(100),
      ),
    );
    return _panel(compare ? 'Сверка адресов' : 'Итог сверки адресов', [
      if (compare && !blocked) ...[
        Text(
          !ready
              ? 'Повторите сверку. Повторно загружать файл не нужно.'
              : unresolved
              ? canOpen
                    ? 'Откройте сравнение, чтобы уточнить спорные адреса вручную. Перейти к назначениям можно без публикации.'
                    : 'Есть адреса без подтверждения. На следующем шаге проверьте назначения УК до публикации.'
              : 'Далее проверьте назначения УК. Реестр и карта пока не изменятся.',
          style: bodyHintStyle,
        ),
        _gap,
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: canRun ? (ready ? confirm : restart) : null,
              icon: Icon(
                ready ? Icons.arrow_forward_rounded : Icons.refresh_rounded,
                size: 18,
              ),
              label: Text(
                ready ? 'Перейти к назначениям' : 'Повторить сверку адресов',
              ),
            ),
            if (canOpen)
              OutlinedButton.icon(
                style: secondaryActionStyle,
                onPressed: canRun ? open : null,
                icon: const Icon(Icons.manage_search_rounded, size: 18),
                label: const Text('Открыть сравнение адресов'),
              ),
          ],
        ),
        const SizedBox(height: 12),
      ],
      _importMetrics(
        counts,
        accents: {
          'Совпало': (
            color: AppTheme.green(context),
            icon: Icons.check_circle_outline_rounded,
            emphasize: false,
          ),
          'Вручную': (
            color: AppTheme.accent(context),
            icon: Icons.edit_outlined,
            emphasize: true,
          ),
          'Спорных': (
            color: AppTheme.orange(context),
            icon: Icons.help_outline_rounded,
            emphasize: true,
          ),
          'Не найдено': (
            color: AppTheme.red(context),
            icon: Icons.highlight_off_rounded,
            emphasize: true,
          ),
          'Заблокировано': (
            color: AppTheme.red(context),
            icon: Icons.block_rounded,
            emphasize: true,
          ),
        },
        quietWhenZero: const {
          'Вручную',
          'Спорных',
          'Не найдено',
          'Заблокировано',
        },
      ),
      _gap,
      // On review these notices appear before the publication action.
      if (compare || !canReturn || blocked)
        ..._addressNotices(
          context,
          check,
          outdated: outdated,
          showManualFilter: compare && canOpen && canRun,
        ),
      if (check['refined'] is int && (check['refined'] as int) > 0)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: isDark
                ? cs.onSurface.withAlpha(14)
                : cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: cs.outlineVariant.withAlpha(isDark ? 120 : 175),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 17,
                  color: _accentText(context),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'В числе совпадений уточнено по адресу и периодам · ${check['refined']}',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      if (compare)
        for (final message in warnings) _info(context, message, warning: true),
      if (compare && blocked && canOpen)
        OutlinedButton(
          style: secondaryActionStyle,
          onPressed: canRun ? open : null,
          child: const Text('Открыть сравнение адресов'),
        ),
      if (!compare && canReturn && !blocked)
        TextButton.icon(
          onPressed: canRun ? restart : null,
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: const Text('Вернуться к сверке адресов'),
        ),
      if (canOpen && unresolved)
        Text(
          'Для назначения проверяем также коды домов, повторы и периоды. Поэтому совпадений может быть меньше, чем похожих адресов.',
          style: bodyHintStyle,
        ),
    ]);
  }
}
