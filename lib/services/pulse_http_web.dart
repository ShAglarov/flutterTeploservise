import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:web/web.dart' as web;

/// XHR автоматически проходит 3xx. Для запросов с запретом перехода
/// используем Fetch, который может остановиться до обращения к другому URL.
Dio createPulseDio([BaseOptions? options]) {
  final dio = Dio(options);
  dio.httpClientAdapter = _RedirectPolicy(dio.httpClientAdapter);
  return dio;
}

extension type _Headers(JSObject _) implements JSObject {
  external void forEach(JSFunction callback);
}

class _RedirectPolicy implements HttpClientAdapter {
  _RedirectPolicy(this._standard);
  final HttpClientAdapter _standard;
  final _pending = <web.AbortController>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.followRedirects) {
      return _standard.fetch(options, requestStream, cancelFuture);
    }

    final controller = web.AbortController();
    _pending.add(controller);
    cancelFuture?.then((_) => controller.abort());
    final timeout =
        (options.connectTimeout ?? Duration.zero) +
        (options.receiveTimeout ?? Duration.zero);
    var timedOut = false;
    final timer = timeout > Duration.zero
        ? Timer(timeout, () {
            timedOut = true;
            controller.abort();
          })
        : null;
    try {
      final headers = web.Headers();
      options.headers.forEach((key, value) {
        if (key.toLowerCase() == Headers.contentLengthHeader) return;
        headers.set(
          key,
          value is Iterable ? value.join(', ') : value.toString(),
        );
      });
      Uint8List? bytes;
      if (requestStream != null) {
        final body = BytesBuilder(copy: false);
        await for (final chunk in requestStream) {
          body.add(chunk);
        }
        bytes = body.takeBytes();
      }

      final response = await web.window
          .fetch(
            options.uri.toString().toJS,
            web.RequestInit(
              method: options.method,
              signal: controller.signal,
              headers: headers,
              body: bytes?.toJS,
              credentials: 'omit',
              cache: 'no-store',
              redirect: 'error',
              referrerPolicy: 'no-referrer',
            ),
          )
          .toDart;
      if (bytes != null) {
        options.onSendProgress?.call(bytes.length, bytes.length);
      }
      final received = <String, List<String>>{};
      _Headers(response.headers).forEach(
        ((String value, String name) {
          received[name] = [value];
        }).toJS,
      );
      final data = (await response.arrayBuffer().toDart).toDart.asUint8List();
      return ResponseBody.fromBytes(
        data,
        response.status,
        headers: received,
        statusMessage: response.statusText,
      );
    } on DioException {
      rethrow;
    } catch (_) {
      if (timedOut) {
        throw DioException.receiveTimeout(
          timeout: timeout,
          requestOptions: options,
        );
      }
      if (controller.signal.aborted) {
        throw DioException.requestCancelled(
          requestOptions: options,
          reason: 'Запрос отменён',
        );
      }
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'Браузер не получил ответ без перенаправления.',
      );
    } finally {
      timer?.cancel();
      _pending.remove(controller);
    }
  }

  @override
  void close({bool force = false}) {
    if (force) {
      for (final request in _pending) {
        request.abort();
      }
    }
    _standard.close(force: force);
  }
}
