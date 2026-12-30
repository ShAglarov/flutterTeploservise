import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../models/permission_key.dart';
import '../utils/cp1251.dart';
import 'base_api_service.dart';
import 'offline_cache_interceptor.dart';
import 'permission_service.dart';
import 'realtime_transport.dart';
import 'retry_interceptor.dart';
import 'tenant_service.dart';

/// The instance belongs to one organization, server and authorization session.
/// Never reuse a displayed invoice or a prepared match after a change of scope.
final qrPaymentsProvider = Provider.autoDispose<QrPaymentsService>((ref) {
  ref.watch(currentOrganizationProvider);
  ref.watch(tenantSessionProvider);
  final hasUk = ref.watch(currentOrganizationFunctionProvider).hasUk;
  final grants = ref.watch(
    permissionStateProvider.select(
      (p) => (
        p.hasPermission(PermissionKey.accountCreate),
        p.canReviewQrPayments(hasUk: hasUk),
        p.hasPermission(PermissionKey.financeReconcile),
        p.hasPermission(PermissionKey.financePost),
        p.hasPermission(PermissionKey.financeRead),
        p.hasPermission(PermissionKey.accountRead),
        hasUk,
      ),
    ),
  );
  final api = QrPaymentsService(
    ref.watch(dioProvider),
    canIssue: grants.$1,
    canReview: grants.$2,
  );
  ref.onDispose(api.close);
  return api;
});

enum InvoiceStatus { pending, paid, partial, review, superseded }

class QrInvoice {
  final String reference;
  final int documentId;
  final int accountId;
  final String account;
  final String period;
  final int amount;
  final int paid;
  final InvoiceStatus status;
  final String? bookedOn;
  final Uint8List? bytes;
  final bool bank;
  final int? paymentId;

  static final referencePattern = RegExp(r'^INV-[A-Z0-9]{10}$');

  QrInvoice._(Map data)
    : reference = data['reference'] as String,
      documentId = data['payment_document_id'] as int,
      accountId = data['account_id'] as int,
      account = data['personal_account'] as String,
      period = data['period'] as String,
      amount = data['amount_kopecks'] as int,
      paid = data['paid_kopecks'] as int,
      status = InvoiceStatus.values.byName(data['status'] as String),
      bookedOn = data['booked_on'] as String?,
      bank = data['payment_method'] == 'bank',
      paymentId = data['qr_journey']?['payment_id'] as int?,
      bytes = data['status'] == 'pending' ? _paymentBytes(data) : null {
    if (!referencePattern.hasMatch(reference) ||
        documentId <= 0 ||
        accountId <= 0 ||
        account.trim().isEmpty ||
        amount <= 0 ||
        paid < 0 ||
        (status == InvoiceStatus.paid && paid != amount) ||
        (status == InvoiceStatus.partial && (paid == 0 || paid >= amount)) ||
        ((status == InvoiceStatus.paid || status == InvoiceStatus.partial) &&
            (bookedOn == null || DateTime.tryParse(bookedOn!) == null)) ||
        (status == InvoiceStatus.pending && paid != 0)) {
      throw const FormatException();
    }
  }

  /// Refuse to show a code if the amount or reference differs from the bill.
  static Uint8List _paymentBytes(Map data) {
    final text = data['qr_string'] as String;
    final bytes = base64Decode(data['qr_bytes'] as String);
    final fields = text.split('|');
    final purpose = fields.where((f) => f.startsWith('Purpose=')).single;
    if (fields.first != 'ST00011' ||
        !listEquals(bytes, cp1251Encode(text)) ||
        fields.where((f) => f.startsWith('Sum=')).single !=
            'Sum=${data['amount_kopecks']}' ||
        purpose.substring(8).split(RegExp(r'\s+')).first != data['reference']) {
      throw const FormatException();
    }
    return bytes;
  }

  bool canReceive(int kopecks) =>
      (status == InvoiceStatus.pending || status == InvoiceStatus.review) &&
      paid == 0 &&
      amount == kopecks;
}

class QrBankTransfer {
  final int id;
  final int amount;
  final String bookedOn;
  final String purpose;
  final String reason;
  final String? reference;
  final bool canMatch;
  final bool canResolve;

  QrBankTransfer._(Map data)
    : id = data['id'] as int,
      amount = data['amount_kopecks'] as int,
      bookedOn = data['booked_on'] as String,
      purpose = data['purpose'] as String,
      reason = data['reason'] as String,
      reference = data['reference'] as String?,
      canMatch = data['can_match'] == true,
      canResolve = data['can_resolve'] == true && data['can_match'] != true;
}

class QrResolution {
  final QrBankTransfer transfer;
  final String revision;
  final String bankId;
  final int document;
  final int statement;
  final int entry;
  final int requested;
  final int? debt;
  final String account;
  final List<String> actions;
  final List<String> directions;

  QrResolution._(this.transfer, Map data)
    : revision = data['revision'] as String,
      bankId = data['bank_id'] as String,
      account = data['personal_account'] as String,
      document = data['payment_document_id'] as int,
      statement = data['statement_id'] as int,
      entry = data['entry_id'] as int,
      requested = data['invoice_kopecks'] as int,
      debt = data['debt_kopecks'] as int?,
      actions = List.unmodifiable((data['actions'] as List).cast<String>()),
      directions = List.unmodifiable(
        (data['directions'] as List).cast<String>(),
      ) {
    if (transfer.id != data['review_id'] ||
        transfer.reference != data['reference'] ||
        !QrInvoice.referencePattern.hasMatch(transfer.reference ?? '') ||
        transfer.bookedOn != data['booked_on'] ||
        transfer.amount != data['amount_kopecks'] ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(revision) ||
        bankId.trim().isEmpty ||
        account.trim().isEmpty ||
        [
          statement,
          document,
          entry,
          transfer.amount,
          requested,
        ].any((i) => i <= 0) ||
        actions.isEmpty ||
        actions.any(
          (v) => !{'partial', 'advance', 'refund', 'clarify'}.contains(v),
        ) ||
        directions.any((v) => !{'uk', 'rso', 'common'}.contains(v)) ||
        (actions.contains('partial') &&
            (transfer.amount >= requested || debt != requested)) ||
        (actions.contains('advance') && debt != 0)) {
      throw const FormatException();
    }
  }
}

class QrDecision {
  final String action;
  final int amount;
  final String reference;
  final String reason;
  final String bankId;
  final String date;
  final String actor;
  final int entry;
  final int statement;
  final int? payment;

  QrDecision._(Map data)
    : action = data['action'] as String,
      amount = data['amount_kopecks'] as int,
      reference = data['reference'] as String,
      reason = data['reason'] as String,
      bankId = data['bank_id'] as String,
      date = data['decided_at'] as String,
      actor =
          data['reviewer_name'] as String? ?? 'Сотрудник № ${data['actor_id']}',
      entry = data['entry_id'] as int,
      statement = data['statement_id'] as int,
      payment = data['payment_id'] as int? {
    if (!QrInvoice.referencePattern.hasMatch(reference) ||
        amount <= 0 ||
        !{'partial', 'advance', 'refund', 'clarify'}.contains(action) ||
        entry <= 0 ||
        statement <= 0 ||
        (payment != null && payment! <= 0)) {
      throw const FormatException();
    }
  }
}

typedef QrDecisionPage = ({List<QrDecision> items, bool more});

typedef QrTransferPage = ({List<QrBankTransfer> items, int total});

/// QR operations must not inherit offline snapshots, retries or local writes.
/// No endpoint here can declare that a bank transfer has occurred.
class QrPaymentsService {
  QrPaymentsService(
    this._dio, {
    required this.canIssue,
    required this.canReview,
  });
  final Dio _dio;
  final bool canIssue;
  final bool canReview;
  final _cancel = CancelToken();
  final _generation = TenantService.sessionGeneration;

  void close() => _cancel.cancel();

  void _check({bool review = false}) {
    if (_cancel.isCancelled ||
        _generation != TenantService.sessionGeneration ||
        !canIssue ||
        review && !canReview) {
      throw StateError('Нет доступа к платежам в этом сеансе.');
    }
  }

  Future<dynamic> _request(
    String path, {
    Map<String, Object>? query,
    Map<String, Object>? body,
  }) async {
    _check(review: path.startsWith('/reviews'));
    final response = await _dio.request<dynamic>(
      '/qr-payments$path',
      data: body,
      queryParameters: query,
      cancelToken: _cancel,
      options: Options(
        method: body == null ? 'GET' : 'POST',
        followRedirects: false,
        headers: {
          'Cache-Control': 'no-store',
          if (body != null) 'Idempotency-Key': const Uuid().v4(),
        },
        extra: {
          httpOnlyExtraKey: true,
          offlineNoStoreExtraKey: true,
          offlineSkipFallbackExtraKey: true,
          retrySkipExtraKey: true,
          if (body != null) skipAuthReplayExtraKey: true,
        },
      ),
    );
    _check();
    if (response.extra[offlineCacheExtraKey] == true) {
      throw const FormatException();
    }
    return response.data;
  }

  Future<QrInvoice?> latest(int documentId) async {
    final data = await _request(
      '/invoices',
      query: {'payment_document_id': documentId},
    );
    if (data == null) return null;
    final invoice = QrInvoice._(data as Map);
    if (invoice.documentId != documentId) throw const FormatException();
    return invoice;
  }

  Future<QrInvoice> issue(int documentId) async {
    final invoice = QrInvoice._(
      await _request('/invoices', body: {'payment_document_id': documentId})
          as Map,
    );
    if (invoice.documentId != documentId) throw const FormatException();
    return invoice;
  }

  Future<QrInvoice> find(String reference) async {
    if (!QrInvoice.referencePattern.hasMatch(reference)) {
      throw const FormatException();
    }
    final invoice = QrInvoice._(await _request('/invoices/$reference') as Map);
    if (invoice.reference != reference) throw const FormatException();
    return invoice;
  }

  Future<QrTransferPage> reviews(int offset) async {
    final page =
        await _request('/reviews', query: {'offset': offset, 'limit': 50})
            as Map;
    return (
      items: (page['items'] as List)
          .map((item) => QrBankTransfer._(item as Map))
          .toList(),
      total: page['total'] as int,
    );
  }

  Future<QrDecisionPage> history(int offset) async {
    final page =
        await _request(
              '/reviews/decisions',
              query: {'offset': offset, 'limit': 50},
            )
            as Map;
    return (
      items: (page['items'] as List)
          .map((item) => QrDecision._(item as Map))
          .toList(),
      more: page['has_more'] == true,
    );
  }

  Future<QrResolution> options(QrBankTransfer transfer) async {
    if (!transfer.canResolve) throw const FormatException();
    return QrResolution._(
      transfer,
      await _request('/reviews/${transfer.id}/options') as Map,
    );
  }

  Future<int?> resolve(
    QrResolution option,
    String action,
    String? direction,
    String reason,
  ) async {
    final credit = option.transfer;
    final allocate = action == 'partial' || action == 'advance';
    if (!option.actions.contains(action) ||
        (allocate
            ? !option.directions.contains(direction)
            : direction != null) ||
        reason.trim().length < 8 ||
        reason.trim().length > 200) {
      throw const FormatException();
    }
    final result =
        await _request(
              '/reviews/${credit.id}/resolve',
              body: {
                'action': action,
                'revision': option.revision,
                'reason': reason.trim(),
                'direction': ?direction,
              },
            )
            as Map;
    final id = result['payment_id'] as int?;
    if (result['review_id'] != credit.id ||
        result['action'] != action ||
        result['entry_id'] != option.entry ||
        result['bank_id'] != option.bankId ||
        result['amount_kopecks'] != credit.amount ||
        result['reason'] != reason.trim() ||
        (allocate ? (id ?? 0) <= 0 : id != null)) {
      throw const FormatException();
    }
    return id;
  }

  Future<QrInvoice> match(
    QrBankTransfer transfer,
    QrInvoice invoice,
    String reason,
  ) async {
    if (!transfer.canMatch ||
        !invoice.canReceive(transfer.amount) ||
        reason.trim().length < 8 ||
        reason.trim().length > 200) {
      throw const FormatException();
    }
    final result = QrInvoice._(
      await _request(
            '/reviews/${transfer.id}/match',
            body: {'reference': invoice.reference, 'reason': reason.trim()},
          )
          as Map,
    );
    if (result.reference != invoice.reference ||
        result.accountId != invoice.accountId ||
        result.documentId != invoice.documentId ||
        result.amount != transfer.amount ||
        result.status != InvoiceStatus.paid) {
      throw const FormatException();
    }
    return result;
  }
}

bool isQrBankDisconnected(Object error) {
  if (error is! DioException || error.response?.statusCode != 503) return false;
  final data = error.response?.data;
  return data is Map &&
      data['detail'] == 'Банковская сверка по QR для организации не подключена';
}

String qrFailure(Object error) {
  if (error is DioException) {
    final extra = error.requestOptions.extra;
    if (extra[authRefreshOfflineExtraKey] == true) {
      return 'Нет связи для обновления сеанса. После восстановления связи проверьте результат операции.';
    }
    if (extra[authRefreshNoReplayExtraKey] == true) {
      return 'Сеанс обновлён. Операция не повторялась. Проверьте результат перед новой отправкой.';
    }
    if (isQrBankDisconnected(error)) {
      return 'Банковская сверка по QR не подключена. Для перевода используйте '
          'QR-код в обычной квитанции. Сейчас поступление нужно проверить вручную. '
          'Автоматическое зачисление в кассу начнётся только после подключения '
          'банковской выписки организации.';
    }
    final data = error.response?.data;
    if (error.response?.statusCode == 409 && data is Map) {
      final detail = data['detail'];
      if (detail is String) {
        if (detail.contains('Разделите начисления')) {
          return 'Проверьте получателей в документе и разделите суммы по счетам перед выдачей QR.';
        }
        if (detail.contains('До выяснения')) {
          return 'В банке проведите строку выписки как «До выяснения». Сверьте номер, сумму и дату, затем обновите перевод.';
        }
        if (detail.startsWith('Проверьте банковский счёт получателя')) {
          return 'Проверьте банковский счёт получателя в финансах.';
        }
        if (detail.startsWith('Сверка изменилась') ||
            detail.contains('уже принято решение')) {
          return 'Данные перевода изменились. Обновите список перед продолжением.';
        }
      }
    }
    return switch (error.response?.statusCode) {
      401 ||
      403 => 'Доступ к платежам закрыт. Проверьте права и войдите заново.',
      404 => 'Счёт не найден или сервер ещё не поддерживает сверку по QR.',
      503 =>
        'Сервис недоступен. Проверьте подключение банковской выписки для организации.',
      400 || 409 || 422 =>
        'Операцию выполнить нельзя. Обновите счёт и проверьте долг, сумму и реквизиты.',
      _ =>
        'Не удалось получить подтверждение от сервера. Проверьте связь и обновите данные.',
    };
  }
  return 'Не удалось проверить данные. Обновите страницу.';
}
