import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/permission_service.dart';
import '../../utils/web_download.dart';
import '../finance_api.dart';
import '../finance_sync.dart';

part 'drafts.dart';

typedef _Row = Map<String, dynamic>;

const _base = '/building-year';

class BuildingYearScreen extends ConsumerWidget {
  const BuildingYearScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(permissionStateProvider);
    if (!rights.hasPermission('finance.read')) {
      return Scaffold(
        appBar: AppBar(title: const Text('Годовой отчёт по дому')),
        body: const Center(child: Text('Нет доступа к финансовым отчётам.')),
      );
    }
    final api = ref.watch(financeApiProvider);
    final sync = financeSyncFor(api);
    if (sync == null) return _Page(api, key: ObjectKey(api));
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) => sync.denied
          ? Scaffold(
              appBar: AppBar(title: const Text('Годовой отчёт по дому')),
              body: ListView(children: [FinanceSyncBar(api: api)]),
            )
          : _Page(api, key: ObjectKey(api)),
    );
  }
}

class _Page extends ConsumerStatefulWidget {
  const _Page(this.api, {super.key});
  final FinanceApi api;

  @override
  ConsumerState<_Page> createState() => _PageState();
}

class _PageState extends ConsumerState<_Page>
    with FinanceLiveState<_Page>, WidgetsBindingObserver {
  bool _queued = false, _refreshing = false, _conflict = false;
  int _request = 0, _revision = 0;
  bool _draftSaved = false, _readFailed = false;
  String? _draftError;
  String _baseline = '';
  _Row? _draft;
  Timer? _timer;
  _DraftStore? get _store => _DraftStore.forApi(widget.api);
  String get _draftKey => 'ui/activity/building-year/$_house/$_year';
  bool get _offline => financeIsOffline(widget.api);
  bool get _staleDraft =>
      _draft != null &&
      (_draft!['version'] != _version ||
          (_draft!['base'] != null && _draft!['base'] != _baseline) ||
          _archived ||
          _old);

  List<_Row> _houses = [];
  int? _house;
  int _lastYear = 2025, _year = 2025, _epoch = 0;
  _Row? _report;
  String? _error;
  bool _busy = false, _dirty = false;

  String get _path => '$_base/$_house/$_year';
  _Row get _form => _report!['form'];
  _Row get _checks => _report!['checks'];
  int get _version => _report?['version'] ?? 0;
  List<_Row> get _versions =>
      (_report?['versions'] as List? ?? []).cast<_Row>();
  bool get _old =>
      _versions.isNotEmpty && _versions.first['version'] != _version;
  List<int> get _archiveYears {
    for (final house in _houses) {
      if (house['id'] == _house && house['archived'] == true) {
        return (house['years'] as List).cast<int>();
      }
    }
    return const [];
  }

  bool get _archived =>
      _report?['archived'] == true || _archiveYears.isNotEmpty;
  bool get _edit =>
      !_old &&
      !_archived &&
      !_readFailed &&
      _draft == null &&
      _allowed('finance.manage');

  bool _allowed([String? key]) {
    if (!mounted ||
        !identical(ref.read(financeApiProvider), widget.api) ||
        financeSyncFor(widget.api)?.denied == true) {
      return false;
    }
    final rights = ref.read(permissionStateProvider);
    return rights.hasPermission('finance.read') &&
        (key == null || rights.hasPermission(key));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load(houses: true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive && _timer?.isActive == true) {
      unawaited(_storeDraft());
    }
  }

  void _finish() {
    if (!mounted) return;
    setState(() => _busy = false);
    _resume();
  }

  void _resume() {
    if (_queued &&
        !_busy &&
        !_refreshing &&
        _allowed() &&
        ModalRoute.isCurrentOf(context) == true) {
      _queued = false;
      unawaited(_live());
    }
  }

  void _validate(_Row data) {
    if (data['house_id'] != _house ||
        data['year'] != _year ||
        data['version'] is! int ||
        data['form'] is! _Row) {
      throw const FormatException();
    }
  }

  void _apply(_Row data) {
    _validate(data);
    final base = _fingerprint(data['form']);
    if (!_dirty && _report != null && _baseline == base) {
      // Сохраняем идентичность полей, фокус и выделение при фоновой проверке.
      data = {...data, 'form': _form};
    } else {
      _epoch++;
      data = {...data, 'form': _copy(data['form'])};
    }
    _baseline = base;
    _report = data;
    _dirty = _conflict = false;
  }

  Future<_Row> _getReport(int? version) async =>
      await widget.api.get(
            _path,
            query: version == null ? null : {'version': version},
          )
          as _Row;

  Future<void> _load({bool houses = false, int? version}) async {
    if (_busy || !_allowed()) return;
    _request++;
    _timer?.cancel();
    _revision++;
    setState(() {
      _busy = true;
      _error = _draftError = null;
      _report = _draft = null;
      _dirty = _conflict = _readFailed = _draftSaved = false;
    });
    try {
      if (houses) {
        final data = await widget.api.get('$_base/houses') as _Row;
        if (!_allowed()) return;
        _houses = (data['houses'] as List).cast<_Row>();
        _lastYear = data['year'];
        _year = _lastYear > 2025 ? _lastYear - 1 : 2025;
        _house = _houses.length == 1 ? _houses.first['id'] : null;
      }
      if (_house == null) return;
      final years = _archiveYears;
      if (years.isNotEmpty && !years.contains(_year)) {
        _year = years.first;
      }
      final data = await _getReport(version);
      if (!_allowed()) return;
      _apply(data);
      await _readDraft();
    } catch (e) {
      if (_allowed()) _error = financeError(e);
    } finally {
      _finish();
    }
  }

  bool _changedOnServer(_Row data) =>
      data['version'] != _version ||
      data['archived'] == true ||
      _fingerprint(data['form']) != _baseline;

  Future<void> _live() async {
    if (!_allowed()) return;
    if (_busy || _refreshing || ModalRoute.isCurrentOf(context) != true) {
      _queued = true;
      return;
    }
    final token = _request;
    bool current() => _allowed() && token == _request && !_busy;
    _refreshing = true;
    try {
      final index = await widget.api.get('$_base/houses') as _Row;
      if (!mounted || !current()) return;
      if (ModalRoute.isCurrentOf(context) != true) {
        _queued = true;
        return;
      }
      final options = (index['houses'] as List).cast<_Row>();
      final selected = options.where((h) => h['id'] == _house).firstOrNull;
      if (selected == null ||
          (selected['archived'] == true &&
              !(selected['years'] as List).contains(_year))) {
        if (_dirty || _draft != null) {
          setState(() => _conflict = true);
        } else {
          setState(() {
            _lastYear = index['year'];
            if (_houses.isEmpty && _house == null) {
              _year = _lastYear > 2025 ? _lastYear - 1 : 2025;
            }
            _houses = options;
            _house = options.length == 1 ? options.first['id'] : null;
            _report = null;
            _error = null;
          });
          if (_house != null) await _load();
        }
        return;
      }
      if (_report == null) {
        _houses = options;
        _lastYear = index['year'];
        await _load();
        return;
      }
      final data = await _getReport(_old ? _version : null);
      if (!current()) return;
      _validate(data);
      if (!mounted || ModalRoute.isCurrentOf(context) != true) {
        _queued = true;
        return;
      }
      if (_dirty) {
        final changed = _changedOnServer(data);
        setState(() {
          _conflict |= changed;
          if (!changed) {
            _houses = options;
            _lastYear = index['year'];
            _report = {...data, 'form': _form};
          }
        });
      } else {
        setState(() {
          _houses = options;
          _lastYear = index['year'];
          _apply(data);
          _error = null;
        });
      }
    } catch (e) {
      if (!current()) return;
      final status = e is DioException ? e.response?.statusCode : null;
      setState(() {
        if (status == 401 || status == 403) {
          _timer?.cancel();
          _revision++;
          _report = _draft = null;
          _houses = [];
          _house = null;
          _dirty = false;
        } else if (status == 404 || status == 409) {
          _conflict = true;
        }
        _error = financeError(e);
      });
    } finally {
      _refreshing = false;
      if (mounted) _resume();
    }
  }

  Future<void> _readDraft() async {
    final store = _store;
    if (store == null || _old || _archived || !_allowed('finance.manage')) {
      return;
    }
    try {
      final data = await store.read(_draftKey);
      if (!_allowed('finance.manage') || data == null) return;
      if (data['house_id'] != _house ||
          data['year'] != _year ||
          data['version'] is! int ||
          !_validForm(data['form'])) {
        throw const FormatException();
      }
      _draft = data;
    } catch (_) {
      if (!_allowed('finance.manage')) return;
      _readFailed = true;
      _draftError =
          'Не удалось прочитать черновик. Обновите отчёт перед вводом.';
    }
  }

  void _changed() {
    _revision++;
    _timer?.cancel();
    if (!_dirty || _draftSaved) {
      setState(() {
        _dirty = true;
        _draftSaved = false;
      });
    }
    if (_store != null) {
      _timer = Timer(
        const Duration(milliseconds: 400),
        () => unawaited(_storeDraft()),
      );
    }
  }

  Future<bool> _storeDraft() async {
    _timer?.cancel();
    final store = _store;
    if (store == null || !_dirty || !_allowed('finance.manage')) return false;
    if (_draftSaved) return true;
    final id = _revision;
    try {
      await store.save(_draftKey, {
        'house_id': _house,
        'year': _year,
        'version': _version,
        'base': _baseline,
        'form': _copy(_form),
      });
      if (!_allowed('finance.manage') || id != _revision) return false;
      setState(() {
        _draftSaved = true;
        _draftError = null;
      });
      return true;
    } catch (_) {
      if (_allowed('finance.manage') && id == _revision) {
        setState(
          () => _draftError = 'Не удалось сохранить черновик на устройстве.',
        );
      }
      return false;
    }
  }

  Future<bool> _deleteDraft() async {
    _timer?.cancel();
    _revision++;
    if (!_allowed('finance.manage')) return false;
    try {
      await _store?.remove(_draftKey);
      if (!_allowed('finance.manage')) return false;
      setState(() {
        _draft = null;
        _draftError = null;
        _draftSaved = false;
      });
      return true;
    } catch (_) {
      if (_allowed('finance.manage')) {
        setState(
          () => _draftError = 'Не удалось удалить черновик с устройства.',
        );
      }
      return false;
    }
  }

  void _restore() {
    if (_draft == null ||
        _staleDraft ||
        _busy ||
        _conflict ||
        !_allowed('finance.manage')) {
      return;
    }
    setState(() {
      _report = {..._report!, 'form': _copy(_draft!['form'])};
      _draft = null;
      _dirty = _draftSaved = true;
      _epoch++;
    });
  }

  Future<bool> _discard() async {
    if (!_dirty) return true;
    final canKeep = _store != null;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('В отчёте есть изменения'),
        content: const Text('Версия на сервере ещё не сохранена.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Продолжить ввод'),
          ),
          if (canKeep)
            TextButton(
              onPressed: () => Navigator.pop(context, 'keep'),
              child: const Text('Оставить черновик'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'discard'),
            child: const Text('Сбросить'),
          ),
        ],
      ),
    );
    if (!_allowed('finance.manage') || result == null) return false;
    setState(() => _busy = true);
    try {
      final ok = result == 'keep' ? await _storeDraft() : await _deleteDraft();
      return ok && _allowed('finance.manage');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    if (_busy || !_edit || _offline || _conflict) return;
    _queued |= _refreshing;
    _request++;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_store != null) {
        if (_dirty) await _storeDraft();
        if (!_edit || _offline || _conflict) return;
        // Возвращение сети не означает, что сохранённая копия ещё актуальна.
        // Для версии 0 могли поменяться реквизиты без новой записи в истории.
        final current = await _getReport(null);
        if (!_edit || _offline) return;
        _validate(current);
        if (_changedOnServer(current)) {
          _conflict = true;
          return;
        }
      }
      if (!_edit || _offline || _conflict) return;
      final result =
          await widget.api.put(_path, {
                'version': _version,
                'form': _copy(_form),
              })
              as _Row;
      if (!_edit) return;
      if (_offline ||
          result['version'] is! int ||
          result['version'] <= 0 ||
          result['version'] < _version) {
        _error =
            'Нет подтверждения сервера. Проверьте версию после подключения.';
        return;
      }
      _apply(result);
      final cleared = await _deleteDraft();
      if (!_allowed('finance.manage')) return;
      _notify(
        cleared
            ? 'Версия № $_version сохранена. Проверьте разделы перед выгрузкой.'
            : 'Версия № $_version сохранена. Не удалось удалить локальный черновик.',
      );
    } catch (e) {
      if (!_allowed()) return;
      _error = financeError(e);
      if (e is DioException && e.response?.statusCode == 409) {
        _conflict = true;
      }
      if (e is DioException && e.response?.statusCode == 422) {
        final body = e.response?.data;
        final details = body is Map ? body['detail'] : null;
        if (details is List && details.isNotEmpty && details.first is Map) {
          final loc = details.first['loc'];
          if (loc is List && loc.isNotEmpty) {
            _error =
                'Проверьте поле «${_labels[loc.last] ?? 'данные отчёта'}». '
                'Суммы вводятся в рублях с точностью до копейки.';
          }
        }
      }
      _notify(_error!);
    } finally {
      _finish();
    }
  }

  Future<void> _export() async {
    if (_busy ||
        _offline ||
        _draft != null ||
        _dirty ||
        _conflict ||
        _version == 0 ||
        !_allowed('finance.export')) {
      return;
    }
    _queued |= _refreshing;
    _request++;
    setState(() => _busy = true);
    var saving = false;
    try {
      final bytes = await widget.api.bytes(
        '$_path/export.pdf',
        query: {'version': _version},
      );
      if (!mounted ||
          _offline ||
          !_allowed('finance.export') ||
          ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      if (String.fromCharCodes(bytes.take(5)) != '%PDF-') {
        throw const FormatException();
      }
      saving = true;
      final name = 'МКД_${_house}_${_year}_v$_version.pdf';
      if (kIsWeb) {
        await triggerWebDownload(bytes, name, mimeType: 'application/pdf');
      } else {
        final file = await FilePicker.saveFile(
          dialogTitle: 'Сохранить отчёт',
          fileName: name,
          type: FileType.custom,
          allowedExtensions: ['pdf'],
          bytes: bytes,
        );
        if (file == null) return;
      }
      if (_allowed('finance.export') && !_offline) {
        _notify(kIsWeb ? 'PDF передан браузеру.' : 'PDF сохранён.');
      }
    } catch (e) {
      if (_allowed()) {
        _notify(saving ? 'Не удалось сохранить файл.' : financeError(e));
      }
    } finally {
      _finish();
    }
  }

  Widget _selector(
    String label,
    int? value,
    Map<int, String> options,
    void Function(int) select,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<int>(
        key: ValueKey('$label-$value-$_epoch'),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final e in options.entries)
            DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: _busy
            ? null
            : (next) async {
                if (next != null && next != value) {
                  if (await _discard()) {
                    if (_allowed()) select(next);
                  } else if (mounted) {
                    setState(() => _epoch++);
                  }
                }
              },
      ),
    );
  }

  Widget _field(String key, {_Row? row, String? hint}) {
    final target = row ?? _form;
    return Padding(
      key: ValueKey('$key-$_epoch-${identityHashCode(target)}'),
      padding: const EdgeInsets.only(top: 10),
      child: TextFormField(
        initialValue: target[key] ?? '',
        readOnly: !_edit || _busy,
        minLines: 1,
        maxLines: 4,
        decoration: InputDecoration(
          label: Text(_labels[key]!, maxLines: 2),
          helperText: hint,
          helperMaxLines: 4,
          border: const OutlineInputBorder(),
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
        onChanged: (value) {
          target[key] = value;
          _changed();
        },
      ),
    );
  }

  final _expanded = <String>{};

  Widget _section(String title, List<Widget> children) {
    final id = '$_path-$title';
    return Card(
      child: ExpansionTile(
        key: ValueKey(id),
        title: Text(title),
        initiallyExpanded: _expanded.contains(id),
        onExpansionChanged: (open) =>
            open ? _expanded.add(id) : _expanded.remove(id),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  void _add(String key, {_Row? origin}) {
    final rows = _form[key] as List;
    if (rows.length >= 300 || _busy || !_edit) return;
    final entry = <String, dynamic>{};
    if (origin != null) {
      entry['name'] = origin['work_code'];
      if (key == 'repairs') {
        entry['cost'] = origin['fact_total_cost'] ?? '';
      } else if (origin['plan_price'] == origin['fact_price']) {
        entry['price'] = origin['plan_price'] ?? '';
      }
    }
    setState(() {
      rows.add(entry);
      _form['no_$key'] = false;
    });
    _changed();
    if (origin != null) {
      _notify('Строка добавлена. Проверьте цену, объём и основание.');
    }
  }

  List<Widget> _rows(String key) {
    final rows = _form[key] as List;
    final repair = key == 'repairs';
    final fields = repair
        ? ['name', 'basis', 'cost', 'volume', 'act']
        : ['name', 'unit', 'price', 'planned', 'done'];
    return [
      if (rows.isEmpty)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Подтверждаю отсутствие работ за год'),
          value: _form['no_$key'] == true,
          onChanged: !_edit || _busy
              ? null
              : (v) {
                  setState(() => _form['no_$key'] = v == true);
                  _changed();
                },
        ),
      for (int i = 0; i < rows.length; i++) ...[
        const Divider(),
        Text(
          'Работа № ${i + 1}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final field in fields) _field(field, row: rows[i]),
        if (!repair && !_dirty)
          Text(
            'По перечню ${_rub(_checks['costs'][i]['planned'])} · Выполнено ${_rub(_checks['costs'][i]['done'])}',
          ),
        if (_edit)
          TextButton(
            onPressed: _busy
                ? null
                : () {
                    setState(() => rows.removeAt(i));
                    _changed();
                  },
            child: const Text('Убрать строку'),
          ),
      ],
      if (_edit)
        OutlinedButton(
          onPressed: _busy || rows.length >= 300 ? null : () => _add(key),
          child: Text(repair ? 'Добавить ремонт' : 'Добавить услугу'),
        ),
    ];
  }

  Widget _records(List<dynamic> records) {
    String describe(_Row r, String prefix) {
      final parts = <String>[];
      for (final k in const ['price', 'volume', 'quantity', 'total_cost']) {
        final value = r['${prefix}_$k'];
        if (value != null && value != '') parts.add('${_labels[k]} $value');
      }
      return parts.isEmpty ? 'нет сведений' : parts.join(' · ');
    }

    return _section('Фиксации работ дома · ${records.length}', [
      const Text(
        'Справочные данные за выбранный год. Выберите раздел и сверьте единицы. Перенос в форму не изменит исходные записи.',
      ),
      for (final row in records) ...[
        const Divider(),
        Text('${row['month']} месяц · ${row['work_code']}'),
        Text('План · ${describe(row, "plan")}'),
        Text('Факт · ${describe(row, "fact")}'),
        if (_edit)
          Wrap(
            children: [
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _add('maintenance', origin: row),
                child: const Text('В содержание'),
              ),
              TextButton(
                onPressed: _busy ? null : () => _add('repairs', origin: row),
                child: const Text('В ремонт'),
              ),
            ],
          ),
      ],
    ]);
  }

  String _rub(dynamic amount) =>
      amount == null ? '—' : '${amount.toString().replaceAll('.', ',')} ₽';

  List<Widget> _sections() {
    final missing = _checks['missing'] as List;
    final warnings = _checks['warnings'] as List;
    final records = _report!['work_records'] as List;
    return [
      if (_archived)
        const Text(
          'Дом в архиве. Сохранённые версии доступны только для просмотра и выгрузки.',
        )
      else if (_old)
        const Text('Открыта архивная версия. Изменить можно только последнюю.'),
      if (_dirty)
        const Text(
          'Есть несохранённые изменения. После сохранения пересчитаем суммы и проверим поля.',
        )
      else if (missing.isNotEmpty || warnings.isNotEmpty)
        _section(
          'Проверка · пустых полей ${missing.length} · замечаний ${warnings.length}',
          [
            for (final entry in [...warnings, ...missing]) Text('• $entry'),
          ],
        )
      else
        const Text(
          'Обязательные поля заполнены. Сверьте сведения с первичными документами.',
        ),
      const SizedBox(height: 8),
      const Text(
        'Без подписи и отправки в ГИС ЖКХ. Неполные сведения отмечаются в PDF. Если сумма равна нулю, введите 0.',
      ),
      if (records.isNotEmpty && !_old && !_archived) _records(records),
      _section('Дом и управляющая организация', [
        const Text(
          'Проверьте реквизиты и адрес по документам за выбранный год.',
        ),
        for (final k in [
          'address',
          'manager',
          'reception',
          'ogrn',
          'inn',
          'contact',
          'position',
          'phone',
          'email',
        ])
          _field(k),
        _field(
          'area',
          hint:
              'Только жилые и нежилые помещения собственников без общего имущества.',
        ),
        _field('published_on', hint: 'ДД.ММ.ГГГГ'),
      ]),
      _section('1. Содержание общего имущества', [
        const Text(
          'Цена за единицу до четырёх знаков после запятой. Количество до трёх.',
        ),
        ..._rows('maintenance'),
        if (!_dirty)
          Text(
            'План ${_rub(_checks['maintenance']['planned'])} · Факт ${_rub(_checks['maintenance']['done'])}',
          ),
      ]),
      _section('2. Текущий ремонт', [
        _field('repair_opening', hint: 'Перерасход укажите со знаком минус.'),
        _field('repair_due'),
        ..._rows('repairs'),
        if (!_dirty)
          Text(
            'Работы ${_rub(_checks['repair'])} · Расчётное сальдо ${_rub(_checks['estimated_repair_closing'])}',
          ),
        _field('repair_closing'),
      ]),
      _section('3. Управление домом', [_field('management')]),
      _section('4. Работа с должниками', [
        _field('claims'),
        _field('lawsuits'),
        _field(
          'recovered',
          hint:
              'По делам отчётного года, включая принудительные поступления после его окончания.',
        ),
      ]),
      _section('5. Начисления и поступления', [
        const Text(
          'Только содержание, управление, текущий ремонт и дополнительные услуги по решениям собраний.',
        ),
        for (final group in ['owners', 'tenants']) ...[
          const SizedBox(height: 12),
          Text(
            group == 'owners' ? 'Собственники' : 'Наниматели',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final k in _totals) _field(k, row: _form[group]),
        ],
        if (!_dirty) ...[
          const Divider(),
          const Text('Итого за год'),
          for (final k in _totals)
            Text('${_labels[k]}   ${_rub(_checks['payments'][k])}'),
        ],
      ]),
    ];
  }

  Widget _draftStatus() {
    final draft = _draft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_conflict || _staleDraft)
          const Text(
            'На сервере новая версия или изменились исходные данные. '
            'Сверьте изменения перед продолжением. Черновик не заменит новую версию.',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        if (_draftError != null)
          Text(
            _draftError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (draft != null && _allowed('finance.manage'))
          Card.outlined(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'На устройстве есть черновик к версии № ${draft['version']}.',
                  ),
                  ExpansionTile(
                    title: const Text('Посмотреть черновик'),
                    children: [SelectableText(_draftText(draft['form']))],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (!_staleDraft && !_conflict)
                        FilledButton(
                          onPressed: _busy ? null : _restore,
                          child: const Text('Восстановить'),
                        ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () async {
                                setState(() => _busy = true);
                                try {
                                  await _deleteDraft();
                                } finally {
                                  _finish();
                                }
                              },
                        child: const Text('Удалить черновик'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (_dirty && _store != null) ...[
          if (_draftSaved)
            const Text(
              'Черновик сохранён на устройстве. На сервер не отправлен.',
            )
          else if (_draftError != null)
            TextButton(
              onPressed: _busy ? null : _storeDraft,
              child: const Text('Повторить сохранение черновика'),
            )
          else
            const Text('Сохраняем черновик на устройстве…'),
        ],
        if (_offline)
          const Text(
            'Сохранить версию на сервере и скачать PDF можно после подключения.',
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, _live);
    final current = ModalRoute.isCurrentOf(context) == true;
    if (current && _queued && !_busy && !_refreshing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _resume();
      });
    }
    final rights = ref.watch(permissionStateProvider);
    final frozen =
        _busy ||
        _dirty ||
        _draft != null ||
        _offline ||
        _conflict ||
        _version == 0;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (popped, _) async {
        if (popped || _busy) return;
        if (await _discard() && mounted && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Годовой отчёт по дому'),
          actions: [
            IconButton(
              tooltip: 'Обновить',
              onPressed: _busy
                  ? null
                  : () async {
                      if (await _discard() && _allowed()) {
                        _load(
                          houses: _house == null,
                          version: _old ? _version : null,
                        );
                      }
                    },
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        bottomNavigationBar: _report == null
            ? null
            : SafeArea(
                minimum: const EdgeInsets.all(8),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  children: [
                    if (!_old &&
                        !_archived &&
                        rights.hasPermission('finance.manage'))
                      FilledButton(
                        onPressed:
                            !_edit ||
                                _busy ||
                                _offline ||
                                _conflict ||
                                (!_dirty && _version != 0)
                            ? null
                            : _save,
                        child: const Text('Сохранить версию'),
                      ),
                    if (rights.hasPermission('finance.export'))
                      OutlinedButton.icon(
                        onPressed: frozen ? null : _export,
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Скачать PDF'),
                      ),
                  ],
                ),
              ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FinanceSyncBar(api: widget.api),
                const Text('Отчёт о деятельности по управлению МКД'),
                const Text('Приказ Минстроя России № 728/пр · Приложение № 2'),
                const SizedBox(height: 14),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (_houses.isEmpty && !_busy && _error == null)
                  const Text('В организации нет доступных домов.'),
                if (_houses.isNotEmpty) ...[
                  _selector(
                    'Дом',
                    _house,
                    {
                      for (final h in _houses)
                        h['id']: h['archived'] == true
                            ? 'Архив · ${h['name']}'
                            : h['name'],
                    },
                    (id) {
                      _house = id;
                      _load();
                    },
                  ),
                  _selector(
                    'Отчётный год',
                    _year,
                    _archiveYears.isEmpty
                        ? {for (int y = _lastYear; y >= 2025; y--) y: '$y'}
                        : {for (final y in _archiveYears) y: '$y'},
                    (year) {
                      _year = year;
                      _load();
                    },
                  ),
                ],
                if (_year == _lastYear && _house != null)
                  const Text('Год ещё не завершён. Данные предварительные.'),
                if (_house != null &&
                    !_archived &&
                    _houses.any(
                      (h) => h['id'] == _house && h['verified_kind'] != true,
                    ))
                  const Text(
                    'В карточке нет типа дома. Убедитесь, что выбран многоквартирный дом.',
                  ),
                if (_versions.isNotEmpty)
                  _selector('История версий', _version, {
                    for (final v in _versions)
                      v['version']:
                          '№ ${v['version']} · ${v['created_at'].toString().split('T').first} · сотрудник № ${v['actor_id']}',
                  }, (v) => _load(version: v)),
                if (_report != null) ...[_draftStatus(), ..._sections()],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _totals = ['opening', 'charged', 'received', 'closing'];
const _labels = {
  'manager': 'Полное наименование',
  'address': 'Адрес дома',
  'reception': 'Адрес приёма населения',
  'ogrn': 'ОГРН',
  'inn': 'ИНН',
  'contact': 'ФИО уполномоченного лица',
  'position': 'Должность',
  'phone': 'Телефон',
  'email': 'Электронная почта при наличии',
  'area': 'Площадь помещений, м²',
  'published_on': 'Дата размещения',
  'name': 'Наименование работы или услуги',
  'unit': 'Единица измерения',
  'planned': 'Количество по перечню',
  'done': 'Выполнено, единиц',
  'price': 'Цена за единицу, руб.',
  'repair_opening': 'Сальдо на 1 января, руб.',
  'repair_due': 'Плата за ремонт к внесению, руб.',
  'repair_closing': 'Сальдо на 31 декабря, руб.',
  'cost': 'Стоимость, руб.',
  'basis': 'Основание ремонта',
  'volume': 'Объём с единицами измерения',
  'act': 'Подписанный акт при наличии, номер или ссылка',
  'claims': 'Направлено претензий',
  'lawsuits': 'Иски и заявления на судебный приказ',
  'recovered': 'Взыскано принудительно, руб.',
  'management': 'Стоимость управления за год, руб.',
  'opening': 'Долг на начало года, руб.',
  'charged': 'Начислено, руб.',
  'received': 'Поступило, руб.',
  'closing': 'Долг на 1 января следующего года, руб.',
  'quantity': 'Количество',
  'total_cost': 'Итого, руб.',
};
