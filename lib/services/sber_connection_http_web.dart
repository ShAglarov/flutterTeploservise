import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// XHR follows redirects automatically. Fetch can reject them before the
/// browser resends any credentials, including same-origin 307/308 redirects.
class SberHttp {
  web.AbortController? _active;

  bool allows(Uri target) =>
      web.window.isSecureContext &&
      target.isScheme('https') &&
      target.origin == web.window.location.origin;

  Future<(int, String)> send(
    Uri target,
    Map<String, String> headers,
    String? body,
  ) async {
    final controller = _active = web.AbortController();
    final timeout = Timer(
      const Duration(seconds: 45),
      () => controller.abort(),
    );
    try {
      final values = web.Headers();
      for (final entry in headers.entries) {
        values.set(entry.key, entry.value);
      }
      final options = web.RequestInit(
        method: body == null ? 'GET' : 'POST',
        headers: values,
        body: body?.toJS,
        mode: 'same-origin',
        redirect: 'error',
        credentials: 'omit',
        cache: 'no-store',
        referrerPolicy: 'no-referrer',
        signal: controller.signal,
      );
      final response = await web.window
          .fetch(target.toString().toJS, options)
          .toDart;
      return (response.status, (await response.text().toDart).toDart);
    } finally {
      _active = null;
      timeout.cancel();
    }
  }

  void close() => _active?.abort();
}
