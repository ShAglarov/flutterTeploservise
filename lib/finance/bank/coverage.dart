part of 'screens.dart';

String _interval(_Json gap) => gap['start'] == gap['end']
    ? _date(gap['start'])
    : '${_date(gap['start'])} – ${_date(gap['end'])}';

/// The feed has its own timeline. It never sets the full-statement badge.
class _Coverage extends StatelessWidget {
  const _Coverage(this.account, this.onOpen);
  final _Json account;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final period = account['coverage'] as _Json;
    final sync = account['incoming_sync'] as _Json?;
    final gaps = _rows(period['gaps']);
    final missed = _rows(sync?['gaps']);
    return Column(
      spacing: 10,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (period['complete'] == true)
          _Label(
            Icons.verified_outlined,
            'Сверено по ${_date(period['through'])}',
          )
        else if (gaps.isNotEmpty) ...[
          _Cue(
            'Выписка неполная. Дней без полной сверки — ${period['missing_days']}.',
            warning: true,
          ),
          _Fact('Первый пропуск', _interval(gaps.first)),
          if (gaps.length > 1)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Другие интервалы (${gaps.length - 1})'),
              children: [
                for (final gap in gaps.skip(1))
                  TextButton(
                    onPressed: () => onOpen(gap['start']),
                    child: _Label(Icons.date_range_rounded, _interval(gap)),
                  ),
              ],
            ),
          OutlinedButton(
            onPressed: () => onOpen(gaps.first['start']),
            child: const _Label(Icons.fact_check_outlined, 'Проверить пропуск'),
          ),
        ],
        if (period['last_checked_at'] != null)
          _Fact(
            'Последняя полная сверка',
            _decisionTime(period['last_checked_at']),
          ),
        if (period['last_checked_on'] != null && gaps.isNotEmpty)
          _Fact('Последний сверенный день', _date(period['last_checked_on'])),
        if (sync != null) ...[
          const Divider(height: 1),
          const _Label(Icons.qr_code_rounded, 'QR · только поступления'),
          if (sync['last_success_at'] != null)
            _Fact('Успешное получение', _decisionTime(sync['last_success_at']))
          else
            const Text('Получение ещё не подтверждено'),
          if (sync['checked_at'] != null)
            _Fact('Последняя попытка', _decisionTime(sync['checked_at'])),
          if (missed.isNotEmpty) ...[
            _Cue(
              sync['stale'] == true
                  ? 'Нет свежей проверки QR. Уточните подключение и запросите выписку с последнего успешного дня.'
                  : 'Есть пропуски в поступлениях. Загрузите выписку с захватом предыдущего дня. Совпадающие номера проверятся повторно.',
              warning: true,
            ),
            for (final gap in missed)
              _Fact('Проверить поступления', _interval(gap)),
          ] else
            const Text(
              'Списания и комиссии проверьте отдельно по полной выписке.',
            ),
        ],
      ],
    );
  }
}
