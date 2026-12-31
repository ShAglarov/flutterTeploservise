import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../database/offline_identity.dart';
import '../models/permission_key.dart';
import '../utils/platform_info.dart';
import 'base_api_service.dart';
import 'device_id_service.dart';
import 'offline_cache_interceptor.dart';
import 'permission_service.dart';
import 'realtime_transport.dart' show httpOnlyExtraKey;
import 'retry_interceptor.dart';
import 'tenant_service.dart';
import 'work_location_device.dart';

bool mayRequestWorkLocation(String role, PermissionSnapshot rights) =>
    rights.isLoaded &&
    rights.hasPermission(PermissionKey.userRead) &&
    const {'ADMIN', 'SITE_MANAGER', 'DISPATCHER'}.contains(role.toUpperCase());

bool mayManageWorkLocation(String role, PermissionSnapshot rights) =>
    rights.isLoaded &&
    rights.allowsAction(PermissionKey.userUpdate) &&
    role.toUpperCase() == 'ADMIN';

class WorkLocationException implements Exception {
  const WorkLocationException(this.message);
  final String message;
  @override
  String toString() => message;
}

DateTime? _time(dynamic seconds) => seconds is int
    ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true).toLocal()
    : null;

class WorkLocationPolicy {
  const WorkLocationPolicy({
    this.enabled = false,
    this.weekdays = const [1, 2, 3, 4, 5],
    this.startMinute = 540,
    this.endMinute = 1080,
    this.timezone = 'Europe/Moscow',
  });
  final bool enabled;
  final List<int> weekdays;
  final int startMinute, endMinute;
  final String timezone;
  factory WorkLocationPolicy.fromJson(Map data) => WorkLocationPolicy(
    enabled: data['enabled'] == true,
    weekdays: (data['weekdays'] as List?)?.cast<int>() ?? const [1, 2, 3, 4, 5],
    startMinute: data['start_minute'] as int? ?? 540,
    endMinute: data['end_minute'] as int? ?? 1080,
    timezone: data['timezone'] as String? ?? 'Europe/Moscow',
  );
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'weekdays': weekdays,
    'start_minute': startMinute,
    'end_minute': endMinute,
    'timezone': timezone,
  };
}

class WorkLocationState extends WorkLocationPolicy {
  const WorkLocationState({
    super.enabled,
    super.weekdays,
    super.startMinute,
    super.endMinute,
    super.timezone,
    this.active = false,
    this.thisDevice = false,
    this.expiresAt,
    this.lastRequestedAt,
    this.lastRequestedBy,
    this.backgroundAllowed = false,
    this.permissionGranted = false,
  });
  final bool active, thisDevice, backgroundAllowed, permissionGranted;
  final DateTime? expiresAt, lastRequestedAt;
  final String? lastRequestedBy;
}

class WorkLocationPoint {
  const WorkLocationPoint({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.timestamp,
    required this.expiresAt,
    this.requestId = '',
  });
  final double latitude, longitude, accuracy;
  final DateTime timestamp, expiresAt;
  final String requestId;
}

final workLocationServiceProvider = Provider<WorkLocationService>((ref) {
  final service = WorkLocationService(
    () => ref.read(dioProvider),
    () => ref.read(deviceIdServiceProvider).getDeviceId(),
    () => ref.read(offlineIdentityProvider),
  );
  ref.onDispose(service._invalidate);
  return service;
});

const _expired = WorkLocationException(
  'Срок запроса истёк. Свежая геопозиция не получена.',
);
const _changed = WorkLocationException('Сеанс изменился. Повторите запрос.');
const _connection = WorkLocationException(
  'Не удалось связаться с сервером геопозиции.',
);

WorkLocationException _failure(DioException error) {
  final body = error.response?.data;
  final code = body is Map ? body['detail'] : null;
  return WorkLocationException(switch (code) {
    'work_location_unavailable' =>
      'Сотрудник недоступен. Проверьте согласие и подключение телефона.',
    'work_location_forbidden' => 'Недостаточно прав для этого действия.',
    'work_location_other_device' => 'К профилю уже подключён другой телефон.',
    'work_location_outside_hours' => 'Сейчас нерабочее время сотрудника.',
    'invalid_work_location' => 'Проверьте дни, время и часовой пояс.',
    'work_location_rate_limited' =>
      'Недавний запрос ещё действует. Повторите позже.',
    'work_location_delivery_failed' =>
      'Телефон не на связи и тихое уведомление не принято.',
    _ when error.response?.statusCode == 403 => 'Нет доступа к геопозиции.',
    _ when error.response?.statusCode == 404 =>
      'Геопозиция недоступна на этом сервере.',
    _ => _connection.message,
  });
}

/// A location must never be replayed after reconnect or served by a cache.
Options workLocationOptions(String method) => Options(
  method: method,
  followRedirects: false,
  receiveTimeout: const Duration(seconds: 16),
  headers: const {'Cache-Control': 'no-store'},
  extra: const {
    httpOnlyExtraKey: true,
    offlineNoStoreExtraKey: true,
    offlineBypassExtraKey: true,
    offlineSkipFallbackExtraKey: true,
    retrySkipExtraKey: true,
  },
);

class WorkLocationService {
  WorkLocationService(this._dio, this._id, this._identity);
  final Dio Function() _dio;
  final Future<String> Function() _id;
  final OfflineIdentity Function() _identity;
  int _revision = 0;
  bool _closed = false;
  Future<WorkLocationState>? _binding;
  void _invalidate() {
    _closed = true;
    _revision++;
  }

  bool Function() _guard() {
    final generation = TenantService.sessionGeneration;
    final account = _identity();
    final rev = _revision;
    return () =>
        !_closed &&
        rev == _revision &&
        generation == TenantService.sessionGeneration &&
        account.user != null &&
        account.org != null &&
        account == _identity();
  }

  Future<Map<String, dynamic>> _call(
    String path, {
    String method = 'GET',
    Map? data,
  }) async {
    final current = _guard();
    if (!current()) throw _changed;
    try {
      final response = await _dio().request<dynamic>(
        path,
        data: data,
        options: workLocationOptions(method),
      );
      if (!current()) throw _changed;
      if (response.data is! Map) throw _connection;
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      throw _failure(e);
    }
  }

  Future<WorkLocationPolicy> policy(int userId) async =>
      WorkLocationPolicy.fromJson(
        await _call('/users/$userId/work-location-policy'),
      );
  Future<WorkLocationPolicy> savePolicy(
    int userId,
    WorkLocationPolicy policy,
  ) async => WorkLocationPolicy.fromJson(
    await _call(
      '/users/$userId/work-location-policy',
      method: 'PUT',
      data: policy.toJson(),
    ),
  );

  Future<WorkLocationState> status() =>
      _binding ??= _sync().whenComplete(() => _binding = null);

  /// A refresh after a policy change must not reuse a pre-change HTTP response.
  Future<void> finishPendingSync() async {
    try {
      await _binding;
    } catch (_) {
      // The refresh issues a new request even after a failed connection.
    }
  }

  Future<WorkLocationState> requestPermission() async {
    final current = _guard();
    final statusBefore = await status();
    if (!statusBefore.enabled || !current()) return statusBefore;
    await workLocationPermission(prompt: true);
    if (!current()) throw _changed;
    return status();
  }

  Future<WorkLocationState> _sync() async {
    if (!AppPlatform.isMobile) return const WorkLocationState();
    final current = _guard();
    var state = await _call('/users/work-location');
    final policy = WorkLocationPolicy.fromJson(state);
    final identity = _identity();
    final device = await _id();
    if (!current()) throw _changed;
    final base = _dio().options.baseUrl.replaceFirst(RegExp(r'/+$'), '');
    if (!validWorkLocationApi(base)) {
      throw const WorkLocationException('Для геопозиции требуется HTTPS.');
    }
    final existing = await workLocationBinding();
    if (!current()) throw _changed;
    final ours = state['device_id'] == device;
    final permission = policy.enabled
        ? await workLocationPermission()
        : 'denied';
    if (!current()) throw _changed;
    final allowed = permission == 'always' || permission == 'whileInUse';
    final renewAt = _time(existing?['expires_at']);
    final renew =
        renewAt == null ||
        renewAt.difference(DateTime.now()) < const Duration(days: 1);
    final matches =
        existing != null &&
        existing['share_id'] == state['share_id'] &&
        existing['device_id'] == device &&
        existing['user'] == identity.user &&
        existing['organization'] == identity.org &&
        existing['api_base_url'] == base;
    if (existing != null && (!matches || !allowed || state['active'] != true)) {
      await clearWorkLocationBinding();
    }
    if (!current()) throw _changed;
    if (policy.enabled && !allowed && ours && state['active'] == true) {
      state = await _call('/users/work-location', method: 'DELETE');
    } else if (policy.enabled &&
        allowed &&
        (state['active'] != true || ours) &&
        (!matches || state['active'] != true || renew)) {
      final random = Random.secure();
      final secret = List.generate(
        32,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      final share = const Uuid().v4();
      final fields = {
        'device_id': device,
        'platform': AppPlatform.isIOS ? 'ios' : 'android',
        'share_id': share,
        'secret': secret,
      };
      state = await _call('/users/work-location', method: 'PUT', data: fields);
      if (!current()) throw _changed;
      if (state['active'] != true ||
          state['share_id'] != share ||
          state['device_id'] != device ||
          _time(state['expires_at'])?.isAfter(DateTime.now()) != true) {
        throw _connection;
      }
      await saveWorkLocationBinding({
        ...fields,
        'api_base_url': base,
        'user': identity.user,
        'organization': identity.org,
        'expires_at': state['expires_at'],
      });
      if (!current()) {
        final local = await workLocationBinding();
        if (local?['share_id'] == share) await clearWorkLocationBinding();
        throw _changed;
      }
    }
    return WorkLocationState(
      enabled: policy.enabled,
      weekdays: policy.weekdays,
      startMinute: policy.startMinute,
      endMinute: policy.endMinute,
      timezone: policy.timezone,
      active: state['active'] == true,
      thisDevice: state['device_id'] == device,
      expiresAt: _time(state['expires_at']),
      lastRequestedAt: _time(state['last_requested_at']),
      lastRequestedBy: state['last_requested_by'] as String?,
      permissionGranted: allowed,
      backgroundAllowed: permission == 'always',
    );
  }

  Future<void> disconnect({bool remote = false}) async {
    _revision++;
    _binding = null;
    if (!AppPlatform.isMobile) return;
    try {
      final binding = await workLocationBinding();
      await clearWorkLocationBinding();
      if (remote && binding != null && !_closed) {
        await _call(
          '/users/work-location',
          method: 'DELETE',
        ).timeout(const Duration(seconds: 3));
      }
    } catch (_) {
      /* сервер отдельно отзывает привязку вместе с сессией */
    }
  }

  Future<WorkLocationPoint> request(int userId) async {
    final current = _guard();
    if (_identity().user == userId) {
      throw const WorkLocationException('Выберите другого сотрудника.');
    }
    final path = '/users/$userId/ping-location';
    final started = await _call(path, method: 'POST');
    final id = started['request_id'];
    final deadline = _time(started['expires_at']);
    if (id is! String ||
        !Uuid.isValidUUID(fromString: id) ||
        deadline == null) {
      throw _connection;
    }
    final timer = Stopwatch()..start();
    while (DateTime.now().isBefore(deadline) && timer.elapsed.inSeconds < 90) {
      if (!current()) throw _changed;
      final result = await _call('$path/$id');
      if (!current()) throw _changed;
      if (result['status'] == 'received') {
        final expires = _time(result['expires_at']);
        final stamp = DateTime.tryParse('${result['timestamp']}')?.toLocal();
        if (stamp == null ||
            expires == null ||
            !expires.isAfter(DateTime.now())) {
          throw _expired;
        }
        return WorkLocationPoint(
          latitude: (result['latitude'] as num).toDouble(),
          longitude: (result['longitude'] as num).toDouble(),
          accuracy: (result['accuracy'] as num).toDouble(),
          timestamp: stamp,
          expiresAt: expires,
          requestId: id,
        );
      }
      if (result['status'] != 'pending') throw _expired;
      await Future<void>.delayed(
        Duration(seconds: timer.elapsed.inSeconds < 15 ? 2 : 4),
      );
    }
    throw _expired;
  }

  Future<bool> pointActive(int userId, String requestId) async {
    if (!Uuid.isValidUUID(fromString: requestId)) return false;
    try {
      final state = await _call('/users/$userId/ping-location/$requestId');
      return state['status'] == 'received' &&
          _time(state['expires_at'])?.isAfter(DateTime.now()) == true;
    } catch (_) {
      return false;
    }
  }
}
