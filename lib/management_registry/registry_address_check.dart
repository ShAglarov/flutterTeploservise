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
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var index = 0; index < headings.length; index++)
          Semantics(
            selected: index == active,
            child: _badge(
              headings[index],
              index < active
                  ? Colors.teal
                  : index == active
                  ? AppTheme.accent(context)
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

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
          'Откройте «Сравнение адресов», чтобы выбрать дом вручную. '
          'Перейти к назначениям можно и со спорными строками. '
          'Они не закрепятся за домами автоматически.',
          style: _muted(context),
        ),
        _gap,
      ],
      LayoutBuilder(
        builder: (context, box) {
          final entries = counts.entries.where((e) => e.value != null);
          final compact =
              box.maxWidth < 320 * MediaQuery.textScalerOf(context).scale(1);
          final columns = compact
              ? 1
              : box.maxWidth > 500
              ? 3
              : 2;
          final width = (box.maxWidth - 8 * (columns - 1)) / columns;
          return Wrap(
            spacing: 8,
            runSpacing: compact ? 2 : 8,
            children: [
              for (final entry in entries)
                Container(
                  width: width,
                  padding: EdgeInsets.symmetric(
                    vertical: compact ? 3 : 8,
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
      ),
      _gap,
      ..._addressNotices(
        context,
        check,
        outdated: outdated,
        showManualFilter: compare && canOpen && canRun,
      ),
      if (canOpen)
        Text(
          'Для назначения УК дополнительно проверяем коды домов, повторы и периоды управления. Поэтому итог может отличаться от числа похожих адресов.',
          style: _muted(context),
        ),
      if (check['refined'] is int && (check['refined'] as int) > 0)
        Text(
          'В числе совпадений уточнено по адресу и периодам · ${check['refined']}',
          style: _muted(context),
        ),
      if (compare) ...[
        for (final message in warnings) _info(context, message, warning: true),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (canOpen)
              OutlinedButton(
                onPressed: canRun ? open : null,
                child: const Text('Открыть сравнение адресов'),
              ),
            if (!blocked)
              FilledButton(
                onPressed: canRun ? (ready ? confirm : restart) : null,
                child: Text(
                  ready ? 'Перейти к назначениям' : 'Повторить сверку адресов',
                ),
              ),
          ],
        ),
      ] else if (canReturn && !blocked)
        TextButton(
          onPressed: canRun ? restart : null,
          child: const Text('Вернуться к сверке адресов'),
        ),
    ]);
  }
}
