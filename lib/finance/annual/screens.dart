import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/permission_service.dart';
import '../../utils/web_download.dart';
import '../finance_api.dart';

part 'editor.dart';
part 'data.dart';

typedef _Json = Map<String, dynamic>;
typedef _Session = ({FinanceApi api, bool read, bool manage, bool export});

_Session _session(WidgetRef ref, {bool watch = true}) {
  final rights = watch
      ? ref.watch(permissionStateProvider)
      : ref.read(permissionStateProvider);
  return (
    api: watch ? ref.watch(financeApiProvider) : ref.read(financeApiProvider),
    read: rights.hasPermission('finance.read'),
    manage: rights.hasPermission('finance.manage'),
    export: rights.hasPermission('finance.export'),
  );
}

class AnnualReportScreen extends ConsumerWidget {
  const AnnualReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = _session(ref);
    if (!session.read) {
      return Scaffold(
        appBar: AppBar(title: const Text('Годовая отчётность')),
        body: const Center(child: Text('Нет доступа к годовой отчётности.')),
      );
    }
    return _Archive(key: ValueKey(session), session: session);
  }
}

// Закрыть и редактор, и вложенные диалоги при смене УК или прав.
class _Scoped extends ConsumerWidget {
  const _Scoped(this.session, this.child);
  final _Session session;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (_session(ref) == session) return child;
    final route = ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route != null && route.isActive) route.navigator?.removeRoute(route);
    });
    return const SizedBox.shrink();
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.error = false});
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: error ? colors.errorContainer : colors.secondaryContainer,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            error ? Icons.error_outline : Icons.info_outline,
            color: error
                ? colors.onErrorContainer
                : colors.onSecondaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: error
                    ? colors.onErrorContainer
                    : colors.onSecondaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _exportHelp =
    'Файлы для проверки бухгалтером. Подпись, представление в ФНС и размещение в ГИС ЖКХ выполняются отдельно.';

class _Archive extends ConsumerStatefulWidget {
  const _Archive({super.key, required this.session});
  final _Session session;
  @override
  ConsumerState<_Archive> createState() => _ArchiveState();
}

class _ArchiveState extends ConsumerState<_Archive>
    with TickerProviderStateMixin {
  _Session get session => widget.session;
  bool get _active => mounted && session == _session(ref, watch: false);
  _Report? _report;
  TabController? _tabs;
  bool _busy = false;
  String? _error;
  bool _stale = false;
  int _revision = 0;
  bool get _editable => session.manage && !_stale;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs?.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task, {bool pdf = false}) async {
    if (_busy || !_active) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await task();
    } catch (error) {
      if (!_active) return;
      final status = error is DioException ? error.response?.statusCode : null;
      setState(() {
        if (status == 403 || status == 401) {
          _report = null;
          _tabs?.dispose();
          _tabs = null;
        }
        if (status == 409) _stale = true;
        _error = switch (status) {
          409 =>
            'Версия изменилась. Сверьте правки и обновите данные перед сохранением.',
          422 when pdf =>
            'Шрифт PDF не поддерживает некоторые символы. Проверьте текст или выгрузите XLSX.',
          null when error is FormatException =>
            'Не удалось прочитать комплект. Обновите данные.',
          _ => financeError(error),
        };
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => _Scoped(
        session,
        AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(body)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ),
    );
    return _active && answer == true;
  }

  Future<bool> _discard() async =>
      _report?.dirty != true ||
      await _confirm(
        'Сбросить правки?',
        'Несохранённые данные будут потеряны. Можно вернуться и сохранить черновик.',
        'Сбросить правки',
      );

  void _show(_Report report, {bool history = false}) {
    final count = report.sections.length + 4;
    _tabs?.dispose();
    _tabs =
        TabController(
          length: count,
          vsync: this,
          initialIndex: history ? count - 1 : 0,
        )..addListener(() {
          if (mounted) setState(() {});
        });
    setState(() {
      _revision++;
      _report = report;
      _stale = false;
    });
  }

  Future<void> _load([int? year]) async {
    if (_busy || !_active || !await _discard() || !_active) return;
    await _run(() async {
      final api = session.api;
      var template = await api.get('/annual', query: {'year': ?year}) as _Json;
      if (!_active) return;
      if ((_report != null &&
              template['organization_id'] != _report!.organizationId) ||
          (year != null && year != template['year'])) {
        throw const FormatException();
      }
      _Json? saved;
      final latest = template['latest_id'] as int?;
      if (latest != null) {
        saved = await api.get('/annual/versions/$latest') as _Json;
        if (!_active) return;
        if (saved['id'] != latest) throw const FormatException();
        final source = saved['report'] as _Json;
        if (source['year'] != template['year'] ||
            source['organization_id'] != template['organization_id']) {
          throw const FormatException();
        }
        final params = {
          for (final key in ['year', 'mode', 'capital', 'cashflow'])
            key: source[key],
        };
        if (params.keys.any((key) => params[key] != template[key])) {
          template = await api.get('/annual', query: params) as _Json;
          if (!_active) return;
          if (template['latest_id'] != latest) {
            setState(() => _error = 'Вышла новая версия. Обновите данные.');
            return;
          }
        }
      }
      _show(_Report(template, saved: saved));
    });
  }

  Future<void> _changeForm({String? mode, String? addon}) async {
    if (_busy || !_editable) return;
    final report = _report!;
    final simple = (mode ?? report.mode) == 'simple';
    final enabled = addon != null && report.template[addon] == false;
    if (!enabled &&
        !await _confirm(
          mode != null ? 'Сменить форму?' : 'Исключить приложение?',
          mode != null
              ? 'Суммы, коды и ссылки баланса и финансовых результатов потребуется заполнить заново. Поля исключённых приложений будут очищены.'
              : 'Введённые суммы и ссылки этого приложения будут очищены. Сохранённые версии останутся в истории.',
          'Продолжить',
        )) {
      return;
    }
    if (!_active) return;
    await _run(() async {
      final template =
          await session.api.get(
                '/annual',
                query: {
                  'year': report.year,
                  'mode': mode ?? report.mode,
                  for (final key in ['capital', 'cashflow'])
                    key:
                        !simple ||
                        (mode == null &&
                            (key == addon
                                ? enabled
                                : report.template[key] == true)),
                },
              )
              as _Json;
      if (!_active) return;
      if (template['organization_id'] != report.organizationId ||
          template['year'] != report.year) {
        throw const FormatException();
      }
      if (template['latest_id'] != report.latest) {
        setState(() {
          _stale = true;
          _error = 'Вышла новая версия. Обновите данные.';
        });
        return;
      }
      _show(_Report(template)..takeShared(report));
    });
  }

  void _changed([String? key]) {
    final report = _report!;
    final rebuild =
        !report.dirty ||
        report.issues != null ||
        _error != null ||
        key == 'first_start' ||
        (report.text['complete']?.isNotEmpty ?? false);
    report.changed(key);
    if (rebuild) setState(() => _error = null);
  }

  Future<void> _submit({String? status}) async {
    if (_busy || !_editable || !_active) return;
    final report = _report!;
    if (status == 'prepared' && report.issues?.isEmpty != true) return;
    final _Json payload;
    try {
      payload = report.payload(status ?? 'prepared');
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    await _run(() async {
      if (status == null) {
        final result =
            await session.api.post('/annual/check', payload) as _Json;
        if (!_active) return;
        setState(() => report.check(result));
        _tabs!.animateTo(_tabs!.length - 2);
        return;
      }
      final saved =
          await session.api.post('/annual/versions', payload) as _Json;
      if (!_active) return;
      final entry = {
        'id': saved['id'],
        'year': report.year,
        'version': saved['version'],
        'mode': report.mode,
        'status': saved['report']['status'],
        'created_at': saved['created_at'],
        'issue_count': (saved['issues'] as List).length,
      };
      _show(
        _Report({
          ...report.template,
          'latest_id': entry['id'],
          'history': [
            entry,
            ...report.history.where((row) => row['id'] != entry['id']),
          ],
        }, saved: saved),
        history: true,
      );
    });
  }

  Future<void> _export(_Json entry, String ext) async {
    if (!session.export || !_active) return;
    await _run(() async {
      final bytes = await session.api.bytes(
        '/annual/versions/${entry['id']}/export/$ext',
      );
      if (!_active || !mounted || ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      final state = entry['status'] == 'draft' ? '_черновик' : '';
      final name =
          'Отчётность_${entry['year']}_v${entry['version']}$state.$ext';
      try {
        if (kIsWeb) {
          await triggerWebDownload(
            bytes,
            name,
            mimeType: ext == 'pdf'
                ? 'application/pdf'
                : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          );
        } else {
          final saved = await FilePicker.saveFile(
            dialogTitle: 'Сохранить комплект',
            fileName: name,
            type: FileType.custom,
            allowedExtensions: [ext],
            bytes: bytes,
          );
          if (saved == null) return;
        }
        if (_active && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                kIsWeb ? 'Файл передан браузеру.' : 'Файл сохранён.',
              ),
            ),
          );
        }
      } catch (_) {
        if (_active) setState(() => _error = 'Не удалось сохранить файл.');
      }
    }, pdf: ext == 'pdf');
  }

  Future<void> _copyPrevious(_Report report, _Json entry) async {
    if (!_active || !_editable || _busy) return;
    if (!await _confirm(
          'Перенести сравнительные данные?',
          'Источник — подготовленная версия ${entry['version']} за ${entry['year']} год. '
              'Заполним только пустые сравнительные графы баланса, финансовых результатов и ДДС, если форма есть в обоих комплектах. '
              'Заполненные ячейки, текущий год, приложение об изменениях капитала и ссылки пропустим. '
              'Перепроверьте ретроспективные корректировки и коды групп.',
          'Перенести',
        ) ||
        !_active ||
        report != _report) {
      return;
    }
    await _run(() async {
      final snapshot =
          await session.api.get('/annual/versions/${entry['id']}') as _Json;
      if (!_active || report != _report) return;
      final template =
          await session.api.get('/annual', query: {'year': report.year})
              as _Json;
      if (!_active || report != _report) return;
      if (template['organization_id'] != report.organizationId ||
          template['year'] != report.year) {
        throw const FormatException();
      }
      final previous = report.previousPrepared(_rows(template['history']));
      if (template['latest_id'] != report.latest ||
          previous?['id'] != entry['id'] ||
          previous?['version'] != entry['version']) {
        setState(() {
          _stale = template['latest_id'] != report.latest;
          _error = _stale
              ? 'Вышла новая версия. Данные не перенесены. Обновите комплект.'
              : 'Обновлён прошлый год. Данные не перенесены. Сохраните правки и обновите комплект.';
        });
        return;
      }
      final changes = report.comparisons(entry, snapshot);
      if (changes.inserted > 0) _apply(changes.rows);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Перенесено ячеек — ${changes.inserted}. Пропущено заполненных — ${changes.skipped}. Капитал оставлен без изменений.',
            ),
          ),
        );
      }
    });
  }

  Future<void> _import(_Json section) async {
    if (_busy || !_editable) return;
    final report = _report!;
    final incoming = await Navigator.of(context)
        .push<Map<String, List<String>>>(
          MaterialPageRoute(
            builder: (_) =>
                _Scoped(session, _Paste(section: section, report: report)),
          ),
        );
    if (!_active || incoming == null || report != _report) return;
    _apply(incoming);
  }

  void _apply(Map<String, List<String>> values) {
    setState(() {
      _report!.amounts.addAll(values);
      _report!.changed();
      _error = null;
      _revision++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final tabs = _tabs;
    return PopScope(
      canPop: report?.dirty != true && !_busy,
      onPopInvokedWithResult: (popped, _) async {
        if (!popped && !_busy && await _discard() && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('Годовая отчётность'),
          ),
          actions: [
            if (report != null)
              PopupMenuButton<int>(
                tooltip: 'Отчётный год',
                enabled: !_busy,
                initialValue: report.year,
                onSelected: (year) {
                  if (year != report.year) _load(year);
                },
                itemBuilder: (_) => [
                  for (
                    var y = DateTime.parse(report.template['today']).year;
                    y >= 2025;
                    y--
                  )
                    PopupMenuItem(value: y, child: Text('$y')),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      Text('${report.year}'),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
            IconButton(
              tooltip: 'Обновить данные',
              onPressed: _busy ? null : () => _load(report?.year),
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: report == null || tabs == null
              ? null
              : TabBar(
                  controller: tabs,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    const Tab(text: 'Комплект'),
                    for (final section in report.sections)
                      Tab(
                        text: switch (section['key']) {
                          'balance' => 'Баланс',
                          'results' => 'Результаты',
                          'capital' => 'Капитал',
                          'cashflow' => 'ДДС',
                          _ => section['title'] as String,
                        },
                      ),
                    const Tab(text: 'Пояснения'),
                    const Tab(text: 'Проверка'),
                    const Tab(text: 'История'),
                  ],
                ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * .2,
                      ),
                      child: SingleChildScrollView(
                        child: _Notice(_error!, error: true),
                      ),
                    ),
                  if (report != null && tabs != null)
                    Expanded(
                      child: ExcludeFocus(
                        excluding: _busy,
                        child: AbsorbPointer(
                          absorbing: _busy,
                          child: KeyedSubtree(
                            key: ValueKey((_revision, tabs.index)),
                            child: _page(report, tabs.index),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar:
            report != null &&
                tabs != null &&
                _editable &&
                tabs.index != tabs.length - 1
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    children: [
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _submit(status: 'draft'),
                        child: const Text('Сохранить черновик'),
                      ),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: const Text('Проверить'),
                      ),
                    ],
                  ),
                ),
              )
            : null,
      ),
    );
  }

  Widget _page(_Report report, int index) {
    final last = _tabs!.length - 1;
    if (index == last) return _history(report);
    if (index == last - 1) return _checks(report);
    if (index == 0 || index == last - 2) {
      final notes = index != 0;
      final fields = report.fields
          .where((field) => (field['group'] == 'Пояснения') == notes)
          .toList();
      // Отмечаем полноту последней, поскольку правки сбрасывают подтверждение.
      final complete = fields
          .where((field) => field['key'] == 'complete')
          .firstOrNull;
      if (complete != null) {
        fields.remove(complete);
        fields.add(complete);
      }
      final latest = report.history
          .where((e) => e['id'] == report.latest)
          .firstOrNull;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!notes) ...[
            Text(report.period, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  report.dirty
                      ? 'Есть несохранённые изменения'
                      : latest == null
                      ? 'Новый комплект'
                      : _versionLabel(latest),
                ),
                TextButton.icon(
                  onPressed: () => _tabs!.animateTo(last),
                  icon: const Icon(Icons.history),
                  label: Text(
                    session.export ? 'История и выгрузка' : 'Все версии',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const _Notice(
              'Внесите данные бухгалтерского учёта. Движения кассы не определяют выручку, прибыль и баланс. $_exportHelp',
            ),
            const SizedBox(height: 18),
            Text(
              'Форма отчётности',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final mode in ['full', 'simple'])
                  ChoiceChip(
                    label: Text(_modeLabel(mode)),
                    selected: mode == report.mode,
                    onSelected: !_editable
                        ? null
                        : (value) {
                            if (value) _changeForm(mode: mode);
                          },
                  ),
              ],
            ),
            if (report.mode == 'simple') ...[
              const Text(
                'Проверьте право УК на упрощённую отчётность. Выберите применимые приложения.',
              ),
              for (final entry in const {
                'capital': 'Изменения капитала',
                'cashflow': 'Движение денежных средств',
              }.entries)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: report.template[entry.key] as bool,
                  title: Text(entry.value),
                  onChanged: !_editable
                      ? null
                      : (_) => _changeForm(addon: entry.key),
                ),
            ],
            const SizedBox(height: 8),
            for (final section in report.sections)
              Text('${section['number']} · ${section['title']}'),
            if (_editable)
              if (report.previousPrepared(report.history)
                  case final _Json entry)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: OutlinedButton.icon(
                    onPressed: () => _copyPrevious(report, entry),
                    icon: const Icon(Icons.copy_all_outlined),
                    label: Text('Перенести сравнения из ${entry['year']} года'),
                  ),
                ),
          ] else
            const _Notice(
              'В строках форм укажите ссылки на заполненные разделы пояснений 1–7, например «2, 4.1». Исключите персональные данные жильцов и работников.',
            ),
          const SizedBox(height: 12),
          const Text('* Обязательные поля для подготовки комплекта'),
          for (final (i, field) in fields.indexed) ...[
            if (i == 0 || fields[i - 1]['group'] != field['group'])
              _heading(field['group']),
            if (field['key'] == 'complete')
              const Text(
                'Подтвердите заполнение в конце работы. Любые правки сбросят эту отметку.',
              ),
            _Field(
              field: field,
              report: report,
              editable: _editable,
              onChanged: () => _changed(field['key']),
            ),
          ],
        ],
      );
    }
    final section = report.sections[index - 1];
    return _Sheet(
      section: section,
      report: report,
      editable: _editable,
      onChanged: _changed,
      onImport: () => _import(section),
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 12),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _checks(_Report report) {
    final issues = report.issues;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _heading('Проверка за ${report.year} год'),
        if (issues == null)
          Text(
            _editable
                ? 'После ввода или изменения данных нажмите «Проверить».'
                : 'Нет результатов проверки.',
          )
        else ...[
          _Notice(
            issues.isEmpty
                ? 'Контрольные соотношения выполнены. Подтвердите полноту данных с бухгалтером.'
                : 'Замечаний — ${issues.length}. Можно сохранить черновик.',
            error: issues.isNotEmpty,
          ),
          if (_editable && report.suggested.isNotEmpty) ...[
            _heading('Рассчитанные итоги'),
            const Text(
              'Будут заполнены только пустые ячейки. После вставки повторите проверку.',
            ),
            for (final row in report.suggested.entries)
              Text('${row.key}   ${_display(row.value)}'),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: () => _apply(report.suggested),
                child: const Text('Заполнить пустые итоги'),
              ),
            ),
          ],
          for (final issue in issues)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('• $issue'),
            ),
          if (_editable && issues.isEmpty) ...[
            const SizedBox(height: 18),
            const Text(_exportHelp),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : () => _submit(status: 'prepared'),
              child: const Text('Сохранить подготовленную версию'),
            ),
          ],
        ],
      ],
    );
  }

  Widget _history(_Report report) {
    final entries = [...report.history]
      ..sort((a, b) {
        final byYear = (b['year'] as int).compareTo(a['year']);
        return byYear != 0
            ? byYear
            : (b['version'] as int).compareTo(a['version']);
      });
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: entries.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (report.template['defaults']['name'] case final String name)
                _heading(name),
              const _Notice(_exportHelp),
              if (report.dirty)
                _heading('Правки ещё не вошли в сохранённые версии.'),
              if (entries.isEmpty) _heading('Сохранённых версий пока нет.'),
            ],
          );
        }
        final entry = entries[i - 1];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (i == 1 || entry['year'] != entries[i - 2]['year'])
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(
                    report.year == entry['year']
                        ? '${entry['year']} · открыт'
                        : 'Открыть ${entry['year']}',
                  ),
                  onPressed: () {
                    if (report.year == entry['year']) {
                      _tabs!.animateTo(0);
                    } else {
                      _load(entry['year']);
                    }
                  },
                ),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _versionLabel(entry),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${_modeLabel(entry['mode'])} · ${_date(entry['created_at'])} UTC',
                    ),
                    if (entry['issue_count'] != 0)
                      Text('Замечаний — ${entry['issue_count']}'),
                    if (session.export)
                      Wrap(
                        spacing: 12,
                        children: [
                          for (final ext in ['pdf', 'xlsx'])
                            OutlinedButton.icon(
                              onPressed: () => _export(entry, ext),
                              icon: const Icon(Icons.download_outlined),
                              label: Text(ext.toUpperCase()),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
