import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../database/offline_identity.dart';
import '../services/base_api_service.dart';
import '../services/offline_cache_interceptor.dart';
import '../services/permission_service.dart';
import '../services/realtime_transport.dart';
import '../services/retry_interceptor.dart';
import '../services/tenant_service.dart';
import '../utils/network_errors.dart';

/// Используйте ObjectKey(api) для состояния экрана. Диалог должен сохранить
/// исходный экземпляр API и закрыться, если он больше не принадлежит сеансу.
final financeApiProvider = Provider<FinanceApi>((ref) {
  ref.watch(currentOrganizationProvider);
  ref.watch(currentOrganizationFunctionProvider);
  ref.watch(tenantSessionProvider);
  ref.watch(offlineIdentityProvider);
  ref.watch(permissionStateProvider.select((p) => (p.isLoaded, p.version)));
  final api = FinanceApi(ref.watch(dioProvider));
  ref.onDispose(api.close);
  return api;
});

class FinanceApi {
  FinanceApi(this._dio);

  final Dio _dio;
  final _session = TenantService.sessionGeneration;
  final _pending = <CancelToken>{};
  bool _closed = false;

  void close() {
    _closed = true;
    for (final token in _pending) {
      token.cancel();
    }
    _pending.clear();
  }

  void _checkSession() {
    if (_closed || TenantService.sessionGeneration != _session) {
      throw const _SessionChanged();
    }
  }

  // Параметры передаются отдельно. Случайный абсолютный адрес или переход
  // в соседний раздел не должны получить ни токен, ни финансовые данные.
  static final _route = RegExp(
    r'^/(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_-]+(?:\.[A-Za-z0-9]+)?/?$',
  );

  Future<dynamic> _request(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? query,
    bool download = false,
  }) async {
    _checkSession();
    if (!_route.hasMatch(path)) {
      throw ArgumentError('Некорректный адрес запроса');
    }
    final write = method != 'GET';
    final token = CancelToken();
    _pending.add(token);
    try {
      final result = await _dio.request<dynamic>(
        '/finance$path',
        data: data,
        queryParameters: query,
        cancelToken: token,
        options: Options(
          method: method,
          responseType: download ? ResponseType.bytes : ResponseType.json,
          followRedirects: false,
          sendTimeout: data is FormData ? const Duration(minutes: 2) : null,
          receiveTimeout: download ? const Duration(minutes: 2) : null,
          headers: {
            'Cache-Control': 'no-store',
            if (write) 'Idempotency-Key': const Uuid().v4(),
          },
          // Исключаем локальные снимки, отложенные команды и повтор после
          // обрыва связи или обновления токена. Без сети запрос отклоняется.
          extra: {
            httpOnlyExtraKey: true,
            offlineNoStoreExtraKey: true,
            offlineSkipFallbackExtraKey: true,
            retrySkipExtraKey: true,
            if (write) skipAuthReplayExtraKey: true,
          },
        ),
      );
      _checkSession();
      return result.data;
    } catch (_) {
      _checkSession();
      rethrow;
    } finally {
      _pending.remove(token);
    }
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _request('GET', path, query: query);

  Future<dynamic> post(String path, [Object? data]) =>
      _request('POST', path, data: data);

  Future<dynamic> put(String path, [Object? data]) =>
      _request('PUT', path, data: data);

  Future<dynamic> patch(String path, [Object? data]) =>
      _request('PATCH', path, data: data);

  Future<dynamic> delete(String path) => _request('DELETE', path);

  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) async {
    final data = await _request('GET', path, query: query, download: true);
    if (data is! List<int> || data.isEmpty) throw const FormatException();
    return data is Uint8List ? data : Uint8List.fromList(data);
  }
}

class _SessionChanged implements Exception {
  const _SessionChanged();
}

String financeError(Object error) {
  if (error is _SessionChanged ||
      error is DioException && CancelToken.isCancel(error)) {
    return 'Сеанс или права изменились. Откройте раздел заново.';
  }
  const offline = 'Для работы с финансами нужна связь с сервером.';
  const unexpected = 'Не удалось получить данные. Обновите страницу.';
  if (error is! DioException) {
    return isNetworkError(error) ? offline : unexpected;
  }
  if (error.requestOptions.extra[offlineShortCircuitExtraKey] == true) {
    return offline;
  }
  final status = error.response?.statusCode;
  if (status == null || status >= 500 || status == 408) {
    if (error.requestOptions.method != 'GET') {
      return 'Сервер не подтвердил операцию. Проверьте журнал и остатки перед повтором.';
    }
    return isNetworkError(error) ? offline : unexpected;
  }
  if (status == 401) return 'Сеанс истёк. Проверьте вход в приложение.';
  if (status == 403) return 'Недостаточно прав для этой операции.';
  if (status == 404) return 'Запись не найдена или больше недоступна.';
  if (status == 413) {
    return 'Файл слишком большой. Выберите файл меньшего размера.';
  }
  if (status == 429) return 'Слишком много запросов. Подождите немного.';
  // Показываем только короткое объяснение отказа. Трассировки, исходные
  // поля валидатора, заголовки и адреса запросов не выводим.
  if (const {400, 409, 422}.contains(status)) {
    final body = error.response?.data;
    final detail = body is Map ? body['detail'] : null;
    final message = detail is Map ? detail['message'] : detail;
    if (message is String &&
        message.length <= 240 &&
        RegExp(
          r'^[А-Яа-яЁё][А-Яа-яЁё0-9 .,!?№:()«»₽%–—−+\u00A0\u202F-]*$',
        ).hasMatch(message)) {
      return message;
    }
  }
  return switch (status) {
    400 || 422 => 'Проверьте заполненные поля и сумму.',
    409 => 'Данные изменились. Обновите страницу и проверьте операцию.',
    _ => unexpected,
  };
}

/// Денежные суммы передаются в целых копейках, в том числе в веб-клиенте.
String formatMoney(int cents) {
  final digits = cents.toString().replaceFirst('-', '').padLeft(3, '0');
  final split = digits.length - 2;
  final rubles = digits
      .substring(0, split)
      .replaceAllMapped(
        RegExp(r'(\d)(?=(?:\d{3})+$)'),
        (match) => '${match[1]}\u00A0',
      );
  return '${cents < 0 ? '−' : ''}$rubles,${digits.substring(split)}\u00A0₽';
}

// Вид операции задаёт направление движения. В поле суммы знак не вводится.
final _amount = RegExp(
  r'^([0-9]+|[0-9]{1,3}(?:[ \u00A0\u202F][0-9]{3})+)(?:[,.]([0-9]{1,2}))?$',
);

int? parseMoney(String text) {
  final match = _amount.firstMatch(text.trim());
  if (match == null) return null;
  final whole = match[1]!.replaceAll(RegExp(r'[ \u00A0\u202F]'), '');
  final fraction = (match[2] ?? '').padRight(2, '0');
  final cents = int.tryParse('$whole$fraction');
  // Общий предел точного целого для Flutter Web и нативных сборок.
  return cents != null && cents <= 9007199254740991 ? cents : null;
}
