import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/connectivity_provider.dart';
import 'base_api_service.dart';
import 'device_id_service.dart';
import 'permission_service.dart';
import 'realtime_event_bus.dart';
import 'sber_connection_http_io.dart'
    if (dart.library.js_interop) 'sber_connection_http_web.dart';
import 'secure_storage_service.dart';
import 'server_manager.dart';
import 'tenant_service.dart';

const sberCertificateLimit = 128 * 1024;
const sberReminderType = 'sber_connection';

bool canManageSber(PermissionSnapshot permissions, {required bool hasUk}) =>
    permissions.isLoaded &&
    permissions.isAdmin &&
    permissions.canReviewQrPayments(hasUk: hasUk);

class SberConnectionError implements Exception {
  const SberConnectionError(this.message);
  final String message;
  @override
  String toString() => message;
}

class SberConnectionStatus {
  const SberConnectionStatus({
    required this.state,
    required this.message,
    required this.organizationName,
    required this.accountLast4,
    required this.revision,
    required this.organizationId,
    required this.connected,
    required this.canConnect,
    required this.canDisconnect,
    this.lastSync,
    this.certExpires,
    this.autoSecret,
    this.canUpdateCertificate = false,
    this.secretMode = 'manual',
    this.lastCheck,
    this.nextRotation,
    this.attention = false,
    this.notice = '',
  });

  final String state, message, organizationName, accountLast4, revision;
  final int organizationId;
  final bool connected, canConnect, canDisconnect;
  final DateTime? lastSync, certExpires, lastCheck, nextRotation;
  // Absent on servers which predate maintenance and certificate replacement.
  final bool? autoSecret;
  final bool canUpdateCertificate;
  final String secretMode, notice;
  final bool attention;

  bool get canReplaceCertificate =>
      canUpdateCertificate && connected && canConnect && state != 'checking';
}

abstract interface class SberConnectionService {
  Future<SberConnectionStatus> status();
  Future<SberConnectionStatus> connect({
    required SberConnectionStatus current,
    required String clientId,
    required String clientSecret,
    required String refreshToken,
    required Uint8List certificate,
    required String password,
    required bool autoSecret,
  });
  Future<SberConnectionStatus> replaceCertificate({
    required SberConnectionStatus current,
    required Uint8List certificate,
    required String password,
  });
  Future<bool> checkReminder(Object? ticket);
  Future<SberConnectionStatus> disconnect(SberConnectionStatus current);
}

// The standard client installs mutation, realtime, logging, retry and cache
// interceptors. Share its server selection only, never its request pipeline.
@visibleForTesting
final sberHttpFactoryProvider = Provider<SberHttp Function()>(
  (_) => SberHttp.new,
);

final sberConnectionProvider = Provider.autoDispose<SberConnectionService>((
  ref,
) {
  final org = ref.watch(currentOrganizationProvider);
  final function = ref.watch(currentOrganizationFunctionProvider);
  final session = ref.watch(tenantSessionProvider);
  final granted = ref.watch(
    permissionStateProvider.select(
      (p) => canManageSber(p, hasUk: function.hasUk),
    ),
  );
  final base = ref.watch(dioProvider).options.baseUrl;
  final auth = ref.watch(tokenRefreshCoordinatorProvider);
  final generation = auth.generation;
  final http = ref.watch(sberHttpFactoryProvider)();
  ref.onDispose(http.close);
  return _Service(
    org,
    http,
    base,
    ref.watch(secureStorageServiceProvider),
    ref.watch(deviceIdServiceProvider),
    auth,
    ref.watch(realtimeEventBusProvider),
    () {
      if (!ref.mounted ||
          !granted ||
          org == null ||
          org <= 0 ||
          session != TenantService.sessionGeneration ||
          !auth.active ||
          auth.generation != generation ||
          ref.read(currentOrganizationProvider) != org ||
          ref.read(currentOrganizationFunctionProvider) != function ||
          ref.read(dioProvider).options.baseUrl != base ||
          !canManageSber(
            ref.read(permissionStateProvider),
            hasUk: function.hasUk,
          )) {
        throw _expired;
      }
      if (ref.read(isOfflineProvider)) {
        throw const SberConnectionError(
          'Для подключения банка нужен интернет.',
        );
      }
    },
  );
});

const _expired = SberConnectionError(
  'Доступ изменился. Войдите в Pulse и снова откройте настройки банка.',
);
const _invalid = SberConnectionError(
  'Проверьте параметры Sber API, файл .p12 и пароль сертификата.',
);
const _changed = SberConnectionError(
  'Настройки изменились. Обновите статус перед повторной попыткой.',
);

class _Service implements SberConnectionService {
  _Service(
    this.org,
    this.http,
    this.base,
    this.storage,
    this.device,
    this.auth,
    this.events,
    this.check,
  );
  final int? org;
  final SberHttp http;
  final String base;
  final SecureStorageService storage;
  final DeviceIdService device;
  final TokenRefreshCoordinator auth;
  final RealtimeEventBus events;
  final void Function() check;
  bool _sending = false;
  Future<SberConnectionStatus>? _reading;

  @override
  Future<SberConnectionStatus> status() => _reading ??= _request(
    '',
    _parseStatus,
  ).whenComplete(() => _reading = null);

  @override
  Future<bool> checkReminder(Object? ticket) async {
    if (ticket is! String || !RegExp(r'^[a-f0-9]{32}$').hasMatch(ticket)) {
      return false;
    }
    // An alert contains no tenant or recipient details. Verify the opaque
    // ticket against the current session before navigating to bank settings.
    return _request(
      '/reminders/check',
      (data) => data['available'] == true,
      fields: {'ticket': ticket},
    );
  }

  Map<String, String> _certificate(Uint8List bytes, String password) {
    if (password.isEmpty ||
        password.length > 256 ||
        bytes.isEmpty ||
        bytes.length > sberCertificateLimit) {
      throw _invalid;
    }
    return {'certificate': base64Encode(bytes), 'password': password};
  }

  @override
  Future<SberConnectionStatus> replaceCertificate({
    required SberConnectionStatus current,
    required Uint8List certificate,
    required String password,
  }) async {
    if (!current.canReplaceCertificate) throw _changed;
    return _request(
      '/certificate',
      _parseStatus,
      current: current,
      fields: _certificate(certificate, password),
    );
  }

  @override
  Future<SberConnectionStatus> connect({
    required SberConnectionStatus current,
    required String clientId,
    required String clientSecret,
    required String refreshToken,
    required Uint8List certificate,
    required String password,
    required bool autoSecret,
  }) async {
    if (!current.canConnect || (autoSecret && current.autoSecret == null)) {
      throw _changed;
    }
    if (clientId.trim().isEmpty ||
        clientId.length > 256 ||
        clientSecret.trim().isEmpty ||
        clientSecret.length > 4096 ||
        refreshToken.trim().isEmpty ||
        refreshToken.length > 8192) {
      throw _invalid;
    }
    return _request(
      '/connect',
      _parseStatus,
      current: current,
      fields: {
        'client_id': clientId.trim(),
        'client_secret': clientSecret.trim(),
        'refresh_token': refreshToken.trim(),
        ..._certificate(certificate, password),
        if (current.autoSecret != null) 'auto_secret': autoSecret,
      },
    );
  }

  @override
  Future<SberConnectionStatus> disconnect(SberConnectionStatus current) async {
    if (!current.canDisconnect) throw _changed;
    return _request('/disconnect', _parseStatus, current: current);
  }

  Future<T> _request<T>(
    String suffix,
    T Function(Map<String, dynamic>) parse, {
    SberConnectionStatus? current,
    Map<String, Object>? fields,
  }) async {
    if (_sending) {
      throw const SberConnectionError('Дождитесь ответа на предыдущий запрос.');
    }
    _sending = true;
    try {
      check();
      if (current != null &&
          (current.organizationId != org || current.revision.isEmpty)) {
        throw _changed;
      }
      // ServerManagerState without saved entries uses the build's trusted
      // endpoint, independent of custom servers added through Settings.
      final target = Uri.parse('$base/qr-payments/sber$suffix');
      if (base != const ServerManagerState().currentBaseUrl ||
          !target.isScheme('https') ||
          target.userInfo.isNotEmpty ||
          target.host.isEmpty ||
          target.hasQuery ||
          target.hasFragment ||
          !http.allows(target)) {
        throw const SberConnectionError(
          'Откройте настройки банка на защищённом сервере Pulse.',
        );
      }
      final token = await storage.getAccessToken();
      if (token == null || token.isEmpty) throw _expired;
      final deviceId = await device.getDeviceId();
      check();
      final read = current == null && fields == null;
      Future<(int, String)> send(String bearer) => http.send(
        target,
        {
          'Authorization': 'Bearer $bearer',
          'X-Device-Id': deviceId,
          'Accept': 'application/json',
          'Cache-Control': 'no-store',
          if (!read) 'Content-Type': 'application/json',
        },
        read
            ? null
            : jsonEncode({
                if (current != null) ...{
                  'organization_id': org,
                  'revision': current.revision,
                },
                ...?fields,
              }),
      );
      final generation = auth.generation;
      var (code, text) = await send(token);
      check();
      if (code == 401) {
        // Координатор получает только токен Pulse. Секреты и сертификат
        // остаются в отдельном транспорте и никогда не отправляются повторно.
        final result = await auth.refreshToken(
          baseUrl: base,
          failedAccessToken: token,
        );
        // Отзыв относится ко всему сеансу Pulse, даже если экран уже закрыт.
        // Координатор сверяет поколение перед очисткой токенов.
        if (result == TokenRefreshResult.rejected) {
          await auth.rejectAndNotify(generation, events);
          throw _expired;
        }
        check();
        if (result == TokenRefreshResult.networkError) {
          throw const SberConnectionError(
            'Нет связи с Pulse. После восстановления связи проверьте статус подключения.',
          );
        }
        if (!read) {
          throw const SberConnectionError(
            'Сеанс обновлён. Команда не повторялась. Проверьте статус подключения.',
          );
        }
        final fresh = await storage.getAccessToken();
        check();
        if (fresh == null || fresh.isEmpty || !http.allows(target)) throw _expired;
        (code, text) = await send(fresh);
        check();
      }
      if (code != 200 && code != 202) {
        throw switch (code) {
          400 || 413 || 422 => _invalid,
          401 => _expired,
          403 => const SberConnectionError('Нет прав на настройку СберБизнес.'),
          409 => _changed,
          404 || 503 => const SberConnectionError(
            'Сервис подключения СберБизнес пока недоступен.',
          ),
          _ => const SberConnectionError(
            'Сервер не подтвердил запрос. Проверьте статус подключения.',
          ),
        };
      }
      return parse(jsonDecode(text) as Map<String, dynamic>);
    } on SberConnectionError {
      rethrow;
    } catch (_) {
      // Neither transport exceptions nor invalid server replies must escape:
      // both can contain the entire request, including the PKCS#12 container.
      throw const SberConnectionError(
        'Нет ответа от Pulse. Обновите статус перед повторной попыткой.',
      );
    } finally {
      _sending = false;
    }
  }

  SberConnectionStatus _parseStatus(Map<String, dynamic> data) {
    final tail = data['account_last4'] as String;
    const states = {
      'unavailable',
      'external',
      'disconnected',
      'checking',
      'connected',
      'error',
    };
    if (data['organization_id'] != org ||
        !states.contains(data['state']) ||
        (data['revision'] as String).isEmpty ||
        tail.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(tail)) {
      throw const FormatException();
    }
    DateTime? date(String name) =>
        data[name] == null ? null : DateTime.parse(data[name] as String);
    return SberConnectionStatus(
      organizationId: data['organization_id'] as int,
      organizationName: data['organization_name'] as String,
      accountLast4: tail,
      state: data['state'] as String,
      message: data['message'] as String,
      revision: data['revision'] as String,
      connected: data['connected'] as bool,
      canConnect: data['can_connect'] as bool,
      canDisconnect: data['can_disconnect'] as bool,
      lastSync: date('last_sync'),
      certExpires: date('cert_expires'),
      autoSecret: data['auto_secret'] as bool?,
      canUpdateCertificate: data['can_update_certificate'] as bool? ?? false,
      secretMode: data['secret_mode'] as String? ?? 'manual',
      lastCheck: date('last_check'),
      nextRotation: date('next_rotation'),
      attention: data['attention'] as bool? ?? false,
      notice: data['notice'] as String? ?? '',
    );
  }
}
