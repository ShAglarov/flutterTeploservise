import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../utils/app_logger.dart';
import 'background_process_gate.dart';
import 'incident_push_navigation.dart';
import 'mobile_push_service.dart';
import 'permission_service.dart';
import 'wns_push_service.dart';

export 'wns_push_service.dart' show WindowsDelivery;

final windowsNotificationServiceProvider = Provider<WindowsNotificationService>(
  (ref) {
    final service = WindowsNotificationService(
      register: (request) =>
          ref.read(wnsPushServiceProvider).registerIfWindows(request: request),
    );
    final gate = ref.read(backgroundProcessGateProvider);
    gate.registerPauseHook('windows_notifications', (mode) {
      if (mode != BackgroundProcessMode.offline) service.stop();
    });
    ref.onDispose(() {
      gate.unregisterPauseHook('windows_notifications');
      service.dispose();
    });
    return service;
  },
);

/// Персональные события сервера не пересекаются с журналом синхронизации.
/// Windows получает только видимый текст и одноразовый идентификатор клика.
class WindowsNotificationService {
  WindowsNotificationService({
    required Future<WindowsDelivery?> Function(CancelToken) register,
  }) : _register = register;

  static const _channel = MethodChannel(
    'com.teploservice/desktop_notifications',
  );
  final Future<WindowsDelivery?> Function(CancelToken) _register;
  final _delivery = ValueNotifier<WindowsDelivery?>(null);
  final _failed = ValueNotifier(false);
  final _trayEnabled = ValueNotifier(false);
  ValueListenable<WindowsDelivery?> get delivery => _delivery;
  ValueListenable<bool> get failed => _failed;
  ValueListenable<bool> get trayEnabled => _trayEnabled;

  final _events = <String>{};
  final _targets = <String, Map<String, dynamic>?>{};
  StreamSubscription<Map<String, dynamic>>? _messages;
  StreamSubscription<BackgroundProcessMode>? _mode;
  CancelToken? _request;
  Timer? _retry;
  Object? _lifetime;
  bool Function()? _current;
  String? _trayKey;
  int _trayRevision = 0;

  void start({
    required MobilePushSession session,
    required String profile,
    required bool Function() current,
    required BackgroundProcessGate gate,
    required Stream<Map<String, dynamic>> messages,
    required Future<PermissionSnapshot> Function() permissions,
    required void Function(Map<String, dynamic>) onOpen,
  }) {
    stop();
    final lifetime = Object();
    _lifetime = lifetime;
    bool valid() => identical(lifetime, _lifetime) && current();
    _current = valid;
    _trayKey = 'windows.tray.$profile';
    _channel.setMethodCallHandler((call) async {
      final id = call.arguments;
      if (!valid() || id is! String || !_targets.containsKey(id)) return;
      if (call.method == 'failed') {
        _targets.remove(id);
        _failed.value = true;
      } else if (call.method == 'activated') {
        final data = _targets.remove(id);
        // _openPush повторно проверит сессию и права перед навигацией.
        if (data != null) onOpen(data);
      }
    });
    unawaited(_native('clear'));
    unawaited(_restoreTray(valid, _trayRevision));

    _messages = messages.listen((message) async {
      if (!valid() || !gate.isBackgroundWorkAllowed) return;
      try {
        if (message case {
          'type': 'desktop_notification',
          'organization_id': int org,
          'recipient_ids': [int user],
          'title': String title,
          'body': String body,
          'data': Map<String, dynamic> data,
        }) {
          final recipients = data['recipient_ids'];
          if (org != session.organization ||
              user != session.user ||
              data['organization_id'] != org ||
              recipients is! List ||
              recipients.length != 1 ||
              recipients.first != user) {
            return;
          }
          final event = switch (data) {
            {'type': 'resident_registration_request', 'resident_id': int id} =>
              'resident-$id',
            {
              'type': 'boiler_telemetry_alert' || 'boiler_telemetry_escalation',
              'event_id': int id,
            }
                when id > 0 =>
              '${data['type']}-$id',
            {'event_id': String id} when id.isNotEmpty => 'incident-$id',
            _ => null,
          };
          if (event == null || _events.contains(event)) return;
          final target = await pushTarget(
            data,
            desktop: true,
            session: session,
            current: valid,
            permissions: permissions,
          );
          if (target == null ||
              !valid() ||
              !gate.isBackgroundWorkAllowed ||
              !_events.add(event)) {
            return;
          }
          if (_events.length > 512) _events.remove(_events.first);
          final subtitle = message['subtitle'];
          await _show(
            title,
            subtitle is String && subtitle.isNotEmpty
                ? '$subtitle\n$body'
                : body,
            {
              'type': data['type'],
              switch (target.destination) {
                PushDestination.residentRequests => 'resident_id',
                PushDestination.boilerJournal => 'boiler_house_id',
                _ => 'incident_id',
              }: target.id,
              'organization_id': org,
              'recipient_ids': [user],
              'action_user_id': data['action_user_id'],
            },
          );
        }
      } catch (error) {
        logDebug('Уведомление Windows пропущено (${error.runtimeType})');
      }
    });

    var failures = 0;
    Future<void> connect() async {
      if (!valid() || !gate.isBackgroundWorkAllowed || _request != null) return;
      _retry?.cancel();
      final request = _request = CancelToken();
      WindowsDelivery? result;
      try {
        result = await _register(request);
      } catch (error) {
        logDebug('Регистрация Windows недоступна (${error.runtimeType})');
      }
      if (!valid() || request.isCancelled) return;
      _request = null;
      _delivery.value = result;
      final ok = result != null && result != WindowsDelivery.liveRetry;
      // Обновляем канал у диспетчеров, которые не закрывают Pulse сутками.
      failures = ok ? 0 : (failures + 1).clamp(1, 7);
      _retry = Timer(
        ok ? const Duration(hours: 24) : Duration(seconds: 5 << (failures - 1)),
        connect,
      );
    }

    _mode = gate.modeChanges.listen((mode) {
      if (!valid()) return;
      if (mode == BackgroundProcessMode.active) {
        unawaited(connect());
      } else {
        _cancelRequest();
      }
    });
    unawaited(connect());
  }

  Future<bool> _native(String method, [Map<String, dynamic>? args]) async {
    try {
      return await _channel.invokeMethod<bool>(method, args) == true;
    } catch (error) {
      logDebug('Windows $method (${error.runtimeType})');
      return false;
    }
  }

  Future<bool> showTest() => _show(
    'Pulse',
    'Проверка уведомлений. Этот пример видите только вы.',
    null,
  );

  Future<bool> _show(
    String title,
    String body,
    Map<String, dynamic>? target,
  ) async {
    final valid = _current;
    if (valid == null || !valid()) return false;
    final id = const Uuid().v4().replaceAll('-', '').substring(0, 16);
    _targets[id] = target;
    if (_targets.length > 128) _targets.remove(_targets.keys.first);
    final ok = await _native('show', {'id': id, 'title': title, 'body': body});
    if (!valid() || !_targets.containsKey(id)) return false;
    if (!ok) _targets.remove(id);
    _failed.value = !ok;
    return ok;
  }

  Future<void> _restoreTray(bool Function() valid, int revision) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (valid() &&
          revision == _trayRevision &&
          prefs.getBool(_trayKey!) == true) {
        await setTray(true);
      }
    } catch (error) {
      logDebug('Настройка трея недоступна (${error.runtimeType})');
    }
  }

  Future<bool> setTray(bool enabled) async {
    final valid = _current;
    if (valid == null || !valid()) return false;
    final revision = ++_trayRevision;
    final ok = await _native('setTray', {'enabled': enabled});
    if (!ok || !valid() || revision != _trayRevision) return false;
    _trayEnabled.value = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!valid() || revision != _trayRevision) return false;
      return await prefs.setBool(_trayKey!, enabled);
    } catch (_) {
      return false;
    }
  }

  void _cancelRequest() {
    _retry?.cancel();
    _retry = null;
    _request?.cancel();
    _request = null;
  }

  void stop() {
    if (_lifetime == null) return;
    _lifetime = null;
    _current = null;
    _cancelRequest();
    unawaited(_messages?.cancel());
    unawaited(_mode?.cancel());
    _channel.setMethodCallHandler(null);
    _events.clear();
    _targets.clear();
    unawaited(_native('clear'));
    unawaited(_native('setTray', {'enabled': false}));
    _delivery.value = null;
    _failed.value = _trayEnabled.value = false;
  }

  void dispose() {
    stop();
    _delivery.dispose();
    _failed.dispose();
    _trayEnabled.dispose();
  }
}
