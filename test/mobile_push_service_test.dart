import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/mobile_push_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'APNs без Firebase получает тему из iOS и повторно подключается после смены сеанса',
    () async {
      const channel = MethodChannel('pulse/apns');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final dio = Dio();
      addTearDown(dio.close);
      final records = <RequestOptions>[];
      var posted = Completer<void>();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            records.add(options);
            handler.resolve(Response(requestOptions: options, statusCode: 201));
            if (!posted.isCompleted) posted.complete();
          },
        ),
      );
      final service = MobilePushService(dio, () async => 'iphone', apnsTokens);
      addTearDown(service.cancel);
      Future<void> token(String value, String topic) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeSuccessEnvelope({'token': value, 'topic': topic}),
          (_) {},
        );
        await Future<void>.delayed(Duration.zero);
      }

      service.start();
      await token('', 'org.test.pulse');
      await token('abc', '');
      expect(records, isEmpty);
      await token('abc', 'org.test.pulse');
      await token('abc', 'org.test.pulse');
      await posted.future.timeout(const Duration(seconds: 2));
      await Future<void>.delayed(Duration.zero);
      expect(records, hasLength(1));
      expect(records.single.data, {
        'device_id': 'iphone',
        'device_type': 'ios',
        'apns_token': 'abc',
        'apns_topic': 'org.test.pulse',
        'apns_is_sandbox': const bool.fromEnvironment(
          'APNS_SANDBOX',
          defaultValue: kDebugMode,
        ),
      });
      service.cancel();
      posted = Completer<void>();
      service.start();
      await token('xyz', 'org.test.pulse');
      await posted.future.timeout(const Duration(seconds: 2));
      expect(records, hasLength(2));
      expect(records.last.data['apns_token'], 'xyz');
      expect(methods, ['listen', 'cancel', 'listen']);
    },
  );

  for (final ios in [false, true]) {
    test(
      'Регистрация, ротация и выход из учётной записи на ${ios ? "iOS" : "Android"}',
      () async {
        final dio = Dio();
        final requests = <RequestOptions>[];
        final rotated = Completer<void>();
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests.add(options);
              if (requests.length == 2) rotated.complete();
              handler.resolve(
                Response(requestOptions: options, statusCode: 200),
              );
            },
          ),
        );
        final tokens = StreamController<String>();
        final service = MobilePushService(
          dio,
          () async => 'device1',
          () => tokens.stream.map(
            (t) => (token: t, topic: ios ? 'org.test.pulse' : null),
          ),
        );
        service.start();
        tokens
          ..add('one')
          ..add('one')
          ..add('two');
        await rotated.future.timeout(const Duration(seconds: 2));
        await service.unregister();
        tokens.add('three');
        await tokens.close();
        expect(requests, hasLength(3));
        final key = ios ? 'apns_token' : 'fcm_token';
        expect(requests.first.path, '/devices/');
        expect(requests.first.data[key], 'one');
        expect(requests[1].data[key], 'two');
        expect(requests[1].data['device_type'], ios ? 'ios' : 'android');
        expect(
          requests[1].data.containsKey(ios ? 'fcm_token' : 'apns_token'),
          isFalse,
        );
        expect(requests.last.method, 'PUT');
        expect(requests.last.path, '/devices/device1');
        expect(requests.last.data, {'is_active': false});
        dio.close();
      },
    );
  }

  test(
    'Выход до получения идентификатора не регистрирует устройство',
    () async {
      final dio = Dio();
      var count = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            count++;
            handler.resolve(Response(requestOptions: options, statusCode: 200));
          },
        ),
      );
      final id = Completer<String>();
      final service = MobilePushService(
        dio,
        () => id.future,
        () => Stream.value((token: 'one', topic: null)),
      );
      service.start();
      await Future<void>.delayed(Duration.zero);
      service.cancel();
      id.complete('device1');
      await Future<void>.delayed(Duration.zero);
      expect(count, 0);
      dio.close();
    },
  );

  test(
    'Повторная регистрация после ошибки не теряет тот же адрес доставки',
    () async {
      final dio = Dio();
      final done = Completer<void>();
      var count = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (++count == 1) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(requestOptions: options, statusCode: 409),
                ),
              );
              return;
            }
            handler.resolve(Response(requestOptions: options, statusCode: 201));
            done.complete();
          },
        ),
      );
      final service = MobilePushService(
        dio,
        () async => 'device1',
        () => Stream.fromIterable([
          'one',
          'one',
        ]).map((t) => (token: t, topic: null)),
      );
      service.start();
      await done.future.timeout(const Duration(seconds: 2));
      expect(count, 2);
      service.cancel();
      dio.close();
    },
  );
}
