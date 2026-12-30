import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';

typedef _Json = Map<String, dynamic>;

/// The server is the authority on both the source list and individual files.
class LegacySection extends StatelessWidget {
  const LegacySection({super.key, required this.scope});

  final AdvanceScope scope;

  @override
  Widget build(BuildContext context) {
    final data = scope.contextData;
    return _Catalogue(
      key: ValueKey((
        data['organization_id'],
        data['user_id'],
        scope.purchase?['id'],
        scope.purchase?['version'],
        data['rights'].toString(),
        scope.api,
      )),
      scope: scope,
    );
  }
}

class _Catalogue extends StatefulWidget {
  const _Catalogue({super.key, required this.scope});
  final AdvanceScope scope;

  @override
  State<_Catalogue> createState() => _CatalogueState();
}

String _iso(DateTime day) => day.toIso8601String().split('T').first;
String _day(Object? value) =>
    (value ?? '').toString().split('-').reversed.join('.');
List<_Json> _rows(dynamic value) =>
    (value as List).map((v) => _Json.from(v as Map)).toList();

class _CatalogueState extends State<_Catalogue> {
  AdvanceScope get scope => widget.scope;
  final _filter = TextEditingController();
  final _id = TextEditingController();
  List<_Json> _sources = [];
  List<_Json> _items = [];
  _Json? _source;
  DateTimeRange? _period;
  int? _before;
  int? _selectedId;
  int _request = 0;
  bool _export = false;
  bool _loading = true;
  String? _error;
  String? _saving;

  _Json get _links => {
    if (scope.purchase != null) 'purchase_id': scope.purchase!['id'],
  };

  _Json get _filters => {
    ..._links,
    if (_period != null) 'from_date': _iso(_period!.start),
    if (_period != null) 'to_date': _iso(_period!.end),
    if (_selectedId != null) 'ident': _selectedId,
  };

  String get _base => '/legacy/${_source!['key']}';
  bool get _busy => _loading || _saving != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _filter.dispose();
    _id.dispose();
    super.dispose();
  }

  void _failure(Object error) {
    final status = error is AdvanceException ? error.statusCode : null;
    final revoked = status == 401 || status == 403 || status == 404;
    if (revoked) {
      _source = null;
      _items = [];
      _sources = [];
      _export = false;
      _id.clear();
      _filter.clear();
      _selectedId = null;
    }
    _error = switch (status) {
      401 || 403 || 404 => 'Доступ изменился. Обновите список документов.',
      409 =>
        'Оригинал отсутствует или изменён. Проверьте его в исходном разделе.',
      413 => 'Скачайте страницы по отдельности.',
      422 when _saving?.endsWith('/ocr') == true =>
        'Текст не удалось распознать. Проверьте качество и формат скана.',
      422 => 'Проверьте период и номер записи.',
      _ => 'Не удалось получить документ. Проверьте соединение и повторите.',
    };
  }

  Future<void> _load({_Json? source, bool next = false}) async {
    final ticket = ++_request;
    setState(() {
      _error = null;
      _loading = true;
      if (_source != source) {
        _selectedId = null;
        _id.clear();
        _period = null;
      }
      _source = source;
      if (!next) {
        _items = [];
        _before = null;
      }
      if (source == null) _sources = [];
    });
    try {
      final result = await scope.api.get(
        source == null ? '/legacy/catalog' : _base,
        query: source == null
            ? _links
            : {..._filters, if (next) 'before': _before},
      );
      if (!mounted || ticket != _request) return;
      setState(() {
        _export = result['can_export'] == true && scope.can('advance.export');
        if (source == null) {
          _sources = _rows(result['sources']);
        } else {
          _items = [..._items, ..._rows(result['items'])];
          _before = result['before'] as int?;
        }
      });
    } catch (e) {
      if (mounted && ticket == _request) setState(() => _failure(e));
    } finally {
      if (mounted && ticket == _request) setState(() => _loading = false);
    }
  }

  Future<void> _dates() async {
    final now = DateTime.now();
    final period = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year + 20, 12, 31),
      initialDateRange: _period,
      helpText: 'Период документов',
      saveText: 'Применить',
    );
    if (!mounted || period == null) return;
    _period = period;
    await _load(source: _source);
  }

  Future<void> _save(String format, {_Json? item, _Json? file}) async {
    if (_busy) return;
    final id = item?['id'];
    final path = id == null ? '$_base/xlsx' : '$_base/$id/$format';
    final ext = switch (format) {
      'original' => file!['ext'],
      'ocr' => 'docx',
      'native' => 'xlsx',
      _ => format,
    };
    final page = file?['page'];
    final name = ['Pulse', _source!['key'], ?id, format, ?page].join('-');
    setState(() {
      _saving = path;
      _error = null;
    });
    try {
      await scope.api.save(
        path,
        '$name.$ext',
        query: item == null ? _filters : {..._links, 'page': ?page},
      );
    } catch (e) {
      if (mounted) setState(() => _failure(e));
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  void _records(_Json row) {
    final id = scope.purchase?['id'];
    Navigator.pushNamed(
      context,
      id == null ? '/finance/advances' : '/finance/advances/$id',
      arguments: {
        'section': 'records',
        'organization_id': ?scope.contextData['organization_id'],
        for (final k in ['incident_id', 'house_id', 'work_id']) k: ?row[k],
      },
    );
  }

  Widget _sourcesList() {
    final text = _filter.text.trim().toLowerCase();
    final choices = _sources.where(
      (s) => s['title'].toString().toLowerCase().contains(text),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Документы разделов',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          scope.purchase == null
              ? 'Выберите источник. Копии сохраняются без регистрации и отправки.'
              : 'Показаны документы связанного инцидента. Печать не меняет заявку.',
        ),
        if (_sources.isNotEmpty) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _filter,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Найти раздел',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Очистить',
                      onPressed: () => setState(_filter.clear),
                      icon: const Icon(Icons.clear),
                    ),
            ),
          ),
        ],
        if (!_loading && _error == null && choices.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              _sources.isEmpty
                  ? 'Нет доступных источников.'
                  : 'Раздел не найден.',
            ),
          ),
        for (final source in choices)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.folder_outlined),
            title: Text(source['title']),
            trailing: const Icon(Icons.chevron_right),
            onTap: _busy ? null : () => _load(source: source),
          ),
      ],
    );
  }

  (String, int?)? _target(_Json row) {
    final incident = row['incident_id'];
    if (incident is int) return ('/finance/incident', incident);
    return switch (row['source']) {
      'payment' || 'reconciliation' => ('/finance/document', row['id'] as int),
      'purchase' => ('/finance/purchase', row['id'] as int),
      'purchase_file' => ('/finance/purchase', row['order_id'] as int),
      'personnel' => ('/finance/employee', row['employee_id'] as int),
      'personnel_file' => ('/finance/payroll', null),
      'annual' || 'bundle' => ('/finance/annual', null),
      'activity' => ('/finance/activity', null),
      'building' => ('/finance/building-year', null),
      _ => null,
    };
  }

  Future<void> _openSource((String, int?) target) async {
    await Navigator.pushNamed(context, target.$1, arguments: target.$2);
    if (mounted) await _load(source: _source);
  }

  Widget _document(_Json row) {
    final target = _target(row);
    final files = _rows(row['originals']);
    final missing = (row['missing'] as List).join(', ');
    final recordLink =
        scope.can('advance.records') &&
        (row['incident_id'] != null || row['house_id'] != null);
    Widget button(String title, String fmt, {_Json? file}) => OutlinedButton(
      onPressed: _busy ? null : () => _save(fmt, item: row, file: file),
      child: Text(title),
    );
    return Card(
      key: ValueKey((row['source'], row['id'])),
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(row['title'], style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              [
                'ID ${row['id']}',
                if (row['number'] != '') '№ ${row['number']}',
                _day(row['date']),
                if (row['status'] != '') row['status'],
              ].join(' · '),
            ),
            Text(
              'Версия ${row['version']} · Шаблон ${row['template']}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (missing.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Заполните в исходном разделе — $missing'),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                button('Word', 'docx'),
                button('PDF', 'pdf'),
                if (row['source'] == 'annual') button('Форма XLSX', 'native'),
                if (_export) button('Комплект ZIP', 'zip'),
              ],
            ),
            if (files.isNotEmpty) ...[
              const Divider(),
              for (final file in files)
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    button(
                      [
                        'Оригинал',
                        if (files.length > 1) '№ ${file['page']}',
                        file['ext'].toString().toUpperCase(),
                      ].join(' · '),
                      'original',
                      file: file,
                    ),
                    if (file['ocr'] == true)
                      button('Распознать в Word', 'ocr', file: file),
                  ],
                ),
              if (files.any((f) => f['ocr'] == true))
                const Text(
                  'Сверьте распознанный текст с оригиналом. Подписи и печати не переносятся.',
                ),
            ],
            if (target != null)
              TextButton(
                onPressed: _busy ? null : () => _openSource(target),
                child: const Text('Открыть источник'),
              ),
            if (recordLink)
              TextButton(
                onPressed: _busy ? null : () => _records(row),
                child: const Text('Акты и письма по этому источнику'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _register() {
    final range = _period;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.arrow_back),
            label: const Text('Все разделы'),
            onPressed: _busy ? null : () => _load(),
          ),
        ),
        Text(_source!['title'], style: Theme.of(context).textTheme.titleLarge),
        if (_source!['linked'] == true && scope.purchase != null)
          const Text('Доступные файлы входят в комплект заявки.'),
        const SizedBox(height: 8),
        TextField(
          controller: _id,
          enabled: !_busy,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10),
          ],
          keyboardType: TextInputType.number,
          onSubmitted: (_) => _find(),
          decoration: InputDecoration(
            labelText: 'ID записи Pulse',
            suffixIcon: IconButton(
              tooltip: 'Найти запись',
              icon: const Icon(Icons.search),
              onPressed: _busy ? null : _find,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton(
              onPressed: _busy ? null : _dates,
              child: Text(
                range == null
                    ? 'Выбрать период'
                    : '${_day(_iso(range.start))} – ${_day(_iso(range.end))}',
              ),
            ),
            if (_export)
              FilledButton.tonal(
                onPressed: _busy ? null : () => _save('xlsx'),
                child: const Text('Реестр Excel'),
              ),
            if (range != null || _selectedId != null)
              TextButton(
                onPressed: _busy
                    ? null
                    : () {
                        _id.clear();
                        _period = null;
                        _find();
                      },
                child: const Text('Сбросить отбор'),
              ),
          ],
        ),
        if (!_loading && _error == null && _items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text('Документов не найдено.'),
          ),
        for (final item in _items) _document(item),
        if (_before != null)
          TextButton(
            onPressed: _busy ? null : () => _load(source: _source, next: true),
            child: const Text('Показать ещё'),
          ),
      ],
    );
  }

  void _find() {
    _selectedId = int.tryParse(_id.text);
    _load(source: _source);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _load(source: _source),
                  child: const Text('Обновить список'),
                ),
              ],
            ),
          ),
        if (_source == null) _sourcesList() else _register(),
      ],
    );
  }
}
