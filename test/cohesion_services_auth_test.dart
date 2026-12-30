import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/legal_decision_version.dart';
import 'package:teploservice_flutter/services/backup_service.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/comment_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/qr_payments_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/sber_connection_http_io.dart';
import 'package:teploservice_flutter/services/sber_connection_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'offline/fake_adapter.dart';

const attachment = '/incidents/7/comments/2/attachment';
const bank = '/qr-payments/sber';

class _Storage extends Fake implements SecureStorageService {
  String? token = 'old';
  String? refresh = 'pulse-refresh';
  int clears = 0;
  @override
  Future<String?> getAccessToken() async => token;
  @override
  Future<String?> getRefreshToken() async => refresh;
  @override
  Future<void> saveAccessToken(String token) async => this.token = token;
  @override
  Future<void> saveRefreshToken(String token) async => refresh = token;
  @override
  Future<void> clearAuthData() async {
    clears++;
    token = refresh = null;
  }
}

class _Device extends Fake implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => 'device';
}

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    isAdmin: true,
    permissions: {
      PermissionKey.accountCreate: true,
      PermissionKey.qrPaymentsReconcile: true,
      PermissionKey.incidentRead: true,
      PermissionKey.incidentCommentRead: true,
      PermissionKey.legalCaseRead: true,
    },
  );

  void revoke() => state = state.copyWith(isAdmin: false);
}

class _Cache extends OfflineCacheStore {
  _Cache(super.db);
  int writes = 0;
  @override
  Future<bool> saveIfCurrent(
    String path,
    Object token,
    Future<void> Function() save,
  ) => super.saveIfCurrent(path, token, () async {
    writes++;
    await save();
  });
}

class _Connection extends ServerReachabilityNotifier {
  _Connection() : super(() async => true);
  int successes = 0;
  @override
  void reportSuccess() {
    successes++;
    super.reportSuccess();
  }
}

class _Coordinator extends TokenRefreshCoordinator {
  _Coordinator(super.storage, {required super.refreshDio});
  final joined = Completer<void>();
  int callers = 0;

  @override
  Future<TokenRefreshResult> refreshToken({
    required String baseUrl,
    String? failedAccessToken,
  }) {
    if (++callers == 3) joined.complete();
    return super.refreshToken(
      baseUrl: baseUrl,
      failedAccessToken: failedAccessToken,
    );
  }
}

class _Harness {
  final adapter = FakeAdapter();
  final device = _Device();
  final storage = _Storage();
  final connection = _Connection();
  final events = <AppEvent>[];
  final refreshStarted = Completer<void>();
  final release = Completer<void>();
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  late final cache = _Cache(db);
  late final _Coordinator auth;
  late final ProviderContainer scope;
  late final RealtimeService ws;
  late final Dio http;
  late final SberConnectionService sber;
  int socketAttempts = 0;
  bool offline = false;

  _Harness({
    FakeReply refresh = const FakeReply(200, {
      'access_token': 'fresh',
      'refresh_token': 'rotated',
    }),
    bool pause = false,
    int ticketRetryStatus = 200,
  }) {
    final refreshDio = fakeDio(adapter)
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            if (!refreshStarted.isCompleted) refreshStarted.complete();
            if (pause) await release.future;
            handler.next(options);
          },
        ),
      );
    auth = _Coordinator(storage, refreshDio: refreshDio);
    final manager = ServerManagerNotifier(
      read: (_) async => null,
      write: (_, _) async {},
      onServerSwitch: () async {},
    );
    scope = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        outboxActorScopeProvider.overrideWithValue(
          const OutboxActorScope(organizationId: 7, userId: 3),
        ),
        serverManagerProvider.overrideWithValue(manager),
        secureStorageServiceProvider.overrideWithValue(storage),
        deviceIdServiceProvider.overrideWithValue(device),
        tokenRefreshCoordinatorProvider.overrideWithValue(auth),
        serverReachabilityProvider.overrideWith(() => connection),
        currentOrganizationProvider.overrideWithBuild((_, _) => 7),
        currentOrganizationFunctionProvider.overrideWithBuild(
          (_, _) => OrganizationFunction.uk,
        ),
        offlineIdentityProvider.overrideWithBuild(
          (_, _) => (org: 7, user: 3, suffix: '_local', folder: 'local'),
        ),
        permissionStateProvider.overrideWith(_Rights.new),
        offlineCacheStoreProvider.overrideWithValue(cache),
        isOfflineProvider.overrideWith((_) => offline),
        sberHttpFactoryProvider.overrideWithValue(
          () => SberHttp(adapter: adapter),
        ),
      ],
    );
    http = scope.read(dioProvider)..httpClientAdapter = adapter;
    sber = scope.listen(sberConnectionProvider, (_, _) {}).read();
    final bus = scope.read(realtimeEventBusProvider);
    final sub = bus.appEvents.listen(events.add);
    final tickets = fakeDio(adapter);
    ws = RealtimeService(
      storage,
      device,
      refreshCoordinator: auth,
      eventBus: bus,
      ticketDio: tickets,
    );
    addTearDown(() async {
      ws.dispose();
      await sub.cancel();
      http.close();
      tickets.close();
      refreshDio.close();
      scope.dispose();
      manager.dispose();
      await db.close();
    });
    bool fresh(RequestOptions request) =>
        request.headers['Authorization'] == 'Bearer fresh';
    adapter.on('POST', '/api/v1/auth/refresh', (_) => refresh);
    adapter.on(
      'GET',
      '/api/v1$attachment',
      (request) => fresh(request)
          ? const FakeReply(200, 'attachment')
          : const FakeReply(401),
    );
    adapter.on('POST', '/api/v1/auth/ws-ticket', (request) {
      if (!fresh(request)) return const FakeReply(401);
      // The ticket boundary is the end of this test. Never open a socket.
      if (ticketRetryStatus == 200) ws.disconnect();
      return FakeReply(ticketRetryStatus, {'ticket': 'one-time'});
    });
    adapter.on(
      'GET',
      '/api/v1$bank',
      (request) => fresh(request)
          ? const FakeReply(200, {
              'state': 'connected',
              'message': 'ok',
              'organization_name': 'test',
              'account_last4': '1234',
              'revision': '1',
              'organization_id': 7,
              'connected': true,
              'can_connect': false,
              'can_disconnect': true,
            })
          : const FakeReply(401),
    );
  }

  List<RequestOptions> requests(String path) =>
      adapter.requests.where((r) => r.uri.path == '/api/v1$path').toList();
  Future<void> ticket() => HttpOverrides.runZoned(
    ws.connect,
    createHttpClient: (_) {
      socketAttempts++;
      throw StateError('Unexpected external connection');
    },
  );
  Future<List<int>> download() =>
      CommentService(http).downloadAttachmentBytes(attachment);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    '401 при восстановлении обновляет токен без повторного отката',
    () async {
      final h = _Harness();
      const path = '/backups/7/restore';
      h.adapter.on('POST', '/api/v1$path', (_) => const FakeReply(401));
      await expectLater(
        BackupService(h.http).restore(7, 'manual'),
        throwsA(isA<DioException>()),
      );
      expect(h.requests(path), hasLength(1));
      expect(h.requests('/auth/refresh'), hasLength(1));
      expect(h.storage.token, 'fresh');
    },
  );

  for (final replaced in [true, false]) {
    test(
      '401 при скачивании решения, замена при обновлении токена = $replaced',
      () async {
        final h = _Harness(pause: true);
        const path = '/legal-cases/account/12/decision-file';
        Map<String, dynamic> card(int day) => {
          'organization_id': 7,
          'account_id': 12,
          'cycle_number': 2,
          'has_decision_file': true,
          'decision_file_uploaded_at': '2026-03-1${day}T08:00:00Z',
        };
        await h.cache.absorbLegalCase(12, card(1));
        final version = LegalDecisionVersion.fromRecord(card(1))!;
        h.adapter.on(
          'GET',
          '/api/v1$path',
          (request) => request.headers['Authorization'] == 'Bearer fresh'
              ? const FakeReply(200, 'bytes')
              : const FakeReply(401),
        );
        final request = h.http.get<List<int>>(
          path,
          options: Options(
            responseType: ResponseType.bytes,
            extra: {LegalDecisionVersion.extra: version},
          ),
        );
        final result = expectLater(
          request,
          replaced
              ? throwsA(isA<DioException>())
              : completion(
                  isA<Response<List<int>>>().having(
                    (r) => r.data,
                    'bytes',
                    isNotEmpty,
                  ),
                ),
        );
        await h.refreshStarted.future.timeout(const Duration(seconds: 3));
        if (replaced) await h.cache.absorbLegalCase(12, card(2));
        h.release.complete();
        await result;
        expect(h.requests('/auth/refresh'), hasLength(1));
        expect(h.requests(path), hasLength(2));
        if (!replaced) {
          h.offline = true;
          h.scope.invalidate(isOfflineProvider);
          final local = await h.http.get<List<int>>(
            path,
            options: Options(
              responseType: ResponseType.bytes,
              extra: {LegalDecisionVersion.extra: version},
            ),
          );
          expect(local.data, isNotEmpty);
          expect(h.requests(path), hasLength(2));
        }
      },
    );
  }

  test(
    'Смена режима во время обновления токена останавливает повтор очереди',
    () async {
      final h = _Harness(pause: true);
      final gate = BackgroundProcessGate(
        initialMode: BackgroundProcessMode.active,
      );
      addTearDown(gate.dispose);
      final access = QueueAuthorization(
        gate: gate,
        isCurrent: () => true,
        verified: () => true,
        refresh: () async => true,
      );
      expect(await access.authorize(), isTrue);
      const path = '/incidents/7/comments';
      h.adapter.on('POST', '/api/v1$path', (req) => const FakeReply(401));
      final result = expectLater(
        guardDelivery(
          h.http,
          access,
          () => h.http.post(path, data: {'text': 'Проверка'}),
        ),
        throwsA(predicate<Object>(deliveryPaused)),
      );
      await h.refreshStarted.future;
      gate.transitionTo(
        BackgroundProcessMode.transitioning,
        reason: 'смена пользователя',
      );
      h.release.complete();
      await result;
      expect(h.requests(path), hasLength(1));
      expect(h.requests('/auth/refresh'), hasLength(1));
    },
  );

  for (final (label, refresh) in [
    (
      'success',
      const FakeReply(200, {
        'access_token': 'fresh',
        'refresh_token': 'rotated',
      }),
    ),
    ('rejected', const FakeReply(401)),
    ('offline', const FakeReply.offline()),
  ]) {
    test(
      'concurrent 401 attachment, WS ticket and Sber status share one refresh: $label',
      () async {
        final h = _Harness(refresh: refresh, pause: true);
        final read = h.download();
        final ticket = h.ticket();
        final status = h.sber.status();
        final ok = label == 'success';
        final failures = ok
            ? null
            : Future.wait([
                expectLater(read, throwsA(isA<DioException>())),
                expectLater(status, throwsA(isA<SberConnectionError>())),
              ]);
        await h.auth.joined.future.timeout(const Duration(seconds: 3));
        h.release.complete();
        await ticket;
        if (ok) {
          final bytes = await read;
          expect(bytes, isNotEmpty);
          expect((await status).connected, isTrue);
          expect(h.connection.successes, 1);
          expect(h.cache.writes, 1);
          h.offline = true;
          h.scope.invalidate(isOfflineProvider);
          expect(await h.download(), bytes);
          expect(h.cache.writes, 1);
          expect(h.connection.successes, 1);
          expect(h.storage.refresh, 'rotated');
        } else {
          await failures;
          expect(h.cache.writes, 0);
        }
        await h.scope.pump();
        expect(h.requests('/auth/refresh').single.data, {
          'refresh_token': 'pulse-refresh',
        });
        expect(h.requests('/auth/refresh').single.followRedirects, isFalse);
        for (final path in [attachment, '/auth/ws-ticket', bank]) {
          final attempts = h.requests(path);
          expect(attempts.map((r) => r.headers['Authorization']), [
            'Bearer old',
            if (ok) 'Bearer fresh',
          ]);
          expect(attempts.every((r) => !r.followRedirects), isTrue);
        }
        expect(h.socketAttempts, 0);
        final denied = label == 'rejected';
        expect(h.auth.active, !denied);
        expect(h.storage.clears, denied ? 1 : 0);
        expect(h.events, [if (denied) AppEvent.logout]);
        if (label == 'offline') expect(h.storage.token, 'old');
      },
    );
  }

  for (final path in [bank, '/auth/ws-ticket']) {
    test('$path alone logs out once on rejected refresh', () async {
      final h = _Harness(refresh: const FakeReply(401));
      if (path == bank) {
        await expectLater(h.sber.status(), throwsA(isA<SberConnectionError>()));
      } else {
        await h.ticket();
      }
      await h.scope.pump();
      expect(h.events, [AppEvent.logout]);
      expect(h.storage.clears, 1);
      expect(h.requests(path), hasLength(1));
      expect(h.socketAttempts, 0);
    });
  }

  test('no JWT fallback or third ticket on second 401', () async {
    final h = _Harness(ticketRetryStatus: 401);
    await h.ticket();
    expect(h.requests('/auth/ws-ticket'), hasLength(2));
    expect(h.requests('/auth/refresh'), hasLength(1));
    expect(h.events, isEmpty);
    expect(h.socketAttempts, 0);
  });

  test('Sber command never replays or forwards its body to refresh', () async {
    final h = _Harness();
    h.adapter.on(
      'POST',
      '/api/v1$bank/disconnect',
      (_) => const FakeReply(401),
    );
    const status = SberConnectionStatus(
      state: 'connected',
      message: '',
      organizationName: 'test',
      accountLast4: '1234',
      revision: 'server-revision',
      organizationId: 7,
      connected: true,
      canConnect: false,
      canDisconnect: true,
    );
    await expectLater(
      h.sber.disconnect(status),
      throwsA(
        isA<SberConnectionError>().having(
          (e) => e.message,
          'hint',
          contains('не повторялась'),
        ),
      ),
    );
    expect(h.requests('$bank/disconnect'), hasLength(1));
    expect(h.requests('/auth/refresh').single.data, {
      'refresh_token': 'pulse-refresh',
    });
    expect(h.storage.token, 'fresh');
    expect(h.events, isEmpty);
  });

  for (final offline in [true, false]) {
    test(
      'QR POST remains single and explains refresh result (offline=$offline)',
      () async {
        final h = _Harness(
          refresh: offline
              ? const FakeReply.offline()
              : const FakeReply(200, {'access_token': 'fresh'}),
        );
        final qr = QrPaymentsService(h.http, canIssue: true, canReview: true);
        addTearDown(qr.close);
        h.adapter.on(
          'POST',
          '/api/v1/qr-payments/invoices',
          (_) => const FakeReply(401),
        );
        await expectLater(
          qr.issue(1),
          throwsA(
            isA<DioException>()
                .having(
                  qrFailure,
                  'hint',
                  contains(offline ? 'Нет связи' : 'Сеанс обновлён'),
                )
                .having(qrFailure, 'hint', isNot(contains('войдите'))),
          ),
        );
        expect(h.requests('/qr-payments/invoices'), hasLength(1));
        expect(h.requests('/auth/refresh'), hasLength(1));
        expect(h.events, isEmpty);
      },
    );
  }

  test('revocation while refreshing prevents a second Sber request', () async {
    final h = _Harness(pause: true);
    final pending = expectLater(
      h.sber.status(),
      throwsA(isA<SberConnectionError>()),
    );
    await h.refreshStarted.future;
    (h.scope.read(permissionStateProvider.notifier) as _Rights).revoke();
    h.release.complete();
    await pending;
    expect(h.requests(bank), hasLength(1));
  });

  test(
    'replay keeps request cancellation, progress, validator and redirect settings',
    () async {
      final h = _Harness();
      final cancel = CancelToken();
      void progress(int count, int total) {}
      bool allowed(int? status) => status == 200;
      await h.http.get<List<int>>(
        attachment,
        cancelToken: cancel,
        onReceiveProgress: progress,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: false,
          maxRedirects: 0,
          validateStatus: allowed,
        ),
      );
      final replay = h.requests(attachment).last;
      expect(replay.cancelToken, same(cancel));
      expect(replay.onReceiveProgress, same(progress));
      expect(replay.validateStatus, same(allowed));
      expect(replay.maxRedirects, 0);
      expect(replay.followRedirects, isFalse);
    },
  );

  test(
    'a cancelled attachment is never sent after the shared refresh',
    () async {
      final h = _Harness(pause: true);
      final cancel = CancelToken();
      final pending = expectLater(
        h.http.get(attachment, cancelToken: cancel),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'cancel',
            DioExceptionType.cancel,
          ),
        ),
      );
      await h.refreshStarted.future;
      cancel.cancel();
      final completed = h.auth.refreshToken(baseUrl: h.http.options.baseUrl);
      h.release.complete();
      await pending;
      expect(await completed, TokenRefreshResult.success);
      await h.scope.pump();
      expect(h.requests(attachment), hasLength(1));
      expect(h.cache.writes, 0);
    },
  );

  test('old replay cannot refresh the next user’s cache or banner', () async {
    final h = _Harness();
    h.adapter.on('GET', '/api/v1$attachment', (request) {
      if (request.headers['Authorization'] == 'Bearer old') {
        return const FakeReply(401);
      }
      h.auth.invalidateSession();
      h.storage.token = 'another';
      h.auth.activateSession();
      return const FakeReply(200, 'private attachment');
    });
    await expectLater(
      h.download(),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'cancel',
          DioExceptionType.cancel,
        ),
      ),
    );
    expect(h.requests(attachment), hasLength(2));
    expect(h.connection.successes, 0);
    expect(h.cache.writes, 0);
    expect(h.events, isEmpty);
    expect(h.storage.token, 'another');
  });

  test(
    '401 inside network retry confirms the recovered response exactly once',
    () async {
      final h = _Harness();
      h.connection.recordSuccessFast();
      var index = 0;
      h.adapter.on(
        'GET',
        '/api/v1$attachment',
        (request) => switch (++index) {
          1 => const FakeReply.offline(),
          2 => const FakeReply(401),
          _ => const FakeReply(200, 'attachment'),
        },
      );
      expect(await h.download(), isNotEmpty);
      expect(h.requests(attachment), hasLength(3));
      expect(h.requests('/auth/refresh'), hasLength(1));
      expect(h.connection.successes, 1);
      expect(h.cache.writes, 1);
    },
  );

  for (final secondDenied in [false, true]) {
    test(
      'automatic reconnect cannot fall back to rejected JWT, rotated=$secondDenied',
      () async {
        final h = _Harness(
          refresh: secondDenied
              ? const FakeReply(200, {'access_token': 'fresh'})
              : const FakeReply.offline(),
        );
        final disconnectedAgain = h.ws.connectionState
            .where((connected) => !connected)
            .skip(1)
            .first;
        var attempts = 0;
        h.adapter.on('POST', '/api/v1/auth/ws-ticket', (request) {
          if (++attempts <= (secondDenied ? 2 : 1)) return const FakeReply(401);
          return const FakeReply(503);
        });
        await h.ticket();
        await disconnectedAgain.timeout(const Duration(seconds: 5));
        expect(h.socketAttempts, 0);
        expect(h.auth.active, isTrue);
        expect(h.storage.token, secondDenied ? 'fresh' : 'old');
        expect(h.events, isEmpty);
        expect(h.requests('/auth/refresh'), hasLength(1));
        expect(h.requests('/auth/ws-ticket'), hasLength(secondDenied ? 3 : 2));
      },
    );
  }

  test(
    'closing Sber while refresh is rejected still ends this session',
    () async {
      final h = _Harness(pause: true, refresh: const FakeReply(401));
      final request = expectLater(
        h.sber.status(),
        throwsA(isA<SberConnectionError>()),
      );
      await h.refreshStarted.future;
      h.scope.invalidate(sberConnectionProvider);
      await h.scope.pump();
      h.release.complete();
      await request;
      await h.scope.pump();
      expect(h.storage.clears, 1);
      expect(h.events, [AppEvent.logout]);
      expect(h.requests(bank), hasLength(1));
    },
  );

  for (final (detail, expected) in <(Object, AppEvent?)>[
    ('user_inactive', AppEvent.logout),
    ('organization_inactive', AppEvent.logout),
    ('permission_denied:incident.read', AppEvent.permissionsStale),
    ({'code': 'permission_denied'}, AppEvent.permissionsStale),
    ('other', null),
  ]) {
    test('attachment 403 after one refresh handles $detail once', () async {
      final h = _Harness();
      h.adapter.on(
        'GET',
        '/api/v1$attachment',
        (o) => o.headers['Authorization'] == 'Bearer old'
            ? const FakeReply(401)
            : FakeReply(403, {'detail': detail}),
      );
      await expectLater(
        h.download(),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'response',
            403,
          ),
        ),
      );
      await h.scope.pump();
      expect(h.events, [?expected]);
      expect(h.storage.clears, expected == AppEvent.logout ? 1 : 0);
      expect(h.requests(attachment), hasLength(2));
      expect(h.requests('/auth/refresh'), hasLength(1));
      expect(h.cache.writes, 0);
    });
  }
}
