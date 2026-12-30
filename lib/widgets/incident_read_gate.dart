import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../providers/incident_access.dart';
import '../services/permission_service.dart';
import '../services/tenant_service.dart';

/// Убираем и содержимое, и подписки. Под открытым чатом могут оставаться
/// карточка и журнал, поэтому каждый экран закрывает только свой маршрут.
class IncidentReadGate extends ConsumerStatefulWidget {
  const IncidentReadGate({
    super.key,
    required this.child,
    this.chat = false,
    this.session,
  });

  final bool chat;

  /// Для маршрутов, получивших байты от предыдущего экрана.
  final int? session;
  final Widget child;

  @override
  ConsumerState<IncidentReadGate> createState() => _IncidentReadGateState();
}

class _IncidentReadGateState extends ConsumerState<IncidentReadGate> {
  bool get _expired =>
      widget.session != null &&
      widget.session != TenantService.sessionGeneration;

  bool _allowed(PermissionSnapshot rights) =>
      !_expired &&
      (widget.chat ? rights.canReadIncidentChat : rights.canReadIncidents);

  @override
  void initState() {
    super.initState();
    if (widget.session != null) {
      ref.listenManual(tenantSessionProvider, (_, _) {
        if (_expired) _close();
      });
    }
    ref.listenManual(permissionStateProvider, (before, after) {
      if (!_allowed(after) &&
          (after.isLoaded || before != null && _allowed(before))) {
        _close();
      }
    });
  }

  void _close() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null &&
          route.isActive &&
          !route.isFirst &&
          !_allowed(ref.read(permissionStateProvider))) {
        route.navigator?.removeRoute(route);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final rights = ref.watch(permissionStateProvider);
    if (widget.session != null) ref.watch(tenantSessionProvider);
    if (!_allowed(rights)) {
      if (rights.isLoaded || _expired) _close();
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: !rights.isLoaded
              ? const Text('Проверяем права доступа…')
              : Text(
                  widget.chat
                      ? 'Нет доступа к чату инцидента'
                      : 'Нет доступа к инцидентам',
                ),
        ),
      );
    }
    return KeyedSubtree(
      key: ValueKey(ref.watch(offlineIdentityProvider)),
      child: widget.child,
    );
  }
}
