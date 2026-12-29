import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart' show DioMediaType, FormData, MultipartFile;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../models/permission_key.dart';
import '../../repositories/offline_outbox_repository.dart';
import '../../screens/cashier_detail/cashier_receipt_dialog.dart';
import '../../screens/sync_queue_screen.dart';
import '../../services/permission_service.dart';
import '../../widgets/private_document_viewer.dart';
import '../finance_api.dart';
import 'payment_sources.dart';

part 'shifts.dart';
part 'payments.dart';
part 'bank_proof.dart';

typedef _Row = Map<String, dynamic>;
List<_Row> _rows(dynamic value) => (value as List? ?? []).cast<_Row>();

// Сервер передаёт местное время организации с UTC-смещением. DateTime.parse
// с offset перевёл бы его в UTC или в часовой пояс устройства.
String _stamp(dynamic value) {
  if (value == null) return '—';
  final date = value.toString();
  final parts = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}:\d{2}))?',
  ).firstMatch(date);
  if (parts == null) return date;
  return '${parts[3]}.${parts[2]}.${parts[1]}${parts[4] == null ? '' : ' · ${parts[4]}'}';
}

class CashShiftsScreen extends ConsumerWidget {
  const CashShiftsScreen({super.key, this.shiftId});
  final int? shiftId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(financeApiProvider);
    final permissions = ref.watch(permissionStateProvider);
    if ([
      'finance.cashier',
      'finance.reconcile',
      'finance.read',
    ].any(permissions.hasPermission)) {
      if (shiftId case final int id) {
        return KeyedSubtree(
          key: ValueKey((api, id)),
          child: _ShiftDetail(api, id, null),
        );
      }
      return _ShiftList(api, key: ObjectKey(api));
    }
    if (permissions.hasPermission('finance.correct')) {
      return _PaymentList(api, key: ObjectKey(api));
    }
    return _unavailable();
  }
}

class CashReceiptScreen extends ConsumerStatefulWidget {
  const CashReceiptScreen({super.key, required this.paymentId});
  final int paymentId;

  @override
  ConsumerState<CashReceiptScreen> createState() => _CashReceiptScreenState();
}

class _CashReceiptScreenState extends ConsumerState<CashReceiptScreen> {
  late final FinanceApi api = ref.read(financeApiProvider);

  @override
  Widget build(BuildContext context) {
    if (!identical(api, ref.watch(financeApiProvider))) return _unavailable();
    final permissions = ref.watch(permissionStateProvider);
    if (![
      'finance.cashier',
      'finance.reconcile',
      'finance.read',
      'finance.correct',
    ].any(permissions.hasPermission)) {
      return _unavailable();
    }
    return _PaymentDetail(
      api,
      widget.paymentId,
      key: ValueKey(widget.paymentId),
    );
  }
}

Widget _unavailable() => Scaffold(
  appBar: AppBar(title: const Text('Касса')),
  body: const Center(
    child: Text('Проверьте выбранную организацию и права доступа.'),
  ),
);

// Вложенные маршруты (в том числе документы и диалоги) переживают замену
// родительского экрана в Navigator. Не показывать там прежние суммы.
Widget _inSession(FinanceApi api, Widget child) => Consumer(
  builder: (context, ref, _) =>
      identical(ref.watch(financeApiProvider), api) ? child : _unavailable(),
);

Future<void> _open(BuildContext context, FinanceApi api, Widget page) =>
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => _inSession(api, page)));

Future<bool> _confirm(
  BuildContext context,
  FinanceApi api,
  String label,
  String summary,
) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (dialog) => _inSession(
      api,
      AlertDialog(
        scrollable: true,
        title: Text(label),
        content: Text(summary),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Назад'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Подтвердить'),
          ),
        ],
      ),
    ),
  );
  return answer == true;
}

class _Page extends StatefulWidget {
  const _Page({
    super.key,
    required this.title,
    required this.load,
    required this.content,
  });
  final String title;
  final Future<dynamic> Function() load;
  final Widget Function(dynamic data, VoidCallback reload) content;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  late Future<dynamic> result = widget.load();
  void reload() {
    if (!mounted) return;
    final request = widget.load();
    setState(() {
      result = request;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            onPressed: reload,
            icon: const Icon(Icons.refresh),
            tooltip: 'Обновить',
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: FutureBuilder<dynamic>(
              future: result,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: _Warning(
                      financeError(snapshot.error!),
                      onRetry: reload,
                    ),
                  );
                }
                return widget.content(snapshot.data, reload);
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning(this.message, {this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message, style: TextStyle(color: colors.onErrorContainer)),
            if (onRetry != null)
              TextButton(
                onPressed: onRetry,
                child: const Text('Проверить результат'),
              ),
          ],
        ),
      ),
    );
  }
}

// Финансовые действия не попадают в offline_outbox. После потери ответа
// сверяем карточку на сервере, а не переотправляем POST автоматически.
class _Submit extends StatefulWidget {
  const _Submit(
    this.api,
    this.label, {
    required this.summary,
    required this.submit,
    required this.check,
    this.enabled = true,
  });
  final FinanceApi api;
  final String label;
  final String summary;
  final bool enabled;
  final Future<void> Function() submit;
  final VoidCallback check;

  @override
  State<_Submit> createState() => _SubmitState();
}

class _SubmitState extends State<_Submit> {
  bool busy = false;
  String? error;

  Future<void> _send() async {
    if (busy) return;
    final summary = widget.summary;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!await _confirm(context, widget.api, widget.label, summary) ||
          !mounted) {
        return;
      }
      if (!widget.enabled || widget.summary != summary) {
        setState(
          () => error =
              'Данные изменились. Проверьте сумму и очередь устройства.',
        );
        return;
      }
      await widget.submit();
    } catch (e) {
      if (mounted) setState(() => error = financeError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (error != null) _Warning(error!, onRetry: widget.check),
      FilledButton(
        onPressed: !busy && widget.enabled ? _send : null,
        child: Text(
          busy ? 'Проверяем…' : widget.label,
          textAlign: TextAlign.center,
        ),
      ),
    ],
  );
}

Widget _amount(String label, int? cents, {bool bold = false}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: Text(label)),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          cents == null ? 'Остаток не задан' : formatMoney(cents),
          textAlign: TextAlign.end,
          style: TextStyle(
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    ],
  ),
);

Widget _heading(BuildContext context, String label) => Padding(
  padding: const EdgeInsets.only(top: 14, bottom: 8),
  child: Text(label, style: Theme.of(context).textTheme.titleMedium),
);

Widget _choices(
  String label,
  List<_Row> rows,
  int? selected,
  ValueChanged<int?> onChanged,
) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(label),
    Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final item in rows)
          ChoiceChip(
            label: Text('${item['name']}', maxLines: 3),
            selected: item['id'] == selected,
            onSelected: (active) => onChanged(active ? item['id'] : null),
          ),
      ],
    ),
  ],
);
