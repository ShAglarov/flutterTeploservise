import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../utils/web_download.dart';
import '../finance_api.dart';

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
      return Scaffold(
        appBar: AppBar(title: const Text('Годовой отчёт')),
        body: const Center(child: Text('Нет доступа к финансовым отчётам.')),
      );
    }
    final api = ref.watch(financeApiProvider);
    return _Page(api, org, key: ValueKey((api, org)));
  }
}

class _Page extends ConsumerStatefulWidget {
  const _Page(this.api, this.org, {super.key});

  final FinanceApi api;
  final int org;

  @override
  ConsumerState<_Page> createState() => _PageState();
}

class _PageState extends ConsumerState<_Page> {
  int? _year;
  _Report? _report;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Границы года и первоначальный выбор зависят от местной даты УК.
    _load(null);
  }

  bool _allowed({bool export = false}) {
    if (!mounted ||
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
      _year = year;
      _report = null;
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.get('/activity', query: {'year': ?year});
      if (!_allowed()) return;
      final data = _Report(result as _Json);
      if (data.org != widget.org || (year != null && data.year != year)) {
        throw const FormatException();
      }
      setState(() {
        _year = data.year;
        _report = data;
      });
    } catch (error) {
      if (_allowed()) setState(() => _error = financeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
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
        if (status == 401 || status == 403 || status == 409) _report = null;
        _error = switch (status) {
          409 => 'Данные изменились. Обновите отчёт перед выгрузкой.',
          _ => saving ? 'Не удалось сохранить PDF.' : financeError(error),
        };
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _report;
    final canExport = ref
        .watch(permissionStateProvider)
        .hasPermission('finance.export');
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
            child: Column(
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        TextButton(
                          onPressed: _busy ? null : () => _load(_year),
                          child: const Text('Обновить'),
                        ),
                      ],
                    ),
                  ),
                if (data != null)
                  Expanded(
                    child: _Preview(
                      data,
                      onYear: _busy ? null : _load,
                      canExport: canExport,
                      onSave: _busy ? null : _save,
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
