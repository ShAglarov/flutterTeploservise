import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/boiler_house_models.dart';
import 'package:teploservice_flutter/models/heating_network_models.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_directory.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/boiler_house_service.dart';
import 'package:teploservice_flutter/services/heating_network_service.dart';
import 'package:teploservice_flutter/services/incident_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

class _Db extends Fake implements AppDatabase {}

// Use the real openingMap barrier. A blocked Drift worker produces no events.
class _Repository extends SyncRepository {
  _Repository() : super(_Db(), isRsoOnly: false);

  final installed = <String>{};
  final calls = <String, int>{};
  final pending = <String, Completer<void>>{};

  Future<void> read(String name) async {
    calls.update(name, (n) => n + 1, ifAbsent: () => 1);
    await pending.remove(name)?.future;
    if (name != 'sql') installed.add(name);
  }

  @override
  Future<void> deduplicateSavedLocations() => read('sql');

  @override
  bool hasInstalledSnapshot(String scope) => installed.contains(scope);

  @override
  Stream<LocationDirectory?> watchMapDirectory() => const Stream.empty();
  @override
  Stream<List<SavedLocationResponse>> watchAllLocations({
    bool forMap = false,
  }) => const Stream.empty();
  @override
  Stream<List<BoilerHouseResponse>> watchAllBoilerHouses() =>
      const Stream.empty();
  @override
  Stream<List<IncidentResponse>> watchAllIncidents({bool includeComments = true}) => const Stream.empty();
  @override
  Stream<List<NetworkNodeModel>> watchActiveNetworkNodes() =>
      const Stream.empty();
  @override
  Stream<List<PipeSegmentModel>> watchActivePipeSegments() =>
      const Stream.empty();
}

class _Services extends Fake
    implements
        BoilerHouseService,
        HeatingNetworkService,
        IncidentService,
        LocationService {
  _Services(this.repo);
  final _Repository repo;

  @override
  Future<List<BoilerHouseResponse>> getAllBoilerHouses({
    bool forceRefresh = false,
  }) async {
    await repo.read('boiler_house');
    return [];
  }

  @override
  Future<void> refreshMapLocations({bool forceRefresh = false}) =>
      repo.read('saved_location');
  @override
  Future<List<IncidentResponse>> getAllIncidents() async {
    await repo.read('incident');
    return [];
  }

  @override
  Future<({List<NetworkNodeModel> nodes, List<PipeSegmentModel> segments})>
  fetchFullNetwork({int? boilerHouseId, bool forceRefresh = false}) async {
    await repo.read('heating_network');
    return (nodes: <NetworkNodeModel>[], segments: <PipeSegmentModel>[]);
  }
}

ProviderContainer _start(_Repository repo, {bool Function()? offline}) {
  final services = _Services(repo);
  final scope = ProviderContainer(
    overrides: [
      offlineIdentityProvider.overrideWithBuild(
        (_, _) => (org: 16, user: 7, suffix: '_u7', folder: '16_7'),
      ),
      isOfflineProvider.overrideWith((_) => offline?.call() ?? false),
      permissionStateProvider.overrideWithBuild(
        (_, _) => const PermissionSnapshot(
          isLoaded: true,
          permissions: {
            PermissionKey.boilerHouseRead: true,
            PermissionKey.savedLocationRead: true,
            PermissionKey.incidentRead: true,
            PermissionKey.heatingNetworkRead: true,
          },
        ),
      ),
      syncRepositoryProvider.overrideWithValue(repo),
      boilerHouseServiceProvider.overrideWithValue(services),
      locationServiceProvider.overrideWithValue(services),
      incidentServiceProvider.overrideWithValue(services),
      heatingNetworkServiceProvider.overrideWithValue(services),
    ],
  );
  addTearDown(scope.dispose);
  scope.listen(mapDataProvider, (_, _) {});
  return scope;
}

void main() {
  testWidgets(
    'Завис первый SQL — снимаем индикатор, освобождаем синхронизацию и повторяем подготовку',
    (t) async {
      final repo = _Repository();
      final stale = repo.pending['sql'] = Completer<void>();
      final scope = _start(repo);
      final opening = repo.openingMap!;
      expect(scope.read(mapDataProvider).isLoading, isTrue);
      await t.pump(const Duration(seconds: 8));
      expect(scope.read(mapDataProvider).isLoading, isFalse);
      expect(scope.read(mapDataProvider).error, contains('устройстве'));
      expect(scope.read(mapDataProvider).localStoreUnavailable, isTrue);
      expect(repo.openingMap, isNull);
      await opening;
      expect(repo.calls, {'sql': 1});
      await t.pump(const Duration(seconds: 5));
      expect(repo.calls['sql'], 2);
      expect(repo.installed, hasLength(4));
      expect(scope.read(mapDataProvider).error, isNull);
      expect(scope.read(mapDataProvider).localStoreUnavailable, isFalse);
      stale.complete();
      await t.pump();
      expect(repo.calls['saved_location'], 1);
    },
  );

  testWidgets('Ошибка SQL не выдаётся за сбой API и не запускает запросы', (
    t,
  ) async {
    final repo = _Repository();
    final failure = repo.pending['sql'] = Completer<void>();
    final scope = _start(repo);
    failure.completeError(StateError('Ошибка локального файла'));
    await t.pump();
    expect(scope.read(mapDataProvider).isLoading, isFalse);
    expect(scope.read(mapDataProvider).localStoreUnavailable, isTrue);
    expect(repo.openingMap, isNull);
    expect(repo.calls, {'sql': 1});
    await t.pump(const Duration(seconds: 5));
    expect(scope.read(mapDataProvider).localStoreUnavailable, isFalse);
    expect(repo.calls['saved_location'], 1);
  });

  for (final section in [
    'boiler_house',
    'saved_location',
    'incident',
    'heating_network',
  ]) {
    testWidgets('При зависании $section повторяются только пропуски', (
      t,
    ) async {
      final repo = _Repository();
      final stale = repo.pending[section] = Completer<void>();
      final scope = _start(repo);
      await t.pump();
      expect(repo.installed, hasLength(3));
      await t.pump(const Duration(seconds: 12));
      expect(scope.read(mapDataProvider).isLoading, isFalse);
      expect(scope.read(mapDataProvider).error, contains('Повторите'));
      expect(repo.openingMap, isNull);
      await t.pump(const Duration(seconds: 5));
      expect(repo.installed, hasLength(4));
      for (final entry in repo.calls.entries) {
        expect(entry.value, entry.key == section ? 2 : 1);
      }
      stale.completeError(StateError('Ошибка устаревшего чтения'));
      await t.pump();
      expect(scope.read(mapDataProvider).error, isNull);
    });
  }

  testWidgets('502 не блокирует интерфейс и не прерывает другие загрузки', (
    t,
  ) async {
    final repo = _Repository();
    final failure = repo.pending['saved_location'] = Completer<void>();
    final other = repo.pending['incident'] = Completer<void>();
    final scope = _start(repo);
    await t.pump();
    final options = RequestOptions(path: '/locations/');
    failure.completeError(
      DioException.badResponse(
        statusCode: 502,
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 502),
      ),
    );
    await t.pump();
    expect(scope.read(mapDataProvider).isLoading, isFalse);
    expect(scope.read(mapDataProvider).error, contains('Повторите'));
    expect(scope.read(mapDataProvider).localStoreUnavailable, isFalse);
    expect(scope.read(mapDataProvider).error, isNot(contains('DioException')));
    expect(repo.openingMap, isNotNull);
    other.complete();
    await t.pump();
    expect(repo.openingMap, isNull);
    expect(repo.installed, contains('incident'));
    await t.pump(const Duration(seconds: 5));
    expect(repo.calls['saved_location'], 2);
    expect(repo.calls['incident'], 1);
    expect(scope.read(mapDataProvider).error, isNull);
  });

  testWidgets(
    'Ручной повтор не оставляет таймеров предыдущего открытия карты',
    (t) async {
      final repo = _Repository();
      final stale = repo.pending['sql'] = Completer<void>();
      final scope = _start(repo);
      await t.pump(const Duration(seconds: 8));
      expect(scope.read(mapDataProvider).error, isNotNull);
      scope.invalidate(mapDataProvider);
      scope.read(mapDataProvider);
      await t.pump();
      stale.completeError(StateError('Старая подготовка'));
      await t.pump(const Duration(seconds: 30));
      expect(repo.calls['sql'], 2);
      expect(repo.calls['saved_location'], 1);
      expect(scope.read(mapDataProvider).error, isNull);
    },
  );

  testWidgets(
    'Смена пользователя освобождает барьер и запрещает поздние запросы',
    (t) async {
      final repo = _Repository();
      final stale = repo.pending['sql'] = Completer<void>();
      final scope = _start(repo);
      final opening = repo.openingMap!;
      scope.read(offlineIdentityProvider.notifier).clear();
      scope.read(mapDataProvider);
      await t.pump();
      expect(repo.openingMap, isNull);
      await opening;
      stale.complete();
      await t.pump(const Duration(seconds: 30));
      expect(repo.calls, {'sql': 1});
    },
  );

  testWidgets('Недоступная локальная база в офлайн-режиме не блокирует экран', (
    t,
  ) async {
    final repo = _Repository();
    final scope = _start(repo, offline: () => true);
    await t.pump(const Duration(seconds: 8));
    expect(scope.read(mapDataProvider).isLoading, isFalse);
    expect(scope.read(mapDataProvider).error, contains('устройстве'));
    expect(repo.calls, isEmpty);
  });

  testWidgets(
    'Сеть появилась после входа — пропущенная загрузка запускается один раз',
    (t) async {
      final repo = _Repository();
      var offline = true;
      final scope = _start(repo, offline: () => offline);
      await t.pump();
      expect(repo.calls, isEmpty);
      for (final next in [false, true, false]) {
        offline = next;
        scope.invalidate(isOfflineProvider);
        await t.pump(Duration.zero);
      }
      await t.pump(const Duration(seconds: 8));
      expect(scope.read(mapDataProvider).error, isNull);
      expect(repo.calls['saved_location'], 1);
      expect(repo.calls['incident'], 1);
    },
  );
}
