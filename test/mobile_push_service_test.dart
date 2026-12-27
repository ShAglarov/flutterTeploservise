import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/mobile_push_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart'
    show httpOnlyExtraKey;

class _TestStorage extends SecureStorageService {
  final ids = <String>[];
  bool fail = false;

  @override
  Future<String?> getDeviceId() async {
    if (fail) throw StateError('Locked');
    return null;
  }

  @override
  Future<void> saveDeviceId(String id) async => ids.add(id);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Параллельная регистрация и запросы используют один ID первого запуска',
    () async {
      final storage = _TestStorage();
      final device = DeviceIdService(storage);
      final ids = await Future.wait(
        List.generate(8, (_) => device.getDeviceId()),
      );
      expect(ids.toSet(), hasLength(1));
      expect(storage.ids, [ids.first]);
      expect(await device.getDeviceId(), ids.first);
    },
  );

  test('После ошибки хранилища ID можно прочитать повторно', () async {
    final storage = _TestStorage()..fail = true;
    final device = DeviceIdService(storage);
    await expectLater(device.getDeviceId(), throwsStateError);
    storage.fail = false;
    await device.getDeviceId();
    expect(storage.ids, hasLength(1));
  });

  const profile = (user: 3, organization: 10, generation: 1);
  test('Показ в Android требует совпадения получателя и организации', () {
    final data = <String, dynamic>{
      'incident_id': '15',
      'organization_id': '10',
      'action_user_id': '8',
    };
    expect(acceptsForegroundPush(data, profile), isFalse);
    for (final recipients in ['bad', '[8]', '[]', '{}', 0]) {
      data['recipient_ids'] = recipients;
      expect(acceptsForegroundPush(data, profile), isFalse);
    }
    data['recipient_ids'] = '[3]';
    expect(acceptsForegroundPush(data, profile), isTrue);
    data['organization_id'] = '12';
    expect(acceptsForegroundPush(data, profile), isFalse);
    data['organization_id'] = '10';
    data['action_user_id'] = '3';
    expect(acceptsForegroundPush(data, profile), isFalse);
  });

  testWidgets(
    'Смена пользователя останавливает повтор HTTP после сбоя сервера',
    (tester) async {
      MobilePushSession? current = profile;
      var attempts = 0;
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            attempts++;
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response(requestOptions: options, statusCode: 503),
              ),
            );
          },
        ),
      );
      final service = MobilePushService(
        dio,
        () async => 'phone',
        () => Stream.value((token: 'one', topic: null)),
        session: () => current,
      );
      service.start();
      await tester.pump(Duration.zero);
      expect(attempts, 1);
      current = (user: 4, organization: 10, generation: 2);
      await tester.pump(const Duration(seconds: 5));
      expect(attempts, 1);
      service.cancel();
      current = null;
      service.start();
      await tester.pump(Duration.zero);
      expect(service.status.value, PushRegistrationStatus.idle);
      expect(attempts, 1);
      dio.close();
    },
  );

  testWidgets(
    'Устаревший ответ не регистрирует новый сеанс того же пользователя',
    (tester) async {
      MobilePushSession current = profile;
      final dio = Dio();
      late RequestOptions request;
      late RequestInterceptorHandler pending;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            request = options;
            pending = handler;
          },
        ),
      );
      final service = MobilePushService(
        dio,
        () async => 'phone',
        () => Stream.value((token: 'one', topic: 'org.pulse')),
        session: () => current,
      );
      service.start();
      await tester.pump(Duration.zero);
      current = (user: 3, organization: 10, generation: 2);
      pending.resolve(
        Response(
          requestOptions: request,
          statusCode: 201,
          data: {'device_id': 'phone', 'user_id': 3, 'is_active': true},
        ),
      );
      await tester.pump(Duration.zero);
      expect(service.status.value, isNot(PushRegistrationStatus.registered));
      service.cancel();
      dio.close();
    },
  );

  testWidgets(
    'Android проверяет активный ID устройства и аккаунт в ответе API',
    (tester) async {
      final dio = Dio();
      final replies = <Object>[
        '<html>Unavailable</html>',
        {'device_id': 'phone', 'user_id': 2, 'is_active': true},
        {'device_id': 'phone', 'user_id': 3, 'is_active': false},
        {'device_id': 'phone', 'user_id': 3, 'is_active': true},
      ];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 201,
                data: replies.removeAt(0),
              ),
            );
          },
        ),
      );
      final tokens = StreamController<MobilePushToken>();
      final service = MobilePushService(
        dio,
        () async => 'phone',
        () => tokens.stream,
        session: () => profile,
      );
      service.start();
      for (var i = 0; i < 4; i++) {
        tokens.add((token: 'same', topic: null));
        await tester.pump(Duration.zero);
        expect(
          service.status.value,
          i == 3
              ? PushRegistrationStatus.registered
              : PushRegistrationStatus.serverError,
        );
      }
      service.cancel();
      unawaited(tokens.close());
      dio.close();
    },
  );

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
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 201,
                data: {'device_id': 'iphone', 'is_active': true},
              ),
            );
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
      expect(records.single.extra[httpOnlyExtraKey], isTrue);
      expect(service.status.value, PushRegistrationStatus.registered);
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
      expect(service.status.value, PushRegistrationStatus.idle);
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
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {'device_id': 'device1', 'is_active': true},
                ),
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
        expect(requests.last.extra[httpOnlyExtraKey], isTrue);
        expect(requests.last.path, '/devices/device1');
        expect(requests.last.data, {'is_active': false});
        dio.close();
      },
    );
  }

  testWidgets('Поздний ответ APNs принимается и после таймаута', (
    tester,
  ) async {
    final tokens = StreamController<MobilePushToken>();
    final dio = Dio();
    final service = MobilePushService(
      dio,
      () async => 'iphone',
      () => tokens.stream,
    );
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 201,
              data: {'device_id': 'iphone', 'is_active': true},
            ),
          );
        },
      ),
    );
    service.start();
    await tester.pump(const Duration(seconds: 30));
    expect(service.status.value, PushRegistrationStatus.tokenError);
    tokens.add((token: 'late', topic: 'com.test.pulse'));
    await tester.pump();
    await tester.pump(Duration.zero);
    expect(service.status.value, PushRegistrationStatus.registered);
    service.cancel();
    unawaited(tokens.close());
    dio.close();
  });

  testWidgets(
    'Отказ в разрешении отключает устройство, временный сбой не отключает',
    (tester) async {
      final tokens = StreamController<MobilePushToken>();
      final dio = Dio();
      final methods = <String>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            methods.add(options.method);
            expect(options.data, {'is_active': false});
            handler.resolve(Response(requestOptions: options, statusCode: 200));
          },
        ),
      );
      final service = MobilePushService(
        dio,
        () async => 'phone',
        () => tokens.stream,
      );
      service.start();
      for (final (code, state) in [
        ('apns_denied', PushRegistrationStatus.denied),
        ('fcm_denied', PushRegistrationStatus.denied),
        ('apns_permission', PushRegistrationStatus.permissionError),
        ('apns_registration', PushRegistrationStatus.tokenError),
      ]) {
        tokens.addError(PlatformException(code: code));
        await tester.pump(Duration.zero);
        expect(service.status.value, state);
      }
      expect(methods, ['PUT', 'PUT']);
      service.cancel();
      unawaited(tokens.close());
      dio.close();
    },
  );

  testWidgets(
    'Регистрацию подтверждает только ответ об активном текущем iPhone',
    (tester) async {
      final tokens = StreamController<MobilePushToken>();
      final dio = Dio();
      final service = MobilePushService(
        dio,
        () async => 'iphone',
        () => tokens.stream,
      );
      final responses = <Object>[
        '<html>Unavailable</html>',
        {'device_id': 'other', 'is_active': true},
        {'device_id': 'iphone', 'is_active': false},
        {'device_id': 'iphone', 'is_active': true},
      ];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 201,
                data: responses.removeAt(0),
              ),
            );
          },
        ),
      );
      service.start();
      for (var i = 0; i < 4; i++) {
        tokens.add((token: 'one', topic: 'com.test.pulse'));
        await tester.pump();
        await tester.pump(Duration.zero);
        expect(
          service.status.value,
          i == 3
              ? PushRegistrationStatus.registered
              : PushRegistrationStatus.serverError,
        );
      }
      service.cancel();
      unawaited(tokens.close());
      dio.close();
    },
  );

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
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 201,
                data: {'device_id': 'device1', 'is_active': true},
              ),
            );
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
