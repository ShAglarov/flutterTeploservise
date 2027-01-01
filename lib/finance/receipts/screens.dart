import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart' show DioMediaType, FormData, MultipartFile;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../database/offline_identity.dart';
import '../../models/permission_key.dart';
import '../../repositories/offline_outbox_repository.dart';
import '../../screens/cashier_detail/cashier_receipt_dialog.dart';
import '../../screens/payment_documents_screen.dart';
import '../../screens/qr_payments/review_screen.dart';
import '../../screens/sync_queue_screen.dart';
import '../../services/base_api_service.dart'
    show tokenRefreshCoordinatorProvider;
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../widgets/private_document_viewer.dart';
import '../advances/assist_links.dart';
import '../cash_read_recovery.dart';
import '../finance_api.dart';
import '../finance_guide.dart';
import '../finance_sync.dart';
import '../finance_widgets.dart';
import 'payment_sources.dart';
import 'receipt_ui.dart';

part 'presentation.dart';
part 'shifts.dart';
part 'cash_year.dart';
part 'payments.dart';
part 'bank_proof.dart';
part 'payment_draft.dart';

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
      return _PaymentList(api, key: ObjectKey(api), showGuide: true);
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

Widget _unavailable([FinanceApi? api]) => Scaffold(
  appBar: AppBar(title: const Text('Касса')),
  body: api != null
      ? ListView(children: [FinanceSyncBar(api: api)])
      : const Center(
          child: Text('Проверьте выбранную организацию и права доступа.'),
        ),
);

// Вложенные маршруты (в том числе документы и диалоги) переживают замену
// родительского экрана в Navigator. Не показывать там прежние суммы.
Widget _inSession(FinanceApi api, Widget child) => Consumer(
  builder: (context, ref, _) {
    if (!identical(ref.watch(financeApiProvider), api)) return _unavailable();
    final sync = financeSyncFor(api);
    if (sync == null) return child;
    return ListenableBuilder(
      listenable: sync,
      child: child,
      builder: (_, page) => sync.denied ? _unavailable(api) : page!,
    );
  },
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
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        actionsOverflowButtonSpacing: 8,
        title: Text(label, style: Theme.of(context).textTheme.titleLarge),
        content: Text(summary),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Назад'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const _ButtonLabel(Icons.check_rounded, 'Подтвердить'),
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
    required this.api,
    required this.title,
    required this.load,
    required this.content,
    this.readKeys = const [],
    this.editPayment,
    this.loadFresh,
    this.verifyFirstRead = false,
    this.showVerifiedWhileRefreshing,
  });
  final FinanceApi api;
  final String title;
  final Future<dynamic> Function() load;
  // После возврата из формы нельзя подтверждать результат по снимку.
  final Future<dynamic> Function()? loadFresh;
  final bool verifyFirstRead;
  final bool Function(dynamic before, dynamic after)?
  showVerifiedWhileRefreshing;
  final Widget Function(dynamic data, VoidCallback reload) content;
  final _Row? editPayment;
  final Iterable<String> readKeys;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page>
    with FinanceLiveState<_Page>, CashReadRecovery<_Page> {
  dynamic data;
  bool loaded = false;
  bool changed = false;
  Object? error;
  Future<void>? running;
  bool again = false;
  bool hidden = false;
  bool deferred = false;
  bool requireFresh = false;
  bool showingVerified = false;
  bool recovered = false;
  int readId = 0;
  int loads = 0;
  int loadsWhenHidden = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload({bool verify = false}) {
    if (!mounted || financeSyncFor(widget.api)?.denied == true) return;
    if (verify && widget.loadFresh != null && !financeIsOffline(widget.api)) {
      requireFresh = true;
    }
    deferred = false;
    loads++;
    if (running != null && !recovered) {
      again = true;
      return;
    }
    recovered = false;
    running = _refresh(++readId);
  }

  Future<void> _refresh(int id) async {
    do {
      again = false;
      try {
        final row = widget.editPayment;
        final check = row != null && loaded && !financeIsOffline(widget.api);
        final fresh = requireFresh || (widget.verifyFirstRead && !loaded);
        requireFresh = false;
        final results = await Future.wait<dynamic>([
          fresh ? widget.loadFresh!() : widget.load(),
          if (check) widget.api.getFresh('$_paymentPath/${row['id']}'),
        ]);
        if (!mounted || id != readId) return;
        if (check) {
          final current = results.last as _Row;
          changed = _paymentChanged(row, current);
        }
        final before = data;
        data = results.first;
        loaded = true;
        error = null;
        // На возврате уже есть ответ сервера. Не удерживаем прежний
        // статус смены до конца запроса по следующему событию.
        if (again &&
            fresh &&
            before != null &&
            widget.showVerifiedWhileRefreshing?.call(before, data) == true) {
          final sync = financeSyncFor(widget.api);
          if (sync?.denied != true &&
              !financeIsOffline(widget.api) &&
              sync?.snapshotFor(widget.readKeys) == null) {
            setState(() => showingVerified = true);
          }
        }
      } catch (e) {
        if (!mounted || id != readId) return;
        error = e;
      }
    } while (again && financeSyncFor(widget.api)?.denied != true);
    running = null;
    if (mounted) setState(() => showingVerified = false);
  }

  void _live(bool reconnected) {
    recovered |= reconnected;
    // Фоновый список догоняет изменения после возврата, без повторного
    // чтения той же оплаты под формой или в открытом диалоге.
    if (hidden) {
      deferred = true;
      return;
    }
    reload();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasHidden = hidden;
    hidden = ModalRoute.isCurrentOf(context) == false;
    if (!wasHidden && hidden) loadsWhenHidden = loads;
    if (wasHidden && !hidden && financeSyncFor(widget.api) != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !hidden && (deferred || loads == loadsWhenHidden)) {
          reload();
        }
      });
    }
  }

  Future<bool> verify() async {
    if (deferred ||
        (financeSyncFor(widget.api) != null &&
            (widget.editPayment != null || widget.loadFresh != null))) {
      reload(verify: true);
    }
    final id = readId;
    if (running != null) {
      await running;
      // Обновлённый список мог убрать действие (например, кассу уже открыли).
      if (mounted) await WidgetsBinding.instance.endOfFrame;
    }
    return mounted &&
        id == readId &&
        !changed &&
        error == null &&
        financeSyncFor(widget.api)?.denied != true;
  }

  @override
  Widget build(BuildContext context) {
    final api = widget.api;
    watchCashReads(api, _live);
    Widget content;
    if (error != null) {
      content = ListView(
        padding: const EdgeInsets.all(14),
        children: [
          FinanceSyncBar(api: api),
          _Warning(financeError(error!), onRetry: reload),
        ],
      );
    } else if (!loaded) {
      content = const Center(child: CircularProgressIndicator());
    } else {
      content = _EditingStatus(
        changed: changed,
        checking: showingVerified,
        child: widget.content(data, () => reload(verify: true)),
      );
    }
    final sync = financeSyncFor(api);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: _toolbarHeight(context),
        title: _pageTitle(context, widget.title),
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
            child: sync == null
                ? content
                : ListenableBuilder(
                    listenable: sync,
                    child: content,
                    builder: (_, child) => sync.denied
                        ? ListView(children: [FinanceSyncBar(api: api)])
                        : child!,
                  ),
          ),
        ),
      ),
    );
  }
}

class _EditingStatus extends InheritedWidget {
  const _EditingStatus({
    required this.changed,
    required this.checking,
    required super.child,
  });
  final bool changed;
  final bool checking;

  static bool stale(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_EditingStatus>()?.changed ??
      false;

  static bool rechecking(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_EditingStatus>()?.checking ??
      false;

  @override
  bool updateShouldNotify(_EditingStatus oldWidget) =>
      changed != oldWidget.changed || checking != oldWidget.checking;
}

class _Warning extends StatelessWidget {
  const _Warning(this.message, {this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      elevation: 0,
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 20,
                  color: colors.onErrorContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(color: colors.onErrorContainer),
                  ),
                ),
              ],
            ),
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
    this.readKeys = const [],
    this.verify,
  });
  final FinanceApi api;
  final String label;
  final String summary;
  final bool enabled;
  final Future<void> Function() submit;
  final VoidCallback check;
  final Iterable<String> readKeys;
  final Future<void> Function()? verify;

  @override
  State<_Submit> createState() => _SubmitState();
}

class _SubmitState extends State<_Submit> {
  bool busy = false;
  String? error;

  bool get offline =>
      financeIsOffline(widget.api) ||
      financeSyncFor(widget.api)?.snapshotFor(
            context.findAncestorWidgetOfExactType<_Page>()?.readKeys ??
                widget.readKeys,
          ) !=
          null ||
      financeSyncFor(widget.api)?.denied == true;

  Future<void> _send() async {
    if (busy || offline) return;
    final page = context.findAncestorStateOfType<_PageState>();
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
      if (page != null && !await page.verify()) return;
      if (!mounted || offline) return;
      if (widget.verify != null && financeSyncFor(widget.api) != null) {
        await widget.verify!();
        if (!mounted || offline) return;
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || offline) return;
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
  Widget build(BuildContext context) {
    final sync = financeSyncFor(widget.api);
    final stale = _EditingStatus.stale(context);
    return sync == null
        ? _button(stale)
        : ListenableBuilder(
            listenable: sync,
            builder: (_, _) => _button(stale),
          );
  }

  Widget _button(bool stale) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (stale)
        const _Warning(
          'Оплата изменилась. Введённые данные сохранены на экране. Перед подтверждением заново откройте карточку.',
        ),
      if (offline)
        const ReceiptHint(
          'Подтвердить действие можно после подключения к серверу.',
          icon: Icons.cloud_off_outlined,
        ),
      if (error != null)
        _Warning(error!, onRetry: busy || offline ? null : widget.check),
      FilledButton(
        onPressed: !busy && !stale && !offline && widget.enabled ? _send : null,
        child: _ButtonLabel(
          busy ? Icons.hourglass_top_rounded : Icons.check_circle_outline,
          busy ? 'Проверяем…' : widget.label,
        ),
      ),
    ],
  );
}
