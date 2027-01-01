import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint, mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'access_timings.dart';
import 'background_process_gate.dart';
import 'base_api_service.dart';
import 'offline_auth_vault_service.dart';
import 'offline_cache_interceptor.dart';
import 'retry_interceptor.dart';
import '../models/permission_key.dart';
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

  static final _knownKeys = PermissionKey.allKeys.toSet();

  /// Разрешено ли действие.
  ///
  /// Роль НЕ даёт обхода: матрица прав действует и на администратора — так
  /// же, как на сервере. Раньше здесь стояло `if (isAdmin) return true`, и
  /// у администратора UI показывал всё разрешённым независимо от матрицы:
  /// кнопка была видна, а сервер отвечал 403.
  ///
  /// `isAdmin` остаётся в снэпшоте — он про РОЛЬ (нужен для системных
  /// операций вроде полной очистки данных), но доступ к функциям не даёт.
  bool hasPermission(String key) =>
      isLoaded && _knownKeys.contains(key) && permissions[key] == true;

  /// Изменения требуют загруженной матрицы даже при наличии старых ключей.
  bool allowsAction(String key) => hasPermission(key);

  bool get canRunBoilerSimulation =>
      allowsAction(PermissionKey.equipmentWrite) ||
      allowsAction(PermissionKey.boilerHouseUpdate);

  /// Самостоятельное право на замер смены не открывает сценарии и настройку.
  bool get canSubmitManualMeasurement =>
      canRunBoilerSimulation || allowsAction(PermissionKey.operationLogCreate);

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

// И подтверждение, и сама матрица принадлежат одному сеансу. Смена
// токенов по refresh сохраняет поколение, выход и новый вход меняют его.
final _permissionSessionProvider = Provider((ref) {
  final auth = ref.watch(tokenRefreshCoordinatorProvider);
  void changed() => ref.invalidateSelf();
  auth.sessionChanges.addListener(changed);
  ref.onDispose(() => auth.sessionChanges.removeListener(changed));
  return (
    owner: ref.watch(offlineIdentityProvider),
    tenant: ref.watch(tenantSessionProvider),
    token: auth.generation,
  );
});

final permissionCheckProvider =
    NotifierProvider<PermissionCheckNotifier, PermissionCheck>(PermissionCheckNotifier.new);

class PermissionCheckNotifier extends Notifier<PermissionCheck> {
  @override
  PermissionCheck build() {
    ref.watch(_permissionSessionProvider);
    return PermissionCheck.idle;
  }

  void _set(PermissionCheck value) => state = value;
}

typedef _Session = ({int generation, int tenant, int token, OfflineIdentity owner});
typedef _CheckAttempt = ({_Session session, int gate, Object? denial});

class PermissionStateNotifier extends Notifier<PermissionSnapshot> {
  Future<bool>? _inFlightLoad;
  bool Function()? _savingAccepted;

  /// Положительный ответ уже принят. При смене владельца, отказе или
  /// изменении прав он не может быть основанием даже для новой проверки.
  bool savingAccepted(Future<bool> check) =>
      identical(_inFlightLoad, check) && _savingAccepted?.call() == true;
  Completer<bool>? _expiry;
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
  int _updates = 0;

  @override
  PermissionSnapshot build() {
    ref.watch(_permissionSessionProvider);
    _resetRequests();
    if (ref.read(tokenRefreshCoordinatorProvider).active) {
      final session = _session;
      _cacheLoadFuture = _loadCached(session).whenComplete(() {
        if (_current(session)) _cacheLoadFuture = null;
      });
    }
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

  Future<void> _loadCached(_Session session) async {
    try {
      final service = ref.read(permissionServiceProvider);
      await _writes;
      if (!_current(session)) return;
      final cached = await service.loadCachedPermissions();
      if (!_current(session) || cached == null) return;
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
    final write = ref.read(accessTimingsProvider).start(AccessStep.store);
    return _writes = _writes.then((_) async {
      write.mark(AccessStep.previous);
      if (!_current(session)) return;
      await Future.wait([
        service.saveToCache(snapshot).whenComplete(() => write.mark(AccessStep.settings)),
        if (vault)
          ref.read(offlineAuthVaultProvider).updatePermissions(
            snapshot,
            owner: session.owner,
            current: () => _current(session),
          ).whenComplete(() => write.mark(AccessStep.vault)),
      ]);
    }).whenComplete(() => write.finish()).catchError((Object error) {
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
    if (_loadingFor == attempt && _inFlightLoad != null && _expiry?.isCompleted != true) {
      return _inFlightLoad!;
    }
    _loadingFor = attempt;
    final expiry = _expiry = Completer<bool>();
    final request = Future.any<bool>([
      _doLoadFromServer(attempt, expiry),
      expiry.future,
    ]).whenComplete(() {
      if (!identical(_expiry, expiry)) return;
      _expiry = null;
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

  /// Присоединиться к текущему запросу без нового GET или отмены чужой проверки.
  Future<bool>? pendingVerification() => _inFlightLoad;

  /// Тайм-аут очереди завершает только ожидаемую ею проверку. После
  /// смены сеанса, сети или отказа 403 уже может идти другая проверка.
  void expireVerification(Future<bool> pending) {
    final expiry = _expiry;
    if (identical(_inFlightLoad, pending) && expiry != null && !expiry.isCompleted) {
      expiry.complete(false);
    }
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
      version >= 0 && (version > state.version || (!delta && version == state.version));

  Future<bool> _doLoadFromServer(_CheckAttempt attempt, Completer<bool> expiry) async {
    final session = attempt.session;
    final updates = _updates;
    bool current() => !expiry.isCompleted && identical(_expiry, expiry) &&
        _current(session) && _loadingFor == attempt &&
        ref.read(tokenRefreshCoordinatorProvider).active &&
        (session.owner.user == null || session.owner.org == TenantService.currentOrganizationId) &&
        ref.read(backgroundProcessGateProvider).generation == attempt.gate;
    var confirmed = false;
    final measure = ref.read(accessTimingsProvider).start(AccessStep.permissions);
    try {
      final service = ref.read(permissionServiceProvider);
      final snapshot = await service.loadFromServer();
      measure.mark(AccessStep.request);
      await _cacheLoadFuture;
      measure.mark(AccessStep.initialRead);
      if (!current()) return false;
      // Даже при той же версии HTTP, начатый до WS, мог ещё содержать
      // старую роль или отозванный ключ. Подтвердит только новая проверка.
      if (snapshot != null && _acceptVersion(snapshot.version) &&
          (updates == _updates || snapshot.version > state.version)) {
        _publish(snapshot);
        final accepted = state;
        bool saving() => current() && updates == _updates && identical(state, accepted);
        _savingAccepted = saving;
        try {
          await _persist(accepted);
          measure.mark(AccessStep.store);
        } finally {
          if (identical(_savingAccepted, saving)) _savingAccepted = null;
        }
        confirmed = accepted.isLoaded && _current(session) && identical(state, accepted);
      } else {
        await _writes;
      }
    } on _AccessDenied {
      await _cacheLoadFuture;
      if (!current() || updates != _updates) return false;
      // Явный отказ самого /permissions/me отменяет старую матрицу
      // в обоих хранилищах. Сетевой сбой оставляет офлайн-доступ.
      _publish(PermissionSnapshot(version: state.version, isLoaded: true));
      await _persist(state);
    } catch (e) {
      _permLog('NOTIFIER ERROR: ${e.runtimeType}');
    } finally {
      measure.finish();
    }
    if (!current()) return false;
    _check(confirmed ? PermissionCheck.confirmed : PermissionCheck.failed);
    return confirmed;
  }

  /// Обновление от текущего сокета. Чужое событие не должно даже
  /// инициировать перечитывание профиля. Старый протокол без адресата
  /// пригоден только как сигнал к проверке.
  bool applyServerUpdate(Map<String, dynamic> payload) {
    final owner = ref.read(offlineIdentityProvider);
    if (!ref.read(tokenRefreshCoordinatorProvider).active ||
        owner.user == null || owner.org != TenantService.currentOrganizationId ||
        !matchesPermissionOwner(payload, owner)) {
      return false;
    }
    // В начале сеанса v0 означает, что версия с диска ещё не известна.
    // Доставленная повторно дельта может быть старее локального отзыва.
    final cache = _cacheLoadFuture;
    if (cache != null && !state.isLoaded) {
      final session = _session;
      unawaited(cache.then((_) {
        if (_current(session)) applyServerUpdate(payload);
      }));
      return true;
    }
    final version = payload['version'];
    if (version is int && version < state.version) return false;
    if (payload['user_id'] == null || version is! int || version <= 0) {
      unawaited(verifyAfterDenial(Object()));
      return true;
    }
    // GET мог уже принести ту же версию. Флаг автономной работы живёт
    // отдельно в профиле, его всё равно нужно перечитать.
    if (version == state.version) return true;

    final full = _boolMap(payload['full_permissions']);
    final changes = _boolMap(payload['changes']);
    final admin = payload['is_admin'];
    final role = payload['role'];
    final roleKnown = admin is bool && role is String &&
        role.isNotEmpty && (role.toUpperCase() == 'ADMIN') == admin;
    final contiguous = state.isLoaded && version == state.version + 1;
    // Без полного снимка нельзя пропустить промежуточный отзыв.
    // До ответа GET сохраняем ограничение и нижнюю границу версии.
    final gap = full == null && (!contiguous || changes == null ||
        payload['full_permissions'] != null);
    final complete = !gap && roleKnown && payload.containsKey('organization_id');
    if (complete) {
      applyDelta(changes ?? const {}, full, version, isAdmin: admin);
    } else {
      // Совместимость с предыдущим протоколом. Отзыв применяем сразу,
      // расширять доступ и подтверждать роль может только актуальный GET.
      final retained = <String, bool>{};
      if (!gap) {
        for (final key in state.permissions.keys) {
          final allowed = full != null ? full[key] : changes![key] ?? state.permissions[key];
          retained[key] = state.hasPermission(key) && allowed == true;
        }
      }
      applyDelta(const {}, retained, version, isAdmin: false);
      unawaited(verifyAfterDenial(Object()));
    }
    return true;
  }

  static Map<String, bool>? _boolMap(Object? value) {
    if (value is! Map || value.keys.any((key) => key is! String) ||
        value.values.any((entry) => entry is! bool)) {
      return null;
    }
    return Map<String, bool>.from(value);
  }

  /// Применение дельта-обновления (от WebSocket).
  ///
  /// Версия монотонно растёт на сервере (`user_permissions.version`), поэтому
  /// сообщение со версией НЕ БОЛЬШЕ текущей — это дубль или пришедшее с
  /// опозданием старое обновление. Применять его нельзя: при переподключении
  /// WebSocket сервер может повторно доставить сообщение, и права откатились
  /// бы к состоянию до правки.
  void applyDelta(Map<String, bool> changes, Map<String, bool>? full, int newVersion,
      {bool? isAdmin}) {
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
    _updates++;
    _publish(state.copyWith(
      permissions: Map.unmodifiable(current),
      version: newVersion,
      isAdmin: isAdmin,
      isLoaded: true,
    ));
    unawaited(_persist(state));
  }

  void _resetRequests() {
    _generation++;
    _denial = null;
    _loadingFor = null;
    _expiry = null;
    _inFlightLoad = null;
    _cacheLoadFuture = null;
  }

  void _resetCheck() {
    _resetRequests();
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

/// У прежних серверов могло отсутствовать поле организации.
/// Явное значение, включая null у системной учётки, должно совпадать.
bool matchesPermissionOwner(Map<String, dynamic> data, OfflineIdentity owner) =>
    (!data.containsKey('user_id') ||
        (owner.user != null && data['user_id'] == owner.user)) &&
    (!data.containsKey('organization_id') || data['organization_id'] == owner.org);

class _AccessDenied implements Exception {}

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
    final server = _dio.options.baseUrl;
    final tenant = TenantService.sessionGeneration;
    try {
      final owner = _owner?.call();
      final response = await _dio.get(_endpoint, options: Options(extra: const {
        offlineBypassExtraKey: true,
        offlineNoStoreExtraKey: true,
        offlineSkipFallbackExtraKey: true,
      }));
      if (response.extra[offlineCacheExtraKey] == true || server != _dio.options.baseUrl) {
        return null;
      }
      if (response.statusCode == 403) throw _AccessDenied();

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data as Map<String, dynamic>;
        // Старые серверы не присылали organization_id. Явное несовпадение
        // владельца нельзя принять даже при более новой версии ответа.
        if (tenant != TenantService.sessionGeneration || owner != _owner?.call() ||
            (owner != null && !matchesPermissionOwner(data, owner))) {
          return null;
        }
        final rawPerms = data['permissions'] as Map<String, dynamic>;
        final permissions = rawPerms.map((k, v) => MapEntry(k, v == true));
        final version = data['version'] as int? ?? 0;
        final role = data['role'];
        final isAdmin = data['is_admin'] == true &&
            (role == null || (role is String && role.toUpperCase() == 'ADMIN'));

        final snapshot = PermissionSnapshot(
          permissions: Map.unmodifiable(permissions),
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
    } on _AccessDenied {
      rethrow;
    } on DioException catch (e) {
      if (e.response?.statusCode == 403 && server == _dio.options.baseUrl &&
          tenant == TenantService.sessionGeneration) {
        throw _AccessDenied();
      }
      _permLog('DioException: type=${e.type}, status=${e.response?.statusCode}, msg=${e.message}');
    } catch (e) {
      _permLog('UNEXPECTED: ${e.runtimeType}');
    }
    return null;
  }

  // ─── Кэш (SharedPreferences) ───

  // Экземпляр без источника личности (например, отдельный клиент Dio)
  // изолирован. Он не может читать, записывать или стирать общий кэш.
  String? _localCache;
  ({String server, int? org, int? user})? get _cacheOwner {
    final identity = _owner?.call();
    final org = TenantService.currentOrganizationId;
    if (identity != null && (identity.user == null || identity.org != org)) return null;
    return (
      server: OfflineIdentityNotifier.serverKey(_dio.options.baseUrl),
      org: org,
      user: identity?.user,
    );
  }

  Future<void> saveToCache(PermissionSnapshot snapshot) async {
    try {
      final owner = _cacheOwner;
      if (owner == null || !snapshot.isLoaded) return;
      final json = jsonEncode({
        'server': owner.server,
        'org': owner.org,
        'user': owner.user,
        'permissions': snapshot.permissions,
        'version': snapshot.version,
        'isAdmin': snapshot.isAdmin,
      });
      if (_owner == null) {
        _localCache = json;
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      if (_cacheOwner == owner) await prefs.setString(_cacheKey, json);
    } catch (e) {
      _permLog('saveToCache failed: $e');
    }
  }

  Future<PermissionSnapshot?> loadCachedPermissions() async {
    try {
      final owner = _cacheOwner;
      if (owner == null) return null;
      final raw = _owner == null
          ? _localCache
          : (await SharedPreferences.getInstance()).getString(_cacheKey);
      if (raw == null || _cacheOwner != owner) return null;

      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['server'] != owner.server || !data.containsKey('org') ||
          data['org'] != owner.org || !data.containsKey('user') || data['user'] != owner.user) {
        return null;
      }
      final rawPerms = data['permissions'] as Map<String, dynamic>;
      final permissions = rawPerms.map((k, v) => MapEntry(k, v == true));

      return PermissionSnapshot(
        permissions: Map.unmodifiable(permissions),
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
    if (_owner == null) {
      _localCache = null;
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cacheKey);
    } catch (_) {}
  }
}
