import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../providers/connectivity_provider.dart';
import '../utils/app_logger.dart';
import 'access_timings.dart';
import 'background_process_gate.dart';
import 'base_api_service.dart';
import 'permission_service.dart';
import 'tenant_service.dart';
import 'user_service.dart';

/// Обе очереди одной БД используют одну проверку, в том числе при ручном
/// повторе. Вход, смена владельца и потеря сети аннулируют прежний допуск.
final queueAuthorizationProvider = Provider<QueueAuthorization>((ref) {
  final owner = ref.watch(offlineIdentityProvider);
  final gate = ref.watch(backgroundProcessGateProvider);
  final session = ref.watch(tokenRefreshCoordinatorProvider);
  final tenant = ref.watch(tenantSessionProvider);
  int? confirmedSession;
  Future<bool>? rightsCheck;
  Future<bool>? joinedCheck;
  int attempt = 0;
  bool Function()? waitingForProfile;
  bool savingRights = false;

  Future<bool> awaitChecks(
    int generation,
    int gateGeneration,
    Future<bool> checking,
  ) async {
    // Сигналы от других экранов могут по очереди запустить повторную
    // проверку прав и профиля. Ждём только уже начатые запросы. Все они
    // делят один тайм-аут, одну попытку отправки и один сеанс.
    final observed = <Future<Object?>>{};
    while (ref.mounted &&
        identical(rightsCheck, checking) &&
        session.generation == generation &&
        gate.isGenerationCurrent(gateGeneration)) {
      final rights = ref.read(permissionCheckProvider);
      if (rights == PermissionCheck.checking) {
        final pending = ref
            .read(permissionStateProvider.notifier)
            .pendingVerification();
        if (pending == null || !observed.add(pending)) return false;
        joinedCheck = pending;
        if (!await pending) return false;
        continue;
      }
      if (rights != PermissionCheck.confirmed) return false;
      if (ref.read(currentUserProvider).isLoading) {
        final profile = ref.read(currentUserProvider.future);
        if (!observed.add(profile)) return false;
        await profile;
        continue;
      }
      confirmedSession = generation;
      return true;
    }
    return false;
  }

  return QueueAuthorization(
    timings: ref.watch(accessTimingsProvider),
    // read(.future) не держит провайдер активным. После invalidate от WS
    // перестройка должна продолжиться, даже если экран уже закрыт.
    observeProfile: () => ref.listen(currentUserProvider, (_, _) {}),
    gate: gate,
    isCurrent: () =>
        ref.mounted &&
        session.active &&
        tenant == TenantService.sessionGeneration &&
        owner.user != null &&
        owner.org == TenantService.currentOrganizationId &&
        owner == ref.read(offlineIdentityProvider) &&
        !ref.read(isOfflineProvider),
    verified: () =>
        confirmedSession == session.generation &&
        ref.read(permissionCheckProvider) == PermissionCheck.confirmed &&
        ref.read(permissionStateProvider).isLoaded &&
        ref.read(currentProfileConfirmedProvider),
    refresh: () async {
      final generation = session.generation;
      final gateGeneration = gate.generation;
      final current = ++attempt;
      final permissions = ref.read(permissionStateProvider.notifier);
      final joined = joinedCheck;
      // Другой экран ещё сохраняет принятые права. Не отменяем его
      // проверку и не выдаём по ней допуск после тайм-аута. Ждём её
      // в пределах единственного повтора, затем запрашиваем свежую пару.
      if (savingRights &&
          joined != null &&
          identical(joined, permissions.pendingVerification())) {
        savingRights = false;
        if (!await joined ||
            current != attempt ||
            !ref.mounted ||
            generation != session.generation ||
            !gate.isGenerationCurrent(gateGeneration) ||
            ref.read(permissionCheckProvider) != PermissionCheck.confirmed) {
          return false;
        }
      }
      final existing = permissions.pendingVerification();
      final checking = permissions.verifyFromServer();
      joinedCheck = identical(existing, checking) ? checking : null;
      savingRights = false;
      rightsCheck = checking;
      final profile = ref.refresh(currentUserProvider.future);
      waitingForProfile = () =>
          ref.mounted &&
          generation == session.generation &&
          gate.isGenerationCurrent(gateGeneration) &&
          ref.read(permissionStateProvider).isLoaded &&
          (savingRights ||
              ref.read(permissionCheckProvider) == PermissionCheck.confirmed) &&
          (savingRights && ref.read(currentProfileConfirmedProvider) ||
              ref.read(currentUserProvider).isLoading &&
                  identical(profile, ref.read(currentUserProvider.future)));
      final results = await Future.wait([checking, profile.then((_) => true)]);
      if (!results.first) return false;

      return awaitChecks(generation, gateGeneration, checking);
    },
    recheck: () async {
      final checking = rightsCheck;
      if (confirmedSession != session.generation || checking == null) {
        return false;
      }
      return awaitChecks(session.generation, gate.generation, checking);
    },
    waitingForProfile: () => waitingForProfile?.call() == true,
    onVerificationTimeout: () {
      attempt++;
      final pending = rightsCheck;
      rightsCheck = null;
      if (ref.mounted && pending != null) {
        final rights = ref.read(permissionCheckProvider);
        final profilePending = ref.read(currentUserProvider).isLoading;
        logDebug(
          'Проверка очереди: права=${rights.name}, ожидание профиля=$profilePending',
        );
        final permissions = ref.read(permissionStateProvider.notifier);
        savingRights = permissions.savingAccepted(joinedCheck ?? pending);
        if (joinedCheck == null) permissions.expireVerification(pending);
      }
    },
  );
});

enum QueueAccessPhase { idle, checking, deferred }

/// Показывает и автоматическую проверку. Открытие центра не инициирует
/// запросов профиля, изменения допуска или повтора операций.
final queueAccessPhaseProvider = StreamProvider.autoDispose<QueueAccessPhase>((
  ref,
) {
  final access = ref.watch(queueAuthorizationProvider);
  return Stream.multi((events) {
    void publish() => events.add(access._phase.value);
    access._phase.addListener(publish);
    events.onCancel = () => access._phase.removeListener(publish);
    publish();
  });
});

class QueueAuthorization {
  final _phase = ValueNotifier(QueueAccessPhase.idle);
  int _checkSerial = 0;

  QueueAuthorization({
    this.timings,
    ProviderSubscription<Object?> Function()? observeProfile,
    required BackgroundProcessGate gate,
    required bool Function() isCurrent,
    required bool Function() verified,
    required Future<bool> Function() refresh,
    Future<bool> Function()? recheck,
    bool Function()? waitingForProfile,
    void Function()? onVerificationTimeout,
  }) : _gate = gate,
       _observeProfile = observeProfile,
       _onVerificationTimeout = onVerificationTimeout,
       _waitingForProfile = waitingForProfile,
       _isCurrent = isCurrent,
       _verified = verified,
       _recheck = recheck,
       _refresh = refresh;

  final AccessTimings? timings;
  final ProviderSubscription<Object?> Function()? _observeProfile;
  final BackgroundProcessGate _gate;
  final bool Function() _isCurrent;
  final bool Function() _verified;
  final Future<bool> Function() _refresh;
  final Future<bool> Function()? _recheck;
  final void Function()? _onVerificationTimeout;
  final bool Function()? _waitingForProfile;
  Future<bool>? _expired;
  int? _granted;
  int? _checking;
  Future<bool>? _pending;

  bool get canSend =>
      _granted == _gate.generation &&
      _gate.isGenerationCurrent(_gate.generation) &&
      _isCurrent() &&
      _verified();

  /// Вызывается до чтения записей. Сами запросы /users/me и /permissions/me
  /// остаются доступны даже при отсутствии допуска к отправке.
  Future<bool> authorize({bool force = false}) {
    final generation = _gate.generation;
    if (!_gate.isGenerationCurrent(generation) || !_isCurrent()) {
      _granted = null;
      return Future.value(false);
    }
    if (_checking == generation) return _pending!;
    if (!force && canSend) return Future.value(true);
    _granted = null;
    _expired = null;
    _checking = generation;
    final result = Completer<bool>();
    _pending = result.future;
    result.complete(
      _verify(generation).whenComplete(() {
        if (_checking == generation) {
          _checking = null;
          _pending = null;
        }
      }),
    );
    return result.future;
  }

  /// Если загрузка профиля или сохранение подтверждённых прав затянулись, оба фоновых
  /// обработчика могли уже пропустить свой тик. Только при восстановлении
  /// связи один раз проверяем заново обе части допуска. Старый ответ
  /// не разрешает отправку. Отказ и смена сеанса не вызывают повтор.
  Future<bool> authorizeRecovery() async {
    final generation = _gate.generation;
    final check = authorize(force: true);
    if (await check) return true;
    if (!identical(_expired, check) ||
        !_gate.isGenerationCurrent(generation) ||
        !_isCurrent() ||
        _waitingForProfile?.call() != true) {
      return false;
    }
    return authorize();
  }

  /// Повторное чтение с другого экрана могло начаться уже во время
  /// обработки очереди. Ждём только его, не выдавая новый допуск.
  Future<bool> waitForRecheck() {
    final generation = _gate.generation;
    if (_granted != generation ||
        !_gate.isGenerationCurrent(generation) ||
        !_isCurrent() ||
        _recheck == null) {
      return Future.value(false);
    }
    return _verify(generation, recheck: true);
  }

  Future<bool> _verify(int generation, {bool recheck = false}) async {
    // Обе очереди ждут один и тот же допуск. Если зависла проверка
    // профиля, освобождаем и ожидающих whenIdle. Уже отправленные
    // изменения не прерываем и без нового допуска не повторяем.
    final measurement = timings?.start(recheck ? AccessStep.repeated : AccessStep.access);
    final serial = ++_checkSerial;
    _phase.value = QueueAccessPhase.checking;
    var passed = false;
    final cancelled = Completer<bool>();
    void cancel() {
      if (!cancelled.isCompleted) cancelled.complete(false);
    }

    final subscription = _gate.modeChanges.listen((_) {
      if (!_gate.isGenerationCurrent(generation)) cancel();
    }, onDone: cancel);
    final deadline = Timer(const Duration(seconds: 45), () {
      cancel();
      measurement?.mark(AccessStep.expired);
      if (_gate.isGenerationCurrent(generation)) {
        logDebug('Отправка отложена: профиль или права не подтверждены за 45 с');
        if (!recheck) {
          _expired = _pending;
          _onVerificationTimeout?.call();
        }
      }
    });
    ProviderSubscription<Object?>? profile;
    try {
      var checking = recheck ? _recheck!() : _refresh();
      profile = _observeProfile?.call();
      var rechecked = recheck;
      while (await Future.any<bool>([checking, cancelled.future]) &&
          _gate.isGenerationCurrent(generation) &&
          _isCurrent()) {
        if (_verified()) {
          if (!recheck) _granted = generation;
          passed = _granted == generation;
          return passed;
        }
        // Между завершением пары и выдачей допуска мог начаться новый
        // запрос. Один раз присоединяемся к нему в пределах тех же 45 с.
        if (rechecked || _recheck == null) break;
        rechecked = true;
        checking = _recheck();
      }
    } catch (error) {
      logDebug('Отправка отложена до проверки доступа: ${error.runtimeType}');
    } finally {
      deadline.cancel();
      profile?.close();
      measurement?.finish(passed ? AccessStep.accepted : AccessStep.deferred);
      unawaited(subscription.cancel());
      if (serial == _checkSerial) {
        _phase.value = passed || !_gate.isGenerationCurrent(generation)
            ? QueueAccessPhase.idle
            : QueueAccessPhase.deferred;
      }
    }
    return false;
  }
}

// Между claim и HTTP могут быть дополнительные ожидания (файл, родитель,
// разрешение ссылок в Drift). У пакетной записи бывает несколько запросов.
// Перепроверяем только запросы очереди непосредственно перед адаптером Dio.
final _deliveryGuard = Object();

/// Повтор после обновления токена использует клиент без перехватчиков.
/// Для него нужна та же проверка, что и при первой отправке.
void ensureDeliveryCurrent(RequestOptions options) {
  final current = Zone.current[_deliveryGuard] as bool Function()?;
  if (current != null && !current()) {
    throw DioException.requestCancelled(
      requestOptions: options,
      reason: _deliveryGuard,
      stackTrace: StackTrace.current,
    );
  }
}

class _DeliveryInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    try {
      ensureDeliveryCurrent(options);
    } on DioException catch (error) {
      handler.reject(error);
      return;
    }
    handler.next(options);
  }
}

bool deliveryPaused(Object error) =>
    error is DioException && identical(error.error, _deliveryGuard);

Future<T> guardDelivery<T>(
  Dio dio,
  QueueAuthorization? access,
  Future<T> Function() action, {
  bool? Function()? permission,
}) {
  if (access == null && permission == null) return action();
  // После первого запроса клиент мог получить дополнительные асинхронные
  // перехватчики. Проверка должна остаться последней и не дублироваться.
  if (dio.interceptors.lastOrNull is! _DeliveryInterceptor) {
    dio.interceptors.removeWhere((item) => item is _DeliveryInterceptor);
    dio.interceptors.add(_DeliveryInterceptor());
  }
  final generation = access?._gate.generation;
  final parent = Zone.current[_deliveryGuard] as bool Function()?;
  return runZoned(
    action,
    zoneValues: {
      _deliveryGuard: () =>
          (parent == null || parent()) &&
          (access == null ||
              access._gate.isGenerationCurrent(generation!) &&
                  access.canSend) &&
          (permission == null || permission() == true),
    },
  );
}
