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
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var index = 0; index < headings.length; index++)
          Semantics(
            selected: index == active,
            child: index == active
                ? _badge(headings[index], AppTheme.accent(context))
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        index < active
                            ? Icons.check_rounded
                            : Icons.circle_outlined,
                        size: index < active ? 16 : 10,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(headings[index], style: _muted(context)),
                      ),
                    ],
                  ),
          ),
      ],
    );
  }
}

Widget _importMetrics(Map<String, dynamic> values) => LayoutBuilder(
  builder: (context, box) {
    final width = box.maxWidth / MediaQuery.textScalerOf(context).scale(1);
    final columns = width < 310
        ? 1
        : width < 525
        ? 2
        : 3;
    final compact = columns == 1;
    return Wrap(
      spacing: 8,
      runSpacing: compact ? 2 : 6,
      children: [
        for (final entry in values.entries)
          if (entry.value != null)
            Container(
              width: (box.maxWidth - 8 * (columns - 1)) / columns,
              padding: EdgeInsets.symmetric(
                vertical: compact ? 2 : 7,
                horizontal: compact ? 0 : 10,
              ),
              decoration: compact
                  ? null
                  : BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withAlpha(10),
                      borderRadius: BorderRadius.circular(10),
                    ),
              child: Row(
                children: [
                  Expanded(child: Text(entry.key, style: _muted(context))),
                  const SizedBox(width: 4),
                  Text('${entry.value}', style: _strong),
                ],
              ),
            ),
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
          style: _muted(context),
        ),
        _gap,
        Wrap(
          spacing: 10,
          runSpacing: 4,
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
                onPressed: canRun ? open : null,
                icon: const Icon(Icons.manage_search_rounded, size: 18),
                label: const Text('Открыть сравнение адресов'),
              ),
          ],
        ),
        _gap,
      ],
      _importMetrics(counts),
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
        Text(
          'В числе совпадений уточнено по адресу и периодам · ${check['refined']}',
          style: _muted(context),
        ),
      if (compare)
        for (final message in warnings) _info(context, message, warning: true),
      if (compare && blocked && canOpen)
        OutlinedButton(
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
          style: _muted(context),
        ),
    ]);
  }
}
