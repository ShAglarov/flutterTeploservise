part of 'screens.dart';

class _Report extends StatefulWidget {
  const _Report({required this.data, this.userId});
  final _Data data;
  final int? userId;

  @override
  State<_Report> createState() => _ReportState();
}

class _ReportState extends State<_Report>
    with FinanceLiveState<_Report>, _PayrollRead<_Report, _Row> {
  late String _from = '${widget.data.today.substring(0, 7)}-01';
  late String _to = widget.data.today;
  FinanceApi get _api => widget.data.scope.api;
  bool _saving = false;
  bool _selecting = false;
  bool _deferred = false;

  _Row get _query => {
    'from_date': _from,
    'to_date': _to,
    if (widget.userId != null) 'user_id': widget.userId,
  };

  @override
  Future<_Row> _load() async =>
      await _api.get('/payroll/report', query: _query);

  Future<void> _onChange() async {
    _deferred = _saving || _selecting;
    if (!_deferred) await _refresh();
  }

  Future<void> _select(bool start) async {
    if (_saving || _selecting) return;
    _selecting = true;
    try {
      final day = await _pickDate(context, start ? _from : _to);
      if (!mounted || day == null) return;
      if (day.compareTo(widget.data.today) > 0) {
        _message(context, 'Дата позже текущего дня организации');
        return;
      }
      if (start || day.compareTo(_from) < 0) _from = day;
      if (!start || day.compareTo(_to) > 0) _to = day;
      _deferred = false;
      await _refresh(clear: true);
    } finally {
      _selecting = false;
      if (mounted && _deferred) await _onChange();
    }
  }

  Future<void> _export() async {
    if (_saving || _loading || _selecting || _unavailable(_api)) return;
    setState(() => _saving = true);
    try {
      final bytes = await widget.data.scope.api.bytes(
        '/payroll/report.csv',
        query: _query,
      );
      if (!mounted || _unavailable(_api)) return;
      await FilePicker.saveFile(
        dialogTitle: 'Сохранить персональные расчёты',
        fileName: 'payroll_${_from}_$_to.csv',
        type: FileType.custom,
        allowedExtensions: const ['csv'],
        bytes: bytes,
      );
    } catch (error) {
      if (mounted) _message(context, financeError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
      if (mounted && _deferred) await _onChange();
    }
  }

  Widget _totals(_Row row) => _Totals({
    'Входящий долг': row['opening_cents'],
    'Начислено': row['accrued_cents'],
    'Корректировки': row['adjustments_cents'],
    'Выдано': row['paid_cents'],
    'Возвращено': row['returned_cents'],
    'Исходящий долг': row['closing_cents'],
  });

  @override
  Widget build(BuildContext context) {
    watchFinance(_api, _onChange);
    final data = _result;
    final rows = _rows(data?['rows']);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.userId == null ? 'Сверка за период' : 'Персональный отчёт',
        ),
      ),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: rows.length + 1,
          itemBuilder: (_, i) {
            if (i > 0) {
              final row = rows[i - 1];
              return _Panel([
                Text('${_person(row)} · договор № ${row['number']}'),
                _totals(row),
              ]);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                FinanceSyncBar(
                  api: _api,
                  keys: [financeReadKey('/payroll/report', query: _query)],
                ),
                const PayrollHeading(
                  Icons.date_range_rounded,
                  'Период сверки',
                  hint:
                      'Задайте начало и конец периода. Под итогами показан расчёт по каждому договору.',
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _saving ? null : () => _select(true),
                      icon: const Icon(Icons.calendar_today_outlined, size: 18),
                      label: Text('С ${_day(_from)}'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : () => _select(false),
                      icon: const Icon(Icons.calendar_today_outlined, size: 18),
                      label: Text('По ${_day(_to)}'),
                    ),
                    if (widget.data.scope.export)
                      _withSync(
                        _api,
                        (_) => FilledButton.tonalIcon(
                          onPressed:
                              data == null ||
                                  _loading ||
                                  _saving ||
                                  _unavailable(_api)
                              ? null
                              : _export,
                          icon: const Icon(Icons.download_outlined),
                          label: const Text('Сохранить CSV'),
                        ),
                      ),
                  ],
                ),
                if (_loadError != null)
                  _Retry(_loadError!, _refresh)
                else if (data == null)
                  const Center(child: CircularProgressIndicator())
                else
                  _Panel([
                    Text('Итого по договорам · ${rows.length}'),
                    _totals(data['totals']),
                  ], highlight: true),
              ],
            );
          },
        ),
      ),
    );
  }
}
