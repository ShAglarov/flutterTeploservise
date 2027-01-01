import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/connectivity_provider.dart';
import '../../services/qr_payments_service.dart';
import '../../utils/network_errors.dart';

/// Only the open receipt monitors its issued reference. Document and cashier
/// screens already receive committed payments over the realtime event bus.
class QrInvoiceStatus extends ConsumerStatefulWidget {
  const QrInvoiceStatus({
    super.key,
    required this.documentId,
    required this.accountId,
    required this.account,
    required this.debtKopecks,
    required this.onPaid,
    required this.reference,
    this.awaitingReview = false,
    required this.onInvalidated,
    required this.onRejected,
  });

  final int documentId;
  final int accountId;
  final String account;
  final int debtKopecks;
  final VoidCallback onPaid;
  final String reference;
  /// The receipt already hides its QR while the bank transfer is reviewed.
  final bool awaitingReview;
  final VoidCallback onInvalidated;
  final ValueChanged<String> onRejected;

  @override
  ConsumerState<QrInvoiceStatus> createState() => _QrInvoiceStatusState();
}

class _QrInvoiceStatusState extends ConsumerState<QrInvoiceStatus> {
  late final QrPaymentsService _api;
  late final AppLifecycleListener _lifecycle;
  QrInvoice? _invoice;
  String? _error;
  Timer? _timer;
  Object? _request;
  bool _active = true;
  bool _notified = false;

  bool get _valid =>
      mounted &&
      _active &&
      !_notified &&
      ref.read(qrPaymentsProvider) == _api &&
      _api.canIssue &&
      !ref.read(isOfflineProvider);

  @override
  void initState() {
    super.initState();
    _api = ref.read(qrPaymentsProvider);
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _active = false;
        _pause();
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

  void _pause() {
    _timer?.cancel();
    // Старый GET может завершиться уже после возвращения сети. Новый опрос
    // не ждёт его и не принимает прежний статус или ошибку за свежий ответ.
    _request = null;
  }

  Future<void> _load() async {
    if (_request != null || !_valid) return;
    _timer?.cancel();
    final request = _request = Object();
    final QrInvoice invoice;
    try {
      invoice = await _api.find(widget.reference);
      if (_request != request || !_valid) return;
      if (invoice.accountId != widget.accountId ||
          invoice.account != widget.account ||
          invoice.documentId != widget.documentId ||
          invoice.amount != widget.debtKopecks) {
        throw const FormatException();
      }
    } catch (e) {
      if (_request != request || !_valid) return;
      if (isNetworkError(e) && !isQrBankDisconnected(e)) {
        setState(() => _error = 'Нет связи для проверки перевода');
        _timer = Timer(const Duration(seconds: 30), _load);
      } else {
        _notified = true;
        widget.onRejected(
          isQrBankDisconnected(e)
              ? 'Сверка с банком отключена. Проверьте выписку перед повторной выдачей чека.'
              : qrFailure(e),
        );
      }
      return;
    } finally {
      if (_request == request) _request = null;
    }
    setState(() {
      _invoice = invoice;
      _error = null;
    });
    // On the first transition to review the dialog must drop its payable
    // code. Once hidden, keep checking just this reference for a decision.
    if (invoice.status == InvoiceStatus.pending ||
        (widget.awaitingReview && invoice.status == InvoiceStatus.review)) {
      _timer = Timer(const Duration(seconds: 30), _load);
      return;
    }
    _notified = true;
    if (invoice.status == InvoiceStatus.paid ||
        invoice.status == InvoiceStatus.partial) {
      widget.onPaid();
    } else {
      widget.onInvalidated();
    }
  }

  @override
  Widget build(BuildContext context) {
    final sameSession = ref.watch(qrPaymentsProvider) == _api;
    ref.listen(isOfflineProvider, (_, offline) {
      if (offline) {
        _pause();
      } else {
        _load();
      }
    });
    final code = widget.reference;
    if (!sameSession ||
        ref.watch(isOfflineProvider) ||
        !QrInvoice.referencePattern.hasMatch(code)) {
      return const SizedBox.shrink();
    }
    // A read-only receipt retains its existing label without polling.
    if (widget.awaitingReview &&
        _error == null &&
        (_invoice == null || _invoice!.status == InvoiceStatus.review)) {
      return Padding(
        padding: const EdgeInsets.all(6),
        child: SelectableText('$code · Перевод на сверке'),
      );
    }
    if (!_api.canIssue) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final status =
        _error ??
        switch (_invoice?.status) {
          null => 'Проверяем поступление',
          InvoiceStatus.pending =>
            _invoice!.bank ? 'Ожидаем банк' : 'Ожидаем перевод',
          InvoiceStatus.review => 'Перевод на сверке',
          InvoiceStatus.paid =>
            _invoice!.bank
                ? 'Оплата учтена на лицевом счёте'
                : 'Оплата зачислена в кассу',
          InvoiceStatus.partial =>
            'Частичная оплата учтена. Обновите остаток долга.',
          InvoiceStatus.superseded => 'Счёт устарел',
        };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 4,
        children: [
          SelectableText(code, style: theme.textTheme.labelLarge),
          if (_invoice?.paymentId case final int id)
            TextButton(
              onPressed: () => Navigator.of(
                context,
              ).pushNamed('/finance/payment', arguments: id),
              child: Text('Банк · Оплата № $id'),
            ),
          Text(
            status,
            style: theme.textTheme.bodySmall?.copyWith(
              color: _error != null ? theme.colorScheme.error : null,
            ),
          ),
        ],
      ),
    );
  }
}
