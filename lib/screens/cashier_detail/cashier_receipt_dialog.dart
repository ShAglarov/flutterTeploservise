import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../finance/receipts/payment_reversal.dart';
import '../../finance/receipts/payment_sources.dart';
import '../../models/cashier_detail_models.dart';
import '../../models/permission_key.dart';
import '../../providers/connectivity_provider.dart';
import '../../services/cashier_service.dart';
import '../../services/file_export_helper.dart';
import '../../services/offline_cache_store.dart';
import '../../services/permission_service.dart';
import '../../services/print_service.dart';
import '../../services/receipt_pdf_generator.dart';
import '../../services/realtime_event_bus.dart';
import '../../utils/realtime_screen_mixin.dart';
import '../../utils/app_theme.dart';
import '../../utils/detailed_receipt.dart';
import '../../utils/error_message_mapper.dart';
import '../../utils/money_format.dart';
import '../../utils/network_errors.dart';
import '../../widgets/bank_qr_image.dart';
import '../../widgets/ios_ui.dart';
import '../../widgets/print_preview_pane.dart';
import '../../widgets/printer_selector_bar.dart';
import '../qr_payments/invoice_status.dart';

final receiptPdfExporterProvider = Provider<PdfFallbackExporter>(
  (ref) => FileExportHelper.exportBytes,
);

/// Диалог выдачи и печати чека об оплате:
/// - 7 шаблонов экономии бумаги (`1/4 А4`, `1/2 А4`, `2 копии 1/2`, `2 копии А4`, `А4`, `80 мм`, `58 мм`);
/// - интерактивный выбор сектора на листе А4 (`1/2/3/4` или `1/2`) + автосдвиг сектора;
/// - линии отреза;
/// - явная детализация оплаченных месяцев, переплаты/аванса и сальдо после оплаты;
/// - выбор принтера (`PrinterSelectorBar`) + WYSIWYG-превью (`PrintPreviewPane`);
/// - прямая печать / AirPrint / браузер + «Сохранить PDF» с `busy`-локом.
class CashierReceiptDialog extends ConsumerStatefulWidget {
  final int docId;
  final String? initialTxGroupId;
  final int? initialOperationId;
  final String? latestPaymentTxGroupId;
  final int? latestPaymentOperationId;
  final ReceiptDataModel? preloadedData;
  final CashierDocumentDetails? fallbackDetails;
  final bool hasPendingOfflinePayments;
  final bool fromFinance;
  final VoidCallback? onBankPayment;

  const CashierReceiptDialog({
    super.key,
    required this.docId,
    this.initialTxGroupId,
    this.initialOperationId,
    this.latestPaymentTxGroupId,
    this.latestPaymentOperationId,
    this.preloadedData,
    this.fallbackDetails,
    this.hasPendingOfflinePayments = false,
    this.fromFinance = false,
    this.onBankPayment,
  });

  @override
  ConsumerState<CashierReceiptDialog> createState() =>
      _CashierReceiptDialogState();
}

class _CashierReceiptDialogState extends ConsumerState<CashierReceiptDialog>
    with RealtimeScreenMixin<CashierReceiptDialog> {
  late final (int?, int) _session;
  int _request = 0;
  bool _removed = false;
  bool _accessLost = false;
  bool get _blocked => _removed || _accessLost;
  ReceiptDataModel? _data;
  String? _invalidatedReference;
  bool _loading = true;
  bool _remoteOnly = false;
  Timer? _receiptRetry;
  String? _error;
  bool _busy = false;
  String? _busyAction; // 'print' | 'save'
  late String _scopeMode; // 'operation' | 'document'
  int _mobileTab = 0; // 0 = Чек (читаемый бланк), 1 = Настройки печати

  PrintPreferences _prefs = const PrintPreferences();
  ReceiptDisplayStyle _activeStyle = ReceiptDisplayStyle.detailed;
  Printer? _selectedPrinter;
  final TextEditingController _cashierCtrl = TextEditingController();

  CashierDocumentDetails? get _details =>
      widget.fallbackDetails?.id == widget.docId ? widget.fallbackDetails : null;

  bool get _showPaymentLink => !widget.fromFinance && !_loading &&
      _data?.receiptScope == 'operation' && _data?.paymentId != null &&
      _data?.isOfflineReceipt != true;

  Widget _invoiceStatus() {
    final receipt = _data;
    final details = _details;
    if (!_loading && !_blocked && _error == null && receipt != null &&
        receipt.docId == widget.docId && receipt.totalDebt >= 0.005 &&
        receipt.qrReference == null && ModalRoute.isCurrentOf(context) != false) {
      final message = receipt.qrString?.isNotEmpty == true
          ? 'Сверка по QR отключена. Проверьте поступление в выписке вручную.'
          : receipt.qrError;
      if (message != null && message.isNotEmpty) {
        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 88),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
        );
      }
    }
    if (_loading || _blocked || _error != null || receipt == null ||
        receipt.isOfflineReceipt || receipt.qrReference == null ||
        receipt.docId != widget.docId || receipt.totalDebt < 0.005 ||
        details == null || details.accountId == null ||
        details.accountNumber == null || details.accountNumber != receipt.accountNumber ||
        ModalRoute.isCurrentOf(context) == false) {
      return const SizedBox.shrink();
    }
    final awaitingReview = receipt.qrString?.isNotEmpty != true;
    return QrInvoiceStatus(
      key: ValueKey((receipt.qrReference, awaitingReview)),
      awaitingReview: awaitingReview,
      documentId: widget.docId,
      accountId: details.accountId!,
      account: details.accountNumber!,
      debtKopecks: (receipt.totalDebt * 100).round(),
      reference: receipt.qrReference!,
      onInvalidated: () {
        if (_loading || _data != receipt) return;
        _invalidatedReference = receipt.qrReference;
        _loadReceipt(remote: true);
      },
      onRejected: (message) {
        if (!_loading && _data == receipt) {
          setState(() {
            ++_request;
            _data = null;
            _error = message;
          });
        }
      },
      onPaid: () {
        if (_loading || _data != receipt) return;
        _invalidatedReference = receipt.qrReference;
        widget.onBankPayment?.call();
        _loadReceipt(remote: true);
      },
    );
  }

  bool get _hasExplicitOperation =>
      widget.initialTxGroupId != null || widget.initialOperationId != null;

  bool get _hasLatestPayment =>
      widget.latestPaymentTxGroupId != null || widget.latestPaymentOperationId != null;

  bool get _canSwitchScope => _hasExplicitOperation || _hasLatestPayment;

  String? get _activeTxGroupId =>
      _hasExplicitOperation ? widget.initialTxGroupId : widget.latestPaymentTxGroupId;

  int? get _activeOperationId =>
      _hasExplicitOperation ? widget.initialOperationId : widget.latestPaymentOperationId;

  String get _initialMode =>
      _hasExplicitOperation || widget.preloadedData?.receiptScope == 'operation'
          ? 'operation' : 'document';

  ReceiptRequest get _selection => (
    docId: widget.docId,
    txGroupId: _scopeMode == 'operation'
        ? (_canSwitchScope ? _activeTxGroupId : widget.preloadedData?.txGroupId)
        : null,
    operationId: _scopeMode == 'operation'
        ? (_canSwitchScope ? _activeOperationId : widget.preloadedData?.operationId)
        : null,
  );

  bool _isCurrent(int request) => mounted && !_blocked && request == _request &&
      ref.read(cashierSessionProvider) == _session;

  ReceiptDataModel? get _effectiveData {
    final d = _data;
    if (d == null) return null;
    final localCashier = _cashierCtrl.text.trim();
    if (localCashier.isNotEmpty) {
      return d.copyWithCashierName(localCashier);
    }
    return d;
  }

  @override
  void initState() {
    super.initState();
    _session = ref.read(cashierSessionProvider);
    // По кнопке «Выдать чек» по документу (!_hasExplicitOperation) всегда
    // открываем сводный чек «Весь месяц» (все оплаченные услуги, напр.
    // Техобслуживание + ОДН), иначе последовательная оплата услуг по одной
    // обрезала чек до последней услуги (только ОДН).
    // Режим конкретной операции открывается только при явном выборе операции.
    _scopeMode = _initialMode;
    ref.listenManual(permissionStateProvider, (before, rights) {
      if (!rights.hasPermission(PermissionKey.accountRead) &&
          (rights.isLoaded || before?.hasPermission(PermissionKey.accountRead) == true)) {
        _blockReceipt(accessLost: true);
      }
    }, fireImmediately: true);
    _loadPrintPrefs();
    _loadReceipt(preloaded: widget.preloadedData);
    subscribeRealtime(
      const {'payment_document', 'cashier_operation', 'receipt_reconcile',
        'org_requisites', 'organization', 'account', 'saved_location', 'receipt_template'},
      where: (event) {
        if (event.isBulkReload) return true;
        if (event.entityType == 'payment_document') return event.affectsId(widget.docId);
        final account = _details?.accountId;
        if (event.entityType == 'account' && account != null) return event.affectsId(account);
        final doc = event.entityData?['payment_document_id'] ?? event.changes?['payment_document_id'] ??
            (event.parentType == 'payment_document' ? event.parentId : null);
        return doc == null || doc.toString() == widget.docId.toString();
      },
      readsFromServer: true,
      onEvents: (events) {
        if (events.any((e) => e.action == RealtimeAction.delete &&
            e.entityType == 'payment_document' && e.affectsId(widget.docId))) {
          _blockReceipt(accessLost: false);
        } else if (!_blocked) {
          _loadReceipt(remote: true);
        }
      },
    );
  }

  void _blockReceipt({required bool accessLost}) {
    _receiptRetry?.cancel();
    ++_request;
    setState(() {
      if (accessLost) {
        _accessLost = true;
      } else {
        _removed = true;
      }
      _loading = false;
      _data = null;
      _error = _accessLost
          ? 'Нет доступа к чеку. Печать и сохранение недоступны.'
          : 'Документ удалён на другом устройстве. Печать недоступна.';
    });
  }

  @override
  void didUpdateWidget(CashierReceiptDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.docId != oldWidget.docId) {
      _removed = false;
      _invalidatedReference = null;
    }
    if (widget.docId != oldWidget.docId ||
        widget.initialTxGroupId != oldWidget.initialTxGroupId ||
        widget.initialOperationId != oldWidget.initialOperationId ||
        widget.latestPaymentTxGroupId != oldWidget.latestPaymentTxGroupId ||
        widget.latestPaymentOperationId != oldWidget.latestPaymentOperationId ||
        widget.preloadedData != oldWidget.preloadedData) {
      _scopeMode = _initialMode;
      _loadReceipt(preloaded: widget.preloadedData);
    } else if (_scopeMode == 'document' &&
        (widget.hasPendingOfflinePayments != oldWidget.hasPendingOfflinePayments ||
         widget.fallbackDetails != oldWidget.fallbackDetails)) {
      _loadReceipt();
    }
  }

  @override
  void dispose() {
    _receiptRetry?.cancel();
    _cashierCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPrintPrefs() async {
    final prefs = await ref.read(printServiceProvider).loadPreferences();
    if (mounted) {
      setState(() {
        _prefs = prefs;
        _activeStyle = prefs.receiptStyle;
        _cashierCtrl.text = prefs.receiptCashierName ?? '';
      });
    }
  }

  Future<void> _setActiveStyleAsDefault() async {
    final target = _activeStyle;
    await _updatePrefs(_prefs.copyWith(receiptStyle: target));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Стандарт «${target.label}» установлен по умолчанию'),
        backgroundColor: AppTheme.green(context),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<ReceiptDataModel> _monthFromDetails(CashierDocumentDetails details) async {
    final pending = widget.hasPendingOfflinePayments;
    Map<String, dynamic>? org;
    try {
      org = await ref.read(offlineCacheStoreProvider).getDefaultOrgRequisites();
    } catch (_) {
      // Реквизиты не обязательны для чека без платёжного QR.
    }
    return ReceiptDataModel.fromLocalDetails(
      details,
      orgRequisites: org,
      allowPaymentQr: false,
      isOfflinePending: pending,
    ).cachedReceipt;
  }

  Future<void> _loadReceipt({
    bool remote = false,
    ReceiptDataModel? preloaded,
    int retry = 0,
  }) async {
    if (_blocked || ref.read(cashierSessionProvider) != _session) return;
    _receiptRetry?.cancel();
    final request = ++_request;
    final key = _selection;
    var cached = false;
    final operation = _scopeMode == 'operation';
    final details = _details;
    final canUseMonth = !operation && !remote && details != null;
    final offline = ref.read(isOfflineProvider);
    setState(() {
      _data = null;
      _loading = true;
      _remoteOnly = remote;
      _error = null;
    });
    try {
      ReceiptDataModel result;
      // Отдельный заранее сформированный бланк без переключателя (старый
      // вызов) не содержит ключ операции. Перезапрашивать его как месяц нельзя.
      final standalone = preloaded != null && operation && !_canSwitchScope &&
          !key.isOperation && preloaded.docId == key.docId;
      if (preloaded != null) {
        result = preloaded;
      } else if (canUseMonth && (offline || widget.hasPendingOfflinePayments)) {
        result = await _monthFromDetails(details);
      } else {
        if (operation != key.isOperation) throw const FormatException();
        try {
          // OfflineCacheInterceptor ищет точную копию по пути и параметрам.
          // Сводные данные карточки допустимы только для режима «Весь месяц».
          result = await ref.read(cashierServiceProvider).getReceiptData(
            key.docId, txGroupId: key.txGroupId, operationId: key.operationId,
          );
        } catch (error) {
          if (!_isCurrent(request)) return;
          if (!canUseMonth || !isNetworkError(error)) rethrow;
          result = await _monthFromDetails(details);
        }
      }
      if (!_isCurrent(request) || key != _selection) return;
      final stale = result.qrReference != null &&
          result.qrReference == _invalidatedReference && result.qrString?.isNotEmpty == true;
      if ((!standalone && !key.matches(result)) || result.receiptScope != _scopeMode || stale) {
        throw const FormatException();
      }
      cached = result.isOfflineReceipt;
      if (remote && cached) throw const FormatException();
      final local = offline || ref.read(isOfflineProvider) || result.isOfflineReceipt;
      setState(() {
        _data = local ? result.cachedReceipt : result;
        _loading = false;
      });
    } catch (e) {
      if (!_isCurrent(request) || key != _selection) return;
      if (e is DioException && const {401, 403}.contains(e.response?.statusCode)) {
        _blockReceipt(accessLost: true);
        return;
      }
      setState(() {
        _data = null;
        _loading = false;
        _error = operation
            ? 'Чек выбранной оплаты недоступен. Повторите запрос при подключении.'
            : e is FormatException
                ? 'Чек устарел. Обновите данные перед печатью.'
                : ErrorMessageMapper.map(e);
      });
      // Зачисление уже могло пройти, а следующего события не будет.
      // Повторяем только GET того же чека. До свежего ответа печать закрыта.
      const delays = [1, 3, 8];
      final transient = cached || isNetworkError(e) ||
          (e is DioException && e.response?.statusCode == 499);
      if (remote && transient && retry < delays.length && !ref.read(isOfflineProvider)) {
        _receiptRetry = Timer(Duration(seconds: delays[retry]), () {
          if (!_isCurrent(request) || key != _selection || ref.read(isOfflineProvider) ||
              !ref.read(permissionStateProvider).hasPermission(PermissionKey.accountRead)) {
            return;
          }
          _loadReceipt(remote: true, retry: retry + 1);
        });
      }
    }
  }

  Widget _receiptError() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_error!, textAlign: TextAlign.center),
          if (!_blocked) ...[
            const SizedBox(height: 10),
            FilledButton.tonal(
              onPressed: () => _loadReceipt(remote: _remoteOnly),
              child: const Text('Повторить'),
            ),
            if (_scopeMode == 'operation' && _canSwitchScope)
              TextButton(
                onPressed: _busy ? null : () {
                  setState(() => _scopeMode = 'document');
                  _loadReceipt();
                },
                child: const Text('Открыть чек за весь месяц'),
              ),
          ],
        ],
      ),
    ),
  );

  Future<void> _updatePrefs(PrintPreferences next) async {
    setState(() => _prefs = next);
    await ref.read(printServiceProvider).savePreferences(next);
  }

  Future<Uint8List> _render(ReceiptDataModel data) => ReceiptPdfGenerator.generate(
    data: data,
    layout: _prefs.receiptLayout,
    style: _activeStyle,
    sector: _prefs.receiptSector,
    cutLines: _prefs.cutLines,
  );

  Future<void> _handlePrint() async {
    final activeData = _effectiveData;
    if (_busy || _loading || activeData == null || !_isCurrent(_request)) return;
    setState(() {
      _busy = true;
      _busyAction = 'print';
    });
    try {
      final request = _request;
      final bytes = await _render(activeData);
      if (!_isCurrent(request) || _data == null) return;
      final safeNum =
          activeData.receiptNumber.replaceAll(RegExp(r'[^\w\-а-яА-ЯёЁ]'), '_');
      final printSvc = ref.read(printServiceProvider);
      final result = await printSvc.printPdf(
        bytes: bytes,
        jobName: 'Чек_${activeData.receiptNumber}',
        fallbackFileName:
            'receipt_${safeNum}_${_activeStyle.code}_${_prefs.receiptLayout.code}.pdf',
        printer: _selectedPrinter,
        format: ReceiptPdfGenerator.pageFormatFor(_prefs.receiptLayout),
      );
      if (!mounted) return;
      if (result.isPrinted &&
          _prefs.autoAdvanceSector &&
          _prefs.receiptLayout.maxSectors > 1) {
        final nextSector =
            (_prefs.receiptSector % _prefs.receiptLayout.maxSectors) + 1;
        await _updatePrefs(_prefs.copyWith(receiptSector: nextSector));
      }
      if (!mounted) return;
      final bgColor = switch (result.outcome) {
        PrintOutcome.printed => AppTheme.green(context),
        PrintOutcome.openedInTab ||
        PrintOutcome.savedFallback ||
        PrintOutcome.cancelled =>
          AppTheme.orange(context),
        PrintOutcome.failed => AppTheme.red(context),
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: bgColor,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ErrorMessageMapper.map(
              e,
              fallback:
                  'Не удалось выполнить печать. Сохраните чек кнопкой «Сохранить PDF».',
            ),
          ),
          backgroundColor: AppTheme.red(context),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyAction = null;
        });
      }
    }
  }

  Future<void> _handleSavePdf() async {
    final activeData = _effectiveData;
    if (_busy || _loading || activeData == null || !_isCurrent(_request)) return;
    setState(() {
      _busy = true;
      _busyAction = 'save';
    });
    try {
      final request = _request;
      final bytes = await _render(activeData);
      if (!_isCurrent(request) || _data == null) return;
      final safeNum = activeData.receiptNumber.replaceAll(RegExp(r'[^\w\-а-яА-ЯёЁ]'), '_');
      final saved = await ref.read(receiptPdfExporterProvider)(
        bytes: bytes,
        fileName:
            'receipt_${safeNum}_${_activeStyle.code}_${_prefs.receiptLayout.code}.pdf',
        mimeType: 'application/pdf',
        subject: 'Чек ${activeData.receiptNumber}',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(saved != null ? 'PDF сохранён: $saved' : 'PDF-чек сформирован'),
          backgroundColor: AppTheme.green(context),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ошибка сохранения PDF: ${ErrorMessageMapper.map(e)}'),
          backgroundColor: AppTheme.red(context),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyAction = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(cashierSessionProvider) != _session) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final route = ModalRoute.of(context);
        if (route != null && route.isActive && !route.isFirst) {
          route.navigator?.removeRoute(route);
        }
      });
      return const SizedBox.shrink();
    }
    ref.listen<bool>(isOfflineProvider, (wasOffline, offline) {
      if (_blocked || ref.read(cashierSessionProvider) != _session) return;
      if (_loading) {
        // Запрос до обрыва может вернуть старый QR уже после оплаты.
        // Повтор меняет _request и сохраняет запрет на кэш после события.
        if (wasOffline == true && !offline) _loadReceipt(remote: _remoteOnly);
        return;
      }
      if (offline && _data != null && !_data!.isOfflineReceipt) {
        setState(() {
          ++_request;
          _data = _data!.cachedReceipt;
        });
      } else if (!offline && (_data?.isOfflineReceipt == true || _error != null)) {
        _loadReceipt(remote: _error != null && _remoteOnly);
      }
    });
    final size = MediaQuery.sizeOf(context);
    final isMobile = size.width < 680;
    if (isMobile) {
      return _buildMobileDialog(context);
    }

    final isWide = size.width >= 860;
    final dialogW = (size.width - 28).clamp(320.0, 1080.0);
    final dialogH = (size.height - 48).clamp(460.0, 800.0);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: SizedBox(
        width: dialogW,
        height: dialogH,
        child: Column(
          children: [
            // Шапка диалога
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
              child: Row(
                children: [
                  IosSquircleIcon(
                    icon: Icons.receipt_long_rounded,
                    color: AppTheme.green(context),
                    size: 32,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _data != null
                              ? 'Чек ${_data!.receiptNumber}'
                              : 'Печать чека об оплате',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${_activeStyle.label} · ${_prefs.receiptLayout.subtitle}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Theme.of(context).colorScheme.onSurface.withAlpha(150),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_canSwitchScope && !_blocked)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: SegmentedButton<String>(
                        key: const Key('receipt_scope_toggle'),
                        segments: [
                          const ButtonSegment(
                            value: 'document',
                            label: Text('Весь месяц', style: TextStyle(fontSize: 11.5)),
                          ),
                          ButtonSegment(
                            value: 'operation',
                            label: Text(
                              _hasExplicitOperation ? 'Оплата' : 'Последняя оплата',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                        selected: {_scopeMode},
                        onSelectionChanged: _busy
                            ? null
                            : (s) {
                                setState(() => _scopeMode = s.first);
                                _loadReceipt();
                              },
                      ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            _invoiceStatus(),
            if (_showPaymentLink) CashPaymentLink(paymentId: _data!.paymentId!),
            // Содержимое
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? _receiptError()
                      : isWide
                          ? Row(
                              children: [
                                SizedBox(
                                  width: 400,
                                  child: SingleChildScrollView(
                                    padding: const EdgeInsets.all(14),
                                    child: _buildControlsColumn(context),
                                  ),
                                ),
                                const VerticalDivider(width: 1),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: _buildPreviewArea(context),
                                  ),
                                ),
                              ],
                            )
                          : SingleChildScrollView(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildControlsColumn(context),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    height: 360,
                                    child: _buildPreviewArea(context),
                                  ),
                                ],
                              ),
                            ),
            ),

            // Нижняя панель кнопок
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    key: const Key('receipt_save_pdf_btn'),
                    onPressed: (_busy || _loading || _data == null) ? null : _handleSavePdf,
                    icon: _busy && _busyAction == 'save'
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, size: 18),
                    label: const Text('Сохранить PDF'),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    key: const Key('receipt_print_btn'),
                    onPressed: (_busy || _loading || _data == null) ? null : _handlePrint,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.green(context),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    icon: _busy && _busyAction == 'print'
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.print_rounded, size: 18),
                    label: const Text('Печать', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileDialog(BuildContext context) {
    final activeData = _effectiveData;
    final accent = AppTheme.accent(context);
    final surface = Theme.of(context).colorScheme.surface;

    return Dialog(
      key: const Key('mobile_receipt_dialog'),
      insetPadding: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(),
      backgroundColor: surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Шапка (строка 1): иконка + заголовок + закрыть — никогда не сжимается по 1 букве
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
              child: Row(
                children: [
                  IosSquircleIcon(
                    icon: Icons.receipt_long_rounded,
                    color: AppTheme.green(context),
                    size: 30,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          activeData != null
                              ? '${activeData.totalPaid >= 0.005 ? 'Чек' : 'Квитанция'} ${activeData.receiptNumber}'
                              : 'Печать чека об оплате',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${_activeStyle.shortLabel} · ${_prefs.receiptLayout.label}'
                          '${_prefs.receiptLayout.maxSectors > 1 ? ' · сектор ${_prefs.receiptSector}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Theme.of(context).colorScheme.onSurface.withAlpha(155),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            _invoiceStatus(),
            if (_showPaymentLink) CashPaymentLink(paymentId: _data!.paymentId!),
            // Строка 2 (если есть переключение оплаты / месяца) — на всю ширину
            if (_canSwitchScope && !_blocked)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    key: const Key('receipt_scope_toggle'),
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    segments: [
                      const ButtonSegment(
                        value: 'document',
                        label: Text(
                          'Весь месяц',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      ButtonSegment(
                        value: 'operation',
                        label: Text(
                          _hasExplicitOperation ? 'Оплата' : 'Последняя оплата',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                    selected: {_scopeMode},
                    onSelectionChanged: _busy
                        ? null
                        : (s) {
                            setState(() => _scopeMode = s.first);
                            _loadReceipt();
                          },
                  ),
                ),
              ),

            // Строка 3: переключатель «Чек» / «Настройки печати»
            if (!_loading && _error == null && activeData != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<int>(
                    key: const Key('mobile_receipt_tab_toggle'),
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: 0,
                        icon: Icon(Icons.receipt_outlined, size: 16),
                        label: Text('Чек', style: TextStyle(fontSize: 12.5)),
                      ),
                      ButtonSegment(
                        value: 1,
                        icon: Icon(Icons.tune_rounded, size: 16),
                        label: Text('Настройки печати', style: TextStyle(fontSize: 12.5)),
                      ),
                    ],
                    selected: {_mobileTab},
                    onSelectionChanged: (s) => setState(() => _mobileTab = s.first),
                  ),
                ),
              ),

            const Divider(height: 1),

            // Основное содержимое
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? _receiptError()
                      : _mobileTab == 0
                          ? SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        for (final st in ReceiptDisplayStyle.values)
                                          Padding(
                                            padding: const EdgeInsets.only(right: 6),
                                            child: ChoiceChip(
                                              key: Key('mobile_receipt_style_${st.code}'),
                                              selected: _activeStyle == st,
                                              avatar: _prefs.receiptStyle == st
                                                  ? Icon(
                                                      Icons.star_rounded,
                                                      size: 14,
                                                      color: AppTheme.orange(context),
                                                    )
                                                  : null,
                                              label: Text(
                                                st.shortLabel,
                                                style: const TextStyle(fontSize: 11.5),
                                              ),
                                              visualDensity: VisualDensity.compact,
                                              onSelected: _busy
                                                  ? null
                                                  : (_) => setState(() => _activeStyle = st),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (_activeStyle != _prefs.receiptStyle) ...[
                                    const SizedBox(height: 6),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: TextButton.icon(
                                        key: const Key('mobile_receipt_style_set_default_btn'),
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          backgroundColor: accent.withAlpha(24),
                                        ),
                                        onPressed: _busy ? null : _setActiveStyleAsDefault,
                                        icon: const Icon(Icons.star_outline_rounded, size: 16),
                                        label: Text(
                                          'Сделать «${_activeStyle.shortLabel}» по умолчанию',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  _buildPartialOperationHint(context, activeData!),
                                  _acceptedBy(activeData),
                                  _buildMobileReadableReceiptSheet(context, activeData),
                                  _chargeDetails(activeData),
                                  const SizedBox(height: 10),
                                  InkWell(
                                    onTap: () => setState(() => _mobileTab = 1),
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTheme.subtleFill(context),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: AppTheme.glassBorder(context),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(Icons.tune_rounded, size: 18, color: accent),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'Стандарт: ${_activeStyle.shortLabel} · ${_prefs.receiptLayout.label}'
                                              '${_prefs.receiptLayout.maxSectors > 1 ? ' · сектор ${_prefs.receiptSector}' : ''}'
                                              '${(activeData.cashierName ?? '').isNotEmpty ? ' · Для печати: ${activeData.cashierName}' : ''}',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            'Изменить',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: accent,
                                            ),
                                          ),
                                          Icon(
                                            Icons.chevron_right_rounded,
                                            size: 18,
                                            color: accent,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildControlsColumn(context),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    height: 380,
                                    child: _buildPreviewArea(context),
                                  ),
                                ],
                              ),
                            ),
            ),

            // Нижняя панель кнопок — 2 ровные крупные кнопки на всю ширину
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('receipt_save_pdf_btn'),
                      onPressed: (_busy || _loading || activeData == null) ? null : _handleSavePdf,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: _busy && _busyAction == 'save'
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download_rounded, size: 18),
                      label: const Text(
                        'Сохранить PDF',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('receipt_print_btn'),
                      onPressed: (_busy || _loading || activeData == null) ? null : _handlePrint,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.green(context),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: _busy && _busyAction == 'print'
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.print_rounded, size: 18),
                      label: const Text(
                        'Печать',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Крупный читаемый бланк чека для смартфонов (повторяет выбранный стандарт PDF).
  Widget _buildMobileReadableReceiptSheet(
    BuildContext context,
    ReceiptDataModel d,
  ) {
    final style = _activeStyle;
    final isCompactStyle = style == ReceiptDisplayStyle.compact;
    final isEpdStyle = style == ReceiptDisplayStyle.epd43;
    final isPd4Style = style == ReceiptDisplayStyle.pd4;
    final isKktStyle = style == ReceiptDisplayStyle.kkt54;
    final hasPayment = d.totalPaid >= 0.005;
    final titlePrefix = switch (style) {
      ReceiptDisplayStyle.epd43 => 'ПЛАТЁЖНЫЙ ДОКУМЕНТ (№ 43/ПР)',
      ReceiptDisplayStyle.pd4 =>
        hasPayment ? 'КВИТАНЦИЯ (ФОРМА ПД-4)' : 'ИЗВЕЩЕНИЕ (ФОРМА ПД-4)',
      ReceiptDisplayStyle.kkt54 =>
        hasPayment ? 'КАССОВЫЙ ЧЕК / ПРИХОД' : 'СЧЁТ-КВИТАНЦИЯ',
      ReceiptDisplayStyle.compact => hasPayment ? 'ЧЕК (КОМПАКТНЫЙ)' : 'КВИТАНЦИЯ',
      ReceiptDisplayStyle.detailed => hasPayment ? 'ЧЕК' : 'КВИТАНЦИЯ',
    };
    final cashier = (d.cashierName ?? '').trim();
    final svcs = d.visibleServices;
    final bankParts = <String>[
      if ((d.org['bank_name'] ?? '').trim().isNotEmpty)
        'Банк: ${d.org['bank_name']!.trim()}',
      if ((d.org['bik'] ?? '').trim().isNotEmpty) 'БИК ${d.org['bik']!.trim()}',
      if ((d.org['account_number'] ?? '').trim().isNotEmpty)
        'Р/с ${d.org['account_number']!.trim()}',
      if ((d.org['corr_account'] ?? '').trim().isNotEmpty)
        'К/с ${d.org['corr_account']!.trim()}',
    ];

    const ink = Color(0xFF14171F);
    const muted = Color(0xFF5A6270);

    Widget sectionBar(String label) => Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFEEF4FB),
            border: Border.all(color: const Color(0xFF93C5FD)),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1D4ED8),
            ),
          ),
        );

    return Container(
      key: const Key('mobile_receipt_sheet'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isPd4Style || isEpdStyle ? 6 : 14),
        border: Border.all(
          color: (isPd4Style || isEpdStyle || isKktStyle)
              ? Colors.black54
              : Colors.grey.shade300,
          width: (isPd4Style || isEpdStyle) ? 1.2 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(18),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: DefaultTextStyle(
        style: const TextStyle(color: ink, fontSize: 13, height: 1.35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Организация
            Text(
              d.org['name']?.isNotEmpty == true
                  ? d.org['name']!
                  : 'Управляющая организация',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            if ((d.org['inn'] ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'ИНН ${d.org['inn']}'
                  '${(d.org['kpp'] ?? '').isNotEmpty ? ' / КПП ${d.org['kpp']}' : ''}'
                  '${(d.org['phone'] ?? '').isNotEmpty ? ' · ${d.org['phone']}' : ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11.5, color: muted),
                ),
              ),
            if (isKktStyle)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: DashedCutLine(axis: Axis.horizontal),
              )
            else
              const Divider(height: 16, color: Color(0xFFD9DEE7)),

            // Номер и дата
            Text(
              '$titlePrefix ${d.receiptNumber}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            Text(
              'Дата: ${formatDateRu(d.paymentDate ?? d.periodDate)}'
              '${isPd4Style ? ' · ГОСТ Р 56042-2014' : ''}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: muted),
            ),
            if (d.isOfflineReceipt) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.orange.shade400),
                ),
                child: Text(
                  d.offlineStamp,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.orange.shade900,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),

            if (isEpdStyle)
              sectionBar('Раздел 1. Сведения о плательщике и исполнителе'),

            // Банковский блок получателя (ПД-4)
            if (isPd4Style && bankParts.isNotEmpty) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F7FA),
                  border: Border.all(color: Colors.black38),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ПОЛУЧАТЕЛЬ ПЛАТЕЖА (ФОРМА ПД-4)',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(bankParts.join(' · '), style: const TextStyle(fontSize: 11.5)),
                    Text(
                      'Назначение: Оплата ЖКУ л/с ${d.accountNumber ?? '—'}',
                      style: const TextStyle(fontSize: 11.5, color: muted),
                    ),
                  ],
                ),
              ),
            ],

            // Абонент
            Text(
              'Л/С: ${d.accountNumber ?? '—'} · ${d.periodLabel}'
              '${d.area != null && d.area! > 0 ? ' · ${d.area!.toStringAsFixed(1)} м²' : ''}',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text('Плательщик: ${d.fio ?? '—'}'),
            if ((d.address ?? '').isNotEmpty)
              Text('Адрес: ${d.address!}', style: const TextStyle(fontSize: 12.5, color: muted)),
            if (cashier.isNotEmpty)
              Text('Кассир: $cashier', style: const TextStyle(fontSize: 12.5, color: muted)),

            if (isKktStyle)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: DashedCutLine(axis: Axis.horizontal),
              )
            else
              const Divider(height: 18, color: Color(0xFFD9DEE7)),

            if (isEpdStyle && svcs.any((s) => s.readings.isNotEmpty)) ...[
              sectionBar('Раздел 2. Показания приборов учёта'),
              for (final s in svcs)
                if (s.readings.isNotEmpty) Text(s.readings),
            ],
            if (isEpdStyle)
              sectionBar('Раздел 3. Расчёт размера платы по услугам'),

            // Услуги (адаптивно по выбранному стандарту)
            if (isCompactStyle) ...[
              Text(
                'Долг на начало: ${formatRubForUi(d.totalDebtStart)} · Начислено: ${formatRubForUi(d.totalCharged)}'
                '${d.totalRecalc.abs() >= 0.005 ? ' · Перерасчёт: ${formatRubForUi(d.totalRecalc, showSign: true)}' : ''}',
                style: const TextStyle(fontSize: 12, color: muted),
              ),
              if (svcs.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  '${d.targetedPayment ? 'По услуге' : 'Услуги'}: ${svcs.map((s) => s.label).join(', ')}',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ],
            ] else if (isKktStyle) ...[
              for (var idx = 0; idx < svcs.length; idx++) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${idx + 1}. ${svcs[idx].label}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      '= ${formatRubForUi(svcs[idx].paid >= 0.005 ? svcs[idx].paid : svcs[idx].debtEnd)}',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                Text(
                  '   1.000 x ${formatMoneyNumberForUi(svcs[idx].paid >= 0.005 ? svcs[idx].paid : svcs[idx].debtEnd)} · БЕЗ НДС',
                  style: const TextStyle(fontSize: 11, color: muted),
                ),
                const SizedBox(height: 4),
              ],
            ] else ...[
              for (final s in svcs) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        s.label,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      formatRubForUi(s.paid >= 0.005 ? s.paid : s.debtEnd),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Долг на начало: ${formatMoneyNumberForUi(s.debtStart)} · Начислено: ${formatMoneyNumberForUi(s.charged)}'
                  '${s.recalc.abs() >= 0.005 ? ' · Перерасчёт: ${formatMoneyNumberForUi(s.recalc, showSign: true)}' : ''}'
                  ' · Оплачено: ${formatMoneyNumberForUi(s.paid)}'
                  ' · Итого: ${formatMoneyNumberForUi(s.debtEnd)}',
                  style: const TextStyle(fontSize: 11.5, color: muted),
                ),
                const SizedBox(height: 6),
              ],
            ],

            if (isKktStyle)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: DashedCutLine(axis: Axis.horizontal),
              )
            else
              const Divider(height: 16, thickness: 1.2, color: Color(0xFFBFC6D4)),

            // Главный итог
            Row(
              children: [
                Expanded(
                  child: Text(
                    isKktStyle
                        ? (hasPayment ? 'ИТОГ (ПРИХОД):' : 'ИТОГ К ОПЛАТЕ:')
                        : (hasPayment
                            ? 'ИТОГО ОПЛАЧЕНО:'
                            : (d.totalDebt >= 0.005 ? 'ИТОГО К ОПЛАТЕ:' : 'ЗАДОЛЖЕННОСТИ НЕТ:')),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatRubForUi(
                    hasPayment
                        ? d.totalPaid
                        : (d.totalDebt >= 0.005 ? d.totalDebt : 0.0),
                  ),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: hasPayment
                        ? Colors.green.shade800
                        : (d.totalDebt >= 0.005 ? Colors.red.shade800 : Colors.green.shade800),
                  ),
                ),
              ],
            ),
            if (d.totalDebt < 0.005)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDF8F3),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: const Color(0xFF1E6F4E), width: 0.9),
                    ),
                    child: Text(
                      hasPayment ? 'ОПЛАЧЕНО · ДОЛГА НЕТ' : 'ДОЛГА НЕТ',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1E6F4E),
                      ),
                    ),
                  ),
                ),
              ),
            if (isKktStyle)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('СУММА БЕЗ НДС:', style: TextStyle(fontSize: 11.5, color: muted)),
                    Text(
                      formatRubForUi(hasPayment ? d.totalPaid : (d.totalDebt >= 0.005 ? d.totalDebt : 0.0)),
                      style: const TextStyle(fontSize: 11.5, color: muted),
                    ),
                  ],
                ),
              ),

            // Период оплаты: заголовок + помесячная расшифровка (+ авансом) + остаток переплаты
            if (d.effectivePaymentPeriodDisplay != null) ...[
              const SizedBox(height: 10),
              if (isEpdStyle)
                sectionBar('Раздел 4. Период оплаты, аванс и справочные сведения'),
              () {
                final ppd = d.effectivePaymentPeriodDisplay!;
                final showRows = !isCompactStyle && !isPd4Style;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (ppd.header.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: const BoxDecoration(
                            color: Color(0xFFEEF4FB),
                            border: Border(
                              left: BorderSide(color: Color(0xFF1D4ED8), width: 3),
                            ),
                          ),
                          child: RichText(
                            text: TextSpan(
                              style: const TextStyle(fontSize: 12.5, height: 1.35, color: ink),
                              children: [
                                const TextSpan(
                                  text: 'Период оплаты: ',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF1D4ED8),
                                  ),
                                ),
                                TextSpan(
                                  text: ppd.header,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (showRows && ppd.items.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      for (final m in ppd.items)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 3.5),
                          decoration: const BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: Color(0xFFE8ECF2), width: 0.7),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: RichText(
                                  text: TextSpan(
                                    style: const TextStyle(fontSize: 12.5, color: ink),
                                    children: [
                                      TextSpan(
                                        text: m.displayLabel,
                                        style: TextStyle(
                                          fontWeight: m.isAdvance
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                      ),
                                      if (m.isAdvance)
                                        TextSpan(
                                          text: ' (авансом)',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.teal.shade800,
                                          ),
                                        )
                                      else if (m.status == 'partial' &&
                                          m.remaining >= 0.005)
                                        TextSpan(
                                          text: ' (ост. ${formatRubForUi(m.remaining)})',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: muted,
                                          ),
                                        )
                                      else if (m.status == 'registry')
                                        const TextSpan(text: '')
                                      else if (m.note.isNotEmpty)
                                        TextSpan(
                                          text: ' (${m.note})',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: muted,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                formatRubForUi(m.amount),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ] else if (!showRows && ppd.items.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Закрыто периодов: ${ppd.items.length} мес.',
                        style: const TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                    if (ppd.hasOverpayment) ...[
                      const SizedBox(height: 8),
                      Container(
                        key: const Key('receipt_advance_box'),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF7F1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF8BD0B2)),
                        ),
                        child: Text(
                          ppd.overpaymentText!,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Colors.teal.shade900,
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              }(),
            ],

            // Перерасчёты
            if (d.recalcLines.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final rl in d.recalcLines)
                Text(
                  '${rl['label']} ${rl['value']}'.trim(),
                  style: const TextStyle(fontSize: 12.5),
                ),
            ],

            // Долг по периодам / услугам
            if (d.totalDebt >= 0.005 &&
                (d.debtBreakdown.isNotEmpty || d.debtPeriodLabel.isNotEmpty)) ...[
              const SizedBox(height: 8),
              Text(
                d.debtBreakdown.isNotEmpty &&
                        d.debtBreakdown.every((b) => b.kind == 'service')
                    ? 'Задолженность по услугам:'
                    : 'Задолженность за периоды:',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              if (d.debtBreakdown.isNotEmpty)
                for (final b in d.debtBreakdown)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '• ${b.displayLabel} — ${formatRubForUi(b.amount)}',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  )
              else
                Text(d.debtPeriodLabel, style: const TextStyle(fontSize: 12.5)),
            ],

            // Итоговое сальдо после оплаты (при наличии долга показываем всегда)
            if (hasPayment &&
                (d.totalDebt >= 0.005 ||
                    d.effectivePaymentPeriodDisplay == null ||
                    !d.effectivePaymentPeriodDisplay!.hasOverpayment)) ...[
              const SizedBox(height: 8),
              Text(
                d.totalDebt >= 0.005
                    ? (d.balanceAfterPayment?.label ??
                        'Остаток долга после оплаты: ${formatRubForUi(d.totalDebt)}')
                    : (d.effectivePaymentPeriodDisplay?.toShort != null &&
                            d.effectivePaymentPeriodDisplay!.items
                                .any((it) => it.isAdvance)
                        ? 'Задолженности нет · оплачено по ${d.effectivePaymentPeriodDisplay!.toShort} включительно'
                        : 'Задолженность погашена полностью (0,00\u00A0₽)'),
                key: const Key('receipt_balance_after_text'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: d.totalDebt >= 0.005
                      ? Colors.red.shade800
                      : Colors.green.shade800,
                ),
              ),
            ],

            if (d.penaltiesTotal >= 0.005) ...[
              const SizedBox(height: 4),
              Text(
                'Неустойки/пени (справочно): ${formatRubForUi(d.penaltiesTotal)}',
                style: const TextStyle(fontSize: 12, color: muted),
              ),
            ],

            // QR-код при наличии долга
            if (d.totalDebt >= 0.005 &&
                d.qrString != null &&
                d.qrString!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Center(
                child: Column(
                  children: [
                    BankQrImage.receipt(
                      text: d.qrString!,
                      base64Bytes: d.qrBytesBase64,
                      size: 164,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${hasPayment ? 'Остаток' : 'К оплате'}: ${formatRubForUi(d.totalDebt)}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    if (d.isOfflineReceipt)
                      const Text(
                        'QR создан без сети. Сверьте перевод с выпиской вручную.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                  ],
                ),
              ),
            ],

            // 3 информационных QR-кода (всегда, независимо от наличия задолженности)
            if (d.effectiveInfoQrs.isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildInfoQrsStrip(
                d,
                qrSize: 82,
                fs: 10.5,
                showHeading: true,
                widgetKey: const Key('receipt_info_qrs_strip'),
              ),
            ],

            // Банковские реквизиты / Подпись ПД-4 / Футер ККТ
            if (isPd4Style) ...[
              const SizedBox(height: 10),
              const Text(
                'Подпись плательщика ___________________',
                style: TextStyle(fontSize: 12, color: ink),
              ),
            ] else if (bankParts.isNotEmpty) ...[
              const Divider(height: 18, color: Color(0xFFE3E7EE)),
              Text(
                bankParts.join(' · '),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: muted),
              ),
            ],
            if (isKktStyle) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: DashedCutLine(axis: Axis.horizontal),
              ),
              const Text(
                'СПАСИБО ЗА СВОЕВРЕМЕННУЮ ОПЛАТУ!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: muted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // The actual operator is shown only in the app. A configurable print
  // signature must never change attribution or disclose a name on paper.
  Widget _acceptedBy(ReceiptDataModel data) {
    final label = data.acceptedBy?.label;
    if (label == null || label.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(label, key: const Key('receipt_accepted_by'),
          style: const TextStyle(fontWeight: FontWeight.w600)),
    );
  }

  Widget _buildPartialOperationHint(BuildContext context, ReceiptDataModel d) {
    if (d.receiptScope != 'operation' || !_canSwitchScope) {
      return const SizedBox.shrink();
    }
    final docPaid = d.documentTotalPaid ?? _details?.totals.paid ?? 0.0;
    if (docPaid <= d.totalPaid + 0.005) {
      return const SizedBox.shrink();
    }
    final orange = AppTheme.orange(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        key: const Key('receipt_partial_operation_banner'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: orange.withAlpha(22),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: orange.withAlpha(90)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: orange),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Показана 1 оплата (${formatRubForUi(d.totalPaid)}). '
                    'Всего за месяц оплачено ${formatRubForUi(docPaid)} (есть другие оплаченные услуги).',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('receipt_switch_to_full_month_btn'),
                style: TextButton.styleFrom(
                  foregroundColor: orange,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _busy
                    ? null
                    : () {
                        setState(() => _scopeMode = 'document');
                        _loadReceipt();
                      },
                child: const Text(
                  'Показать все услуги (Весь месяц)',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chargeDetails(ReceiptDataModel d) {
    final lines = d.visibleServices.where((s) => s.breakdown != null);
    if (lines.isEmpty) return const SizedBox.shrink();
    return IosGlassCard(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: ExpansionTile(
        key: const Key('receipt_charge_details'),
        tilePadding: EdgeInsets.zero,
        leading: const Icon(Icons.calculate_outlined),
        title: const Text('Как рассчитана плата'),
        childrenPadding: const EdgeInsets.only(bottom: 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final service in lines) ...[
            const Divider(),
            Text(service.label, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (service.readings.isNotEmpty) Text(service.readings),
            if (service.summary.isNotEmpty) Text(service.summary),
            if (service.formula.isNotEmpty) SelectableText(service.formula),
            if (service.recalc.abs() >= 0.005)
              Text('Перерасчёт ${formatRubForUi(service.recalc, showSign: true)}'),
          ],
        ],
      ),
    );
  }

  Widget _buildControlsColumn(BuildContext context) {
    final d = _effectiveData!;
    final services = d.visibleServices;
    final accent = AppTheme.accent(context);
    final green = AppTheme.green(context);
    final orange = AppTheme.orange(context);
    final detailedA4 = _activeStyle == ReceiptDisplayStyle.detailed &&
        !_prefs.receiptLayout.isThermal && MediaQuery.sizeOf(context).width >= 680;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildPartialOperationHint(context, d),
        _acceptedBy(d),
        _chargeDetails(d),
        // ── Блок оплаченных месяцев, переплаты и итогового сальдо ──
        Container(
          key: const Key('receipt_breakdown_card'),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppTheme.subtleFill(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.glassBorder(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      d.totalPaid >= 0.005
                          ? 'Оплачено: ${formatRubForUi(d.totalPaid)}'
                          : (d.totalDebt >= 0.005
                              ? 'К оплате: ${formatRubForUi(d.totalDebt)}'
                              : 'Оплачено: ${formatRubForUi(d.totalPaid)}'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: d.totalPaid >= 0.005
                            ? green
                            : (d.totalDebt >= 0.005 ? AppTheme.red(context) : green),
                      ),
                    ),
                  ),
                  if (d.isOfflineReceipt)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: orange.withAlpha(30),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Офлайн',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: orange),
                      ),
                    ),
                ],
              ),
              if (d.totalDebtStart.abs() >= 0.005 ||
                  d.totalCharged.abs() >= 0.005 ||
                  d.totalRecalc.abs() >= 0.005) ...[
                const SizedBox(height: 4),
                Text(
                  'Долг на начало: ${formatRubForUi(d.totalDebtStart)} · Начислено: ${formatRubForUi(d.totalCharged)}'
                  '${d.totalRecalc.abs() >= 0.005 ? ' · Перерасчёт: ${formatRubForUi(d.totalRecalc, showSign: true)}' : ''}',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurface.withAlpha(170),
                  ),
                ),
              ],
              if (services.isNotEmpty) ...[
                const SizedBox(height: 4),
                for (final s in services)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        formatRubForUi(d.totalPaid >= 0.005 ? s.paid : s.debtEnd),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
              ],
              if (d.effectivePaymentPeriodDisplay != null) ...[
                const SizedBox(height: 8),
                () {
                  final ppd = d.effectivePaymentPeriodDisplay!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (ppd.header.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: accent.withAlpha(20),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: accent.withAlpha(80)),
                          ),
                          child: Text(
                            'Период оплаты: ${ppd.header}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ),
                      for (final m in ppd.items)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '• ${m.displayLabel}'
                                  '${m.isAdvance ? ' (авансом)' : (m.status == 'partial' && m.remaining >= 0.005 ? ' (ост. ${formatRubForUi(m.remaining)})' : '')}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: m.isAdvance
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                formatRubForUi(m.amount),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (ppd.hasOverpayment) ...[
                        const SizedBox(height: 6),
                        Container(
                          key: const Key('receipt_advance_box'),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppTheme.systemMint.withAlpha(28),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.systemMint.withAlpha(110)),
                          ),
                          child: Text(
                            ppd.overpaymentText!,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ],
                  );
                }(),
              ],
              if (d.recalcLines.isNotEmpty) ...[
                const SizedBox(height: 6),
                for (final rl in d.recalcLines)
                  Text(
                    '${rl['label']} ${rl['value']}'.trim(),
                    style: const TextStyle(fontSize: 11.5),
                  ),
              ],
              if (d.totalDebt >= 0.005 &&
                  (d.debtBreakdown.isNotEmpty || d.debtPeriodLabel.isNotEmpty)) ...[
                const SizedBox(height: 6),
                Text(
                  d.debtBreakdown.isNotEmpty &&
                          d.debtBreakdown.every((b) => b.kind == 'service')
                      ? 'Задолженность по услугам:'
                      : 'Задолженность за периоды:',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
                if (d.debtBreakdown.isNotEmpty)
                  for (final b in d.debtBreakdown)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '• ${b.displayLabel}: ${formatRubForUi(b.amount)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    )
                else
                  Text(d.debtPeriodLabel, style: const TextStyle(fontSize: 12)),
              ],
              if (d.balanceAfterPayment != null) ...[
                const SizedBox(height: 6),
                Text(
                  d.totalDebt < 0.005
                      ? (d.effectivePaymentPeriodDisplay?.toShort != null &&
                              d.effectivePaymentPeriodDisplay!.items
                                  .any((it) => it.isAdvance)
                          ? 'Задолженность: 0,00\u00A0₽ · оплачено по ${d.effectivePaymentPeriodDisplay!.toShort}'
                          : 'Задолженность: 0,00\u00A0₽')
                      : d.balanceAfterPayment!.label,
                  key: const Key('receipt_balance_after_text'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── Выбор стандарта / стиля чека (5 вариантов + назначение по умолчанию) ──
        Row(
          children: [
            const Expanded(
              child: Text(
                'Стандарт отображения чека',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              _activeStyle.standardRef,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final style in ReceiptDisplayStyle.values)
              ChoiceChip(
                key: Key('receipt_style_${style.code}'),
                selected: _activeStyle == style,
                avatar: _prefs.receiptStyle == style
                    ? Icon(Icons.star_rounded, size: 14, color: orange)
                    : null,
                label: Text(style.label, style: const TextStyle(fontSize: 12)),
                visualDensity: VisualDensity.compact,
                onSelected: _busy
                    ? null
                    : (_) => setState(() => _activeStyle = style),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  detailedA4
                      ? 'Услуги, периоды оплаты, аванс и реквизиты. Шрифт увеличен.'
                      : _activeStyle.subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurface.withAlpha(155),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (_activeStyle == _prefs.receiptStyle)
                Container(
                  key: const Key('receipt_style_is_default_badge'),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: green.withAlpha(26),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: green.withAlpha(90)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.star_rounded, size: 13, color: green),
                      const SizedBox(width: 3),
                      Text(
                        'По умолчанию',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: green,
                        ),
                      ),
                    ],
                  ),
                )
              else
                FilledButton.tonalIcon(
                  key: const Key('receipt_style_set_default_btn'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  onPressed: _busy ? null : _setActiveStyleAsDefault,
                  icon: const Icon(Icons.star_outline_rounded, size: 14),
                  label: const Text('По умолчанию'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ── Выбор формата / шаблона (7 вариантов) ──
        const Text(
          'Формат печати (экономия бумаги)',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final layout in ReceiptPrintLayout.values)
              ChoiceChip(
                key: Key('receipt_layout_${layout.code}'),
                selected: _prefs.receiptLayout == layout,
                label: Text(layout.label, style: const TextStyle(fontSize: 12)),
                visualDensity: VisualDensity.compact,
                onSelected: _busy
                    ? null
                    : (_) {
                        final clamped = _prefs.receiptSector.clamp(1, layout.maxSectors);
                        _updatePrefs(_prefs.copyWith(
                          receiptLayout: layout,
                          receiptSector: clamped,
                        ));
                      },
              ),
          ],
        ),

        if (detailedA4)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Для крупной печати выберите «${ReceiptPrintLayout.a4Full.label}», '
              'для двух длинных чеков — «${ReceiptPrintLayout.a4TwoCopiesFull.label}». '
              'В окне печати укажите масштаб 100 %.',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),

        // ── Интерактивный селектор сектора на листе А4 ──
        if (_prefs.receiptLayout.maxSectors > 1) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Сектор на листе А4',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                'Сектор ${_prefs.receiptSector} из ${_prefs.receiptLayout.maxSectors}',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: accent),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _buildSectorSelectorGrid(context, accent),
          SwitchListTile.adaptive(
            key: const Key('receipt_auto_advance_switch'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Автосдвиг сектора после печати',
              style: TextStyle(fontSize: 12.5),
            ),
            subtitle: Text(
              _prefs.receiptLayout.maxSectors == 4
                  ? 'После печати переключится 1 → 2 → 3 → 4 → 1'
                  : 'После печати переключится 1 → 2 → 1',
              style: const TextStyle(fontSize: 11),
            ),
            value: _prefs.autoAdvanceSector,
            onChanged: (v) => _updatePrefs(_prefs.copyWith(autoAdvanceSector: v)),
          ),
        ],

        if (_prefs.receiptLayout.supportsCutLines)
          SwitchListTile.adaptive(
            key: const Key('receipt_cut_lines_switch'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Пунктирные линии отреза', style: TextStyle(fontSize: 12.5)),
            value: _prefs.cutLines,
            onChanged: (v) => _updatePrefs(_prefs.copyWith(cutLines: v)),
          ),

        const SizedBox(height: 10),
        TextField(
          key: const Key('receipt_cashier_name_field'),
          controller: _cashierCtrl,
          enabled: !_busy,
          style: const TextStyle(fontSize: 12.5),
          decoration: InputDecoration(
            isDense: true,
            labelText: 'ФИО кассира в чеке (необязательно)',
            hintText: (_data?.cashierName?.isNotEmpty == true)
                ? 'Из реквизитов: ${_data!.cashierName}'
                : 'Не указывать в чеке',
            helperText: 'Редактируется здесь или в «Настройки → Реквизиты организаций»',
            helperMaxLines: 2,
            prefixIcon: const Icon(Icons.badge_outlined, size: 18),
            suffixIcon: _cashierCtrl.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 16),
                    tooltip: 'Очистить',
                    onPressed: () {
                      _cashierCtrl.clear();
                      _updatePrefs(_prefs.copyWith(clearCashierName: true));
                    },
                  )
                : null,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
          onChanged: (v) {
            final trimmed = v.trim();
            _updatePrefs(
              trimmed.isEmpty
                  ? _prefs.copyWith(clearCashierName: true)
                  : _prefs.copyWith(receiptCashierName: trimmed),
            );
          },
        ),
        const SizedBox(height: 10),
        PrinterSelectorBar(
          selectedPrinterUrl: _prefs.defaultPrinterUrl,
          onPrinterSelected: (p) {
            _selectedPrinter = p;
            _updatePrefs(
              p == null
                  ? _prefs.copyWith(clearPrinter: true)
                  : _prefs.copyWith(defaultPrinterUrl: p.url, defaultPrinterName: p.name),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSectorSelectorGrid(BuildContext context, Color accent) {
    final maxS = _prefs.receiptLayout.maxSectors;
    if (maxS == 4) {
      return SizedBox(
        width: 150,
        child: GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 1.3,
          children: [
            for (var s = 1; s <= 4; s++) _sectorTile(s, 'Сектор $s', accent),
          ],
        ),
      );
    }
    return Row(
      children: [
        Expanded(child: _sectorTile(1, 'Верхняя 1/2 (сектор 1)', accent)),
        const SizedBox(width: 8),
        Expanded(child: _sectorTile(2, 'Нижняя 1/2 (сектор 2)', accent)),
      ],
    );
  }

  Widget _sectorTile(int sector, String label, Color accent) {
    final active = _prefs.receiptSector == sector;
    return InkWell(
      key: Key('receipt_sector_tile_$sector'),
      onTap: () => _updatePrefs(_prefs.copyWith(receiptSector: sector)),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? accent.withAlpha(36) : AppTheme.subtleFill(context),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? accent : AppTheme.glassBorder(context),
            width: active ? 1.5 : 0.8,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w800 : FontWeight.w500,
            color: active ? accent : null,
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewArea(BuildContext context) {
    final layout = _prefs.receiptLayout;
    final aspect = switch (layout) {
      ReceiptPrintLayout.thermal80 => 0.48,
      ReceiptPrintLayout.thermal58 => 0.40,
      _ => 210 / 297,
    };

    return PrintPreviewPane(
      aspectRatio: aspect,
      subtitle:
          'Стандарт: ${_activeStyle.label} · Макет: ${layout.label}${layout.maxSectors > 1 ? ' · сектор ${_prefs.receiptSector}' : ''}',
      sheetChild: _buildWysiwygSheet(_effectiveData!, layout),
    );
  }

  Widget _buildWysiwygSheet(ReceiptDataModel d, ReceiptPrintLayout layout) {
    final sector = _prefs.receiptSector.clamp(1, layout.maxSectors);
    final cut = _prefs.cutLines;

    if (layout == ReceiptPrintLayout.a4Quarter) {
      return Padding(
        padding: const EdgeInsets.all(6),
        child: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Expanded(child: sector == 1 ? _miniReceiptCard(d, compact: true) : _emptySectorPlaceholder(1)),
                      if (cut) const DashedCutLine(axis: Axis.vertical),
                      Expanded(child: sector == 2 ? _miniReceiptCard(d, compact: true) : _emptySectorPlaceholder(2)),
                    ],
                  ),
                ),
                if (cut) const DashedCutLine(axis: Axis.horizontal),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(child: sector == 3 ? _miniReceiptCard(d, compact: true) : _emptySectorPlaceholder(3)),
                      if (cut) const DashedCutLine(axis: Axis.vertical),
                      Expanded(child: sector == 4 ? _miniReceiptCard(d, compact: true) : _emptySectorPlaceholder(4)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (layout == ReceiptPrintLayout.a4Half) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Expanded(child: sector == 1 ? _miniReceiptCard(d, compact: false) : _emptySectorPlaceholder(1)),
            if (cut) const DashedCutLine(axis: Axis.horizontal),
            Expanded(child: sector == 2 ? _miniReceiptCard(d, compact: false) : _emptySectorPlaceholder(2)),
          ],
        ),
      );
    }

    if (layout == ReceiptPrintLayout.a4TwoCopiesHalf) {
      final pair = Row(
        children: [
          Expanded(child: _miniReceiptCard(d, compact: true, badge: 'Абоненту')),
          if (cut) const DashedCutLine(axis: Axis.vertical),
          Expanded(child: _miniReceiptCard(d, compact: true, badge: 'Кассиру')),
        ],
      );
      return Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          children: [
            Expanded(child: sector == 1 ? pair : _emptySectorPlaceholder(1)),
            if (cut) const DashedCutLine(axis: Axis.horizontal),
            Expanded(child: sector == 2 ? pair : _emptySectorPlaceholder(2)),
          ],
        ),
      );
    }

    if (layout == ReceiptPrintLayout.a4TwoCopiesFull) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Expanded(child: _miniReceiptCard(d, compact: false, badge: 'Абоненту')),
            if (cut) const DashedCutLine(axis: Axis.horizontal),
            Expanded(child: _miniReceiptCard(d, compact: false, badge: 'Кассиру')),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(10),
      child: _miniReceiptCard(d, compact: layout.isThermal),
    );
  }

  Widget _emptySectorPlaceholder(int s) {
    return Container(
      margin: const EdgeInsets.all(4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        'Чистая зона (сектор $s)',
        style: TextStyle(fontSize: 8, color: Colors.grey.shade400),
      ),
    );
  }

  Widget _miniReceiptCard(
    ReceiptDataModel d, {
    required bool compact,
    String? badge,
  }) {
    final style = _activeStyle;
    return switch (style) {
      ReceiptDisplayStyle.compact =>
        _miniCompactCard(d, compact: compact, badge: badge),
      ReceiptDisplayStyle.epd43 =>
        _miniEpd43Card(d, compact: compact, badge: badge),
      ReceiptDisplayStyle.pd4 =>
        _miniPd4Card(d, compact: compact, badge: badge),
      ReceiptDisplayStyle.kkt54 =>
        _miniKkt54Card(d, compact: compact, badge: badge),
      ReceiptDisplayStyle.detailed =>
        _prefs.receiptLayout.isThermal
            ? _miniDetailedCard(d, compact: compact, badge: badge)
            : _a4DetailedCard(d, compact: compact, badge: badge),
    };
  }

  /// Таблица услуг в WYSIWYG-превью (1-в-1 как в печатном PDF: Услуга | Долг на начало | Начислено | Оплачено | Итого).
  Widget _miniServicesTable(
    ReceiptDataModel d, {
    required bool compact,
    bool numbered = false,
    double? paperFontSize,
  }) {
    final svcs = d.visibleServices;
    if (svcs.isEmpty) return const SizedBox.shrink();

    final hasRecalc = svcs.any((s) => s.recalc.abs() >= 0.005) ||
        d.totalRecalc.abs() >= 0.005;
    final tableFs = paperFontSize ?? (compact
        ? (hasRecalc ? 4.8 : 5.2)
        : (hasRecalc ? 6.6 : 7.2));
    final padH = compact ? (paperFontSize == null ? 2.0 : 1.5) : 3.5;
    final padV = compact ? 1.3 : 2.2;

    final sumStart = svcs.fold<double>(0.0, (a, s) => a + s.debtStart);
    final sumCharged = svcs.fold<double>(0.0, (a, s) => a + s.charged);
    final sumRecalc = svcs.fold<double>(0.0, (a, s) => a + s.recalc);
    final sumPaid = svcs.fold<double>(0.0, (a, s) => a + s.paid);
    final sumEnd = d.overpayment >= 0.005 ? -d.overpayment : d.totalDebt;

    Widget cell(
      String text, {
      bool bold = false,
      TextAlign align = TextAlign.left,
      bool fitSingleLine = false,
    }) {
      final textWidget = Text(
        text,
        textAlign: align,
        softWrap: !fitSingleLine,
        maxLines: fitSingleLine ? 1 : (paperFontSize == null ? 2 : null),
        overflow: fitSingleLine || paperFontSize != null ? TextOverflow.visible : TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: tableFs,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          color: const Color(0xFF14171F),
          height: 1.15,
        ),
      );
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
        child: fitSingleLine
            ? FittedBox(
                fit: BoxFit.scaleDown,
                alignment: align == TextAlign.right
                    ? Alignment.centerRight
                    : (align == TextAlign.center
                        ? Alignment.center
                        : Alignment.centerLeft),
                child: textWidget,
              )
            : textWidget,
      );
    }

    final colWidths = <int, TableColumnWidth>{
      if (numbered) 0: const FlexColumnWidth(0.5),
      (numbered ? 1 : 0): FlexColumnWidth(hasRecalc ? 2.15 : 2.35),
      (numbered ? 2 : 1): const FlexColumnWidth(1.75),
      (numbered ? 3 : 2): const FlexColumnWidth(1.75),
      if (hasRecalc) (numbered ? 4 : 3): const FlexColumnWidth(1.7),
      (numbered ? (hasRecalc ? 5 : 4) : (hasRecalc ? 4 : 3)): const FlexColumnWidth(1.7),
      (numbered ? (hasRecalc ? 6 : 5) : (hasRecalc ? 5 : 4)): const FlexColumnWidth(1.6),
    };

    return Padding(
      padding: EdgeInsets.only(top: compact ? 2 : 3.5, bottom: compact ? 2 : 3.5),
      child: Table(
        key: const Key('preview_services_table'),
        border: TableBorder.all(color: const Color(0xFF64748B), width: 0.9),
        columnWidths: paperFontSize == null ? colWidths : const {0: FlexColumnWidth(DetailedReceipt.serviceColumnWeight)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: const BoxDecoration(color: Color(0xFFEDF1F7)),
            children: [
              if (numbered) cell('№', bold: true, align: TextAlign.center, fitSingleLine: true),
              cell(numbered ? 'Вид услуги' : 'Услуга', bold: true, fitSingleLine: true),
              cell('Долг на начало', bold: true, align: TextAlign.right, fitSingleLine: paperFontSize == null),
              cell('Начислено', bold: true, align: TextAlign.right, fitSingleLine: true),
              if (hasRecalc) cell('Перерасчёт', bold: true, align: TextAlign.right, fitSingleLine: true),
              cell('Оплачено', bold: true, align: TextAlign.right, fitSingleLine: true),
              cell('Итого', bold: true, align: TextAlign.right, fitSingleLine: true),
            ],
          ),
          for (var i = 0; i < svcs.length; i++)
            TableRow(
              decoration: i.isOdd
                  ? const BoxDecoration(color: Color(0xFFF5F7FA))
                  : null,
              children: [
                if (numbered) cell('${i + 1}', align: TextAlign.center, fitSingleLine: true),
                cell(svcs[i].label),
                cell(formatMoneyNumberForUi(svcs[i].debtStart), align: TextAlign.right, fitSingleLine: true),
                cell(formatMoneyNumberForUi(svcs[i].charged), align: TextAlign.right, fitSingleLine: true),
                if (hasRecalc)
                  cell(
                    svcs[i].recalc.abs() >= 0.005
                        ? formatMoneyNumberForUi(svcs[i].recalc, showSign: true)
                        : '0,00',
                    align: TextAlign.right,
                    fitSingleLine: true,
                  ),
                cell(formatMoneyNumberForUi(svcs[i].paid), align: TextAlign.right, fitSingleLine: true),
                cell(formatMoneyNumberForUi(svcs[i].debtEnd), align: TextAlign.right, fitSingleLine: true),
              ],
            ),
          TableRow(
            decoration: const BoxDecoration(color: Color(0xFFEDF1F7)),
            children: [
              if (numbered) cell('', bold: true),
              cell('ИТОГО', bold: true, fitSingleLine: true),
              cell(formatMoneyNumberForUi(sumStart), bold: true, align: TextAlign.right, fitSingleLine: true),
              cell(formatMoneyNumberForUi(sumCharged), bold: true, align: TextAlign.right, fitSingleLine: true),
              if (hasRecalc)
                cell(
                  sumRecalc.abs() >= 0.005
                      ? formatMoneyNumberForUi(sumRecalc, showSign: true)
                      : '0,00',
                  bold: true,
                  align: TextAlign.right,
                  fitSingleLine: true,
                ),
              cell(formatMoneyNumberForUi(sumPaid), bold: true, align: TextAlign.right, fitSingleLine: true),
              cell(formatMoneyNumberForUi(sumEnd), bold: true, align: TextAlign.right, fitSingleLine: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _a4Service(ReceiptServiceLine line, {required double fs, required bool hasRecalc}) {
    Widget pair(String label, double value, {bool signed = false, bool bold = false}) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: fs * 0.08),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(fontSize: fs, fontWeight: bold ? FontWeight.w700 : null),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  formatRubForUi(value, showSign: signed),
                  style: TextStyle(fontSize: fs + 1, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      key: const Key('preview_services_table'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          line.label,
          style: TextStyle(fontSize: fs + 1, fontWeight: FontWeight.w800),
        ),
        pair('Долг на начало', line.debtStart),
        pair('Начислено', line.charged),
        if (hasRecalc) pair('Перерасчёт', line.recalc, signed: true),
        pair('Оплачено', line.paid),
        pair(line.debtEnd <= -0.005 ? 'Итого (аванс)' : 'Итого', line.debtEnd, bold: true),
      ],
    );
  }

  Widget _a4DetailedCard(ReceiptDataModel d, {required bool compact, String? badge}) {
    final full = _prefs.receiptLayout == ReceiptPrintLayout.a4Full;
    // Размеры в пунктах PDF. Вписываем весь чек в свой сектор, чтобы зум
    // работал для листа целиком и длинный чек не требовал второй прокрутки.
    final width = compact ? 272.0 : (full ? 539.0 : 550.0);
    final detail = DetailedReceipt(d);
    final services = detail.services;
    final fs = full ? DetailedReceipt.fullPageFont : DetailedReceipt.sectorFont;
    final hasDebt = d.totalDebt >= 0.005;
    final paid = d.totalPaid >= 0.005;
    final cashier = detail.cashier;
    final paidServices = services.where((s) => s.paid >= 0.005);
    final charges = paidServices.fold<double>(0, (sum, s) => sum + s.charged);
    final period = detail.period;
    final bankLine = detail.bankLine;
    final caption = TextStyle(fontSize: fs - 1, color: const Color(0xFF475569));
    final heading = TextStyle(fontSize: fs + 1, fontWeight: FontWeight.w800);
    final total = paid
        ? 'ИТОГО ОПЛАЧЕНО: ${formatRubForUi(d.totalPaid)}'
        : hasDebt
        ? 'ИТОГО К ОПЛАТЕ: ${formatRubForUi(d.totalDebt)}'
        : 'ЗАДОЛЖЕННОСТИ НЕТ (0,00\u00A0₽)';

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                d.org['name']?.isNotEmpty == true ? d.org['name']! : 'Управляющая организация',
                style: heading,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 6),
              Text(
                badge == 'Абоненту' ? 'ЭКЗЕМПЛЯР АБОНЕНТА' : 'ЭКЗЕМПЛЯР КАССИРА',
                style: caption.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ],
        ),
        if ((d.org['inn'] ?? '').isNotEmpty)
          Text(
            'ИНН ${d.org['inn']}'
            '${(d.org['kpp'] ?? '').isNotEmpty ? ' / КПП ${d.org['kpp']}' : ''}'
            '${(d.org['phone'] ?? '').isNotEmpty ? ' · Тел: ${d.org['phone']}' : ''}',
            style: caption,
          ),
        Text(
          '${paid ? 'ЧЕК ОБ ОПЛАТЕ' : 'КВИТАНЦИЯ'} ${d.receiptNumber} '
          'от ${formatDateRu(d.paymentDate ?? d.periodDate)}',
          style: caption,
        ),
        if (d.isOfflineReceipt)
          Text(
            d.offlineStamp,
            style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.deepOrange),
          ),
        Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.all(4),
          color: const Color(0xFFF5F7FA),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Л/С: ${d.accountNumber ?? '—'} · ${d.fio ?? '—'}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if ((d.address ?? '').isNotEmpty) Text('Адрес: ${d.address}', style: caption),
              if (period.isNotEmpty) Text(period, style: caption),
            ],
          ),
        ),
        for (final service in services) ...[
          if (service.summary.isNotEmpty) Text('${service.label} · ${service.summary}', style: caption),
          if (service.readings.isNotEmpty) Text(service.readings, style: caption),
        ],
        if (detail.single)
          _a4Service(services.single, fs: fs, hasRecalc: detail.hasRecalc)
        else if (services.isNotEmpty)
          _miniServicesTable(d, compact: compact, paperFontSize: detail.tableFont(fs, compact: compact)),
        Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          color: hasDebt && !paid ? const Color(0xFFFEF2F2) : const Color(0xFFF5F7FA),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  total,
                  key: const Key('preview_a4_total'),
                  style: TextStyle(
                    fontSize: fs + 5,
                    fontWeight: FontWeight.w800,
                    color: hasDebt && !paid ? Colors.red.shade900 : const Color(0xFF14171F),
                  ),
                ),
              ),
              if (!hasDebt)
                Text(
                  paid ? 'ОПЛАЧЕНО · ДОЛГА НЕТ' : 'ДОЛГА НЕТ',
                  style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF1E6F4E)),
                ),
            ],
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (d.targetedPayment && paidServices.isNotEmpty)
                    Text(
                      'По услуге: ${paidServices.map((s) => s.label).join(', ')}'
                      '${charges >= 0.005 ? ' (${formatRubForUi(charges)}/мес)' : ''}',
                      style: caption,
                    ),
                  _miniPeriodAndDebtSection(d, fs: fs, compact: compact, showMonthRows: true, paper: true),
                  if (d.penaltiesTotal >= 0.005)
                    Text('Неустойки/пени (справочно): ${formatRubForUi(d.penaltiesTotal)}', style: caption),
                ],
              ),
            ),
            if (hasDebt) ...[
              const SizedBox(width: 5),
              // В BankQrImage размер уже включает белое поле вокруг кода.
              _a4PaymentQr(d, size: compact ? 76 : (full ? 128 : 84), caption: caption),
            ],
          ],
        ),
        if (d.effectiveInfoQrs.isNotEmpty)
          _buildInfoQrsStrip(
            d,
            qrSize: full ? 60 : fs * 4,
            fs: fs - 1.5,
            showHeading: full,
            wrapLabels: true,
          ),
        if (!compact)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Кассир: _________________ / ${cashier.isEmpty ? '____________' : cashier} /',
                    style: caption,
                  ),
                ),
                Text('М.П.', style: caption),
              ],
            ),
          ),
        if (bankLine.isNotEmpty) Text(bankLine, style: caption),
      ],
    );

    return Container(
      key: const Key('preview_style_detailed'),
      margin: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFF94A3B8), width: 0.7),
        borderRadius: BorderRadius.circular(3),
      ),
      child: SizedBox.expand(
        child: MediaQuery.withNoTextScaling(
          child: FittedBox(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: width,
              child: DefaultTextStyle(
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: fs,
                  color: const Color(0xFF14171F),
                  height: 1.15,
                ),
                child: Padding(padding: EdgeInsets.all(compact ? 5 : (full ? 12 : 8)), child: body),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _a4PaymentQr(ReceiptDataModel d, {required double size, required TextStyle caption}) {
    final text = (d.qrString ?? '').trim();
    if (text.isEmpty && (d.qrBytesBase64 ?? '').isEmpty) {
      return SizedBox(
        width: size,
        child: Text(d.qrError ?? 'QR недоступен', style: caption),
      );
    }
    return SizedBox(
      width: size + 8,
      child: Column(
        children: [
          BankQrImage.receipt(text: text, base64Bytes: d.qrBytesBase64, size: size),
          Text(
            '${d.totalPaid >= 0.005 ? 'Остаток' : 'К оплате'}: ${formatRubForUi(d.totalDebt)}',
            style: caption.copyWith(fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _miniDetailedCard(
    ReceiptDataModel d, {
    required bool compact,
    String? badge,
  }) {
    final fs = compact ? 7.0 : 9.0;
    return Container(
      key: const Key('preview_style_detailed'),
      margin: const EdgeInsets.all(3),
      padding: EdgeInsets.all(compact ? 5 : 8),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade400, width: 0.7),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  d.org['name']?.isNotEmpty == true ? d.org['name']! : 'УК',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: fs + 0.8, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                d.receiptNumber,
                style: TextStyle(fontSize: fs, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          if (badge != null)
            Text(badge, style: TextStyle(fontSize: fs - 1, color: Colors.grey.shade700)),
          if (d.isOfflineReceipt)
            Text(
              d.offlineStamp,
              style: TextStyle(fontSize: fs - 0.5, fontWeight: FontWeight.w800, color: Colors.deepOrange),
            ),
          const Divider(height: 6),
          Expanded(
            child: ClipRect(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Л/С ${d.accountNumber ?? '—'} · ${d.fio ?? '—'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: fs),
                    ),
                    if ((d.address ?? '').isNotEmpty)
                      Text(
                        d.address!,
                        style: TextStyle(fontSize: fs - 0.5, color: Colors.black54),
                      ),
                    if ((d.cashierName ?? '').trim().isNotEmpty)
                      Text(
                        'Кассир: ${d.cashierName!.trim()}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: fs - 0.6, color: Colors.black54),
                      ),
                    _miniServicesTable(d, compact: compact, numbered: false),
                    Container(
                      margin: const EdgeInsets.only(bottom: 2),
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 4 : 6,
                        vertical: compact ? 2 : 3,
                      ),
                      decoration: BoxDecoration(
                        color: d.totalDebt >= 0.005 && d.totalPaid < 0.005
                            ? const Color(0xFFFEF2F2)
                            : const Color(0xFFF5F7FA),
                        borderRadius: BorderRadius.circular(2.5),
                        border: Border.all(
                          color: d.totalDebt >= 0.005 && d.totalPaid < 0.005
                              ? Colors.red.shade700
                              : const Color(0xFF94A3B8),
                          width: 0.7,
                        ),
                      ),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 2,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            d.totalPaid >= 0.005
                                ? 'ИТОГО ОПЛАЧЕНО: ${formatRubForUi(d.totalPaid)}'
                                : (d.totalDebt >= 0.005
                                    ? 'ИТОГО К ОПЛАТЕ: ${formatRubForUi(d.totalDebt)}'
                                    : 'ЗАДОЛЖЕННОСТИ НЕТ'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: fs + 0.5,
                              fontWeight: FontWeight.w800,
                              color: d.totalPaid >= 0.005
                                  ? Colors.green.shade800
                                  : (d.totalDebt >= 0.005
                                      ? Colors.red.shade800
                                      : Colors.green.shade800),
                            ),
                          ),
                          if (d.totalDebt < 0.005)
                            _miniPaidNoDebtBadge(d.totalPaid >= 0.005, fs: fs),
                        ],
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (d.targetedPayment && d.visibleServices.any((s) => s.paid >= 0.005))
                                () {
                                  final paidSvcs = d.visibleServices.where((s) => s.paid >= 0.005).toList();
                                  final names = paidSvcs.map((s) => s.label).join(', ');
                                  final chg = paidSvcs.fold<double>(0, (acc, s) => acc + s.charged);
                                  return Text(
                                    'По услуге: $names${chg >= 0.005 ? ' (${formatMoneyNumberForUi(chg)}\u00A0₽/мес)' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: fs - 0.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.black87,
                                    ),
                                  );
                                }(),
                              _miniPeriodAndDebtSection(d, fs: fs, compact: compact, showMonthRows: true),
                            ],
                          ),
                        ),
                        if (d.totalDebt >= 0.005 && d.qrString != null && d.qrString!.isNotEmpty)
                          BankQrImage.receipt(
                            text: d.qrString!,
                            base64Bytes: d.qrBytesBase64,
                            size: compact ? 38 : 58,
                          ),
                      ],
                    ),
                    if (d.effectiveInfoQrs.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      _buildInfoQrsStrip(
                        d,
                        qrSize: compact ? 22 : 34,
                        fs: (fs - 1.4).clamp(4.6, 8.0),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoQrsStrip(
    ReceiptDataModel d, {
    required double qrSize,
    required double fs,
    bool showHeading = false,
    bool wrapLabels = false,
    Key? widgetKey,
  }) {
    final items = d.effectiveInfoQrs
        .where((e) => e.url.trim().isNotEmpty)
        .take(3)
        .toList();
    if (items.isEmpty) return const SizedBox.shrink();

    return Container(
      key: widgetKey,
      padding: EdgeInsets.only(top: showHeading ? 8 : 3),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: Color(0xFFE3E7EE), width: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showHeading) ...[
            Text(
              'Полезные сервисы (отсканируйте камерой телефона)',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: fs,
                fontWeight: FontWeight.w700,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final item in items)
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(
                            color: const Color(0xFFE3E7EE),
                            width: 0.6,
                          ),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: QrImageView(
                          data: item.url,
                          size: qrSize,
                          padding: EdgeInsets.all(qrSize >= 60 ? 3 : 1),
                          backgroundColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.title,
                        maxLines: wrapLabels ? null : 2,
                        overflow: wrapLabels ? TextOverflow.visible : TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: fs,
                          fontWeight: FontWeight.w700,
                          color: Colors.black87,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniPaidNoDebtBadge(bool hasPayment, {required double fs}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
      decoration: BoxDecoration(
        color: const Color(0xFFEDF8F3),
        borderRadius: BorderRadius.circular(2.5),
        border: Border.all(color: const Color(0xFF1E6F4E), width: 0.7),
      ),
      child: Text(
        hasPayment ? 'ОПЛАЧЕНО · ДОЛГА НЕТ' : 'ДОЛГА НЕТ',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: (fs - 1.3).clamp(4.6, 8.0),
          fontWeight: FontWeight.w800,
          color: const Color(0xFF1E6F4E),
        ),
      ),
    );
  }

  Widget _miniCompactCard(
    ReceiptDataModel d, {
    required bool compact,
    String? badge,
  }) {
    final fs = compact ? 7.2 : 9.2;
    final hasPayment = d.totalPaid >= 0.005;
    final hasDebt = d.totalDebt >= 0.005;
    final svcs = d.visibleServices;
    return Container(
      key: const Key('preview_style_compact'),
      margin: const EdgeInsets.all(3),
      padding: EdgeInsets.all(compact ? 5 : 8),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade400, width: 0.7),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  d.org['name']?.isNotEmpty == true ? d.org['name']! : 'УК',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: fs + 0.6, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${d.receiptNumber}${badge != null ? ' · $badge' : ''}',
                style: TextStyle(fontSize: fs - 0.4, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Л/С ${d.accountNumber ?? '—'} · ${d.fio ?? '—'} (${d.periodLabel})',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: fs - 0.2, fontWeight: FontWeight.w600),
          ),
          if ((d.address ?? '').isNotEmpty)
            Text(
              d.address!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: fs - 0.8, color: Colors.black54),
            ),
          const SizedBox(height: 3),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            decoration: BoxDecoration(
              color: hasDebt && !hasPayment
                  ? const Color(0xFFFEF2F2)
                  : const Color(0xFFEDF8F3),
              borderRadius: BorderRadius.circular(3),
              border: Border.all(
                color: hasDebt && !hasPayment
                    ? Colors.red.shade700
                    : Colors.green.shade700,
                width: 0.6,
              ),
            ),
            child: Wrap(
              spacing: 4,
              runSpacing: 2,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  hasPayment
                      ? 'ОПЛАЧЕНО: ${formatRubForUi(d.totalPaid)}'
                      : (hasDebt ? 'К ОПЛАТЕ: ${formatRubForUi(d.totalDebt)}' : 'ДОЛГА НЕТ (0,00\u00A0₽)'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: fs + 0.6,
                    fontWeight: FontWeight.w900,
                    color: hasDebt && !hasPayment
                        ? Colors.red.shade800
                        : Colors.green.shade800,
                  ),
                ),
                if (!hasDebt) _miniPaidNoDebtBadge(hasPayment, fs: fs),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Долг на начало: ${formatRubForUi(d.totalDebtStart)} · Начислено: ${formatRubForUi(d.totalCharged)}'
            '${svcs.isNotEmpty ? ' · ${svcs.map((s) => s.label).join(', ')}' : ''}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: fs - 0.7, color: Colors.black54),
          ),
          Expanded(
            child: ClipRect(
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _miniPeriodAndDebtSection(
                            d,
                            fs: fs,
                            compact: compact,
                            showMonthRows: false,
                          ),
                        ),
                        if (hasDebt && d.qrString != null && d.qrString!.isNotEmpty)
                          BankQrImage.receipt(
                            text: d.qrString!,
                            base64Bytes: d.qrBytesBase64,
                            size: compact ? 38 : 56,
                          ),
                      ],
                    ),
                    if (d.effectiveInfoQrs.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      _buildInfoQrsStrip(
                        d,
                        qrSize: compact ? 22 : 34,
                        fs: (fs - 1.4).clamp(4.6, 8.0),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniEpd43Card(
    ReceiptDataModel d, {
    required bool compact,
    String? badge,
  }) {
    final fs = compact ? 6.5 : 8.4;
    Widget secBar(String title) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 2, bottom: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          decoration: BoxDecoration(
            color: const Color(0xFFEEF4FB),
            border: Border.all(color: const Color(0xFF1D4ED8), width: 0.4),
          ),
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fs - 0.7,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1D4ED8),
            ),
          ),
        );

    return Container(
      key: const Key('preview_style_epd43'),
      margin: const EdgeInsets.all(3),
      padding: EdgeInsets.all(compact ? 4 : 7),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black87, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'ПЛАТЁЖНЫЙ ДОКУМЕНТ (№ 43/пр) · ${d.periodLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: fs + 0.3, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${d.receiptNumber}${badge != null ? ' · $badge' : ''}',
                style: TextStyle(fontSize: fs - 0.4, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          secBar('Раздел 1. Плательщик и исполнитель'),
          Expanded(
            child: ClipRect(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Исполнитель: ${d.org['name'] ?? 'УК'}${(d.org['inn'] ?? '').isNotEmpty ? ' (ИНН ${d.org['inn']})' : ''}',
                      style: TextStyle(fontSize: fs - 0.6),
                    ),
                    Text(
                      'Плательщик: Л/С ${d.accountNumber ?? '—'} · ${d.fio ?? '—'}',
                      style: TextStyle(fontSize: fs - 0.6, fontWeight: FontWeight.w600),
                    ),
                    if ((d.address ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(
                          'Адрес: ${d.address!}',
                          style: TextStyle(fontSize: fs - 0.7, color: Colors.black54),
                        ),
                      ),
                    secBar('Раздел 3. Расчёт платы по услугам'),
                    _miniServicesTable(d, compact: compact, numbered: true),
                    secBar('Раздел 4. Период оплаты и справочные сведения'),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 4,
                                runSpacing: 2,
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    d.totalPaid >= 0.005
                                        ? 'ИТОГО ОПЛАЧЕНО: ${formatRubForUi(d.totalPaid)}'
                                        : 'ИТОГО К ОПЛАТЕ: ${formatRubForUi(d.totalDebt)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: fs + 0.4,
                                      fontWeight: FontWeight.w800,
                                      color: d.totalPaid >= 0.005
                                          ? Colors.green.shade800
                                          : Colors.red.shade800,
                                    ),
                                  ),
                                  if (d.totalDebt < 0.005)
                                    _miniPaidNoDebtBadge(d.totalPaid >= 0.005, fs: fs),
                                ],
                              ),
                              _miniPeriodAndDebtSection(
                                d,
                                fs: fs,
                                compact: compact,
                                showMonthRows: true,
                              ),
                            ],
                          ),
                        ),
                        if (d.totalDebt >= 0.005 && d.qrString != null && d.qrString!.isNotEmpty)
                          BankQrImage.receipt(
                            text: d.qrString!,
                            base64Bytes: d.qrBytesBase64,
                            size: compact ? 36 : 54,
                          ),
                      ],
                    ),
                    if (d.effectiveInfoQrs.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      _buildInfoQrsStrip(
                        d,
                        qrSize: compact ? 22 : 34,
                        fs: (fs - 1.3).clamp(4.6, 8.0),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniPd4Card(
    ReceiptDataModel d, {
    required bool compact,
    String? badge,
  }) {
    final fs = compact ? 6.5 : 8.4;
    final hasPayment = d.totalPaid >= 0.005;
    final hasDebt = d.totalDebt >= 0.005;
    final ppd = d.effectivePaymentPeriodDisplay;

    Widget underlineField(
      String lbl,
      String val, {
      bool bold = false,
      int? maxLines = 1,
    }) =>
        Container(
          padding: const EdgeInsets.only(bottom: 1),
          margin: const EdgeInsets.only(bottom: 1.5),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Colors.black54, width: 0.4)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$lbl ', style: TextStyle(fontSize: fs - 0.8, color: Colors.black54)),
              Expanded(
                child: Text(
                  val.isEmpty ? '—' : val,
                  maxLines: maxLines,
                  overflow: maxLines == null ? TextOverflow.visible : TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: fs - 0.5,
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        );

    return Container(
      key: const Key('preview_style_pd4'),
      margin: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black87, width: 0.9),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Левая колонка ПД-4 «ИЗВЕЩЕНИЕ / КВИТАНЦИЯ»
          Container(
            width: compact ? 34 : 52,
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            decoration: const BoxDecoration(
              color: Color(0xFFF5F7FA),
              border: Border(right: BorderSide(color: Colors.black87, width: 0.7)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  children: [
                    Text(
                      hasPayment ? 'КВИТАНЦИЯ' : 'ИЗВЕЩЕНИЕ',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: fs - 1.1, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'ПД-4',
                      style: TextStyle(fontSize: fs - 1.2, color: Colors.black54),
                    ),
                    if (badge != null)
                      Text(
                        badge,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: fs - 1.5, color: Colors.blue.shade800),
                      ),
                  ],
                ),
                Column(
                  children: [
                    Text(
                      'Кассир',
                      style: TextStyle(fontSize: fs - 1.0, fontWeight: FontWeight.w700),
                    ),
                    Text('М.П.', style: TextStyle(fontSize: fs - 1.4, color: Colors.black45)),
                  ],
                ),
              ],
            ),
          ),
          // Правая банковская сетка ПД-4
          Expanded(
            child: Padding(
              padding: EdgeInsets.all(compact ? 4 : 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '№ ${d.receiptNumber}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: fs - 0.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        compact ? 'ПД-4' : 'Форма ПД-4 · ГОСТ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: fs - 1.0, color: Colors.black54),
                      ),
                    ],
                  ),
                  Expanded(
                    child: ClipRect(
                      child: SingleChildScrollView(
                        physics: const NeverScrollableScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            underlineField('Получатель:', d.org['name'] ?? 'УК', bold: true),
                            underlineField(
                              'ИНН/Р/с:',
                              '${d.org['inn'] ?? '—'} · р/с ${d.org['account_number'] ?? '—'} · БИК ${d.org['bik'] ?? '—'}',
                            ),
                            underlineField(
                              'Плательщик:',
                              '${d.fio ?? '—'} · Л/С ${d.accountNumber ?? '—'}',
                              bold: true,
                            ),
                            if ((d.address ?? '').isNotEmpty)
                              underlineField('Адрес:', d.address!, maxLines: null),
                            underlineField(
                              'Назначение:',
                              'ЖКУ · ${ppd != null && ppd.header.isNotEmpty ? ppd.header : d.periodLabel}',
                              bold: true,
                              maxLines: 2,
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        margin: const EdgeInsets.only(top: 1),
                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF5F7FA),
                                          border: Border.all(color: Colors.black54, width: 0.5),
                                        ),
                                        child: Wrap(
                                          spacing: 4,
                                          runSpacing: 2,
                                          alignment: WrapAlignment.spaceBetween,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              hasPayment
                                                  ? 'СУММА: ${formatRubForUi(d.totalPaid)}'
                                                  : 'К ОПЛАТЕ: ${formatRubForUi(d.totalDebt)}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: fs + 0.3,
                                                fontWeight: FontWeight.w800,
                                                color: hasDebt && !hasPayment
                                                    ? Colors.red.shade800
                                                    : Colors.green.shade800,
                                              ),
                                            ),
                                            if (!hasDebt)
                                              _miniPaidNoDebtBadge(hasPayment, fs: fs),
                                          ],
                                        ),
                                      ),
                                      if (ppd != null && ppd.hasOverpayment)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Text(
                                            ppd.overpaymentText!,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: fs - 0.6,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.teal.shade800,
                                            ),
                                          ),
                                        ),
                                      if (hasDebt && d.balanceAfterPayment != null)
                                        Text(
                                          d.balanceAfterPayment!.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: fs - 0.6,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.red.shade800,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (hasDebt && d.qrString != null && d.qrString!.isNotEmpty)
                                  BankQrImage.receipt(
                                    text: d.qrString!,
                                    base64Bytes: d.qrBytesBase64,
                                    size: compact ? 34 : 50,
                                  ),
                              ],
                            ),
                            if (d.effectiveInfoQrs.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              _buildInfoQrsStrip(
                                d,
                                qrSize: compact ? 20 : 30,
                                fs: (fs - 1.4).clamp(4.5, 7.6),
                              ),
                              const SizedBox(height: 2),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  Text(
                    'Подпись плательщика ____________   ${formatDateRu(d.paymentDate ?? d.periodDate)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: fs - 0.9, color: Colors.black87),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniKkt54Card(
    ReceiptDataModel d, {
    required bool compact,
    String? badge,
  }) {
    final fs = compact ? 6.7 : 8.6;
    final hasPayment = d.totalPaid >= 0.005;
    final hasDebt = d.totalDebt >= 0.005;
    final svcs = d.visibleServices;
    final mainSum = hasPayment ? d.totalPaid : (hasDebt ? d.totalDebt : 0.0);

    return Container(
      key: const Key('preview_style_kkt54'),
      margin: const EdgeInsets.all(3),
      padding: EdgeInsets.all(compact ? 5 : 8),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black87, width: 0.7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            (d.org['name']?.isNotEmpty == true ? d.org['name']! : 'УК').toUpperCase(),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: fs + 0.5, fontWeight: FontWeight.w800),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 2),
            child: DashedCutLine(axis: Axis.horizontal),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  hasPayment ? 'КАССОВЫЙ ЧЕК / ПРИХОД' : 'СЧЁТ-КВИТАНЦИЯ',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: fs - 0.1, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 3),
              Text(
                '${d.receiptNumber}${badge != null ? ' · $badge' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: fs - 0.6),
              ),
            ],
          ),
          Text(
            'Л/С ${d.accountNumber ?? '—'} · ${d.fio ?? '—'}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: fs - 0.4),
          ),
          if ((d.address ?? '').isNotEmpty)
            Text(
              d.address!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: fs - 0.7, color: Colors.black54),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 2),
            child: DashedCutLine(axis: Axis.horizontal),
          ),
          for (var i = 0; i < svcs.length; i++)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${i + 1}. ${svcs[i].label} (БЕЗ НДС)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: fs - 0.6),
                  ),
                ),
                Text(
                  '= ${formatRubForUi(hasPayment ? svcs[i].paid : svcs[i].debtEnd)}',
                  style: TextStyle(fontSize: fs - 0.6, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 2),
            child: DashedCutLine(axis: Axis.horizontal),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  hasPayment ? 'ИТОГ (ПРИХОД)' : 'ИТОГ К ОПЛАТЕ',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: fs + 0.4, fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 3),
              Text(
                '= ${formatRubForUi(mainSum)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: fs + 0.4,
                  fontWeight: FontWeight.w900,
                  color: hasDebt && !hasPayment ? Colors.red.shade800 : Colors.green.shade800,
                ),
              ),
            ],
          ),
          if (!hasDebt)
            Padding(
              padding: const EdgeInsets.only(top: 1.5),
              child: Align(
                alignment: Alignment.centerRight,
                child: _miniPaidNoDebtBadge(hasPayment, fs: fs),
              ),
            ),
          Expanded(
            child: ClipRect(
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _miniPeriodAndDebtSection(
                            d,
                            fs: fs,
                            compact: compact,
                            showMonthRows: true,
                          ),
                        ),
                        if (hasDebt && d.qrString != null && d.qrString!.isNotEmpty)
                          BankQrImage.receipt(
                            text: d.qrString!,
                            base64Bytes: d.qrBytesBase64,
                            size: compact ? 36 : 52,
                          ),
                      ],
                    ),
                    if (d.effectiveInfoQrs.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      _buildInfoQrsStrip(
                        d,
                        qrSize: compact ? 20 : 32,
                        fs: (fs - 1.3).clamp(4.5, 7.8),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 1.5),
            child: DashedCutLine(axis: Axis.horizontal),
          ),
          Text(
            'СПАСИБО ЗА СВОЕВРЕМЕННУЮ ОПЛАТУ!',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: fs - 1.1, color: Colors.black54, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _miniPeriodAndDebtSection(
    ReceiptDataModel d, {
    required double fs,
    required bool compact,
    required bool showMonthRows,
    bool paper = false,
  }) {
    final ppd = d.effectivePaymentPeriodDisplay;
    final items = ppd?.items ?? const <PaymentPeriodDisplayItem>[];
    final monthLimit = _prefs.receiptLayout == ReceiptPrintLayout.a4Full ? 12 : (compact ? 5 : 7);
    final useTwoCols = items.length > (paper ? monthLimit : (compact ? 8 : 11));
    final rowFs = useTwoCols ? (fs - 0.9) : (fs - 0.6);
    final overflow = paper ? TextOverflow.visible : TextOverflow.ellipsis;

    Widget buildMonthRow(PaymentPeriodDisplayItem m) {
      final amount = Text(
        formatRubForUi(m.amount),
        style: TextStyle(fontSize: rowFs, fontWeight: FontWeight.w700),
      );
      return Row(
        children: [
          Expanded(
            flex: paper ? 3 : 1,
            child: Text(
              '${m.displayLabel}${m.isAdvance ? ' (авансом)' : ''}',
              maxLines: paper ? null : 1,
              overflow: overflow,
              style: TextStyle(fontSize: rowFs, color: m.isAdvance ? Colors.teal.shade800 : Colors.black87),
            ),
          ),
          const SizedBox(width: 3),
          if (paper)
            Expanded(
              flex: 2,
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: amount),
            )
          else
            amount,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ppd != null) ...[
          if (ppd.header.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 2, bottom: 2),
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1.5),
              decoration: BoxDecoration(
                color: const Color(0xFFEEF4FB),
                borderRadius: BorderRadius.circular(2),
              ),
              child: Text(
                'Период: ${ppd.header}',
                maxLines: paper ? null : 2,
                overflow: overflow,
                style: TextStyle(
                  fontSize: fs - 0.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF1D4ED8),
                ),
              ),
            ),
          if (showMonthRows && items.isNotEmpty) ...[
            if (useTwoCols)
              () {
                final half = (items.length + 1) ~/ 2;
                final left = items.sublist(0, half);
                final right = items.sublist(half);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [for (final m in left) buildMonthRow(m)],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [for (final m in right) buildMonthRow(m)],
                      ),
                    ),
                  ],
                );
              }()
            else
              for (final m in items) buildMonthRow(m),
          ] else if (items.isNotEmpty)
            Text(
              'Закрыто периодов: ${items.length} мес.',
              style: TextStyle(fontSize: fs - 0.6, color: Colors.black54),
            ),
          if (ppd.hasOverpayment)
            Container(
              margin: const EdgeInsets.only(top: 2),
              padding: paper ? const EdgeInsets.symmetric(horizontal: 4, vertical: 2) : null,
              decoration: paper
                  ? BoxDecoration(
                      color: const Color(0xFFEDF8F3),
                      border: Border.all(color: const Color(0xFF1E6F4E), width: 0.5),
                      borderRadius: BorderRadius.circular(2),
                    )
                  : null,
              child: Text(
                ppd.overpaymentText!,
                maxLines: paper ? null : 2,
                overflow: overflow,
                style: TextStyle(
                  fontSize: fs - 0.4,
                  fontWeight: FontWeight.w700,
                  color: Colors.teal.shade800,
                ),
              ),
            ),
        ],
        if (paper && ppd == null)
          for (final line in d.paymentPeriodLines) Text('${line['label']} ${line['value']}'.trim()),
        if (paper)
          for (final line in d.recalcLines) Text('${line['label']} ${line['value']}'.trim()),
        if (d.totalDebt >= 0.005 && d.debtBreakdown.isNotEmpty) ...[
          for (final b in d.debtBreakdown)
            Text(
              'Долг (${b.displayLabel}): ${formatRubForUi(b.amount)}',
              maxLines: paper ? null : 1,
              overflow: overflow,
              style: TextStyle(fontSize: fs - 0.5, color: Colors.red.shade900),
            ),
        ] else if (d.totalDebt >= 0.005 && d.debtPeriodLabel.isNotEmpty)
          Text(
            'Задолженность: ${d.debtPeriodLabel}',
            maxLines: paper ? null : 2,
            overflow: overflow,
            style: TextStyle(fontSize: fs - 0.5, color: Colors.red.shade900),
          ),
        if (d.balanceAfterPayment != null &&
            d.totalPaid >= 0.005 &&
            (d.totalDebt >= 0.005 || d.advanceBreakdown == null))
          Text(
            d.balanceAfterPayment!.label,
            maxLines: paper ? null : 2,
            overflow: overflow,
            style: TextStyle(
              fontSize: fs - 0.5,
              fontWeight: FontWeight.w700,
              color: d.totalDebt >= 0.005 ? Colors.red.shade900 : Colors.black87,
            ),
          ),
      ],
    );
  }
}
