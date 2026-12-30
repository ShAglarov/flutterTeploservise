import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'pulse_http.dart' if (dart.library.js_interop) 'pulse_http_web.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../utils/app_logger.dart';
import '../utils/constants.dart';
import 'realtime_service.dart';
import 'server_manager.dart';

/// Проверка по запросу пользователя после изменения маршрута VPN.
/// Не использует токены, старый сокет или состояние фонового мониторинга.
Future<bool> probeVpnServer(
  String baseUrl, {
  Duration timeout = const Duration(seconds: 7),
}) async {
  final uri = Uri.tryParse(baseUrl.trim());
  if (uri == null ||
      !const {'https', 'http'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      timeout <= Duration.zero) {
    return false;
  }

  final dio = createPulseDio(BaseOptions(
    connectTimeout: timeout,
    receiveTimeout: timeout,
    sendTimeout: timeout,
    followRedirects: false,
    validateStatus: (_) => true,
  ));
  try {
    final url = uri.toString().replaceFirst(RegExp(r'/+$'), '');
    // Один общий срок, включая резервный запрос к старому серверу.
    return await _pingOnce(dio, url).timeout(timeout);
  } catch (_) {
    return false;
  } finally {
    dio.close(force: true);
  }
}

Future<bool> _pingOnce(Dio dio, String baseUrl) async {
  final pingResp = await dio.get('$baseUrl/health/ping');
  final pingStatus = pingResp.statusCode ?? 599;
  // Public Wi-Fi may return a sign-in page with HTTP 200.
  if (pingStatus == 200) return pingResp.data is Map && pingResp.data['ok'] == true;
  if (pingStatus != 404) return false;

  // Fallback для старого бэкенда без /api/v1/health/ping
  final root = baseUrl.split('/api/v1').first;
  final healthResp = await dio.get('$root/health');
  final status = healthResp.statusCode ?? 599;
  return status == 200 && healthResp.data is Map && healthResp.data['status'] == 'ok';
}

/// Реальное состояние связи приложения с сервером (Resilient Online-First).
enum ConnectionStatus {
  /// Стабильная связь с сервером подтверждена.
  online,

  /// Нестабильная связь / идут повторные попытки или проверка `/health/ping`.
  reconnecting,

  /// Связи с сервером нет (нет сети или `/health/ping` не отвечает).
  offline,
}

/// Доступность СЕРВЕРА (а не только сетевого интерфейса).
///
/// Сохраняем enum для обратной совместимости с существующими провайдерами,
/// добавив промежуточное состояние [reconnecting].
enum ServerReachability { unknown, reachable, reconnecting, unreachable }

final serverReachabilityProvider =
    NotifierProvider<ServerReachabilityNotifier, ServerReachability>(
  ServerReachabilityNotifier.new,
);

/// Провайдер трёхуровневого состояния связи: `online | reconnecting | offline`.
final connectionStatusProvider = Provider<ConnectionStatus>((ref) {
  final reachability = ref.watch(serverReachabilityProvider);
  switch (reachability) {
    case ServerReachability.unreachable:
      return ConnectionStatus.offline;
    case ServerReachability.unknown:
    case ServerReachability.reconnecting:
      return ConnectionStatus.reconnecting;
    case ServerReachability.reachable:
      return ConnectionStatus.online;
  }
});

/// Алиас для единого названия сервиса мониторинга связи из ТЗ.
typedef ConnectivityService = ServerReachabilityNotifier;

class ServerReachabilityNotifier extends Notifier<ServerReachability> {
  static const _probeIntervalFast = Duration(seconds: 6);
  static const _probeTimeout = Duration(seconds: 6);
  static const defaultFailureDebounce = Duration(seconds: 2);

  /// Анти-флап (паритет с iOS Pulse `ServerReachabilityService` и `TeploserviceMap/ServerHealthMonitor`):
  /// - повторные успешные HTTP-ответы в пределах 5s не спамят UI/таймеры, но всегда обновляют `_lastSuccessAt`;
  /// - если живой HTTP-ответ был < 15s назад (`recentSuccessWindow`), одиночный ретрай или 1-й сбой
  ///   `/health/ping` НЕ мигают жёлтым баннером «Плохая связь», а тихо перепроверяются через 2s;
  /// - при живом сетевом интерфейсе `reportFailure()` сначала тихо проверяет `/health/ping` (6s, со сбросом
  ///   протухшего keep-alive сокета), и только 2 подтверждённых провала подряд переводят в `unreachable`;
  /// - при пропаже сетевого интерфейса (`hasNetwork == false`) drop мгновенный.
  static const successDebounceWindow = Duration(seconds: 5);
  static const recentTrafficGraceWindow = Duration(seconds: 15);
  static const recentSuccessWindow = Duration(seconds: 15);
  static const failureThreshold = 2;

  final Future<bool> Function()? _pingOverride;
  final DateTime Function() _clock;
  final Duration _failureDebounce;
  final int _failureThreshold;

  ServerReachabilityNotifier([
    this._pingOverride,
    DateTime Function()? clock,
    Duration failureDebounce = defaultFailureDebounce,
    int failureThreshold = ServerReachabilityNotifier.failureThreshold,
  ])  : _clock = clock ?? DateTime.now,
        _failureDebounce = failureDebounce,
        _failureThreshold = failureThreshold < 1 ? 1 : failureThreshold;

  Timer? _probeTimer;
  Timer? _debounceTimer;
  Timer? _attemptTimer;
  String _baseUrl = AppConstants.baseUrl;
  int _attempt = 0;
  Completer<bool>? _inFlightProbe;
  Dio? _probeDio;
  StreamSubscription<bool>? _wsSub;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  DateTime? _lastProbeAt;
  DateTime? _lastSuccessAt;
  int _consecutiveFailures = 0;
  bool _hasNetworkInterface = true;
  ConnectivityResult? _lastPrimaryInterface;
  bool _disposed = false;

  StreamController<void> _httpProbeSucceededController =
      StreamController<void>.broadcast();
  StreamController<String> _interfaceTransitionController =
      StreamController<String>.broadcast();

  /// Событие успешного HTTP-зонда `/health/ping` — будит WebSocket (`nudgedReconnect`).
  Stream<void> get onHttpProbeSucceeded => _httpProbeSucceededController.stream;

  /// Событие смены активного сетевого интерфейса (напр. `wifi->mobile`) —
  /// сигнал для сброса «зомби» TCP-сокета WebSocket.
  Stream<String> get onInterfaceTransition => _interfaceTransitionController.stream;

  bool get hasNetworkInterface => _hasNetworkInterface;

  @override
  ServerReachability build() {
    _disposed = false;
    // ChangeNotifier публикует адрес синхронно, до первого входа на новом
    // сервере. Слушаем его без перестройки потоков для подписчиков WebSocket.
    ServerManagerNotifier? manager;
    try {
      manager = ref.read(serverManagerProvider);
    } catch (_) {
      // Изолированный монитор без ProviderScope приложения.
    }
    if (manager != null) {
      final servers = manager;
      _baseUrl = servers.state.currentBaseUrl;
      void changed() => _selectServer(servers.state.currentBaseUrl);
      servers.addListener(changed);
      ref.onDispose(() => servers.removeListener(changed));
    }
    if (_httpProbeSucceededController.isClosed) {
      _httpProbeSucceededController = StreamController<void>.broadcast();
    }
    if (_interfaceTransitionController.isClosed) {
      _interfaceTransitionController = StreamController<String>.broadcast();
    }
    final httpCtrl = _httpProbeSucceededController;
    final ifaceCtrl = _interfaceTransitionController;
    ref.onDispose(() {
      _disposed = true;
      _probeTimer?.cancel();
      _debounceTimer?.cancel();
      _wsSub?.cancel();
      _connSub?.cancel();
      _invalidateProbe();
      if (!httpCtrl.isClosed) httpCtrl.close();
      if (!ifaceCtrl.isClosed) ifaceCtrl.close();
    });

    // WebSocket поднялся — надёжное подтверждение связи.
    if (_pingOverride == null) {
      try {
        final realtime = ref.read(realtimeServiceProvider);
        _wsSub = realtime.connectionState.listen((connected) {
          if (connected) recordSuccessFast();
        });
      } catch (_) {
        // Игнорируем в тестах с частичным Fake-моком RealtimeService.
      }

      // Смена сетевого интерфейса (Wi-Fi/LTE/none) + мгновенная проверка при старте.
      final connectivity = Connectivity();
      Future<void>(() async {
        try {
          final initial = await connectivity.checkConnectivity();
          if (_disposed) return;
          _lastPrimaryInterface = _primaryInterface(initial);
          final hasNetwork = initial.any((r) => r != ConnectivityResult.none);
          _hasNetworkInterface = hasNetwork;
          if (!hasNetwork) {
            _invalidateProbe();
            _debounceTimer?.cancel();
            _consecutiveFailures = _failureThreshold;
            _set(ServerReachability.unreachable);
            _ensureProbeTimer();
          }
        } catch (_) {
          // Игнорируем в средах без platform channel (widget-тесты).
        }
      });

      _connSub = connectivity.onConnectivityChanged.listen(handleConnectivityChanged);
    }

    return ServerReachability.unknown;
  }

  static ConnectivityResult _primaryInterface(List<ConnectivityResult> results) {
    if (results.contains(ConnectivityResult.ethernet)) return ConnectivityResult.ethernet;
    if (results.contains(ConnectivityResult.wifi)) return ConnectivityResult.wifi;
    if (results.contains(ConnectivityResult.mobile)) return ConnectivityResult.mobile;
    if (results.contains(ConnectivityResult.vpn)) return ConnectivityResult.vpn;
    for (final r in results) {
      if (r != ConnectivityResult.none) return r;
    }
    return ConnectivityResult.none;
  }

  /// Обрабатывает смену сетевого интерфейса (Wi-Fi ↔ Cellular ↔ none).
  /// Вынесено в публичный метод для детерминированного тестирования.
  void handleConnectivityChanged(List<ConnectivityResult> results) {
    if (_disposed) return;
    final hasNetwork = results.any((r) => r != ConnectivityResult.none);
    final nextInterface = _primaryInterface(results);
    final prevInterface = _lastPrimaryInterface;
    final hadNetwork = _hasNetworkInterface;

    _hasNetworkInterface = hasNetwork;
    _lastPrimaryInterface = nextInterface;

    if (!hasNetwork) {
      // Мгновенный drop в unreachable без задержек и порогов.
      _invalidateProbe();
      _debounceTimer?.cancel();
      _debounceTimer = null;
      _consecutiveFailures = _failureThreshold;
      _set(ServerReachability.unreachable);
      _ensureProbeTimer();
      return;
    }

    // Детект смены WiFi ↔ Cellular (или Ethernet) при живой сети.
    final switchedInterface = hadNetwork &&
        prevInterface != null &&
        prevInterface != ConnectivityResult.none &&
        nextInterface != ConnectivityResult.none &&
        prevInterface != nextInterface;
    if (switchedInterface) {
      final transition = '${prevInterface.name}->${nextInterface.name}';
      logDebug('📡 [Reachability] Network interface transition: $transition');
      if (!_interfaceTransitionController.isClosed) {
        _interfaceTransitionController.add(transition);
      }
      _scheduleDebouncedProbe();
      return;
    }

    if (state == ServerReachability.unreachable) {
      _set(ServerReachability.reconnecting);
      _scheduleDebouncedProbe();
    }
  }

  bool get isReachable => state != ServerReachability.unreachable;

  ConnectionStatus get connectionStatus {
    switch (state) {
      case ServerReachability.unreachable:
        return ConnectionStatus.offline;
      case ServerReachability.unknown:
      case ServerReachability.reconnecting:
        return ConnectionStatus.reconnecting;
      case ServerReachability.reachable:
        return ConnectionStatus.online;
    }
  }

  /// Быстрая фиксация успешного HTTP-ответа с 5s debounce (не грузит UI на каждом запросе),
  /// но ВСЕГДА обновляет `_lastSuccessAt`, чтобы `recentSuccessWindow` был точным.
  void recordSuccessFast() {
    if (_disposed) return;
    if (!_hasNetworkInterface) return;
    final now = _clock();
    final prevSuccess = _lastSuccessAt;
    _lastSuccessAt = now;
    _consecutiveFailures = 0;
    if (state == ServerReachability.reachable &&
        prevSuccess != null &&
        now.difference(prevSuccess) < successDebounceWindow) {
      return;
    }
    _probeTimer?.cancel();
    _probeTimer = null;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _set(ServerReachability.reachable);
  }

  /// Сервер ответил (любым статусом < 500).
  void reportSuccess() => recordSuccessFast();

  /// Идёт повторный запрос при нестабильной связи (не переводим сразу в offline).
  /// Если другой параллельный запрос только что (< 4s) успешно прошёл — игнорируем,
  /// чтобы единичный медленный/сброшенный запрос не мигал жёлтым баннером.
  void reportReconnecting() {
    if (_disposed || !_hasNetworkInterface) return;
    if (_lastSuccessAt != null &&
        _clock().difference(_lastSuccessAt!) < recentTrafficGraceWindow) {
      return;
    }
    if (state != ServerReachability.unreachable) {
      _set(ServerReachability.reconnecting);
    }
  }

  /// Запрос не дошёл до сервера после ретраев — тихо запускаем `/health/ping`.
  /// КРИТИЧНО: при живом сетевом интерфейсе НЕ мигаем баннером `reconnecting`
  /// ДО ответа `/health/ping` (один упавший тяжёлый эндпоинт ≠ пропажа связи).
  void reportFailure() {
    if (_disposed) return;
    if (!_hasNetworkInterface) {
      _debounceTimer?.cancel();
      _debounceTimer = null;
      _consecutiveFailures = _failureThreshold;
      _set(ServerReachability.unreachable);
      _ensureProbeTimer();
      return;
    }
    _scheduleDebouncedProbe();
  }

  /// Проверка при возврате приложения из фона (`AppLifecycleState.resumed`).
  Future<bool> probeOnAppResume() {
    if (state == ServerReachability.unreachable) {
      _set(ServerReachability.reconnecting);
    }
    return probeNow(force: true);
  }

  void _scheduleDebouncedProbe() {
    final now = _clock();
    if (_lastProbeAt != null &&
        now.difference(_lastProbeAt!) < _failureDebounce) {
      _debounceTimer ??= Timer(_failureDebounce, () {
        _debounceTimer = null;
        if (!_disposed) probeNow();
      });
      return;
    }
    probeNow();
  }

  void _selectServer(String url) {
    if (_disposed || url == _baseUrl) return;
    _baseUrl = url;
    _invalidateProbe();
    _probeTimer?.cancel();
    _probeTimer = null;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _lastProbeAt = null;
    _lastSuccessAt = null;
    _consecutiveFailures = 0;
    if (!_hasNetworkInterface) {
      _set(ServerReachability.unreachable);
      _ensureProbeTimer();
      return;
    }
    _set(ServerReachability.unknown);
    if (_inFlightProbe == null) unawaited(_startProbe(startup: true));
  }

  void _finishProbe(bool result) {
    _attemptTimer?.cancel();
    _attemptTimer = null;
    final pending = _inFlightProbe;
    _inFlightProbe = null;
    pending?.complete(result);
  }

  void _invalidateProbe() {
    _attempt++;
    _resetProbeDio();
    // Освобождаем ожидающих даже при зависшем fetch в браузере.
    _finishProbe(false);
  }

  bool _expireProbe(String url, int attempt) {
    if (!_current(url, attempt)) return false;
    _invalidateProbe();
    if (state == ServerReachability.reachable) return true;
    _consecutiveFailures = _failureThreshold;
    _set(ServerReachability.unreachable);
    _ensureProbeTimer();
    return false;
  }

  bool _current(String url, int attempt) =>
      !_disposed && url == _baseUrl && attempt == _attempt;

  /// Параллельные вызовы делят одну пробу до смены адреса или явного повтора.
  Future<bool> probeNow({bool force = false}) {
    if (_disposed || !_hasNetworkInterface) return Future.value(false);
    if (force) {
      _debounceTimer?.cancel();
      _debounceTimer = null;
      _invalidateProbe();
    }
    return _inFlightProbe?.future ??
        _startProbe(startup: force && state == ServerReachability.unknown);
  }

  Future<bool> _startProbe({bool startup = false}) {
    final url = _baseUrl;
    final attempt = ++_attempt;
    final pending = _inFlightProbe = Completer<bool>();
    if (startup) {
      _attemptTimer = Timer(_probeTimeout, () => _expireProbe(url, attempt));
    }
    _probe(url, attempt, startup).then((result) {
      if (_current(url, attempt)) _finishProbe(result);
    }, onError: (Object error, StackTrace stack) {
      if (!_current(url, attempt)) return;
      _attemptTimer?.cancel();
      _attemptTimer = null;
      _inFlightProbe = null;
      pending.completeError(error, stack);
    });
    return pending.future;
  }

  /// При вытеснении пробы кнопкой повтора вход ждёт последнюю попытку
  /// в пределах исходного срока. Таймаут старого запроса не закрывает новый.
  Future<bool> probeStartupFast({Duration timeout = const Duration(seconds: 2)}) async {
    final deadline = Stopwatch()..start();
    var superseded = false;
    while (!_disposed && _hasNetworkInterface) {
      if (state == ServerReachability.reachable) return true;
      final remaining = timeout - deadline.elapsed;
      if (remaining <= Duration.zero) return false;
      final url = _baseUrl;
      final running = _inFlightProbe?.future ?? _startProbe(startup: true);
      final attempt = _attempt;
      final result = await running.timeout(remaining, onTimeout: () {
        return !superseded && _expireProbe(url, attempt);
      });
      if (_current(url, attempt)) return result;
      superseded = true;
      if (_inFlightProbe == null) {
        return !_disposed && state == ServerReachability.reachable;
      }
    }
    return false;
  }

  Future<bool> _probe(String url, int attempt, bool startup) async {
    _lastProbeAt = _clock();
    final previousSuccess = _lastSuccessAt;
    final ok = await (_pingOverride?.call() ?? _ping(url, attempt));
    if (!_current(url, attempt) || !_hasNetworkInterface) return false;
    if (!ok && previousSuccess != _lastSuccessAt) return true;
    if (!ok && startup) {
      _consecutiveFailures = _failureThreshold;
      _set(ServerReachability.unreachable);
      _ensureProbeTimer();
      return false;
    }
    if (ok) {
      _consecutiveFailures = 0;
      _lastSuccessAt = _clock();
      _probeTimer?.cancel();
      _probeTimer = null;
      _debounceTimer?.cancel();
      _debounceTimer = null;
      _set(ServerReachability.reachable);
      if (!_httpProbeSucceededController.isClosed) {
        _httpProbeSucceededController.add(null);
      }
    } else {
      _consecutiveFailures++;
      final hasRecentSuccess = _lastSuccessAt != null &&
          _clock().difference(_lastSuccessAt!) < recentSuccessWindow;
      if (_hasNetworkInterface && _consecutiveFailures < _failureThreshold) {
        // Двухшаговое подтверждение при живом сетевом интерфейсе (паритет с iOS Pulse):
        // - если живой трафик был < 15s назад — остаёмся в `reachable` (не мигаем
        //   жёлтым баннером из-за единичного обрыва/VPN-переключения) и тихо
        //   перепроверяем через `_failureDebounce` (2s);
        // - если трафика давно не было — показываем `reconnecting` и подтверждаем через 2s.
        if (!hasRecentSuccess && state != ServerReachability.unreachable) {
          _set(ServerReachability.reconnecting);
        }
        _debounceTimer?.cancel();
        _debounceTimer = Timer(_failureDebounce, () {
          _debounceTimer = null;
          if (!_disposed) probeNow(force: true);
        });
      } else {
        _set(ServerReachability.unreachable);
        _ensureProbeTimer();
      }
    }
    return ok;
  }

  void _ensureProbeTimer() {
    _probeTimer ??= Timer.periodic(_probeIntervalFast, (_) => probeNow());
  }

  void _set(ServerReachability value) {
    if (_disposed || state == value) return;
    logDebug('🌐 [Reachability] $state → $value');
    state = value;
  }

  Dio _ensureProbeDio() {
    return _probeDio ??= createPulseDio(BaseOptions(
      connectTimeout: _probeTimeout,
      receiveTimeout: _probeTimeout,
      sendTimeout: _probeTimeout,
      followRedirects: false,
      validateStatus: (_) => true,
    ));
  }

  void _resetProbeDio() {
    _probeDio?.close(force: true);
    _probeDio = null;
  }

  /// Лёгкий `GET /api/v1/health/ping` (таймаут 6 сек).
  /// При обрыве старого keep-alive сокета (смена IP VPN, выход из сна) сбрасывает
  /// `_probeDio` и один раз повторяет на свежем TCP-соединении, чтобы не выдавать
  /// ложный «Плохая связь».
  Future<bool> _ping(String baseUrl, int attempt) async {
    try {
      return await _pingOnce(_ensureProbeDio(), baseUrl);
    } on DioException catch (e) {
      // Если оборвался переиспользованный keep-alive сокет (не таймаут), пробуем
      // один раз на чистом соединении.
      final isStaleSocket = e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.unknown;
      if (isStaleSocket && _current(baseUrl, attempt)) {
        _resetProbeDio();
        try {
          return await _pingOnce(_ensureProbeDio(), baseUrl);
        } catch (_) {
          if (_current(baseUrl, attempt)) _resetProbeDio();
          return false;
        }
      }
      return false;
    } catch (_) {
      if (_current(baseUrl, attempt)) _resetProbeDio();
      return false;
    }
  }
}
