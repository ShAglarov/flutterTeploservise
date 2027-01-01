import 'dart:math';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb, mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../services/permission_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/web_download.dart';
import '../finance_api.dart';
import '../finance_guide.dart';
import '../finance_sync.dart';
import '../finance_widgets.dart';
import '../route_arguments.dart';

part 'analytics.dart';
part 'data.dart';
part 'filters.dart';
part 'preferences.dart';
part 'presentation.dart';
part 'operations.dart';
part 'purchases.dart';
part 'reconciliation.dart';
part 'trend.dart';
part 'rso_page.dart';
part 'rso_editor.dart';

bool _canReadPayroll(PermissionSnapshot rights) => const [
  'payroll.read',
  'payroll.manage',
  'payroll.pay',
].any(rights.hasPermission);

/// The host route may stay open during an organisation or permission change.
/// Replace the entire report, including form and scroll state, in that case.
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key, this.initial = const {}});
  final Map<String, dynamic> initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(permissionStateProvider);
    if (!rights.hasPermission('finance.read')) {
      return Scaffold(
        appBar: AppBar(title: const Text('Отчёты')),
        body: const Center(child: Text('Нет доступа к финансовым отчётам.')),
      );
    }
    final api = ref.watch(financeApiProvider);
    return _Scoped(
      api,
      _ReportPage(
        key: ValueKey((api, _canReadPayroll(rights))),
        api: api,
        initial: initial,
      ),
      root: true,
    );
  }
}

// A pushed drill-down, form or calendar must not outlive the session that
// provided its values, or reuse its old IDs with a different organisation.
class _Scoped extends ConsumerWidget {
  const _Scoped(this.api, this.child, {this.root = false});
  final FinanceApi api;
  final Widget child;
  final bool root;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(permissionStateProvider);
    final valid =
        identical(ref.watch(financeApiProvider), api) &&
        rights.hasPermission('finance.read');
    final sync = financeSyncFor(api);
    if (!valid) {
      return root ? const SizedBox.shrink() : _close(context);
    }
    final content = KeyedSubtree(
      key: ValueKey(_canReadPayroll(rights)),
      child: child,
    );
    if (sync == null) return content;
    return ListenableBuilder(
      listenable: sync,
      child: content,
      builder: (context, child) {
        if (!sync.denied) return child!;
        if (!root) return _close(context);
        return Scaffold(
          appBar: AppBar(title: const Text('Отчёты')),
          body: SafeArea(
            child: ListView(children: [FinanceSyncBar(api: api)]),
          ),
        );
      },
    );
  }

  Widget _close(BuildContext context) {
    final route = ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route != null && route.isActive) route.navigator?.removeRoute(route);
    });
    return const SizedBox.shrink();
  }
}

enum _View { chart, entries, balances }

class _ReportPage extends ConsumerStatefulWidget {
  const _ReportPage({
    super.key,
    required this.api,
    this.initial = const {},
    this.details = false,
  });

  final FinanceApi api;
  final _Json initial;
  final bool details;

  @override
  ConsumerState<_ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends ConsumerState<_ReportPage>
    with FinanceLiveState<_ReportPage> {
  late _View _view = widget.details ? _View.entries : _View.chart;
  final _scroll = ScrollController(keepScrollOffset: false);
  _Report? _report;
  String? _error;
  bool _busy = false;
  bool _stale = false;
  bool _verified = false;
  bool _pending = false;
  bool _scheduled = false;
  bool _visible = true;
  String? _preferenceError;
  late _Json _request = widget.initial;
  late final _ReportPreferences _preferences = _ReportPreferences(widget.api);
  late final FinanceSync? _sync = financeSyncFor(widget.api);
  String _dimension = 'day';
  int? _selectedEntry;

  List<String> _reportKeys = const [];
  bool _verifiedReads(List<String> keys) =>
      !financeIsOffline(widget.api) &&
      _sync?.snapshotFor(keys) == null &&
      _sync?.denied != true;

  bool get _online => _verifiedReads(_reportKeys);

  bool get _canExport =>
      _online &&
      _verified &&
      !_pending &&
      !_stale &&
      _allowed('finance.export');

  // Returning online alone does not confirm the visible snapshot. Re-enable
  // exports only after the current selection has been verified by the server.
  void _invalidateOffline() {
    if (!_online) _verified = false;
  }

  @override
  void initState() {
    super.initState();
    _sync?.addListener(_invalidateOffline);
    _load(widget.initial, restoring: !widget.details && widget.initial.isEmpty);
  }

  @override
  void dispose() {
    _sync?.removeListener(_invalidateOffline);
    _scroll.dispose();
    super.dispose();
  }

  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _changeTab(_View view) {
    _top();
    setState(() => _view = view);
  }

  Future<void> _selectReport() async {
    final report = _report;
    if (report == null || !_allowed()) return;
    final choice = await showModalBottomSheet<_Destination>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (_) => _Scoped(widget.api, _ReportPicker(report)),
    );
    if (!mounted || !_allowed() || choice == null || _report == null) return;
    final rights = ref.read(permissionStateProvider);
    switch (choice) {
      case _Destination.desks:
        Navigator.pushNamed(
          context,
          '/finance/cash-desks',
          arguments: FinancePeriod.range(
            DateTime.parse(report.start),
            DateTime.parse(report.end),
          ),
        );
      case _Destination.annual:
        Navigator.pushNamed(context, '/finance/year');
      case _Destination.purchases:
        if (_PurchaseReport.canRead(rights)) {
          _showPurchases(context, widget.api, _report!);
        }
      case _Destination.payroll:
        if (_canReadPayroll(rights)) {
          Navigator.pushNamed(context, '/finance/payroll');
        }
      case _Destination.reconciliation:
        _changeTab(_View.balances);
      case _Destination.day ||
          _Destination.house ||
          _Destination.source ||
          _Destination.category:
        _dimension = choice == _Destination.house ? 'house_id' : choice.name;
        _changeTab(_View.chart);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final anchor = _breakdown.currentContext;
          if (mounted && anchor != null) Scrollable.ensureVisible(anchor);
        });
    }
  }

  final _breakdown = GlobalKey();

  bool _allowed([String? permission]) {
    if (!mounted || !identical(ref.read(financeApiProvider), widget.api)) {
      return false;
    }
    final rights = ref.read(permissionStateProvider);
    return financeSyncFor(widget.api)?.denied != true &&
        rights.hasPermission('finance.read') &&
        (permission == null || rights.hasPermission(permission));
  }

  void _failed(Object error, {bool silent = false}) {
    final status = error is DioException ? error.response?.statusCode : null;
    setState(() {
      if (status == 401 || status == 403) {
        _report = null;
        _selectedEntry = null;
      }
      _verified = false;
      _stale = status == 409 || (_stale && _report != null);
      _error = switch (status) {
        413 =>
          'Слишком много данных для выгрузки. Сократите период или уточните фильтры.',
        409 => 'Данные изменились. Обновите отчёт перед продолжением.',
        _ => financeError(error),
      };
    });
    if (!silent) _top();
  }

  Future<void> _liveUpdate() async {
    if (!_allowed()) return;
    if (_busy || !_visible) {
      // Changed while paging, exporting or editing. Coalesce queued events.
      setState(() {
        _pending = true;
        _verified = false;
      });
      return;
    }
    await _load(_request, live: true);
  }

  void _catchUp() {
    if (!_pending || _scheduled || _busy || !_visible) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted && _pending && _visible && !_busy) _liveUpdate();
    });
  }

  void _finish() {
    if (!mounted) return;
    setState(() => _busy = false);
    _catchUp();
  }

  bool _safeReport(_Report data, _Report? previous) {
    final wrongOrganisation =
        previous != null && previous.organisationId != data.organisationId;
    final unsafePayroll =
        !_online &&
        !_canReadPayroll(ref.read(permissionStateProvider)) &&
        (data.rows.whereType<_Movement>().any((r) => r.source == 'payroll') ||
            (data.privacyNote == null &&
                (data.groups['source']?.any((g) => g.key == 'payroll') ??
                    false)));
    if (!wrongOrganisation && !unsafePayroll) return true;
    setState(() {
      _report = null;
      _selectedEntry = null;
      _verified = false;
      _error = wrongOrganisation
          ? 'Организация изменилась. Откройте отчёты заново.'
          : 'Для проверки доступа к отчёту подключитесь к сети.';
    });
    return false;
  }

  bool _samePage(_Report first, _Report next, dynamic offset) =>
      next.snapshot == first.snapshot &&
      next.totals.count == first.totals.count &&
      offset == first.rows.length &&
      next.rows.isNotEmpty &&
      next.rows.length + first.rows.length <= first.totals.count;

  Future<void> _load(
    _Json query, {
    bool append = false,
    bool live = false,
    bool remember = false,
    bool restoring = false,
  }) async {
    if (_busy || !_allowed()) return;
    final previous = _report;
    setState(() {
      _busy = true;
      if (!append) _pending = false;
      _error = null;
    });
    try {
      if (restoring) {
        try {
          query = await _preferences.read() ?? query;
        } catch (_) {
          _preferenceError = 'Не удалось прочитать фильтры отчёта.';
        }
        if (!_allowed()) return;
        _request = query;
      }
      final keys = <String>[if (append) ..._reportKeys];
      Future<dynamic> fetchPage(_Json params) {
        keys.add(financeReadKey('/reports', query: params));
        return widget.api.get('/reports', query: params);
      }

      final result = await fetchPage({
        ...query,
        if (append) 'snapshot': previous!.snapshot,
        if (append) 'offset': previous!.rows.length,
      });
      if (!_allowed()) return;
      var verified = _verifiedReads(keys);
      final data = _Report(result as _Json, query);
      if (!_safeReport(data, previous)) return;
      if (append) {
        if (previous == null || !_samePage(previous, data, result['offset'])) {
          _pageChanged();
          return;
        }
        verified = verified && _verified;
        data.rows.insertAll(0, previous.rows);
      } else if (live && previous != null) {
        // Keep loaded pages only for the exact same server selection.
        if (previous.snapshot == data.snapshot &&
            previous.totals.count == data.totals.count &&
            previous.rows.length > data.rows.length) {
          keys.addAll(_reportKeys.skip(1));
          verified = verified && _verifiedReads(keys);
          data.rows.addAll(previous.rows.skip(data.rows.length));
        } else {
          final target = min(previous.rows.length, data.totals.count);
          while (data.rows.length < target) {
            final next = await fetchPage({
              ...data.frozen,
              'offset': data.rows.length,
            });
            if (!_allowed()) return;
            final page = _Report(next as _Json, data.query);
            if (!_safeReport(page, data)) return;
            if (!_samePage(data, page, next['offset'])) {
              _pageChanged();
              return;
            }
            verified = verified && _verifiedReads(keys);
            data.rows.addAll(page.rows);
          }
        }
        if (!data.rows.any((row) => row.id == _selectedEntry)) {
          _selectedEntry = null;
        }
      } else {
        _top();
        _selectedEntry = null;
      }
      setState(() {
        _report = data;
        _reportKeys = keys;
        if (!append) _request = query;
        _verified = verified && !_pending;
        _stale = false;
      });
      if (remember && !widget.details) {
        try {
          await _preferences.write(query, previous);
          if (_allowed()) setState(() => _preferenceError = null);
        } catch (_) {
          if (_allowed()) {
            setState(
              () => _preferenceError = 'Не удалось сохранить фильтры отчёта.',
            );
          }
        }
      }
    } catch (error) {
      if (_allowed()) _failed(error, silent: live);
    } finally {
      _finish();
    }
  }

  void _pageChanged() {
    setState(() {
      _stale = true;
      _verified = false;
      _error = 'Список изменился. Обновите отчёт.';
    });
    _top();
  }

  void _refresh() => _load(_request);
  void _apply(_Json query) => _load(query, remember: true);

  Future<void> _export(String extension) async {
    final report = _report;
    if (report == null || _busy || !_canExport) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    var saving = false;
    try {
      final bytes = await widget.api.bytes(
        '/reports/export/$extension',
        query: report.frozen,
      );
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      if (!_canExport) {
        if (_allowed('finance.export')) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Данные изменились или связь прервалась. Повторите выгрузку после обновления.',
              ),
            ),
          );
        }
        return;
      }
      final fileName = 'Движение_${report.start}_${report.end}.$extension';
      saving = true;
      // Do not write to a shared cache or send financial data to a share sheet.
      if (kIsWeb) {
        await triggerWebDownload(
          bytes,
          fileName,
          mimeType: extension == 'pdf'
              ? 'application/pdf'
              : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        );
      } else {
        final saved = await FilePicker.saveFile(
          dialogTitle: 'Сохранить отчёт',
          fileName: fileName,
          type: FileType.custom,
          allowedExtensions: [extension],
          bytes: bytes,
        );
        if (saved == null) return;
      }
      if (mounted && _canExport) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(kIsWeb ? 'Файл передан браузеру.' : 'Файл сохранён.'),
          ),
        );
      }
    } catch (error) {
      if (!_allowed()) return;
      if (saving) {
        setState(() => _error = 'Не удалось сохранить файл.');
        _top();
      } else {
        _failed(error);
      }
    } finally {
      _finish();
    }
  }

  Widget _exportMenu() {
    Widget menu() => PopupMenuButton<String>(
      tooltip: 'Выгрузить отчёт',
      enabled: !_busy && _canExport,
      onSelected: _export,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Text(
            'Период · ${_report!.period}',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ),
        for (final (key, label, help, icon) in const [
          (
            'xlsx',
            'XLSX · Все операции',
            'Все страницы с текущими фильтрами',
            Icons.table_chart_outlined,
          ),
          (
            'pdf',
            'PDF · Сводка',
            'Итоги и сверка для печати',
            Icons.picture_as_pdf_outlined,
          ),
        ])
          PopupMenuItem<String>(
            value: key,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  _Badge(icon),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          help,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(
              Icons.ios_share_rounded,
              size: 21,
              color: _canExport
                  ? _accent(context)
                  : Theme.of(context).disabledColor,
            ),
            if (MediaQuery.sizeOf(context).width >
                MediaQuery.textScalerOf(context).scale(460)) ...[
              const SizedBox(width: 6),
              Text('Выгрузить', style: Theme.of(context).textTheme.labelLarge),
            ],
          ],
        ),
      ),
    );
    if (_sync == null) return menu();
    return ListenableBuilder(listenable: _sync, builder: (_, _) => menu());
  }

  Future<void> _edit(_Report report) async {
    if (_busy || !_allowed()) return;
    final query = await Navigator.of(context).push<_Json>(
      MaterialPageRoute(
        builder: (_) =>
            _Scoped(widget.api, _FilterForm(report, api: widget.api)),
      ),
    );
    if (mounted && query != null) _apply(query);
  }

  void _drill(_Json changes) {
    final report = _report;
    if (_busy || !_allowed() || report == null) return;
    if (_stale) {
      _top();
      return;
    }
    final filters = {
      ...report.query,
      ...changes,
      // Daily groups exclude the payroll total. Keep the selected day exact.
      if (report.privacyNote != null && changes.containsKey('from_date'))
        'exclude_payroll': true,
    };
    if (mapEquals(filters, report.query)) {
      _changeTab(_View.entries);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _Scoped(
          widget.api,
          _ReportPage(api: widget.api, initial: filters, details: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, _liveUpdate);
    _visible = ModalRoute.isCurrentOf(context) ?? true;
    _catchUp();
    final report = _report;
    final rights = ref.watch(permissionStateProvider);
    final view = _view;
    final split =
        view == _View.entries &&
        MediaQuery.sizeOf(context).width >=
            MediaQuery.textScalerOf(context).scale(1024);
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 10,
        title: report == null
            ? const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Движение денег'),
              )
            : Tooltip(
                message: 'Выбрать отчёт',
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    foregroundColor: Theme.of(context).colorScheme.onSurface,
                  ),
                  onPressed: _selectReport,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Движение денег',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.expand_circle_down_outlined,
                          color: _accent(context),
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
        actions: [
          IconButton(
            tooltip: 'Обновить отчёт',
            onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          if (report != null && rights.hasPermission('finance.export'))
            _exportMenu(),
        ],
        bottom: report == null
            ? null
            : _Views(
                view,
                _changeTab,
                max(64, MediaQuery.textScalerOf(context).scale(21) + 36),
              ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Column(
              children: [
                if (_busy) const LinearProgressIndicator(),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: CustomScrollView(
                          controller: _scroll,
                          slivers: [
                            SliverToBoxAdapter(
                              child: FinanceSyncBar(
                                api: widget.api,
                                keys: _reportKeys,
                              ),
                            ),
                            if (report != null &&
                                rights.hasPermission('finance.export') &&
                                _sync != null)
                              SliverToBoxAdapter(
                                child: ListenableBuilder(
                                  listenable: _sync,
                                  builder: (context, _) =>
                                      _canExport || _busy || _error != null
                                      ? const SizedBox.shrink()
                                      : const Padding(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 16,
                                          ),
                                          child: _Hint(
                                            'Для выгрузки подключитесь к сети и обновите отчёт.',
                                            icon: Icons.cloud_off_outlined,
                                          ),
                                        ),
                                ),
                              ),
                            if (_preferenceError case final message?)
                              SliverToBoxAdapter(
                                child: _Panel(children: [Text(message)]),
                              ),
                            if (_error != null)
                              SliverToBoxAdapter(
                                child: _Panel(
                                  children: [
                                    Text(
                                      _error!,
                                      style: TextStyle(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.error,
                                      ),
                                    ),
                                    if (report != null)
                                      Text(
                                        'Показан предыдущий отчёт от ${report.updated}.',
                                      ),
                                    if (report == null &&
                                        !widget.details &&
                                        _request.isNotEmpty)
                                      TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _apply({}),
                                        child: const Text('Сбросить фильтры'),
                                      ),
                                    TextButton(
                                      onPressed: _busy ? null : _refresh,
                                      child: const Text('Обновить'),
                                    ),
                                  ],
                                ),
                              ),
                            if (report != null) ...[
                              SliverToBoxAdapter(
                                child: _Controls(
                                  report,
                                  api: widget.api,
                                  busy: _busy,
                                  apply: _apply,
                                  edit: () => _edit(report),
                                ),
                              ),
                              if (view == _View.chart && !widget.details)
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      6,
                                      14,
                                      0,
                                    ),
                                    child: FinanceGuide(
                                      topic: 'reports',
                                      title: 'Как проверить сумму',
                                      hint:
                                          'Нажмите на итог, чтобы увидеть операции.',
                                      from: DateTime.parse(report.start),
                                      to: DateTime.parse(report.end),
                                      steps: const [
                                        'Нажмите на название отчёта вверху, чтобы выбрать другой отчёт.',
                                        'Выберите период. В «Поиске и фильтрах» укажите дом, счёт или номер документа.',
                                        'Нажмите на сумму или название группы. Откроются операции, из которых сложился итог.',
                                        'В разделе «Сверка» проверьте остатки и строки банка с расхождениями.',
                                      ],
                                    ),
                                  ),
                                ),
                              if (view == _View.chart)
                                _Analytics(
                                  report,
                                  anchor: _breakdown,
                                  dimension: _dimension,
                                  drill: _drill,
                                  choose: (value) =>
                                      setState(() => _dimension = value),
                                ),
                              if (view == _View.entries)
                                _Operations(
                                  report,
                                  rights: rights,
                                  wide: split,
                                  selected: _selectedEntry,
                                  select: (id) =>
                                      setState(() => _selectedEntry = id),
                                  more: _busy || _stale
                                      ? null
                                      : () => _load(report.query, append: true),
                                ),
                              if (view == _View.balances)
                                _Reconciliation(
                                  report,
                                  api: widget.api,
                                  rights: rights,
                                  drill: _drill,
                                ),
                            ],
                            const SliverToBoxAdapter(
                              child: SizedBox(height: 32),
                            ),
                          ],
                        ),
                      ),
                      if (split &&
                          report != null &&
                          report.rows.any(
                            (row) =>
                                row is _Movement && row.source != 'payroll',
                          ))
                        SizedBox(
                          width: 340,
                          child: _EntryPane(
                            row: report.rows
                                .where((r) => r.id == _selectedEntry)
                                .firstOrNull,
                            rights: rights,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
