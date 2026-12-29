import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';

import 'offline/fake_adapter.dart';

class _Storage extends SecureStorageService {
  String? access = 'old';
  String? refresh = 'valid';
  @override
  Future<String?> getAccessToken() async => access;
  @override
  Future<String?> getRefreshToken() async => refresh;
  @override
  Future<void> saveAccessToken(String token) async => access = token;
  @override
  Future<void> saveRefreshToken(String token) async => refresh = token;
  @override
  Future<void> clearAuthData() async {
    access = null;
    refresh = null;
  }
}

class _Device extends DeviceIdService {
  _Device(super.storage);
  @override
  Future<String> getDeviceId() async => 'test';
}

class _Harness {
  final storage = _Storage();
  final server = FakeAdapter();
  final bus = RealtimeEventBus();
  late final Dio dio = fakeDio(server)
    ..interceptors.add(
      AuthInterceptor(
        storage,
        bus,
        _Device(storage),
        refreshDio: fakeDio(server),
        retryDio: fakeDio(server),
      ),
    );

  _Harness() {
    addTearDown(bus.dispose);
  }

  Future<Map<String, dynamic>> failure({bool write = false}) async {
    try {
      if (write) {
        await dio.post(
          '/finance/journal/manual',
          options: Options(extra: {skipAuthReplayExtraKey: true}),
        );
      } else {
        await dio.get('/finance/changes');
      }
    } on DioException catch (error) {
      expect(error.response?.statusCode, 401);
      return error.requestOptions.extra;
    }
    fail('Expected the original 401');
  }
}

void main() {
  const refresh = '/api/v1/auth/refresh';
  const write = '/api/v1/finance/journal/manual';
  const read = '/api/v1/finance/changes';
  for (final restored in [false, true]) {
    test(
      'Write is never replayed when credentials recover (restored=$restored)',
      () async {
        final app = _Harness();
        if (restored) {
          app.storage.access = null;
          app.storage.refresh = null;
        }
        app.server.on('POST', write, (_) {
          if (restored) app.storage.access = 'new';
          return const FakeReply(401);
        });
        app.server.on(
          'POST',
          refresh,
          (_) => const FakeReply(200, {'access_token': 'new'}),
        );
        final extra = await app.failure(write: true);
        expect(extra[authRefreshNoReplayExtraKey], isTrue);
        expect(extra[authRefreshOfflineExtraKey], isNull);
        expect(app.storage.access, 'new');
        expect(app.server.calls, [
          'POST $write',
          if (!restored) 'POST $refresh',
        ]);
      },
    );
  }

  for (final status in [0, 503, 401]) {
    test(
      'Refresh outage and credential rejection are distinct (status=$status)',
      () async {
        final app = _Harness();
        app.server.on('GET', read, (_) => const FakeReply(401));
        app.server.on(
          'POST',
          refresh,
          (_) => status == 0 ? const FakeReply.offline() : FakeReply(status),
        );
        final extra = await app.failure();
        expect(extra[authRefreshNoReplayExtraKey], isNull);
        expect(
          extra[authRefreshOfflineExtraKey],
          status == 401 ? isNull : isTrue,
        );
        expect(app.storage.access, status == 401 ? isNull : 'old');
        expect(app.server.calls, ['GET $read', 'POST $refresh']);
      },
    );
  }

  test(
    'Successful refresh still retries a safe read with no error markers',
    () async {
      final app = _Harness();
      app.server.on(
        'GET',
        read,
        (request) => request.headers['Authorization'] == 'Bearer new'
            ? const FakeReply(200, {'changed': true})
            : const FakeReply(401),
      );
      app.server.on(
        'POST',
        refresh,
        (_) => const FakeReply(200, {'access_token': 'new'}),
      );
      final response = await app.dio.get('/finance/changes');
      expect(response.data['changed'], isTrue);
      expect(
        response.requestOptions.extra[authRefreshNoReplayExtraKey],
        isNull,
      );
      expect(response.requestOptions.extra[authRefreshOfflineExtraKey], isNull);
      expect(app.server.calls, ['GET $read', 'POST $refresh', 'GET $read']);
    },
  );
}
