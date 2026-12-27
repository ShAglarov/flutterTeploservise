import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../database/offline_identity.dart';
import '../providers/connectivity_provider.dart';
import '../services/base_api_service.dart';
import '../services/offline_cache_interceptor.dart';
import '../services/realtime_event_bus.dart';
import '../services/retry_interceptor.dart';
import '../services/tenant_service.dart';

typedef RegistryData = Map<String, dynamic>;

const registryBasisLabels = {
  'license_registry': 'Реестр лицензий',
  'competition': 'По результатам конкурса',
  'temporary_order': 'Временное управление',
  'association': 'ТСЖ, ТСН или кооператив',
};

class RegistryAccess {
  final bool canWrite;
  final Set<String> actions;
  final List<String> territories;
  final int? version;

  RegistryAccess.fromJson(RegistryData row)
    : canWrite = row['can_write'] == true,
      actions = List<String>.from(row['actions'] ?? const []).toSet(),
      territories = List<String>.from(row['territories'] ?? const []),
      version = row['version'] as int?;

  bool allows(String action) =>
      (canWrite || action == 'originals') && actions.contains(action);
  bool source(String key) => switch (key) {
    'gji' || 'docx' || 'license_registry' || 'association' => allows('gji'),
    'admin' || 'competition' || 'temporary_order' => allows('admin'),
    _ => false,
  };
  bool covers(String territory) =>
      territories.isEmpty ||
      territories.any(
        (s) => s.trim().toLowerCase() == territory.trim().toLowerCase(),
      );
  bool get canPublish => allows('publish');
  bool get canImport => allows('gji') || allows('admin');
  // Territory-restricted grants cover individual decisions but the GZhI
  // files themselves always require a regional grant.
  bool get canUploadGji => allows('gji') && territories.isEmpty;
  bool get canUpload => canUploadGji || allows('admin');
  bool get canEditCompanies =>
      version != null && canPublish && allows('details') && territories.isEmpty;
  bool get canAssign => version != null && canPublish && canImport;
  bool canDecideFor(RegistryData house) =>
      canAssign &&
      covers(house['territory'] ?? '') &&
      (!{'conflict', 'basis_review'}.contains(house['status']) ||
          allows('curate'));

  bool sameGrant(RegistryAccess? other) =>
      other != null &&
      version == other.version &&
      canWrite == other.canWrite &&
      actions.length == other.actions.length &&
      actions.containsAll(other.actions) &&
      territories.length == other.territories.length &&
      territories.every(other.territories.contains);
}

// Hold one transport per authenticated scope. A dialog opened before a user or
// organization switch cannot finish its submission under the next identity.
final registryServiceProvider = Provider<RegistryService>((ref) {
  ref.watch(currentOrganizationProvider);
  ref.watch(offlineIdentityProvider);
  final service = RegistryService(ref.watch(dioProvider));
  ref.onDispose(service.close);
  return service;
});

final registryAccessProvider = FutureProvider.autoDispose<RegistryAccess>((
  ref,
) async {
  if (ref.watch(isOfflineProvider)) return RegistryAccess.fromJson({});
  final permissions = ref
      .watch(realtimeEventBusProvider)
      .onEntity('user_permission')
      .listen((_) {
        if (ref.mounted) ref.invalidateSelf();
      });
  ref.onDispose(permissions.cancel);
  final me = await ref.watch(registryServiceProvider).get('/me');
  return RegistryAccess.fromJson(me);
});

// A local link or GIS import can change a detail screen without changing the
// public revision. Coalesce bursts from one import into a single signal.
final _registryUpdates = StreamProvider.autoDispose<List<RealtimeDomainEvent>>(
  (ref) => ref
      .watch(realtimeEventBusProvider)
      .onEntitiesCoalesced(
        {'management_company', 'saved_location', 'system', 'user_permission'},
        readsFromServer: true,
        window: const Duration(milliseconds: 350),
      ),
);

final registryRevisionProvider = FutureProvider.autoDispose<RegistryData>((
  ref,
) async {
  if (ref.watch(isOfflineProvider)) return const {};
  ref.watch(_registryUpdates);
  // A fixed-term assignment can begin or end with no network event.
  final now = DateTime.now().toUtc().add(const Duration(hours: 3));
  final tomorrow = DateTime.utc(now.year, now.month, now.day + 1);
  final midnight = Timer(
    tomorrow.difference(now) + const Duration(seconds: 1),
    () {
      if (ref.mounted) ref.invalidateSelf();
    },
  );
  ref.onDispose(midnight.cancel);
  return ref.watch(registryServiceProvider).get('/version');
});

typedef RegistryRequest = ({
  String route,
  String parameters,
  RegistryService? owner,
});
RegistryRequest registryRequest(
  String route, [
  RegistryData query = const {},
]) => (route: route, parameters: jsonEncode(query), owner: null);

final registryPageProvider = FutureProvider.autoDispose
    .family<RegistryData, RegistryRequest>((ref, request) async {
      if (ref.watch(isOfflineProvider)) {
        throw StateError('Нет связи с сервером');
      }
      final service = ref.watch(registryServiceProvider);
      // An old listener can recompute before its workspace is disposed.
      // Never replay the previous user's directory filters in a new session.
      if (request.owner != null && !identical(request.owner, service)) {
        return const {};
      }
      ref.watch(
        registryAccessProvider.select(
          (v) => (v.value?.version, v.value?.canWrite),
        ),
      );
      ref.watch(_registryUpdates);
      ref.watch(
        registryRevisionProvider.select(
          (v) => (v.value?['revision'], v.value?['date']),
        ),
      );
      final token = CancelToken();
      ref.onDispose(() => token.cancel());
      try {
        final response = await service.get(
          request.route,
          query: jsonDecode(request.parameters),
          token: token,
        );
        if (ref.mounted &&
            request.route == '/imports' &&
            (response['items'] as List? ?? const []).whereType<Map>().any(
              (r) => const {'queued', 'processing'}.contains(r['status']),
            )) {
          final timer = Timer(const Duration(seconds: 5), ref.invalidateSelf);
          ref.onDispose(timer.cancel);
        }
        return response;
      } on DioException catch (e) {
        if (ref.mounted && e.response?.statusCode == 403) {
          ref.invalidate(registryAccessProvider);
        }
        rethrow;
      }
    });

void refreshRegistry(WidgetRef ref) {
  ref.invalidate(registryAccessProvider);
  ref.invalidate(registryRevisionProvider);
  ref.invalidate(registryPageProvider);
}

class RegistryService {
  RegistryService(this._dio);
  final Dio _dio;
  final _scope = CancelToken();
  static const root = '/management-registry';
  void close() => _scope.cancel('Сеанс изменён');

  // Never reuse an operator response from an HTTP snapshot. The map has a
  // separate, tenant-scoped offline projection containing public fields only.
  Options _options({
    String route = '',
    bool write = false,
    bool download = false,
  }) => Options(
    // On Web Dio counts the wait for the first XHR progress event as
    // connection time. A cold map or import preview can exceed 12 seconds.
    connectTimeout:
        kIsWeb &&
            (route == '/changes' ||
                route == '/gis-report' ||
                route.endsWith('/gis-manual') ||
                route.endsWith('/gis-placement') ||
                route == '/houses' ||
                route.startsWith('/houses/') ||
                route == '/organizations' ||
                route.startsWith('/organizations/') ||
                route.endsWith('/preview') ||
                (write && route.startsWith('/imports')))
        ? const Duration(minutes: 3)
        : null,
    responseType: download ? ResponseType.bytes : ResponseType.json,
    extra: {
      offlineNoStoreExtraKey: true,
      offlineSkipFallbackExtraKey: true,
      retrySkipExtraKey: true,
    },
    headers: {
      'Cache-Control': 'no-store',
      if (write) 'Idempotency-Key': const Uuid().v4(),
    },
    sendTimeout: const Duration(minutes: 2),
    receiveTimeout: const Duration(minutes: 4),
  );

  Future<RegistryData> get(
    String route, {
    RegistryData? query,
    CancelToken? token,
  }) async {
    if (_scope.isCancelled) throw StateError('Сеанс изменён');
    final response = await _dio.get<RegistryData>(
      '$root$route',
      queryParameters: query,
      options: _options(route: route),
      cancelToken: token ?? _scope,
    );
    if (_scope.isCancelled) throw StateError('Сеанс изменён');
    return response.data!;
  }

  Future<RegistryData> submit(
    String route,
    RegistryData body,
    RegistryAccess access, {
    MultipartFile? file,
    ProgressCallback? progress,
  }) async {
    if (!access.canWrite || _scope.isCancelled) {
      throw StateError('Право редактирования недоступно');
    }
    final args = {
      ...body,
      if (access.version != null) 'grant_version': access.version,
    };
    final response = await _dio.post<RegistryData>(
      '$root$route',
      data: file == null ? args : FormData.fromMap({...args, 'file': file}),
      options: _options(route: route, write: true),
      cancelToken: _scope,
      onSendProgress: progress,
    );
    if (_scope.isCancelled) throw StateError('Сеанс изменён');
    return response.data!;
  }

  Future<Uint8List> original(int id) async {
    final r = await _dio.get<List<int>>(
      '$root/imports/$id/file',
      options: _options(download: true),
      cancelToken: _scope,
    );
    if (_scope.isCancelled) throw StateError('Сеанс изменён');
    return Uint8List.fromList(r.data!);
  }

  // Reader actions do not publish or edit any registry facts.
  Future<RegistryData> markSubscriptionsRead(int revision) =>
      _readerCommand('/subscriptions/read', {'revision': revision});

  Future<RegistryData> feedback(int id, String message, int revision) =>
      _readerCommand('/houses/$id/feedback', {
        'message': message.trim(),
        'revision': revision,
      });

  Future<RegistryData> subscriptions(
    bool enabled,
    List<int> days,
    List<int> houses,
  ) => _readerCommand('/subscriptions', {
    'enabled': enabled,
    'days': days,
    'house_ids': houses,
  });

  Future<RegistryData> _readerCommand(String route, RegistryData body) async {
    if (_scope.isCancelled) throw StateError('Сеанс изменён');
    final response = await _dio.post<RegistryData>(
      '$root$route',
      data: body,
      options: _options(route: route, write: true),
      cancelToken: _scope,
    );
    if (_scope.isCancelled) throw StateError('Сеанс изменён');
    return response.data ?? {};
  }

  static const xlsxType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  Future<Uint8List> adminTemplate(RegistryAccess rights) {
    if (!rights.allows('admin')) {
      throw StateError('Для шаблона нужен допуск ОМС.');
    }
    return _xlsx('/imports/admin-template');
  }

  Future<Uint8List> exportHouses(RegistryData filters) => _xlsx(
    '/houses/export',
    query: {...filters}
      ..remove('offset')
      ..remove('limit'),
  );

  Future<Uint8List> _xlsx(String route, {RegistryData? query}) async {
    if (_scope.isCancelled) throw StateError('Сеанс изменён');
    final response = await _dio.get<List<int>>(
      '$root$route',
      queryParameters: query,
      options: _options(download: true),
      cancelToken: _scope,
    );
    if (_scope.isCancelled) throw StateError('Сеанс изменён');
    final bytes = response.data;
    final type = response.headers
        .value(Headers.contentTypeHeader)
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    if (type != xlsxType ||
        bytes == null ||
        bytes.length < 4 ||
        bytes[0] != 80 ||
        bytes[1] != 75 ||
        bytes[2] != 3 ||
        bytes[3] != 4) {
      throw const FormatException('Сервер не вернул книгу Excel.');
    }
    return Uint8List.fromList(bytes);
  }

  Future<RegistryData> saveGisManual(int locationId, RegistryData body) =>
      _readerCommand('/locations/$locationId/gis-manual', body);

  Future<RegistryData> saveGisPlacement(int locationId, RegistryData body) =>
      _readerCommand('/locations/$locationId/gis-placement', body);

  Future<RegistryData> houseDuplicates() =>
      get('/house-duplicates', query: const {'all_fields': true});

  Future<RegistryData> classifyHouseDuplicate(
    int locationId,
    int peerId, {
    required String token,
    required bool dismiss,
  }) => _readerCommand('/house-duplicates/$locationId/$peerId/classification', {
    'token': token,
    'dismiss': dismiss,
  });

  String _mergeRoute(int locationId, int? peerId) => peerId == null
      ? '/locations/$locationId/house-merge'
      : '/house-duplicates/$locationId/$peerId';

  Future<RegistryData> houseMergePreview(int locationId, {int? peerId}) =>
      get(_mergeRoute(locationId, peerId), query: const {'all_fields': true});

  // Only send source IDs. The server checks the current tenant, both source
  // records and the preview token before resolving the selected values.
  Future<RegistryData> saveHouseMerge(
    int locationId, {
    required String token,
    required int primaryId,
    required Map<String, int> choices,
    bool undo = false,
    int? peerId,
    bool confirmSameHouse = false,
    bool confirmCadastre = false,
  }) => _readerCommand(_mergeRoute(locationId, peerId), {
    if (peerId != null && !undo) ...{
      'confirm_same_house': confirmSameHouse,
      'confirm_cadastre': confirmCadastre,
    },
    'token': token,
    'primary_id': primaryId,
    'choices': choices,
    'undo': undo,
  });

  // This mapping belongs to the current tenant. The server checks its local
  // saved_location.update permission independently of regional publishing.
  Future<void> linkLocation({
    required int locationId,
    required int? houseId,
    required int revision,
    required String reason,
    bool confirmSameHouse = false,
  }) async {
    if (_scope.isCancelled) throw StateError('Сеанс изменён');
    await _dio.post<RegistryData>(
      '$root/locations/$locationId/registry-link',
      data: {
        'house_id': houseId,
        'revision': revision,
        'reason': reason.trim(),
        if (confirmSameHouse && houseId != null) 'confirm_same_house': true,
      },
      options: _options(write: true),
      cancelToken: _scope,
    );
    if (_scope.isCancelled) throw StateError('Сеанс изменён');
  }
}
