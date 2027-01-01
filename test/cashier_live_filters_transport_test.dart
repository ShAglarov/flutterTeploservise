import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/cashier_attribution.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/utils/error_message_mapper.dart';

// Exercise the real read ownership and response acknowledgement checks.
// Saving is recorded without opening a device database.
class _Store implements OfflineCacheStore {
  int saves = 0;
  @override
  Object version(String path) => 1;
  @override
  Future<bool> saveIfCurrent(
    String path,
    Object token,
    Future<void> Function() save,
  ) async {
    saves++;
    return false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _warning =
    'Сервер не подтвердил фильтр по кассе или кассиру. Обновите список.';
const _url = 'https://cashier.invalid/api/v1';
const _desk = CashierAttribution(cashierId: 8, cashAccountId: 11);

class _Server implements HttpClientAdapter {
  String? signature = '8:11';
  void Function()? beforeReply;
  int wsReads = 0, httpReads = 0;
  Map<String, String> get headers => {
    'content-type': 'application/json',
    'x-cashier-filter': ?signature,
  };
  String body(String path) => jsonEncode(
    path.endsWith('/statistics')
        ? {'matched_paid': 30.30, 'total_paid': 74.81}
        : {
            'items': [
              {'id': 42, 'matched_paid': 30.30, 'total_paid': 74.81},
            ],
            'total': 1,
          },
  );
  void connect(RealtimeTransport socket) {
    socket.open(_url, (frame) {
      if (frame['type'] != 'query') return;
      wsReads++;
      beforeReply?.call();
      final params = Uri.splitQueryString(frame['query'] as String);
      expect(params['cashier_id'], '8');
      expect(params['cash_account_id'], '11');
      socket.handle({
        'type': 'result',
        'v': 3,
        'request_id': frame['request_id'],
        'status': 200,
        'headers': headers,
        'body': body(frame['path'] as String),
      });
    });
    socket.handle({
      'type': 'ready',
      'v': 3,
      'organization_id': 3,
      'user_id': 8,
      'rpc': true,
    });
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    httpReads++;
    beforeReply?.call();
    return ResponseBody.fromString(
      body(options.path),
      200,
      headers: headers.map((name, value) => MapEntry(name, [value])),
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late RealtimeTransport socket;
  late Dio dio;
  late _Server server;
  late _Store store;
  var allowed = true;
  setUp(() {
    allowed = true;
    socket = RealtimeTransport(() => 3);
    server = _Server();
    store = _Store();
    dio = Dio(
      BaseOptions(baseUrl: _url, headers: {'Authorization': 'Bearer test'}),
    );
    dio.httpClientAdapter = RealtimeAdapter(
      server,
      socket,
      sessionKey: (_) => (1, 3, 8),
    );
    dio.interceptors.addAll([
      RetryInterceptor(dio: dio),
      OfflineCacheInterceptor(
        () => store,
        () => false,
        isActive: () => true,
        canRead: (_) => allowed,
        sessionKey: () => (1, 3, 8),
      ),
    ]);
    addTearDown(() {
      socket.detach();
      dio.close();
    });
  });

  Future<Response<dynamic>> read(String path) async {
    final params = buildPaymentDocumentsQueryParams(
      cashier: _desk,
      sortBy: 'period_date',
      sortOrder: 'desc',
      periodDate: '2026-01-01',
    );
    if (!path.endsWith('/statistics')) params.addAll({'limit': 100, 'skip': 0});
    final response = await dio.get(
      path,
      options: Options(extra: const {paymentWindowReadKey: true}),
      queryParameters: params,
    );
    CashierAttribution.verify(
      params,
      response.headers.value(CashierAttribution.header),
    );
    return response;
  }

  test('Обычная отмена не раскрывает её причину или адрес запроса', () {
    final err = DioException.requestCancelled(
      requestOptions: RequestOptions(path: '/payment-documents/'),
      reason: 'sensitive info',
      stackTrace: StackTrace.current,
    );
    expect(ErrorMessageMapper.map(err), 'Операция отменена');
    expect(formatPaymentExportError(err), 'Экспорт отменён.');
  });

  for (final ws in [true, false]) {
    final mode = ws ? 'WebSocket' : 'HTTP';
    test(
      '$mode отказ в доступе во время GET не подменяется ошибкой фильтра',
      () async {
        if (ws) server.connect(socket);
        server.beforeReply = () => allowed = false;
        server.signature = null;
        try {
          await read('/payment-documents/');
          fail('Получен ответ после отзыва прав');
        } on DioException catch (e) {
          expect(e.type, DioExceptionType.cancel);
          expect(ErrorMessageMapper.map(e), 'Операция отменена');
          expect(e.error, 'Изменился доступ к документам');
        }
        expect(store.saves, 0);
      },
    );
    test('$mode подтверждает кассира и кассу для списка и сводки', () async {
      if (ws) server.connect(socket);
      final docs = await read('/payment-documents/');
      final stats = await read('/payment-documents/statistics');
      expect(docs.data['items'].single['matched_paid'], 30.30);
      expect(stats.data['matched_paid'], 30.30);
      expect(server.wsReads, ws ? 2 : 0);
      expect(server.httpReads, ws ? 0 : 2);
      expect(store.saves, 2);
    });
    test(
      '$mode не принимает ответ без подтверждения фильтра или с другой кассой',
      () async {
        if (ws) server.connect(socket);
        for (final invalid in [null, '8:12']) {
          server.signature = invalid;
          for (final path in [
            '/payment-documents/',
            '/payment-documents/statistics',
          ]) {
            try {
              await read(path);
              fail('Получен неподтверждённый ответ');
            } on DioException catch (e) {
              expect(e.type, DioExceptionType.cancel);
              expect(e.requestOptions.cancelToken, isNull);
              expect(ErrorMessageMapper.map(e), _warning);
              expect(formatPaymentExportError(e), _warning);
              expect(e.toString(), _warning);
            }
          }
        }
        expect(server.wsReads, ws ? 4 : 0);
        expect(server.httpReads, ws ? 0 : 4);
        expect(store.saves, 0);
      },
    );
  }
}
