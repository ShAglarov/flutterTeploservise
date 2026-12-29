import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../utils/web_download.dart';
import '../finance_api.dart';
import '../finance_sync.dart';

part 'data.dart';
part 'preview.dart';

class ActivityReportScreen extends ConsumerWidget {
  const ActivityReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final org = ref.watch(currentOrganizationProvider);
    if (org == null ||
        !ref.watch(currentOrganizationFunctionProvider).hasUk ||
        !ref.watch(permissionStateProvider).hasPermission('finance.read')) {
      return _denied();
    }
    final api = ref.watch(financeApiProvider);
    final sync = financeSyncFor(api);
    Widget page() => _Page(api, org, key: ValueKey((api, org)));
    if (sync == null) return page();
    // Статус соединения и отзыв доступа могут прийти без события журнала.
    return ListenableBuilder(
      listenable: sync,
      builder: (_, _) => sync.denied ? _denied() : page(),
    );
  }
}

Widget _denied() => Scaffold(
  appBar: AppBar(title: const Text('Годовой отчёт')),
  body: const Center(child: Text('Нет доступа к финансовым отчётам.')),
);

class _Page extends ConsumerStatefulWidget {
  const _Page(this.api, this.org, {super.key});

  final FinanceApi api;
  final int org;

  @override
  ConsumerState<_Page> createState() => _PageState();
}

class _PageState extends ConsumerState<_Page> with FinanceLiveState<_Page> {
  int? _year, _defaultYear;
  _Report? _report;
  String? _error;
  bool _busy = false;
  bool _refreshPending = false;
  bool get _revoked => financeSyncFor(widget.api)?.denied ?? false;

  @override
  void initState() {
    super.initState();
    // Границы года и первоначальный выбор зависят от местной даты УК.
    _load(null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) != false && _refreshPending) {
      // Сначала даём меню года применить выбор и запустить свой запрос.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _refreshPending) _refresh();
      });
    }
  }

  Future<void> _refresh() async {
    if (_revoked) {
      setState(() {
        _refreshPending = false;
        _report = null;
      });
      return;
    }
    if (_busy || ModalRoute.isCurrentOf(context) == false) {
      _refreshPending = true;
      return;
    }
    await _load(_year);
  }

  void _finish() {
    if (!mounted) return;
    setState(() => _busy = false);
    if (_refreshPending) _refresh();
  }

  bool _allowed({bool export = false}) {
    if (!mounted ||
        _revoked ||
        (export && financeIsOffline(widget.api)) ||
        ref.read(currentOrganizationProvider) != widget.org ||
        !ref.read(currentOrganizationFunctionProvider).hasUk ||
        !identical(ref.read(financeApiProvider), widget.api)) {
      return false;
    }
    final rights = ref.read(permissionStateProvider);
    return rights.hasPermission('finance.read') &&
        (!export || rights.hasPermission('finance.export'));
  }

  Future<void> _load(int? year) async {
    if (_busy || !_allowed()) return;
    setState(() {
      _refreshPending = false;
      _year = year;
      _busy = true;
      _error = null;
    });
    try {
      // Первое открытие предыдущего года хранится под запросом без параметров.
      final explicit = financeIsOffline(widget.api) && year == _defaultYear
          ? null
          : year;
      final result = await widget.api.get(
        '/activity',
        query: {'year': ?explicit},
      );
      if (!_allowed()) return;
      final data = _Report(result as _Json);
      if (data.org != widget.org || (year != null && data.year != year)) {
        setState(() => _report = null);
        throw const FormatException();
      }
      setState(() {
        if (year == null) _defaultYear = data.year;
        _year = data.year;
        _report = data;
      });
    } catch (error) {
      if (!_allowed()) return;
      final status = error is DioException ? error.response?.statusCode : null;
      setState(() {
        if (status == 401 || status == 403) {
          _report = null;
          _refreshPending = false;
        }
        final previous = _report;
        if (previous != null && previous.year != year) {
          _year = previous.year;
          _error =
              'Не удалось открыть $year год. Показан ${previous.year} год.';
        } else {
          _error = financeError(error);
        }
      });
    } finally {
      _finish();
    }
  }

  Future<void> _save() async {
    final data = _report;
    if (data == null || _busy || !_allowed(export: true)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var saving = false;
    try {
      final bytes = await widget.api.bytes(
        '/activity/export/pdf',
        query: {'year': data.year, 'snapshot': data.snapshot},
      );
      if (!mounted ||
          !_allowed(export: true) ||
          ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      if (String.fromCharCodes(bytes.take(5)) != '%PDF-') {
        throw const FormatException();
      }
      final name = 'ФХД_${data.org}_${data.year}.pdf';
      saving = true;
      if (kIsWeb) {
        await triggerWebDownload(bytes, name, mimeType: 'application/pdf');
      } else {
        final saved = await FilePicker.saveFile(
          dialogTitle: 'Сохранить отчёт',
          fileName: name,
          type: FileType.custom,
          allowedExtensions: const ['pdf'],
          bytes: bytes,
        );
        if (saved == null) return;
      }
      if (mounted && _allowed(export: true)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(kIsWeb ? 'PDF передан браузеру.' : 'PDF сохранён.'),
          ),
        );
      }
    } catch (error) {
      if (!_allowed()) return;
      final status = error is DioException ? error.response?.statusCode : null;
      setState(() {
        if (status == 401 || status == 403 || status == 409) {
          _report = null;
          _refreshPending = false;
        }
        _error = switch (status) {
          409 => 'Данные изменились. Обновите отчёт перед выгрузкой.',
          _ => saving ? 'Не удалось сохранить PDF.' : financeError(error),
        };
      });
    } finally {
      _finish();
    }
  }

  @override
  Widget build(BuildContext context) {
    watchFinance(widget.api, _refresh);
    if (_revoked) return _denied();
    final data = _report;
    final canExport = ref
        .watch(permissionStateProvider)
        .hasPermission('finance.export');
    final status = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FinanceSyncBar(api: widget.api),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _load(_year),
                  child: const Text('Обновить'),
                ),
              ],
            ),
          ),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Годовой отчёт'),
        ),
        actions: [
          IconButton(
            tooltip: 'Обновить отчёт',
            onPressed: _busy ? null : () => _load(_year),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: data == null
                ? ListView(children: [status])
                : _Preview(
                    data,
                    status: status,
                    onYear: _busy ? null : _load,
                    canExport: canExport,
                    onSave: _busy || financeIsOffline(widget.api)
                        ? null
                        : _save,
                  ),
          ),
        ),
      ),
    );
  }
}
