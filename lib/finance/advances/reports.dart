import 'package:flutter/material.dart';

import '../finance_api.dart' show formatMoney;
import 'api.dart';

typedef _Map = Map<String, dynamic>;

List<_Map> _list(Object? data) => (data as List? ?? const []).cast<_Map>();
String _iso(DateTime day) => day.toIso8601String().substring(0, 10);
String _date(String iso) => iso.substring(0, 10).split('-').reversed.join('.');
const _limit = 20;
const _roles = [
  'advance.account',
  'advance.read',
  'advance.approve',
  'advance.records',
  'advance.material',
];

/// Only the hub owns the scroll view. Results belong to one user, organisation
/// and exact selection. Downloading asks the server to verify the whole set.
class ReportsSection extends StatefulWidget {
  const ReportsSection({super.key, required this.scope});
  final AdvanceScope scope;

  @override
  State<ReportsSection> createState() => _ReportsState();
}

class _ReportsState extends State<ReportsSection> {
  AdvanceScope get scope => widget.scope;
  final _search = TextEditingController();
  final _selected = <String, dynamic>{};
  final _resultAnchor = GlobalKey();
  int _revision = 0;
  bool _busy = false;
  String? _error;
  _Map? _options, _result;
  late DateTime _from, _to;
  String _register = 'balances';
  String _basis = 'movement';
  bool _allTime = false;

  bool get allowed => _roles.any(scope.can);
  bool get _export =>
      scope.can('advance.export') && _options?['can_export'] == true;
  int? get _id => scope.purchase?['id'];
  bool get _records => _register == 'acts' || _register == 'letters';
  bool get _loaded => _options != null && _result != null;
  bool get _canSend => !_busy && (_allTime || !_from.isAfter(_to));
  DateTime get _today =>
      DateTime.tryParse(
        _options?['today'] ?? scope.contextData['today'] ?? '',
      ) ??
      DateUtils.dateOnly(DateTime.now());

  @override
  void initState() {
    super.initState();
    _reset();
    if (allowed) _load(options: true);
  }

  @override
  void didUpdateWidget(ReportsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.scope;
    if (!identical(scope.api, old.api) ||
        old.purchase?['id'] != _id ||
        [
          'organization_id',
          'user_id',
        ].any((k) => scope.contextData[k] != old.contextData[k]) ||
        [
          ..._roles,
          'advance.export',
        ].any((key) => old.can(key) != scope.can(key))) {
      _revision++;
      _options = null;
      _register = 'balances';
      _reset();
      if (allowed) _load(options: true);
    } else if (old.purchase?['version'] != scope.purchase?['version'] ||
        !identical(old, scope)) {
      if (allowed && !_busy && _loaded) _load(options: true);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reset() {
    _selected.clear();
    _search.clear();
    _to = _today;
    _from = DateTime(_to.year, _to.month);
    _allTime = _id != null;
    _basis = 'movement';
    _error = null;
    _result = null;
  }

  _Map _query({int offset = 0, String? fingerprint}) => {
    'register': _register,
    'basis': _basis,
    'purchase_id': ?_id,
    if (!_allTime) 'from_date': _iso(_from),
    'to_date': _iso(_to),
    'offset': offset,
    'limit': _limit,
    'fingerprint': ?fingerprint,
    if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
    ..._selected,
  };

  void _change(VoidCallback edit) {
    setState(() {
      // A focused hardware keyboard can still edit during a pending load.
      if (_busy) {
        _revision++;
        _busy = false;
      }
      edit();
      _result = null;
      _error = null;
    });
  }

  void _failure(Object e) {
    _error = e is AdvanceException
        ? e.message
        : 'Не удалось получить реестр. Проверьте подключение и повторите.';
    if (e is AdvanceException && const [401, 403, 404].contains(e.statusCode)) {
      _options = null;
      _reset();
      _error = 'Доступ изменился. Обновите список доступных реестров.';
    }
    _result = null;
  }

  Future<void> _load({
    bool options = false,
    int offset = 0,
    bool page = false,
  }) async {
    final task = ++_revision;
    final stamp = page ? (_result?['fingerprint'] as String?) : null;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (options || _options == null) {
        final response = await scope.api.get('/reports/filters');
        if (!mounted || task != _revision) return;
        _options = Map<String, dynamic>.from(response as Map);
        final regs = _options!['registers'] as Map;
        if (regs.isEmpty) {
          throw const AdvanceException('Нет доступных реестров.');
        }
        if (_register != 'all' && !regs.containsKey(_register)) {
          _register = regs.keys.first;
        }
      }
      final response = await scope.api.get(
        '/reports/table',
        query: _query(offset: offset, fingerprint: stamp),
      );
      if (!mounted || task != _revision) return;
      final data = Map<String, dynamic>.from(response as Map);
      if (data['fingerprint'] is! String || data['registers'] is! List) {
        throw const FormatException();
      }
      _result = data;
      if (page) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final anchor = _resultAnchor.currentContext;
          if (anchor != null && mounted) {
            Scrollable.ensureVisible(
              anchor,
              duration: const Duration(milliseconds: 220),
            );
          }
        });
      }
    } catch (e) {
      if (mounted && task == _revision) _failure(e);
    } finally {
      if (mounted && task == _revision) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (!_canSend || !_loaded || !_export) return;
    final task = ++_revision;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await scope.api.save(
        '/reports/xlsx',
        'Подотчёт_${_register}_${_iso(_to)}.xlsx',
        query: _query(fingerprint: _result!['fingerprint']),
      );
    } catch (e) {
      if (mounted && task == _revision) _failure(e);
    } finally {
      if (mounted && task == _revision) setState(() => _busy = false);
    }
  }

  Future<void> _chooseDate(bool start) async {
    final stamp = _revision;
    final next = await showDatePicker(
      context: context,
      initialDate: start ? _from : _to,
      firstDate: DateTime(1900),
      lastDate: _today,
      helpText: start ? 'Начало периода' : 'Дата отчёта включительно',
    );
    if (!mounted || stamp != _revision || next == null) return;
    _change(() {
      if (start) {
        _allTime = false;
        _from = next;
      } else {
        _to = next;
        if (_from.isAfter(_to)) _from = DateTime(_to.year, _to.month);
      }
    });
  }

  Widget _action(
    String label,
    IconData icon,
    VoidCallback? callback, {
    bool primary = false,
  }) {
    final title = Text(label, textAlign: TextAlign.center);
    return primary
        ? FilledButton.icon(
            onPressed: _busy ? null : callback,
            icon: Icon(icon, size: 18),
            label: title,
          )
        : OutlinedButton.icon(
            onPressed: _busy ? null : callback,
            icon: Icon(icon, size: 18),
            label: title,
          );
  }

  Widget _pick(String key, String label, Map<Object, String> options) =>
      _Choice(
        label: label,
        value: _selected[key],
        options: options,
        onChanged: (v) => _change(() {
          if (v == null) {
            _selected.remove(key);
          } else {
            _selected[key] = v;
          }
        }),
      );

  Widget _filters(_Map options) {
    final registers = Map<String, String>.from(options['registers']);
    final buyers = _list(options['people']);
    final houses = _list(options['houses']);
    final departments = (options['departments'] as List).cast<String>();
    final statuses = Map<String, String>.from(options['statuses']);
    final basis = Map<String, String>.from(options['basis']);
    return AbsorbPointer(
      absorbing: _busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Choice(
            label: 'Реестр',
            value: _register,
            options: {
              ...registers,
              if (registers.length > 1) 'all': 'Все доступные реестры',
            },
            requiredChoice: true,
            onChanged: (v) => _change(() {
              _register = v as String;
              _selected.clear();
              _search.clear();
              if (_records) _basis = 'movement';
            }),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _action(
                _allTime ? 'С начала учёта' : 'С ${_date(_iso(_from))}',
                Icons.calendar_month_outlined,
                () => _chooseDate(true),
              ),
              _action(
                'На ${_date(_iso(_to))}',
                Icons.event_outlined,
                () => _chooseDate(false),
              ),
              if (const ['balances', 'turnover'].contains(_register))
                _action(
                  'На конец прошлого года',
                  Icons.event_repeat_outlined,
                  () => _change(() {
                    _to = DateTime(_today.year - 1, 12, 31);
                    _from = DateTime(_to.year, 1, 1);
                    _allTime = false;
                  }),
                ),
              if (!_allTime)
                _action(
                  'За всё время',
                  Icons.history,
                  () => _change(() {
                    _allTime = true;
                    _to = _today;
                  }),
                ),
            ],
          ),
          if (const ['balances', 'turnover', 'all'].contains(_register))
            const _Note(
              'Остатки на конец выбранного дня. Учитываем только проведённые и зарегистрированные к этой дате операции.',
            ),
          if (_register == 'receipts')
            const _Note(
              'Чек учитывается один раз, даже если его позиции распределены между заявками.',
            ),
          if (_register == 'reconciliation')
            const _Note(
              'Сравните суммы внешнего движения, журнала и кассового ордера. Расшифровка покажет причину расхождения.',
            ),
          if (_id != null)
            const _Note(
              'Показана только эта заявка и связанные с ней основания.',
            ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              'Отборы${_selected.isEmpty ? '' : ' · ${_selected.length}'}',
            ),
            children: [
              if (!_records && basis.length > 1 && _id == null)
                _Choice(
                  label: 'По какой дате отбирать',
                  value: _basis,
                  options: basis,
                  requiredChoice: true,
                  onChanged: (v) => _change(() => _basis = v as String),
                ),
              if (!_records && _id == null) ...[
                if (buyers.isNotEmpty)
                  _pick('buyer_id', 'Получатель', {
                    for (final b in buyers) b['id'] as int: b['name'] as String,
                  }),
                if (departments.isNotEmpty)
                  _pick('department', 'Подразделение', {
                    for (final d in departments) d: d,
                  }),
                if (houses.isNotEmpty)
                  _pick('house_id', 'Дом', {
                    for (final h in houses) h['id'] as int: h['name'] as String,
                  }),
                if (statuses.isNotEmpty)
                  _pick('status', 'Состояние заявки', statuses),
              ],
              TextField(
                controller: _search,
                maxLength: 160,
                decoration: const InputDecoration(
                  labelText: 'Поиск по строкам',
                  hintText: 'Номер или название',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (_) => _change(() {}),
              ),
              _action(
                'Сбросить отборы',
                Icons.restart_alt,
                () => _change(_reset),
              ),
            ],
          ),
          if (!_allTime && _from.isAfter(_to))
            const _Note('Начало периода позже даты отчёта. Измените дату.'),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _action(
                _loaded ? 'Обновить' : 'Показать',
                Icons.refresh_rounded,
                _canSend ? () => _load() : null,
                primary: true,
              ),
              if (_export)
                _action(
                  'Скачать Excel',
                  Icons.file_download_outlined,
                  _loaded ? _save : null,
                ),
            ],
          ),
          if (!_loaded && !_busy && _error == null)
            const _Note(
              'Нажмите «Показать», чтобы проверить строки и итоги перед выгрузкой.',
            ),
          if (_loaded && _export)
            const _Note(
              'В Excel попадут все строки выборки, включая остальные страницы.',
            ),
        ],
      ),
    );
  }

  Widget _figures(_Map register, String key) {
    final values = register[key] as Map;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final col in _list(register['columns']))
          if (values[col['key']] is int)
            _Value(col['label'], formatMoney(values[col['key']])),
      ],
    );
  }

  Widget _row(_Map register, _Map row, int index) {
    final cols = _list(register['columns']);
    final control = row['control'];
    final heading = [
      row['number'] ?? row['record_id'] ?? row['purchase_id'] ?? index + 1,
      row['kind'] ?? row['name'] ?? row['topic'] ?? row['work'] ?? row['buyer'],
    ].whereType<Object>().join(' · ');
    final warn =
        control is String &&
        !const [
          'Сверено',
          'Без движения денег',
          'Переходящий остаток',
        ].contains(control);
    return ExpansionTile(
      key: ValueKey((_result?['fingerprint'], _result?['offset'], index)),
      tilePadding: EdgeInsets.zero,
      title: Text(heading),
      subtitle: control == null
          ? null
          : Text(
              control,
              style: TextStyle(
                color: warn ? Theme.of(context).colorScheme.error : null,
              ),
            ),
      children: [
        for (final col in cols)
          if (row[col['key']] case final value?)
            if (value != '')
              _Value(col['label'], switch (col['kind']) {
                'money' => formatMoney(value as int),
                'date' => _date(value as String),
                _ => value.toString(),
              }),
        if (_id == null && row['purchase_id'] is int && !_records)
          _action('Открыть заявку', Icons.open_in_new, () async {
            try {
              await scope.open(row['purchase_id']);
              if (mounted && !_busy) await _load(options: true);
            } catch (e) {
              if (mounted) setState(() => _failure(e));
            }
          }),
      ],
    );
  }

  Widget _table(_Map register, int offset) {
    final rows = _list(register['rows']);
    final groups = _list(register['groups']);
    final count = register['count'] as int;
    final totals = register['filtered'] as Map;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              register['name'],
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text('Строк по отбору — $count из ${register['total_count']}'),
            if (totals.containsKey('due_to_org_cents')) ...[
              _Value(
                'К возврату в организацию',
                formatMoney(totals['due_to_org_cents']),
              ),
              _Value(
                'К возмещению сотрудникам',
                formatMoney(totals['due_to_employee_cents']),
              ),
            ],
            if (totals.isNotEmpty) ...[
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Итоги выборки'),
                children: [_figures(register, 'filtered')],
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('До отбора'),
                children: [_figures(register, 'total')],
              ),
            ],
            if (groups.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('По сотрудникам и подразделениям'),
                children: [
                  for (final group in groups)
                    ExpansionTile(
                      title: Text('${group['scope']} · ${group['name']}'),
                      children: [
                        _figures({...register, 'group': group}, 'group'),
                      ],
                    ),
                ],
              ),
            if (count == 0)
              const _Note('Строк нет. Проверьте период и отборы.'),
            if (_register != 'all' && count > 0) ...[
              Text('Строки ${offset + 1}–${offset + rows.length} из $count'),
              for (var i = 0; i < rows.length; i++) _row(register, rows[i], i),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (offset > 0)
                    _action(
                      'Назад',
                      Icons.arrow_back,
                      () => _load(offset: offset - _limit, page: true),
                    ),
                  if (offset + rows.length < count)
                    _action(
                      'Далее',
                      Icons.arrow_forward,
                      () => _load(offset: offset + _limit, page: true),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!allowed) return const SizedBox.shrink();
    final r = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Реестры и сверка', style: Theme.of(context).textTheme.titleLarge),
        const _Note(
          'Выберите реестр и период. Нажмите на строку, чтобы увидеть детали.',
        ),
        if (_options case final opts?) _filters(opts),
        if (_busy) const LinearProgressIndicator(),
        if (_error case final message?) ...[
          _Note(message),
          _action(
            'Загрузить заново',
            Icons.refresh,
            () => _load(options: true),
          ),
        ],
        if (r != null) ...[
          const SizedBox(height: 10),
          Text(
            r['organization'],
            key: _resultAnchor,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(r['period']),
          _Note(r['selection']),
          if (_register == 'all')
            const _Note(
              'Ниже — состав книги. Выберите один реестр, чтобы открыть его строки.',
            ),
          for (final register in _list(r['registers']))
            _table(register, r['offset']),
        ],
      ],
    );
  }
}

class _Choice extends StatefulWidget {
  const _Choice({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.requiredChoice = false,
  });
  final String label;
  final Object? value;
  final Map<Object, String> options;
  final ValueChanged<Object?> onChanged;
  final bool requiredChoice;
  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  final _controller = ExpansibleController();
  String _pattern = '';
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.options.entries
        .where((e) => e.value.toLowerCase().contains(_pattern))
        .toList();
    Widget tile(Object? key, String label) => ListTile(
      title: Text(label),
      selected: key == widget.value,
      trailing: key == widget.value
          ? const Icon(Icons.check_circle_outline)
          : null,
      onTap: () {
        _controller.collapse();
        widget.onChanged(key);
      },
    );
    return ExpansionTile(
      controller: _controller,
      title: Text(widget.label),
      subtitle: Text(widget.options[widget.value] ?? 'Все'),
      tilePadding: EdgeInsets.zero,
      onExpansionChanged: (open) {
        if (!open) _pattern = '';
      },
      children: [
        if (widget.options.length > 8)
          TextField(
            decoration: const InputDecoration(labelText: 'Найти вариант'),
            onChanged: (v) => setState(() => _pattern = v.trim().toLowerCase()),
          ),
        if (!widget.requiredChoice) tile(null, 'Все'),
        if (entries.isEmpty) const _Note('Совпадений нет.'),
        if (entries.length > 10)
          SizedBox(
            height: 260,
            child: ListView.builder(
              primary: false,
              itemCount: entries.length,
              itemBuilder: (_, i) => tile(entries[i].key, entries[i].value),
            ),
          )
        else
          for (final entry in entries) tile(entry.key, entry.value),
      ],
    );
  }
}

class _Value extends StatelessWidget {
  const _Value(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: theme.bodySmall),
          Text(value, style: theme.titleSmall),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35),
    ),
  );
}
