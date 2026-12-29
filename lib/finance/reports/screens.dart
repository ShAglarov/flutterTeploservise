import 'dart:math';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb, mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/permission_service.dart';
import '../../utils/web_download.dart';
import '../finance_api.dart';

part 'analytics.dart';
part 'data.dart';
part 'filters.dart';
part 'operations.dart';
part 'purchases.dart';
part 'reconciliation.dart';
part 'trend.dart';

bool _canReadPayroll(PermissionSnapshot rights) => const [
  'payroll.read',
  'payroll.manage',
  'payroll.pay',
].any(rights.hasPermission);

/// The host route may stay open during an organisation or permission change.
/// Replace the entire report, including form and scroll state, in that case.
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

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
    return _ReportPage(key: ValueKey((api, _canReadPayroll(rights))), api: api);
  }
}

// A pushed drill-down, form or calendar must not outlive the session that
// provided its values, or reuse its old IDs with a different organisation.
class _Scoped extends ConsumerWidget {
  const _Scoped(this.api, this.child);
  final FinanceApi api;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (identical(ref.watch(financeApiProvider), api) &&
        ref.watch(permissionStateProvider).hasPermission('finance.read')) {
      return KeyedSubtree(
        key: ValueKey(_canReadPayroll(ref.watch(permissionStateProvider))),
        child: child,
      );
    }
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
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _scroll = ScrollController(keepScrollOffset: false);
  _Report? _report;
  String? _error;
  bool _busy = false;
  bool _stale = false;
  String _dimension = 'day';
  int? _selectedEntry;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      vsync: this,
      length: _View.values.length,
      initialIndex: widget.details ? _View.entries.index : 0,
    )..addListener(_changeTab);
    _load(widget.initial);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _changeTab() {
    if (_tabs.indexIsChanging) {
      _top();
      setState(() {});
    }
  }

  bool _allowed([String? permission]) {
    if (!mounted || !identical(ref.read(financeApiProvider), widget.api)) {
      return false;
    }
    final rights = ref.read(permissionStateProvider);
    return rights.hasPermission('finance.read') &&
        (permission == null || rights.hasPermission(permission));
  }

  void _failed(Object error) {
    final status = error is DioException ? error.response?.statusCode : null;
    setState(() {
      if (status == 401 || status == 403) {
        _report = null;
        _selectedEntry = null;
      }
      _stale = status == 409 || (_stale && _report != null);
      _error = switch (status) {
        413 =>
          'Слишком много данных для выгрузки. Сократите период или уточните фильтры.',
        409 => 'Данные изменились. Обновите отчёт перед продолжением.',
        _ => financeError(error),
      };
    });
    _top();
  }

  Future<void> _load(_Json query, {bool append = false}) async {
    if (_busy || !_allowed()) return;
    final previous = _report;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.get(
        '/reports',
        query: {
          ...query,
          if (append) 'snapshot': previous!.snapshot,
          if (append) 'offset': previous!.rows.length,
        },
      );
      if (!_allowed()) return;
      final data = _Report(result as _Json, query);
      if (previous != null && data.organisationId != previous.organisationId) {
        setState(() {
          _report = null;
          _error = 'Организация изменилась. Откройте отчёты заново.';
        });
        return;
      }
      if (append) {
        if (previous == null ||
            data.snapshot != previous.snapshot ||
            data.totals.count != previous.totals.count ||
            result['offset'] != previous.rows.length ||
            data.rows.isEmpty) {
          setState(() {
            _stale = true;
            _error = 'Список изменился. Обновите отчёт.';
          });
          _top();
          return;
        }
        data.rows.insertAll(0, previous.rows);
      } else {
        _top();
        _selectedEntry = null;
      }
      setState(() {
        _report = data;
        _stale = false;
      });
    } catch (error) {
      if (_allowed()) _failed(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _refresh() => _load(_report?.query ?? widget.initial);

  Future<void> _export(String extension) async {
    final report = _report;
    if (report == null || _busy || _stale || !_allowed('finance.export')) {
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
      if (!_allowed('finance.export') ||
          !mounted ||
          ModalRoute.isCurrentOf(context) != true) {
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
      if (mounted && _allowed('finance.export')) {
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
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(_Report report) async {
    if (_busy || !_allowed()) return;
    final query = await Navigator.of(context).push<_Json>(
      MaterialPageRoute(
        builder: (_) => _Scoped(widget.api, _FilterForm(report)),
      ),
    );
    if (mounted && query != null) _load(query);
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
      _tabs.animateTo(_View.entries.index);
      _top();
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
    final report = _report;
    final rights = ref.watch(permissionStateProvider);
    final view = _View.values[_tabs.index];
    final split =
        view == _View.entries &&
        MediaQuery.sizeOf(context).width >=
            MediaQuery.textScalerOf(context).scale(1024);
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Движение денег'),
        ),
        actions: [
          IconButton(
            tooltip: 'Годовые отчёты',
            onPressed: _busy ? null : () => Navigator.pushNamed(context, '/finance/year'),
            icon: const Icon(Icons.calendar_month_outlined),
          ),
          IconButton(
            tooltip: 'Обновить отчёт',
            onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          if (report != null && rights.hasPermission('finance.export'))
            PopupMenuButton<String>(
              tooltip: 'Выгрузить отчёт',
              icon: const Icon(Icons.file_download_outlined),
              enabled: !_busy && !_stale,
              onSelected: _export,
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'xlsx',
                  child: Text('XLSX · Все операции'),
                ),
                PopupMenuItem(value: 'pdf', child: Text('PDF · Сводка')),
              ],
            ),
        ],
        bottom: report == null
            ? null
            : TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.center,
                tabs: const [
                  Tab(text: 'Аналитика'),
                  Tab(text: 'Операции'),
                  Tab(text: 'Сверка'),
                ],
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
                                  apply: _load,
                                  edit: () => _edit(report),
                                ),
                              ),
                              if (view == _View.chart)
                                _Analytics(
                                  report,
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

class _Panel extends StatelessWidget {
  const _Panel({required this.children, this.title});
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                title!,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ...children,
        ],
      ),
    ),
  );
}
