import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';

import '../utils/platform_info.dart';
import 'secure_storage_service.dart';

const _channel = MethodChannel('pulse/work_location');
const _key = 'pulse.work_location.binding.v1';

bool validWorkLocationApi(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      !uri.hasQuery &&
      !uri.hasFragment &&
      uri.path.endsWith('/api/v1');
}

Future<String> workLocationPermission({bool prompt = false}) async {
  if (AppPlatform.isIOS) {
    return await _channel.invokeMethod<String>(
          prompt ? 'requestPermission' : 'permission',
        ) ??
        'denied';
  }
  if (!AppPlatform.isAndroid || !await Geolocator.isLocationServiceEnabled()) {
    return 'disabled';
  }
  var value = await Geolocator.checkPermission();
  if (prompt && value == LocationPermission.denied) {
    value = await Geolocator.requestPermission();
  }
  return switch (value) {
    LocationPermission.always => 'always',
    LocationPermission.whileInUse => 'whileInUse',
    _ => 'denied',
  };
}

Future<Map<String, dynamic>?> workLocationBinding() async {
  if (AppPlatform.isIOS) {
    return _channel.invokeMapMethod<String, dynamic>('current');
  }
  if (!AppPlatform.isAndroid) return null;
  final raw = await appSecureStorage.read(key: _key);
  if (raw == null) return null;
  return jsonDecode(raw) as Map<String, dynamic>;
}

Future<void> saveWorkLocationBinding(Map<String, dynamic> binding) async {
  if (AppPlatform.isIOS) {
    if (await _channel.invokeMethod<bool>('configure', binding) != true) {
      throw StateError('Не удалось сохранить привязку');
    }
  } else if (AppPlatform.isAndroid) {
    await appSecureStorage.write(key: _key, value: jsonEncode(binding));
  }
}

Future<void> clearWorkLocationBinding() async {
  if (AppPlatform.isIOS) {
    await _channel.invokeMethod<void>('clear');
  } else if (AppPlatform.isAndroid) {
    await appSecureStorage.delete(key: _key);
  }
}

/// Data-only FCM and the in-app socket use the same identifiers.
bool acceptsLocationRequest(
  Map<String, dynamic> data,
  Map<String, dynamic> binding,
  int now,
) {
  final expires = int.tryParse('${data['expires_at']}');
  dynamic recipients = data['recipient_ids'];
  if (recipients is String) {
    try {
      recipients = jsonDecode(recipients);
    } on FormatException {
      return false;
    }
  }
  final endpoint = binding['api_base_url'];
  final device = binding['device_id'];
  final share = binding['share_id'];
  final request = data['request_id'];
  return data['action'] == 'ping_location' &&
      device is String &&
      device.isNotEmpty &&
      share is String &&
      Uuid.isValidUUID(fromString: share) &&
      request is String &&
      Uuid.isValidUUID(fromString: request) &&
      binding['user'] is int &&
      binding['organization'] is int &&
      recipients is List &&
      recipients.length == 1 &&
      recipients.first == binding['user'] &&
      int.tryParse('${data['organization_id']}') == binding['organization'] &&
      data['target_device_id'] == binding['device_id'] &&
      data['share_id'] == binding['share_id'] &&
      expires != null &&
      expires > now &&
      binding['expires_at'] is int &&
      binding['expires_at'] > now &&
      endpoint is String &&
      validWorkLocationApi(endpoint);
}

int get _seconds => DateTime.now().millisecondsSinceEpoch ~/ 1000;
final _inFlight = <String>{};

@pragma('vm:entry-point')
Future<void> handleBackgroundLocationMessage(RemoteMessage message) async {
  if (message.data['action'] == 'ping_location') {
    await handleWorkLocationRequest(message.data, background: true);
  }
}

Future<void> handleWorkLocationRequest(
  Map<String, dynamic> data, {
  bool background = false,
}) async {
  final id = data['request_id'];
  if (id is! String || !_inFlight.add(id)) return;
  try {
    if (AppPlatform.isIOS) {
      await _channel.invokeMethod<bool>('handle', data);
      return;
    }
    if (!AppPlatform.isAndroid) return;
    final binding = await workLocationBinding();
    if (binding == null || !acceptsLocationRequest(data, binding, _seconds)) {
      return;
    }
    Future<bool> permitted() async {
      final permission = await workLocationPermission();
      final foreground =
          !background &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
      if (permission != 'always' &&
          !(foreground && permission == 'whileInUse')) {
        return false;
      }
      final current = await workLocationBinding();
      return current != null &&
          current['secret'] == binding['secret'] &&
          acceptsLocationRequest(data, current, _seconds);
    }

    if (!await permitted()) return;

    // Do not load the employee's access/refresh tokens in a background isolate.
    final api = Dio(
      BaseOptions(
        baseUrl: binding['api_base_url'] as String,
        followRedirects: false,
        connectTimeout: const Duration(seconds: 4),
        sendTimeout: const Duration(seconds: 4),
        receiveTimeout: const Duration(seconds: 4),
      ),
    );
    try {
      final body = {
        'request_id': id,
        'share_id': binding['share_id'],
        'device_id': binding['device_id'],
        'secret': binding['secret'],
      };
      final check = await api.post<dynamic>(
        '/users/work-location/check',
        data: body,
      );
      if (check.statusCode != 200 ||
          check.data is! Map ||
          check.data['active'] != true ||
          !await permitted()) {
        return;
      }
      final start = DateTime.now().toUtc();
      final fix = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      if (fix.isMocked ||
          fix.timestamp.isBefore(start) ||
          fix.timestamp.isAfter(DateTime.now()) ||
          (fix.latitude == 0 && fix.longitude == 0) ||
          !fix.accuracy.isFinite ||
          fix.accuracy < 0 ||
          !await permitted()) {
        return;
      }
      await api.post<dynamic>(
        '/users/work-location/respond',
        data: {
          ...body,
          'latitude': fix.latitude,
          'longitude': fix.longitude,
          'accuracy': fix.accuracy,
          'timestamp': fix.timestamp.millisecondsSinceEpoch ~/ 1000,
        },
      );
    } finally {
      api.close(force: true);
    }
  } catch (_) {
    // No deferred send, token or coordinate logging. The requester sees a timeout.
  } finally {
    _inFlight.remove(id);
  }
}
