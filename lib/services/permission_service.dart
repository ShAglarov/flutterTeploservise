import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint, mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'background_process_gate.dart';
import 'base_api_service.dart';
import 'offline_auth_vault_service.dart';
import 'offline_cache_interceptor.dart';
import 'retry_interceptor.dart';
import '../models/permission_key.dart';
import 'user_cache_service.dart';
import 'tenant_service.dart';
import '../database/offline_identity.dart';
import '../utils/app_logger.dart';

/// Riverpod provider for [PermissionService].
/// Автоматически пересоздаётся при смене Dio (смена сервера).
final permissionServiceProvider = Provider<PermissionService>((ref) {
  ref.keepAlive();
  final dio = ref.watch(dioProvider);
  return PermissionService(dio, owner: () => ref.read(offlineIdentityProvider));
});

/// Reactive state: текущий снэпшот прав пользователя.
/// Все виджеты подписываются через `ref.watch(permissionStateProvider)`.
final permissionStateProvider = NotifierProvider<PermissionStateNotifier, PermissionSnapshot>(
  PermissionStateNotifier.new,
);

// ─────────────────────────────────────────────
// Модель снэпшота
// ─────────────────────────────────────────────

/// Иммутабельный снэпшот прав пользователя.
class PermissionSnapshot {
  final Map<String, bool> permissions;
  final int version;
  final bool isLoaded;
  final bool isAdmin;

  const PermissionSnapshot({
    this.permissions = const {},
    this.version = 0,
    this.isLoaded = false,
    this.isAdmin = false,
  });

  /// Разрешено ли действие.
  ///
  /// Роль НЕ даёт обхода: матрица прав действует и на администратора — так
  /// же, как на сервере. Раньше здесь стояло `if (isAdmin) return true`, и
  /// у администратора UI показывал всё разрешённым независимо от матрицы:
  /// кнопка была видна, а сервер отвечал 403.
  ///
  /// `isAdmin` остаётся в снэпшоте — он про РОЛЬ (нужен для системных
  /// операций вроде полной очистки данных), но доступ к функциям не даёт.
  bool hasPermission(String key) => permissions[key] ?? false;

  /// Изменения требуют загруженной матрицы даже при наличии старых ключей.
  bool allowsAction(String key) => isLoaded && hasPermission(key);

  bool get canRunBoilerSimulation =>
      allowsAction(PermissionKey.equipmentWrite) ||
      allowsAction(PermissionKey.boilerHouseUpdate);

  /// Старое полномочие банковской сверки действует только в режиме УК.
  bool canReviewQrPayments({required bool hasUk}) =>
      hasPermission(PermissionKey.accountCreate) &&
      (hasPermission(PermissionKey.qrPaymentsReconcile) ||
          (hasUk && hasPermission(PermissionKey.financeReconcile)));

  bool get hasReportAccess =>
      hasPermission(PermissionKey.reportRead) ||
      hasPermission(PermissionKey.analyticsRead) ||
      hasPermission(PermissionKey.accountRead);

  bool get canSearchAiRecords =>
      isLoaded &&
      (permissions[PermissionKey.pulseSearchRead] ??
          (isAdmin && hasPermission(PermissionKey.scopeAllObjects)));

  /// The original /direct and /query routes are restricted to administrators.
  bool get canSearchLegacyAiRecords =>
      canSearchAiRecords && isAdmin && hasPermission(PermissionKey.scopeAllObjects);

  PermissionSnapshot copyWith({
    Map<String, bool>? permissions,
    int? version,
    bool? isLoaded,
    bool? isAdmin,
  }) {
    return PermissionSnapshot(
      permissions: permissions ?? this.permissions,
      version: version ?? this.version,
      isLoaded: isLoaded ?? this.isLoaded,
      isAdmin: isAdmin ?? this.isAdmin,
    );
  }
}

// ─────────────────────────────────────────────
// Notifier (реактивный стейт, Riverpod 3.x)
// ─────────────────────────────────────────────

/// Отдельно от снимка. Повторный ответ может подтвердить ровно те же права.
enum PermissionCheck { idle, checking, confirmed, failed }

final permissionCheckProvider =
    NotifierProvider<PermissionCheckNotifier, PermissionCheck>(PermissionCheckNotifier.new);

class PermissionCheckNotifier extends Notifier<PermissionCheck> {
  @override
  PermissionCheck build() {
    ref.watch(offlineIdentityProvider);
    ref.watch(tenantSessionProvider);
    return PermissionCheck.idle;
  }

  void _set(PermissionCheck value) => state = value;
}

typedef _Session = ({int generation, int tenant, int token, OfflineIdentity owner});
typedef _CheckAttempt = ({_Session session, int gate, Object? denial});

class PermissionStateNotifier extends Notifier<PermissionSnapshot> {
  Future<bool>? _inFlightLoad;
  _CheckAttempt? _loadingFor;
  Object? _denial;
  Future<void> _writes = Future.value();

  _Session get _session => (
    generation: _generation,
    tenant: TenantService.sessionGeneration,
    token: ref.read(tokenRefreshCoordinatorProvider).generation,
    owner: ref.read(offlineIdentityProvider),
  );

  bool _current(_Session session) => ref.mounted && session == _session;

  void _check(PermissionCheck value) =>
      ref.read(permissionCheckProvider.notifier)._set(value);

  Future<void>? _cacheLoadFuture;
  int _generation = 0;

  @override
  PermissionSnapshot build() {
    // Загружаем кэшированные права при инициализации
    _cacheLoadFuture = _loadCached();
    return const PermissionSnapshot();
  }

  // Unchanged grants keep the original object. Editors and incident dialogs
  // use its identity to discard sensitive state on real access changes.
  void _publish(PermissionSnapshot next) {
    final current = state;
    if (current.isLoaded == next.isLoaded &&
        current.isAdmin == next.isAdmin &&
        current.version == next.version &&
        mapEquals(current.permissions, next.permissions)) {
      return;
    }
    state = next;
  }

  Future<void> _loadCached() async {
    final generation = _generation;
    try {
      final service = ref.read(permissionServiceProvider);
      final cached = await service.loadCachedPermissions();
      if (!ref.mounted || generation != _generation || cached == null) return;
      // Кэш читается асинхронно и может прийти ПОСЛЕ ответа сервера. Тогда
      // применять его нельзя: вернули бы старые права поверх свежих.
      if (state.isLoaded) return;
      _publish(cached);
    } catch (_) {
      // В изолированных unit-тестах или при недоступном хранилище кэш прав
      // может быть недоступен — не роняем необработанным Future.
    }
  }

  /// Wait for local disk only. A network check must never block startup.
  Future<void> restoreCached() async {
    await _cacheLoadFuture;
  }

  /// Гарантирует, что права загружены (либо с сервера, либо из кэша),
  /// прежде чем фоновый прогрев кэша начнёт проверять `hasPermission(...)`.
  Future<void> ensureLoaded() async {
    if (_inFlightLoad != null) {
      await _inFlightLoad;
      if (state.isLoaded) return;
    }
    if (_cacheLoadFuture != null) {
      await _cacheLoadFuture;
    }
    if (!state.isLoaded) {
      await loadFromServer();
    }
  }

  // Одна последовательность записи для HTTP, WS и очистки. Владелец
  // фиксируется до ожидания, чтобы не записать права в следующий профиль.
  Future<void> _persist(PermissionSnapshot snapshot, {bool vault = true}) {
    final session = _session;
    final service = ref.read(permissionServiceProvider);
    return _writes = _writes.then((_) async {
      if (!_current(session)) return;
      await Future.wait([
        service.saveToCache(snapshot),
        if (vault)
          ref.read(offlineAuthVaultProvider).updatePermissions(
            snapshot,
            owner: session.owner,
            current: () => _current(session),
          ),
      ]);
    }).catchError((Object error) {
      _permLog('Ошибка записи прав: ${error.runtimeType}');
    });
  }

  /// Автономный вход начинает свой сеанс без сетевого подтверждения.
  Future<void> restoreSnapshot(PermissionSnapshot snapshot) async {
    _resetCheck();
    _publish(snapshot);
    await _persist(snapshot, vault: false);
  }

  Future<void> loadFromServer() async {
    await verifyFromServer();
  }

  /// Ответ, запрошенный до 403, не подтверждает доступ после отказа.
  /// Новый маркер от шины отделяет его от запроса обоих подписчиков.
  Future<bool> verifyAfterDenial(Object notice) {
    _denial = notice;
    return verifyFromServer();
  }

  /// Кэш и запоздалая версия не подтверждают актуальность прав.
  Future<bool> verifyFromServer() {
    final gate = ref.read(backgroundProcessGateProvider);
    final attempt = (session: _session, gate: gate.generation, denial: _denial);
    if (_loadingFor == attempt && _inFlightLoad != null) return _inFlightLoad!;
    _loadingFor = attempt;
    final request = _doLoadFromServer(attempt).whenComplete(() {
      if (_loadingFor != attempt) return;
      _inFlightLoad = null;
      if (_current(attempt.session) && ref.read(permissionCheckProvider) == PermissionCheck.checking) {
        // Например, во время запроса пропала сеть. Не оставлять журнал
        // в бесконечном ожидании, если новой проверки ещё нет.
        _check(PermissionCheck.failed);
      }
    });
    _inFlightLoad = request;
    _check(PermissionCheck.checking);
    return request;
  }

  /// HTTP, запущенный до получения изменения, мог ещё не видеть правку.
  /// Догрузке нужен снимок, запрошенный уже после события.
  Future<bool> verifyAfterChange() async {
    final session = _session;
    final gate = ref.read(backgroundProcessGateProvider);
    final generation = gate.generation;
    final previous = _inFlightLoad;
    if (previous != null) await previous;
    if (!_current(session) || generation != gate.generation) return false;
    return verifyFromServer();
  }

  bool _acceptVersion(int version, {bool delta = false}) =>
      version >= 0 && (state.version == 0 ||
          version > state.version || (!delta && version == state.version));

  Future<bool> _doLoadFromServer(_CheckAttempt attempt) async {
    final session = attempt.session;
    bool current() => _current(session) && _loadingFor == attempt &&
        ref.read(backgroundProcessGateProvider).generation == attempt.gate;
    var confirmed = false;
    try {
      final service = ref.read(permissionServiceProvider);
      final snapshot = await service.loadFromServer();
      await _cacheLoadFuture;
      if (!current()) return false;
      if (snapshot != null && _acceptVersion(snapshot.version)) {
        _publish(snapshot);
        final accepted = state;
        await _persist(accepted);
        confirmed = accepted.isLoaded && _current(session) && identical(state, accepted);
      } else {
        await _writes;
      }
    } catch (e) {
      _permLog('NOTIFIER ERROR: ${e.runtimeType}');
    }
    if (!current()) return false;
    _check(confirmed ? PermissionCheck.confirmed : PermissionCheck.failed);
    return confirmed;
  }

  /// Применение дельта-обновления (от WebSocket).
  ///
  /// Версия монотонно растёт на сервере (`user_permissions.version`), поэтому
  /// сообщение со версией НЕ БОЛЬШЕ текущей — это дубль или пришедшее с
  /// опозданием старое обновление. Применять его нельзя: при переподключении
  /// WebSocket сервер может повторно доставить сообщение, и права откатились
  /// бы к состоянию до правки.
  void applyDelta(Map<String, bool> changes, Map<String, bool>? full, int newVersion) {
    if (!_acceptVersion(newVersion, delta: true)) {
      _permLog(
        'Пропущена устаревшая дельта: v$newVersion <= текущая v${state.version}',
      );
      return;
    }

    final current = Map<String, bool>.from(state.permissions);
    if (full != null) {
      // Полный снимок авторитетнее: он закрывает расхождения, если какая-то
      // дельта до нас не дошла.
      current
        ..clear()
        ..addAll(full);
    } else {
      current.addAll(changes);
    }
    _publish(state.copyWith(
      permissions: current,
      version: newVersion,
      isLoaded: true,
    ));
    unawaited(_persist(state));
  }

  void _resetCheck() {
    _generation++;
    _denial = null;
    _loadingFor = null;
    _inFlightLoad = null;
    _cacheLoadFuture = null;
    _check(PermissionCheck.idle);
  }

  /// Сброс при логауте.
  Future<void> clear() {
    _resetCheck();
    final service = ref.read(permissionServiceProvider);
    state = const PermissionSnapshot();
    return _writes = _writes.then((_) => service.clearCache());
  }
}


// ─────────────────────────────────────────────
// Сервис (сеть + кэш)
// ─────────────────────────────────────────────

void _permLog(String msg) {
  logDebug('🔐 [Permissions] $msg');
}

class PermissionService {
  final Dio _dio;

  static const _cacheKey = 'permission_cache_v1';
  static const _endpoint = '/permissions/me';

  /// Токен к запросу подставляет `AuthInterceptor` внутри Dio. Своего
  /// обращения к хранилищу здесь нет намеренно: раньше `loadFromServer()`
  /// сам читал `getAccessToken()` и при null молча возвращал null, не
  /// отправив запрос вовсе.
  PermissionService(this._dio, {OfflineIdentity Function()? owner}) : _owner = owner;
  final OfflineIdentity Function()? _owner;

  /// Загружает права с сервера: GET /permissions/me
  Future<PermissionSnapshot?> loadFromServer() async {
    _permLog('loadFromServer START, baseUrl=${_dio.options.baseUrl}');
    try {
      final response = await _dio.get(_endpoint, options: Options(extra: const {
        offlineNoStoreExtraKey: true,
        offlineSkipFallbackExtraKey: true,
      }));
      if (response.extra[offlineCacheExtraKey] == true) return null;

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data as Map<String, dynamic>;
        final rawPerms = data['permissions'] as Map<String, dynamic>;
        final permissions = rawPerms.map((k, v) => MapEntry(k, v == true));
        final version = data['version'] as int? ?? 0;
        final isAdmin = data['is_admin'] as bool? ?? false;

        final snapshot = PermissionSnapshot(
          permissions: permissions,
          version: version,
          isLoaded: true,
          isAdmin: isAdmin,
        );

        _permLog('OK: ${permissions.length} perms, v$version, admin=$isAdmin');
        if (!permissions.containsKey('heating_network.read') &&
            !permissions.containsKey('heating_network.write')) {
          final warn =
              '⚠️ [Permissions] Бэкенд (${_dio.options.baseUrl}) не вернул ключи '
              'heating_network.read/write — требуется обновление бэкенда и миграция 202612110001.';
          debugPrint(warn);
          _permLog(warn);
        }
        return snapshot;
      } else {
        _permLog('Bad response: status=${response.statusCode}');
      }
    } on DioException catch (e) {
      _permLog('DioException: type=${e.type}, status=${e.response?.statusCode}, msg=${e.message}');
    } catch (e) {
      _permLog('UNEXPECTED: $e');
    }
    return null;
  }

  // ─── Кэш (SharedPreferences) ───

  Future<void> saveToCache(PermissionSnapshot snapshot) async {
    try {
      final json = jsonEncode({
        'server': OfflineIdentityNotifier.serverKey(_dio.options.baseUrl),
        'org': TenantService.currentOrganizationId,
        'user': _owner?.call().user ?? UserCacheService.current?.id,
        'permissions': snapshot.permissions,
        'version': snapshot.version,
        'isAdmin': snapshot.isAdmin,
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, json);
    } catch (e) {
      _permLog('saveToCache failed: $e');
    }
  }

  Future<PermissionSnapshot?> loadCachedPermissions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return null;

      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data.containsKey('server') &&
          (data['server'] != OfflineIdentityNotifier.serverKey(_dio.options.baseUrl) ||
           data['org'] != TenantService.currentOrganizationId ||
           (data['user'] != null && data['user'] != (_owner?.call().user ?? UserCacheService.current?.id)))) {
        return null;
      }
      final rawPerms = data['permissions'] as Map<String, dynamic>? ?? {};
      final permissions = rawPerms.map((k, v) => MapEntry(k, v == true));

      return PermissionSnapshot(
        permissions: permissions,
        version: data['version'] as int? ?? 0,
        isLoaded: true,
        isAdmin: data['isAdmin'] as bool? ?? false,
      );
    } catch (e) {
      _permLog('loadCachedPermissions failed: $e');
      return null;
    }
  }

  Future<void> clearCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cacheKey);
    } catch (_) {}
  }
}
