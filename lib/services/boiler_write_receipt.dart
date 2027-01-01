import 'package:dio/dio.dart';

import '../utils/network_errors.dart';
import 'offline_cache_interceptor.dart';
import 'retry_interceptor.dart';

/// Retain only the receipt coordinates. Never hold the request, its payload
/// or authentication headers while waiting for the connection to return.
class BoilerWriteReceipt {
  final String _key;
  final String _endpoint;
  final int session;
  final String fields;
  final String? createdUuid;

  const BoilerWriteReceipt._(
    this._key,
    this._endpoint,
    this.session,
    this.fields,
    this.createdUuid,
  );

  static BoilerWriteReceipt? interrupted(
    Object error, {
    required int? id,
    required int session,
    required String fields,
    required String? createdUuid,
  }) {
    if (error is! DioException || !isNetworkError(error)) return null;
    final options = error.requestOptions;
    if (options.extra[wsCommandSentKey] != true &&
        options.extra['foreground_receipt'] == null) {
      return null;
    }
    final endpoint = id == null ? '/boiler-houses/' : '/boiler-houses/$id';
    if (options.path != endpoint ||
        options.method != (id == null ? 'POST' : 'PUT')) {
      return null;
    }
    final key =
        options.headers['Idempotency-Key'] ?? options.extra['wsCommandId'];
    if (key is! String || key.isEmpty) return null;
    return BoilerWriteReceipt._(
      key,
      '${options.method} ${options.uri.path}',
      session,
      fields,
      createdUuid,
    );
  }

  /// The existing outbox owns all delivery decisions. This is read-only.
  Future<String?> check(Dio dio) async {
    final response = await dio.get(
      '/sync/write-receipt',
      options: Options(
        headers: {'X-Command-Key': _key, 'X-Command-Endpoint': _endpoint},
        extra: const {offlineNoStoreExtraKey: true, retrySkipExtraKey: true},
      ),
    );
    if (response.statusCode != 200 ||
        response.extra[offlineCacheExtraKey] == true ||
        response.data is! Map) {
      return null;
    }
    return switch (response.data['state']) {
      'confirmed' => 'confirmed',
      'rejected' => 'rejected',
      _ => null,
    };
  }
}
