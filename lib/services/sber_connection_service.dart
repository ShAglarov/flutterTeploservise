import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/connectivity_provider.dart';
import 'base_api_service.dart';
import 'device_id_service.dart';
import 'permission_service.dart';
import 'sber_connection_http_io.dart'
    if (dart.library.js_interop) 'sber_connection_http_web.dart';
import 'secure_storage_service.dart';
import 'server_manager.dart';
import 'tenant_service.dart';

const sberCertificateLimit = 128 * 1024;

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
  });

  final String state, message, organizationName, accountLast4, revision;
  final int organizationId;
  final bool connected, canConnect, canDisconnect;
  final DateTime? lastSync, certExpires;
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
  });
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
    this.check,
  );
  final int? org;
  final SberHttp http;
  final String base;
  final SecureStorageService storage;
  final DeviceIdService device;
  final void Function() check;
  bool _sending = false;

  @override
  Future<SberConnectionStatus> status() => _request('');

  @override
  Future<SberConnectionStatus> connect({
    required SberConnectionStatus current,
    required String clientId,
    required String clientSecret,
    required String refreshToken,
    required Uint8List certificate,
    required String password,
  }) async {
    if (!current.canConnect) throw _changed;
    if (clientId.trim().isEmpty ||
        clientId.length > 256 ||
        clientSecret.trim().isEmpty ||
        clientSecret.length > 4096 ||
        refreshToken.trim().isEmpty ||
        refreshToken.length > 8192 ||
        password.isEmpty ||
        password.length > 256 ||
        certificate.isEmpty ||
        certificate.length > sberCertificateLimit) {
      throw _invalid;
    }
    return _request(
      '/connect',
      current: current,
      fields: {
        'client_id': clientId.trim(),
        'client_secret': clientSecret.trim(),
        'refresh_token': refreshToken.trim(),
        'certificate': base64Encode(certificate),
        'password': password,
      },
    );
  }

  @override
  Future<SberConnectionStatus> disconnect(SberConnectionStatus current) async {
    if (!current.canDisconnect) throw _changed;
    return _request('/disconnect', current: current);
  }

  Future<SberConnectionStatus> _request(
    String suffix, {
    SberConnectionStatus? current,
    Map<String, String>? fields,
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
      final (code, text) = await http.send(
        target,
        {
          'Authorization': 'Bearer $token',
          'X-Device-Id': deviceId,
          'Accept': 'application/json',
          'Cache-Control': 'no-store',
          if (current != null) 'Content-Type': 'application/json',
        },
        current == null
            ? null
            : jsonEncode({
                'organization_id': org,
                'revision': current.revision,
                ...?fields,
              }),
      );
      check();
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
      final data = jsonDecode(text) as Map<String, dynamic>;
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
      );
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
}
