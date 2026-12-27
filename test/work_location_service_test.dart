import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/work_location_device.dart';
import 'package:teploservice_flutter/services/work_location_service.dart';

const _request = '5ad53f7e-5471-4da9-be92-5a276fa782cf';
const _share = '2316c695-d750-4882-9f65-834b72265faf';
const _binding = {
  'device_id': 'mobile',
  'organization': 18,
  'user': 5,
  'share_id': _share,
  'api_base_url': 'https://example.org/api/v1',
  'expires_at': 5000,
};
const _message = {
  'action': 'ping_location',
  'target_device_id': 'mobile',
  'organization_id': 18,
  'recipient_ids': [5],
  'request_id': _request,
  'share_id': _share,
  'expires_at': 1080,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'FCM strings and WebSocket JSON target exactly the registered phone',
    () {
      expect(acceptsLocationRequest(_message, _binding, 1000), isTrue);
      expect(
        acceptsLocationRequest(
          {
            ..._message,
            'organization_id': '18',
            'recipient_ids': '[5]',
            'expires_at': '1080',
          },
          _binding,
          1000,
        ),
        isTrue,
      );
      for (final diff in <Map<String, dynamic>>[
        {'action': 'other'},
        {'target_device_id': 'tablet'},
        {'organization_id': '19'},
        {
          'recipient_ids': [5, 7],
        },
        {'recipient_ids': '[7]'},
        {'recipient_ids': '?'},
        {'share_id': _request},
        {'request_id': '?' * 36},
        {'expires_at': 1000},
      ]) {
        expect(
          acceptsLocationRequest({..._message, ...diff}, _binding, 1000),
          isFalse,
          reason: diff.toString(),
        );
      }
      for (final diff in <Map<String, dynamic>>[
        {'expires_at': 999},
        {'api_base_url': 'http://example.org/api/v1'},
        {'api_base_url': 'https://token@example.org/api/v1'},
        {'api_base_url': 'https://example.org/api/v1?foo=bar'},
        {'api_base_url': null},
        {'device_id': null},
      ]) {
        expect(
          acceptsLocationRequest(_message, {..._binding, ...diff}, 1000),
          isFalse,
          reason: diff.toString(),
        );
      }
    },
  );

  late OfflineIdentity identity;
  late WorkLocationService service;
  late Dio dio;
  late List<RequestOptions> requests;
  late Map<String, dynamic> Function(RequestOptions) reply;
  int deadline(int seconds) =>
      DateTime.now().millisecondsSinceEpoch ~/ 1000 + seconds;
  Map<String, dynamic> response(RequestOptions r) => r.method == 'POST'
      ? {
          'request_id': _request,
          'status': 'pending',
          'expires_at': deadline(85),
        }
      : {
          'status': 'received',
          'latitude': 45,
          'longitude': 32.1,
          'accuracy': 7,
          'timestamp': DateTime.now().toUtc().toIso8601String(),
          'expires_at': deadline(110),
        };
  setUp(() {
    requests = [];
    reply = response;
    identity = (org: 18, user: 1, suffix: '_1', folder: 'first');
    dio = Dio(BaseOptions(baseUrl: 'https://example.org/api/v1'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, handler) {
          requests.add(r);
          final body = reply(r);
          final answer = Response(
            requestOptions: r,
            data: body,
            statusCode: body.containsKey('detail') ? 409 : 200,
          );
          if (answer.statusCode == 409) {
            handler.reject(
              DioException.badResponse(
                statusCode: 409,
                requestOptions: r,
                response: answer,
              ),
            );
          } else {
            handler.resolve(answer);
          }
        },
      ),
    );
    service = WorkLocationService(
      () => dio,
      () async => 'mobile',
      () => identity,
    );
  });
  tearDown(() => dio.close(force: true));

  test(
    'one POST and private HTTP poll without offline fallback or a retry',
    () async {
      final point = await service.request(5);
      expect(point.requestId, _request);
      expect(point.latitude, 45);
      expect(point.accuracy, 7);
      expect(requests.map((r) => r.method), ['POST', 'GET']);
      expect(requests.last.uri.path, '/api/v1/users/5/ping-location/$_request');
      for (final r in requests) {
        expect(r.headers['Cache-Control'], 'no-store');
        expect(r.followRedirects, isFalse);
        for (final key in [
          httpOnlyExtraKey,
          offlineNoStoreExtraKey,
          offlineBypassExtraKey,
          offlineSkipFallbackExtraKey,
          retrySkipExtraKey,
        ]) {
          expect(r.extra[key], isTrue);
        }
      }
      expect(await service.pointActive(5, _request), isTrue);
      reply = (_) => {'status': 'expired'};
      expect(await service.pointActive(5, _request), isFalse);
    },
  );
  test('refuses self and invalidates the response on account change', () async {
    await expectLater(
      service.request(1),
      throwsA(isA<WorkLocationException>()),
    );
    expect(requests, isEmpty);
    reply = (r) {
      if (r.method == 'GET') {
        identity = (org: 20, user: 2, suffix: '_2', folder: 'other');
      }
      return response(r);
    };
    await expectLater(
      service.request(5),
      throwsA(
        isA<WorkLocationException>().having(
          (e) => e.message,
          'message',
          contains('Сеанс'),
        ),
      ),
    );
  });
  test('no stale coordinates or additional requests after shift end', () async {
    reply = (r) => r.method == 'POST'
        ? response(r)
        : {...response(r), 'expires_at': deadline(-5)};
    await expectLater(
      service.request(5),
      throwsA(isA<WorkLocationException>()),
    );
    requests.clear();
    reply = (_) => {'detail': 'work_location_outside_hours'};
    await expectLater(
      service.request(5),
      throwsA(
        isA<WorkLocationException>().having(
          (e) => e.message,
          'message',
          contains('нерабочее время'),
        ),
      ),
    );
    expect(requests.length, 1);
  });
  test(
    'administrator schedule includes the local time zone and overnight weekdays',
    () async {
      const policy = WorkLocationPolicy(
        enabled: true,
        weekdays: [1, 7],
        startMinute: 1350,
        endMinute: 420,
        timezone: 'Asia/Omsk',
      );
      reply = (r) => Map<String, dynamic>.from(r.data as Map);
      expect((await service.savePolicy(5, policy)).toJson(), policy.toJson());
      expect(requests.single.method, 'PUT');
      expect(requests.single.uri.path, '/api/v1/users/5/work-location-policy');
    },
  );

  test(
    'iPhone binds once after OS permission, clears on policy revocation and never opens a prompt at startup',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      const channel = MethodChannel('pulse/work_location');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(channel, null);
      });
      String permission = 'denied';
      Map<String, dynamic>? binding;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'permission':
            return permission;
          case 'current':
            return binding;
          case 'configure':
            binding = Map<String, dynamic>.from(call.arguments as Map);
            return true;
          case 'clear':
            binding = null;
            return null;
          default:
            throw StateError(call.method);
        }
      });
      var state = <String, dynamic>{'active': false, 'enabled': true};
      reply = (options) {
        if (options.method == 'PUT') {
          final data = options.data as Map;
          state = {
            ...state,
            'active': true,
            'share_id': data['share_id'],
            'device_id': data['device_id'],
            'expires_at': deadline(100000),
          };
        }
        return state;
      };
      expect((await service.status()).active, isFalse);
      expect(binding, isNull);
      permission = 'always';
      final states = await Future.wait([service.status(), service.status()]);
      expect(
        states.every((s) => s.active && s.thisDevice && s.backgroundAllowed),
        isTrue,
      );
      expect(binding?['user'], 1);
      expect(binding?['organization'], 18);
      expect(binding?['secret'], hasLength(64));
      expect(binding?['api_base_url'], 'https://example.org/api/v1');
      expect((await service.status()).active, isTrue);
      expect(requests.where((r) => r.method == 'PUT'), hasLength(1));
      state = {'enabled': false, 'active': false};
      expect((await service.status()).enabled, isFalse);
      expect(binding, isNull);
      expect(calls, isNot(contains('requestPermission')));
      expect(calls, isNot(contains('handle')));
    },
  );
}
