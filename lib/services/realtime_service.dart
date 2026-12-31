import 'dart:async';
import 'dart:convert';
import 'dart:math' as math; // ADDED: for jitter
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'pulse_http.dart' if (dart.library.js_interop) 'pulse_http_web.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../utils/constants.dart';
import '../utils/platform_info.dart';
import '../utils/ws_connector.dart';
import 'background_process_gate.dart';
import 'base_api_service.dart';
import 'realtime_event_bus.dart';
import 'secure_storage_service.dart';
import 'server_reachability_service.dart';
import 'tenant_service.dart';
import 'realtime_transport.dart';
import 'package:uuid/uuid.dart';
import 'device_id_service.dart';
import 'dart:developer' as dev;
import 'work_location_device.dart';
import '../utils/app_logger.dart';

final realtimeServiceProvider = Provider<RealtimeService>((ref) {
  ref.keepAlive();
  final storage = ref.watch(secureStorageServiceProvider);
  final deviceService = ref.watch(deviceIdServiceProvider);
  final refreshCoordinator = ref.watch(tokenRefreshCoordinatorProvider);
  final gate = ref.read(backgroundProcessGateProvider);
  final service = RealtimeService(
    storage,
    deviceService,
    transport: ref.watch(realtimeTransportProvider),
    refreshCoordinator: refreshCoordinator,
    eventBus: ref.watch(realtimeEventBusProvider),
    isServerUnreachable: () =>
        ref.read(serverReachabilityProvider) == ServerReachability.unreachable,
    isBackgroundAllowed: () => gate.isBackgroundWorkAllowed,
  );
  gate.registerPauseHook('realtime_service', (mode) {
    // При переходе в offline/login/transitioning мгновенно останавливаем WS и
    // отменяем таймеры реконнекта, чтобы не плодить зомби-сокеты.
    service.pauseForGate(mode);
  });
  ref.onDispose(() {
    gate.unregisterPauseHook('realtime_service');
    service.dispose();
  });
  return service;
});

typedef _SocketOwner = ({int session, String base, String wsBase});

class RealtimeService {
  static const _handshakeTimeout = Duration(seconds: 15);
  final SecureStorageService _storage;
  final DeviceIdService _deviceService;
  final TokenRefreshCoordinator _refreshCoordinator;
  final RealtimeEventBus? _eventBus;
  final Dio? _ticketDio;
  // Переживает паузы и переподключения. Сам JWT в сервисе не храним.
  (int, String)? _deniedTicket;
  (int, String) _ticketKey(int session, String token) =>
      (session, sha256.convert(utf8.encode(token)).toString());
  final WebSocketChannel Function(Uri, {required Duration connectionTimeout})
      _connector;
  final bool Function()? _isServerUnreachable;
  final bool Function()? _isBackgroundAllowed;
  final Duration _nudgePingTimeout;
  final Future<void> Function()? _onNudgeReconnectOverride;
  Completer<bool>? _nudgePingCompleter;
  
  WebSocketChannel? _channel;
  Completer<void>? _cancelHandshake;
  StreamSubscription? _subscription;
  
  final RealtimeTransport? transport;
  final String _tab = const Uuid().v4().substring(0, 12);
  final _early = <Map<String, dynamic>>[];
  late final StreamController<Map<String, dynamic>> _messageController = StreamController<Map<String, dynamic>>.broadcast(
    onListen: () {
      for (final item in _early) {
        _messageController.add(item);
      }
      _early.clear();
    },
  );

  void _clearSession() {
    if (_nudgePingCompleter?.isCompleted == false) {
      _nudgePingCompleter!.complete(false);
    }
    _nudgePingCompleter = null;
    _awaitingHeartbeat = false;
    transport?.detach();
    _early.clear();
    _pendingAckIds.clear();
    _ackFlushTimer?.cancel();
    _ackFlushTimer = null;
  }
  Stream<Map<String, dynamic>> get messages => _messageController.stream;

  /// Stream that emits true on reconnect. DataSyncService/SyncService
  /// listens to this to trigger gap detection.
  final _reconnectController = StreamController<void>.broadcast();
  Stream<void> get onReconnect => _reconnectController.stream;

  /// Stream that emits when server sends force_logout (deactivation/block).
  /// Payload is the reason string (e.g. 'deactivated', 'blocked').
  final _forceLogoutController = StreamController<String>.broadcast();
  Stream<String> get onForceLogout => _forceLogoutController.stream;

  /// Stream that emits when server sends permission_update.
  final _permissionUpdateController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get onPermissionUpdate => _permissionUpdateController.stream;

  /// Stream that emits when server sends chat_read (cross-device unread badge sync).
  final _chatReadController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get onChatRead => _chatReadController.stream;

  final _desktopNotifications = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get onDesktopNotification => _desktopNotifications.stream;

  final _locationPolicy = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get onLocationPolicyChanged => _locationPolicy.stream;

  /// Stream that emits live ephemeral boiler house telemetry (`type == 'boiler_telemetry'`).
  final _boilerTelemetryController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get onBoilerTelemetry => _boilerTelemetryController.stream;

  /// Stream that emits guaranteed boiler telemetry alerts (`type == 'boiler_telemetry_alert'`).
  final _boilerTelemetryAlertController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get onBoilerTelemetryAlert => _boilerTelemetryAlertController.stream;

  /// 100ms batch ACK buffer — reduces per-message ACK traffic during bulk ops.
  final Set<String> _pendingAckIds = {};
  Timer? _ackFlushTimer;

  /// Live diagnostic counters for [WebSocketDiagnosticsSheet].
  int _incomingEventsCount = 0;
  int _ackedMessagesCount = 0;
  int _ackBatchesCount = 0;
  int _replayReceived = 0;
  int _replayAcknowledged = 0;
  DateTime? _lastEventAt;
  final _diagnosticsController = StreamController<void>.broadcast();
  int get incomingEventsCount => _incomingEventsCount;
  int get ackedMessagesCount => _ackedMessagesCount;
  int get ackBatchesCount => _ackBatchesCount;
  DateTime? get lastEventAt => _lastEventAt;
  Stream<void> get onDiagnosticsChanged => _diagnosticsController.stream;

  // The totals span reconnects. v3 resets its own page counts on detach.
  void _onReplayDiagnostics() {
    final replay = transport!.diagnostics;
    if (replay.received > _replayReceived) {
      _incomingEventsCount += replay.received - _replayReceived;
      _lastEventAt = DateTime.now();
    }
    if (replay.acknowledged > _replayAcknowledged) {
      _ackedMessagesCount += replay.acknowledged - _replayAcknowledged;
      _ackBatchesCount += replay.acknowledged - _replayAcknowledged;
    }
    _replayReceived = replay.received;
    _replayAcknowledged = replay.acknowledged;
    _emit(_diagnosticsController, null);
  }

  /// Connection state (true = connected)
  final _connectionStateController = StreamController<bool>.broadcast();
  Stream<bool> get connectionState => _connectionStateController.stream;
  bool _isConnected = false;
  bool get isConnected => _isConnected;
  
  bool _isConnecting = false;
  int _connectionGeneration = 0;
  _SocketOwner? _owner;
  _SocketOwner get _currentOwner => (
    session: _refreshCoordinator.generation,
    base: AppConstants.baseUrl,
    wsBase: AppConstants.wsBaseUrl,
  );

  void _disconnectStaleOwner() {
    if (_owner == null || (_refreshCoordinator.active && _owner == _currentOwner)) return;
    _hadSuccessfulConnection = false;
    _retryCount = 0;
    disconnect();
  }

  // An older future must never close a newer channel, even after A → B → A.
  bool _keepConnection(int generation) {
    if (_disposed || generation != _connectionGeneration) return false;
    _disconnectStaleOwner();
    return _owner != null && generation == _connectionGeneration;
  }

  bool _hadSuccessfulConnection = false;
  // A worker can answer pings while its change hub is unavailable. Recycle
  // at most once until the journal confirms recovery or a new login starts.
  _SocketOwner? _recycledForReplay;
  int _retryCount = 0;
  Timer? _reconnectTimer;

  // ADDED: Deferred backoff reset — only resets _retryCount after 5s of stable connection.
  // Prevents Thundering Herd when server flaps (accept → drop → accept → drop).
  Timer? _stableConnectionTimer;

  // The server sends {"type": "ping"} every 30s. Keep the passive
  // watchdog as a fallback alongside the active client heartbeat.
  Timer? _watchdogTimer;
  Timer? _heartbeatTimer; // ADDED: Client-side active heartbeat
  DateTime? _lastPongReceived;
  bool _awaitingHeartbeat = false;



  /// Сервис уничтожен — контроллеры закрыты, добавлять в них нельзя.
  /// Без этого флага отложенный reconnect-таймер, сработавший после
  /// dispose(), бросал StateError («Cannot add new events after calling
  /// close») из _connectionStateController.add().
  bool _disposed = false;

  RealtimeService(
    this._storage,
    this._deviceService, {
    this.transport,
    TokenRefreshCoordinator? refreshCoordinator,
    RealtimeEventBus? eventBus,
    Dio? ticketDio,
    WebSocketChannel Function(Uri, {required Duration connectionTimeout})
        connector = connectWebSocket,
    bool Function()? isServerUnreachable,
    bool Function()? isBackgroundAllowed,
    Duration nudgePingTimeout = const Duration(seconds: 4),
    Future<void> Function()? onNudgeReconnectOverride,
  })  : _refreshCoordinator =
            refreshCoordinator ?? TokenRefreshCoordinator(_storage),
        _eventBus = eventBus,
        _ticketDio = ticketDio,
        _connector = connector,
        _isServerUnreachable = isServerUnreachable,
        _isBackgroundAllowed = isBackgroundAllowed,
        _nudgePingTimeout = nudgePingTimeout,
        _onNudgeReconnectOverride = onNudgeReconnectOverride {
    transport?.diagnostics.addListener(_onReplayDiagnostics);
    _refreshCoordinator.sessionChanges.addListener(_disconnectStaleOwner);
  }

  /// Пауза при уходе [BackgroundProcessGate] из режима `active` (offline / login / transitioning).
  void pauseForGate(BackgroundProcessMode mode) {
    if (_disposed) return;
    dev.log('RealtimeService: ⏸️ Paused by BackgroundProcessGate ($mode)', name: 'WS');
    if (mode == BackgroundProcessMode.login || mode == BackgroundProcessMode.transitioning) {
      // Подключение следующего пользователя не является восстановлением
      // соединения предыдущего. У новой базы свой запуск синхронизации.
      _hadSuccessfulConnection = false;
      _retryCount = 0;
    }
    disconnect();
  }

  /// Мягкий пинок WebSocket при подтверждённой живой HTTP-связи
  /// (паритет с iOS Pulse `nudgedReconnect(reason:)`).
  ///
  /// - Если сокет не подключён — сразу сбрасывает backoff и подключается.
  /// - Если сокет «якобы подключён» — шлёт ping и ждёт ответа до 4s;
  ///   при тишине принудительно рвёт зомби-сокет и переподключается.
  Future<void> nudgedReconnect({required String reason}) async {
    if (_disposed || !_refreshCoordinator.active) return;
    _disconnectStaleOwner();
    if (_isBackgroundAllowed != null && !_isBackgroundAllowed()) {
      dev.log('RealtimeService: nudgedReconnect($reason) skipped — gate paused', name: 'WS');
      return;
    }
    if (_isServerUnreachable?.call() == true) return;

    if (!_isConnected || _channel == null) {
      dev.log('RealtimeService: 🔔 nudgedReconnect($reason) — socket disconnected, reconnecting now', name: 'WS');
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
      _retryCount = 0;
      if (_onNudgeReconnectOverride != null) {
        await _onNudgeReconnectOverride();
      } else {
        await connect();
      }
      return;
    }

    // Сокет формально открыт — проверяем реальную живость коротким ping (4s).
    if (_nudgePingCompleter != null && !_nudgePingCompleter!.isCompleted) {
      return;
    }
    final generation = _connectionGeneration;
    final completer = Completer<bool>();
    _nudgePingCompleter = completer;
    try {
      _channel?.sink.add(jsonEncode({'type': 'ping'}));
    } catch (_) {
      if (!completer.isCompleted) completer.complete(false);
    }

    final alive = await completer.future.timeout(
      _nudgePingTimeout,
      onTimeout: () => false,
    );
    if (identical(_nudgePingCompleter, completer)) {
      _nudgePingCompleter = null;
    }

    if (!_keepConnection(generation) || _isBackgroundAllowed?.call() == false) return;
    if (alive && reason == 'short_mobile_resume') {
      // iOS may have retained the TCP connection but lost the worker's
      // change subscription. Long resumes already request replay in main.
      await transport?.resume();
    }
    if (!alive) {
      dev.log(
        'RealtimeService: 💀 nudgedReconnect($reason) — no pong in ${_nudgePingTimeout.inSeconds}s, recycling zombie socket',
        name: 'WS',
      );
      if (_onNudgeReconnectOverride != null) {
        await _onNudgeReconnectOverride();
      } else {
        await reconnectNow();
      }
    }
  }

  /// Сброс протухшего TCP-сокета при переключении сетевого интерфейса (WiFi ↔ Cellular).
  Future<void> handleNetworkInterfaceTransition(String transition) async {
    if (_disposed || !_refreshCoordinator.active) return;
    if (_isBackgroundAllowed != null && !_isBackgroundAllowed()) return;
    dev.log(
      'RealtimeService: 📡 Interface transition ($transition) — resetting WS socket',
      name: 'WS',
    );
    if (_onNudgeReconnectOverride != null) {
      _retryCount = 0;
      await _onNudgeReconnectOverride();
    } else {
      await reconnectNow();
    }
  }

  /// Все исходящие события идут через это — чтобы проверка «не закрыт ли
  /// контроллер» была в одном месте, а не в девяти местах вызова.
  void _emit<T>(StreamController<T> controller, T value) {
    if (_disposed || controller.isClosed) return;
    controller.add(value);
  }

  void _emitConnectionState(bool connected) =>
      _emit(_connectionStateController, connected);

  /// Force-disconnect and reconnect immediately.
  /// Called from app lifecycle handler on resume from background/sleep.
  /// Resets retry count to avoid exponential backoff after device sleep.
  Future<void> reconnectNow() async {
    if (_disposed || !_refreshCoordinator.active) return;
    _disconnectStaleOwner();
    final generation = ++_connectionGeneration;
    _owner = _currentOwner;
    dev.log('RealtimeService: 🔄 reconnectNow() — forcing immediate reconnect', name: 'WS');
    
    _clearSession();
    // Clean disconnect (cancels timers, nulls out channel)
    _reconnectTimer?.cancel();
    _stableConnectionTimer?.cancel();
    _watchdogTimer?.cancel();
    _heartbeatTimer?.cancel();
    _closeSocket();
    _isConnected = false;
    _isConnecting = false; // Reset to allow connect()
    _retryCount = 0; // Reset backoff — this is an intentional reconnect
    _emitConnectionState(false);

    // Refresh token before reconnecting — after sleep, JWT is likely expired
    await _refreshTokenIfNeeded();
    if (!_keepConnection(generation)) return;

    // Connect immediately
    await connect();
  }

  /// Одноразовый билет для WS-подключения (POST /auth/ws-ticket).
  ///
  /// SECURITY: билет вместо JWT в URL. Query-строка — худшее место для
  /// токена: она попадает в access-логи nginx и обратных прокси, в
  /// диагностику TLS-терминаторов и в метрики. Билет живёт 60 секунд,
  /// одноразовый (сервер удаляет его при проверке) и не даёт доступа к
  /// HTTP API, поэтому утечка такой строки почти ничего не стоит.
  ///
  /// Возвращает null, если билет получить не удалось (Redis недоступен,
  /// сети нет, сервер старой версии) — тогда [connect] падает обратно на
  /// `?token=`, который сервер всё ещё принимает. Без этого отката
  /// недоступность Redis отключила бы realtime. После 401 требуется
  /// успешное обновление сеанса, иначе откат на старый JWT запрещён.
  Future<String?> _fetchWsTicket(int generation) async {
    final session = _refreshCoordinator.generation;
    bool current() => generation == _connectionGeneration &&
        _refreshCoordinator.active && session == _refreshCoordinator.generation;
    var unauthorized = false;
    final dio = _ticketDio ?? createPulseDio(BaseOptions(
      baseUrl: AppConstants.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    ));
    Future<Response<dynamic>> post(String bearer) => dio.post(
          AppConstants.wsTicket,
          options: Options(
            headers: {'Authorization': 'Bearer $bearer'},
            followRedirects: false,
            validateStatus: (code) => code != null && code < 500,
          ),
        );

    try {
      final token = await _storage.getAccessToken();
      if (!current() || token == null || token.isEmpty) return null;
      var response = await post(token);
      if (!current()) return null;

      if (response.statusCode == 401) {
        // Отказ в выдаче билета отличается от недоступности старого API.
        // Не открываем сокет по JWT, который сервер уже отклонил.
        unauthorized = true;
        _deniedTicket = _ticketKey(session, token);
        final result = await _refreshTokenIfNeeded(failedAccessToken: token);
        if (!current()) return null;
        if (result != TokenRefreshResult.success) {
          throw StateError('Не удалось обновить сеанс WebSocket');
        }
        final fresh = await _storage.getAccessToken();
        if (!current()) return null;
        if (fresh == null || fresh.isEmpty) {
          throw StateError('Нет нового токена для билета WebSocket');
        }
        response = await post(fresh);
        if (!current()) return null;
        if (response.statusCode == 401) {
          _deniedTicket = _ticketKey(session, fresh);
          throw StateError('Повторный отказ в выдаче билета WebSocket');
        }
      }

      if (response.statusCode == 200 && response.data is Map) {
        final ticket = (response.data as Map)['ticket'] as String?;
        if (ticket != null && ticket.isNotEmpty) return ticket;
      }
      dev.log('RealtimeService: WS ticket unavailable (HTTP ${response.statusCode}), falling back to token', name: 'WS');
      return null;
    } catch (e) {
      if (unauthorized) rethrow;
      dev.log('RealtimeService: WS ticket request failed, falling back to token: $e', name: 'WS');
      return null;
    } finally {
      if (_ticketDio == null) dio.close();
    }
  }

  /// Обновляет access-токен через единый [TokenRefreshCoordinator],
  /// исключая гонку ротации refresh-токена с параллельными HTTP 401.
  Future<TokenRefreshResult> _refreshTokenIfNeeded({
    String? failedAccessToken,
  }) async {
    final session = _refreshCoordinator.generation;
    try {
      final currentAccess = failedAccessToken ?? await _storage.getAccessToken();
      if (session != _refreshCoordinator.generation || !_refreshCoordinator.active) {
        return TokenRefreshResult.networkError;
      }
      if (failedAccessToken == null &&
          !TokenRefreshCoordinator.isAccessTokenExpiringSoon(currentAccess)) {
        return TokenRefreshResult.success;
      }
      final result = await _refreshCoordinator.refreshToken(
        baseUrl: AppConstants.baseUrl,
        failedAccessToken: currentAccess,
      );
      if (result == TokenRefreshResult.rejected) {
        await _refreshCoordinator.rejectAndNotify(session, _eventBus);
      }
      return result;
    } catch (_) {
      return TokenRefreshResult.networkError;
    }
  }

  Future<void> connect() async {
    // Отложенный reconnect мог сработать уже после dispose — открывать
    // сокет и заводить таймеры в уничтоженном сервисе нельзя.
    if (_disposed || !_refreshCoordinator.active) return;
    _disconnectStaleOwner();
    if (_isBackgroundAllowed != null && !_isBackgroundAllowed()) {
      dev.log('RealtimeService: connect() skipped — BackgroundProcessGate paused', name: 'WS');
      return;
    }
    if (_isConnecting || _channel != null || !_refreshCoordinator.active) return;
    final authGeneration = _refreshCoordinator.generation;
    final generation = ++_connectionGeneration;
    final owner = _owner = _currentOwner;
    _isConnecting = true;

    try {
      final token = await _storage.getAccessToken();
      if (!_keepConnection(generation)) return;
      final deviceId = await _deviceService.getDeviceId();
      if (!_keepConnection(generation)) return;

      dev.log('RealtimeService: Found token: ${token != null && token.isNotEmpty ? "YES (length: ${token.length})" : "NO"}', name: 'WS');

      if (authGeneration != _refreshCoordinator.generation) {
        _isConnecting = false;
        return;
      }
      if (token == null || token.isEmpty) {
        dev.log('RealtimeService: Token is empty, aborting WS connect to avoid spamming server.', name: 'WS');
        _isConnecting = false;
        return;
      }

      // SECURITY: предпочитаем одноразовый билет. JWT в query-строке остаётся
      // только как откат (Redis недоступен / сервер старой версии).
      // Перечитываем токен после _fetchWsTicket(), т.к. внутри него мог пройти refresh!
      final ticket = await _fetchWsTicket(generation);
      if (!_keepConnection(generation)) return;
      if (!_refreshCoordinator.active || authGeneration != _refreshCoordinator.generation) {
        _isConnecting = false;
        return;
      }
      final freshToken = await _storage.getAccessToken();
      if (!_keepConnection(generation)) return;
      if (authGeneration != _refreshCoordinator.generation ||
          freshToken == null || freshToken.isEmpty) {
        _isConnecting = false;
        return;
      }
      if (ticket == null && _deniedTicket == _ticketKey(authGeneration, freshToken)) {
        throw StateError('Сервер уже отклонил этот токен WebSocket');
      }
      final credential = ticket != null
          ? 'ticket=${Uri.encodeQueryComponent(ticket)}'
          : 'token=${Uri.encodeQueryComponent(freshToken)}';
      final socketId = AppPlatform.isWeb ? '$deviceId-$_tab' : deviceId;
      final String url = '${owner.wsBase}/$socketId?$credential';
      dev.log(
        'RealtimeService: WS auth via ${ticket != null ? "one-time ticket" : "token fallback"}',
        name: 'WS',
      );

      // NOTE: wss:// is used for all environments.
      // SECURITY: сертификат проверяется в release-сборках. Обход
      // (для self-signed/корпоративных прокси) доступен только в debug —
      // см. utils/secure_http.dart. Раньше любой сертификат принимался
      // всегда, что позволяло MITM читать WS-трафик и сам JWT из URL.

      // SECURITY: не логируем URL — он содержит access token в query-параметре
      dev.log('RealtimeService: Connecting to WS for device $deviceId', name: 'WS');

      final channel = _channel = _connector(
        Uri.parse(url),
        connectionTimeout: _handshakeTimeout,
      );

      // OFFLINE: connect() ленивый — канал создаётся сразу, а рукопожатие
      // идёт в фоне. Раньше «подключено» объявлялось до него, и без сети
      // каждая попытка переподключения на мгновение сообщала, что сервер
      // доступен: ServerReachability переключался в online, а приложение
      // запускало догоняющую синхронизацию в пустоту. Ошибка рукопожатия
      // уходит в catch ниже → _handleDisconnect → backoff.
      // The IO client only bounds TCP setup. Web has no such timeout.
      // Bound the entire handshake here, including the HTTP upgrade.
      // A stalled upgrade need not settle when its sink is closed. Release
      // connect() immediately on revocation and absorb late ready errors.
      final cancelled = _cancelHandshake = Completer<void>();
      await Future.any([channel.ready, cancelled.future]).timeout(_handshakeTimeout);
      if (!_keepConnection(generation) || !identical(channel, _channel)) return;
      _cancelHandshake = null;

      _subscription = channel.stream.listen(
        (data) {
          if (_keepConnection(generation)) _handleMessage(data, socketId);
        },
        onError: (error) {
          if (!_keepConnection(generation)) return;
          dev.log('RealtimeService: WebSocket error: $error', name: 'WS');
          _handleDisconnect();
        },
        onDone: () {
          if (!_keepConnection(generation)) return;
          dev.log('RealtimeService: WebSocket closed', name: 'WS');
          _handleDisconnect();
        },
      );

      _isConnecting = false;

      // MODIFIED: Start server-ping watchdog and client-side heartbeat.
      _startWatchdog();
      _startHeartbeat();

      // Emit reconnect event if this is a RE-connection (not first connect),
      // включая принудительный reconnectNow() после возврата из офлайна/сна.
      final wasConnectedBefore = _retryCount > 0 || _hadSuccessfulConnection;
      _hadSuccessfulConnection = true;

      // MODIFIED: Do NOT reset _retryCount = 0 instantly.
      // Schedule a deferred reset after 5 seconds of stable connection.
      _isConnected = true;
      transport?.open(owner.base, (frame) => channel.sink.add(jsonEncode(frame)));
      _emitConnectionState(true);

      // КРИТИЧНО: Отправляем device info СРАЗУ при подключении.
      // Не ждём первого ping от сервера — иначе при resume сессии
      // (без вызова login()) device info никогда не попадёт на сервер.
      _sendDevicePong();

      // ADDED: ANTI-DDOS — deferred backoff reset.
      // Only reset retry counter after 5s of proven stability.
      // If the server flaps, _retryCount stays elevated → 2s → 4s → 8s instead of 1s → 1s → DDoS.
      _stableConnectionTimer?.cancel();
      _stableConnectionTimer = Timer(const Duration(seconds: 5), () {
        if (_isConnected) {
          dev.log('RealtimeService: ✅ ANTI-DDOS: Connection stable for 5s, resetting retry count (was $_retryCount)', name: 'WS');
          _retryCount = 0;
        }
      });

      if (wasConnectedBefore) {
        dev.log('RealtimeService: Reconnected — firing onReconnect', name: 'WS');
        _emit(_reconnectController, null);
      }
      // device info уже отправлены выше. Второй вызов здесь был
      // дублем: на каждое подключение уходило два pong.
    } catch (e) {
      if (!_keepConnection(generation)) return;
      dev.log('RealtimeService: Failed to connect: $e', name: 'WS');
      _isConnecting = false;
      _handleDisconnect();
    }
  }

  /// Подтверждает доставку сообщения (вызывается из DataSyncService после
  /// постановки в очередь обработки). Отправляется батчем `{"type": "ack", "msg_ids": [...]}` каждые 100 мс.
  void ackMessage(String? msgId) => _enqueueAck(msgId);

  void _enqueueAck(String? msgId) {
    if (msgId == null || msgId.isEmpty || _disposed) return;
    _pendingAckIds.add(msgId);
    _ackFlushTimer ??= Timer(const Duration(milliseconds: 100), _flushAcks);
  }

  void _flushAcks() {
    _ackFlushTimer?.cancel();
    _ackFlushTimer = null;
    if (_pendingAckIds.isEmpty || _channel == null || !_isConnected) {
      _pendingAckIds.clear();
      return;
    }
    final batch = _pendingAckIds.toList(growable: false);
    _pendingAckIds.clear();
    try {
      _channel?.sink.add(jsonEncode({'type': 'ack', 'msg_ids': batch}));
      _ackedMessagesCount += batch.length;
      _ackBatchesCount++;
      _emit(_diagnosticsController, null);
    } catch (e) {
      dev.log('RealtimeService: ACK send failed: $e', name: 'WS');
    }
  }

  /// Сообщает серверу о переключении активной организации суперадмином
  /// без разрыва WebSocket-соединения.
  void sendSwitchOrganization(int? organizationId) {
    if (_channel == null || !_isConnected || _disposed) return;
    try {
      _channel?.sink.add(jsonEncode({
        'type': 'switch_organization',
        'organization_id': organizationId,
      }));
    } catch (e) {
      dev.log('RealtimeService: switch_organization send failed: $e', name: 'WS');
    }
  }

  void _handleMessage(dynamic data, String socketId) {
    try {
      final decoded = jsonDecode(data as String);
      
      if (decoded is Map<String, dynamic>) {
        // Адресное событие не входит в историю синхронизации v3.
        if (decoded['type'] == 'desktop_notification') {
          if (decoded['msg_id'] case final String id) _enqueueAck(id);
          if (AppPlatform.isWindows && decoded['target_device_id'] == socketId) {
            _emit(_desktopNotifications, decoded);
          }
          return;
        }
        if (decoded['type'] == 'work_location_request') {
          unawaited(handleWorkLocationRequest(decoded));
          return;
        }
        if (decoded['type'] != 'force_logout' && transport?.handle(decoded) == true) return;
        if (decoded['type'] == 'organization_switched') {
          transport?.switchOrganization();
          return;
        }

        final msgType = decoded['type'];
        if (msgType != 'ping' && msgType != 'pong') {
          _incomingEventsCount++;
          _lastEventAt = DateTime.now();
          _emit(_diagnosticsController, null);
        }

        final msgId = decoded['msg_id'] is String ? decoded['msg_id'] as String : null;

        // КРИТИЧНО: Обработка принудительного выхода (деактивация/блокировка)
        if (decoded['type'] == 'force_logout') {
          _enqueueAck(msgId);
          _flushAcks();
          // Отзываем и HTTP refresh, и WS до первой асинхронной очистки.
          // Смена поколения синхронно закрывает канал после отправки ACK.
          _refreshCoordinator.invalidateSession();
          final reason = switch (decoded['data']) {
            {'reason': final String value} => value,
            _ => 'unknown',
          };
          dev.log('RealtimeService: ⛔ FORCE_LOGOUT received: reason=$reason', name: 'WS');
          _emit(_forceLogoutController, reason);
          return;
        }

        // Respond to server pings immediately with JSON pong
        if (decoded['type'] == 'ping') {
          dev.log('RealtimeService: Server ping received, sending pong', name: 'WS');
          _sendDevicePong();
          // ADDED: Update watchdog timestamp — server is alive
          _lastPongReceived = DateTime.now();
          _awaitingHeartbeat = false;
          if (_nudgePingCompleter != null && !_nudgePingCompleter!.isCompleted) {
            _nudgePingCompleter!.complete(true);
          }
          return;
        }
        // ADDED: Handle server JSON pong (response to native pings, if any)
        if (decoded['type'] == 'pong') {
          _lastPongReceived = DateTime.now();
          _awaitingHeartbeat = false;
          if (_nudgePingCompleter != null && !_nudgePingCompleter!.isCompleted) {
            _nudgePingCompleter!.complete(true);
          }
          return;
        }
        // ADDED: Handle permission_update from admin
        if (decoded['type'] == 'permission_update') {
          _enqueueAck(msgId);
          dev.log('RealtimeService: 🔐 permission_update received', name: 'WS');
          final payload = decoded['payload'] as Map<String, dynamic>? ?? decoded['data'] as Map<String, dynamic>? ?? {};
          _emit(_permissionUpdateController, payload);
          return;
        }
        // Синхронизация статуса прочтения чата между устройствами одного пользователя
        if (decoded['type'] == 'chat_read' ||
            decoded['type'] == 'incident_chat_read') {
          _enqueueAck(msgId);
          final payload = decoded['data'] as Map<String, dynamic>? ?? decoded;
          _emit(_chatReadController, payload);
          return;
        }
        if (decoded['type'] == 'work_location_policy_changed') {
          _enqueueAck(msgId);
          _emit(_locationPolicy, decoded);
          return;
        }
        // Never forward coordinates broadcast by an older server to sync or caches.
        if (decoded['type'] == 'user_location') {
          _enqueueAck(msgId);
          return;
        }
        // Ephemeral live-телеметрия котельной (без ACK и без засорения serial sync queue)
        if (decoded['type'] == 'boiler_telemetry') {
          final payload = decoded['data'] as Map<String, dynamic>? ?? decoded;
          final eventOrg = decoded['organization_id'] ?? payload['organization_id'];
          if (!TenantService.belongsToCurrentOrg(eventOrg)) {
            return;
          }
          _emit(_boilerTelemetryController, payload);
          return;
        }
        // Гарантированные события тревог / восстановления телеметрии
        if (decoded['type'] == 'boiler_telemetry_alert') {
          _enqueueAck(msgId);
          final payload = decoded['data'] as Map<String, dynamic>? ?? decoded;
          final eventOrg = decoded['organization_id'] ?? payload['organization_id'];
          if (!TenantService.belongsToCurrentOrg(eventOrg)) {
            return;
          }
          _emit(_boilerTelemetryAlertController, payload);
          return;
        }
        // MULTI-TENANCY: отбрасываем события чужой организации.
        //
        // Сервер рассылает только своим, но клиент обязан проверять сам:
        // WebSocket мог остаться от прежней сессии (вышли и вошли под
        // другой компанией на том же устройстве), а сообщение прийти уже
        // после переключения. Данные попали бы в кэш нового тенанта.
        final payload = decoded['data'] as Map<String, dynamic>?;
        final entityType = (payload?['entity_type'] as String?)?.toLowerCase();
        // Суперадминские сущности (organization, backup) не привязаны к текущему тенанту.
        final isSuperadminGlobal = entityType == 'organization' || entityType == 'backup';
        if (!isSuperadminGlobal) {
          final eventOrg = decoded['organization_id'] ??
              payload?['organization_id'] ??
              (payload?['entity_data'] as Map<String, dynamic>?)?['organization_id'];
          if (!TenantService.belongsToCurrentOrg(eventOrg)) {
            _enqueueAck(msgId);
            return;
          }
        }

        // Durable events must reach DataSyncService before they can be acknowledged.
        if (!_messageController.hasListener && msgId != null) {
          if (_early.length < 256) _early.add(decoded);
          return;
        }
        _emit(_messageController, decoded);
      }
    } catch (e) {
      dev.log('RealtimeService: Failed to decode message: $e', name: 'WS');
    }
  }

  void _closeSocket() {
    _cancelHandshake?.complete();
    _cancelHandshake = null;
    final subscription = _subscription;
    final channel = _channel;
    _subscription = null;
    _channel = null;
    // Closing a stalled handshake may itself hang or fail after a new
    // connection opens. Never await it or operate on a replacement channel.
    subscription?.cancel().ignore();
    try {
      channel?.sink.close().ignore();
    } catch (_) {}
  }

  void _handleDisconnect() {
    if (!_keepConnection(_connectionGeneration)) return;
    _connectionGeneration++;
    _clearSession();
    _closeSocket();

    // ADDED: Cancel the deferred backoff reset — connection failed before proving stability
    _stableConnectionTimer?.cancel();
    _stableConnectionTimer = null;

    // MODIFIED: Cancel watchdog and heartbeat
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;

    _isConnected = false;
    _emitConnectionState(false);

    // RESILIENT ONLINE-FIRST: если ConnectivityService уже подтвердил офлайн
    // или BackgroundProcessGate заморожен, не спамим сокет-попытками —
    // нас разбудит reconnectNow()/nudgedReconnect() при переходе в active.
    if (_isServerUnreachable?.call() == true ||
        (_isBackgroundAllowed != null && !_isBackgroundAllowed())) {
      dev.log(
        'RealtimeService: ⏸️ Server unreachable or gate paused — pausing WS reconnect loop',
        name: 'WS',
      );
      return;
    }

    // MODIFIED: Removed `if (_retryCount < 10)` — client now retries indefinitely.
    // MODIFIED: Max delay raised from 30s to 60s.
    // ADDED: Positive jitter (0.0–1.0s) to prevent synchronized thundering herds.
    final int baseDelay = (1 << math.min(_retryCount, 6)).clamp(1, 60);
    final double jitter = math.Random().nextDouble(); // 0.0 to 1.0 seconds
    final delay = Duration(milliseconds: (baseDelay * 1000) + (jitter * 1000).toInt());
    
    dev.log(
      'RealtimeService: Reconnecting in ${delay.inMilliseconds}ms '
      '(base: ${baseDelay}s + jitter: ${jitter.toStringAsFixed(2)}s, retry $_retryCount)',
      name: 'WS',
    );

    _reconnectTimer?.cancel();
    final generation = _connectionGeneration;
    _reconnectTimer = Timer(delay, () async {
      if (!_keepConnection(generation)) return;
      _retryCount++;
      // Частая причина разрыва — истёкший JWT: сервер закрывает соединение
      // с 1008, и подключение тем же токеном обрывается снова, бесконечно.
      // Обновляем токен перед повторной попыткой. Для первой попытки это не
      // нужно — там токен только что использовался успешно.
      if (_retryCount > 1) {
        await _refreshTokenIfNeeded();
      }
      if (!_keepConnection(generation)) return;
      await connect();
    });
  }

  void disconnect() {
    _connectionGeneration++;
    _owner = null;
    _clearSession();
    _isConnecting = false;
    // ADDED: Cancel deferred backoff reset on explicit disconnect
    _stableConnectionTimer?.cancel();
    _stableConnectionTimer = null;

    // MODIFIED: Cancel watchdog and heartbeat
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;

    _reconnectTimer?.cancel();
    _closeSocket();
    _isConnected = false;
    _emitConnectionState(false);
    dev.log('RealtimeService: Manually disconnected', name: 'WS');
  }

  // Keep the longer watchdog for desktop pauses and as a fallback.
  void _startWatchdog() {
    _watchdogTimer?.cancel();
    _lastPongReceived = DateTime.now(); // Initialize baseline

    _watchdogTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
      if (!_isConnected || _channel == null) {
        timer.cancel();
        return;
      }

      final lastPong = _lastPongReceived;
      if (lastPong != null) {
        final elapsed = DateTime.now().difference(lastPong).inSeconds;
        // 120 seconds timeout (increased to handle macOS debug pauses)
        if (elapsed > 120) {
          dev.log(
            'RealtimeService: ⚠️ Server-ping watchdog: no server activity for ${elapsed}s (timeout: 120s), reconnecting',
            name: 'WS',
          );
          _handleDisconnect();
        }
      }
    });
    dev.log('RealtimeService: Server-ping watchdog started (check: 15s, timeout: 120s)', name: 'WS');
  }

  // ADDED: Send pong with device info
  void _sendDevicePong() {
    _sendPongAsync();
  }

  /// Async implementation — async/await вместо .then()/.catchError()
  /// чтобы ошибки не проглатывались молча.
  Future<void> _sendPongAsync() async {
    final generation = _connectionGeneration;
    final channel = _channel;

    // 1. Device info — ВСЕГДА пытаемся получить
    try {
      _pongDeviceInfo = await _deviceService.getDeviceInfo();
    } catch (e) {
      logDebug('⚠️ [Pong] getDeviceInfo FAILED: $e');
      // Отправляем pong без device info — но хотя бы не теряем pong
    }

    if (!_keepConnection(generation) || !_isConnected) return;
    if (channel != null && identical(channel, _channel)) _queuePong(channel);
  }

  DeviceInfoData? _pongDeviceInfo;

  // При выходе шлюз синхронно закрывает сокет. Используем уже загруженные
  // данные устройства, а до их получения допустим обычный pong без метаданных.
  void _queuePong(WebSocketChannel channel) {
    try {
      channel.sink.add(jsonEncode({'type': 'pong', ...?_pongDeviceInfo?.toJson()}));
    } catch (e) {
      logDebug('⚠️ [Pong] WebSocket send FAILED: $e');
    }
  }

  /// Last Gasp: публичный метод для отправки финального pong с device info.
  /// Вызывается при logout и при закрытии приложения (AppLifecycleState.detached).
  /// Fire-and-forget — не ждёт ответа.
  void sendLastPong() {
    final channel = _channel;
    if (channel == null || !_isConnected || !_keepConnection(_connectionGeneration)) {
      dev.log('⚠️ [LastGasp] WebSocket не подключён — финальный pong не отправлен', name: 'WS');
      return;
    }
    dev.log('🚨 [LastGasp] Отправляем финальный pong...', name: 'WS');
    _queuePong(channel);
  }

  // After a full interval without a reply, use the next mobile ping as a
  // short probe. This tolerates slow replies without waiting for the watchdog.
  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
      if (!_isConnected || _channel == null) {
        timer.cancel();
        return;
      }

      if (AppPlatform.isMobile) {
        if (_awaitingHeartbeat) {
          nudgedReconnect(reason: 'mobile_heartbeat').ignore();
          return;
        }
        _awaitingHeartbeat = true;
      }
      try {
        dev.log('RealtimeService: Sending active client ping', name: 'WS');
        final socket = transport;
        if (socket != null) {
          if (socket.replayActive && socket.diagnostics.phase == ReplayPhase.subscribed) {
            _recycledForReplay = null;
          }
          socket.checkSubscription(
            onStalled: _recycledForReplay == _owner ? null : () {
              _recycledForReplay = _owner;
              _handleDisconnect();
            },
          );
          if (!_isConnected) return;
        }
        _channel?.sink.add(jsonEncode({'type': 'ping'}));
      } catch (e) {
        dev.log('RealtimeService: Heartbeat failed to send: $e', name: 'WS');
        _handleDisconnect();
      }
    });
  }

  void dispose() {
    // Флаг ДО disconnect(): сам disconnect эмитит connectionState, а
    // контроллеры мы сейчас закроем.
    _disposed = true;
    _refreshCoordinator.sessionChanges.removeListener(_disconnectStaleOwner);
    transport?.diagnostics.removeListener(_onReplayDiagnostics);
    _ackFlushTimer?.cancel();
    _pendingAckIds.clear();
    disconnect();
    _messageController.close();
    _reconnectController.close();
    _forceLogoutController.close();
    _permissionUpdateController.close();
    _chatReadController.close();
    _desktopNotifications.close();
    _locationPolicy.close();
    _boilerTelemetryController.close();
    _boilerTelemetryAlertController.close();
    _connectionStateController.close();
    _diagnosticsController.close();
  }
}
