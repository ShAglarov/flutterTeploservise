import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/permission_service.dart';
import '../services/tenant_service.dart';

/// Открытая форма не получает права следующего сотрудника. Обработчики
/// проверяют текущее состояние повторно после выбора файла или подтверждения.
mixin SessionActionGuard<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final _openedIn = TenantService.sessionGeneration;

  bool mayAct(String key) =>
      mounted &&
      _openedIn == TenantService.sessionGeneration &&
      ref.read(permissionStateProvider).allowsAction(key);

  PermissionSnapshot watchActionRights() {
    final current = ref.watch(tenantSessionProvider);
    final rights = ref.watch(permissionStateProvider);
    return _openedIn == current ? rights : const PermissionSnapshot();
  }
}
