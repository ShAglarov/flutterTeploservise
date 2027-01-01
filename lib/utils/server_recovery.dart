import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../providers/connectivity_provider.dart';
import '../services/permission_service.dart';
import '../services/realtime_service.dart';
import '../services/server_reachability_service.dart';
import '../services/tenant_service.dart';

/// Для экранов, которые читают собственные GET, а не наблюдают за Drift.
/// Подписка нужна даже при пустом журнале пропущенных событий.
mixin ServerRecovery<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  Timer? _timer;
  bool _pending = false;
  StreamSubscription<void>? _socket;
  late final bool Function() _authorized;

  bool get recoveryAccess => mounted && _authorized();

  bool get recoveryAllowed =>
      recoveryAccess &&
      !ref.read(isOfflineProvider) &&
      ref.read(serverReachabilityProvider) == ServerReachability.reachable;

  /// Событие WS уже требует того же чтения. Выполняем полное обновление
  /// сразу, не запуская второй GET по таймеру или до подтверждения сети.
  bool takePendingRecovery() {
    // При отложенной инвалидации Riverpod чтение статуса сети само
    // доставит переход offline → online и поставит таймер.
    if (!recoveryAllowed || !_pending) return false;
    _timer?.cancel();
    _pending = false;
    return true;
  }

  void subscribeRecovery({
    required bool Function(PermissionSnapshot) canRead,
    required void Function() refresh,
  }) {
    final session = ref.read(tenantSessionProvider);
    final owner = ref.read(offlineIdentityProvider);
    _authorized = () =>
        session == ref.read(tenantSessionProvider) &&
        owner == ref.read(offlineIdentityProvider) &&
        canRead(ref.read(permissionStateProvider));

    // Сигналы от сети, HTTP и WS часто приходят в одном кадре. До успешной
    // проверки HTTP обычный GET может снова вернуть старую локальную копию.
    void schedule() {
      if (!mounted || _timer?.isActive == true) return;
      _pending = true;
      _timer = Timer(const Duration(milliseconds: 150), () {
        if (takePendingRecovery()) refresh();
      });
    }

    ref.listenManual(isOfflineProvider, (previous, offline) {
      if (previous == true && !offline) schedule();
    });
    ref.listenManual(serverReachabilityProvider, (_, next) {
      if (next == ServerReachability.unreachable) _pending = true;
      if (_pending && next == ServerReachability.reachable) schedule();
    }, fireImmediately: true);
    _socket = ref
        .read(realtimeServiceProvider)
        .onReconnect
        .listen((_) => schedule());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _socket?.cancel();
    super.dispose();
  }
}
