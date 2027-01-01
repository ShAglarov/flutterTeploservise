import '../management_registry/map_registry.dart';
import 'dart:async';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../database/offline_identity.dart';
import '../models/boiler_house_models.dart';
import '../models/heating_network_models.dart';
import '../models/location_models.dart';
import '../models/location_directory.dart';
import '../models/incident_models.dart';
import 'incident_access.dart';
import 'incident_feed.dart';
import '../models/permission_key.dart';
import '../repositories/sync_repository.dart';
import '../services/background_process_gate.dart';
import '../services/boiler_house_service.dart';
import '../services/heating_network_service.dart';
import '../services/location_service.dart';
import '../services/incident_service.dart';
import '../services/permission_service.dart';
import '../services/realtime_scopes.dart';
import '../services/server_reachability_service.dart';
import '../services/tenant_service.dart';
import '../utils/directory_search.dart';
import '../utils/app_logger.dart';
import '../utils/ui_update_coalescer.dart';
import 'connectivity_provider.dart';
import 'house_directory_providers.dart';

part 'map_providers.g.dart';

// A network reader may have no access to the house directory. Keep both
// readiness signals together so one reconnect starts only one missing load.
final _mapRecoveryProvider = Provider.autoDispose((ref) {
  final houses = ref.watch(canFetchHousesProvider);
  final network = ref.watch(permissionStateProvider.select(
    (rights) => rights.hasPermission(PermissionKey.heatingNetworkRead),
  ));
  final online = !ref.watch(isOfflineProvider) &&
      (!ref.exists(serverReachabilityProvider) ||
          ref.watch(serverReachabilityProvider) != ServerReachability.reconnecting);
  return (houses: houses && online, network: network && online);
});

class MapDataState {
  final List<BoilerHouseResponse> boilerHouses;
  final List<SavedLocationResponse> locations;
  final LocationDirectory? directory;
  final List<IncidentResponse> incidents;
  /// Boiler house IDs that have at least one active (non-resolved/closed) incident.
  final Set<int> boilerHouseIdsWithIncidents;
  /// Location IDs that are affected by at least one active incident.
  final Set<int> locationIdsWithIncidents;
  /// Цветовой статус котельной: "normal" / "partial" / "full"
  /// Приоритет: full > partial > normal
  final Map<int, String> boilerHouseColorStatuses;
  /// Цветовой статус каждого дома: "normal" / "partial" / "full"
  /// Идентично iOS HouseAnnotation — по инцидентам, которые затрагивают конкретный дом
  final Map<int, String> locationColorStatuses;
  /// Узлы графа тепловой сети (ТК, стыки, тройники, источники, вводы в дома).
  final List<NetworkNodeModel> networkNodes;
  /// Разнородные участки теплотрасс (рёбра графа).
  final List<PipeSegmentModel> pipeSegments;
  /// ID домов (`SavedLocation.id`), к которым подведён реальный граф `PipeSegment`.
  /// Для этих домов старые схематические прямые лучи скрываются автоматически.
  final Set<int> connectedLocationIds;
  /// ID участков теплотрасс, на которых есть активный не-запланированный инцидент.
  final Set<int> emergencySegmentIds;
  /// Цветовой статус аварийного участка (`full` красный / `partial` красно-оранжевый).
  final Map<int, String> emergencySegmentColorStatuses;
  /// ID узлов (ТК), на которых есть активный не-запланированный инцидент.
  final Set<int> emergencyNodeIds;
  final bool isLoading;
  final bool localStoreUnavailable;
  final String? error;

  MapDataState({
    this.boilerHouses = const [],
    this.locations = const [],
    this.directory,
    this.incidents = const [],
    this.boilerHouseIdsWithIncidents = const {},
    this.locationIdsWithIncidents = const {},
    this.boilerHouseColorStatuses = const {},
    this.locationColorStatuses = const {},
    this.networkNodes = const [],
    this.pipeSegments = const [],
    this.connectedLocationIds = const {},
    this.emergencySegmentIds = const {},
    this.emergencySegmentColorStatuses = const {},
    this.emergencyNodeIds = const {},
    this.isLoading = false,
    this.localStoreUnavailable = false,
    this.error,
  });

  MapDataState copyWith({
    List<BoilerHouseResponse>? boilerHouses,
    List<SavedLocationResponse>? locations,
    Object? directory = _sentinel,
    List<IncidentResponse>? incidents,
    Set<int>? boilerHouseIdsWithIncidents,
    Set<int>? locationIdsWithIncidents,
    Map<int, String>? boilerHouseColorStatuses,
    Map<int, String>? locationColorStatuses,
    List<NetworkNodeModel>? networkNodes,
    List<PipeSegmentModel>? pipeSegments,
    Set<int>? connectedLocationIds,
    Set<int>? emergencySegmentIds,
    Map<int, String>? emergencySegmentColorStatuses,
    Set<int>? emergencyNodeIds,
    bool? isLoading,
    bool? localStoreUnavailable,
    Object? error = _sentinel,
  }) {
    return MapDataState(
      boilerHouses: boilerHouses ?? this.boilerHouses,
      locations: locations ?? this.locations,
      directory: directory == _sentinel ? this.directory : directory as LocationDirectory?,
      incidents: incidents ?? this.incidents,
      boilerHouseIdsWithIncidents: boilerHouseIdsWithIncidents ?? this.boilerHouseIdsWithIncidents,
      locationIdsWithIncidents: locationIdsWithIncidents ?? this.locationIdsWithIncidents,
      boilerHouseColorStatuses: boilerHouseColorStatuses ?? this.boilerHouseColorStatuses,
      locationColorStatuses: locationColorStatuses ?? this.locationColorStatuses,
      networkNodes: networkNodes ?? this.networkNodes,
      pipeSegments: pipeSegments ?? this.pipeSegments,
      connectedLocationIds: connectedLocationIds ?? this.connectedLocationIds,
      emergencySegmentIds: emergencySegmentIds ?? this.emergencySegmentIds,
      emergencySegmentColorStatuses: emergencySegmentColorStatuses ?? this.emergencySegmentColorStatuses,
      emergencyNodeIds: emergencyNodeIds ?? this.emergencyNodeIds,
      isLoading: isLoading ?? this.isLoading,
      localStoreUnavailable: localStoreUnavailable ?? this.localStoreUnavailable,
      error: error == _sentinel ? this.error : (error as String?),
    );
  }

  /// Цвет пина для конкретной котельной
  String colorStatusForBoilerHouse(int bhId) {
    return boilerHouseColorStatuses[bhId] ?? 'normal';
  }

  /// Цвет пина дома — по инцидентам, затрагивающим его конкретно (iOS-паритет)
  String colorStatusForLocation(int locationId) {
    return locationColorStatuses[locationId] ?? 'normal';
  }
}


class MapFilterState {
  final String? selectedSection;
  final bool showOnlyIncidents;
  final HouseBuildingKind? houseKind;

  MapFilterState({
    this.selectedSection,
    this.houseKind,
    this.showOnlyIncidents = false,
  });

  MapFilterState copyWith({
    Object? selectedSection = _sentinel,
    Object? houseKind = _sentinel,
    bool? showOnlyIncidents,
  }) {
    return MapFilterState(
      houseKind: houseKind == _sentinel ? this.houseKind : houseKind as HouseBuildingKind?,
      selectedSection: selectedSection == _sentinel ? this.selectedSection : (selectedSection as String?),
      showOnlyIncidents: showOnlyIncidents ?? this.showOnlyIncidents,
    );
  }
}

const Object _sentinel = Object();

@Riverpod(keepAlive: true)
class MapData extends _$MapData {
  bool _disposed = false;
  bool _prepared = false;
  static const _storageLimit = Duration(seconds: 8);
  static const _fetchLimit = Duration(seconds: 12);
  static const _storageError = 'Не удалось прочитать данные карты на устройстве. Повторите загрузку.';
  static const _fetchError = 'Не все данные карты загрузились. Повторите загрузку.';
  Timer? _retryTimer;
  // КРИТИЧНО: НЕ `final`! В Riverpod 3 при rebuild/invalidate (напр. смена организации)
  // `ref.onDispose` вызывается на том же экземпляре `MapData`, после чего снова
  // запускается `build()`. Финальный `UIUpdateCoalescer` после `dispose()` навсегда
  // отбрасывал бы все обновления → вечный спиннер `isLoading: true` на карте!
  UIUpdateCoalescer? _uiCoalescer;
  MapDataState Function(MapDataState)? _pendingUpdater;

  @override
  MapDataState build() {
    _disposed = false;
    _uiCoalescer?.dispose();
    final coalescer = UIUpdateCoalescer(window: Duration.zero);
    _uiCoalescer = coalescer;
    _pendingUpdater = null;
    // Riverpod сохраняет Notifier при смене базы. Каждая подписка и загрузка
    // принадлежат Ref конкретной сборки, даже при быстром входе A → B → A.
    final owner = ref;
    final identity = ref.watch(offlineIdentityProvider);
    _prepared = false;
    _fetching = null;
    _fetchRetryCount = 0;
    final syncRepo = ref.watch(syncRepositoryProvider);
    final isRsoOnly = ref.watch(currentOrganizationFunctionProvider).isRsoOnly;
    
    void localReadFailed(Object e) {
      if (!owner.mounted) return;
      logDebug('⚠️ [MapData] Local read failed: ${e.runtimeType}');
      state = state.copyWith(error: _storageError, localStoreUnavailable: true, isLoading: false);
    }

    // A cached point must disappear together with its list row on revocation.
    // A queued UI update may still run after the old stream was cancelled.
    StreamSubscription<List<BoilerHouseResponse>>? bhSub;
    StreamSubscription<LocationDirectory?>? directorySub;
    StreamSubscription<List<SavedLocationResponse>>? locSub;
    var houseRevision = 0;
    var boilerRevision = 0;
    LocationDirectory? storedDirectory;
    void updateDirectory() {
      final current = houseRevision;
      _applyBatchUpdate((s) {
        if (current != houseRevision) return s;
        var directory = storedDirectory;
        if (directory != null) {
          final pages = owner.read(boilerPageCountsProvider);
          final stored = directory;
          if (pages.entries.any((e) => stored.countForBoiler(e.key) != e.value)) {
            directory = LocationDirectory(stored.activeCount, {...stored.boilerCounts, ...pages});
          }
        }
        return identical(directory, s.directory) ? s : s.copyWith(directory: directory);
      });
    }
    ref.listen(boilerPageCountsProvider, (_, _) => updateDirectory());
    ref.listen(locationServiceProvider, (previous, _) {
      if (previous != null) owner.invalidate(boilerPageCountsProvider);
    }, weak: true);
    ref.listen(permissionStateProvider.select((p) => p.hasPermission(PermissionKey.boilerHouseRead)),
        (previous, allowed) async {
      final current = ++boilerRevision;
      bhSub?.cancel();
      bhSub = null;
      if (!allowed) {
        if (previous == true) {
          syncRepo.forgetSnapshot('boiler_house');
          state = _withRecomputedHighlights(state.copyWith(boilerHouses: const []));
        }
        return;
      }
      bhSub = syncRepo.watchAllBoilerHouses().listen((bhs) {
        if (!owner.mounted || current != boilerRevision) return;
        _applyBatchUpdate((s) => current != boilerRevision ? s : _withRecomputedHighlights(
          s.copyWith(boilerHouses: bhs, isLoading: s.isLoading && _fetching != null && bhs.isEmpty),
        ));
      }, onError: localReadFailed);
      if (previous == false && identity.user != null) {
        await _fetching;
        if (owner.mounted && current == boilerRevision && !_isOfflineSafe() &&
            !syncRepo.hasInstalledSnapshot('boiler_house')) {
          await _fetchInitialData(missingOnly: true);
        }
      }
    }, fireImmediately: true);

    ref.listen(permissionStateProvider.select((p) => p.hasPermission(PermissionKey.savedLocationRead)),
        (previous, allowed) {
      final current = ++houseRevision;
      storedDirectory = null;
      directorySub?.cancel();
      locSub?.cancel();
      directorySub = null;
      locSub = null;
      if (!allowed) {
        if (previous == true) {
          syncRepo.forgetSnapshot('saved_location');
          state = _withRecomputedHighlights(state.copyWith(locations: const [], directory: null));
        }
        return;
      }
      directorySub = syncRepo.watchMapDirectory().listen((directory) {
        if (!owner.mounted || current != houseRevision) return;
        storedDirectory = directory;
        updateDirectory();
      }, onError: localReadFailed);
      locSub = syncRepo.watchAllLocations(forMap: true).listen((locs) {
        if (!owner.mounted || current != houseRevision) return;
        // До поиска и отбора по графу исключаем снятые дома из старого кэша.
        final activeLocs = locs.where((l) => !l.isOffBalanceFor(isRsoOnly: isRsoOnly)).toList();
        _applyBatchUpdate((s) => current != houseRevision ? s : _withRecomputedHighlights(
          s.copyWith(locations: activeLocs, isLoading: s.isLoading && _fetching != null && activeLocs.isEmpty),
        ));
      }, onError: localReadFailed);
    }, fireImmediately: true);

    // В большом справочнике Drift хранит только часть домов. Инцидент
    // может прийти до точки, а страница адресов сама карту не заполняет.
    // Дадим событию дома прийти первым и запросим только недостающие записи.
    Timer? pointTimer;
    var missingPoints = <int>{};
    bool canLoadPoints() => owner.mounted && identity.user != null &&
        owner.read(canReadIncidentsProvider) && owner.read(canFetchHousesProvider) &&
        owner.read(backgroundProcessGateProvider).isBackgroundWorkAllowed;
    final points = RealtimeRefreshPool(() {
      if (!canLoadPoints()) throw const SnapshotSuperseded('saved_location');
    }, limit: 2);
    void checkIncidentHouses(List<IncidentResponse> incidents) {
      if (incidents.isEmpty || !canLoadPoints()) {
        pointTimer?.cancel();
        pointTimer = null;
        missingPoints.clear();
        return;
      }
      if (pointTimer != null) return;
      late final Timer timer;
      pointTimer = timer = Timer(const Duration(milliseconds: 200), () async {
        await _fetching;
        if (pointTimer != timer) return;
        pointTimer = null;
        if (!canLoadPoints()) return;
        // LEFT JOIN отличает отсутствие записи от снятого с баланса дома
        // или адреса без координат. Фильтры экрана не влияют на запрос.
        final missing = <int>{
          for (final incident in state.incidents)
            if (incident.isActiveNow)
              for (final house in incident.affectedHouseDetails ?? const <AffectedHouseDetail>[])
                if (house.savedLocation == null && house.savedLocationId > 0) house.savedLocationId,
        };
        // Не повторяем запросы на каждом изменении Drift. Массовую загрузку
        // оставляем синхронизации, как и для точечных событий saved_location.
        final ids = missing.difference(missingPoints).take(12);
        missingPoints = missing;
        if (ids.isEmpty) return;
        try {
          await points.each(ids, (id) async {
            if (!state.locationIdsWithIncidents.contains(id) ||
                state.locations.any((h) => h.id == id)) {
              return;
            }
            try {
              await owner.read(locationServiceProvider).getSavedLocation(id, requireServer: true);
            } catch (e) {
              logDebug('[MapData] Incident house unavailable: ${e.runtimeType}');
            }
          });
        } on SnapshotSuperseded {
          // Доступ или сеанс изменился, оставшиеся чтения больше не нужны.
        }
      });
    }
    ref.onDispose(() => pointTimer?.cancel());

    // Меняем только слой инцидентов. Карте не нужны тексты чатов.
    StreamSubscription<List<IncidentResponse>>? incSub;
    var revision = 0;
    void subscribeIncidents(bool allowed) {
      final current = ++revision;
      incSub?.cancel();
      if (!allowed) {
        incSub = null;
        return;
      }
      incSub = incidentFeed(owner, syncRepo).listen((incidents) {
        if (!owner.mounted || revision != current) return;
        _applyBatchUpdate((s) => revision != current ? s : _withRecomputedHighlights(
          s.copyWith(incidents: incidents, isLoading: s.isLoading && _fetching != null),
        ));
        checkIncidentHouses(incidents);
      }, onError: localReadFailed);
    }
    subscribeIncidents(ref.read(canReadIncidentsProvider));
    ref.listen(canReadIncidentsProvider, (_, allowed) async {
      subscribeIncidents(allowed);
      if (!allowed) {
        state = _withRecomputedHighlights(state.copyWith(incidents: const []));
        checkIncidentHouses(const []);
        return;
      }
      await _fetching;
      if (owner.mounted && identity.user != null && !_isOfflineSafe() &&
          owner.read(canReadIncidentsProvider) && !syncRepo.hasInstalledSnapshot('incident')) {
        await _fetchInitialData(missingOnly: true);
      }
    });

    // Permissions can arrive before the sync worker has removed local rows.
    // Also reject callbacks already queued by the previous subscription.
    StreamSubscription<List<NetworkNodeModel>>? netNodesSub;
    StreamSubscription<List<PipeSegmentModel>>? netSegsSub;
    var networkRevision = 0;
    ref.listen(permissionStateProvider.select((p) => p.hasPermission(PermissionKey.heatingNetworkRead)),
        (previous, allowed) {
      final current = ++networkRevision;
      netNodesSub?.cancel();
      netSegsSub?.cancel();
      netNodesSub = null;
      netSegsSub = null;
      if (!allowed) {
        if (previous == true) {
          syncRepo.forgetSnapshot('heating_network');
          state = _withRecomputedHighlights(state.copyWith(
            networkNodes: const [],
            pipeSegments: const [],
            connectedLocationIds: const {},
          ));
        }
        return;
      }

      void update({List<NetworkNodeModel>? nodes, List<PipeSegmentModel>? segments}) {
        if (!owner.mounted || current != networkRevision) return;
        _applyBatchUpdate((s) {
          if (current != networkRevision) return s;
          final next = s.copyWith(networkNodes: nodes, pipeSegments: segments);
          return _withRecomputedHighlights(next.copyWith(
            connectedLocationIds: computeConnectedLocationIds(next.networkNodes, next.pipeSegments),
          ));
        });
      }

      netNodesSub = syncRepo.watchActiveNetworkNodes().listen((v) => update(nodes: v), onError: localReadFailed);
      netSegsSub = syncRepo.watchActivePipeSegments().listen((v) => update(segments: v), onError: localReadFailed);
    }, fireImmediately: true);

    ref.onDispose(() {
      _disposed = true;
      _fetching = null;
      _retryTimer?.cancel();
      coalescer.dispose();
      if (identical(_uiCoalescer, coalescer)) {
        _uiCoalescer = null;
      }
      _pendingUpdater = null;
      bhSub?.cancel();
      directorySub?.cancel();
      locSub?.cancel();
      incSub?.cancel();
      netNodesSub?.cancel();
      netSegsSub?.cancel();
    });

    // Сеть и права новой учётной записи могут появиться после открытия карты.
    // Догружаем пропущенные данные, не сбрасывая уже показанные инциденты.
    if (identity.user != null) {
      ref.listen(_mapRecoveryProvider, (previous, ready) async {
        checkIncidentHouses(state.incidents);
        if (!ready.houses && !ready.network) return;
        // An installed empty graph may have missed its very first pipe
        // offline. Do not reuse the short-lived empty GET on reconnection.
        if (previous?.network == false && ready.network && _fetching == null &&
            state.pipeSegments.isEmpty && syncRepo.hasInstalledSnapshot('heating_network')) {
          syncRepo.forgetSnapshot('heating_network');
        }
        await _fetching;
        if (!owner.mounted) return;
        final current = owner.read(_mapRecoveryProvider);
        if ((current.houses && !syncRepo.hasInstalledSnapshot('saved_location')) ||
            (current.network && !syncRepo.hasInstalledSnapshot('heating_network'))) {
          await _fetchInitialData(missingOnly: true);
        }
      });
    }

    // При выходе ещё смонтированная карта может перестроиться на гостевой БД.
    // Защищённые запросы разрешены только после активации новой учётной записи.
    if (identity.user != null && !_isOfflineSafe()) {
      // Register before the first await (including SQLite preparation).
      // A failed request or a sign-out must also release queued changes.
      final finish = syncRepo.beginMapLoad();
      ref.onDispose(finish);
      unawaited(_fetchInitialData().whenComplete(finish));
    } else {
      // Offline/guest sessions have no remote completion to unblock the UI.
      if (bhSub == null && locSub == null && incSub == null) return MapDataState();
      final timer = Timer(_storageLimit, () {
        if (owner.mounted && state.isLoading) {
          state = state.copyWith(error: _storageError, localStoreUnavailable: true, isLoading: false);
        }
      });
      ref.onDispose(timer.cancel);
    }

    return MapDataState(isLoading: true);
  }

  bool _isOfflineSafe() {
    try {
      return ref.read(isOfflineProvider);
    } catch (_) {
      return false;
    }
  }

  /// Объединяем обновления карты одного такта.
  /// - при первом кадре (`isLoading`) или офлайн-режиме применяем немедленно
  ///   (мгновенный отклик локальных правок из SQLite/Drift);
  /// - при серии онлайн-обновлений (WS / синк) схлопываем в один перерендер.
  void _applyBatchUpdate(MapDataState Function(MapDataState) updater) {
    if (_disposed) return;
    final prev = _pendingUpdater;
    _pendingUpdater = prev == null ? updater : (s) => updater(prev(s));

    final coalescer = _uiCoalescer ??= UIUpdateCoalescer(window: Duration.zero);
    final shouldFlushImmediately = state.isLoading || _isOfflineSafe();
    coalescer.schedule(() {
      if (_disposed) return;
      final fn = _pendingUpdater;
      _pendingUpdater = null;
      if (fn != null) {
        state = fn(state);
      }
    });
    if (shouldFlushImmediately) {
      coalescer.flushNow();
    }
  }

  Future<void>? _fetching;
  int _fetchRetryCount = 0;
  static const _maxFetchRetries = 2;

  /// История изменений могла опередить полную загрузку новой базы.
  /// Если она всё ещё идёт, сначала дожидаемся её и повторяем только пропуски.
  Future<void> reconcileAfterSync() async {
    final owner = ref;
    await _fetching;
    if (!owner.mounted || owner.read(offlineIdentityProvider).user == null) return;
    await _fetchInitialData(missingOnly: true);
  }

  Future<void> _fetchInitialData({bool missingOnly = false}) {
    if (_disposed || _isOfflineSafe()) return Future.value();
    final owner = ref;
    return _fetching ??= _loadCollections(owner, missingOnly: missingOnly)
        .whenComplete(() {
          if (!owner.mounted) return;
          _fetching = null;
          // Пустые первые события Drift ещё не означают, что у новой
          // организации нет объектов. Снимаем индикатор и для пустого ответа.
          if (state.isLoading) state = state.copyWith(isLoading: false);
        });
  }

  // Stop waiting for the UI, not the underlying write. A snapshot already in
  // flight still belongs to its repository and keeps its version checks.
  Future<void> _bounded(Ref owner, Future<void> work, Duration limit) async {
    final stop = Completer<void>();
    final timer = Timer(limit, () => stop.completeError(TimeoutException('Map load', limit)));
    final detach = owner.onDispose(() {
      if (!stop.isCompleted) stop.complete();
    });
    try {
      await Future.any([work, stop.future]);
    } finally {
      timer.cancel();
      detach();
    }
  }

  Future<void> _loadCollections(Ref owner, {required bool missingOnly}) async {
    _retryTimer?.cancel();
    try {
      final repo = owner.read(syncRepositoryProvider);
      // A retry after a stalled first SQL query must not bypass preparation.
      if (!_prepared) {
        await _bounded(owner, Future.sync(repo.deduplicateSavedLocations), _storageLimit);
        if (!owner.mounted) return;
        _prepared = true;
        if (state.localStoreUnavailable) {
          state = state.copyWith(error: null, localStoreUnavailable: false);
        }
      }
      if (!owner.mounted || _isOfflineSafe()) return;

      // On first login there may be no cached permissions. Do not start
      // every layer speculatively: an office account can read houses only.
      if (!owner.read(permissionStateProvider).isLoaded) {
        await _bounded(owner, owner.read(permissionStateProvider.notifier).ensureLoaded(), _fetchLimit);
        if (!owner.mounted || _isOfflineSafe()) return;
      }
      final permissions = owner.read(permissionStateProvider);
      if (!permissions.isLoaded) throw StateError('Map permissions unavailable');
      bool needed(String scope, String permission) =>
          (!missingOnly || !repo.hasInstalledSnapshot(scope)) &&
          permissions.hasPermission(permission);
      Future<void> section(Future<void> Function() load) async {
        try {
          await _bounded(owner, Future.sync(load), _fetchLimit);
        } catch (_) {
          // Unblock the screen at the first failure. Keep the replay barrier
          // until the other, independent snapshots have finished or timed out.
          if (owner.mounted) state = state.copyWith(error: _fetchError, isLoading: false);
          rethrow;
        }
      }

      await Future.wait<void>([
        if (needed('boiler_house', PermissionKey.boilerHouseRead))
          section(() => owner.read(boilerHouseServiceProvider).getAllBoilerHouses()),
        if (needed('saved_location', PermissionKey.savedLocationRead))
          section(() => owner.read(locationServiceProvider).refreshMapLocations()),
        if (permissions.canReadIncidents && needed('incident', PermissionKey.incidentRead))
          section(() => owner.read(incidentServiceProvider).getAllIncidents()),
        if (needed('heating_network', PermissionKey.heatingNetworkRead))
          section(() async {
            try {
              await owner.read(heatingNetworkServiceProvider).fetchFullNetwork();
            } on NetworkReadCancelled {
              // No network access. The other map layers may still be current.
            }
          }),
      ]);
      if (!owner.mounted) return;
      _fetchRetryCount = 0;
      if (state.error != null) state = state.copyWith(error: null, localStoreUnavailable: false);
    } catch (e) {
      if (!owner.mounted) return;
      logDebug('⚠️ [MapData] Initial data fetch failed: ${e.runtimeType}');
      state = state.copyWith(
        error: _prepared ? _fetchError : _storageError,
        localStoreUnavailable: !_prepared,
        isLoading: false,
      );
      if (++_fetchRetryCount <= _maxFetchRetries) {
        _retryTimer = Timer(Duration(seconds: _fetchRetryCount * 5), () {
          if (owner.mounted) unawaited(_fetchInitialData(missingOnly: true));
        });
      }
    }
  }

  static MapDataState _withRecomputedHighlights(MapDataState s) {
    final h = computeMapIncidentHighlights(
      incidents: s.incidents,
      boilerHouses: s.boilerHouses,
      locations: s.locations,
      pipeSegments: s.pipeSegments,
      networkNodes: s.networkNodes,
    );
    return s.copyWith(
      boilerHouseIdsWithIncidents: h.boilerHouseIdsWithIncidents,
      locationIdsWithIncidents: h.locationIdsWithIncidents,
      boilerHouseColorStatuses: h.boilerHouseColorStatuses,
      locationColorStatuses: h.locationColorStatuses,
      emergencySegmentIds: h.emergencySegmentIds,
      emergencySegmentColorStatuses: h.emergencySegmentColorStatuses,
      emergencyNodeIds: h.emergencyNodeIds,
    );
  }

  /// Вычисляет ID домов (`SavedLocation.id`), подключённых к реальному графу `PipeSegment`
  /// через узел `building_entry` (или любой узел с `locationId != null`), имеющий хотя бы
  /// один активный подключённый участок.
  static Set<int> computeConnectedLocationIds(
    List<NetworkNodeModel> nodes,
    List<PipeSegmentModel> segments,
  ) {
    if (nodes.isEmpty || segments.isEmpty) return const {};
    final connectedNodeUuids = <String>{};
    final connectedNodeIds = <int>{};
    for (final seg in segments) {
      if (seg.isDeleted) continue;
      if (seg.startNodeLocalUuid.isNotEmpty) connectedNodeUuids.add(seg.startNodeLocalUuid);
      if (seg.endNodeLocalUuid.isNotEmpty) connectedNodeUuids.add(seg.endNodeLocalUuid);
      if (seg.startNodeId != null) connectedNodeIds.add(seg.startNodeId!);
      if (seg.endNodeId != null) connectedNodeIds.add(seg.endNodeId!);
    }

    final result = <int>{};
    for (final node in nodes) {
      if (node.isDeleted || node.locationId == null) continue;
      final isAttached = connectedNodeUuids.contains(node.localUuid) ||
          (node.backendId != null && connectedNodeIds.contains(node.backendId));
      if (isAttached) {
        result.add(node.locationId!);
      }
    }
    return result;
  }
}

@Riverpod(keepAlive: true)
class MapSearchQuery extends _$MapSearchQuery {
  Timer? _timer;

  @override
  String build() {
    ref.onDispose(() => _timer?.cancel());
    return '';
  }

  void input(String value) {
    _timer?.cancel();
    if (value.trim().isEmpty) {
      update('');
      return;
    }
    // Paged lists already debounce remote requests. Delay only a costly
    // local pass over many map objects, not a second time for small maps.
    final map = ref.read(mapDataProvider);
    if (map.locations.length + map.boilerHouses.length <= 500) {
      update(value);
      return;
    }
    _timer = Timer(const Duration(milliseconds: 180), () => update(value));
  }

  void update(String query) {
    _timer?.cancel();
    state = query;
  }
}

// Markers and the bottom sheet share these scores even during camera moves.
final mapAddressSearchProvider = Provider((ref) =>
    AddressSearchQuery(ref.watch(mapSearchQueryProvider)));

final mapHouseScoresProvider = Provider((ref) {
  final search = ref.watch(mapAddressSearchProvider);
  if (search.isEmpty) return const <int, double>{};
  final houses = ref.watch(mapDataProvider.select((data) => data.locations));
  final scores = <int, double>{};
  final registry = ref.watch(registryMapProvider);
  for (final house in houses) {
    final score = registry == null ? search.houseScore(house) : search.score(
      house.name, extra: [registry.company(house)],
      identifiers: [house.cadastralNumber, house.fiasHouseGuid, house.gisUniqueNumber],
    );
    if (score > 0) scores[house.id] = score;
  }
  return scores;
});

@Riverpod(keepAlive: true)
class MapFilter extends _$MapFilter {
  @override
  MapFilterState build() {
    // Фильтры секций котельных и типов домов относятся к прежнему режиму.
    ref.watch(currentOrganizationFunctionProvider);
    return MapFilterState();
  }

  void setSection(String? section) => state = state.copyWith(selectedSection: section);
  void setHouseKind(HouseBuildingKind? kind) {
    if (kind != state.houseKind) state = state.copyWith(houseKind: kind);
  }
  void toggleOnlyIncidents() => state = state.copyWith(showOnlyIncidents: !state.showOnlyIncidents);
}

// Only complete local maps use this. Keep camera moves and address edits
// from repeating the same classification pass over the directory.
final localMapHouseKindCountsProvider =
    Provider.autoDispose.family<Map<HouseBuildingKind, int>, int?>((ref, boilerId) {
  final houses = ref.watch(mapDataProvider.select((data) => data.locations));
  final counts = <HouseBuildingKind, int>{};
  for (final house in houses) {
    if (boilerId != null &&
        (house.boilerHouseId != boilerId || house.isOffBalanceFor(isRsoOnly: true))) {
      continue;
    }
    final kind = resolveHouseBuildingKind(house);
    counts[kind] = (counts[kind] ?? 0) + 1;
  }
  return counts;
});

final matchingHouseCountsProvider = FutureProvider.autoDispose
    .family<LocationDirectory?, ({String query, HouseBuildingKind? kind})>((ref, search) async {
  final service = ref.watch(locationServiceProvider);
  watchHouseDirectoryChanges(ref);
  await Future<void>.delayed(const Duration(milliseconds: 300));
  if (!ref.mounted) return null;
  final token = CancelToken();
  ref.onDispose(() => token.cancel());
  return service.directoryCounts(
    query: search.query, houseKind: search.kind, cancelToken: token,
  ).timeout(const Duration(seconds: 12), onTimeout: () {
    token.cancel();
    throw TimeoutException('Не удалось получить количество домов');
  });
}, retry: (_, _) => null);

// An office worker can read the houses of a combined organisation without
// being able to select a boiler. This switches only the directory and its
// filters. The organisation's balance and network rules stay unchanged.
final mapUsesBoilerListProvider = Provider<bool>((ref) {
  if (!ref.watch(currentOrganizationFunctionProvider).hasRso) return false;
  return ref.watch(permissionStateProvider.select((rights) =>
      rights.hasPermission(PermissionKey.boilerHouseRead) ||
      !rights.hasPermission(PermissionKey.savedLocationRead)));
});

@Riverpod(keepAlive: true)
MapDataState filteredMapData(Ref ref) {
  final dataState = ref.watch(mapDataProvider);
  final query = ref.watch(mapSearchQueryProvider).trim().toLowerCase();
  final filter = ref.watch(mapFilterProvider);
  final byBoiler = ref.watch(mapUsesBoilerListProvider);

  var boilerHouses = byBoiler
      ? dataState.boilerHouses.toList()
      : <BoilerHouseResponse>[];
  var locations = dataState.locations;
  if (!byBoiler && filter.houseKind != null) {
    locations = locations.where((h) => resolveHouseBuildingKind(h) == filter.houseKind).toList();
  }

  final boilerScores = <int, double>{};
  // 1. Filter by Query
  if (query.isNotEmpty) {
    // Собираем котельные, у которых хотя бы один дом совпадает с запросом
    // (учитываем нечёткий поиск адреса, УК и кадастровый номер — паритет
    // с фильтром внутри котельной).
    final matchedBhIdsByHouse = <int>{};
    if (byBoiler && dataState.directory != null) {
      final counts = ref.watch(matchingHouseCountsProvider((query: query, kind: null))).asData?.value;
      if (counts != null) matchedBhIdsByHouse.addAll(counts.boilerCounts.keys);
    }
    final houseScores = ref.watch(mapHouseScoresProvider);
    if (byBoiler) {
      for (final loc in locations) {
        final score = houseScores[loc.id];
        final boiler = loc.boilerHouseId;
        if (score != null && boiler != null) {
          matchedBhIdsByHouse.add(boiler);
          if (score > (boilerScores[boiler] ?? 0)) boilerScores[boiler] = score;
        }
      }
      final search = ref.watch(mapAddressSearchProvider);
      boilerHouses = boilerHouses.where((bh) {
        final direct = search.score(bh.address, extra: [bh.siteManager, bh.siteNumber]);
        if (direct > (boilerScores[bh.id] ?? 0)) boilerScores[bh.id] = direct;
        return direct > 0 || matchedBhIdsByHouse.contains(bh.id);
      }).toList();
    }

    // Собрать ID всех найденных котельных, чтобы включить их дома в результат
    final matchedBhIds = boilerHouses.map((bh) => bh.id).toSet();

    locations = locations.where((loc) =>
      houseScores.containsKey(loc.id) ||
      // Включаем дома, принадлежащие найденным котельным (только в РСО-режимах)
      (byBoiler && loc.boilerHouseId != null && matchedBhIds.contains(loc.boilerHouseId))
    ).toList();
  }

  // 2. Filter by Section (только при наличии РСО)
  if (byBoiler && filter.selectedSection != null) {
    boilerHouses = boilerHouses.where((bh) => bh.siteNumber == filter.selectedSection).toList();
  }

  // 3. Filter by Incidents
  if (filter.showOnlyIncidents) {
    boilerHouses = boilerHouses.where((bh) => dataState.boilerHouseIdsWithIncidents.contains(bh.id)).toList();
    locations = locations.where((loc) => dataState.locationIdsWithIncidents.contains(loc.id)).toList();
  }

  // 4. Sort — идентично iOS applyStandardSorting:
  //    1) котельные с активными инцидентами — наверху
  //    2) среди инцидентных: самые новые инциденты первыми
  //    3) по названию (locale-aware)
  //    4) по id как tie-breaker
  final activeIncidents = dataState.incidents.where((inc) => inc.isActiveNow);

  // Вычисляем дату самого свежего инцидента для каждой котельной
  final mostRecentDate = <int, DateTime>{};
  for (final inc in activeIncidents) {
    if (inc.boilerHouseId == null) continue;
    final raw = inc.startedAt ?? inc.createdAt; // плановые имеют startedAt, обычные — createdAt
    if (raw == null) continue;
    final dt = DateTime.tryParse(raw);
    if (dt == null) continue;
    final current = mostRecentDate[inc.boilerHouseId!];
    if (current == null || dt.isAfter(current)) {
      mostRecentDate[inc.boilerHouseId!] = dt;
    }
  }

  boilerHouses.sort((a, b) {
    final aHas = dataState.boilerHouseIdsWithIncidents.contains(a.id);
    final bHas = dataState.boilerHouseIdsWithIncidents.contains(b.id);

    // 1. Инцидентные котельные — наверху
    if (aHas != bHas) return aHas ? -1 : 1;

    // 2. Среди инцидентных: самый свежий инцидент первым (desc)
    if (aHas && bHas) {
      final tA = mostRecentDate[a.id] ?? DateTime(1970);
      final tB = mostRecentDate[b.id] ?? DateTime(1970);
      if (tA != tB) return tB.compareTo(tA); // desc
    }

    if (query.isNotEmpty) {
      final score = (boilerScores[b.id] ?? 0).compareTo(boilerScores[a.id] ?? 0);
      if (score != 0) return score;
    }
    // 3. Локализованное сравнение по названию (кириллица)
    final cmp = a.address.toLowerCase().compareTo(b.address.toLowerCase());
    if (cmp != 0) return cmp;

    // 4. Tie-breaker по id
    return a.id.compareTo(b.id);
  });

  if (!ref.watch(currentOrganizationFunctionProvider).hasRso) {
    return dataState.copyWith(
      boilerHouses: const [],
      locations: locations,
      pipeSegments: const [],
      networkNodes: const [],
      boilerHouseIdsWithIncidents: const {},
      boilerHouseColorStatuses: const {},
      emergencySegmentIds: const {},
      emergencyNodeIds: const {},
    );
  }
  return dataState.copyWith(boilerHouses: boilerHouses, locations: locations);
}

@Riverpod(keepAlive: true)
List<String> mapSections(Ref ref) {
  if (!ref.watch(mapUsesBoilerListProvider)) return const [];
  final dataState = ref.watch(mapDataProvider);
  final sections = dataState.boilerHouses
      .map((bh) => bh.siteNumber)
      .whereType<String>()
      .toSet()
      .toList();
  sections.sort();
  return sections;
}

// flutter_map MapController is managed outside Riverpod since it has its own lifecycle

/// Реактивный поток фотографий дома из Drift (`HousePhotos`).
final housePhotosProvider =
    StreamProvider.autoDispose.family<List<PhotoInfo>, int>((ref, houseId) {
  return ref.watch(syncRepositoryProvider).watchHousePhotos(houseId);
});

/// Реактивный поток фотографий котельной из Drift (`BoilerPhotos`).
final boilerPhotosProvider =
    StreamProvider.autoDispose.family<List<PhotoInfo>, int>((ref, boilerHouseId) {
  return ref.watch(syncRepositoryProvider).watchBoilerPhotos(boilerHouseId);
});

/// Возвращает статус с максимальным приоритетом (`full > partial > normal`).
String maxIncidentColorStatus(String a, String b) {
  const priority = {'normal': 0, 'partial': 1, 'full': 2};
  return (priority[a] ?? 0) >= (priority[b] ?? 0) ? a : b;
}

/// Определяет, относится ли инцидент к теплоснабжению / котлам / теплосети
/// (в отличие от чисто УК-инцидента на доме без отключения ресурсов).
bool isThermalOrSupplyIncident(IncidentResponse inc) {
  return (inc.boilerHouseId != null && inc.boilerHouseId! > 0) ||
      inc.supplyFullyStopped == true ||
      inc.resourceHotWaterStopped == 1 ||
      inc.resourceHeatingStopped == 1 ||
      (inc.inactiveBoilerNumbers?.isNotEmpty ?? false) ||
      inc.boilerStopped ||
      inc.equipmentUnitId != null ||
      inc.pipeSegmentId != null ||
      inc.networkNodeId != null ||
      inc.isTemporaryRepair;
}

/// Признак инцидента теплосети без привязанного дома.
/// Журнал включает такие записи при любой функции организации.
bool isBoilerOnlyIncident(IncidentResponse inc) {
  final hasHouses = (inc.affectedHouseIds?.isNotEmpty ?? false) ||
      (inc.affectedHouseDetails?.isNotEmpty ?? false);
  return !hasHouses && isThermalOrSupplyIncident(inc);
}

/// Вычисляет цветовой статус активного инцидента (`normal` | `partial` | `full`):
/// - `full` (красный): полная остановка подачи, остановка ОБОИХ ресурсов (ГВС + отопление),
///   либо остановка ВСЕХ котлов котельной;
/// - `partial` (оранжевый): остановка части котлов, одного ресурса (ГВС или отопление),
///   либо активный инцидент БЕЗ отключения подачи/ресурсов;
/// - `normal`: закрытый, решённый или ещё не начавшийся запланированный инцидент.
String computeIncidentColorStatus(
  IncidentResponse inc, {
  int? totalBoilersCount,
}) {
  if (!inc.isActiveNow) return 'normal';
  if (inc.supplyFullyStopped == true) return 'full';

  final hotWaterStopped = inc.resourceHotWaterStopped == 1;
  final heatingStopped = inc.resourceHeatingStopped == 1;
  if (hotWaterStopped && heatingStopped) return 'full';

  final stoppedBoilers = inc.inactiveBoilerNumbers?.length ?? 0;
  final effectiveStoppedBoilers =
      stoppedBoilers > 0 ? stoppedBoilers : (inc.boilerStopped ? 1 : 0);
  if (effectiveStoppedBoilers > 0) {
    final total = totalBoilersCount ?? inc.boilerHouse?.totalBoilersCount;
    if (total != null && total > 0) {
      return effectiveStoppedBoilers >= total ? 'full' : 'partial';
    }
    return inc.colorStatus == 'full' ? 'full' : 'partial';
  }

  // Один ресурс остановлен или инцидент без отключения — строго оранжевый (`partial`).
  return 'partial';
}

/// Снимок цветовых статусов и активных маркеров карты по всем активным инцидентам.
class MapIncidentHighlights {
  final Set<int> boilerHouseIdsWithIncidents;
  final Set<int> locationIdsWithIncidents;
  final Map<int, String> boilerHouseColorStatuses;
  final Map<int, String> locationColorStatuses;
  final Set<int> emergencySegmentIds;
  final Map<int, String> emergencySegmentColorStatuses;
  final Set<int> emergencyNodeIds;

  const MapIncidentHighlights({
    required this.boilerHouseIdsWithIncidents,
    required this.locationIdsWithIncidents,
    required this.boilerHouseColorStatuses,
    required this.locationColorStatuses,
    required this.emergencySegmentIds,
    required this.emergencySegmentColorStatuses,
    required this.emergencyNodeIds,
  });
}

/// Единый расчёт подсветки котельных, домов, труб и узлов по активным инцидентам.
/// Гарантирует, что котельная красится в `full` (красный) при аварии / полной остановке
/// и в `partial` (оранжевый) при частичном отключении или инциденте без отключения —
/// как при прямом `inc.boilerHouseId`, так и когда инцидент привязан к участку/узлу
/// теплосети или к домам этой котельной с отключением ресурсов.
MapIncidentHighlights computeMapIncidentHighlights({
  required List<IncidentResponse> incidents,
  required List<BoilerHouseResponse> boilerHouses,
  required List<SavedLocationResponse> locations,
  required List<PipeSegmentModel> pipeSegments,
  required List<NetworkNodeModel> networkNodes,
}) {
  final activeIncidents = incidents.where((inc) => inc.isActiveNow);

  final totalBoilersByBhId = <int, int>{
    for (final bh in boilerHouses)
      if ((bh.totalBoilersCount ?? 0) > 0) bh.id: bh.totalBoilersCount!,
  };
  final locBoilerById = <int, int>{
    for (final loc in locations)
      if (loc.boilerHouseId != null && loc.boilerHouseId! > 0)
        loc.id: loc.boilerHouseId!,
  };
  final segBoilerById = <int, int>{
    for (final s in pipeSegments)
      if (!s.isDeleted &&
          s.backendId != null &&
          s.boilerHouseId != null &&
          s.boilerHouseId! > 0)
        s.backendId!: s.boilerHouseId!,
  };
  final nodeBoilerById = <int, int>{
    for (final n in networkNodes)
      if (!n.isDeleted &&
          n.backendId != null &&
          n.boilerHouseId != null &&
          n.boilerHouseId! > 0)
        n.backendId!: n.boilerHouseId!,
  };

  final bhIds = <int>{};
  final locIds = <int>{};
  final bhColorStatuses = <int, String>{};
  final locColorStatuses = <int, String>{};
  final emergencySegIds = <int>{};
  final emergencySegColors = <int, String>{};
  final emergencyNdIds = <int>{};

  for (final inc in activeIncidents) {
    final incHouseIds = <int>{
      ...?inc.affectedHouseIds,
      if (inc.affectedHouseDetails != null)
        for (final d in inc.affectedHouseDetails!) d.savedLocationId,
    };
    locIds.addAll(incHouseIds);

    final incBhIds = <int>{};
    if (inc.boilerHouseId != null && inc.boilerHouseId! > 0) {
      incBhIds.add(inc.boilerHouseId!);
    }
    if (inc.pipeSegmentId != null) {
      final segBh = segBoilerById[inc.pipeSegmentId!];
      if (segBh != null) incBhIds.add(segBh);
    }
    if (inc.networkNodeId != null) {
      final nodeBh = nodeBoilerById[inc.networkNodeId!];
      if (nodeBh != null) incBhIds.add(nodeBh);
    }
    if (incBhIds.isEmpty && isThermalOrSupplyIncident(inc)) {
      for (final locId in incHouseIds) {
        final locBh = locBoilerById[locId];
        if (locBh != null) incBhIds.add(locBh);
      }
    }

    for (final bhId in incBhIds) {
      final bhStatus = computeIncidentColorStatus(
        inc,
        totalBoilersCount: totalBoilersByBhId[bhId],
      );
      if (bhStatus == 'normal') continue;
      bhIds.add(bhId);
      bhColorStatuses[bhId] = maxIncidentColorStatus(
        bhColorStatuses[bhId] ?? 'normal',
        bhStatus,
      );
    }

    final primaryTotalBoilers = inc.boilerHouseId != null
        ? totalBoilersByBhId[inc.boilerHouseId!]
        : (incBhIds.length == 1 ? totalBoilersByBhId[incBhIds.first] : null);
    final incStatus = computeIncidentColorStatus(
      inc,
      totalBoilersCount: primaryTotalBoilers,
    );
    if (incStatus == 'normal') continue;

    for (final locId in incHouseIds) {
      locColorStatuses[locId] = maxIncidentColorStatus(
        locColorStatuses[locId] ?? 'normal',
        incStatus,
      );
    }
    if (inc.pipeSegmentId != null) {
      emergencySegIds.add(inc.pipeSegmentId!);
      emergencySegColors[inc.pipeSegmentId!] = maxIncidentColorStatus(
        emergencySegColors[inc.pipeSegmentId!] ?? 'normal',
        incStatus,
      );
    }
    if (inc.networkNodeId != null) {
      emergencyNdIds.add(inc.networkNodeId!);
    }
  }

  return MapIncidentHighlights(
    boilerHouseIdsWithIncidents: bhIds,
    locationIdsWithIncidents: locIds,
    boilerHouseColorStatuses: bhColorStatuses,
    locationColorStatuses: locColorStatuses,
    emergencySegmentIds: emergencySegIds,
    emergencySegmentColorStatuses: emergencySegColors,
    emergencyNodeIds: emergencyNdIds,
  );
}
