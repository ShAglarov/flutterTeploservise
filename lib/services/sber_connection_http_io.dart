import 'package:dio/dio.dart';

class SberHttp {
  SberHttp({HttpClientAdapter? adapter}) {
    if (adapter != null) _client.httpClientAdapter = adapter;
  }

  final _client = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      sendTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      followRedirects: false,
      maxRedirects: 0,
      responseType: ResponseType.plain,
      validateStatus: (_) => true,
    ),
  );

  bool allows(Uri target) => target.isScheme('https');

  Future<(int, String)> send(
    Uri target,
    Map<String, String> headers,
    String? body,
  ) async {
    final response = await _client.requestUri<String>(
      target,
      data: body,
      options: Options(method: body == null ? 'GET' : 'POST', headers: headers),
    );
    return (response.statusCode ?? 0, response.data ?? '');
  }

  void close() => _client.close(force: true);
}
