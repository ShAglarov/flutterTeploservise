import 'dart:async';
import 'package:universal_io/universal_io.dart' show File;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'utils/app_theme.dart';
import 'finance/finance_home.dart';
import 'finance/finance_api.dart';
import 'finance/tasks/reminder.dart';
import 'finance/advances/api.dart';
import 'finance/advances/tasks_push.dart';
import 'utils/image_cache_budget.dart';
import 'utils/platform_info.dart';
import 'providers/theme_provider.dart';
import 'providers/app_update_provider.dart';
import 'models/permission_key.dart';
import 'utils/constants.dart';
import 'screens/map_screen.dart';
import 'widgets/operator_shortcuts.dart';
import 'widgets/session_focus_scope.dart';
import 'screens/login_screen.dart';
import 'screens/boiler_digital_twin_screen.dart';
import 'screens/residents_management_screen.dart';
import 'widgets/boiler_house/digital_twin/twin_shell_sections.dart';
import 'screens/incident_chat_screen.dart';
import 'screens/incident_detail_screen.dart';
import 'screens/qr_payments/sber_connection_screen.dart';
import 'services/incident_push_navigation.dart';
import 'services/notification_routes.dart';
import 'services/payment_push.dart';
import 'services/base_api_service.dart' show dioProvider;
import 'finance/receipts/screens.dart' show CashReceiptScreen, CashShiftsScreen;
import 'screens/payment_documents_screen.dart' show PaymentDocumentsScreen;
import 'services/sber_connection_service.dart';
import 'providers/auth_providers.dart';
import 'providers/navigation_session.dart';
import 'services/server_manager.dart';
import 'providers/cached_tile_provider.dart';

import 'services/sync_worker.dart';
import 'services/reconnect_sync.dart';
import 'services/queue_authorization.dart';
import 'services/outbox_sync_service.dart';
import 'services/background_process_gate.dart';
import 'services/realtime_service.dart';
import 'services/request_priority.dart';
import 'services/data_sync_service.dart';
import 'services/sync_service.dart';
import 'services/windows_notification_service.dart';
import 'services/mobile_push_service.dart';
import 'services/work_location_service.dart';
import 'screens/work_location_settings.dart' show myWorkLocationProvider;
import 'services/chat_read_service.dart';
import 'services/boiler_house_service.dart';
import 'services/incident_service.dart';
import 'services/location_service.dart';
import 'services/permission_service.dart';
import 'services/server_reachability_service.dart';
import 'services/user_service.dart';
import 'services/user_cache_service.dart';
import 'database/offline_identity.dart';
import 'services/offline_cache_service.dart';
import 'services/offline_tile_warmer.dart';
import 'providers/offline_edit_permission.dart';
import 'providers/connectivity_provider.dart';
import 'repositories/offline_outbox_repository.dart';
import 'repositories/sync_repository.dart';
import 'utils/chat_resilience.dart';
import 'utils/chat_route_visibility.dart';
import 'utils/offline_files.dart';
import 'providers/incident_providers.dart';
import 'providers/map_providers.dart';
import 'services/tenant_service.dart';
import 'utils/app_logger.dart';
import 'utils/global_snack.dart' show scaffoldMessengerKey;
import 'widgets/connectivity_banner.dart';
import 'widgets/windows_notification_banner.dart';
import 'widgets/auto_dismiss_scaffold_messenger.dart';

export 'utils/global_snack.dart' show scaffoldMessengerKey;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // SECURITY: в release проверка TLS-сертификата обязательна.
  // Обход доступен только в debug-сборках — см. utils/secure_http.dart (на Web — no-op)
  AppPlatform.initGlobalHttpOverrides();

  // MULTI-TENANCY: организацию поднимаем в память ПЕРВЫМ делом — от неё
  // зависит имя файла локальной БД, которое читается синхронно при её
  // открытии. Без этого первый запуск после рестарта открыл бы кэш
  // «без организации».
  await TenantService.restore();

  configureImageCache(PaintingBinding.instance.imageCache);

  await CachedTileProviderManager.instance.init();

  await AppPlatform.initMacOsWindow();

  // ============================================================
  // Инициализация ServerManager
  // ============================================================
  // Менеджер загружается до ProviderScope. Переключить сервер можно после
  // получения менеджера из провайдера, когда доступен контроллер сессии.
  late Future<void> Function() resetServerSession;
  final serverManager = ServerManagerNotifier.persisted(
    onServerSwitch: () async {
      // Очищаем токены, контекст организации и кэш пользователя при смене сервера
      await resetServerSession();
      debugPrint('🖥️ [Main] Токены и контекст тенанта очищены при смене сервера');
    },
  );
  // До подтверждения адреса ProviderScope не запускается. Не используем
  // сохранённые токены с первым сервером списка при недоступном Keychain.
  ServerEntry? recovery;
  while (true) {
    try {
      await serverManager.init(recovery: recovery);
      break;
    } on ServerStorageException catch (error) {
      final retry = Completer<ServerEntry?>();
      runApp(MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      error.choices.isEmpty
                          ? 'Не удалось прочитать настройки сервера. Разблокируйте устройство '
                              'и проверьте доступ к защищённому хранилищу.'
                          : 'Прежний сервер не определён. Выберите адрес для нового входа. '
                              'Текущий сеанс завершится, автономные данные сохранятся.',
                      textAlign: TextAlign.center,
                    ),
                    for (final entry in error.choices)
                      ListTile(
                        title: Text(entry.name),
                        subtitle: Text(entry.url),
                        onTap: () {
                          if (!retry.isCompleted) retry.complete(entry);
                        },
                      ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        if (!retry.isCompleted) retry.complete();
                      },
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ));
      recovery = await retry.future;
    }
  }

  // Устанавливаем текущие URL в AppConstants
  _syncConstants(serverManager.state);
  await UserCacheService.preload();

  // Слушаем изменения сервера для обновления AppConstants
  serverManager.addListener(() {
    _syncConstants(serverManager.state);
  });

  runApp(
    ProviderScope(
      overrides: [
        serverManagerProvider.overrideWith((ref) {
          resetServerSession = () => ref.read(authProvider.notifier).resetForServerSwitch();
          return serverManager;
        }),
      ],
      child: const MyApp(),
    ),
  );
}

/// Синхронизация AppConstants с текущим активным сервером
void _syncConstants(ServerManagerState state) {
  AppConstants.baseUrl = state.currentBaseUrl;
  AppConstants.wsBaseUrl = state.currentWsBaseUrl;
  if (kEnvApiBaseUrl.trim().isNotEmpty) {
    debugPrint('🖥️ [Main] baseUrl = ${AppConstants.baseUrl} (override via --dart-define=API_BASE_URL)');
  } else {
    debugPrint('🖥️ [Main] baseUrl = ${AppConstants.baseUrl}');
  }
}

List<NavigatorObserver> _newRootObservers() => [ChatRouteObserver()];

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  late GlobalKey<NavigatorState> _navigatorKey;
  late GlobalKey<MapScreenState> _mapKey;
  late List<NavigatorObserver> _rootObservers;
  NavigationSession? _navigation;
  late final BackgroundProcessGate _gate;
  bool _closing = false;
  StreamSubscription<Map<String, dynamic>>? _pushOpens;
  StreamSubscription<int>? _incidentHints;
  WindowsNotificationService? _windowsNotifications;
  final _pushRoutes = NotificationRoutes();
  int _tapSequence = 0;
  OfflineIdentity? _syncIdentity;
  int _sessionEpoch = 0;
  bool get _syncInitialized => _syncIdentity != null;
  StreamSubscription<Map<String, dynamic>>? _locationPolicySub;
  StreamSubscription<Map<String, dynamic>>? _permissionSub;
  StreamSubscription<String>? _forceLogoutSub;
  StreamSubscription<void>? _wsReconnectSub;
  StreamSubscription<void>? _httpProbeSub;
  StreamSubscription<String>? _interfaceTransitionSub;
  ProviderSubscription<ServerReachability>? _reachabilitySub;
  ProviderSubscription<bool>? _gateOfflineSub;
  ProviderSubscription<bool>? _offlineAccessSub;
  ProviderSubscription<SyncWorker>? _syncWorkerSub;
  ProviderSubscription<OutboxSyncService>? _outboxSyncSub;
  Timer? _periodicWarmTimer;
  bool _wasOffline = false;
  bool _catchingUp = false;
  bool _catchUpAgain = false;

  bool _sameSession(int epoch, OfflineIdentity? owner) =>
      mounted && !_closing && epoch == _sessionEpoch && owner?.user != null &&
      owner == _syncIdentity && owner == _navigation?.owner &&
      _navigation!.current(ref);

  Future<void>? _draining;
  int? _drainGeneration;

  Future<void> _resumeQueues(BackgroundProcessGate gate, int generation) {
    if (_drainGeneration == generation && _draining != null) return _draining!;
    final epoch = _sessionEpoch;
    final identity = _syncIdentity;
    bool current() => _sameSession(epoch, identity) &&
        gate.isGenerationCurrent(generation) && !ref.read(isOfflineProvider);
    if (!current()) return Future.value();
    final access = ref.read(queueAuthorizationProvider);
    _drainGeneration = generation;
    return _draining = prioritizeQueueRecovery(ref.read(requestPriorityProvider), () async {
      if (!await access.authorizeRecovery() || !current()) return;
      await syncAfterReconnect(
        worker: ref.read(syncWorkerProvider),
        sender: ref.read(outboxSyncServiceProvider),
        isCurrent: current,
        authorization: access,
      );
    }).whenComplete(() {
      if (_drainGeneration == generation) _draining = null;
    });
  }

  DateTime? _pausedAt;

  /// Связь с сервером восстановилась после offline-периода.
  ///
  /// Порядок важен:
  /// 1. Сначала отправляем СВОИ накопленные изменения и платежи кассы (`offline_outbox` + `pending_changes`).
  /// 2. Затем восстанавливаем актуальные данные из базы (изменения других пользователей:
  ///    котельные, дома, инциденты, счета, платёжные документы, УК, сотрудники).
  void _checkRecovery() {
    // Обновления интерфейса и HTTP-пробы приходят в любом порядке.
    final epoch = _sessionEpoch;
    final owner = _syncIdentity;
    scheduleMicrotask(() {
      if (!_sameSession(epoch, owner) || !_wasOffline ||
          !ref.read(backgroundProcessGateProvider).canResume ||
          ref.read(isOfflineProvider) ||
          ref.read(serverReachabilityProvider) != ServerReachability.reachable) {
        return;
      }
      _wasOffline = false;
      unawaited(_onServerBack());
    });
  }

  Future<void> _onServerBack() async {
    if (!_syncInitialized || ref.read(isOfflineProvider)) return;
    if (_catchingUp) {
      _catchUpAgain = true;
      return;
    }
    final gate = ref.read(backgroundProcessGateProvider);
    final epoch = _sessionEpoch;
    final owner = _syncIdentity;
    if (!gate.canResume || !_sameSession(epoch, owner)) return;
    _catchingUp = true;
    final gen = gate.transitionTo(
      BackgroundProcessMode.active,
      reason: 'server_back',
    );
    logDebug('🌐 [Main] Server reachable again — catching up (gen=$gen)');
    try {
      if (AppPlatform.isMobile) {
        ref.read(mobilePushServiceProvider).start();
        ref.read(workLocationServiceProvider).status().ignore();
      }
      await _resumeQueues(gate, gen);
      if (!_sameSession(epoch, owner) || !gate.isGenerationCurrent(gen)) return;
      final realtime = ref.read(realtimeServiceProvider);
      if (!realtime.isConnected) {
        realtime.reconnectNow().ignore();
      }
      await ref.read(syncServiceProvider).incrementalSync();
      if (!_sameSession(epoch, owner) || !gate.isGenerationCurrent(gen)) return;
      // После отправки очереди и синхронизации матрица могла измениться.
      // Дома доступны независимо от котельных и журнала инцидентов.
      final rights = ref.read(permissionStateProvider);
      await Future.wait([
        if (rights.hasPermission(PermissionKey.boilerHouseRead)) () async {
          try {
            await ref.read(boilerHouseServiceProvider).getAllBoilerHouses();
          } catch (e) {
            logDebug('⚠️ [Main] Post-offline boiler houses refresh failed: $e');
          }
        }(),
        if (rights.hasPermission(PermissionKey.savedLocationRead)) () async {
          try {
            await ref.read(locationServiceProvider).refreshMapLocations();
          } catch (e) {
            logDebug('⚠️ [Main] Post-offline locations refresh failed: $e');
          }
        }(),
        if (rights.hasPermission(PermissionKey.incidentRead)) () async {
          try {
            await ref.read(incidentServiceProvider).getAllIncidents();
          } catch (e) {
            logDebug('⚠️ [Main] Post-offline incident refresh failed: $e');
          }
        }(),
      ]);
      if (!_sameSession(epoch, owner) || !gate.isGenerationCurrent(gen)) return;
      ref.read(unreadCountsProvider.notifier).fetchAll().ignore();
      // force: true — гарантированно забираем изменения других пользователей в счетах и ПД.
      _warmOfflineCache(force: true);
    } catch (e) {
      logDebug('⚠️ [Main] Post-offline catch-up failed: $e');
    } finally {
      if (epoch == _sessionEpoch) {
        _catchingUp = false;
        if (_catchUpAgain) {
          _catchUpAgain = false;
          if (mounted && _syncInitialized && !ref.read(isOfflineProvider)) {
            unawaited(_onServerBack());
          }
        }
      }
    }
  }

  /// OFFLINE (Resilient Online-First + полная автономная копия БД):
  /// - ждёт загрузку И профиля, И матрицы прав (без гонки!);
  /// - реквизиты, тарифы и смена греются для всех;
  /// - полная поэтапная выгрузка базы (дома, котельные, инциденты, счета, ПД,
  ///   УК, сотрудники, тайлы карты) — для каждого активного сотрудника в пределах его прав.
  /// - защищён generation counter'ом [BackgroundProcessGate] (BUG-11).
  void _warmOfflineCache({bool force = false}) {
    final gate = ref.read(backgroundProcessGateProvider);
    if (!gate.isBackgroundWorkAllowed || ref.read(isOfflineProvider)) return;
    final gen = gate.generation;
    Future.microtask(() async {
      try {
        if (!mounted || !gate.isGenerationCurrent(gen) || ref.read(isOfflineProvider)) return;
        await Future.wait([
          ref.read(currentUserProvider.future),
          ref.read(permissionStateProvider.notifier).ensureLoaded(),
        ]);
        if (!mounted || !gate.isGenerationCurrent(gen) || ref.read(isOfflineProvider)) return;
        await ref.read(offlineCacheServiceProvider).warmResilientEssentials();
        if (!mounted || !gate.isGenerationCurrent(gen) || !ref.read(canReadOfflineProvider)) return;
        await ref.read(offlineCacheServiceProvider).warmCache(force: force);
        if (!mounted || !gate.isGenerationCurrent(gen) || ref.read(isOfflineProvider)) return;
        await ref.read(offlineTileWarmerProvider).warmAroundObjects();
      } catch (e) {
        logDebug('⚠️ [Main] Offline cache warming failed: $e');
      }
    });
  }

  /// OFFLINE (фаза 9 + Resilient Chat): фото и вложения чатов, ждавшие загрузки,
  /// чьих записей в очередях больше нет — удаляем локальные копии.
  Future<void> _cleanupOrphanedOfflinePhotos() async {
    if (kIsWeb) return;
    try {
      final identity = ref.read(offlineIdentityProvider);
      if (identity.user == null) return;
      final dir = await pendingPhotosDirectory();
      if (await dir.exists()) {
        final keep = await ref.read(syncRepositoryProvider).pendingPhotoPaths();
        await for (final entity in dir.list()) {
          if (!mounted || ref.read(offlineIdentityProvider) != identity) return;
          if (entity is File && !keep.contains(entity.path)) {
            await entity.delete();
          }
        }
      }
      final chatDir = await pendingChatAttachmentsDirectory();
      if (await chatDir.exists()) {
        final keepChat = await ref
            .read(offlineOutboxRepositoryProvider)
            .pendingChatAttachmentPaths();
        await for (final entity in chatDir.list()) {
          if (!mounted || ref.read(offlineIdentityProvider) != identity) return;
          if (entity is File && !keepChat.contains(entity.path)) {
            await entity.delete();
          }
        }
      }
    } catch (e) {
      logDebug('⚠️ [Main] Orphaned offline attachment cleanup failed: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Проверяем публичную версию сразу, не ждём открытия настроек. Подписка
    // переживает смену экранов без повторных запросов и перестройки MaterialApp.
    ref.listenManual(appUpdateVersionProvider, (_, _) {});
    // До подтверждения авторизации фоновые сетевые процессы закрыты.
    _gate = ref.read(backgroundProcessGateProvider);
    _gate.transitionTo(BackgroundProcessMode.login, reason: 'app_init');
    // Freeze the old stack before a slow logout can rebuild it with the
    // old identity and a freshly cleared tenant. Going offline is not logout.
    _gate.registerPauseHook('session_navigation', (mode) {
      if (!mounted || _closing || !_syncInitialized ||
          mode == BackgroundProcessMode.offline) {
        return;
      }
      setState(() => _closing = true);
    });
    ref.listenManual(
      authProvider.select((state) => state.status == AuthStatus.authenticated),
      (_, _) => _closing = false,
    );
    // Start the background sync worker (outgoing pending changes).
    // OFFLINE: listenManual, а не однократный read: провайдер пересоздаётся
    // при смене организации (другой файл БД), и новый экземпляр раньше
    // так и не запускался — очередь новой организации не отправлялась.
    _syncWorkerSub = ref.listenManual<SyncWorker>(
      syncWorkerProvider,
      (prev, next) {
        prev?.stop();
        next.start(syncImmediately: _syncInitialized);
      },
      fireImmediately: true,
    );
    _outboxSyncSub = ref.listenManual<OutboxSyncService>(
      outboxSyncServiceProvider,
      (prev, next) {
        prev?.stop();
        next.start(syncImmediately: _syncInitialized);
      },
      fireImmediately: true,
    );
  }

  void _cancelSessionSubscriptions() {
    _sessionEpoch++;
    _syncIdentity = null;
    _draining = null;
    _drainGeneration = null;
    unawaited(_pushOpens?.cancel());
    _pushOpens = null;
    unawaited(_incidentHints?.cancel());
    _incidentHints = null;
    _windowsNotifications?.stop();
    _windowsNotifications = null;
    _resetPushNavigation();
    _catchingUp = false;
    _wasOffline = false;
    _permissionSub?.cancel();
    _permissionSub = null;
    _locationPolicySub?.cancel();
    _locationPolicySub = null;
    _forceLogoutSub?.cancel();
    _forceLogoutSub = null;
    _wsReconnectSub?.cancel();
    _wsReconnectSub = null;
    _httpProbeSub?.cancel();
    _httpProbeSub = null;
    _interfaceTransitionSub?.cancel();
    _interfaceTransitionSub = null;
    _reachabilitySub?.close();
    _reachabilitySub = null;
    _catchUpAgain = false;
    _gateOfflineSub?.close();
    _gateOfflineSub = null;
    _offlineAccessSub?.close();
    _offlineAccessSub = null;
    _periodicWarmTimer?.cancel();
    _periodicWarmTimer = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _gate.unregisterPauseHook('session_navigation');
    _cancelSessionSubscriptions();
    _syncWorkerSub?.close();
    _outboxSyncSub?.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _windowsNotifications?.dismissBanner();
    }
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _pausedAt ??= DateTime.now();
    }
    if (state == AppLifecycleState.paused) {
      // Приложение уходит в фон / экран заблокирован.
      // Отправляем финальный pong пока WebSocket ещё жив.
      try {
        final realtimeService = ref.read(realtimeServiceProvider);
        realtimeService.sendLastPong();
        debugPrint('📱 [Main] App paused — sent last pong');
      } catch (_) {}
    }

    if (state == AppLifecycleState.resumed && _syncInitialized) {
      final gate = ref.read(backgroundProcessGateProvider);
      final epoch = _sessionEpoch;
      final owner = _syncIdentity;
      final generation = gate.generation;
      bool sameSession() => _sameSession(epoch, owner);
      bool current(int gen) => sameSession() && gate.isGenerationCurrent(gen) &&
          !ref.read(isOfflineProvider);
      if (!sameSession() || !gate.canResume) return;
      final pausedAt = _pausedAt;
      _pausedAt = null;
      final away = pausedAt == null
          ? Duration.zero
          : DateTime.now().difference(pausedAt);
      final realtime = ref.read(realtimeServiceProvider);
      final offlineNow = ref.read(isOfflineProvider);
      // После изменения разрешений в Настройках запрашиваем актуальный токен.
      if (AppPlatform.isMobile && pausedAt != null && !offlineNow &&
          ref.read(backgroundProcessGateProvider).isBackgroundWorkAllowed) {
        ref.read(mobilePushServiceProvider).start();
        ref.read(workLocationServiceProvider).status().ignore();
      }

      // На macOS/Web простое переключение фокуса окна (без сна, < 5s) при живом
      // WS и онлайне не должно рвать сокет, дёргать /auth/refresh и мигать баннером,
      // но обязано тихо догнать возможный gap через checkAndFillGap / incrementalSync.
      if (!offlineNow && realtime.isConnected && away < const Duration(seconds: 5)) {
        Future.microtask(() async {
          if (!current(generation)) return;
          try {
            // iOS может прервать TCP даже при краткой блокировке. Сначала
            // проверяем сокет, иначе запрос сверки уйдёт в зависший канал.
            if (AppPlatform.isMobile && pausedAt != null) {
              await realtime.nudgedReconnect(reason: 'short_mobile_resume');
              if (!current(generation)) return;
            }
            final dataSync = ref.read(dataSyncServiceProvider);
            final syncService = ref.read(syncServiceProvider);
            final filledGap = await syncService.checkAndFillGap(dataSync.lastWSActionLogId);
            if (!filledGap && current(generation)) {
              await syncService.incrementalSync();
            }
          } catch (e) {
            debugPrint('⚠️ [Main] Lightweight resume gap-fill failed: $e');
          }
        });
        return;
      }

      // Приложение вернулось из фона / экран разблокирован:
      // проверяем реальную доступность через /api/v1/health/ping и запускаем outbox.
      debugPrint('📱 [Main] App resumed (away=${away.inSeconds}s) — probing health/ping & reconnecting');
      Future.microtask(() async {
        try {
          if (!sameSession() || gate.generation != generation) return;
          final gen = await gate.resumeAfterProbe(
            probe: ref.read(serverReachabilityProvider.notifier).probeOnAppResume,
            currentSession: sameSession,
            offline: () => ref.read(isOfflineProvider),
          );
          if (gen == null || !current(gen)) return;
          if (!_catchingUp) await _resumeQueues(gate, gen);
          if (!current(gen)) return;
          final realtimeService = ref.read(realtimeServiceProvider);
          await realtimeService.nudgedReconnect(reason: 'app_resumed');
          if (!current(gen)) return;
          await realtimeService.transport?.resume();
          if (!current(gen)) return;


          // Догоняем пропущенные данные через HTTP (checkAndFillGap + incrementalSync)
          final dataSync = ref.read(dataSyncServiceProvider);
          final syncService = ref.read(syncServiceProvider);
          final filledGap = await syncService.checkAndFillGap(dataSync.lastWSActionLogId);
          if (!filledGap && current(gen)) {
            await syncService.incrementalSync();
          }
          if (!current(gen)) return;

          // Полный reconcile инцидентов
          try {
            final incidentService = ref.read(incidentServiceProvider);
            await incidentService.getAllIncidents();
            debugPrint('✅ [Main] Post-resume sync completed');
          } catch (e) {
            debugPrint('⚠️ [Main] Post-resume incident refresh failed: $e');
          }

          if (!current(gen)) return;
          ref.read(unreadCountsProvider.notifier).fetchAll().ignore();
        } catch (e) {
          debugPrint('⚠️ [Main] Post-resume reconnect failed: $e');
        }
      });
    }

    if (state == AppLifecycleState.detached) {
      // LAST GASP: Приложение закрывается (свайп kill).
      // WebSocket может ещё быть жив — пробуем отправить финальный pong.
      try {
        final realtimeService = ref.read(realtimeServiceProvider);
        realtimeService.sendLastPong();
      } catch (_) {
        // Провайдер может быть уже disposed — не критично
      }
    }
  }

  Future<PermissionSnapshot> _pushPermissions(bool Function() current) async {
    await ref.read(permissionStateProvider.notifier).ensureLoaded();
    return current() ? ref.read(permissionStateProvider) : const PermissionSnapshot();
  }

  void _resetPushNavigation() {
    ++_tapSequence;
    _pushRoutes.reset();
  }

  Future<void> _openPush(
    Map<String, dynamic> payload,
    OfflineIdentity identity,
    bool Function() currentSession,
  ) async {
    if (!currentSession() || identity.user == null) return;
    final sequence = ++_tapSequence;
    bool current() => sequence == _tapSequence && currentSession();
    try {
      final reminder = payload['type'] == financeReminderType;
      final Route<void> route;
      bool Function()? stillAllowed;
      final advance = payload['type'] == advancePushType;
      if (advance) {
        final function = ref.read(currentOrganizationFunctionProvider);
        final generation = TenantService.sessionGeneration;
        final dio = ref.read(dioProvider);
        bool active() => current() && generation == TenantService.sessionGeneration &&
            !ref.read(isOfflineProvider) && function == ref.read(currentOrganizationFunctionProvider) &&
            identical(dio, ref.read(dioProvider));
        PermissionSnapshot? verified;
        final destination = await checkedAdvanceDestination(
          payload,
          user: identity.user!,
          organization: identity.org,
          current: active,
          refresh: () async {
            final ok = await ref.read(permissionStateProvider.notifier).verifyFromServer();
            if (!active() || !ok) return false;
            verified = ref.read(permissionStateProvider);
            return advanceAudience(verified!, function.apiValue);
          },
          check: (ticket) => ref.read(advanceApiProvider).post('/tasks/open', {'ticket': ticket}),
        );
        stillAllowed = () => active() && identical(verified, ref.read(permissionStateProvider));
        if (destination == null || !stillAllowed()) return;
        final page = financeRoute(destination);
        if (page == null) return;
        route = page as Route<void>;
      } else if (payload['type'] == paymentPushType) {
        final function = ref.read(currentOrganizationFunctionProvider);
        final dio = ref.read(dioProvider);
        final generation = TenantService.sessionGeneration;
        bool active() => current() && generation == TenantService.sessionGeneration &&
            !ref.read(isOfflineProvider) && function == ref.read(currentOrganizationFunctionProvider) &&
            identical(dio, ref.read(dioProvider));
        final target = await checkedPaymentDestination(
          payload,
          user: identity.user!,
          organization: identity.org,
          hasUk: function.hasUk,
          current: active,
          refresh: () => ref.read(permissionStateProvider.notifier).loadFromServer(),
          rights: () => ref.read(permissionCheckProvider) == PermissionCheck.confirmed
              ? ref.read(permissionStateProvider) : const PermissionSnapshot(),
          dio: dio,
        );
        if (target == null || !active()) return;
        stillAllowed = () => active() &&
            paymentDestinationAllowed(target, ref.read(permissionStateProvider), hasUk: function.hasUk);
        route = MaterialPageRoute<void>(
          settings: RouteSettings(name: '/confirmed-payment', arguments: target),
          builder: (_) => Consumer(builder: (_, view, _) {
            final rights = view.watch(permissionStateProvider);
            if (view.watch(tenantSessionProvider) != generation ||
                view.watch(offlineIdentityProvider) != identity ||
                view.watch(currentOrganizationFunctionProvider) != function ||
                view.watch(isOfflineProvider) ||
                !paymentDestinationAllowed(target, rights, hasUk: function.hasUk)) {
              return Scaffold(
                appBar: AppBar(title: const Text('Касса')),
                body: const Center(child: Text('Проверьте подключение, организацию и права доступа.')),
              );
            }
            if (!target.cashier) return const PaymentDocumentsScreen();
            final id = target.paymentId;
            return id == null ? const CashShiftsScreen() : CashReceiptScreen(paymentId: id);
          }),
        );
      } else if (payload['type'] == sberReminderType) {
        if (identity.org == null || ref.read(isOfflineProvider)) return;
        final ok = await ref.read(permissionStateProvider.notifier).verifyFromServer();
        if (!current() || !ok ||
            !canManageSber(
              ref.read(permissionStateProvider),
              hasUk: ref.read(currentOrganizationFunctionProvider).hasUk,
            )) {
          return;
        }
        final subscription = ref.listenManual(sberConnectionProvider, (_, _) {});
        try {
          final bank = subscription.read();
          if (!await bank.checkReminder(payload['ticket']) ||
              !current() ||
              !identical(bank, subscription.read())) {
            return;
          }
          route = MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/settings/sber'),
            builder: (_) => const SberConnectionScreen(),
          );
        } finally {
          subscription.close();
        }
      } else if (reminder) {
        final destination = await financeReminderTarget(
          payload,
          current: () => current() && identity.org != null &&
              ref.read(currentOrganizationFunctionProvider).hasUk,
          permissions: () async {
            final ok = await ref.read(permissionStateProvider.notifier).verifyFromServer();
            return current() && ok ? ref.read(permissionStateProvider) : const PermissionSnapshot();
          },
          api: () => ref.read(financeApiProvider),
        );
        if (destination == null || !current()) return;
        route = financeRoute(RouteSettings(name: destination))! as Route<void>;
      } else {
        final target = await pushTarget(
          payload,
          desktop: AppPlatform.isWindows,
          session: (user: identity.user!, organization: identity.org, generation: _sessionEpoch),
          current: current,
          permissions: () => _pushPermissions(current),
        );
        if (target == null || !current()) return;
        route = MaterialPageRoute<void>(
          settings: RouteSettings(arguments: target),
          builder: (_) => switch (target.destination) {
            PushDestination.chat => IncidentChatScreen(incidentId: target.id),
            PushDestination.incident => IncidentDetailScreen(incidentId: target.id),
            PushDestination.residentRequests =>
              ResidentsManagementScreen(
                initialStatusFilter: 'PENDING',
                residentId: target.id,
              ),
            PushDestination.boilerJournal => BoilerDigitalTwinScreen(
              boilerHouseId: target.id,
              initialSection: TwinSection.journal,
            ),
          },
        );
      }
      if (_navigatorKey.currentState == null) {
        await WidgetsBinding.instance.endOfFrame;
      }
      if (!current() || stillAllowed?.call() == false) return;
      final navigator = _navigatorKey.currentState;
      if (navigator == null || !navigator.mounted) return;
      await _pushRoutes.open(
        navigator,
        route,
        event: advance ? payload['event_id'] as String : null,
      );
    } catch (error) {
      logDebug('Не удалось открыть уведомление (${error.runtimeType})');
    }
  }

  /// Called once when the user is authenticated.
  /// Connects WebSocket, starts DataSyncService, runs initial incremental sync.
  void _initializeSyncPipeline(OfflineIdentity identity) {
    if (_syncInitialized) return;
    _syncIdentity = identity;
    final epoch = ++_sessionEpoch;
    // Синхронно открываем или паркуем BackgroundProcessGate ещё до microtask.
    final gate = ref.read(backgroundProcessGateProvider);
    bool currentSession() => _sameSession(epoch, identity) && gate.canResume;
    final initialOffline = ref.read(isOfflineProvider);
    gate.transitionTo(
      initialOffline
          ? BackgroundProcessMode.offline
          : BackgroundProcessMode.active,
      reason: 'sync_pipeline_init',
    );
    final initGen = gate.generation;

    Future.microtask(() async {
      if (!currentSession()) return;

      // Нажатие на уведомление доступно и без сети. При восстановлении
      // связи _onServerBack повторит регистрацию устройства.
      if (AppPlatform.isMobile) {
        final push = ref.read(mobilePushServiceProvider);
        _pushOpens = push.notificationOpens.listen(
          (data) => unawaited(_openPush(data, identity, currentSession)),
          onError: (Object error) => logDebug('Уведомления (${error.runtimeType})'),
        );
        _incidentHints = push.foregroundIncidentIds.listen((id) async {
          final generation = gate.generation;
          bool current() => currentSession() && gate.isGenerationCurrent(generation) &&
              gate.isBackgroundWorkAllowed && !ref.read(isOfflineProvider);
          if (!current()) return;
          // A banner must never navigate. The regular stream still owns replay.
          try {
            ref.read(realtimeServiceProvider).nudgedReconnect(reason: 'incident_push').ignore();
            await ref.read(dataSyncServiceProvider).refreshNotifiedIncident(id, current: current);
          } catch (error) {
            logDebug('Обновление инцидента по уведомлению отложено (${error.runtimeType})');
          }
        }, onError: (Object error) => logDebug('Уведомления инцидентов (${error.runtimeType})'));
        push.start();
        if (!initialOffline) ref.read(workLocationServiceProvider).status().ignore();
      }

      // 0. Force fresh re-read from local DB
      ref.invalidate(allIncidentsProvider);

      final realtimeService = ref.read(realtimeServiceProvider);
      if (AppPlatform.isWindows && identity.user != null) {
        final windows = ref.read(windowsNotificationServiceProvider);
        _windowsNotifications = windows;
        windows.start(
          hasUk: () => ref.read(currentOrganizationFunctionProvider).hasUk,
          isForeground: () =>
              WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
          session: (user: identity.user!, organization: identity.org, generation: epoch),
          profile: identity.folder,
          current: currentSession,
          gate: gate,
          messages: realtimeService.onDesktopNotification,
          permissions: () => _pushPermissions(currentSession),
          onOpen: (data) {
            final generation = gate.generation;
            bool stillSignedIn() => currentSession() &&
                gate.generation == generation &&
                (gate.mode == BackgroundProcessMode.active ||
                    gate.mode == BackgroundProcessMode.offline);
            unawaited(_openPush(data, identity, stillSignedIn));
          },
        );
      }
      final dataSyncService = ref.read(dataSyncServiceProvider);
      ref.read(syncServiceProvider);

      // 1. Синхронизируем BackgroundProcessGate с офлайн-состоянием:
      // при обрыве сети мгновенно гасит WS, прогрев кэша, тайлы и presence.
      _gateOfflineSub?.close();
      _gateOfflineSub = ref.listenManual<bool>(
        isOfflineProvider,
        (prev, isOffline) {
          if (!currentSession()) return;
          gate.transitionTo(
            isOffline
                ? BackgroundProcessMode.offline
                : BackgroundProcessMode.active,
            reason: isOffline ? 'connectivity_offline' : 'connectivity_online',
          );
          if (isOffline) {
            _wasOffline = true;
          } else if (prev == true) {
            _checkRecovery();
          }
        },
        fireImmediately: true,
      );

      // 1.1 Связка HTTP-зонда и смены сетевого интерфейса с WebSocket
      // (паритет с iOS Pulse: onHttpProbeSucceeded → nudgedReconnect,
      // onInterfaceTransition → сброс протухшего TCP-сокета).
      final reachabilityNotifier = ref.read(serverReachabilityProvider.notifier);
      _httpProbeSub?.cancel();
      _httpProbeSub = reachabilityNotifier.onHttpProbeSucceeded.listen((_) {
        if (!currentSession()) return;
        if (!ref.read(backgroundProcessGateProvider).isBackgroundWorkAllowed) return;
        realtimeService.nudgedReconnect(reason: 'http_probe_ok').ignore();
      });
      _interfaceTransitionSub?.cancel();
      _interfaceTransitionSub =
          reachabilityNotifier.onInterfaceTransition.listen((transition) {
        if (!currentSession()) return;
        if (!ref.read(backgroundProcessGateProvider).isBackgroundWorkAllowed) return;
        realtimeService.handleNetworkInterfaceTransition(transition).ignore();
      });

      // 1.5 КРИТИЧНО: Слушаем force_logout (деактивация/блокировка админом)
      _forceLogoutSub?.cancel();
      _forceLogoutSub = realtimeService.onForceLogout.listen((reason) {
        if (!currentSession()) return;
        logDebug('⛔ [Main] Force logout received: $reason');

        // Закрываем доступ сразу. Очистка токенов выполняется внутри
        // очереди Auth, где следующий вход не обгонит выход.
        gate.transitionTo(BackgroundProcessMode.transitioning, reason: 'force_logout');
        unawaited(ref.read(authProvider.notifier).logout(clearOfflineVault: true));

        // Показываем уведомление пользователю
        final message = reason == 'deactivated'
            ? 'Ваш аккаунт был деактивирован администратором'
            : reason == 'blocked'
                ? 'Ваш аккаунт был заблокирован администратором'
                : 'Вы были отключены: $reason';
        
        scaffoldMessengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text(message),
            duration: const Duration(seconds: 5),
            backgroundColor: Colors.red,
          ),
        );
      });

      // 2. Start DataSyncService (listens to WS messages)
      await dataSyncService.start();
      if (!currentSession()) return;
      realtimeService.transport?.bind((scopes, {required recovery, required entityIds, required actionHead}) async {
        if (!currentSession() || !ref.read(backgroundProcessGateProvider).isBackgroundWorkAllowed) {
          throw StateError('Session paused');
        }
        final accessChanged = scopes.contains('user_permission') || scopes.contains('system');
        final parallel = accessChanged && _draining != null && _drainGeneration == gate.generation;
        if (accessChanged) {
          final rights = ref.read(requestPriorityProvider).runLive(
            ref.read(permissionStateProvider.notifier).verifyAfterChange,
          );
          // При восстановлении оба чтения делят общий срок очереди.
          // Профиль можно грузить сразу. Для применения изменений всё
          // так же нужны актуальные права, для отправки — обе проверки.
          if (parallel) ref.invalidate(currentUserProvider);
          final ok = await rights;
          if (!currentSession() || !ok) {
            throw StateError('Current permissions could not be confirmed');
          }
        }
        if (!currentSession() || !ref.read(backgroundProcessGateProvider).isBackgroundWorkAllowed) {
          throw StateError('Session paused');
        }
        if (!parallel && (accessChanged || scopes.contains('user') || scopes.contains('organization'))) {
          ref.invalidate(currentUserProvider);
        }
        await ref.read(dataSyncServiceProvider).applyCommittedScopes(
          scopes, recovery: recovery, entityIds: entityIds, actionHead: actionHead,
          liveSession: () => currentSession() && ref.read(backgroundProcessGateProvider).isBackgroundWorkAllowed,
        );
        if (currentSession() && scopes.any(const {'chat_read', 'incident_comment', 'system'}.contains)) {
          await ref.read(unreadCountsProvider.notifier).fetchAll();
        }
      }, onPriority: (scopes, ids, connected) async {
        bool active() => connected() && currentSession() &&
            ref.read(backgroundProcessGateProvider).isBackgroundWorkAllowed;
        if (!active()) return;
        await ref.read(dataSyncServiceProvider).refreshPriority(scopes, ids, active);
      });

      // 2.5 Права от администратора в реальном времени.
      _permissionSub?.cancel();
      _permissionSub = realtimeService.onPermissionUpdate.listen((payload) {
        if (!currentSession()) return;
        if (!ref.read(permissionStateProvider.notifier).applyServerUpdate(payload)) return;
        // Флаг offline-доступа живёт в профиле — перечитываем и его.
        ref.invalidate(currentUserProvider);
      });

      // 2.6 OFFLINE: сервер снова доступен → догоняем всё, что пропустили.
      _reachabilitySub?.close();
      _wasOffline = initialOffline || ref.read(isOfflineProvider);
      _reachabilitySub = ref.listenManual<ServerReachability>(
        serverReachabilityProvider,
        (prev, next) {
          if (!currentSession()) return;
          if (next == ServerReachability.unreachable) {
            _wasOffline = true;
          } else if (next == ServerReachability.reachable && _wasOffline) {
            _checkRecovery();
          }
        },
        fireImmediately: true,
      );

      // 2.7 OFFLINE: как только у пользователя включается право работы без интернета
      // (при загрузке профиля или в реальном времени от админа), сразу запускаем
      // фоновую докачку базы на устройство.
      _offlineAccessSub?.close();
      _offlineAccessSub = ref.listenManual<bool>(
        canReadOfflineProvider,
        (prev, next) {
          if (next && prev != true) {
            _warmOfflineCache(force: true);
          }
        },
      );

      // Периодически (раз в 30 минут, пока онлайн и есть офлайн-право) тихо держим
      // локальную копию базы актуальной.
      _periodicWarmTimer?.cancel();
      _periodicWarmTimer = Timer.periodic(OfflineCacheService.minInterval, (_) {
        if (!currentSession()) return;
        if (!ref.read(isOfflineProvider) &&
            ref.read(backgroundProcessGateProvider).isBackgroundWorkAllowed &&
            ref.read(canReadOfflineProvider)) {
          _warmOfflineCache();
        }
      });

      _locationPolicySub?.cancel();
      if (AppPlatform.isMobile) {
        _locationPolicySub = realtimeService.onLocationPolicyChanged.listen((event) async {
          if (!currentSession() || event['user_id'] != identity.user ||
              event['organization_id'] != identity.org) {
            return;
          }
          final service = ref.read(workLocationServiceProvider);
          await service.finishPendingSync();
          if (!currentSession()) return;
          ref.invalidate(myWorkLocationProvider);
          ref.read(myWorkLocationProvider.future).ignore();
        });
      }

      // 2.8 Listen for WS reconnects → gap detection (debounced)
      DateTime? lastReconnectHandled;
      _wsReconnectSub?.cancel();
      _wsReconnectSub = realtimeService.onReconnect.listen((_) async {
        if (!currentSession()) return;
        if (!ref.read(backgroundProcessGateProvider).isBackgroundWorkAllowed) return;
        final now = DateTime.now();
        if (lastReconnectHandled != null &&
            now.difference(lastReconnectHandled!).inSeconds < 10) {
          logDebug('🔄 [Main] WS reconnected — skipping gap check (cooldown)');
          return;
        }
        lastReconnectHandled = now;
        if (AppPlatform.isMobile) {
          ref.invalidate(myWorkLocationProvider);
          ref.read(myWorkLocationProvider.future).ignore();
        }
        logDebug('🔄 [Main] WS reconnected — checking for gap');
        await ref.read(syncServiceProvider).checkAndFillGap(
          ref.read(dataSyncServiceProvider).lastWSActionLogId,
        );
        if (!currentSession() || !gate.isBackgroundWorkAllowed) return;
        
        try {
          final incidentService = ref.read(incidentServiceProvider);
          await incidentService.getAllIncidents();
          logDebug('✅ [Main] Incident reconcile on reconnect completed');
        } catch (e) {
          logDebug('⚠️ [Main] Incident reconcile on reconnect failed: $e');
        }
        
        if (currentSession()) ref.read(unreadCountsProvider.notifier).fetchAll().ignore();
      });

      // Если стартуем уже в офлайне — все подписки готовы, но сетевой шторм
      // (WS, incrementalSync, прогрев) откладываем до _onServerBack().
      if (!gate.isGenerationCurrent(initGen)) {
        logDebug('📴 [Main] Sync pipeline listeners ready (paused — gate=${gate.mode})');
        return;
      }

      // После перезапуска с сетью не будет события offline → online.
      // Начинаем отправку, когда известен сотрудник, до перезагрузки списков.
      if (!initialOffline && !_catchingUp) {
        try {
          await _resumeQueues(gate, initGen);
        } catch (e) {
          logDebug('⚠️ [Main] Startup queues deferred: $e');
        }
        if (!currentSession() || !gate.isGenerationCurrent(initGen)) return;
      }

      // 3. Connect WebSocket
      await realtimeService.connect();
      if (!currentSession() || !gate.isGenerationCurrent(initGen)) return;

      // 3.1 Run initial incremental sync (catch-up via HTTP)
      await ref.read(syncServiceProvider).incrementalSync();
      if (!currentSession() || !gate.isGenerationCurrent(initGen)) return;

      // После воспроизведения истории проверяем все разделы карты, включая
      // дома и котельные. Уже записанные полные снимки повторно не скачиваем.
      await ref.read(mapDataProvider.notifier).reconcileAfterSync();
      if (!currentSession() || !gate.isGenerationCurrent(initGen)) return;

      // 3.6 Загружаем непрочитанные сообщения чатов инцидентов сразу при старте
      ref.read(unreadCountsProvider.notifier).fetchAll().ignore();

      logDebug('✅ [Main] Sync pipeline initialized');

      // 4.5 OFFLINE: предзагрузка для работы без сети и уборка файлов.
      _warmOfflineCache();
      _cleanupOrphanedOfflinePhotos();
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    final session = ref.watch(navigationSessionProvider);
    final signedIn = session.owner != null && !_closing;
    if (!identical(_navigation, session) || (_closing && _syncInitialized)) {
      if (_navigation != null) {
        final wasSyncing = _syncInitialized;
        _cancelSessionSubscriptions();
        if (wasSyncing && AppPlatform.isMobile) {
          ref.read(mobilePushServiceProvider).cancel();
        }
        if (wasSyncing && _gate.canResume) {
          _gate.transitionTo(BackgroundProcessMode.login, reason: 'session_changed');
        }
      }
      _navigation = session;
      _navigatorKey = GlobalKey<NavigatorState>();
      // Reusing the map key would graft its State into the next stack.
      _mapKey = GlobalKey<MapScreenState>();
      _rootObservers = _newRootObservers();
    }
    final identity = session.owner;
    if (signedIn && identity != null && identity.user != null && !_syncInitialized) {
      _initializeSyncPipeline(identity);
    }

    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      navigatorKey: _navigatorKey,
      navigatorObservers: _rootObservers,
      title: 'Teplo Service',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ru'),
        Locale('en'),
      ],
      locale: const Locale('ru'),
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        final content = signedIn
            ? OperatorShortcuts(
                openPalette: () {
                  if (mounted && !_closing && session.current(ref)) {
                    _mapKey.currentState?.openCommandPalette();
                  }
                },
                child: _SafeAreaBannerOverlay(child: child),
              )
            : child;
        return AutoDismissScaffoldMessenger(
          session: signedIn ? session : null,
          key: scaffoldMessengerKey,
          child: SessionFocusScope(child: content),
        );
      },
      onGenerateRoute: signedIn ? financeRoute : null,
      home: _closing
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _getHome(authState),
    );
  }

  Widget _getHome(AuthState authState) {
    if (authState.isLoading && authState.status == AuthStatus.initial) {
      return Scaffold(
        backgroundColor: AppTheme.effectiveDarkBackground,
        body: const Center(
          child: CircularProgressIndicator(color: AppTheme.primaryBlue),
        ),
      );
    }

    if (authState.status == AuthStatus.authenticated) {
      return MapScreen(key: _mapKey);
    }

    return const LoginScreen();
  }
}

/// Накладывает полупрозрачный [ConnectivityBanner] поверх полноэкранного контента
/// (карты) и одновременно сдвигает верхний `SafeArea` дочерних виджетов вниз,
/// чтобы карта просвечивала сквозь баннер, а кнопки HUD/AppBar не перекрывались
/// (эквивалент SwiftUI `.safeAreaInset(edge: .top)` в iOS Pulse).
class _SafeAreaBannerOverlay extends StatefulWidget {
  final Widget child;

  const _SafeAreaBannerOverlay({required this.child});

  @override
  State<_SafeAreaBannerOverlay> createState() => _SafeAreaBannerOverlayState();
}

class _SafeAreaBannerOverlayState extends State<_SafeAreaBannerOverlay> {
  double _bannerHeight = 0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final extraTop = (_bannerHeight - mq.padding.top).clamp(0.0, double.infinity);

    return Stack(
      children: [
        MediaQuery(
          data: extraTop > 0
              ? mq.copyWith(
                  padding: mq.padding.copyWith(top: mq.padding.top + extraTop),
                  viewPadding: mq.viewPadding.copyWith(
                    top: mq.viewPadding.top + extraTop,
                  ),
                )
              : mq,
          child: widget.child,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ConnectivityBanner(
            includeTopPadding: true,
            onHeightChanged: (h) {
              if (!mounted || (_bannerHeight - h).abs() < 0.5) return;
              setState(() => _bannerHeight = h);
            },
          ),
        ),
        if (AppPlatform.isWindows)
          const Positioned.fill(child: WindowsNotificationBanner()),
      ],
    );
  }
}
