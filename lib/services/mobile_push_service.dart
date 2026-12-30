import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../finance/advances/tasks_push.dart';
import '../utils/app_logger.dart';
import '../utils/platform_info.dart';
import 'base_api_service.dart';
import 'device_id_service.dart';
import 'payment_push.dart';
import 'work_location_device.dart';
import 'realtime_transport.dart' show httpOnlyExtraKey;

final mobilePushServiceProvider = Provider<MobilePushService>((ref) {
  MobilePushSession? currentSession() {
    final identity = ref.read(offlineIdentityProvider);
    final auth = ref.read(tokenRefreshCoordinatorProvider);
    final user = identity.user;
    if (user == null || !auth.active) return null;
    return (
      user: user,
      organization: identity.org,
      generation: auth.generation,
    );
  }

  final android = AppPlatform.isAndroid ? _AndroidPush(currentSession) : null;
  if (android != null) ref.onDispose(android.dispose);

  // Switching API hosts during login must not cancel the OS permission dialog.
  final service = MobilePushService._(
    () => ref.read(dioProvider),
    () => ref.read(deviceIdServiceProvider).getDeviceId(),
    android?.tokens ?? apnsTokens,
    session: currentSession,
    notificationOpens: android?.opens.stream ?? _iosOpens(),
    native: AppPlatform.isMobile ? _nativeNotification : null,
    pause: android?.pause,
  );
  ref.onDispose(service._dispose);
  return service;
});

enum PushRegistrationStatus {
  idle,
  waitingForToken,
  denied,
  permissionError,
  tokenError,
  registering,
  serverError,
  registered,
}

enum IosNotificationPermission {
  notDetermined,
  denied,
  authorized,
  provisional,
  unknown,
}

const _settingsChannel = MethodChannel('pulse/apns_settings');

Future<IosNotificationPermission> iosNotificationPermission() async {
  final status = await _settingsChannel.invokeMethod<String>('permission');
  return IosNotificationPermission.values.firstWhere(
    (value) => value.name == status,
    orElse: () => IosNotificationPermission.unknown,
  );
}

Future<bool> openIosNotificationSettings() async =>
    await _settingsChannel.invokeMethod<bool>('openSettings') ?? false;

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

typedef MobilePushSession = ({int user, int? organization, int generation});
const _mobileChannel = MethodChannel('pulse/notifications');

Future<void> _nativeNotification(
  String method, [
  Map<String, dynamic>? args,
]) async {
  try {
    await _mobileChannel.invokeMethod<void>(method, args);
  } catch (error) {
    logDebug('Уведомления телефона: $method (${error.runtimeType})');
  }
}

Stream<Map<String, dynamic>> _iosOpens() =>
    const EventChannel('pulse/notification_opens')
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) => Map<String, dynamic>.from(event as Map));

/// В FCM все пользовательские поля — строки, включая массив получателей.
bool acceptsForegroundPush(
  Map<String, dynamic> data,
  MobilePushSession session,
) {
  if (data['type'] == advancePushType) {
    return advanceEnvelope(
          data,
          user: session.user,
          organization: session.organization,
        ) !=
        null;
  }
  if (data['type'] == paymentPushType) {
    return paymentPushEnvelope(
          data,
          user: session.user,
          organization: session.organization,
        ) !=
        null;
  }
  if (data.containsKey('organization_id') &&
      int.tryParse('${data['organization_id']}') != session.organization) {
    return false;
  }
  if (int.tryParse('${data['action_user_id']}') == session.user) return false;
  final incident = data.containsKey('incident_id');
  if (incident &&
      (session.organization == null || !data.containsKey('organization_id'))) {
    return false;
  }
  dynamic recipients = data['recipient_ids'];
  if (recipients == null) return !incident;
  if (recipients is String) {
    try {
      recipients = jsonDecode(recipients);
    } on FormatException {
      return false;
    }
  }
  return recipients is List && recipients.contains(session.user);
}

class _AndroidPush {
  _AndroidPush(this._session);

  final MobilePushSession? Function() _session;
  final opens = StreamController<Map<String, dynamic>>.broadcast();
  StreamSubscription<RemoteMessage>? _taps;
  StreamSubscription<RemoteMessage>? _messages;
  Future<void>? _init;
  Future<NotificationSettings>? _permission;
  bool _requestedPermission = false;
  bool _disposed = false;
  bool _listening = false;
  String? _lastOpen;
  String? _lastShown;

  void _open(RemoteMessage? message) {
    if (!_listening || message == null || _session() == null) return;
    if (message.messageId != null && message.messageId == _lastOpen) return;
    _lastOpen = message.messageId;
    opens.add(message.data);
  }

  void _show(RemoteMessage message) {
    if (!_listening) return;
    if (message.data['action'] == 'ping_location') {
      unawaited(handleWorkLocationRequest(message.data));
      return;
    }
    final session = _session();
    final alert = message.notification;
    final id = message.messageId;
    if (session == null ||
        alert == null ||
        id == null ||
        id == _lastShown ||
        !acceptsForegroundPush(message.data, session)) {
      return;
    }
    _lastShown = id;
    final payment = message.data['type'] == paymentPushType;
    final advance = message.data['type'] == advancePushType;
    unawaited(
      _nativeNotification('show', {
        'id': id,
        'title': advance || payment ? paymentPushTitle : alert.title,
        'body': advance
            ? advancePushBody
            : payment
            ? paymentPushBody
            : alert.body,
      }),
    );
  }

  Future<void> _initialize() async {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: _options);
    if (_disposed) return;
    FirebaseMessaging.onBackgroundMessage(handleBackgroundLocationMessage);
    _taps = FirebaseMessaging.onMessageOpenedApp.listen(_open);
    _messages = FirebaseMessaging.onMessage.listen(_show);
    // Cold start only. Calling getInitialMessage on every resume replays taps.
    try {
      _open(await FirebaseMessaging.instance.getInitialMessage());
    } catch (error) {
      logDebug('Не удалось открыть уведомление (${error.runtimeType})');
    }
  }

  Future<NotificationSettings> _readPermission(
    FirebaseMessaging messaging,
  ) async {
    if (_requestedPermission) return messaging.getNotificationSettings();
    final result = await messaging.requestPermission();
    _requestedPermission = true;
    return result;
  }

  Stream<MobilePushToken> tokens() async* {
    if (_disposed) return;
    _listening = true;
    if (_options.appId.isEmpty ||
        _options.apiKey.isEmpty ||
        _options.messagingSenderId.isEmpty ||
        _options.projectId.isEmpty) {
      throw StateError('Для сборки Android не настроен Firebase');
    }
    try {
      await (_init ??= _initialize());
    } catch (_) {
      _init = null;
      rethrow;
    }
    if (!_listening) return;
    final messaging = FirebaseMessaging.instance;
    // Повторный start при возврате из системного диалога ждёт его результата.
    final settings = await (_permission ??= _readPermission(
      messaging,
    ).whenComplete(() => _permission = null));
    if (settings.authorizationStatus != AuthorizationStatus.authorized &&
        settings.authorizationStatus != AuthorizationStatus.provisional) {
      throw PlatformException(code: 'fcm_denied');
    }
    final token = await messaging.getToken();
    if (token != null && token.isNotEmpty) yield (token: token, topic: null);
    yield* messaging.onTokenRefresh.map((value) => (token: value, topic: null));
  }

  // Logout can spend several seconds waiting for HTTP before credentials
  // disappear. Stop presentation immediately, including during that wait.
  void pause() {
    _listening = false;
  }

  void dispose() {
    pause();
    _disposed = true;
    unawaited(_taps?.cancel());
    unawaited(_messages?.cancel());
    unawaited(opens.close());
  }
}

/// Отдельная подписка на сеанс. После выхода запоздалое обновление токена
/// не должно повторно активировать устройство.
class MobilePushService {
  MobilePushService(
    Dio dio,
    Future<String> Function() deviceId,
    Stream<MobilePushToken> Function() tokens, {
    MobilePushSession? Function()? session,
  }) : this._(() => dio, deviceId, tokens, session: session);

  MobilePushService._(
    this._dio,
    this._deviceId,
    this._tokens, {
    MobilePushSession? Function()? session,
    this.notificationOpens = const Stream.empty(),
    Future<void> Function(String, [Map<String, dynamic>?])? native,
    void Function()? pause,
  }) : _session = session,
       _pause = pause,
       _native = native;

  final void Function()? _pause;
  final Stream<Map<String, dynamic>> notificationOpens;
  final MobilePushSession? Function()? _session;
  final Future<void> Function(String, [Map<String, dynamic>?])? _native;

  final Dio Function() _dio;
  final Future<String> Function() _deviceId;
  final Stream<MobilePushToken> Function() _tokens;
  StreamSubscription<void>? _subscription;
  CancelToken? _request;
  Timer? _tokenDeadline;
  final _status = ValueNotifier(PushRegistrationStatus.idle);
  ValueListenable<PushRegistrationStatus> get status => _status;

  void start() {
    _stopRegistration();
    final session = _session?.call();
    if (_session != null && session == null) return;
    if (session != null) {
      unawaited(
        _native?.call('session', {
          'user': session.user,
          'organization': session.organization,
        }),
      );
    }
    final request = _request = CancelToken();
    bool current() => !request.isCancelled && _session?.call() == session;
    _status.value = PushRegistrationStatus.waitingForToken;
    _tokenDeadline = Timer(const Duration(seconds: 30), () {
      // Keep listening for a late reply even after showing the retry button.
      if (current()) {
        _status.value = PushRegistrationStatus.tokenError;
      }
    });
    MobilePushToken? registered;
    _subscription = _tokens()
        .asyncMap<void>((endpoint) async {
          final (:token, :topic) = endpoint;
          if (endpoint == registered || token.isEmpty || !current()) {
            return;
          }
          _tokenDeadline?.cancel();
          _status.value = PushRegistrationStatus.registering;
          final id = await _deviceId();
          if (!current()) return;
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
          for (var attempt = 0; current(); attempt++) {
            try {
              final response = await _dio().post<dynamic>(
                '/devices/',
                cancelToken: request,
                data: data,
                options: Options(
                  extra: const {httpOnlyExtraKey: true},
                  sendTimeout: const Duration(seconds: 10),
                  receiveTimeout: const Duration(seconds: 10),
                ),
              );
              if (!current()) return;
              final body = response.data;
              if (body is! Map ||
                  body['device_id'] != id ||
                  body['is_active'] != true ||
                  (session != null && body['user_id'] != session.user)) {
                throw const FormatException(
                  'Нет подтверждения регистрации телефона',
                );
              }
              registered = endpoint;
              _status.value = PushRegistrationStatus.registered;
              return;
            } on DioException catch (error) {
              final status = error.response?.statusCode;
              if (!current() ||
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
            if (current()) {
              _tokenDeadline?.cancel();
              _status.value = switch (error) {
                PlatformException(code: 'apns_denied' || 'fcm_denied') =>
                  PushRegistrationStatus.denied,
                PlatformException(code: 'apns_permission') =>
                  PushRegistrationStatus.permissionError,
                _ when _status.value == PushRegistrationStatus.registering =>
                  PushRegistrationStatus.serverError,
                _ => PushRegistrationStatus.tokenError,
              };
              if (_status.value == PushRegistrationStatus.denied) {
                registered = null;
                unawaited(_deactivate(request, session));
              }
              logDebug(
                'Регистрация уведомлений не удалась (${error.runtimeType})',
              );
            }
          },
        );
  }

  void cancel() {
    _pause?.call();
    _stopRegistration();
    unawaited(_native?.call('clear'));
  }

  void _stopRegistration() {
    _tokenDeadline?.cancel();
    _tokenDeadline = null;
    _request?.cancel();
    _request = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    _status.value = PushRegistrationStatus.idle;
  }

  void _dispose() {
    _stopRegistration();
    _status.dispose();
  }

  Future<void> unregister() async {
    cancel();
    final request = _request = CancelToken();
    await _deactivate(request, _session?.call());
  }

  Future<void> _deactivate(
    CancelToken request,
    MobilePushSession? session,
  ) async {
    try {
      if (_session != null && session == null) return;
      final id = await _deviceId();
      if (request.isCancelled || _session?.call() != session) return;
      await _dio()
          .put<dynamic>(
            '/devices/${Uri.encodeComponent(id)}',
            data: {'is_active': false},
            cancelToken: request,
            options: Options(
              extra: const {httpOnlyExtraKey: true},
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
