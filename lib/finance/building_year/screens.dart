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
import '../finance_guide.dart';
import '../finance_sync.dart';

part 'drafts.dart';
part 'guidance.dart';
part 'house_search.dart';

typedef _Row = Map<String, dynamic>;

const _base = '/building-year';

class BuildingYearScreen extends ConsumerWidget {
  const BuildingYearScreen({super.key, this.initialYear});
  final int? initialYear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(permissionStateProvider);
    if (!rights.hasPermission('finance.read')) {
      return Scaffold(
        appBar: AppBar(title: const Text('Годовой отчёт по дому')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            Text('Нет доступа к финансовым отчётам.'),
            SizedBox(height: 12),
            _Notice(
              'Попросите администратора проверить право «Журнал и остатки» в выбранной организации.',
              icon: Icons.lock_outline_rounded,
            ),
          ],
        ),
      );
    }
    final api = ref.watch(financeApiProvider);
    final sync = financeSyncFor(api);
    if (sync == null) {
      return _Page(api, initialYear, key: ValueKey((api, initialYear)));
    }
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) => sync.denied
          ? Scaffold(
              appBar: AppBar(title: const Text('Годовой отчёт по дому')),
              body: ListView(children: [FinanceSyncBar(api: api)]),
            )
          : _Page(api, initialYear, key: ValueKey((api, initialYear))),
    );
  }
}

class _Page extends ConsumerStatefulWidget {
  const _Page(this.api, this.initialYear, {super.key});
  final int? initialYear;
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
  final _chapters = {for (final part in _Chapter.values) part: GlobalKey()};
  final _invalidField = GlobalKey();
  _Issue? _issue;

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
    _issue = null;
    _dirty = _conflict = false;
  }

  String? _reportKey;

  Future<_Row> _getReport(int? version) async {
    final path = _path;
    final query = version == null ? null : {'version': version};
    final result = await widget.api.get(path, query: query) as _Row;
    if (_allowed() && path == _path) {
      _reportKey = financeReadKey(path, query: query);
    }
    return result;
  }

  Future<void> _load({bool houses = false, int? version}) async {
    if (_busy || !_allowed()) return;
    _request++;
    _timer?.cancel();
    _revision++;
    setState(() {
      _busy = true;
      _issue = null;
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
        _year = widget.initialYear ?? (_lastYear > 2025 ? _lastYear - 1 : 2025);
        if (_year > _lastYear) {
          _error =
              'Для выбранной организации доступны отчёты до $_lastYear года.';
          return;
        }
        _house = _houses.length == 1 ? _houses.first['id'] : null;
      }
      if (_house == null) return;
      final years = _archiveYears;
      if (years.isNotEmpty && !years.contains(_year)) {
        if (widget.initialYear == _year) {
          _error =
              'В архиве дома нет отчёта за $_year год. Выберите другой год.';
          return;
        }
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
        scrollable: true,
        title: const Text('В отчёте есть изменения'),
        content: Text(
          canKeep
              ? 'Изменения видны только на этом устройстве. Оставьте черновик, чтобы вернуться к нему позже. При сбросе введённые данные исчезнут.'
              : 'Изменения ещё не сохранены. При сбросе введённые данные исчезнут.',
        ),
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
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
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

  void _jump(_Chapter chapter, {bool invalid = false}) {
    final title = _chapters[chapter]!.currentContext;
    if (title == null || !_allowed()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    ExpansibleController.of(title).expand();
    // An open section may already be laid out. Explicitly schedule a frame
    // after returning from the menu, even if the controller did not change.
    WidgetsBinding.instance.scheduleFrame();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_allowed() || ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      final anchor =
          (invalid ? _invalidField.currentContext : null) ??
          _chapters[chapter]!.currentContext;
      if (anchor == null) return;
      Scrollable.ensureVisible(
        anchor,
        alignment: invalid ? .55 : .05,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 260),
      );
    });
  }

  Future<void> _save() async {
    if (_busy || !_edit || _offline || _conflict) return;
    _queued |= _refreshing;
    _request++;
    setState(() {
      _busy = true;
      _error = null;
      _issue = null;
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
          final issue = loc is List ? _issueFor(_form, loc) : null;
          if (issue != null) {
            _issue = issue;
            _error = 'Проверьте поле «${_labels[issue.field]}».';
            // First apply the error to the form. Reveal the affected section
            // at full height before calculating the field's scroll offset.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _issue == issue) {
                _jump(issue.chapter, invalid: true);
              }
            });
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
        initialValue: options.containsKey(value) ? value : null,
        isExpanded: true,
        isDense: false,
        itemHeight: null,
        borderRadius: BorderRadius.circular(16),
        decoration: InputDecoration(
          labelText: label,
          hintText: value == null ? 'Выберите адрес' : null,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
        selectedItemBuilder: (_) => [
          for (final option in options.entries)
            if (option.key == value)
              Text(option.value)
            else
              const SizedBox.shrink(),
        ],
        items: [
          for (final e in options.entries)
            DropdownMenuItem(
              value: e.key,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(e.value),
              ),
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
    final invalid = _issue?.field == key && identical(_issue?.target, target);
    final keyboard = _keyboard(key);
    final editable = _edit && !_busy;
    return Padding(
      key: ValueKey('$key-$_epoch-${identityHashCode(target)}'),
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Text(
              _labels[key]!,
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          const SizedBox(height: 5),
          Semantics(
            label: _labels[key],
            child: TextFormField(
              initialValue: target[key] ?? '',
              readOnly: !editable,
              minLines: 1,
              maxLines: keyboard == TextInputType.text || !editable ? 4 : 1,
              keyboardType: keyboard,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: editable ? null : 'Нет сведений',
                helperText: editable ? hint : null,
                helperMaxLines: 10,
                error: invalid
                    ? Text(
                        _correction(key),
                        key: _invalidField,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onChanged: (value) {
                if (!_edit || _busy) return;
                target[key] = value;
                if (invalid) {
                  setState(() {
                    _issue = null;
                    _error = null;
                  });
                }
                _changed();
              },
            ),
          ),
        ],
      ),
    );
  }

  final _expanded = <String>{};

  Widget _section(
    String title,
    List<Widget> children, {
    _Chapter? chapter,
    IconData? icon,
  }) {
    final id = '$_path-$title';
    final theme = Theme.of(context);
    final mark = chapter?.icon ?? icon;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: ValueKey(id),
        expansionAnimationStyle: chapter != null && _issue?.chapter == chapter
            ? AnimationStyle.noAnimation
            : null,
        shape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        title: Row(
          children: [
            if (mark != null &&
                MediaQuery.textScalerOf(context).scale(16) <= 23) ...[
              Icon(mark, color: theme.colorScheme.primary, size: 21),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                title,
                key: _chapters[chapter],
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        initiallyExpanded: _expanded.contains(id),
        onExpansionChanged: (open) =>
            open ? _expanded.add(id) : _expanded.remove(id),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _chapter(_Chapter chapter, List<Widget> children) =>
      _section(chapter.title, children, chapter: chapter);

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
      _notify(
        key == 'repairs'
            ? 'Работа добавлена в раздел 2. Проверьте стоимость и внесите основание.'
            : 'Услуга добавлена в раздел 1. Проверьте цену и укажите количество.',
      );
    }
  }

  Future<void> _removeWork(String key, _Row entry) async {
    if (_busy || !_edit) return;
    final form = _form;
    if (entry.values.any((v) => v is String && v.trim().isNotEmpty)) {
      final remove = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Убрать работу из отчёта?'),
          content: const Text(
            'Строка исчезнет из текущей формы. Исходная запись о работе и сохранённые версии останутся.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Оставить'),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Убрать'),
            ),
          ],
        ),
      );
      if (remove != true ||
          !_allowed('finance.manage') ||
          _busy ||
          _report == null ||
          !identical(form, _form) ||
          !_edit) {
        return;
      }
    }
    setState(() {
      (form[key] as List).remove(entry);
      if (identical(_issue?.target, entry)) {
        _issue = null;
        _error = null;
      }
    });
    _changed();
  }

  List<Widget> _rows(String key) {
    final rows = _form[key] as List;
    final repair = key == 'repairs';
    final fields = repair
        ? ['name', 'basis', 'cost', 'volume', 'act']
        : ['name', 'unit', 'price', 'planned', 'done'];
    return [
      if (rows.isEmpty && _edit)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Подтверждаю отсутствие работ за год'),
          subtitle: Text(
            repair
                ? 'Отметьте, если текущего ремонта не было.'
                : 'Отметьте, если услуг по содержанию не было.',
          ),
          value: _form['no_$key'] == true,
          onChanged: !_edit || _busy
              ? null
              : (v) {
                  setState(() => _form['no_$key'] = v == true);
                  _changed();
                },
        )
      else if (rows.isEmpty)
        Text(
          _form['no_$key'] == true
              ? 'За год работ не было.'
              : 'Сведения о работах пока не внесены.',
        ),
      for (int i = 0; i < rows.length; i++) ...[
        const Divider(),
        Text(
          'Работа № ${i + 1}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final field in fields)
          _field(
            field,
            row: rows[i],
            hint: switch (field) {
              'unit' => 'Например, м² или шт.',
              'basis' => 'Укажите документ, по которому назначили ремонт.',
              'volume' => 'Например, 12 м² кровли.',
              _ => null,
            },
          ),
        if (!repair && !_dirty)
          Text(
            'По перечню ${_rub(_checks['costs'][i]['planned'])} · Выполнено ${_rub(_checks['costs'][i]['done'])}',
          ),
        if (_edit)
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: _busy ? null : () => _removeWork(key, rows[i]),
            child: const Text('Убрать строку'),
          ),
      ],
      if (_edit && rows.length >= 300)
        const _Notice(
          'В этом разделе уже 300 работ. Для новой строки освободите место.',
        ),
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
      Text(
        _edit
            ? 'Добавьте работу в один раздел. Сверьте единицы и заполните пропуски в форме. Исходная запись сохранится.'
            : 'Сравните план с тем, что сделали за каждый месяц.',
      ),
      for (final row in records) ...[
        const Divider(),
        Text(
          'Месяц ${row['month']} · ${row['work_code']}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text('План · ${describe(row, "plan")}'),
        Text('Факт · ${describe(row, "fact")}'),
        if (_edit)
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: _busy || (_form['maintenance'] as List).length >= 300
                    ? null
                    : () => _add('maintenance', origin: row),
                child: const Text('В содержание'),
              ),
              OutlinedButton(
                onPressed: _busy || (_form['repairs'] as List).length >= 300
                    ? null
                    : () => _add('repairs', origin: row),
                child: const Text('В ремонт'),
              ),
            ],
          ),
      ],
    ], icon: Icons.event_note_rounded);
  }

  String _rub(dynamic amount) =>
      amount == null ? '—' : '${amount.toString().replaceAll('.', ',')} ₽';

  Widget _guide(PermissionSnapshot rights) {
    final writing = rights.hasPermission('finance.manage');
    final export = rights.hasPermission('finance.export');
    String title() {
      if (_house == null) return 'Отчёт об управлении домом';
      if (_archived) return 'Дом в архиве · $_year';
      if (_dirty) return 'Изменения в отчёте за $_year год';
      if (_draft != null) return 'Черновик за $_year год';
      if (_version > 0) return 'Версия № $_version · $_year';
      return 'Отчёт за $_year год';
    }

    String hint() {
      if (_house == null) {
        return 'Выберите адрес и год, чтобы открыть форму и историю версий.';
      }
      if (_archived) {
        return 'Здесь можно посмотреть сохранённые версии за доступные годы.';
      }
      if (_old) {
        return 'Открыта архивная версия. Чтобы вернуться к текущей, выберите первую в истории версий.';
      }
      if (_conflict || _staleDraft) {
        return 'Сначала сверьте свои изменения с новой версией.';
      }
      if (_draft != null) {
        return 'Посмотрите сохранённый на устройстве черновик и решите, продолжать ли ввод.';
      }
      if (!writing) {
        return _version == 0
            ? 'Версий пока нет. Создать первую может сотрудник с правом «Настройка касс и счетов».'
            : 'Режим просмотра. Для правки нужно право «Настройка касс и счетов».';
      }
      if (_dirty) {
        return 'После сохранения Pulse пересчитает суммы и покажет, что ещё нужно проверить.';
      }
      return _version == 0
          ? 'Проверьте реквизиты и заполните пять разделов. Сохраните первую версию для сверки.'
          : 'Сверьте суммы с документами. Сохранённые варианты можно открыть в истории версий.';
    }

    return FinanceGuide(
      topic: 'building_year',
      title: title(),
      hint: hint(),
      year: _year,
      houseId: _house,
      houseLabel:
          _houses.where((row) => row['id'] == _house).firstOrNull?['name']
              as String?,
      reportVersion: _version > 0 ? _version : null,
      showAi:
          _houses.isNotEmpty &&
          !_archived &&
          (_house == null || _report != null),
      steps: [
        'Укажите дом и год. История версий относится только к этому адресу и году.',
        'Откройте список разделов вверху справа. Сверьте данные организации, работы и поступления по документам за год.',
        if (writing)
          'Если сумма нулевая, введите 0. Неизвестные значения оставьте пустыми. Если работ не было, отметьте это в нужном разделе.',
        if (writing)
          'Нажмите «Сохранить версию». Пустые поля и расхождения появятся в разделе «Проверка».',
        if (export)
          'Кнопка «Скачать PDF» выгружает выбранную сохранённую версию. В файле видны пропуски и замечания. Подписание и размещение в ГИС ЖКХ выполняются отдельно.'
        else
          'Для сохранения файла нужно право «Выгрузка отчётов». Попросите администратора проверить доступ.',
        if (!_archived)
          _house == null
              ? 'Сейчас Pulse AI покажет сводку по всем действующим домам. Для проверки одного дома сначала выберите его в списке. Адреса и черновики в анализ не входят.'
              : 'Pulse AI проверяет пропуски и замечания только в актуальной сохранённой версии этого дома. Адреса и черновики в анализ не входят.',
      ],
    );
  }

  List<Widget> _sections() {
    final missing = _checks['missing'] as List;
    final warnings = _checks['warnings'] as List;
    final records = _report!['work_records'] as List;
    return [
      if (!_dirty && (missing.isNotEmpty || warnings.isNotEmpty))
        _section(
          'Проверка · пустых полей ${missing.length} · замечаний ${warnings.length}',
          [
            for (final group in [
              (warnings, 'Сверьте по документам'),
              (missing, 'Пропуски в форме'),
            ])
              if (group.$1.isNotEmpty) ...[
                Text(group.$2, style: Theme.of(context).textTheme.titleSmall),
                for (final entry in group.$1) Text('• $entry'),
                const SizedBox(height: 8),
              ],
            const Text(
              'Пропуски и замечания будут видны в PDF. Если сумма равна нулю, введите 0.',
            ),
          ],
          icon: Icons.fact_check_outlined,
        )
      else if (!_dirty)
        const _Notice(
          'Обязательные поля заполнены. Сверьте сведения с первичными документами.',
          icon: Icons.check_circle_outline_rounded,
        ),
      if (records.isNotEmpty && !_old && !_archived) _records(records),
      _chapter(_Chapter.home, [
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
          _field(
            k,
            hint: switch (k) {
              'ogrn' => '13 или 15 цифр без пробелов.',
              'inn' => '10 или 12 цифр без пробелов.',
              _ => null,
            },
          ),
        _field(
          'area',
          hint:
              'Только жилые и нежилые помещения собственников без общего имущества.',
        ),
        _field('published_on', hint: 'День, месяц и год, например 15.03.2026.'),
      ]),
      _chapter(_Chapter.maintenance, [
        const Text(
          'Цена за единицу до четырёх знаков после запятой. Количество до трёх.',
        ),
        ..._rows('maintenance'),
        if (!_dirty)
          Text(
            'План ${_rub(_checks['maintenance']['planned'])} · Факт ${_rub(_checks['maintenance']['done'])}',
          ),
      ]),
      _chapter(_Chapter.repairs, [
        _field('repair_opening', hint: 'Перерасход укажите со знаком минус.'),
        _field(
          'repair_due',
          hint: 'Сколько собственники должны внести за год.',
        ),
        ..._rows('repairs'),
        if (!_dirty)
          Text(
            'Работы ${_rub(_checks['repair'])} · Расчётное сальдо ${_rub(_checks['estimated_repair_closing'])}',
          ),
        _field(
          'repair_closing',
          hint:
              'Укажите остаток по документам. Для сверки Pulse прибавит плату к начальному остатку и вычтет стоимость работ.',
        ),
      ]),
      _chapter(_Chapter.management, [
        _field(
          'management',
          hint:
              'Укажите общую стоимость управления этим домом за $_year год в рублях и копейках.',
        ),
      ]),
      _chapter(_Chapter.claims, [
        const Text(
          'Для претензий и обращений в суд укажите количество за год. Для взысканий введите сумму.',
        ),
        _field('claims'),
        _field('lawsuits'),
        _field(
          'recovered',
          hint:
              'По делам отчётного года, включая принудительные поступления после его окончания.',
        ),
      ]),
      _chapter(_Chapter.payments, [
        const Text(
          'Заполните данные собственников и нанимателей отдельно. Учитывайте содержание, управление, текущий ремонт и дополнительные услуги по решениям собраний.',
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
      Text(
        'Отчёт о деятельности по управлению МКД\nПриказ Минстроя России № 728/пр · Приложение № 2',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ];
  }

  Widget _draftStatus() {
    final draft = _draft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_conflict || _staleDraft)
          const _Notice(
            'На сервере новая версия или изменились исходные данные. '
            'Сверьте изменения перед продолжением. Черновик не заменит новую версию.',
            icon: Icons.sync_problem_rounded,
            error: true,
          ),
        if (_draftError != null)
          Text(
            _draftError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (draft != null && _allowed('finance.manage'))
          Card.outlined(
            margin: const EdgeInsets.only(bottom: 10),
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
                    runSpacing: 8,
                    children: [
                      if (!_staleDraft && !_conflict)
                        FilledButton(
                          onPressed: _busy ? null : _restore,
                          child: const Text('Восстановить'),
                        ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        ),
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
            const _Notice(
              'Черновик сохранён на устройстве. На сервер не отправлен.',
              icon: Icons.phone_iphone_rounded,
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
          const _Notice(
            'Сохранить версию на сервере и скачать PDF можно после подключения.',
            icon: Icons.cloud_off_rounded,
          ),
      ],
    );
  }

  Future<void> _reload() async {
    if (_busy) return;
    if (await _discard() && _allowed()) {
      await _load(houses: _house == null, version: _old ? _version : null);
    }
  }

  Widget? _actions(PermissionSnapshot rights) {
    final save = !_old && !_archived && rights.hasPermission('finance.manage');
    final export = rights.hasPermission('finance.export');
    if (_report == null || (!save && !export)) return null;
    final blocked = _busy || _offline || _conflict || _draft != null;
    final canExport = !blocked && !_dirty && _version != 0;
    final canSave = !blocked && _edit && (_dirty || _version == 0);
    String actionHint({required bool pdf}) {
      if (_busy) return 'Дождитесь ответа сервера';
      if (_offline) return 'Подключитесь к сети и обновите отчёт';
      if (_conflict || _staleDraft) {
        return 'Сверьте изменения с актуальной версией';
      }
      if (_draft != null) return 'Откройте черновик и проверьте свои изменения';
      if (pdf) {
        return canExport
            ? 'Сохранить версию № $_version за $_year год в PDF'
            : 'Для PDF нужна сохранённая версия без новых правок';
      }
      if (_readFailed) return 'Обновите отчёт для повторного чтения черновика';
      return canSave
          ? 'Записать данные за $_year год и проверить поля'
          : 'Все изменения уже сохранены';
    }

    return SafeArea(
      minimum: const EdgeInsets.all(10),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          if (save)
            Tooltip(
              message: actionHint(pdf: false),
              child: FilledButton(
                onPressed: canSave ? _save : null,
                child: const Text(
                  'Сохранить версию',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          if (export)
            Tooltip(
              message: actionHint(pdf: true),
              child: OutlinedButton.icon(
                onPressed: canExport ? _export : null,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Скачать PDF', textAlign: TextAlign.center),
              ),
            ),
        ],
      ),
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
    final actions = _actions(rights);
    final size = MediaQuery.sizeOf(context);
    final short = size.height < 470;
    final compactTitle =
        size.width < 184 + 12 * MediaQuery.textScalerOf(context).scale(17);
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
          title: Text(
            compactTitle ? 'По дому' : 'Годовой отчёт по дому',
            semanticsLabel: 'Годовой отчёт по дому',
          ),
          actions: [
            if (_report != null)
              PopupMenuButton<_Chapter>(
                tooltip: 'Разделы отчёта',
                icon: const Icon(Icons.format_list_bulleted_rounded),
                onSelected: _jump,
                itemBuilder: (_) => [
                  for (final section in _Chapter.values)
                    PopupMenuItem(
                      value: section,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(section.title),
                      ),
                    ),
                ],
              ),
            IconButton(
              tooltip: 'Обновить',
              onPressed: _busy ? null : _reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        bottomNavigationBar: short ? null : actions,
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FinanceSyncBar(
                    api: widget.api,
                    keys: ['$_base/houses', ?_reportKey],
                  ),
                  if (_houses.isNotEmpty && (_report != null || _house == null))
                    _guide(rights),
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: LinearProgressIndicator(
                        semanticsLabel: 'Обновляем отчёт',
                      ),
                    ),
                  if (_error != null) ...[
                    _Notice(
                      _error!,
                      error: true,
                      icon: Icons.error_outline_rounded,
                    ),
                    if (_report == null)
                      OutlinedButton(
                        onPressed: _busy ? null : _reload,
                        child: const Text('Повторить загрузку'),
                      ),
                    const SizedBox(height: 12),
                  ],
                  if (_houses.isEmpty && !_busy && _error == null) ...[
                    const _Notice(
                      'В организации нет доступных домов.',
                      icon: Icons.apartment_rounded,
                    ),
                    Text(
                      'Проверьте выбранную организацию и карточки домов на балансе. Когда появится дом, нажмите «Обновить».',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                  if (_houses.isNotEmpty) ...[
                    if (_houses.length > 16)
                      _HouseSearch(
                        rows: _houses,
                        value: _house,
                        select: _busy
                            ? null
                            : (id) async {
                                if (!_allowed() || !await _discard()) return;
                                if (!_allowed() ||
                                    _busy ||
                                    !_houses.any((row) => row['id'] == id)) {
                                  return;
                                }
                                _house = id;
                                await _load();
                              },
                      )
                    else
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
                    const _Notice(
                      'Год ещё не завершён. Данные предварительные.',
                    ),
                  if (_house != null &&
                      !_archived &&
                      _houses.any(
                        (h) => h['id'] == _house && h['verified_kind'] != true,
                      ))
                    const _Notice(
                      'В карточке нет типа дома. Убедитесь, что выбран многоквартирный дом.',
                    ),
                  if (_versions.isNotEmpty)
                    _selector('История версий', _version, {
                      for (final v in _versions)
                        v['version']:
                            '№ ${v['version']} · ${v['created_at'].toString().split('T').first} · сотрудник № ${v['actor_id']}',
                    }, (v) => _load(version: v)),
                  if (_report != null) ...[_draftStatus(), ..._sections()],
                  if (short && actions != null) actions,
                ],
              ),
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
