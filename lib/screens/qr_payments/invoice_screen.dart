import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/connectivity_provider.dart';
import '../../services/qr_payments_service.dart';
import '../../utils/money_format.dart';
import '../../utils/network_errors.dart';
import '../../widgets/bank_qr_image.dart';
import 'qr_guidance.dart';

/// Opening or refreshing this screen is read-only. Issuing a payment request
/// never records money, and only a paid server response refreshes the cashier.
class QrInvoiceScreen extends ConsumerStatefulWidget {
  const QrInvoiceScreen({
    super.key,
    required this.documentId,
    required this.accountId,
    required this.account,
    required this.debtKopecks,
    required this.onPaid,
    this.onReceipt,
  });
  final int documentId;
  final int accountId;
  final String account;
  final int debtKopecks;
  final VoidCallback onPaid;
  final VoidCallback? onReceipt;

  @override
  ConsumerState<QrInvoiceScreen> createState() => _QrInvoiceScreenState();
}

class _QrInvoiceScreenState extends ConsumerState<QrInvoiceScreen> {
  late final QrPaymentsService _api;
  late final AppLifecycleListener _lifecycle;
  QrInvoice? _invoice;
  String? _error;
  bool _bankDisconnected = false;
  Timer? _timer;
  bool _busy = false;
  bool _active = true;
  String? _notified;
  bool get _valid =>
      mounted && ref.read(qrPaymentsProvider) == _api && _api.canIssue;

  @override
  void initState() {
    super.initState();
    _api = ref.read(qrPaymentsProvider);
    _lifecycle = AppLifecycleListener(
      onPause: () {
        _active = false;
        _timer?.cancel();
      },
      onResume: () {
        _active = true;
        _load();
      },
    );
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load({bool issue = false}) async {
    if (_busy || !_active || !_valid || ref.read(isOfflineProvider)) return;
    _timer?.cancel();
    setState(() => _busy = true);
    try {
      final current = _invoice;
      final invoice = issue
          ? await _api.issue(widget.documentId)
          : current == null || current.status == InvoiceStatus.superseded
          ? await _api.latest(widget.documentId)
          : await _api.find(current.reference);
      if (!_valid || ref.read(isOfflineProvider)) return;
      if (invoice != null &&
          (invoice.accountId != widget.accountId ||
              invoice.account != widget.account ||
              invoice.documentId != widget.documentId)) {
        throw const FormatException();
      }
      setState(() {
        _invoice = invoice;
        _error = null;
        _bankDisconnected = false;
      });
      if (invoice?.status == InvoiceStatus.paid &&
          _notified != invoice!.reference) {
        _notified = invoice.reference;
        widget.onPaid();
      }
      if (_active &&
          (invoice?.status == InvoiceStatus.pending ||
              invoice?.status == InvoiceStatus.review)) {
        _timer = Timer(const Duration(seconds: 15), _load);
      }
    } catch (e) {
      // Do not display a stale code after a rejected request or lost response.
      if (!_valid) return;
      setState(() {
        _bankDisconnected = isQrBankDisconnected(e);
        _error = qrFailure(e);
      });
      if (_active &&
          !issue &&
          isNetworkError(e) &&
          (_invoice?.status == InvoiceStatus.pending ||
              _invoice?.status == InvoiceStatus.review)) {
        _timer = Timer(const Duration(seconds: 30), _load);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final valid = ref.watch(qrPaymentsProvider) == _api && _api.canIssue;
    final offline = ref.watch(isOfflineProvider);
    ref.listen(isOfflineProvider, (_, offline) {
      if (offline) {
        _timer?.cancel();
        setState(() => _invoice = null);
      } else {
        _load();
      }
    });
    final warning = !valid
        ? 'Сеанс или доступ изменился. Откройте документ заново.'
        : offline
        ? 'Для проверки оплаты нужна связь с сервером.'
        : _error;
    final invoice = warning == null ? _invoice : null;
    final pending = invoice?.status == InvoiceStatus.pending;
    final paid = invoice?.status == InvoiceStatus.paid;
    final hasDebt = widget.debtKopecks > 0;
    final canIssue = hasDebt && invoice == null;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Оплата по QR')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  if (valid && !offline && _bankDisconnected)
                    QrBankNotice(
                      onSettingsClosed: _load,
                      hasDebt: hasDebt,
                      hasInvoice: _invoice != null,
                      onReceipt: _busy || widget.onReceipt == null
                          ? null
                          : () {
                              if (_valid &&
                                  !ref.read(isOfflineProvider) &&
                                  _bankDisconnected &&
                                  !_busy &&
                                  hasDebt &&
                                  _invoice == null) {
                                widget.onReceipt!();
                              }
                            },
                    )
                  else if (warning != null)
                    Text(
                      warning,
                      style: TextStyle(color: theme.colorScheme.error),
                    )
                  else if (invoice != null || !_busy) ...[
                    Text(
                      'ЛС ${widget.account}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    if (invoice != null)
                      Text(
                        formatPeriodRu(invoice.period),
                        textAlign: TextAlign.center,
                      ),
                    const SizedBox(height: 12),
                    if (invoice != null || hasDebt)
                      Text(
                        formatRubForUi(
                          (invoice?.amount ?? widget.debtKopecks) / 100,
                        ),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    if (invoice != null) ...[
                      SelectableText(
                        invoice.reference,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (pending)
                      LayoutBuilder(
                        builder: (_, box) => Center(
                          child: BankQrImage(
                            bytes: invoice!.bytes!,
                            size: box.maxWidth.clamp(0, 340).toDouble(),
                          ),
                        ),
                      )
                    else
                      Icon(
                        paid
                            ? Icons.check_circle_outline
                            : Icons.qr_code_rounded,
                        size: 60,
                        color: theme.colorScheme.primary,
                      ),
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        switch (invoice?.status) {
                          InvoiceStatus.pending =>
                            'Ожидаем подтверждения банка',
                          InvoiceStatus.paid => 'Оплата зачислена в кассу',
                          InvoiceStatus.review => 'Перевод на сверке',
                          InvoiceStatus.superseded =>
                            'Этот счёт больше не действует',
                          null =>
                            hasDebt
                                ? 'Выставить счёт на сумму долга?'
                                : 'Долга и QR-счёта нет',
                        },
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(switch (invoice?.status) {
                      InvoiceStatus.pending =>
                        'Отсканируйте код в приложении банка. Проверьте получателя, сохраните сумму и назначение, затем подтвердите перевод. Если уже оплатили, дождитесь обновления статуса.',
                      InvoiceStatus.paid =>
                        'Банк подтвердил перевод${invoice!.bookedOn == null ? '' : ' ${formatDateRu(invoice.bookedOn)}'}. Повторная оплата не нужна.',
                      InvoiceStatus.review =>
                        'Сотрудник должен проверить зачисление. Не повторяйте перевод.',
                      InvoiceStatus.superseded =>
                        'Уточните состояние лицевого счёта. Если деньги уже отправлены, дождитесь сверки.',
                      null =>
                        hasDebt
                            ? 'Сервер проверит задолженность. В кассе оплата появится только после подтверждения перевода банком.'
                            : 'Обновите документ, если появились новые начисления.',
                    }, textAlign: TextAlign.center),
                    if (canIssue) ...[
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _load(issue: true),
                        icon: const Icon(Icons.qr_code),
                        label: const Text('Получить QR-код'),
                      ),
                    ],
                  ],
                  if (valid && !offline && !paid) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Проверить статус'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
