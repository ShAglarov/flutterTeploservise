import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/offline_auth_vault_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

class _Permissions extends PermissionService {
  _Permissions() : super(Dio());

  PermissionSnapshot? next;
  int saved = 0;

  @override
  Future<PermissionSnapshot?> loadCachedPermissions() async => null;

  @override
  Future<PermissionSnapshot?> loadFromServer() async => next;

  @override
  Future<void> saveToCache(PermissionSnapshot snapshot) async => saved++;

  @override
  Future<void> clearCache() async {}
}

ProviderContainer _container(_Permissions service) {
  final scope = ProviderContainer(
    overrides: [
      permissionServiceProvider.overrideWithValue(service),
      offlineAuthVaultProvider.overrideWithValue(
        OfflineAuthVaultService(
          read: (_) async => null,
          write: (_, _) async {},
          delete: (_) async {},
        ),
      ),
    ],
  );
  addTearDown(scope.dispose);
  return scope;
}

void main() {
  const grant = PermissionSnapshot(
    isLoaded: true,
    version: 3,
    permissions: {'finance.read': true, 'purchase.create': false},
  );

  test(
    'Refreshing identical permissions preserves journal filters and incident dialog identity',
    () async {
      final service = _Permissions();
      final scope = _container(service);
      final state = scope.read(permissionStateProvider.notifier);
      await state.restoreSnapshot(grant);
      final updates = <PermissionSnapshot>[];
      scope.listen(permissionStateProvider, (_, next) => updates.add(next));
      service.next = grant.copyWith(
        permissions: {'purchase.create': false, 'finance.read': true},
      );
      await state.loadFromServer();
      await state.loadFromServer();
      expect(scope.read(permissionStateProvider), same(grant));
      expect(updates, isEmpty);
      expect(service.saved, 3);
    },
  );

  test(
    'Version, admin, load state, grant values and removed keys all invalidate access',
    () async {
      final service = _Permissions();
      final scope = _container(service);
      final state = scope.read(permissionStateProvider.notifier);
      await state.restoreSnapshot(grant);
      for (final change in [
        grant.copyWith(version: 4),
        grant.copyWith(isAdmin: true),
        grant.copyWith(isLoaded: false),
        grant.copyWith(
          permissions: {'finance.read': false, 'purchase.create': false},
        ),
        grant.copyWith(permissions: {'finance.read': true}),
      ]) {
        service.next = change;
        await state.loadFromServer();
        expect(scope.read(permissionStateProvider), same(change));
        await state.restoreSnapshot(grant);
      }
      state.applyDelta({'purchase.create': true}, null, 4);
      expect(
        scope.read(permissionStateProvider).hasPermission('purchase.create'),
        isTrue,
      );
      await state.clear();
      expect(scope.read(permissionStateProvider).isLoaded, isFalse);
    },
  );
}
