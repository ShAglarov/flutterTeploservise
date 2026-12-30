import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/sber_connection_http_io.dart';
import 'package:teploservice_flutter/services/sber_connection_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    isAdmin: true,
    permissions: {
      PermissionKey.accountCreate: true,
      PermissionKey.qrPaymentsReconcile: true,
    },
  );
  void revoke() => state = state.copyWith(isAdmin: false);
}

class _Storage extends Fake implements SecureStorageService {
  String? token = 'pulse-token';

  @override
  Future<String?> getAccessToken() async => token;
}

class _Device extends Fake implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => 'pulse-device';
}

class _Adapter implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  int code = 200;
  Object? failure;
  Future<void>? wait;
  final payload = <String, Object?>{
    'state': 'disconnected',
    'organization_id': 7,
    'organization_name': 'Учебная организация',
    'message': 'Готово',
    'revision': 'v1',
    'account_last4': '1234',
    'connected': false,
    'can_connect': true,
    'can_disconnect': false,
    'last_sync': null,
    'cert_expires': null,
  };

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? stream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    if (failure != null) throw failure!;
    await wait;
    return ResponseBody.fromString(
      jsonEncode(payload),
      code,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

class _Harness {
  final adapter = _Adapter();
  final storage = _Storage();
  late final auth = TokenRefreshCoordinator(storage);
  late final ProviderContainer scope;
  late final SberConnectionService api;
  int intercepted = 0;

  _Harness({
    String? base,
    bool offline = false,
    OrganizationFunction mode = OrganizationFunction.uk,
  }) {
    final shared =
        Dio(
            BaseOptions(
              baseUrl: base ?? const ServerManagerState().currentBaseUrl,
            ),
          )
          ..httpClientAdapter = adapter
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                intercepted++;
                handler.next(options);
              },
            ),
          );
    scope = ProviderContainer.test(
      overrides: [
        dioProvider.overrideWithValue(shared),
        secureStorageServiceProvider.overrideWithValue(storage),
        deviceIdServiceProvider.overrideWithValue(_Device()),
        tokenRefreshCoordinatorProvider.overrideWithValue(auth),
        currentOrganizationProvider.overrideWithBuild((_, _) => 7),
        currentOrganizationFunctionProvider.overrideWithBuild((_, _) => mode),
        permissionStateProvider.overrideWith(_Permissions.new),
        isOfflineProvider.overrideWithValue(offline),
        sberHttpFactoryProvider.overrideWithValue(
          () => SberHttp(adapter: adapter),
        ),
      ],
    );
    api = scope.listen(sberConnectionProvider, (_, _) {}).read();
  }

  Future<SberConnectionStatus> connect(
    SberConnectionStatus current, {
    int length = 2,
    bool autoSecret = false,
  }) => api.connect(
    current: current,
    clientId: 'demo-id',
    clientSecret: 'secret-marker',
    refreshToken: 'refresh-marker',
    certificate: Uint8List(length),
    password: ' password marker ',
    autoSecret: autoSecret,
  );
}

void main() {
  final rejected = throwsA(
    isA<SberConnectionError>().having(
      (error) => error.toString(),
      'sanitized message',
      isNot(contains('marker')),
    ),
  );

  for (final mode in OrganizationFunction.values) {
    test(
      'Private transport ${mode.name}: status, connect, disconnect',
      () async {
        final env = _Harness(mode: mode);
        final status = await env.api.status();
        expect(status.organizationId, 7);
        expect(status.lastSync, isNull);
        env.adapter.code = 202;
        env.adapter.payload.addAll({
          'state': 'checking',
          'revision': 'v2',
          'can_connect': false,
        });
        expect((await env.connect(status)).state, 'checking');
        env.adapter.code = 200;
        env.adapter.payload.addAll({
          'state': 'connected',
          'connected': true,
          'can_disconnect': true,
          'last_sync': '2026-12-30T00:00:00+00:00',
          'cert_expires': '2027-12-30T12:00:00+03:00',
        });
        final ok = await env.api.status();
        expect(ok.lastSync, DateTime.utc(2026, 12, 30));
        expect(ok.certExpires, DateTime.utc(2027, 12, 30, 9));
        env.adapter.payload.addAll({
          'state': 'disconnected',
          'connected': false,
          'can_disconnect': false,
        });
        final off = await env.api.disconnect(ok);
        expect(off.connected, isFalse);
        final calls = env.adapter.calls;
        expect(env.intercepted, 0);
        expect(calls.map((r) => r.method), ['GET', 'POST', 'GET', 'POST']);
        for (final options in calls) {
          expect(options.uri.scheme, 'https');
          expect(options.uri.query, isEmpty);
          expect(options.headers['Authorization'], 'Bearer pulse-token');
          expect(options.headers['X-Device-Id'], 'pulse-device');
          expect(options.headers['Cache-Control'], 'no-store');
          expect(options.followRedirects, isFalse);
          expect(options.maxRedirects, 0);
          if (options.method == 'GET') expect(options.data, isNull);
        }
        expect(calls[0].uri.path, '/api/v1/qr-payments/sber');
        expect(calls[1].uri.path, '/api/v1/qr-payments/sber/connect');
        expect(jsonDecode(calls[1].data as String), {
          'organization_id': 7,
          'revision': 'v1',
          'client_id': 'demo-id',
          'client_secret': 'secret-marker',
          'refresh_token': 'refresh-marker',
          'certificate': 'AAA=',
          'password': ' password marker ',
        });
        expect(calls.last.uri.path, '/api/v1/qr-payments/sber/disconnect');
        expect(jsonDecode(calls.last.data as String), {
          'organization_id': 7,
          'revision': 'v2',
        });
      },
    );
  }

  test('Auto renewal is explicit and unavailable on legacy servers', () async {
    final env = _Harness();
    final old = await env.api.status();
    expect(old.autoSecret, isNull);
    await expectLater(env.connect(old, autoSecret: true), rejected);
    expect(env.adapter.calls, hasLength(1));
    env.adapter.payload.addAll({'auto_secret': false, 'secret_mode': 'manual'});
    final modern = await env.api.status();
    for (final consent in [false, true]) {
      await env.connect(modern, autoSecret: consent);
      final body = jsonDecode(env.adapter.calls.last.data as String);
      expect(body['auto_secret'], consent);
    }

    env.adapter.payload.addAll({
      'state': 'connected',
      'connected': true,
      'auto_secret': true,
      'can_update_certificate': true,
      'secret_mode': 'rotating',
      'last_check': '2026-12-30T12:00:00+03:00',
      'next_rotation': '2027-01-10T00:00:00Z',
      'attention': true,
      'notice': 'Обновите сертификат.',
    });
    final active = await env.api.status();
    expect(active.autoSecret, isTrue);
    expect(active.secretMode, 'rotating');
    expect(active.lastCheck, DateTime.utc(2026, 12, 30, 9));
    expect(active.nextRotation, DateTime.utc(2027, 1, 10));
    expect(active.attention, isTrue);
    expect(active.notice, 'Обновите сертификат.');

    Future<SberConnectionStatus> renew(
      SberConnectionStatus current,
      int length,
    ) => env.api.replaceCertificate(
      current: current,
      certificate: Uint8List(length),
      password: ' password marker ',
    );
    final before = env.adapter.calls.length;
    await expectLater(renew(old, 2), rejected);
    await expectLater(renew(modern, 2), rejected);
    await expectLater(renew(active, sberCertificateLimit + 1), rejected);
    expect(env.adapter.calls.length, before);
    await renew(active, 2);
    final request = env.adapter.calls.last;
    expect(request.uri.path, '/api/v1/qr-payments/sber/certificate');
    expect(jsonDecode(request.data as String), {
      'organization_id': 7,
      'revision': 'v1',
      'certificate': 'AAA=',
      'password': ' password marker ',
    });
    expect(env.intercepted, 0);
  });

  test('Verify opaque reminders online in the active session', () async {
    final env = _Harness();
    for (final value in [null, 1, 'foo', 'A' * 32, 'f' * 31, '0' * 33]) {
      expect(await env.api.checkReminder(value), isFalse);
    }
    expect(env.adapter.calls, isEmpty);
    final ticket = 'a0' * 16;
    for (final valid in [false, true]) {
      env.adapter.payload
        ..clear()
        ..['available'] = valid;
      expect(await env.api.checkReminder(ticket), valid);
      final req = env.adapter.calls.last;
      expect(req.uri.path, '/api/v1/qr-payments/sber/reminders/check');
      expect(req.method, 'POST');
      expect(jsonDecode(req.data as String), {'ticket': ticket});
      expect(req.headers['Cache-Control'], 'no-store');
    }
    env.auth.invalidateSession();
    await expectLater(env.api.checkReminder(ticket), rejected);
    expect(env.adapter.calls, hasLength(2));
    expect(env.intercepted, 0);
  });

  test('Settings and bank screen share a concurrent status GET', () async {
    final env = _Harness();
    final first = env.api.status();
    final second = env.api.status();
    expect(await first, same(await second));
    expect(env.adapter.calls, hasLength(1));
  });

  test(
    'No replay on redirection, authorization, HTTP and transport errors',
    () async {
      final env = _Harness();
      final status = await env.api.status();
      env.adapter.payload['message'] = 'secret-marker';
      for (final code in [307, 308, 400, 401, 403, 409, 413, 422, 503]) {
        env.adapter.code = code;
        final count = env.adapter.calls.length;
        await expectLater(env.connect(status), rejected);
        expect(env.adapter.calls, hasLength(count + 1));
      }
      env.adapter.failure = StateError('secret-marker');
      await expectLater(env.connect(status), rejected);
    },
  );

  test(
    'Refuses untrusted destinations, missing Pulse token and offline requests',
    () async {
      for (final env in [
        _Harness(base: 'https://other.invalid/api/v1'),
        _Harness(base: 'http://standart.teploservis05.ru/api/v1'),
        _Harness(offline: true),
        _Harness()..storage.token = null,
      ]) {
        await expectLater(env.api.status(), rejected);
        expect(env.adapter.calls, isEmpty);
      }
    },
  );

  test(
    'Rejects stale org, changed session, revoked access, oversized certificate',
    () async {
      final env = _Harness();
      final current = await env.api.status();
      await expectLater(
        env.connect(current, length: sberCertificateLimit + 1),
        rejected,
      );
      await expectLater(env.api.disconnect(current), rejected);
      env.auth.invalidateSession();
      await expectLater(env.connect(current), rejected);
      expect(env.adapter.calls, hasLength(1));

      final crossTenant = _Harness();
      crossTenant.adapter.payload['organization_id'] = 8;
      await expectLater(crossTenant.api.status(), rejected);
      crossTenant.scope.read(currentOrganizationProvider.notifier).set(8);
      await expectLater(crossTenant.connect(current), rejected);
      expect(crossTenant.adapter.calls, hasLength(1));

      final revoked = _Harness();
      (revoked.scope.read(permissionStateProvider.notifier) as _Permissions)
          .revoke();
      await expectLater(revoked.connect(current), rejected);
      expect(revoked.adapter.calls, isEmpty);
    },
  );

  test('No concurrent submission or stale answer after logout', () async {
    final env = _Harness();
    final current = await env.api.status();
    final block = Completer<void>();
    env.adapter.wait = block.future;
    final pending = env.connect(current);
    await Future<void>.delayed(Duration.zero);
    await expectLater(env.connect(current), rejected);
    env.auth.invalidateSession();
    block.complete();
    await expectLater(pending, rejected);
    expect(env.adapter.calls, hasLength(2));
  });
}
