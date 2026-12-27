import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../utils/app_logger.dart';
import '../utils/platform_info.dart';
import 'base_api_service.dart';
import 'device_id_service.dart';

final mobilePushServiceProvider = Provider<MobilePushService>((ref) {
  final service = MobilePushService(
    ref.watch(dioProvider),
    ref.watch(deviceIdServiceProvider).getDeviceId,
    AppPlatform.isIOS ? apnsTokens : _androidTokens,
  );
  ref.onDispose(service.cancel);
  return service;
});

const _options = FirebaseOptions(
  apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
  appId: String.fromEnvironment('FIREBASE_APP_ID'),
  messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
  projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
);

// Уведомления для iPhone отправляются напрямую через APNs. Тему берём
// из установленного приложения, включая сборки без конфигурации Firebase.
typedef MobilePushToken = ({String token, String? topic});

Stream<MobilePushToken> apnsTokens() =>
    const EventChannel('pulse/apns').receiveBroadcastStream().map((event) {
      if (event case {
        'token': String token,
        'topic': String topic,
      } when token.isNotEmpty && topic.isNotEmpty) {
        return (token: token, topic: topic);
      }
      throw const FormatException('Некорректный ответ APNs');
    });

Stream<MobilePushToken> _androidTokens() async* {
  if (!AppPlatform.isAndroid ||
      _options.appId.isEmpty ||
      _options.apiKey.isEmpty ||
      _options.messagingSenderId.isEmpty ||
      _options.projectId.isEmpty) {
    return;
  }
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: _options);
  }
  final messaging = FirebaseMessaging.instance;
  final settings = await messaging.requestPermission();
  if (settings.authorizationStatus != AuthorizationStatus.authorized &&
      settings.authorizationStatus != AuthorizationStatus.provisional) {
    return;
  }
  final token = await messaging.getToken();
  if (token != null && token.isNotEmpty) yield (token: token, topic: null);
  yield* messaging.onTokenRefresh.map((value) => (token: value, topic: null));
}

/// Отдельная подписка на сеанс. После выхода запоздалое обновление токена
/// не должно повторно активировать устройство.
class MobilePushService {
  MobilePushService(this._dio, this._deviceId, this._tokens);

  final Dio _dio;
  final Future<String> Function() _deviceId;
  final Stream<MobilePushToken> Function() _tokens;
  StreamSubscription<void>? _subscription;
  CancelToken? _request;

  void start() {
    cancel();
    final request = _request = CancelToken();
    MobilePushToken? registered;
    _subscription = _tokens()
        .asyncMap<void>((endpoint) async {
          final (:token, :topic) = endpoint;
          if (endpoint == registered || token.isEmpty || request.isCancelled) {
            return;
          }
          final id = await _deviceId();
          final data = {
            'device_id': id,
            'device_type': topic != null ? 'ios' : 'android',
            if (topic != null) ...{
              'apns_token': token,
              'apns_topic': topic,
              'apns_is_sandbox': const bool.fromEnvironment(
                'APNS_SANDBOX',
                defaultValue: kDebugMode,
              ),
            } else
              'fcm_token': token,
          };
          for (var attempt = 0; !request.isCancelled; attempt++) {
            try {
              await _dio.post<dynamic>(
                '/devices/',
                cancelToken: request,
                data: data,
              );
              registered = endpoint;
              return;
            } on DioException catch (error) {
              final status = error.response?.statusCode;
              if (request.isCancelled ||
                  attempt >= 2 ||
                  (status != null && status < 500 && status != 429)) {
                rethrow;
              }
              await Future<void>.delayed(Duration(seconds: 1 << attempt));
            }
          }
        })
        .listen(
          null,
          onError: (Object error) {
            if (!request.isCancelled) {
              logDebug(
                'Регистрация уведомлений не удалась (${error.runtimeType})',
              );
            }
          },
        );
  }

  void cancel() {
    _request?.cancel();
    _request = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  Future<void> unregister() async {
    cancel();
    final request = _request = CancelToken();
    try {
      final id = await _deviceId();
      if (request.isCancelled) return;
      await _dio
          .put<dynamic>(
            '/devices/${Uri.encodeComponent(id)}',
            data: {'is_active': false},
            cancelToken: request,
            options: Options(
              sendTimeout: const Duration(seconds: 2),
              receiveTimeout: const Duration(seconds: 2),
            ),
          )
          .timeout(
            const Duration(seconds: 3),
            onTimeout: () {
              request.cancel();
              throw TimeoutException('Таймаут отключения уведомлений');
            },
          );
    } catch (error) {
      logDebug('Не удалось отключить уведомления (${error.runtimeType})');
    }
  }
}
