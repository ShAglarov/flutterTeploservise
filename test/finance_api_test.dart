import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_mutation_router.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/write_receipt.dart';

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() =>
      const PermissionSnapshot(isLoaded: true, version: 1);
  void change() => state = state.copyWith(version: state.version + 1);
}

class _Transport implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final started = Completer<void>();
  int status = 200;
  Completer<ResponseBody>? pending;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (!started.isCompleted) started.complete();
    if (pending != null) return pending!.future;
    if (options.responseType == ResponseType.bytes) {
      return ResponseBody.fromBytes([0, 127, 255], status);
    }
    return ResponseBody.fromString(
      '{"ok":true}',
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('Суммы без округлений и неоднозначных разделителей', () {
    expect(parseMoney(' 0 '), 0);
    expect(parseMoney('0,01'), 1);
    expect(parseMoney('1 234 567,8'), 123456780);
    expect(parseMoney('1\u00A0234.56'), 123456);
    expect(parseMoney('1\u202F234,56'), 123456);
    expect(parseMoney('90 071 992 547 409,91'), 9007199254740991);
    for (final invalid in [
      '',
      ',',
      '.5',
      '12.',
      '-1',
      '+2',
      '1e3',
      '1,009',
      '1,2.0',
      '1 23',
      '4,0 1',
      '500 ₽',
      'NaN',
      '90 071 992 547 409,92',
      '9' * 40,
    ]) {
      expect(parseMoney(invalid), isNull, reason: invalid);
    }
    expect(formatMoney(0), '0,00\u00A0₽');
    expect(formatMoney(-100001), '−1\u00A0000,01\u00A0₽');
    for (final value in [1, 10, 99, 123000, 9007199254740991]) {
      expect(parseMoney(formatMoney(value).replaceFirst('₽', '')), value);
    }
  });

  test('Подсказки не выводят стек, содержимое полей или чужие реквизиты', () {
    String message(int status, Object detail) {
      final options = RequestOptions(path: '/finance/accounts');
      return financeError(
        DioException(
          requestOptions: options,
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: options,
            statusCode: status,
            data: {'detail': detail},
          ),
        ),
      );
    }

    const reason = 'Недостаточно денег в кассе.';
    expect(message(409, reason), reason);
    expect(message(422, {'message': reason}), reason);
    expect(message(500, reason), isNot(contains(reason)));
    expect(message(403, 'permission_denied:finance.read'), contains('прав'));
    expect(
      message(422, [
        {'input': 'Петров', 'msg': 'Ошибка'},
      ]),
      isNot(contains('Петров')),
    );
    expect(
      message(400, 'Ошибка SQL: /tmp/secret.txt'),
      isNot(contains('secret')),
    );
    expect(financeError(StateError('Петров')), isNot(contains('Петров')));
  });

  group('Финансы через общий клиент', () {
    late Dio dio;
    late _Transport remote;
    late FinanceApi api;
    late bool offline;
    late int localReads;

    setUp(() {
      offline = false;
      localReads = 0;
      Never forbidden() {
        localReads++;
        throw StateError('Обращение к общему хранилищу');
      }

      remote = _Transport();
      dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/api/v1'))
        ..httpClientAdapter = remote;
      dio.interceptors.addAll([
        RetryInterceptor(dio: dio, delayFn: (_) async {}),
        OfflineMutationInterceptor(
          repository: forbidden,
          cache: forbidden,
          actor: forbidden,
          offline: () => offline,
          canEdit: () => true,
          hasPermission: (_) => true,
          preferQueue: true,
        ),
        WriteReceiptInterceptor(
          repository: forbidden,
          actor: forbidden,
          online: () => !offline,
          allowReplay: () => true,
        ),
        OfflineCacheInterceptor(forbidden, () => offline),
      ]);
      api = FinanceApi(dio);
    });

    tearDown(() {
      api.close();
      dio.close(force: true);
      expect(localReads, 0);
    });

    test('JSON, файлы и операции обходят кэш и очередь', () async {
      final report = await api.get('/accounts', query: {'page': 3});
      expect(report, {'ok': true});
      final file = FormData.fromMap({
        'file': MultipartFile.fromBytes([0, 1, 2], filename: 'act.pdf'),
      });
      await api.post('/purchases/8/act', file);
      await api.put('/accounts/1', {'name': 'Касса'});
      await api.patch('/accounts/1', {'active': false});
      await api.delete('/accounts/1');
      expect(await api.bytes('/purchases/8/act', query: {'version': 2}), [
        0,
        127,
        255,
      ]);

      expect(remote.requests.map((r) => r.method), [
        'GET',
        'POST',
        'PUT',
        'PATCH',
        'DELETE',
        'GET',
      ]);
      expect(remote.requests.first.uri.path, '/api/v1/finance/accounts');
      expect(remote.requests.first.queryParameters, {'page': 3});
      expect(remote.requests[1].data, same(file));
      expect(remote.requests.last.queryParameters, {'version': 2});
      final keys = <String>{};
      for (final request in remote.requests) {
        expect(request.extra[httpOnlyExtraKey], isTrue);
        expect(request.extra[offlineNoStoreExtraKey], isTrue);
        expect(request.extra[offlineSkipFallbackExtraKey], isTrue);
        expect(request.headers['Cache-Control'], 'no-store');
        expect(RetryInterceptor.canRetryRequest(request), isFalse);
        if (request.method != 'GET') {
          expect(request.extra[skipAuthReplayExtraKey], isTrue);
          expect(request.followRedirects, isFalse);
          keys.add(request.headers['Idempotency-Key'] as String);
        }
      }
      expect(keys, hasLength(4));
    });

    test('Отсутствие связи не приводит к постановке в очередь', () async {
      offline = true;
      for (final send in [
        () => api.get('/accounts'),
        () => api.post('/payroll/payments', {'amount': 100}),
      ]) {
        await expectLater(
          send(),
          throwsA(
            isA<DioException>().having(
              financeError,
              'сообщение',
              contains('связь'),
            ),
          ),
        );
      }
      expect(remote.requests, isEmpty);
    });

    test(
      '3.08. Тайм-аут записи журнала требует сверки без повторного POST',
      () async {
        remote.pending = Completer<ResponseBody>();
        final result = expectLater(
          api.post('/journal/manual', {'amount': 100}),
          throwsA(
            isA<DioException>().having(
              financeError,
              'сообщение',
              contains('Проверьте журнал'),
            ),
          ),
        );
        await remote.started.future;
        final request = remote.requests.single;
        remote.pending!.completeError(
          DioException(
            requestOptions: request,
            type: DioExceptionType.receiveTimeout,
          ),
        );
        await result;
        expect(remote.requests.map((r) => r.method), ['POST']);
      },
    );

    test('Потеря подтверждения не вызывает повторную выплату', () async {
      remote.status = 504;
      await expectLater(
        api.post('/payroll/payments', {'amount': 100}),
        throwsA(
          isA<DioException>().having(
            financeError,
            'сообщение',
            contains('Проверьте журнал'),
          ),
        ),
      );
      expect(remote.requests, hasLength(1));
    });

    test('Адрес ограничен финансовым разделом', () async {
      for (final path in [
        '/../users',
        '/%2e%2e/users',
        '//example.org',
        'https://example.org',
      ]) {
        await expectLater(api.get(path), throwsArgumentError);
      }
      expect(remote.requests, isEmpty);
    });

    test(
      'Смена организации и прав отменяет запросы и блокирует старые формы',
      () async {
        final scope = ProviderContainer.test(
          overrides: [
            dioProvider.overrideWithValue(dio),
            permissionStateProvider.overrideWith(_Rights.new),
          ],
        );
        final original = scope.read(financeApiProvider);
        remote.pending = Completer<ResponseBody>();
        final inFlight = expectLater(
          original.get('/accounts'),
          throwsA(isA<Exception>()),
        );
        await remote.started.future;
        expect(remote.requests, hasLength(1));
        scope.read(currentOrganizationProvider.notifier).set(42);
        final current = scope.read(financeApiProvider);
        expect(current, isNot(same(original)));
        expect(remote.requests.single.cancelToken!.isCancelled, isTrue);
        remote.pending!.complete(ResponseBody.fromString('{}', 200));
        await inFlight;
        await expectLater(
          original.post('/payments'),
          throwsA(isA<Exception>()),
        );

        (scope.read(permissionStateProvider.notifier) as _Rights).change();
        expect(scope.read(financeApiProvider), isNot(same(current)));
        await expectLater(current.get('/accounts'), throwsA(isA<Exception>()));
        expect(remote.requests, hasLength(1));
      },
    );
  });
}
