part of 'screens.dart';

class _Report extends StatefulWidget {
  const _Report({required this.data, this.userId});
  final _Data data;
  final int? userId;

  @override
  State<_Report> createState() => _ReportState();
}

class _ReportState extends State<_Report> {
  late String _from = '${widget.data.today.substring(0, 7)}-01';
  late String _to = widget.data.today;
  late Future<dynamic> _request = _load();
  bool _saving = false;

  _Row get _query => {
    'from_date': _from,
    'to_date': _to,
    if (widget.userId != null) 'user_id': widget.userId,
  };

  Future<dynamic> _load() =>
      widget.data.scope.api.get('/payroll/report', query: _query);

  Future<void> _select(bool start) async {
    final day = await _pickDate(context, start ? _from : _to);
    if (!mounted || day == null) return;
    if (day.compareTo(widget.data.today) > 0) {
      _message(context, 'Дата позже текущего дня организации');
      return;
    }
    setState(() {
      if (start || day.compareTo(_from) < 0) _from = day;
      if (!start || day.compareTo(_to) > 0) _to = day;
      _request = _load();
    });
  }

  Future<void> _export() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final bytes = await widget.data.scope.api.bytes(
        '/payroll/report.csv',
        query: _query,
      );
      if (!mounted) return;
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.userId == null ? 'Сверка за период' : 'Персональный отчёт',
      ),
    ),
    body: SafeArea(
      child: FutureBuilder<dynamic>(
        future: _request,
        builder: (context, snapshot) {
          final ready = snapshot.connectionState == ConnectionState.done;
          final _Row? data = ready ? snapshot.data : null;
          final rows = _rows(data?['rows']);
          return Column(
            children: [
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: _saving ? null : () => _select(true),
                    child: Text('С ${_day(_from)}'),
                  ),
                  OutlinedButton(
                    onPressed: _saving ? null : () => _select(false),
                    child: Text('По ${_day(_to)}'),
                  ),
                  if (widget.data.scope.export)
                    FilledButton.tonalIcon(
                      onPressed: data == null || _saving ? null : _export,
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Сохранить CSV'),
                    ),
                ],
              ),
              Expanded(
                child: !ready
                    ? const Center(child: CircularProgressIndicator())
                    : data == null
                    ? _Retry(
                        snapshot.error!,
                        () => setState(() {
                          _request = _load();
                        }),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(14),
                        itemCount: rows.length + 1,
                        itemBuilder: (_, i) {
                          if (i == 0) {
                            return _Panel([
                              Text('Итого по договорам · ${rows.length}'),
                              _totals(data['totals']),
                            ], highlight: true);
                          }
                          final row = rows[i - 1];
                          return _Panel([
                            Text(
                              '${_person(row)} · договор № ${row['number']}',
                            ),
                            _totals(row),
                          ]);
                        },
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
