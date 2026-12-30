import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/offline_identity.dart';
import '../utils/constants.dart';
import '../utils/app_logger.dart';

const String _deviceIdKey = 'device_unique_id';
const String _matcherDadataApiKey = 'address_matcher_dadata_api_key';
const String _matcherDadataSecretKey = 'address_matcher_dadata_secret_key';
const String _matcherDadataModeKey = 'address_matcher_dadata_mode';
const String _matcherLlmApiKey = 'address_matcher_llm_api_key';
const String _matcherLlmBaseUrlKey = 'address_matcher_llm_base_url';
const String _matcherLlmModelKey = 'address_matcher_llm_model';
const String _matcherMaxCallsKey = 'address_matcher_max_api_calls';
const String _matcherAiConsentLlmKey = 'address_matcher_ai_consent_llm_v1';
const String _matcherAiConsentDadataKey = 'address_matcher_ai_consent_dadata_v1';

/// Локально сохранённые в Keychain/Keystore ключи и параметры API для модуля «Сравнение адресов».
class AddressMatcherApiCredentials {
  final String dadataApiKey;
  final String dadataSecretKey;
  final String dadataMode; // 'clean' | 'suggest'
  final String llmApiKey;
  final String llmBaseUrl;
  final String llmModel;
  final String maxApiCalls;

  const AddressMatcherApiCredentials({
    this.dadataApiKey = '',
    this.dadataSecretKey = '',
    this.dadataMode = 'clean',
    this.llmApiKey = '',
    this.llmBaseUrl = '',
    this.llmModel = '',
    this.maxApiCalls = '200',
  });

  bool get hasDaDataKey => dadataApiKey.trim().isNotEmpty;
  bool get hasLlmKey => llmApiKey.trim().isNotEmpty;
  bool get hasLlmBaseUrl => llmBaseUrl.trim().isNotEmpty;
  bool get hasLlmModel => llmModel.trim().isNotEmpty;
}

/// Единый экземпляр `FlutterSecureStorage` для всего приложения.
const FlutterSecureStorage appSecureStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(),
  iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  mOptions: MacOsOptions(accessibility: KeychainAccessibility.first_unlock),
);

final secureStorageServiceProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService(
    matcherOwner: () => ref.read(offlineIdentityProvider).folder,
  );
});

class SecureStorageService {
  final FlutterSecureStorage _storage = appSecureStorage;

  SecureStorageService({String Function()? matcherOwner})
      : _matcherOwner = matcherOwner ?? (() => OfflineIdentityNotifier.attachmentScope);

  final String Function() _matcherOwner;

  /// Сквозной write-through кэш в памяти инстанса: исключает повторное чтение
  /// `flutter_secure_storage.dat` / Keychain на каждый HTTP-запрос и защищает
  /// токены от транзиентных ошибок файловой системы Windows DPAPI.
  final Map<String, String?> _memCache = <String, String?>{};
  int _seenEpoch = _globalClearEpoch;
  String _tokenServer = AppConstants.baseUrl;

  static int _globalClearEpoch = 0;
  static Future<void> _serialTail = Future<void>.value();

  /// Глобальная FIFO-очередь для ВСЕХ обращений к `FlutterSecureStorage` в процессе.
  ///
  /// На Windows `DpapiJsonFileMapStorage` читает и перезаписывает один файл
  /// `flutter_secure_storage.dat` без файловых блокировок и при параллельном
  /// `read()` во время `writeAsBytes()` получает `WindowsException` в
  /// `CryptUnprotectData` и удаляет весь файл (`await file.delete()`), стирая токены.
  static Future<T> synchronized<T>(Future<T> Function() action) {
    final prev = _serialTail;
    final gate = Completer<void>();
    _serialTail = gate.future;
    return prev.then((_) => action()).whenComplete(() {
      if (!gate.isCompleted) gate.complete();
    });
  }

  /// Для цикла чтение → изменение → запись только отсутствие ключа
  /// означает пустое хранилище. Ошибку платформы обязан обработать вызывающий.
  static Future<String?> readRawStrict(String key) =>
      synchronized(() => appSecureStorage.read(key: key));

  // Для выбора сервера нельзя считать пропущенную запись успешной или
  // подменять ошибку чтения отсутствием ключа.
  static Future<String?> _readVerified(String key) async {
    final value = await appSecureStorage.read(key: key);
    if (value == null && await appSecureStorage.containsKey(key: key)) {
      throw StateError('Не удалось прочитать настройку');
    }
    return value;
  }

  static Future<void> _writeVerified(String key, String value) async {
    await appSecureStorage.write(key: key, value: value);
    if (await appSecureStorage.read(key: key) != value) {
      throw StateError('Запись не подтверждена');
    }
  }

  static Future<String?> readServerSetting(String key) =>
      synchronized(() => _readVerified('sm_$key'));

  static Future<void> writeServerSetting(String key, String value) =>
      synchronized(() => _writeVerified('sm_$key', value));

  static Future<void> verifySignedOut() => synchronized(() async {
    for (final key in [AppConstants.accessTokenKey, AppConstants.refreshTokenKey]) {
      if ((await _readVerified(key))?.isNotEmpty == true) {
        throw StateError('Не удалось завершить предыдущий сеанс');
      }
    }
  });

  /// Сериализованное чтение для раннего старта (`main.dart`, настройки темы/карты).
  static Future<String?> readRaw(String key) async {
    try {
      return await readRawStrict(key);
    } catch (e) {
      logDebug('⚠️ [SecureStorageService] Raw read failed ($key): $e');
      return null;
    }
  }

  /// Сериализованная запись для раннего старта (`main.dart`, настройки темы/карты).
  static Future<void> writeRaw(String key, String value) =>
      synchronized(() async {
        try {
          await appSecureStorage.write(key: key, value: value);
        } catch (e) {
          logDebug('⚠️ [SecureStorageService] Raw write failed ($key): $e');
        }
      });

  /// Сериализованное удаление ключа с инвалидацией in-memory кэшей при удалении токенов.
  static Future<void> deleteRaw(String key) => synchronized(() async {
        if (key == AppConstants.accessTokenKey ||
            key == AppConstants.refreshTokenKey) {
          _globalClearEpoch++;
        }
        try {
          await appSecureStorage.delete(key: key);
        } catch (e) {
          logDebug('⚠️ [SecureStorageService] Raw delete failed ($key): $e');
        }
      });

  void _syncEpoch() {
    if (_seenEpoch != _globalClearEpoch) {
      _memCache.clear();
      _seenEpoch = _globalClearEpoch;
    }
  }

  Future<void> _safeWrite(String key, String value) async {
    _syncEpoch();
    _memCache[key] = value;
    await synchronized(() async {
      try {
        await _storage.write(key: key, value: value);
      } on PlatformException catch (e) {
        logDebug('⚠️ [SecureStorageService] Write failed ($key): ${e.message}.');
      } on MissingPluginException catch (e) {
        logDebug('⚠️ [SecureStorageService] Plugin missing on write ($key): $e');
      } catch (e) {
        logDebug('⚠️ [SecureStorageService] Unexpected write error ($key): $e');
      }
    });
  }

  Future<String?> _safeRead(String key) async {
    _syncEpoch();
    if (_memCache.containsKey(key)) {
      return _memCache[key];
    }
    return synchronized(() async {
      _syncEpoch();
      if (_memCache.containsKey(key)) {
        return _memCache[key];
      }
      try {
        final val = await _storage.read(key: key);
        _memCache[key] = val;
        return val;
      } on PlatformException catch (e) {
        logDebug('⚠️ [SecureStorageService] Read failed ($key): ${e.message}.');
        return _memCache[key];
      } on MissingPluginException catch (e) {
        logDebug('⚠️ [SecureStorageService] Plugin missing on read ($key): $e');
        return _memCache[key];
      } catch (e) {
        logDebug('⚠️ [SecureStorageService] Unexpected read error ($key): $e');
        return _memCache[key];
      }
    });
  }

  Future<void> _safeDelete(String key) async {
    _syncEpoch();
    _memCache[key] = null;
    await synchronized(() async {
      try {
        await _storage.delete(key: key);
      } on PlatformException catch (e) {
        logDebug('⚠️ [SecureStorageService] Delete failed ($key): ${e.message}.');
      } on MissingPluginException catch (e) {
        logDebug('⚠️ [SecureStorageService] Plugin missing on delete ($key): $e');
      } catch (e) {
        logDebug('⚠️ [SecureStorageService] Unexpected delete error ($key): $e');
      }
    });
  }

  // Старому клиенту нужен JWT в исходном ключе. Привязка хранится отдельно
  // и записывается первой. При обрыве между записями она не подходит к
  // предыдущему токену, даже если на двух серверах одинаковые user и org.
  static String _binding(String url, String token) =>
      '${OfflineIdentityNotifier.serverKey(url)}:${sha256.convert(utf8.encode(token))}';

  // Один раз закрепляем токены предыдущей версии за подтверждённым при
  // запуске адресом, до запуска провайдеров и любых сетевых запросов.
  static Future<bool> bindLegacyTokens(String? url) => synchronized(() async {
    final unbound = <String, String>{};
    for (final key in [AppConstants.accessTokenKey, AppConstants.refreshTokenKey]) {
      final token = await _readVerified(key);
      if (token == null || token.isEmpty) continue;
      if (url == null) return false;
      if (await _readVerified('${key}_server_v1') == null) {
        unbound[key] = token;
      }
    }
    if (unbound.isEmpty) return true;
    if (url == null) return false;
    // У прежнего клиента адрес профиля и выбор сервера записывались
    // независимо. Противоречие нельзя разрешать по числовому ID пользователя.
    final prefs = await SharedPreferences.getInstance();
    final host = prefs.getString('cached_user_server_v1');
    if (host != null && host != OfflineIdentityNotifier.serverKey(url)) return false;
    for (final entry in unbound.entries) {
      await _writeVerified('${entry.key}_server_v1', _binding(url, entry.value));
    }
    return true;
  });

  void _syncTokenServer() {
    _syncEpoch();
    if (_tokenServer == AppConstants.baseUrl) return;
    _tokenServer = AppConstants.baseUrl;
    _memCache.remove(AppConstants.accessTokenKey);
    _memCache.remove(AppConstants.refreshTokenKey);
  }

  Future<void> _saveToken(String key, String token) {
    final url = AppConstants.baseUrl;
    return synchronized(() async {
      if (url != AppConstants.baseUrl) throw StateError('Сервер изменился');
      _globalClearEpoch++;
      _syncTokenServer();
      await _writeVerified('${key}_server_v1', _binding(url, token));
      await _writeVerified(key, token);
      if (url == AppConstants.baseUrl) _memCache[key] = token;
    });
  }

  Future<String?> _readToken(String key) async {
    _syncTokenServer();
    if (_memCache.containsKey(key)) return _memCache[key];
    final url = AppConstants.baseUrl;
    return synchronized(() async {
      _syncTokenServer();
      if (url != AppConstants.baseUrl) return null;
      if (_memCache.containsKey(key)) return _memCache[key];
      try {
        final token = await _readVerified(key);
        if (token != null && token.isNotEmpty) {
          final binding = await _readVerified('${key}_server_v1');
          if (binding != null && binding != _binding(url, token)) return null;
        }
        if (url != AppConstants.baseUrl) return null;
        return _memCache[key] = token;
      } catch (_) {
        return null;
      }
    });
  }

  // Новый вход, в отличие от ротации JWT, всегда заменяет пару целиком.
  // Сначала исключаем прежний refresh. Даже при остановке сразу после
  // записи access старый клиент не получит ключи двух сотрудников.
  Future<void> saveLoginTokens(String access, String? refresh) async {
    final url = AppConstants.baseUrl;
    try {
      await deleteRefreshToken();
      if (await readSecret(AppConstants.refreshTokenKey) != null) {
        throw StateError('Не удалось удалить прежний ключ');
      }
      if (url != AppConstants.baseUrl) throw StateError('Сервер изменился');
      if (access.isNotEmpty) {
        await saveAccessToken(access);
      } else {
        await deleteAccessToken();
      }
      if (url != AppConstants.baseUrl) throw StateError('Сервер изменился');
      if (refresh != null && refresh.trim().isNotEmpty) {
        await saveRefreshToken(refresh);
      }
    } catch (_) {
      if (url == AppConstants.baseUrl) {
        await clearAuthData();
        // Не доверять оставшемуся ключу даже при отказе физического удаления.
        for (final key in [AppConstants.accessTokenKey, AppConstants.refreshTokenKey]) {
          await writeSecret('${key}_server_v1', 'revoked');
        }
      }
      throw StateError('Не удалось сохранить данные входа');
    }
  }

  Future<void> saveAccessToken(String token) =>
      _saveToken(AppConstants.accessTokenKey, token);

  Future<String?> getAccessToken() => _readToken(AppConstants.accessTokenKey);

  Future<void> saveRefreshToken(String token) =>
      _saveToken(AppConstants.refreshTokenKey, token);

  Future<String?> getRefreshToken() => _readToken(AppConstants.refreshTokenKey);

  /// Очищает только аутентификационные данные (токены).
  /// КРИТИЧНО: НЕ удаляет device_unique_id — он должен переживать logout.
  /// Раньше использовался clearAll() → deleteAll(), который стирал device_id
  /// при каждом logout, генерируя новый UUID при следующем login.
  Future<void> clearAuthData() async {
    _globalClearEpoch++;
    await deleteAccessToken();
    await deleteRefreshToken();
  }

  /// Полная очистка хранилища (включая device_id).
  /// Использовать ТОЛЬКО при полном сбросе данных приложения.
  Future<void> clearEverything() async {
    _globalClearEpoch++;
    _memCache.clear();
    _seenEpoch = _globalClearEpoch;
    await synchronized(() async {
      try {
        await _storage.deleteAll();
      } catch (_) {
        // Ignored
      }
    });
  }

  Future<void> deleteAccessToken() async {
    await _safeDelete(AppConstants.accessTokenKey);
  }

  Future<void> deleteRefreshToken() async {
    await _safeDelete(AppConstants.refreshTokenKey);
  }

  Future<void> saveDeviceId(String id) async {
    await _safeWrite(_deviceIdKey, id);
  }

  Future<String?> getDeviceId() async {
    return await _safeRead(_deviceIdKey);
  }

  /// Универсальное чтение/запись секрета (используется в т.ч. OfflineAuthVault).
  // Vault проверяет результат записи повторным чтением постоянного хранилища.
  Future<String?> readSecret(String key) => readRawStrict(key);

  Future<void> writeSecret(String key, String value) => writeRaw(key, value);

  Future<void> deleteSecret(String key) => deleteRaw(key);

  // folder включает фактический адрес API, организацию и сотрудника.
  // Старые общие ключи устройства не имеют подтверждённого владельца.
  Future<String?> _readMatcher(String key) async {
    final owner = _matcherOwner();
    if (owner == 'guest') return null;
    final value = await readRaw('${key}_v2_$owner');
    return owner == _matcherOwner() ? value : null;
  }

  Future<void> _writeMatcher(String key, String value) async {
    final owner = _matcherOwner();
    if (owner == 'guest') return;
    await writeSecret('${key}_v2_$owner', value);
  }

  Future<void> _deleteMatcher(String key) async {
    final owner = _matcherOwner();
    if (owner == 'guest') return;
    await deleteSecret('${key}_v2_$owner');
  }

  /// Сохраняет ключи DaData / LLM в защищённое хранилище устройства (Keychain/Keystore).
  /// Переживают закрытие экрана и logout (clearAuthData их не затрагивает).
  Future<void> saveAddressMatcherCredentials(
    AddressMatcherApiCredentials creds,
  ) async {
    Future<void> writeOrDelete(String key, String value) async {
      final v = value.trim();
      if (v.isEmpty) {
        await _deleteMatcher(key);
      } else {
        await _writeMatcher(key, v);
      }
    }

    await Future.wait([
      writeOrDelete(_matcherDadataApiKey, creds.dadataApiKey),
      writeOrDelete(_matcherDadataSecretKey, creds.dadataSecretKey),
      writeOrDelete(_matcherDadataModeKey, creds.dadataMode),
      writeOrDelete(_matcherLlmApiKey, creds.llmApiKey),
      writeOrDelete(_matcherLlmBaseUrlKey, creds.llmBaseUrl),
      writeOrDelete(_matcherLlmModelKey, creds.llmModel),
      writeOrDelete(_matcherMaxCallsKey, creds.maxApiCalls),
    ]);
  }

  Future<AddressMatcherApiCredentials> getAddressMatcherCredentials() async {
    final values = await Future.wait([
      _readMatcher(_matcherDadataApiKey),
      _readMatcher(_matcherDadataSecretKey),
      _readMatcher(_matcherDadataModeKey),
      _readMatcher(_matcherLlmApiKey),
      _readMatcher(_matcherLlmBaseUrlKey),
      _readMatcher(_matcherLlmModelKey),
      _readMatcher(_matcherMaxCallsKey),
    ]);
    final mode = values[2];
    return AddressMatcherApiCredentials(
      dadataApiKey: values[0] ?? '',
      dadataSecretKey: values[1] ?? '',
      dadataMode: (mode == 'clean' || mode == 'suggest') ? mode! : 'clean',
      llmApiKey: values[3] ?? '',
      llmBaseUrl: values[4] ?? '',
      llmModel: values[5] ?? '',
      maxApiCalls: (values[6]?.isNotEmpty ?? false) ? values[6]! : '200',
    );
  }

  /// Сохраняет только DaData-настройки (API Token, Secret Key, режим, лимит) в Keychain/Keystore.
  Future<void> saveAddressMatcherDaDataCredentials({
    required String dadataApiKey,
    required String dadataSecretKey,
    required String dadataMode,
    required String maxApiCalls,
  }) async {
    Future<void> writeOrDelete(String key, String value) async {
      final v = value.trim();
      if (v.isEmpty) {
        await _deleteMatcher(key);
      } else {
        await _writeMatcher(key, v);
      }
    }

    await Future.wait([
      writeOrDelete(_matcherDadataApiKey, dadataApiKey),
      writeOrDelete(_matcherDadataSecretKey, dadataSecretKey),
      writeOrDelete(_matcherDadataModeKey, dadataMode),
      writeOrDelete(_matcherMaxCallsKey, maxApiCalls),
    ]);
  }

  /// Удаляет только сохранённые ключи DaData с устройства (не трогая LLM).
  Future<void> clearAddressMatcherDaDataKeys() async {
    await Future.wait([
      _deleteMatcher(_matcherDadataApiKey),
      _deleteMatcher(_matcherDadataSecretKey),
    ]);
  }

  /// Сохраняет только LLM-настройки (API-ключ, URL и модель) в Keychain/Keystore.
  Future<void> saveAddressMatcherLlmCredentials({
    required String llmApiKey,
    required String llmBaseUrl,
    required String llmModel,
  }) async {
    Future<void> writeOrDelete(String key, String value) async {
      final v = value.trim();
      if (v.isEmpty) {
        await _deleteMatcher(key);
      } else {
        await _writeMatcher(key, v);
      }
    }

    await Future.wait([
      writeOrDelete(_matcherLlmApiKey, llmApiKey),
      writeOrDelete(_matcherLlmBaseUrlKey, llmBaseUrl),
      writeOrDelete(_matcherLlmModelKey, llmModel),
    ]);
  }

  /// Удаляет только сохранённый LLM API-ключ с устройства (не трогая DaData).
  Future<void> clearAddressMatcherLlmKey() async {
    await _deleteMatcher(_matcherLlmApiKey);
  }

  Future<void> clearAddressMatcherCredentials() async {
    await Future.wait([
      _deleteMatcher(_matcherDadataApiKey),
      _deleteMatcher(_matcherDadataSecretKey),
      _deleteMatcher(_matcherDadataModeKey),
      _deleteMatcher(_matcherLlmApiKey),
      _deleteMatcher(_matcherLlmBaseUrlKey),
      _deleteMatcher(_matcherLlmModelKey),
      _deleteMatcher(_matcherMaxCallsKey),
    ]);
  }

  String? _aiConsentStorageKey(String provider) => switch (provider) {
    'dadata' => _matcherAiConsentDadataKey,
    'llm' => _matcherAiConsentLlmKey,
    _ => null,
  };

  /// Явное согласие пользователя на передачу спорных адресов внешнему ИИ / DaData
  /// (App Store Review Guideline 5.1.2(i)).
  Future<bool> getAiDataConsent(String provider) async {
    final key = _aiConsentStorageKey(provider);
    return key != null && await _readMatcher(key) == 'granted';
  }

  Future<void> setAiDataConsent(String provider, bool granted) async {
    final key = _aiConsentStorageKey(provider);
    if (key == null) return;
    if (granted) {
      await _writeMatcher(key, 'granted');
    } else {
      await _deleteMatcher(key);
    }
  }

  Future<void> clearAiDataConsents() async {
    await Future.wait([
      _deleteMatcher(_matcherAiConsentLlmKey),
      _deleteMatcher(_matcherAiConsentDadataKey),
    ]);
  }
}
