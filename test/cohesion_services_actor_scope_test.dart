import 'dart:async';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/legal_decision_version.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_cache_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'offline/fake_adapter.dart';

class _Storage extends Fake implements SecureStorageService {
  String token = 'old';
  @override
  Future<String?> getAccessToken() async => token;
  @override
  Future<String?> getRefreshToken() async => 'refresh';
  @override
  Future<void> saveAccessToken(String token) async => this.token = token;
  @override
  Future<String?> readSecret(String key) async => null;
}

class _Device extends Fake implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => 'local';
}

enum _Stage { cold, loading, loaded }

const _decision = '/legal-cases/account/12/decision-file';
const _comment = '/incidents/7/comments';
const _record = '/accounts/12';
const _card = {
  'organization_id': 7,
  'account_id': 12,
  'cycle_number': 2,
  'has_decision_file': true,
  'decision_file_uploaded_at': '2026-03-11T08:00:00Z',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final stage in _Stage.values) {
    for (final path in [_decision, _comment, _record, '/tariffs/12']) {
      test('real Dio and outbox actor ${stage.name} profile: $path', () async {
        SharedPreferences.setMockInitialValues({});
        await TenantService.setOrganization(7);
        addTearDown(TenantService.clear);
        addTearDown(UserCacheService.clear);
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        final manager = ServerManagerNotifier(
          read: (_) async => null,
          write: (_, _) async {},
          onServerSwitch: () async {},
        );
        addTearDown(manager.dispose);
        final storage = _Storage();
        final adapter = FakeAdapter();
        final refresh = fakeDio(adapter);
        addTearDown(refresh.close);
        final app = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            serverManagerProvider.overrideWithValue(manager),
            secureStorageServiceProvider.overrideWithValue(storage),
            deviceIdServiceProvider.overrideWithValue(_Device()),
            tokenRefreshCoordinatorProvider.overrideWithValue(
              TokenRefreshCoordinator(storage, refreshDio: refresh),
            ),
            noNetworkInterfaceProvider.overrideWithValue(false),
            serverReachabilityProvider.overrideWith(
              () => ServerReachabilityNotifier(() async => true),
            ),
            permissionStateProvider.overrideWithBuild(
              (_, _) => const PermissionSnapshot(
                isLoaded: true,
                permissions: {
                  PermissionKey.legalCaseRead: true,
                  PermissionKey.accountUpdate: true,
                  PermissionKey.accountCreate: true,
                  PermissionKey.incidentRead: true,
                  PermissionKey.incidentCommentRead: true,
                },
              ),
            ),
          ],
        );
        addTearDown(app.dispose);
        await app.read(offlineIdentityProvider.notifier).activate(3);
        app.read(serverReachabilityProvider.notifier).recordSuccessFast();
        final store = app.read(offlineCacheStoreProvider);
        await store.ensureOwner(3);
        await store.absorbLegalCase(12, _card);
        final dio = app.read(dioProvider)..httpClientAdapter = adapter;
        addTearDown(dio.close);
        final started = Completer<void>();
        final release = Completer<void>();
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) async {
              if (request.path == '/users/me') {
                if (!started.isCompleted) started.complete();
                if (stage == _Stage.loading) await release.future;
              }
              handler.next(request);
            },
          ),
        );
        adapter.on(
          'GET',
          '/api/v1/users/me',
          (_) => const FakeReply(200, {
            'id': 3,
            'organization_id': 7,
            'username': 'local',
            'email': 'local@example.invalid',
            'role': 'USER',
            'created_at': '2026-01-01',
            'can_edit_offline': false,
          }),
        );
        adapter.on('GET', '/api/v1/users/', (_) => const FakeReply(200, []));
        adapter.on(
          'POST',
          '/api/v1/auth/refresh',
          (_) => const FakeReply(200, {'access_token': 'fresh'}),
        );
        final method = path == _decision
            ? 'GET'
            : path == _comment
            ? 'POST'
            : 'PUT';
        adapter.on(
          method,
          '/api/v1$path',
          (r) => r.headers['Authorization'] == 'Bearer old'
              ? const FakeReply(401)
              : const FakeReply(200, {'id': 12}),
        );
        if (stage == _Stage.cold) {
          expect(app.exists(currentUserProvider), isFalse);
        } else if (stage == _Stage.loading) {
          unawaited(app.read(currentUserProvider.future));
          await started.future.timeout(const Duration(seconds: 3));
          expect(app.read(outboxActorScopeProvider).userId, 0);
        } else {
          expect((await app.read(currentUserProvider.future)).id, 3);
          expect(app.read(outboxActorScopeProvider).userId, 3);
        }
        try {
          final response = path == _decision
              ? await dio.get<List<int>>(
                  path,
                  options: Options(
                    responseType: ResponseType.bytes,
                    extra: {
                      LegalDecisionVersion.extra:
                          LegalDecisionVersion.fromRecord(_card)!,
                    },
                  ),
                )
              : await dio.request<dynamic>(
                  path,
                  data: {'text': 'local'},
                  options: Options(method: method),
                );
          expect(response.statusCode, 200);
          if (stage == _Stage.cold) {
            expect(app.exists(currentUserProvider), isFalse);
            expect(started.isCompleted, isFalse);
          }
          final sent = adapter.requests.where((r) => r.path == path).toList();
          expect(sent, hasLength(2));
          expect(
            adapter.calls.where((c) => c == 'POST /api/v1/auth/refresh'),
            hasLength(1),
          );
          if (path != _decision && stage == _Stage.loaded) {
            final key = sent.first.headers['Idempotency-Key'];
            expect(key, isNotEmpty);
            expect(sent.last.headers['Idempotency-Key'], key);
            expect(
              await app
                  .read(offlineOutboxRepositoryProvider)
                  .getUnsyncedForOrganization(7, userId: 3),
              isEmpty,
            );
          }
        } finally {
          release.complete();
          await app.read(currentUserProvider.future);
          await app.pump();
        }
        expect(app.read(outboxActorScopeProvider).organizationId, 7);
        expect(app.read(outboxActorScopeProvider).userId, 3);
        expect(
          adapter.calls.where((call) => call == 'GET /api/v1/users/me'),
          hasLength(1),
        );
      });
    }
  }
}
