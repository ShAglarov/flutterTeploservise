import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../utils/platform_info.dart';
import 'base_api_service.dart';
import 'realtime_transport.dart' show httpOnlyExtraKey;
import 'device_id_service.dart';
import 'tenant_service.dart';
import '../utils/app_logger.dart';

enum WindowsDelivery { live, liveRetry, wns }

final wnsPushServiceProvider = Provider<WnsPushService>((ref) {
  final dio = ref.watch(dioProvider);
  final deviceIdService = ref.watch(deviceIdServiceProvider);
  return WnsPushService(dio, deviceIdService);
});

/// Service that obtains a WNS channel URI from Windows
/// and registers it with the backend for push notifications.
class WnsPushService {
  static const _channel = MethodChannel('com.teploservice/wns');
  final Dio _dio;
  final DeviceIdService _deviceIdService;

  WnsPushService(this._dio, this._deviceIdService);

  /// Относится ли полученный push к текущей организации.
  ///
  /// MULTI-TENANCY: сервер отправляет уведомления только на устройства своей
  /// организации, но доставка асинхронна. APNs/WNS могут принести сообщение
  /// через минуты — уже после того, как на устройстве вышли и вошли под
  /// другой компанией. Такое уведомление нужно игнорировать, иначе сотрудник
  /// увидит инцидент чужого клиента.
  ///
  /// Вызывать из обработчика нажатия на уведомление перед открытием
  /// карточки: `organization_id` сервер кладёт в скрытый payload.
  static bool shouldHandlePush(Map<String, dynamic>? payload) {
    if (payload == null) return true;
    return TenantService.belongsToCurrentOrg(payload['organization_id']);
  }

  /// Регистрация нужна и без канала WNS. Тогда сервер отправляет
  /// адресные уведомления только через подключённый WebSocket.
  Future<WindowsDelivery?> registerIfWindows({
    required CancelToken request,
  }) async {
    if (!AppPlatform.isWindows || request.isCancelled) return null;
    final generation = TenantService.sessionGeneration;
    bool current() =>
        !request.isCancelled && generation == TenantService.sessionGeneration;
    final deviceId = await _deviceIdService.getDeviceId();
    if (!current()) return null;
    String? uri;
    var retryWns = false;
    try {
      uri = await _channel
          .invokeMethod<String>('getWnsChannelUri')
          .timeout(const Duration(seconds: 15));
      retryWns = uri != null && uri.isEmpty;
    } catch (error) {
      retryWns = true;
      logDebug('Канал WNS недоступен (${error.runtimeType})');
    }
    if (!current()) return null;
    // POST /push/register без URI снимает прежний канал. При сбое MSIX
    // сохраняем его и регистрируем новый ПК для адресных событий WebSocket.
    final response = await _dio.post<dynamic>(
      retryWns ? '/devices/' : '/push/register',
      cancelToken: request,
      options: Options(
        extra: const {httpOnlyExtraKey: true},
        sendTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
      ),
      data: {
        'device_id': deviceId,
        'device_name': AppPlatform.localHostname,
        if (retryWns)
          'device_type': 'windows'
        else ...{
          'platform': 'windows',
          'desktop_notifications': true,
          'wns_channel_uri': ?uri,
        },
      },
    );
    final body = response.data;
    if (!current() || body is! Map) return null;
    if (retryWns) {
      return body['device_id'] == deviceId &&
              body['device_type'] == 'windows' &&
              body['is_active'] == true
          ? WindowsDelivery.liveRetry
          : null;
    }
    if (body['success'] != true) return null;
    if (uri == null) return WindowsDelivery.live;
    return body['wns_registered'] == true
        ? WindowsDelivery.wns
        : WindowsDelivery.liveRetry;
  }

  /// Не вызываем при завершении процесса. Канал должен продолжать
  /// работать после закрытия приложения до выхода из учётной записи.
  static Future<void> unregisterIfWindows() async {
    if (!AppPlatform.isWindows) return;
    try {
      await _channel
          .invokeMethod<bool>('unregisterWns')
          .timeout(const Duration(seconds: 15));
    } catch (error) {
      logDebug('Отзыв канала Windows недоступен (${error.runtimeType})');
    }
  }
}
