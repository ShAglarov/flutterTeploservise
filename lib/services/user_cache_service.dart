import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/api_models.dart';
import '../models/user_role.dart';
import 'tenant_service.dart';
import '../database/offline_identity.dart';
import '../utils/constants.dart';
import '../utils/app_logger.dart';

/// Кэш профиля текущего пользователя (GET /users/me).
///
/// OFFLINE: без него `currentUserProvider` падал при отсутствии сети,
/// `canEditOfflineProvider` получал `null` и возвращал false — то есть
/// offline-запись запрещалась ровно тогда, когда она нужна. Профиль
/// сохраняется при каждом успешном ответе сервера и отдаётся, когда
/// сервер недоступен.
///
/// Привязан к сессии: очищается при выходе и перед новым входом, чтобы
/// следующий пользователь на этом устройстве не получил чужой профиль
/// (а с ним — чужое право работать без сети).
class UserCacheService {
  static ({String server, APIUserResponse user})? _current;
  static int _revision = 0;
  static Future<void>? _pendingWrite;
  static const _serverKey = 'cached_user_server_v1';
  static const _cacheKey = 'cached_current_user_v1';
  static const _savedAtKey = 'cached_current_user_saved_at_v1';

  static String get _server =>
      OfflineIdentityNotifier.serverKey(AppConstants.baseUrl);

  static APIUserResponse? get current {
    final entry = _current;
    return entry != null && entry.server == _server ? entry.user : null;
  }

  // У платформы уже может быть незавершённая запись предыдущего сеанса.
  // Дожидаемся её даже после смены адреса, чтобы старый JSON не попал
  // на диск последним под меткой нового сервера.
  static Future<void> _persist(
    int revision,
    Future<void> Function(SharedPreferences prefs) write,
  ) async {
    final previous = _pendingWrite;
    Future<void> run() async {
      try {
        if (previous != null) await previous;
        final prefs = await SharedPreferences.getInstance();
        if (revision == _revision) await write(prefs);
      } catch (e) {
        logDebug('⚠️ [UserCache] write failed: ${e.runtimeType}');
      }
    }

    final pending = _pendingWrite = run();
    await pending;
    if (identical(_pendingWrite, pending)) _pendingWrite = null;
  }

  static Future<void> preload() async {
    final server = _server;
    final revision = _revision;
    if (_pendingWrite != null) await _pendingWrite;
    final prefs = await SharedPreferences.getInstance();
    if (!prefs.containsKey('offline_legacy_server')) {
      await prefs.setString('offline_legacy_server', server);
    }
    if (revision != _revision || server != _server) return;
    final user = _read(prefs, server)?.user;
    _current = user == null ? null : (server: server, user: user);
  }

  static Future<void> saveUser(APIUserResponse user) async {
    // Адрес фиксируем до первого await. После смены сервера числовые
    // идентификаторы сотрудника и организации могут полностью совпасть.
    final server = _server;
    final revision = ++_revision;
    _current = (server: server, user: user);
    await _persist(revision, (prefs) async {
      // Старый клиент проверяет только внешний ключ. До замены JSON
      // закрываем чтение для всех адресов, в том числе при откате версии.
      if (!await prefs.setString(_serverKey, 'pending') ||
          revision != _revision) {
        return;
      }
      final savedAt = DateTime.now().toIso8601String();
      final body = jsonEncode({
        ...user.toJson(),
        _serverKey: server,
        _savedAtKey: savedAt,
      });
      if (!await prefs.setString(_cacheKey, body) || revision != _revision) return;
      if (!await prefs.setString(_savedAtKey, savedAt) ||
          revision != _revision) {
        return;
      }
      if (!await prefs.setString(_serverKey, server) && revision == _revision) {
        // SharedPreferences обновляет память даже при отказе платформы.
        await prefs.setString(_serverKey, 'pending');
      }
    });
  }

  static ({APIUserResponse user, DateTime? savedAt})? _read(
    SharedPreferences prefs,
    String server,
  ) {
    try {
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final host = prefs.getString(_serverKey);
      final savedAt = prefs.getString(_savedAtKey);
      if (data.containsKey(_serverKey) || data.containsKey(_savedAtKey)) {
        // Отдельные ключи нужны и для совместимости, и для обнаружения
        // неполной записи. Несогласованный профиль не даёт прав офлайн.
        if (host != server || data[_serverKey] != server ||
            savedAt == null || data[_savedAtKey] != savedAt) {
          return null;
        }
      } else if ((host ?? prefs.getString('offline_legacy_server')) != server) {
        return null;
      }
      return (
        user: APIUserResponse.fromJson(data),
        savedAt: savedAt == null ? null : DateTime.tryParse(savedAt),
      );
    } catch (e) {
      logDebug('⚠️ [UserCache] read failed: ${e.runtimeType}');
      return null;
    }
  }

  static Future<({APIUserResponse user, DateTime? savedAt})?> _load() async {
    final server = _server;
    final revision = _revision;
    try {
      if (_pendingWrite != null) await _pendingWrite;
      final prefs = await SharedPreferences.getInstance();
      if (revision != _revision || server != _server) return null;
      return _read(prefs, server);
    } catch (e) {
      logDebug('⚠️ [UserCache] read failed: ${e.runtimeType}');
      return null;
    }
  }

  static Future<APIUserResponse?> getCachedUser() async => (await _load())?.user;

  /// Когда профиль последний раз подтверждался сервером.
  static Future<DateTime?> getSavedAt() async => (await _load())?.savedAt;

  static Future<void> clear() async {
    final revision = ++_revision;
    _current = null;
    await _persist(revision, (prefs) async {
      if (!await prefs.remove(_cacheKey) || revision != _revision) return;
      await Future.wait([prefs.remove(_serverKey), prefs.remove(_savedAtKey)]);
    });
  }

  static bool canUseOfflineRead(APIUserResponse? user) =>
      user != null && user.isActive && user.isBlocked != true && user.isDeleted != true;

  static bool hasOfflineAccess(APIUserResponse? user) =>
      canUseOfflineRead(user) &&
      (TenantService.isSuperadmin || user!.role == UserRole.admin || user.canEditOffline);
}
