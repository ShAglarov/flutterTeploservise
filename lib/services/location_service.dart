import 'dart:async';
import 'package:latlong2/latlong.dart';
import 'package:uuid/uuid.dart';
import '../utils/heating_network_geometry.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/offline_identity.dart';
import '../models/location_models.dart';
import '../models/location_directory.dart';
import '../models/permission_key.dart';
import '../models/incident_models.dart';
import '../repositories/sync_repository.dart';
import '../providers/connectivity_provider.dart';
import '../providers/offline_edit_permission.dart';
import 'background_process_gate.dart';
import 'house_write_access.dart';
import 'base_api_service.dart';
import 'offline_cache_service.dart';
import 'realtime_event_bus.dart';
import 'request_priority.dart';
import 'permission_service.dart';
import 'user_cache_service.dart';
import 'offline_cache_interceptor.dart';
import 'snapshot_pagination.dart';
import 'offline_media_cache.dart';
import 'tenant_service.dart';
import '../utils/api_json.dart';
import '../utils/app_logger.dart';
import '../utils/offline_write.dart';

// Подписана только карта открытой котельной. Ноль домов — пустой список,
// а null означает, что подтверждённой страницы нет и остаются точки Drift.
final boilerMarkerPageProvider = NotifierProvider.autoDispose
    .family<BoilerMarkerPage, List<SavedLocationResponse>?, int>(BoilerMarkerPage.new);

class BoilerMarkerPage extends Notifier<List<SavedLocationResponse>?> {
  BoilerMarkerPage(int id);

  @override
  List<SavedLocationResponse>? build() {
    ref.watch(syncRepositoryProvider);
    ref.watch(tenantSessionProvider);
    ref.watch(isOfflineProvider);
    ref.watch(permissionStateProvider.select((p) => p.hasPermission(PermissionKey.savedLocationRead) &&
        p.hasPermission(PermissionKey.boilerHouseRead)));
    return null;
  }

  void Function(List<SavedLocationResponse>) _begin() {
    final owner = ref;
    return (rows) {
      if (owner.mounted) state = List.unmodifiable(rows);
    };
  }
}

// Для маленькой котельной сервер может вернуть весь список раньше сводки
// большого справочника. Это уточнение только для карты, не снимок для Drift.
final boilerPageCountsProvider = NotifierProvider.autoDispose<BoilerPageCounts, Map<int, int>>(
  BoilerPageCounts.new,
);

class BoilerPageCounts extends Notifier<Map<int, int>> {
  final _requests = <int, Object>{};

  @override
  Map<int, int> build() {
    ref.watch(syncRepositoryProvider);
    ref.watch(permissionStateProvider.select((p) => p.hasPermission(PermissionKey.savedLocationRead)));
    ref.watch(isOfflineProvider);
    _requests.clear();
    return const {};
  }

  void _reset() {
    ref.invalidate(boilerMarkerPageProvider);
    ref.invalidateSelf();
  }

  // Сводка, запрошенная после страницы, заменяет её уточнения. Более
  // свежую страницу, полученную во время запроса сводки, не сбрасываем.
  void Function() _beginSummary() {
    final owner = ref;
    final previous = state;
    return () {
      if (owner.mounted && previous.isNotEmpty && identical(previous, state)) state = const {};
    };
  }

  void Function(List<SavedLocationResponse>) _begin(int id) {
    final owner = ref;
    final request = _requests[id] = Object();
    final selected = boilerMarkerPageProvider(id);
    final show = ref.exists(selected) ? ref.read(selected.notifier)._begin() : null;
    return (rows) {
      if (!owner.mounted || _requests[id] != request) return;
      _requests.remove(id);
      show?.call(rows);
      if (state[id] != rows.length) state = {...state, id: rows.length};
    };
  }
}

final locationServiceProvider = Provider<LocationService>((ref) {
  final dio = ref.watch(dioProvider);
  final syncRepository = ref.watch(syncRepositoryProvider);
  bool online() => ref.mounted &&
      ref.read(backgroundProcessGateProvider).isBackgroundWorkAllowed &&
      !ref.read(isOfflineProvider);
  final service = LocationService(
    dio,
    syncRepository,
    priority: ref.watch(requestPriorityProvider),
    hasRso: ref.watch(currentOrganizationFunctionProvider).hasRso,
    online: online,
    permitted: (key) => ref.mounted && ref.read(permissionStateProvider).allowsAction(key),
    // Loading a map must not trigger a new /users/me request. Before the
    // profile listener starts, use the same local profile as offline login.
    locationCache: () async {
      if (!online()) return null;
      final allowed = ref.exists(canReadOfflineProvider)
          ? ref.read(canReadOfflineProvider)
          : UserCacheService.canUseOfflineRead(cachedOfflineUser(ref.read(offlineIdentityProvider)));
      if (!allowed) return null;
      await ref.read(permissionStateProvider.notifier).restoreCached();
      if (!online()) return null;
      return ref.read(offlineCacheServiceProvider);
    },
  );
  service._pageCounts = () => ref.mounted && ref.exists(boilerPageCountsProvider)
      ? ref.read(boilerPageCountsProvider.notifier)
      : null;
  // Счётчики и страница домов читаются с сервера. Оба запроса могут
  // начаться после сброса HTTP-кэша, до завершения остальных записей в Drift.
  final events = ref.watch(realtimeEventBusProvider).remoteEvents.listen((event) {
    // Запоздалый ответ страницы до этого события уже не может менять карту.
    if (event.matchesEntity('saved_location') || event.matchesEntity('boiler_house')) {
      ref.invalidate(boilerPageCountsProvider);
      ref.invalidate(boilerMarkerPageProvider);
    }
    // Bulk reloads already installed the directory together with the map.
    if (event.entityType != 'saved_location') return;
    if (!event.isBulkReload || (event.changes?['point_reload'] == true &&
        (event.affectedIds?.length ?? 0) <= 12)) {
      service._scheduleCounts();
    }
  });
  ref.onDispose(() {
    events.cancel();
    service._cancelCounts();
  });
  return service;
});

typedef _HouseVersion = ({int count, int ids, String revision});
typedef _MapSnapshot = ({
  LocationDirectory? directory,
  List<SavedLocationResponse>? rows,
  _HouseVersion? version,
  OfflineCacheService? cache,
});

class LocationService {
  final Dio _dio;
  final SyncRepository _syncRepository;
  final RequestPriority? _priority;
  final bool _hasRso;
  final SnapshotLoader<List<SavedLocationResponse>> _allLocationsFlight;
  final SnapshotLoader<_MapSnapshot> _mapFlight;
  final Future<OfflineCacheService?> Function()? _locationCache;
  final bool Function()? _online;
  final bool Function(String)? _permitted;
  BoilerPageCounts? Function()? _pageCounts;
  Timer? _countTimer;
  int _countGeneration = 0;

  LocationService(
    this._dio,
    this._syncRepository, {
    bool? hasRso,
    RequestPriority? priority,
    Future<OfflineCacheService?> Function()? locationCache,
    bool Function()? online,
    bool Function(String)? permitted,
    Duration singleFlightTtl = const Duration(seconds: 3),
    DateTime Function()? clock,
  }) : _hasRso = hasRso ?? TenantService.currentOrganizationFunction.hasRso,
       _priority = priority,
       _locationCache = locationCache,
       _online = online,
       _permitted = permitted,
       _mapFlight = SnapshotLoader(
          _syncRepository,
          'saved_location',
          ttl: singleFlightTtl,
          clock: clock,
        ),
       _allLocationsFlight = SnapshotLoader<List<SavedLocationResponse>>(
          _syncRepository,
          'saved_location',
          ttl: singleFlightTtl,
          clock: clock,
        );

  void invalidateAllLocationsCache() {
    _pageCounts?.call()?._reset();
    _mapFlight.invalidate();
    _allLocationsFlight.invalidate();
  }

  void _cancelCounts() {
    _countGeneration++;
    _countTimer?.cancel();
  }

  /// A point event changes one row, but not the per-boiler totals.
  /// Coalesce WS bursts and the local edit echoed by the server.
  void _scheduleCounts({bool retry = true}) {
    if (_online?.call() != true) return;
    _cancelCounts();
    final generation = _countGeneration;
    bool current() => generation == _countGeneration && _online?.call() == true &&
        (_permitted?.call(PermissionKey.savedLocationRead) ?? true);
    _countTimer = Timer(const Duration(milliseconds: 350), () async {
      try {
        if (!current() || await _syncRepository.watchMapDirectory().first == null || !current()) return;
        final version = _syncRepository.snapshotVersion('saved_location');
        final finishSummary = _pageCounts?.call()?._beginSummary();
        final directory = (await _directoryState(requireServer: true)).directory;
        if (!current()) return;
        if (directory == null) {
          // A now-small organisation must also have its ungeocoded houses.
          await refreshMapLocations(forceRefresh: true);
          return;
        }
        final applied = await _syncRepository.applySnapshotIfCurrent('saved_location', version, () async {
          if (current()) await _syncRepository.saveMapDirectory(directory);
        });
        if (applied && current()) finishSummary?.call();
        // Локальное применение того же события может сменить версию уже
        // во время GET. При новом событии его таймер сам запросит свежий итог.
        if (!applied && retry && current()) _scheduleCounts(retry: false);
      } catch (error) {
        if (current()) debugPrint('[LocationService] Directory counts deferred: $error');
      }
    });
  }

  // MARK: - Saved Location Methods

  // Drift can contain just the geocoded points of a large directory. During
  // a connectivity probe that subset must not become the last page of an
  // online search. Confirmed offline reads keep their ordinary local path.
  Options? _directoryOptions({bool requireServer = false}) {
    if (!requireServer && _online?.call() != true) return null;
    // A Cache-Control header forces RealtimeAdapter to fall back to HTTP.
    // Keep individual houses, pages and searches on the active socket.
    return Options(extra: const {offlineNoStoreExtraKey: true});
  }

  Future<int> countSavedLocations({
    bool useCache = true,
    HouseBuildingKind? houseKind,
    String? query,
  }) async {
    final session = TenantService.sessionGeneration;
    final response = await _dio.get('/locations/count', queryParameters: {
      'use_cache': useCache,
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      'gis_house_kind': ?houseKind?.filterCode,
    }, options: _directoryOptions());
    if (session != TenantService.sessionGeneration) {
      throw StateError('Session changed during house count');
    }
    return parseApiCount(response.data);
  }

  /// Scope this to the picker, not to the current address or page. The
  /// available choices must not disappear as the operator types a query.
  Future<Map<HouseBuildingKind, int>> houseKindCounts({
    int? boilerHouseId,
    bool assignedOnly = false,
    bool unassignedOnly = false,
  }) async {
    final session = TenantService.sessionGeneration;
    try {
      final response = await _dio.get('/locations/count', queryParameters: {
        'with_house_kind_counts': true,
        'boiler_house_id': ?boilerHouseId,
        if (unassignedOnly) 'unassigned_only': true else if (assignedOnly) 'assigned_only': true,
        'off_balance': unassignedOnly && _hasRso ? 'all' : 'exclude',
      }, options: Options(
        // Offline reads must reflect current Drift rows, including local edits.
        extra: {deferSnapshotSaveKey: true, if (_online?.call() == true) offlineNoStoreExtraKey: true},
        headers: const {'Cache-Control': 'no-store, no-cache'},
      ));
      if (session != TenantService.sessionGeneration) {
        throw StateError('Session changed during house type lookup');
      }
      final data = response.data;
      final counts = data is Map ? data['house_kind_counts'] : null;
      if (counts is! Map) return const {};
      return {
        for (final kind in HouseBuildingKind.values)
          if (counts[kind.filterCode] case int n when n > 0) kind: n,
      };
    } on DioException catch (error) {
      // Older versions do not support counts by house type.
      if (const {404, 422}.contains(error.response?.statusCode)) return const {};
      rethrow;
    }
  }

  Future<LocationDirectory?> directoryCounts({
    String? query,
    HouseBuildingKind? houseKind,
    CancelToken? cancelToken,
  }) async => (await _directoryState(
    query: query, houseKind: houseKind, cancelToken: cancelToken,
  )).directory;

  Future<({LocationDirectory? directory, int? expectedRows, _HouseVersion? version})> _directoryState({
    String? query,
    HouseBuildingKind? houseKind,
    bool requireServer = false,
    bool withVersion = false,
    bool totals = true,
    CancelToken? cancelToken,
  }) async {
    final session = TenantService.sessionGeneration;
    const none = (directory: null, expectedRows: null, version: null);
    try {
      final response = await readSnapshotPage(
        _dio,
        '/locations/count',
        timeout: requireServer ? housePageTimeout : null,
        cancelToken: cancelToken,
        queryParameters: {
          'off_balance': 'all',
          if (totals) 'with_boiler_counts': true,
          if (withVersion) ...{'with_revision': true, 'with_delta': true},
          if (query != null && query.isNotEmpty) 'q': query,
          'gis_house_kind': ?houseKind?.filterCode,
        },
        options: requireServer ? Options(
          extra: const {offlineNoStoreExtraKey: true},
          headers: const {'Cache-Control': 'no-store, no-cache'},
        ) : _directoryOptions(),
      );
      if (session != TenantService.sessionGeneration) {
        throw StateError('Session changed during location count');
      }
      if (requireServer && response.extra[offlineCacheExtraKey] == true) {
        throw StateError('Offline counts are not an authoritative snapshot');
      }
      final data = response.data;
      if (data is int) return (directory: null, expectedRows: parseApiCount(data), version: null);
      if (data is! Map) return none;
      // The threshold applies to the whole directory, never to the number
      // of matches. A search can return a single house or no houses at all.
      if (totals && data['supports_map_only'] == true &&
          (query != null || houseKind != null || parseApiCount(data) > LocationDirectory.pageThreshold)) {
        // map_only returns only geocoded houses, not the entire directory.
        return (directory: LocationDirectory.fromApi(data), expectedRows: null, version: null);
      }
      if (withVersion && data['supports_delta'] == true) {
        final count = parseApiCount(data);
        final revision = data['revision'];
        final ids = data['ids'];
        if (count > LocationDirectory.pageThreshold || revision is! String || revision.isEmpty ||
            ids is! int || ids < 0) {
          throw const SnapshotSuperseded('saved_location');
        }
        return (directory: null, expectedRows: count, version: (count: count, ids: ids, revision: revision));
      }
      return (directory: null, expectedRows: data.containsKey('count') ? parseApiCount(data) : null, version: null);
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 409 && withVersion) throw const SnapshotSuperseded('saved_location');
      if (status == 422 && withVersion && totals) {
        return _directoryState(requireServer: requireServer, cancelToken: cancelToken);
      }
      if (status == 404 || status == 422) return none;
      rethrow;
    }
  }

  Future<bool> _applyDelta(OfflineCacheService? cache) async {
    try {
      return await cache?.tryRefreshLocationDelta() == true;
    } on DioException catch (error) {
      // A server rollback can leave a newer checkpoint on the device.
      // These routes may be absent on the old server. Permission errors
      // and temporary failures must still reach the sync coordinator.
      if (const {404, 410, 422}.contains(error.response?.statusCode)) return false;
      rethrow;
    }
  }

  /// Startup, reconnect and bulk WS recovery share one version-guarded
  /// request. An installed delta includes both map rows and boiler totals.
  Future<void> refreshMapLocations({bool forceRefresh = false}) async {
    _cancelCounts();
    if (forceRefresh) _pageCounts?.call()?._reset();
    await _mapFlight.run(
      forceRefresh: forceRefresh,
      fetch: (checkCurrent) async {
        final cache = await _locationCache?.call();
        checkCurrent();
        if (await _applyDelta(cache)) {
          return (directory: null, rows: null, version: null, cache: null);
        }
        checkCurrent();
        final (:directory, :expectedRows, :version) =
            await _directoryState(requireServer: true, withVersion: cache != null);
        checkCurrent();
        final rows = await readServerSnapshot(
          _dio,
          '/locations/',
          checkCurrent: checkCurrent,
          pageTimeout: housePageTimeout,
          decode: SavedLocationResponse.fromJson,
          query: {
            'off_balance': 'all', 'compact': true,
            if (directory != null) 'map_only': true,
            if (directory == null && forceRefresh) 'force_refresh': true,
          },
        );
        // A fresh login may not have a cached profile or a delta cursor
        // yet. Never reconcile a partial response as a complete directory.
        if (expectedRows != null && rows.length != expectedRows) {
          throw const SnapshotSuperseded('saved_location');
        }
        if (version != null) {
          checkCurrent();
          if (rows.fold<int>(0, (n, h) => n + h.id) != version.ids ||
              (await _directoryState(requireServer: true, withVersion: true, totals: false)).version != version) {
            throw const SnapshotSuperseded('saved_location');
          }
        }
        return (directory: directory, rows: rows, version: version, cache: cache);
      },
      install: (snapshot) async {
        final rows = snapshot.rows;
        if (rows == null) return;
        await _syncRepository.saveMapDirectory(snapshot.directory);
        await _syncRepository.upsertSavedLocations(rows);
        await _syncRepository.reconcileSavedLocations(
          rows.map((row) => row.id).toList(),
          mapOnly: snapshot.directory != null,
        );
        if (snapshot.version case final version?) {
          await snapshot.cache!.recordSmallLocationSnapshot(
            revision: version.revision, count: version.count, ids: version.ids,
          );
        }
      },
    );
  }

  Future<List<SavedLocationResponse>> getAllSavedLocations({bool forceRefresh = false}) {
    return _allLocationsFlight.run(
      fetch: (checkCurrent) => readServerSnapshot(
        _dio,
        '/locations/',
        checkCurrent: checkCurrent,
        decode: SavedLocationResponse.fromJson,
        query: {
          'compact': true,
          // Reconciliation includes off-balance houses for offline access.
          'off_balance': 'all',
          if (forceRefresh) 'force_refresh': true,
        },
      ),
      install: (rows) async {
        if (rows.length <= LocationDirectory.pageThreshold) {
          await _syncRepository.saveMapDirectory(null);
        }
        await _syncRepository.upsertSavedLocations(rows);
        await _syncRepository.reconcileSavedLocations(rows.map((row) => row.id).toList());
      },
      forceRefresh: forceRefresh,
    );
  }

  /// Bound each page independently, including address searches. The caller
  /// discards stale pages when the user changes organisation, boiler or query.
  Future<List<SavedLocationResponse>> mapHousePage({
    CancelToken? cancelToken,
    required int? boilerHouseId,
    bool assignedOnly = false,
    HouseBuildingKind? houseKind,
    required String query,
    required int skip,
    required int afterId,
    required int limit,
  }) async {
    final session = TenantService.sessionGeneration;
    final confirm = boilerHouseId != null && !assignedOnly && query.trim().isEmpty &&
            houseKind == null && skip == 0 && afterId == 0
        ? _pageCounts?.call()?._begin(boilerHouseId)
        : null;
    final response = await _dio.get('/locations/', cancelToken: cancelToken, queryParameters: {
      'boiler_house_id': ?boilerHouseId,
      if (assignedOnly) 'assigned_only': true,
      'gis_house_kind': ?houseKind?.filterCode,
      if (query.trim().isNotEmpty) 'q': query.trim(),
      'off_balance': 'exclude',
      'compact': true,
      'skip': skip,
      // Ranked pages are not ordered by ID. An ID cursor here would
      // silently drop lower IDs that score below the previous page.
      if (query.trim().isEmpty) 'after_id': afterId,
      'limit': limit,
    }, options: _directoryOptions());
    if (session != TenantService.sessionGeneration) {
      throw StateError('Session changed during map search');
    }
    final rows = (response.data as List)
        .cast<Map<String, dynamic>>()
        .map(SavedLocationResponse.fromJson)
        .toList();
    if (rows.length > limit || rows.any((row) =>
        (boilerHouseId != null && row.boilerHouseId != boilerHouseId) ||
        (houseKind != null && resolveHouseBuildingKind(row) != houseKind) ||
        row.isOffBalance == true)) {
      throw const FormatException('Invalid map directory page');
    }
    if (response.extra[offlineCacheExtraKey] != true) {
      _rememberRegistryNumbers(rows);
      // Считаем исходные карточки, до объединения пар ГИС. Полная страница
      // может иметь продолжение. Пустая первая страница подтверждает ноль.
      if (confirm != null && rows.length < limit && cancelToken?.isCancelled != true &&
          _online?.call() == true && _permitted?.call(PermissionKey.savedLocationRead) == true &&
          rows.map((row) => row.id).toSet().length == rows.length) {
        confirm(rows);
      }
    }
    return rows;
  }

  void _rememberRegistryNumbers(List<SavedLocationResponse> rows) {
    if (!rows.any((row) => row.gisUniqueNumber != null)) return;
    unawaited(_syncRepository.fillMissingRegistryNumbers(rows).catchError((Object error) {
      debugPrint('[LocationService] Registry number cache: $error');
    }));
  }

  Future<List<SavedLocationResponse>> searchHouses({
    int skip = 0,
    int limit = 20,
    String? q,
    bool unassignedOnly = false,
    HouseBuildingKind? houseKind,
    HouseDirectorySort? sort,
  }) async {
    final session = TenantService.sessionGeneration;
    final response = await _dio.get('/locations/', queryParameters: {
      'skip': skip,
      'limit': limit,
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      'unassigned_only': unassignedOnly,
      'gis_house_kind': ?houseKind?.filterCode,
      'house_sort': ?sort?.code,
      // Только при выборе источника для привязки к котельной нужны
      // снятые дома. Фильтруем на сервере до пагинации. Активный дом
      // может быть без котельной даже у РСО после ручного возврата.
      'off_balance': unassignedOnly && _hasRso ? 'all' : 'exclude',
    }, options: _directoryOptions());
    if (session != TenantService.sessionGeneration) {
      throw StateError('Session changed during house search');
    }
    
    final locations = (response.data as List)
        .map((e) => SavedLocationResponse.fromJson(e))
        .toList();
    if (houseKind != null && locations.any((row) => resolveHouseBuildingKind(row) != houseKind)) {
      throw const FormatException('Invalid house type in search results');
    }
    if (response.extra[offlineCacheExtraKey] != true) _rememberRegistryNumbers(locations);
    return locations;
  }

  Future<SavedLocationResponse> getSavedLocation(
    int id, {
    bool requireServer = false,
    bool Function()? isCurrent,
  }) => _syncRepository.readMapPoint<SavedLocationResponse>(
    'saved_location',
    id,
    requireServer: requireServer,
    isCurrent: isCurrent,
    fetch: () async {
      final response = await _dio.get(
        '/locations/$id',
        options: requireServer ? _directoryOptions(requireServer: true) : null,
      );
      final row = SavedLocationResponse.fromJson(response.data);
      if (row.id != id) throw const FormatException('Unexpected saved_location id');
      return (row: row, cached: response.extra[offlineCacheExtraKey] == true);
    },
    install: (row) => _syncRepository.upsertSavedLocations([row]),
  );

  Future<SavedLocationResponse> getSavedLocationByUUID(String uuid) async {
    final response = await _dio.get('/locations/by-uuid/$uuid');
    return SavedLocationResponse.fromJson(response.data);
  }

  Future<SavedLocationResponse> createSavedLocation(
    SavedLocationCreate location, {
    bool allowUnassigned = false,
  }) {
    Future<SavedLocationResponse> save() async {
      final timer = Stopwatch()..start();
      final response = await sendHouseWrite(
        _dio, 'POST', '/locations/',
        permitted: _permitted,
        data: location.toJson(),
        queryParameters: {if (allowUnassigned) 'allow_unassigned': true},
      );
      final confirmed = timer.elapsedMilliseconds;
      final result = SavedLocationResponse.fromJson(response.data);
      await _syncRepository.upsertSavedLocations([result]);
      invalidateAllLocationsCache();
      _scheduleCounts();
      logDebug('[Дом] До ответа: $confirmed мс, запись на карту: ${timer.elapsedMilliseconds - confirmed} мс');
      return result;
    }

    // Let background pages yield before the local receipt competes for
    // the SQLite writer. The adapter only sees the command after reservation.
    return _priority?.runLive(save) ?? save();
  }

  Future<void> _storeBuildingUpdate(
    SavedLocationResponse result, {
    required bool geometryChanged,
    Object? networkVersions,
  }) async {
    await _syncRepository.transaction(() async {
      if (geometryChanged && result.additionalData?[kBoilerBuildingPolygonKey] != null) {
        await _syncRepository.applyBuildingFootprint(
          isHouse: true,
          id: result.id,
          additionalData: result.additionalData!,
          center: LatLng(result.latitude, result.longitude),
          updatedAt: result.updatedAt,
          networkVersions: networkVersions,
        );
        await _syncRepository.acceptBuildingNetworkVersions(networkVersions);
      }
      await _syncRepository.upsertSavedLocations([result]);
    });
  }

  Future<SavedLocationResponse> updateSavedLocation(
    int id,
    SavedLocationUpdate update, {
    String? ifUnmodifiedSince,
    String? idempotencyKey,
  }) async {
    final response = await sendHouseWrite(
      _dio, 'PUT', '/locations/$id',
      permitted: _permitted,
      data: update.toJson(),
      options: offlineWriteOptions(
        idempotencyKey: idempotencyKey,
        ifUnmodifiedSince: ifUnmodifiedSince,
      ),
    );
    final result = SavedLocationResponse.fromJson(response.data);
    
    await _storeBuildingUpdate(
      result,
      geometryChanged: update.additionalData?[kBoilerBuildingPolygonKey] != null,
      networkVersions: response.data['network_versions'],
    );
    invalidateAllLocationsCache();
    _scheduleCounts();
    
    return result;
  }

  /// Автоматически подбирает реальный 3D-контур дома из OSM и сохраняет его на сервере и в Drift.
  Future<SavedLocationResponse> detectLocationBuildingFootprint(
    int locationId, {
    bool force = false,
  }) async {
    final response = await sendHouseWrite(
      _dio, 'POST', '/locations/$locationId/detect-building-footprint',
      permitted: _permitted,
      queryParameters: {'force': force},
    );
    final updated = SavedLocationResponse.fromJson(
      Map<String, dynamic>.from(response.data as Map),
    );
    await _storeBuildingUpdate(updated, geometryChanged: true);
    invalidateAllLocationsCache();
    return updated;
  }

  /// Меняет только привязку. Состояние баланса и его причину определяет
  /// сервер, чтобы ручное снятие не отменялось при выборе котельной.
  Future<SavedLocationResponse> assignBoilerHouse(
    int id, {
    required int boilerHouseId,
    String? ifUnmodifiedSince,
  }) async {
    final response = await sendHouseWrite(
      _dio, 'PATCH', '/locations/$id/boiler-house',
      permitted: _permitted,
      data: {'boiler_house_id': boilerHouseId},
      options: offlineWriteOptions(ifUnmodifiedSince: ifUnmodifiedSince),
    );
    final result = SavedLocationResponse.fromJson(response.data);
    if (result.id != id || result.boilerHouseId != boilerHouseId) {
      throw const FormatException('Unexpected boiler house assignment');
    }
    await _syncRepository.upsertSavedLocations([result]);
    invalidateAllLocationsCache();
    _scheduleCounts();
    return result;
  }

  /// Переносит дом в «Снятые с баланса» или возвращает на баланс (ручной режим).
  ///
  /// Сразу обновляет локальную БД (Drift) и сбрасывает кэш списка домов, чтобы
  /// главный экран, карта и все списки обновились мгновенно без перезапуска.
  Future<SavedLocationResponse> setOffBalance(
    int id, {
    required bool isOffBalance,
    String? reason,
  }) async {
    final trimmedReason = reason?.trim();
    final response = await sendHouseWrite(
      _dio, 'POST', '/locations/$id/off-balance',
      permitted: _permitted,
      data: {
        'is_off_balance': isOffBalance,
        if (trimmedReason != null && trimmedReason.isNotEmpty)
          'reason': trimmedReason.length > 60
              ? trimmedReason.substring(0, 60)
              : trimmedReason,
      },
    );
    final result = SavedLocationResponse.fromJson(response.data);
    await _syncRepository.upsertSavedLocations([result]);
    invalidateAllLocationsCache();
    _scheduleCounts();
    return result;
  }

  Future<void> deleteSavedLocation(
    int id, {
    bool force = false,
    String? idempotencyKey,
    String? ifUnmodifiedSince,
  }) async {
    try {
      await sendHouseWrite(
        _dio, 'DELETE', '/locations/$id',
        permitted: _permitted,
        queryParameters: {
          'device_id': 'del-${DateTime.now().millisecondsSinceEpoch}',
          if (force) 'force': true,
        },
        options: offlineWriteOptions(
          idempotencyKey: idempotencyKey,
          ifUnmodifiedSince: ifUnmodifiedSince,
        ),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        // Дом уже удалён на сервере (например, другим пользователем).
        // Всё равно чистим локальную БД ниже.
        debugPrint('[LocationService] Location $id already deleted on server (404), cleaning local DB');
      } else {
        rethrow;
      }
    }
    // Remove from local DB so map UI updates immediately
    await _syncRepository.deleteSavedLocation(id);
    invalidateAllLocationsCache();
    _scheduleCounts();
  }

  /// Пакетное удаление. Занятые адреса пропускаются — не отменяют пачку.
  Future<Map<String, dynamic>> bulkDeleteLocations(
    List<int> ids, {
    bool force = false,
  }) async {
    final response = await sendHouseWrite(
      _dio, 'POST', '/locations/bulk-delete',
      permitted: _permitted,
      data: {
        'location_ids': ids,
        'force': force,
      },
      queryParameters: {
        'device_id': 'bulk-${DateTime.now().millisecondsSinceEpoch}',
      },
    );
    final result = response.data as Map<String, dynamic>;

    // Сервер возвращает число удалённых и отдельные списки отказов.
    // При неполном ответе нельзя угадывать, какие дома удалять из кэша.
    final deletedCount = result['deleted'];
    if (deletedCount is int && deletedCount > 0) {
      invalidateAllLocationsCache();
      _scheduleCounts();
      final deletedIds = ids.toSet();
      for (final key in ['skipped', 'errors']) {
        for (final row in result[key] as List? ?? const []) {
          if (!deletedIds.remove(row['id'])) return result;
        }
      }
      if (deletedIds.length == deletedCount) {
        for (final id in deletedIds) {
          await _syncRepository.deleteSavedLocation(id);
        }
      }
    }

    return result;
  }

  /// Удалить все адреса организации, не привязанные ни к одной котельной.
  ///
  /// [dryRun] — только посчитать: сколько адресов без котельной и сколько
  /// из них заняты лицевыми счетами, тарифами, инцидентами или
  /// документами. Это число показывается в подтверждении.
  /// [force] — удалять и занятые тоже.
  Future<Map<String, dynamic>> deleteUnlinkedLocations({
    bool dryRun = false,
    bool force = false,
  }) async {
    final response = await sendHouseWrite(
      _dio, 'POST', '/locations/delete-unlinked',
      permitted: _permitted,
      data: {'dry_run': dryRun, 'force': force},
    );
    final result = response.data as Map<String, dynamic>;

    if (!dryRun && ((result['deleted'] as num?)?.toInt() ?? 0) > 0) {
      invalidateAllLocationsCache();
      _cancelCounts();
      _syncRepository.invalidateSnapshot('saved_location');
      try {
        if (await _applyDelta(await _locationCache?.call()) || _online?.call() == false) return result;
      } catch (error) {
        // The deletion has committed. A temporary sync failure must not
        // discard the last complete directory or invite another deletion.
        debugPrint('[LocationService] Deleted houses will sync on reconnect: $error');
        return result;
      }
      // Legacy servers do not identify deleted houses individually.
      await _syncRepository.clearSavedLocations();
    }
    return result;
  }

  /// Перенести ЛС и тарифы из [fromLocationId] в [toLocationId].
  Future<Map<String, dynamic>> transferAccounts({
    required int toLocationId,
    required int fromLocationId,
  }) async {
    final response = await sendHouseWrite(
      _dio, 'POST', '/locations/$toLocationId/transfer-accounts',
      permitted: _permitted,
      data: {'from_location_id': fromLocationId},
    );
    invalidateAllLocationsCache();
    return response.data as Map<String, dynamic>;
  }

  /// Слить два дома: source → target. Source удаляется, target остаётся.
  /// ЛС, тарифы, инциденты, документы переезжают. Пустые поля target
  /// заполняются из source.
  Future<Map<String, dynamic>> mergeLocations({
    required int sourceId,
    required int targetId,
    required String deviceId,
  }) async {
    final response = await sendHouseWrite(
      _dio, 'POST', '/locations/merge',
      permitted: _permitted,
      data: {'source_id': sourceId, 'target_id': targetId},
      queryParameters: {'device_id': deviceId},
    );
    // Удаляем source из локальной БД.
    await _syncRepository.deleteSavedLocation(sourceId);
    invalidateAllLocationsCache();
    _scheduleCounts();
    return response.data as Map<String, dynamic>;
  }

  Future<PhotoInfo> uploadLocationPhoto(
    int locationId,
    String filePath, {
    bool Function()? canUpload,
  }) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath),
    });
    if (canUpload != null && !canUpload()) {
      throw StateError('Нет права добавлять фото дома');
    }
    return _uploadLocationPhotoFormData(locationId, formData);
  }

  Future<PhotoInfo> uploadLocationPhotoBytes(
    int locationId,
    List<int> bytes, {
    String filename = 'photo.jpg',
  }) async {
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
    });
    return _uploadLocationPhotoFormData(locationId, formData);
  }

  Future<PhotoInfo> _uploadLocationPhotoFormData(
    int locationId,
    FormData formData,
  ) async {
    final response = await _dio.post(
      '/locations/$locationId/photos/',
      data: formData,
    );
    final photo = PhotoInfo.fromJson(response.data);
    if (response.extra['offline_queued'] == true) return photo;
    await cacheUploadedMedia(_syncRepository.photoBlobs, response);
    
    // Немедленно записываем фото в Drift HousePhotos для мгновенного watchHousePhotos
    await _syncRepository.upsertLocationPhotos(locationId, [photo]);
    // Дополнительно синхронизируем карточку дома
    await getSavedLocation(locationId);
    invalidateAllLocationsCache();
    
    return photo;
  }

  Future<void> deleteLocationPhoto(int locationId, int photoId) async {
    await _dio.delete(
      '/locations/$locationId/photos/$photoId',
    );
    
    // Update local DB
    await _syncRepository.deleteLocationPhoto(photoId);
    invalidateAllLocationsCache();
  }

  // MARK: - Account Methods

  Future<int> countAccounts({int? locationId, bool useCache = true}) async {
    final response = await _dio.get('/accounts/count', queryParameters: {
      'location_id': ?locationId,
      'use_cache': useCache,
    });
    return parseApiCount(response.data);
  }

  Future<AccountResponse?> lookupAccount(int locationId, String accountNumber) async {
    try {
      final response = await _dio.get('/accounts/lookup', queryParameters: {
        'location_id': locationId,
        'account_number': accountNumber,
      });
      return AccountResponse.fromJson(response.data);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return null;
      }
      rethrow;
    }
  }

  Future<List<AccountResponse>> getAccounts({int? locationId}) async {
    final response = await _dio.get('/accounts/', queryParameters: {
      'location_id': locationId,
    });
    return (response.data as List)
        .map((e) => AccountResponse.fromJson(e))
        .toList();
  }

  Future<AccountResponse> getAccount(int id) async {
    final response = await _dio.get('/accounts/$id');
    return AccountResponse.fromJson(response.data);
  }

  Future<AccountResponse> createAccount(AccountCreate account) async {
    final response = await _dio.post('/accounts/', data: account.toJson());
    return AccountResponse.fromJson(response.data);
  }

  Future<AccountResponse> updateAccount(
    int id,
    AccountUpdate update, {
    String? ifUnmodifiedSince,
    String? idempotencyKey,
  }) async {
    final response = await _dio.put(
      '/accounts/$id',
      data: update.toJson(),
      options: offlineWriteOptions(
        idempotencyKey: idempotencyKey,
        ifUnmodifiedSince: ifUnmodifiedSince,
      ),
    );
    return AccountResponse.fromJson(response.data);
  }

  Future<void> deleteAccount(
    int id, {
    required String ifUnmodifiedSince,
    String? idempotencyKey,
  }) async {
    if (_permitted?.call(PermissionKey.accountDelete) == false) {
      throw const FormatException('Нет права на удаление лицевых счетов.');
    }
    final version = deletionVersion(ifUnmodifiedSince);
    if (id <= 0 || version == null) {
      throw const FormatException('Обновите лицевой счёт перед удалением.');
    }
    await _dio.delete(
      '/accounts/$id',
      options: offlineWriteOptions(
        idempotencyKey: idempotencyKey ?? const Uuid().v4(),
        ifUnmodifiedSince: version,
      ),
    );
  }

  // MARK: - Batch Methods

  Future<List<SavedLocationResponse>> batchCreateSavedLocations(List<SavedLocationCreate> locations) async {
    final response = await sendHouseWrite(
      _dio, 'POST', '/locations/batch-create',
      permitted: _permitted,
      data: locations.map((e) => e.toJson()).toList(),
    );
    final results = (response.data as List)
        .map((e) => SavedLocationResponse.fromJson(e))
        .toList();
    
    // Cache to local DB
    await _syncRepository.upsertSavedLocations(results);
    invalidateAllLocationsCache();
    
    return results;
  }
}
