import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/api_models.dart';
import '../database/offline_identity.dart';
import '../utils/app_logger.dart';
import 'permission_service.dart';
import 'secure_storage_service.dart';
import 'user_cache_service.dart';

final offlineAuthVaultProvider = Provider<OfflineAuthVaultService>((ref) {
  final storage = ref.watch(secureStorageServiceProvider);
  return OfflineAuthVaultService(
    read: storage.readSecret,
    write: storage.writeSecret,
    delete: storage.deleteSecret,
  );
});

enum OfflineLoginStatus {
  success,
  noCachedProfile,
  invalidCredentials,
  offlineNotPermitted,
}

class OfflineLoginResult {
  final OfflineLoginStatus status;
  final OfflineAuthVaultEntry? entry;
  final APIUserResponse? user;
  final PermissionSnapshot? permissions;

  const OfflineLoginResult._(
    this.status, {
    this.entry,
    this.user,
    this.permissions,
  });

  factory OfflineLoginResult.success({
    required OfflineAuthVaultEntry entry,
    required APIUserResponse user,
    PermissionSnapshot? permissions,
  }) =>
      OfflineLoginResult._(
        OfflineLoginStatus.success,
        entry: entry,
        user: user,
        permissions: permissions,
      );

  const OfflineLoginResult.noCachedProfile()
      : this._(OfflineLoginStatus.noCachedProfile);

  const OfflineLoginResult.invalidCredentials()
      : this._(OfflineLoginStatus.invalidCredentials);

  const OfflineLoginResult.offlineNotPermitted()
      : this._(OfflineLoginStatus.offlineNotPermitted);
}

class OfflineAuthVaultEntry {
  final String serverBaseUrl;
  final String username;
  final String salt;
  final String passwordHash;
  final String accessToken;
  final String? refreshToken;
  final int? organizationId;
  final String? organizationName;
  final String? organizationFunction;
  final bool isSuperadmin;
  final Map<String, dynamic>? userJson;
  final Map<String, dynamic>? permissionsJson;
  final String updatedAt;

  const OfflineAuthVaultEntry({
    required this.serverBaseUrl,
    required this.username,
    required this.salt,
    required this.passwordHash,
    required this.accessToken,
    this.refreshToken,
    this.organizationId,
    this.organizationName,
    this.organizationFunction,
    this.isSuperadmin = false,
    this.userJson,
    this.permissionsJson,
    required this.updatedAt,
  });

  OfflineAuthVaultEntry copyWith({
    String? salt,
    String? passwordHash,
    String? accessToken,
    String? refreshToken,
    int? organizationId,
    String? organizationName,
    String? organizationFunction,
    bool? isSuperadmin,
    Map<String, dynamic>? userJson,
    Map<String, dynamic>? permissionsJson,
    String? updatedAt,
  }) {
    return OfflineAuthVaultEntry(
      serverBaseUrl: serverBaseUrl,
      username: username,
      salt: salt ?? this.salt,
      passwordHash: passwordHash ?? this.passwordHash,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      organizationId: organizationId ?? this.organizationId,
      organizationName: organizationName ?? this.organizationName,
      organizationFunction: organizationFunction ?? this.organizationFunction,
      isSuperadmin: isSuperadmin ?? this.isSuperadmin,
      userJson: userJson ?? this.userJson,
      permissionsJson: permissionsJson ?? this.permissionsJson,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'serverBaseUrl': serverBaseUrl,
        'username': username,
        'salt': salt,
        'passwordHash': passwordHash,
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'organizationId': organizationId,
        'organizationName': organizationName,
        'organizationFunction': organizationFunction,
        'isSuperadmin': isSuperadmin,
        'userJson': userJson,
        'permissionsJson': permissionsJson,
        'updatedAt': updatedAt,
      };

  factory OfflineAuthVaultEntry.fromJson(Map<String, dynamic> json) {
    return OfflineAuthVaultEntry(
      serverBaseUrl: json['serverBaseUrl'] as String? ?? '',
      username: json['username'] as String? ?? '',
      salt: json['salt'] as String? ?? '',
      passwordHash: json['passwordHash'] as String? ?? '',
      accessToken: json['accessToken'] as String? ?? '',
      refreshToken: json['refreshToken'] as String?,
      organizationId: (json['organizationId'] as num?)?.toInt(),
      organizationName: json['organizationName'] as String?,
      organizationFunction: json['organizationFunction'] as String?,
      isSuperadmin: json['isSuperadmin'] as bool? ?? false,
      userJson: json['userJson'] is Map
          ? Map<String, dynamic>.from(json['userJson'] as Map)
          : null,
      permissionsJson: json['permissionsJson'] is Map
          ? Map<String, dynamic>.from(json['permissionsJson'] as Map)
          : null,
      updatedAt: json['updatedAt'] as String? ?? '',
    );
  }
}

/// Защищённое локальное хранилище верификаторов для офлайн-входа по логину
/// и паролю (Keychain на iOS/macOS, DPAPI на Windows, Keystore на Android).
///
/// Пароль в открытом виде НИКОГДА не сохраняется — хранится только
/// итеративный солёный SHA-256 хэш + профиль и права, подтверждённые сервером.
/// Активному сотруднику доступно чтение по сохранённым правам.
/// Право на автономную запись проверяется отдельно.
class OfflineAuthVaultService {
  static const _vaultKey = 'offline_auth_vault_v1';
  static const _activeKeyStorageKey = 'offline_auth_vault_active_key_v1';
  static const _hashIterations = 2000;

  final Future<String?> Function(String key) _read;
  final Future<void> Function(String key, String value) _write;
  final Future<void> Function(String key) _delete;

  OfflineAuthVaultService({
    required Future<String?> Function(String key) read,
    required Future<void> Function(String key, String value) write,
    required Future<void> Function(String key) delete,
  })  : _read = read,
        _write = write,
        _delete = delete;

  static String normalizeServerUrl(String url) =>
      url.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');

  static String entryKey(String serverBaseUrl, String username) =>
      '${normalizeServerUrl(serverBaseUrl)}|${username.trim().toLowerCase()}';

  static String _generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  static String hashPassword(String password, String salt) {
    final saltBytes = utf8.encode(salt);
    final pwdBytes = utf8.encode(password);
    List<int> digest = sha256.convert([...saltBytes, 0x3A, ...pwdBytes]).bytes;
    for (var i = 1; i < _hashIterations; i++) {
      digest = sha256.convert([...digest, ...saltBytes, ...pwdBytes]).bytes;
    }
    return base64UrlEncode(digest);
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  String? _knownActiveKey;
  bool _activeKeyKnown = false;

  Future<void> _setActiveKey(String? key) async {
    _activeKeyKnown = true;
    _knownActiveKey = key;
    try {
      final write = key == null
          ? _delete(_activeKeyStorageKey)
          : _write(_activeKeyStorageKey, key);
      await write.timeout(const Duration(seconds: 2));
    } catch (_) {
      if (key != null) await _setBlocked(key, true);
    }
  }

  Future<String?> _readActiveKey({bool changing = false}) async {
    try {
      final stored = await _read(_activeKeyStorageKey).timeout(const Duration(seconds: 2));
      if (!_activeKeyKnown || _knownActiveKey == stored) {
        _activeKeyKnown = true;
        return _knownActiveKey = stored;
      }
    } catch (_) {
      // Указатель мог не сохраниться. Не изменяем чужую запись по старому ключу.
    }
    final key = _knownActiveKey;
    if (changing && key != null) await _setBlocked(key, true);
    return null;
  }

  /// null означает, что исходный словарь недоступен и его нельзя заменять.
  /// Создать новый можно только после успешного чтения отсутствующего ключа.
  Future<Map<String, OfflineAuthVaultEntry>?> _loadAll({String? changing}) async {
    try {
      final raw = await _read(_vaultKey).timeout(const Duration(seconds: 2));
      if (raw == null) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((key, value) {
        final entry = OfflineAuthVaultEntry.fromJson(value as Map<String, dynamic>);
        if (entry.serverBaseUrl.isEmpty || entry.username.isEmpty ||
            entryKey(entry.serverBaseUrl, entry.username) != key) {
          throw const FormatException('Некорректная запись автономного входа');
        }
        return MapEntry(key, entry);
      });
    } catch (_) {
      // Не выводим текст FormatException с частями секретов.
      logDebug('⚠️ [OfflineAuthVault] Не удалось прочитать автономные профили');
      if (changing != null) await _setBlocked(changing, true);
      return null;
    }
  }

  Future<bool> _saveAll(Map<String, OfflineAuthVaultEntry> entries) async {
    try {
      final map = entries.map((k, v) => MapEntry(k, v.toJson()));
      final encoded = jsonEncode(map);
      await _write(_vaultKey, encoded).timeout(const Duration(seconds: 2));
      return await _read(_vaultKey).timeout(const Duration(seconds: 2)) == encoded;
    } catch (e) {
      logDebug('⚠️ [OfflineAuthVault] write failed: $e');
      return false;
    }
  }

  // При сбое Keychain/Keystore старую копию нельзя считать актуальной
  // даже после перезапуска. В настройках хранится только признак запрета.
  final _blocked = <String>{};

  String _blockKey(String key) =>
      'offline_login_disabled_${sha256.convert(utf8.encode(key))}';

  Future<void> _setBlocked(String key, bool blocked) async {
    if (blocked) _blocked.add(key);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (blocked) {
        await prefs.setBool(_blockKey(key), true);
      } else {
        await prefs.remove(_blockKey(key));
      }
    } catch (_) {
      // При недоступности настроек остаётся блокировка в памяти.
    }
    if (!blocked) _blocked.remove(key);
  }

  Future<bool> _isBlocked(String key) async {
    if (_blocked.contains(key)) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_blockKey(key)) == true;
    } catch (_) {
      return true;
    }
  }

  Future<bool> loginDisabled(String url, String username, {String? savedPassword}) async {
    final key = entryKey(url, username);
    if (await _isBlocked(key)) return true;
    if (savedPassword == null) return false;
    // Если после смены пароля старый быстрый вход не удалось удалить,
    // он не должен отправить устаревшие данные и после снятия запрета.
    final entries = await _loadAll();
    if (entries == null || await _isBlocked(key)) return true;
    final entry = entries[key];
    return entry != null &&
        !_constantTimeEquals(hashPassword(savedPassword, entry.salt), entry.passwordHash);
  }

  // До запроса запрещаем локальный вход. Это защищает и от остановки
  // приложения между подтверждением и заменой записи в Keychain.
  Future<void> guardCredentialChange({
    required String serverBaseUrl,
    required String username,
    required Future<void> Function() submit,
  }) async {
    final key = entryKey(serverBaseUrl, username);
    final alreadyBlocked = await _isBlocked(key);
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_blockKey(key), true)) {
      throw StateError('Не удалось защитить автономный вход. Повторите попытку.');
    }
    _blocked.add(key);
    try {
      await submit();
    } catch (_) {
      if (!alreadyBlocked) await _setBlocked(key, false);
      rethrow;
    }
  }

  Future<void> _changes = Future.value();

  Future<void> _serialize(Future<void> Function() action) {
    final next = _changes.then((_) => action());
    _changes = next.catchError((Object _) {});
    return next;
  }

  /// Сохраняет (или обновляет) запись после успешного онлайн-входа.
  Future<void> saveOnlineLogin({
    required String serverBaseUrl,
    required String username,
    required String password,
    required String accessToken,
    String? refreshToken,
    int? organizationId,
    String? organizationName,
    String? organizationFunction,
    bool isSuperadmin = false,
  }) => _serialize(() async {
    final key = entryKey(serverBaseUrl, username);
    final entries = await _loadAll(changing: key);
    if (entries == null) {
      await _setActiveKey(null);
      return;
    }
    final previous = await _isBlocked(key) ? null : entries[key];
    final subject = OfflineIdentityNotifier.subject(accessToken);
    final existing = previous != null && previous.organizationId == organizationId &&
        (previous.accessToken == accessToken || (subject != null &&
            OfflineIdentityNotifier.subject(previous.accessToken) == subject)) ? previous : null;
    final salt = _generateSalt();
    final pwdHash = hashPassword(password, salt);

    entries[key] = OfflineAuthVaultEntry(
      serverBaseUrl: normalizeServerUrl(serverBaseUrl),
      username: username.trim(),
      salt: salt,
      passwordHash: pwdHash,
      accessToken: accessToken,
      // Новый вход задаёт пару целиком. updateTokens при ротации
      // существующей сессии по-прежнему допускает только новый access.
      refreshToken: refreshToken?.trim().isNotEmpty == true ? refreshToken : null,
      organizationId: organizationId,
      organizationName: organizationName ?? existing?.organizationName,
      organizationFunction:
          organizationFunction ?? existing?.organizationFunction,
      isSuperadmin: isSuperadmin,
      userJson: existing?.userJson,
      permissionsJson: existing?.permissionsJson,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    final saved = await _saveAll(entries);
    await _setBlocked(key, !saved);
    if (saved) {
      await _setActiveKey(key);
    } else {
      await _setActiveKey(null);
    }
  });

  /// Снимок владельца перед запросом смены пароля или удаления. Имя
  /// остаётся доступным и без кэшированной копии /users/me.
  Future<OfflineAuthVaultEntry?> activeEntry({
    required String serverBaseUrl,
    required int? userId,
    required int? organizationId,
  }) async {
    if (userId == null) return null;
    try {
      await _changes;
      final key = await _readActiveKey();
      if (key == null || await _isBlocked(key)) return null;
      final entry = (await _loadAll())?[key];
      if (entry == null || entryKey(serverBaseUrl, entry.username) != key ||
          entry.organizationId != organizationId) {
        return null;
      }
      final id = OfflineIdentityNotifier.subject(entry.accessToken) ?? entry.userJson?['id'];
      return id == userId ? entry : null;
    } catch (_) {
      return null;
    }
  }

  /// null означает удаление аккаунта. Проверяем владельца и при записи,
  /// чтобы старый ответ не затронул повторно занятое имя.
  Future<void> changeCredentials({
    required String serverBaseUrl,
    required String username,
    required int? userId,
    required int? organizationId,
    String? newPassword,
  }) => _serialize(() async {
    final key = entryKey(serverBaseUrl, username);
    final entries = await _loadAll(changing: key);
    if (entries == null) return;
    final entry = entries[key];
    if (entry != null) {
      final id = OfflineIdentityNotifier.subject(entry.accessToken) ?? entry.userJson?['id'];
      if (entry.organizationId != organizationId ||
          userId == null || id != userId) {
        return;
      }
    }
    await _setBlocked(key, true);
    if (newPassword == null) {
      entries.remove(key);
      if (entry != null) await _saveAll(entries);
      if (await _readActiveKey() == key) await _setActiveKey(null);
      return;
    }
    if (entry == null) return;
    final salt = _generateSalt();
    entries[key] = entry.copyWith(
      salt: salt,
      passwordHash: hashPassword(newPassword, salt),
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    final saved = await _saveAll(entries).timeout(
      const Duration(seconds: 2), onTimeout: () => false,
    );
    if (saved) await _setBlocked(key, false);
  });

  /// Обновляет профиль пользователя (включая `can_edit_offline`, `is_active`,
  /// `is_blocked`, роль) в активной записи vault после свежего `GET /users/me`.
  Future<void> updateUserProfile({
    required String serverBaseUrl,
    required APIUserResponse user,
  }) => _serialize(() async {
    final key = entryKey(serverBaseUrl, user.username);
    if (await _isBlocked(key)) return;
    final entries = await _loadAll(changing: key);
    if (entries == null) return;
    final existing = entries[key];
    if (existing == null) return;
    // Логин мог перейти новому сотруднику до ответа старого /users/me.
    final subject = OfflineIdentityNotifier.subject(existing.accessToken);
    if (subject != null && user.id != subject) return;
    entries[key] = existing.copyWith(
      organizationName: user.organizationName ?? existing.organizationName,
      organizationFunction:
          user.organizationFunction ?? existing.organizationFunction,
      userJson: user.toJson(),
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    if (!await _saveAll(entries)) {
      await _setBlocked(key, true);
      return;
    }
    await _setActiveKey(key);
  });

  /// Обновляет снимок прав активного пользователя в vault.
  Future<void> updatePermissions(
    PermissionSnapshot snapshot, {
    OfflineIdentity? owner,
    bool Function()? current,
  }) => _serialize(() async {
    if (!snapshot.isLoaded) return;
    final activeKey = await _readActiveKey(changing: true);
    if (activeKey == null || activeKey.isEmpty) return;
    if (await _isBlocked(activeKey)) return;
    final entries = await _loadAll(changing: activeKey);
    if (entries == null) return;
    final existing = entries[activeKey];
    if (existing == null || current?.call() == false) return;
    if (owner != null) {
      final subject = OfflineIdentityNotifier.subject(existing.accessToken) ?? existing.userJson?['id'];
      final host = OfflineIdentityNotifier.serverKey(existing.serverBaseUrl);
      if (owner.user == null || subject != owner.user || owner.org != existing.organizationId ||
          !owner.folder.startsWith('${host}_')) {
        return;
      }
    }
    entries[activeKey] = existing.copyWith(
      permissionsJson: {
        'permissions': snapshot.permissions,
        'version': snapshot.version,
        'isAdmin': snapshot.isAdmin,
      },
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    if (!await _saveAll(entries)) await _setBlocked(activeKey, true);
  });

  /// Обновляет токены в активной записи vault (после silent refresh).
  Future<void> updateTokens({
    required String accessToken,
    String? refreshToken,
  }) => _serialize(() async {
    final activeKey = await _readActiveKey(changing: true);
    if (activeKey == null || activeKey.isEmpty) return;
    if (await _isBlocked(activeKey)) return;
    final entries = await _loadAll(changing: activeKey);
    if (entries == null) return;
    final existing = entries[activeKey];
    if (existing == null) return;
    final subject = OfflineIdentityNotifier.subject(existing.accessToken);
    if (subject != null && OfflineIdentityNotifier.subject(accessToken) != subject) {
      return;
    }
    entries[activeKey] = existing.copyWith(
      accessToken: accessToken,
      refreshToken: refreshToken ?? existing.refreshToken,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    if (!await _saveAll(entries)) await _setBlocked(activeKey, true);
  });

  /// Удаляет запись активного пользователя (например, при force_logout / блокировке).
  Future<void> removeActiveEntry() => _serialize(() async {
    final activeKey = await _readActiveKey(changing: true);
    if (activeKey == null || activeKey.isEmpty) return;
    final entries = await _loadAll(changing: activeKey);
    if (entries != null && entries.remove(activeKey) != null && !await _saveAll(entries)) {
      await _setBlocked(activeKey, true);
    }
    await _setActiveKey(null);
  });

  /// Событие или PATCH может прийти перед обрывом связи. Не требуем
  /// следующего GET профиля и не меняем срок его актуальности или права.
  Future<bool> updateOrganizationFunction({
    required String serverBaseUrl,
    required int organizationId,
    required int userId,
    required String function,
    required bool Function() current,
  }) async {
    var saved = true;
    try {
      await _serialize(() async {
        if (!current()) return;
        final key = await _readActiveKey(changing: true);
        if (key == null || !current()) {
          saved = _knownActiveKey == null;
          return;
        }
        final entries = await _loadAll(changing: key);
        if (entries == null || await _isBlocked(key)) {
          saved = false;
          return;
        }
        final entry = entries[key];
        if (entry == null || key != entryKey(serverBaseUrl, entry.username) ||
            entry.organizationId != organizationId ||
            entry.userJson?['id'] != userId || !current()) {
          return;
        }
        entries[key] = entry.copyWith(
          organizationFunction: function,
          userJson: {...entry.userJson!, 'organization_function': function},
        );
        saved = await _saveAll(entries);
        if (!saved) await _setBlocked(key, true);
      });
      return saved;
    } catch (_) {
      return false;
    }
  }

  /// Проверяет логин и пароль без интернета по сохранённому vault.
  Future<OfflineLoginResult> verifyOfflineLogin({
    required String serverBaseUrl,
    required String username,
    required String password,
  }) async {
    final key = entryKey(serverBaseUrl, username);
    if (await _isBlocked(key)) return const OfflineLoginResult.offlineNotPermitted();
    await _changes;
    if (await _isBlocked(key)) return const OfflineLoginResult.offlineNotPermitted();
    final entries = await _loadAll();
    if (entries == null) return const OfflineLoginResult.offlineNotPermitted();
    final entry = entries[key];
    if (entry == null || entry.salt.isEmpty || entry.passwordHash.isEmpty) {
      return const OfflineLoginResult.noCachedProfile();
    }

    final candidateHash = hashPassword(password, entry.salt);
    if (!_constantTimeEquals(candidateHash, entry.passwordHash)) {
      return const OfflineLoginResult.invalidCredentials();
    }

    APIUserResponse? user;
    if (entry.userJson != null) {
      try {
        user = APIUserResponse.fromJson(entry.userJson!);
      } catch (e) {
        logDebug('⚠️ [OfflineAuthVault] invalid userJson: $e');
      }
    }

    final subject = OfflineIdentityNotifier.subject(entry.accessToken);
    if (user != null &&
        (user.username.trim().toLowerCase() != username.trim().toLowerCase() ||
            (subject != null && user.id != subject))) {
      user = null;
    }

    if (user == null) {
      return const OfflineLoginResult.noCachedProfile();
    }

    if (!UserCacheService.canUseOfflineRead(user) || (user.organizationId != null && user.organizationId != entry.organizationId)) {
      return const OfflineLoginResult.offlineNotPermitted();
    }

    PermissionSnapshot? perms;
    final rawPermsMap = entry.permissionsJson;
    if (rawPermsMap != null) {
      final permsData = rawPermsMap['permissions'];
      if (permsData is Map) {
        perms = PermissionSnapshot(
          permissions: permsData.map((k, v) => MapEntry(k.toString(), v == true)),
          version: (rawPermsMap['version'] as num?)?.toInt() ?? 0,
          isLoaded: true,
          isAdmin: rawPermsMap['isAdmin'] as bool? ?? false,
        );
      }
    }

    await _setActiveKey(key);
    return OfflineLoginResult.success(
      entry: entry,
      user: user,
      permissions: perms,
    );
  }
}
