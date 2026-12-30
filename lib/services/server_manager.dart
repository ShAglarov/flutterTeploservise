import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'server_reachability_service.dart' show probeVpnServer;
import 'secure_storage_service.dart';

/// Опциональный override URL API через `--dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1`
/// для локальной разработки и отладки без изменения сохранённого списка серверов.
const String kEnvApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: '',
);

// ============================================================
// ServerEntry Model
// ============================================================

class ServerEntry {
  final String id;
  final String name;
  final String url;
  final DateTime addedAt;

  ServerEntry({
    required this.id,
    required this.name,
    required String url,
    DateTime? addedAt,
  })  : url = normalizeURL(url),
        addedAt = addedAt ?? DateTime.now();

  /// Нормализация URL: добавляет https:// и /api/v1 при необходимости
  static String normalizeURL(String rawURL) {
    var url = rawURL.trim();

    // Убираем trailing slash
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }

    // Добавляем протокол если отсутствует
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }

    // Добавляем /api/v1 если отсутствует
    if (!url.endsWith('/api/v1')) {
      url = '$url/api/v1';
    }

    return url;
  }

  /// Короткое отображение URL (без протокола и /api/v1)
  String get displayURL {
    var display = url;
    display = display.replaceAll('https://', '');
    display = display.replaceAll('http://', '');
    display = display.replaceAll('/api/v1', '');
    while (display.endsWith('/')) {
      display = display.substring(0, display.length - 1);
    }
    return display;
  }

  /// WebSocket URL для данного сервера
  String get wsBaseUrl {
    final wsUrl = url
        .replaceAll('https://', 'wss://')
        .replaceAll('http://', 'ws://');
    return '$wsUrl/sync/ws';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'addedAt': addedAt.toIso8601String(),
      };

  factory ServerEntry.fromJson(Map<String, dynamic> json) => ServerEntry(
        id: json['id'] as String,
        name: json['name'] as String,
        url: json['url'] as String,
        addedAt: DateTime.parse(json['addedAt'] as String),
      );

  ServerEntry copyWith({String? name, String? url}) => ServerEntry(
        id: id,
        name: name ?? this.name,
        url: url ?? this.url,
        addedAt: addedAt,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ServerEntry && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

// ============================================================
// ServerManagerState
// ============================================================

class ServerManagerState {
  final List<ServerEntry> servers;
  final String? activeServerId;

  const ServerManagerState({
    this.servers = const [],
    this.activeServerId,
  });

  ServerEntry? get activeServer {
    if (activeServerId == null) return servers.isNotEmpty ? servers.first : null;
    return servers.cast<ServerEntry?>().firstWhere(
          (s) => s!.id == activeServerId,
          orElse: () => servers.isNotEmpty ? servers.first : null,
        );
  }

  String get currentBaseUrl {
    if (kEnvApiBaseUrl.trim().isNotEmpty) {
      return ServerEntry.normalizeURL(kEnvApiBaseUrl);
    }
    return activeServer?.url ?? 'https://standart.teploservis05.ru/api/v1';
  }

  String get currentWsBaseUrl {
    if (kEnvApiBaseUrl.trim().isNotEmpty) {
      final normalized = ServerEntry.normalizeURL(kEnvApiBaseUrl);
      final wsUrl = normalized
          .replaceAll('https://', 'wss://')
          .replaceAll('http://', 'ws://');
      return '$wsUrl/sync/ws';
    }
    return activeServer?.wsBaseUrl ?? 'wss://standart.teploservis05.ru/api/v1/sync/ws';
  }

  ServerManagerState copyWith({
    List<ServerEntry>? servers,
    String? activeServerId,
  }) =>
      ServerManagerState(
        servers: servers ?? this.servers,
        activeServerId: activeServerId ?? this.activeServerId,
      );
}


class ServerStorageException implements Exception {
  const ServerStorageException([this.choices = const []]);
  final List<ServerEntry> choices;
  static const message =
      'Не удалось сохранить выбор сервера. Проверьте доступ к хранилищу и выберите сервер ещё раз.';
}

class ServerManagerNotifier extends ChangeNotifier {
  final Future<String?> Function(String key) _read;
  final Future<void> Function(String key, String value) _write;
  final Future<void> Function() _onServerSwitch;
  final bool _persistent;
  Future<void> _pending = Future.value();
  bool _saving = false;
  bool _uncertain = false;
  bool get canSignIn => !_saving && !_uncertain;

  static const _serversKey = 'ServerManager_Servers';
  static const _activeIdKey = 'ServerManager_ActiveServerId';
  static const _migrationKey = 'ServerManager_MigrationDone';

  ServerManagerState _state = const ServerManagerState();
  ServerManagerState get state => _state;

  /// Stream для реактивного обновления UI через Riverpod
  final _stateController = StreamController<ServerManagerState>.broadcast();
  Stream<ServerManagerState> get stateStream => _stateController.stream;

  ServerManagerNotifier({
    required Future<String?> Function(String key) read,
    required Future<void> Function(String key, String value) write,
    required Future<void> Function() onServerSwitch,
  })  : _read = read,
        _write = write,
        _onServerSwitch = onServerSwitch,
        _persistent = false;

  ServerManagerNotifier.persisted({
    required Future<void> Function() onServerSwitch,
  })  : _read = SecureStorageService.readServerSetting,
        _write = SecureStorageService.writeServerSetting,
        _onServerSwitch = onServerSwitch,
        _persistent = true;

  // Переключение, редактирование и удаление могут прийти с разных экранов.
  // Считаем следующий адрес только после подтверждения предыдущей операции.
  Future<T> _serialize<T>(Future<T> Function() action) {
    final result = _pending.then((_) async {
      _saving = true;
      try {
        return await action();
      } on ServerStorageException {
        rethrow;
      } catch (error) {
        debugPrint('Ошибка настроек серверов: ${error.runtimeType}');
        throw const ServerStorageException();
      } finally {
        _saving = false;
      }
    });
    _pending = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _resetSession() async {
    await _onServerSwitch();
    if (_persistent) await SecureStorageService.verifySignedOut();
  }

  void _updateState(ServerManagerState newState) {
    _state = newState;
    _stateController.add(newState);
    notifyListeners();
  }

  /// Инициализация: загрузка серверов из хранилища + миграция
  Future<void> init({ServerEntry? recovery}) => _serialize(() async {
    final migrationDone = await _read(_migrationKey);
    final serversJson = await _read(_serversKey);
    var activeId = await _read(_activeIdKey);
    if (serversJson == null && (migrationDone == 'true' || activeId != null)) {
      throw const ServerStorageException();
    }

    var servers = serversJson == null
        ? <ServerEntry>[]
        : (jsonDecode(serversJson) as List)
            .map((e) => ServerEntry.fromJson(e as Map<String, dynamic>))
            .toList();
    final defaultServer = ServerEntry(
      id: 'default-teploservis05',
      name: 'Единый оператор',
      url: 'https://standart.teploservis05.ru/api/v1',
    );
    final emptyList = servers.isEmpty;
    final firstRun = migrationDone != 'true' && emptyList;
    if (firstRun) servers = [defaultServer];
    if (servers.isEmpty) {
      activeId = null;
    } else if (activeId == null && servers.length == 1) {
      activeId = servers.single.id;
    }

    final active = servers.where((s) => s.id == activeId).singleOrNull;
    final known = servers.isEmpty || active != null;
    final trusted = known && (!_persistent ||
        await SecureStorageService.bindLegacyTokens(active?.url));
    if (!trusted) {
      // Не угадываем адрес после оборванной смены или удаления сервера.
      // До явного выбора не меняем на диске ни ключи, ни настройки.
      final choices = servers.isEmpty ? [defaultServer] : servers;
      if (recovery == null ||
          choices.where((s) => s.id == recovery.id && s.url == recovery.url).length != 1) {
        throw ServerStorageException(choices);
      }
      if (_persistent) {
        await SecureStorageService().clearAuthData();
        await SecureStorageService.verifySignedOut();
      }
      if (servers.isEmpty) servers = choices;
      activeId = recovery.id;
    }

    if (firstRun || (!trusted && emptyList)) {
      await _saveServers(servers);
    }
    if (firstRun || !trusted) await _write(_activeIdKey, activeId!);
    if (migrationDone != 'true') await _write(_migrationKey, 'true');
    _updateState(ServerManagerState(servers: servers, activeServerId: activeId));
  });

  Future<void> _commit(ServerManagerState next) async {
    final oldId = _state.activeServer?.id;
    final id = next.activeServer?.id;
    final changed = _uncertain || oldId != id;
    final listChanged = _uncertain || !identical(next.servers, _state.servers);
    // Даже при прерывании после первой записи прежний клиент не должен
    // увидеть новый адрес вместе с ключами предыдущего сервера.
    if (next.currentBaseUrl != _state.currentBaseUrl || (changed && oldId != null)) {
      await _resetSession();
    }

    // При добавлении сначала нужен адрес для нового ID. При удалении
    // сначала выбираем один из адресов, уже существующих в обоих списках.
    final listFirst = id == null || !_state.servers.any((s) => s.id == id);
    try {
      if (listChanged && listFirst) await _saveServers(next.servers);
      if (changed) await _write(_activeIdKey, id ?? '');
      if (listChanged && !listFirst) await _saveServers(next.servers);
    } catch (_) {
      // Запись могла состояться, а проверочное чтение — нет. Пока откат
      // не подтверждён, нельзя выдавать новые токены для адреса из памяти.
      _uncertain = true;
      try {
        if (listChanged) await _saveServers(_state.servers);
        if (changed) await _write(_activeIdKey, oldId ?? '');
        _uncertain = false;
      } catch (_) {
        // Повторный выбор перепишет и проверит обе настройки.
      }
      rethrow;
    }
    _uncertain = false;
    _updateState(next);
  }

  Future<ServerEntry> addServer(String name, String url, {bool select = false}) =>
      _serialize(() async {
    final entry = ServerEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      url: url,
    );
    await _commit(ServerManagerState(
      servers: [..._state.servers, entry],
      activeServerId: select ? entry.id : _state.activeServer?.id ?? entry.id,
    ));
    return entry;
  });

  Future<void> deleteServer(String id) => _serialize(() async {
    final updated = _state.servers.where((s) => s.id != id).toList();
    if (updated.length == _state.servers.length) return;
    final activeId = _state.activeServer?.id;
    await _commit(ServerManagerState(
      servers: updated,
      activeServerId: activeId == id ? updated.firstOrNull?.id : activeId,
    ));
  });

  Future<void> selectServer(String id) => _serialize(() async {
    if ((!_uncertain && _state.activeServer?.id == id) ||
        !_state.servers.any((s) => s.id == id)) {
      return;
    }
    await _commit(_state.copyWith(activeServerId: id));
  });

  Future<void> updateServer(String id, {String? name, String? url}) => _serialize(() async {
    final updated = _state.servers.map((s) {
      return s.id == id ? s.copyWith(name: name, url: url) : s;
    }).toList();
    await _commit(_state.copyWith(servers: updated));
  });

  /// Проверить соединение с сервером
  static Future<(bool success, String message)> checkConnection(
      String url) async {
    final ok = await probeVpnServer(ServerEntry.normalizeURL(url));
    return ok
        ? (true, 'Сервер доступен')
        : (false, 'Сервер не подтвердил готовность. Проверьте адрес и соединение.');
  }

  Future<void> _saveServers(List<ServerEntry> servers) async {
    final json = jsonEncode(servers.map((s) => s.toJson()).toList());
    await _write(_serversKey, json);
  }
}

// ============================================================
// Riverpod Providers
// ============================================================

/// Provider для доступа к ServerManagerNotifier (создаётся в main.dart, передаётся через override)
final serverManagerProvider = Provider<ServerManagerNotifier>((ref) {
  throw UnimplementedError(
    'serverManagerProvider must be overridden with a ProviderScope override',
  );
});

/// Реактивный стейт серверов — автоматически обновляется при любом изменении.
/// Виджеты должны смотреть этот provider для реактивного обновления UI.
final serverStateProvider = StreamProvider<ServerManagerState>((ref) {
  final notifier = ref.watch(serverManagerProvider);
  // Сначала отправляем текущий стейт, затем подписываемся на обновления
  return notifier.stateStream.transform(
    StreamTransformer.fromBind((stream) async* {
      yield notifier.state; // Начальное значение
      yield* stream;
    }),
  );
});

