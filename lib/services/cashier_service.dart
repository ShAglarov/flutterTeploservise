import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../models/cashier_detail_models.dart';
import '../utils/api_json.dart' show asDoubleOrNull;
import '../utils/offline_write.dart' show deletionVersion;
import 'base_api_service.dart';
import 'offline_cache_interceptor.dart';

final cashierServiceProvider = Provider<CashierService>((ref) {
  return CashierService(ref.watch(dioProvider));
});

/// Результат загрузки карточки документа с метаданными офлайн-кэша.
class CashierDetailsLoadResult {
  final CashierDocumentDetails details;
  final bool servedFromCache;
  final DateTime? cachedAt;

  const CashierDetailsLoadResult({
    required this.details,
    this.servedFromCache = false,
    this.cachedAt,
  });
}

/// Типизированный API-клиент «Карточки документа» (касса, предпросмотр, чеки).
class CashierService {
  final Dio _dio;
  static const _uuid = Uuid();

  CashierService(this._dio);

  Future<CashierDetailsLoadResult> getDetails(int docId) async {
    final resp = await _dio.get(
      '/payment-documents/$docId/details',
      options: Options(extra: const {paymentWindowReadKey: true}),
    );
    final fromCache = resp.extra[offlineCacheExtraKey] == true;
    final savedAtRaw = resp.extra[offlineCacheSavedAtExtraKey]?.toString();
    final map = Map<String, dynamic>.from(resp.data as Map);
    return CashierDetailsLoadResult(
      details: CashierDocumentDetails.fromJson(map),
      servedFromCache: fromCache,
      cachedAt: savedAtRaw != null ? DateTime.tryParse(savedAtRaw) : null,
    );
  }

  Future<List<Map<String, dynamic>>> getXlsDetails(int accountId) async {
    final resp = await _dio.get('/import/xls-details/$accountId');
    final list = (resp.data as List?) ?? const [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<CashierOperationsPage> getOperations(
    int docId, {
    int limit = 200,
    int offset = 0,
  }) async => CashierOperationsPage.fromJson(
    await getOperationsSnapshot(docId, limit: limit, offset: offset, fresh: false),
  );

  /// При сверке проверяем принадлежность и полноту ответа до записи в Drift.
  Future<Map<String, dynamic>> getOperationsSnapshot(
    int docId, {
    int limit = 200,
    required int offset,
    required bool fresh,
  }) async {
    final resp = await _dio.get(
      '/payment-documents/$docId/operations',
      queryParameters: {'limit': limit, 'offset': offset},
      options: fresh ? Options(extra: {
        offlineBypassExtraKey: true, offlineNoStoreExtraKey: true,
      }) : null,
    );
    final raw = Map<String, dynamic>.from(resp.data as Map);
    if (fresh && (resp.extra[offlineCacheExtraKey] == true ||
        raw['operations'] is! List || raw['total'] is! int || raw['offset'] is! int ||
        raw['truncated'] is! bool || (raw['operations'] as List).any((op) =>
            op is! Map || op['source'] == 'offline_outbox' ||
            op['payment_document_id'] != null && op['payment_document_id'] != docId ||
            op['doc_id'] != null && op['doc_id'] != docId))) {
      throw StateError('Не удалось проверить журнал операций документа.');
    }
    return raw;
  }

  /// Read-only предпросмотр «Было → Стало» для любой кассирской операции.
  Future<OperationPreviewResult> previewOperation(
    int docId,
    Map<String, dynamic> body, {
    CancelToken? cancelToken,
  }) async {
    final resp = await _dio.post(
      '/payment-documents/$docId/preview-operation',
      data: body,
      cancelToken: cancelToken,
    );
    return OperationPreviewResult.fromJson(
      Map<String, dynamic>.from(resp.data as Map),
    );
  }

  Map<String, String> _mutationHeaders({
    required String idempotencyKey,
    String? ifUnmodifiedSince,
  }) =>
      {
        'Idempotency-Key': idempotencyKey,
        if (ifUnmodifiedSince != null && ifUnmodifiedSince.isNotEmpty)
          'If-Unmodified-Since': ifUnmodifiedSince,
      };

  Future<Map<String, dynamic>> pay(
    int docId,
    Map<String, dynamic> payload, {
    String? ifUnmodifiedSince,
  }) async {
    final txId = payload['client_tx_id']?.toString() ?? _uuid.v4();
    final resp = await _dio.post(
      '/payment-documents/$docId/pay',
      data: payload,
      options: Options(
        headers: _mutationHeaders(
          idempotencyKey: txId,
          ifUnmodifiedSince: ifUnmodifiedSince,
        ),
      ),
    );
    return Map<String, dynamic>.from(resp.data as Map);
  }

  Future<Map<String, dynamic>> payAuto(
    int docId,
    Map<String, dynamic> payload, {
    String? ifUnmodifiedSince,
  }) async {
    final txId = payload['client_tx_id']?.toString() ?? _uuid.v4();
    final resp = await _dio.post(
      '/payment-documents/$docId/pay-auto',
      data: payload,
      options: Options(
        headers: _mutationHeaders(
          idempotencyKey: txId,
          ifUnmodifiedSince: ifUnmodifiedSince,
        ),
      ),
    );
    return Map<String, dynamic>.from(resp.data as Map);
  }

  Future<Map<String, dynamic>> recalc(
    int docId,
    Map<String, dynamic> payload, {
    String? ifUnmodifiedSince,
  }) async {
    final txId = payload['client_tx_id']?.toString() ?? _uuid.v4();
    final resp = await _dio.post(
      '/payment-documents/$docId/recalc',
      data: payload,
      options: Options(
        headers: _mutationHeaders(
          idempotencyKey: txId,
          ifUnmodifiedSince: ifUnmodifiedSince,
        ),
      ),
    );
    return Map<String, dynamic>.from(resp.data as Map);
  }

  Future<Map<String, dynamic>> charge(
    int docId,
    Map<String, dynamic> payload, {
    String? ifUnmodifiedSince,
  }) async {
    final txId = payload['client_tx_id']?.toString() ?? _uuid.v4();
    final resp = await _dio.post(
      '/payment-documents/$docId/charge',
      data: payload,
      options: Options(
        headers: _mutationHeaders(
          idempotencyKey: txId,
          ifUnmodifiedSince: ifUnmodifiedSince,
        ),
      ),
    );
    return Map<String, dynamic>.from(resp.data as Map);
  }

  Future<Map<String, dynamic>> correct(
    int docId,
    Map<String, dynamic> payload, {
    String? ifUnmodifiedSince,
  }) async {
    final txId = payload['client_tx_id']?.toString() ?? _uuid.v4();
    final resp = await _dio.post(
      '/payment-documents/$docId/correct',
      data: payload,
      options: Options(
        headers: _mutationHeaders(
          idempotencyKey: txId,
          ifUnmodifiedSince: ifUnmodifiedSince,
        ),
      ),
    );
    return Map<String, dynamic>.from(resp.data as Map);
  }

  Future<Map<String, dynamic>> undo(
    int docId, {
    String? ifUnmodifiedSince,
    String? reason,
    Map<String, dynamic>? receiptChange,
  }) async {
    final resp = await _dio.post(
      '/payment-documents/$docId/undo',
      data: receiptChange ?? (reason == null || reason.trim().isEmpty ? null : {'reason': reason.trim()}),
      options: Options(
        headers: _mutationHeaders(
          idempotencyKey: _uuid.v4(),
          ifUnmodifiedSince: ifUnmodifiedSince,
        ),
      ),
    );
    return Map<String, dynamic>.from(resp.data as Map);
  }

  Future<Map<String, dynamic>> redo(
    int docId, {
    String? ifUnmodifiedSince,
    String? reason,
    Map<String, dynamic>? receiptChange,
  }) async {
    final resp = await _dio.post(
      '/payment-documents/$docId/redo',
      data: receiptChange ?? (reason == null || reason.trim().isEmpty ? null : {'reason': reason.trim()}),
      options: Options(
        headers: _mutationHeaders(
          idempotencyKey: _uuid.v4(),
          ifUnmodifiedSince: ifUnmodifiedSince,
        ),
      ),
    );
    return Map<String, dynamic>.from(resp.data as Map);
  }

  Future<ReceiptDataModel> getReceiptData(
    int docId, {
    String? txGroupId,
    int? operationId,
  }) async {
    final key = (docId: docId, txGroupId: txGroupId, operationId: operationId);
    if (!key.isValid) throw const FormatException('Проверьте выбранную операцию.');
    final params = <String, dynamic>{};
    if (txGroupId != null) {
      params['tx_group_id'] = txGroupId;
    }
    if (operationId != null) {
      params['operation_id'] = operationId;
    }
    final resp = await _dio.get(
      '/payment-documents/$docId/receipt-data',
      queryParameters: params.isEmpty ? null : params,
    );
    final data = Map<String, dynamic>.from(resp.data as Map);
    // У операции нельзя подставлять totals.paid всего документа из старого ответа.
    if (key.isOperation && asDoubleOrNull(data['total_paid'])?.isFinite != true) {
      throw const FormatException('Нет суммы выбранной оплаты.');
    }
    final receipt = ReceiptDataModel.fromJson(data);
    if (!key.matches(receipt)) {
      throw const FormatException('Получен чек другого документа или операции.');
    }
    return resp.extra[offlineCacheExtraKey] == true ? receipt.cachedReceipt : receipt;
  }

  Future<Uint8List> downloadServerReceiptPdf(int docId) async {
    final resp = await _dio.get(
      '/receipts/preview/$docId',
      options: Options(
        responseType: ResponseType.bytes,
        receiveTimeout: const Duration(minutes: 2),
      ),
    );
    return Uint8List.fromList((resp.data as List).cast<int>());
  }

  Future<void> deleteDocument(int docId, {required String ifUnmodifiedSince}) async {
    final version = deletionVersion(ifUnmodifiedSince);
    if (docId <= 0 || version == null) {
      throw const FormatException('Обновите платёжный документ перед удалением.');
    }
    await _dio.delete(
      '/payment-documents/$docId',
      options: Options(headers: _mutationHeaders(
        idempotencyKey: _uuid.v4(),
        ifUnmodifiedSince: version,
      )),
    );
  }
}
