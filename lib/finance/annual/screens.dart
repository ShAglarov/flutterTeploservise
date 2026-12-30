import 'dart:async';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show kIsWeb, mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/web_download.dart';
import '../finance_api.dart';
import '../finance_guide.dart';
import '../finance_sync.dart';
import '../finance_widgets.dart';

part 'conflicts.dart';
part 'bundles.dart';
part 'bundle_views.dart';
part 'drafts.dart';
part 'editor.dart';
part 'data.dart';
part 'pages.dart';
part 'presentation.dart';

typedef _Json = Map<String, dynamic>;
typedef _Session = ({
  FinanceApi api,
  int? organization,
  int generation,
  bool hasUk,
  bool read,
  bool manage,
  bool export,
});

_Session _session(WidgetRef ref, {bool watch = true}) {
  final rights = watch
      ? ref.watch(permissionStateProvider)
      : ref.read(permissionStateProvider);
  return (
    api: watch ? ref.watch(financeApiProvider) : ref.read(financeApiProvider),
    organization: watch
        ? ref.watch(currentOrganizationProvider)
        : ref.read(currentOrganizationProvider),
    generation: watch
        ? ref.watch(tenantSessionProvider)
        : ref.read(tenantSessionProvider),
    hasUk: watch
        ? ref.watch(currentOrganizationFunctionProvider).hasUk
        : ref.read(currentOrganizationFunctionProvider).hasUk,
    read: rights.hasPermission('finance.read'),
    manage: rights.hasPermission('finance.manage'),
    export: rights.hasPermission('finance.export'),
  );
}

class AnnualReportScreen extends ConsumerWidget {
  const AnnualReportScreen({super.key, this.initialYear});
  final int? initialYear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = _session(ref);
    if (!session.read || !session.hasUk || (session.organization ?? 0) <= 0) {
      return Scaffold(
        appBar: AppBar(title: const Text('Годовая отчётность')),
        body: SafeArea(
          child: ListView(
            padding: _insets(context),
            children: const [
              _Panel(
                children: [
                  _Heading(
                    CupertinoIcons.lock,
                    'Нет доступа к годовой отчётности.',
                    subtitle:
                        'Для просмотра нужна действующая УК и право чтения финансов.',
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    final sync = financeSyncFor(session.api);
    if (sync == null) {
      return _Archive(
        key: ValueKey((session, initialYear)),
        session: session,
        initialYear: initialYear,
      );
    }
    return ListenableBuilder(
      listenable: sync,
      builder: (_, _) => sync.denied
          ? Scaffold(
              appBar: AppBar(title: const Text('Годовая отчётность')),
              body: ListView(children: [FinanceSyncBar(api: session.api)]),
            )
          : _Archive(
              key: ValueKey((session, initialYear)),
              session: session,
              initialYear: initialYear,
            ),
    );
  }
}

// Закрыть и редактор, и вложенные диалоги при смене УК или прав.
class _Scoped extends ConsumerWidget {
  const _Scoped(this.session, this.child);
  final _Session session;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = _session(ref);
    final sync = financeSyncFor(session.api);
    if (current == session && sync != null) {
      return ListenableBuilder(
        listenable: sync,
        builder: (_, _) => sync.denied ? _close(context) : child,
      );
    }
    return current == session ? child : _close(context);
  }

  Widget _close(BuildContext context) {
    final route = ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route != null && route.isActive) route.navigator?.removeRoute(route);
    });
    return const SizedBox.shrink();
  }
}

// The editor decides whether a draft needs saving. Only the decision and
// the session checks are shared, including dialogs opened above a nested route.
mixin _AnnualConfirmation<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  _Session get session;
  bool get _active;
  bool _confirming = false;

  Future<bool> _confirmUnsaved(String message) =>
      _confirm('Черновик не сохранён', message, 'Выйти без сохранения');

  Future<bool> _confirm(String title, String message, String action) async {
    if (!_active || _confirming) return false;
    final owner = ModalRoute.of(context);
    if (owner == null || !owner.isCurrent) return false;
    final opened = session;
    _confirming = true;
    try {
      final answer = await showDialog<bool>(
        context: context,
        builder: (dialog) {
          final route = ModalRoute.of(dialog);
          void finish(bool confirmed) {
            if (!dialog.mounted || route == null || !route.isCurrent) return;
            route.navigator?.pop(confirmed && _active);
          }

          return _Scoped(
            opened,
            AlertDialog(
              scrollable: true,
              insetPadding: const EdgeInsets.all(16),
              actionsOverflowButtonSpacing: 10,
              icon: const Icon(CupertinoIcons.exclamationmark_circle),
              title: Text(title),
              content: Text(message),
              actions: [
                TextButton(
                  onPressed: () => finish(false),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () => finish(true),
                  child: Text(action, textAlign: TextAlign.center),
                ),
              ],
            ),
          );
        },
      );
      return answer == true && _active && owner.isCurrent;
    } finally {
      _confirming = false;
    }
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
  const _Archive({super.key, required this.session, this.initialYear});
  final int? initialYear;
  final _Session session;
  @override
  ConsumerState<_Archive> createState() => _ArchiveState();
}

class _ArchiveState extends ConsumerState<_Archive>
    with
        TickerProviderStateMixin,
        FinanceLiveState<_Archive>,
        _AnnualConfirmation<_Archive> {
  @override
  _Session get session => widget.session;
  @override
  bool get _active =>
      mounted &&
      session == _session(ref, watch: false) &&
      _sync?.denied != true;
  _Report? _report;
  TabController? _tabs;
  bool _busy = false;
  String? _error;
  bool _stale = false;
  int _revision = 0;
  final _anchor = GlobalKey();
  // Возврат из строки ведёт к месту в списке замечаний текущей проверки.
  PageStorageKey<Object> _checksKey = PageStorageKey(Object());
  String? _fieldTarget;
  String? _rowTarget;

  void _go(int index, {String? field, String? row}) {
    if (_busy || !_active) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _fieldTarget = field;
      _rowTarget = row;
      if (_tabs!.index == index && row != null) _revision++;
      _tabs!.animateTo(index);
    });
    if (field == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _anchor.currentContext;
      if (_active && target != null && _fieldTarget == field) {
        Scrollable.ensureVisible(target, alignment: .12);
      }
    });
  }

  bool get _editable => session.manage && !_draftBlocked && _recovery == null;
  bool get _serverReady => _editable && !_offline && !_stale;

  FinanceSync? get _sync => financeSyncFor(session.api);
  bool get _offline => financeIsOffline(session.api);
  _DraftSlot? _slot;
  _Json? _recovery;
  String? _draftError;
  bool _draftBlocked = false;
  bool _localSaved = false;
  int _change = 0;
  bool _refreshQueued = false;
  bool _refreshing = false;
  bool _visible = true;

  Future<bool> _persist({bool explicit = false}) async {
    final report = _report;
    final slot = _slot;
    if (slot == null || report == null || !_editable || !_active) return false;
    final change = ++_change;
    _localSaved = false;
    try {
      await slot.write(report);
      if (!_active || _slot != slot || _report != report || change != _change) {
        return false;
      }
      setState(() {
        _draftError = null;
        _localSaved = true;
        if (explicit) _error = null;
      });
      return true;
    } catch (_) {
      if (_active && _slot == slot && _report == report && change == _change) {
        setState(
          () => _draftError =
              'Не удалось сохранить черновик на устройстве. Проверьте доступ и повторите сохранение, не закрывая форму.',
        );
      }
      return false;
    }
  }

  Future<void> _open(_Report report, {bool missingVersion = false}) async {
    final sync = _sync;
    final slot = !session.manage || sync == null
        ? null
        : _DraftSlot(sync, report);
    _Json? recovery;
    String? error;
    if (slot != null) {
      try {
        recovery = await slot.read();
        if (recovery != null) report.restored(recovery);
      } catch (_) {
        recovery = null;
        error =
            'Не удалось прочитать черновик на устройстве. Повторите загрузку перед редактированием.';
      }
    }
    if (!_active) return;
    _slot = slot;
    _recovery = recovery;
    _draftError = error;
    _draftBlocked = error != null || missingVersion;
    if (missingVersion) {
      _error =
          'Последняя версия недоступна на устройстве. Подключитесь к сети для загрузки.';
    }
    _localSaved = false;
    _show(report);
  }

  Future<bool> _clearLocal() async {
    final slot = _slot;
    if (slot == null) return true;
    _change++;
    try {
      await slot.remove();
      if (!_active || slot != _slot) return false;
      setState(() {
        _recovery = null;
        _draftError = null;
        _localSaved = false;
      });
      return true;
    } catch (_) {
      if (_active && slot == _slot) {
        setState(() {
          _draftError =
              'Не удалось удалить локальный черновик. Обновите данные и проверьте его версию.';
          _draftBlocked = true;
        });
      }
      return false;
    }
  }

  void _restore() {
    final draft = _recovery;
    final current = _report;
    if (!_active || _busy || draft == null || current == null) return;
    final restored = current.restored(draft);
    _recovery = null;
    _localSaved = true;
    _draftBlocked = false;
    _error = null;
    _show(restored, preserve: true);
    _stale = restored.latest != current.latest;
  }

  Future<void> _removeDraft() async {
    if (_busy ||
        !_active ||
        !await _confirm(
          'Удалить локальную копию?',
          'Только незавершённый ввод на этом устройстве будет удалён. Версии на сервере сохранятся.',
          'Удалить черновик',
        )) {
      return;
    }
    if (_active) {
      await _run(() async {
        await _clearLocal();
      });
    }
  }

  Future<void> _resolve() async {
    final local = _report;
    if (!_active || _busy || local == null || _offline || !_stale) return;
    await _run(() async {
      final remote = await _fetch(local.year);
      if (!_active || remote == null || local != _report || _offline) return;
      if (remote.latest == local.latest) {
        setState(() {
          _stale = false;
          local.template['history'] = remote.history;
        });
        return;
      }
      final server = remote.raw();
      if (!mounted) return;
      final merged = await showDialog<_Json>(
        context: context,
        builder: (_) => _Scoped(
          session,
          _ConflictDialog(
            base: local.base,
            local: local.raw(),
            remote: server,
            report: remote,
          ),
        ),
      );
      if (!_active || _report != local || merged == null) return;
      if (identical(merged, server)) {
        // Несовместимые формы. Открываем серверный комплект только для чтения,
        // оставляя доступным исходный локальный черновик.
        if (!await _persist() || !_active) return;
        _recovery = local.draft();
        _show(remote, preserve: true);
        return;
      }
      remote.applyRaw(merged);
      remote.changed();
      _show(remote, preserve: true);
      await _persist();
    });
  }

  // Во время POST и поверх диалогов не меняем базу редактора. После их
  // завершения обрабатываем один отложенный сигнал, в том числе при отмене.
  Future<void> _live() async {
    if (!_active) return;
    _refreshQueued = true;
    if (_refreshing || _busy || !_visible) return;
    _refreshing = true;
    try {
      while (_active && _refreshQueued && !_busy && _visible) {
        _refreshQueued = false;
        final current = _report;
        if (current == null || _draftBlocked && !current.dirty) {
          if (!_offline) await _load(current?.year ?? widget.initialYear);
          break;
        }
        try {
          final template = await _template(current.year);
          if (!_active) return;
          if (_busy || !_visible || current != _report) {
            _refreshQueued = true;
            continue;
          }
          if (_offline) continue;
          final changed = template['latest_id'] != current.latest;
          if (!changed || current.dirty) {
            if (current.latest == null &&
                !current.dirty &&
                _recovery == null &&
                !mapEquals(
                  current.template['defaults'] as Map,
                  template['defaults'] as Map,
                )) {
              _show(_Report(template), preserve: true);
            } else {
              setState(() {
                current.template['history'] = template['history'];
                current.template['today'] = template['today'];
                if (changed) _stale = true;
              });
            }
            continue;
          }
          final fresh = await _fromTemplate(template);
          if (!_active || fresh == null || _offline) continue;
          if (_busy || !_visible || current != _report) {
            _refreshQueued = true;
            continue;
          }
          if (current.dirty) {
            setState(() {
              current.template['history'] = fresh.history;
              _stale = true;
            });
          } else {
            _show(fresh, preserve: true);
          }
        } catch (error) {
          if (!_active) return;
          if (error is DioException &&
              const {401, 403}.contains(error.response?.statusCode)) {
            _failed(error);
          } else if (!_offline && current == _report) {
            setState(
              () => _error =
                  'Не удалось обновить версии. Введённые данные сохранены в форме.',
            );
          }
        }
      }
    } finally {
      _refreshing = false;
    }
  }

  void _catchUp() {
    if (_refreshQueued && _active && !_busy && _visible && !_refreshing) {
      unawaited(_live());
    }
  }

  final _reads = Expando<List<String>>();

  Future<_Json> _readTemplate(_Json params) async {
    final org = session.organization;
    final data = await session.api.get('/annual', query: params) as _Json;
    if (data['organization_id'] != org) {
      throw const FormatException();
    }
    _reads[data] = [financeReadKey('/annual', query: params)];
    return data;
  }

  Future<_Json> _template(int? year) async {
    final template = await _readTemplate({'year': ?year});
    if ((_report != null &&
            template['organization_id'] != _report!.organizationId) ||
        (year != null && template['year'] != year)) {
      throw const FormatException();
    }
    return template;
  }

  Future<_Report?> _fetch(int? year) async {
    final template = await _template(year);
    return _active ? _fromTemplate(template) : null;
  }

  Future<_Report?> _fromTemplate(_Json template) async {
    final api = session.api;
    _Json? saved;
    final latest = template['latest_id'] as int?;
    if (latest != null) {
      saved = await api.get('/annual/versions/$latest') as _Json;
      _reads[template]?.add('/annual/versions/$latest');
      if (!_active) return null;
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
        final selected = await _readTemplate(params);
        _reads[selected]?.addAll(_reads[template] ?? const []);
        if (!_active) return null;
        if (selected['latest_id'] != latest) {
          setState(() => _error = 'Вышла новая версия. Обновите данные.');
          return null;
        }
        template = selected;
      }
    }
    return _Report(template, saved: saved);
  }

  @override
  void initState() {
    super.initState();
    _load(widget.initialYear);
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
      _failed(error, pdf: pdf);
    } finally {
      if (mounted) setState(() => _busy = false);
      _catchUp();
    }
  }

  void _failed(Object error, {bool pdf = false}) {
    final status = error is DioException ? error.response?.statusCode : null;
    setState(() {
      if (status == 403 || status == 401) {
        _report = null;
        _slot = null;
        _recovery = null;
        _draftError = null;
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
  }

  Future<bool> _discard() async {
    if (_report?.dirty != true) return true;
    if (_slot != null) {
      if (_localSaved || await _persist()) return true;
      if (!_active) return false;
      return _confirmUnsaved(
        'Не удалось сохранить последние правки на устройстве. При выходе они будут потеряны. Можно вернуться в форму и повторить сохранение.',
      );
    }
    return _confirm(
      'Сбросить правки?',
      'Несохранённые данные будут потеряны. Можно вернуться и сохранить черновик.',
      'Сбросить правки',
    );
  }

  void _show(_Report report, {bool history = false, bool preserve = false}) {
    final count = report.sections.length + 4;
    final old = _tabs;
    if (!preserve || old == null || old.length != count) {
      int index = history ? count - 1 : 0;
      if (preserve && old != null) {
        final tail = old.length - old.index;
        if (tail <= 3) {
          index = count - tail;
        } else if (old.index > 0) {
          final key = _report!.sections[old.index - 1]['key'];
          index = 1 + report.sections.indexWhere((s) => s['key'] == key);
        }
      }
      old?.dispose();
      _tabs = TabController(length: count, vsync: this, initialIndex: index)
        ..addListener(() {
          if (mounted) setState(() {});
        });
    }
    setState(() {
      if (!preserve) {
        _revision++;
        _fieldTarget = null;
        _rowTarget = null;
      }
      _report = report;
      _checksKey = PageStorageKey(Object());
      _stale = false;
    });
  }

  Future<void> _load([int? year]) async {
    if (_busy || !_active || !await _discard() || !_active) return;
    await _run(() async {
      final template = await _template(year);
      if (!_active) return;
      _Report? report;
      try {
        report = await _fromTemplate(template);
      } catch (error) {
        if (!_active ||
            !_offline ||
            error is DioException &&
                const {401, 403}.contains(error.response?.statusCode)) {
          rethrow;
        }
        // Кэш списка и кэш последней версии могут обновиться не одновременно.
        // Можно восстановить независимый черновик, но нельзя редактировать
        // незагруженную серверную версию как пустую.
        await _open(_Report(template), missingVersion: true);
        return;
      }
      if (_active && report != null) await _open(report);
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
    if (!_active || report != _report) return;
    await _run(() async {
      final template = await _readTemplate({
        'year': report.year,
        'mode': mode ?? report.mode,
        for (final key in ['capital', 'cashflow'])
          key:
              !simple ||
              (mode == null &&
                  (key == addon ? enabled : report.template[key] == true)),
      });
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
      final next = _Report(template)..takeShared(report);
      next.base = report.base;
      _show(next);
      await _persist();
    });
  }

  void _changed([String? key]) {
    final report = _report!;
    final rebuild =
        !report.dirty ||
        report.issues != null ||
        _error != null ||
        key == 'first_start' ||
        (key != null && _slot == null) ||
        (report.text['complete']?.isNotEmpty ?? false);
    report.changed(key);
    unawaited(_persist());
    if (rebuild) setState(() => _error = null);
  }

  Future<void> _submit({String? status}) async {
    if (_busy || !_serverReady || !_active) return;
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
        if (!_active || _offline) return;
        setState(() {
          report.check(result);
          _checksKey = PageStorageKey(Object());
          _fieldTarget = null;
          _rowTarget = null;
        });
        _tabs!.animateTo(_tabs!.length - 2);
        return;
      }
      final saved =
          await session.api.post('/annual/versions', payload) as _Json;
      if (!_active || _offline) return;
      if (saved['id'] is! int ||
          saved['version'] is! int ||
          saved['report'] is! _Json ||
          saved['report']['status'] != status ||
          saved['report']['organization_id'] != report.organizationId ||
          saved['report']['year'] != report.year) {
        throw const FormatException();
      }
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
      await _clearLocal();
    });
  }

  Future<void> _export(_Json entry, String ext) async {
    if (!session.export || !_active || _offline) return;
    await _run(() async {
      final bytes = await session.api.bytes(
        '/annual/versions/${entry['id']}/export/$ext',
      );
      if (!_active ||
          _offline ||
          !mounted ||
          ModalRoute.isCurrentOf(context) != true) {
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
            dialogTitle: ext == 'xlsx'
                ? 'Сохранить копию для Excel'
                : 'Сохранить комплект PDF',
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
                kIsWeb
                    ? 'Файл передан браузеру.'
                    : ext == 'xlsx'
                    ? 'Копия сохранена. Откройте её в Excel для редактирования.'
                    : 'Файл сохранён.',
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
            builder: (_) => _Scoped(
              session,
              _Paste(api: session.api, section: section, report: report),
            ),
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
    unawaited(_persist());
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(session.api, _live);
    final visible = ModalRoute.isCurrentOf(context) != false;
    if (!_visible && visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _catchUp());
    }
    _visible = visible;
    final report = _report;
    final tabs = _tabs;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final theme = Theme.of(context);
    return PopScope(
      canPop: report?.dirty != true && !_busy,
      onPopInvokedWithResult: (popped, _) async {
        if (popped || _busy || !_active) return;
        if (await _discard() &&
            context.mounted &&
            _active &&
            ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 6,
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
                position: PopupMenuPosition.under,
                itemBuilder: (_) => [
                  for (
                    var y = DateTime.parse(report.template['today']).year;
                    y >= 2025;
                    y--
                  )
                    PopupMenuItem(
                      value: y,
                      child: Row(
                        children: [
                          Icon(
                            y == report.year
                                ? CupertinoIcons.check_mark_circled_solid
                                : CupertinoIcons.calendar,
                            color: y == report.year
                                ? AppTheme.accent(context)
                                : null,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('$y'),
                                  _Caption(_yearHint(report, y)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppTheme.subtleFill(context),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          Text(
                            '${report.year}',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(width: 5),
                          const Icon(CupertinoIcons.chevron_down, size: 14),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (keyboard)
              IconButton(
                tooltip: 'Скрыть клавиатуру',
                onPressed: () => FocusManager.instance.primaryFocus?.unfocus(),
                icon: const Icon(Icons.keyboard_hide_outlined),
              )
            else
              IconButton(
                tooltip: 'Обновить данные',
                onPressed: _busy
                    ? null
                    : () => _load(report?.year ?? widget.initialYear),
                icon: const Icon(CupertinoIcons.refresh),
              ),
          ],
          bottom: report == null || tabs == null
              ? null
              : TabBar(
                  controller: tabs,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  onTap: (_) {
                    FocusManager.instance.primaryFocus?.unfocus();
                    _fieldTarget = null;
                    _rowTarget = null;
                  },
                  indicatorSize: TabBarIndicatorSize.label,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 13),
                  labelStyle: theme.textTheme.titleSmall,
                  unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                  tabs: [
                    _tab(CupertinoIcons.folder, 'Комплект'),
                    for (final section in report.sections)
                      _tab(_formIcon(section['key']), _formName(section)),
                    _tab(CupertinoIcons.text_alignleft, 'Пояснения'),
                    _tab(CupertinoIcons.checkmark_shield, 'Проверка'),
                    _tab(CupertinoIcons.clock, 'История'),
                  ],
                ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                children: [
                  if (_busy && _visible) const LinearProgressIndicator(),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight:
                          (MediaQuery.sizeOf(context).height -
                              MediaQuery.viewInsetsOf(context).bottom) *
                          (keyboard ? .14 : .25),
                    ),
                    child: SingleChildScrollView(
                      primary: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FinanceSyncBar(
                            api: session.api,
                            keys: report == null
                                ? const []
                                : _reads[report.template] ?? const [],
                          ),
                          if (_error != null) ...[
                            _Notice(_error!, error: true),
                            if (report != null && _error!.startsWith('Строка '))
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                children: _issueLinks(report, _error!),
                              ),
                          ],
                          if (_draftError != null)
                            _Notice(_draftError!, error: true),
                          if (_recovery != null && report != null)
                            _Status(
                              title:
                                  'На устройстве есть черновик за ${report.year} год.',
                              actions: [
                                FilledButton.tonalIcon(
                                  onPressed: _busy ? null : _restore,
                                  icon: const Icon(
                                    CupertinoIcons.arrow_counterclockwise,
                                    size: 18,
                                  ),
                                  label: const Text('Восстановить черновик'),
                                ),
                                TextButton.icon(
                                  onPressed: _busy ? null : _removeDraft,
                                  style: TextButton.styleFrom(
                                    foregroundColor: theme.colorScheme.error,
                                  ),
                                  icon: const Icon(
                                    CupertinoIcons.trash,
                                    size: 18,
                                  ),
                                  label: const Text('Удалить черновик'),
                                ),
                              ],
                            ),
                          if (_stale && report != null)
                            _Status(
                              title:
                                  'На сервере новая версия. Ввод в форме сохранён.',
                              actions: [
                                if (_editable)
                                  OutlinedButton.icon(
                                    onPressed: _busy || _offline
                                        ? null
                                        : _resolve,
                                    icon: const Icon(
                                      CupertinoIcons.arrow_right_arrow_left,
                                      size: 18,
                                    ),
                                    label: const Text('Сверить версии'),
                                  ),
                              ],
                            ),
                          if (_editable && _localSaved && report?.dirty == true)
                            const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: 5,
                                horizontal: 14,
                              ),
                              child: _Caption(
                                'Правки сохранены на устройстве. На сервер не отправлены.',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (report == null && !_busy)
                    TextButton.icon(
                      onPressed: () =>
                          _load(_report?.year ?? widget.initialYear),
                      icon: const Icon(CupertinoIcons.refresh),
                      label: const Text('Повторить загрузку'),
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
            !keyboard &&
                report != null &&
                tabs != null &&
                _editable &&
                (_serverReady || _slot != null) &&
                tabs.index != tabs.length - 1
            ? Material(
                color: theme.colorScheme.surface,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      runSpacing: 8,
                      spacing: 10,
                      children: [
                        if (_slot != null &&
                            (!_serverReady || _draftError != null))
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _persist(explicit: true),
                            icon: const Icon(
                              CupertinoIcons.device_phone_portrait,
                              size: 18,
                            ),
                            label: const Text('Сохранить на устройстве'),
                          ),
                        if (_serverReady)
                          Tooltip(
                            message:
                                'Записать новую версию на сервер, даже если есть замечания',
                            child: OutlinedButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _submit(status: 'draft'),
                              icon: const Icon(
                                CupertinoIcons.cloud_upload,
                                size: 19,
                              ),
                              label: const Text('Сохранить черновик'),
                            ),
                          ),
                        if (_serverReady)
                          Tooltip(
                            message:
                                'Сверить реквизиты и суммы без записи версии',
                            child: FilledButton.icon(
                              onPressed: _busy ? null : _submit,
                              icon: const Icon(
                                CupertinoIcons.checkmark_shield,
                                size: 19,
                              ),
                              label: const Text('Проверить'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              )
            : null,
      ),
    );
  }
}
