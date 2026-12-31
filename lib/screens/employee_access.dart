import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../models/api_models.dart';
import '../models/permission_key.dart';
import '../models/user_role.dart';
import '../providers/connectivity_provider.dart';
import '../providers/user_presence_provider.dart';
import '../services/permission_service.dart';
import '../services/tenant_service.dart';
import '../services/user_service.dart';

/// Повторный вход даже в ту же организацию создаёт новый сеанс.
final employeeSessionProvider = Provider<Object>((ref) {
  ref.watch(tenantSessionProvider);
  ref.watch(currentOrganizationProvider);
  ref.watch(offlineIdentityProvider);
  return Object();
});

final employeeActorProvider = Provider<int?>(
  (ref) => ref.watch(offlineIdentityProvider).user ?? ref.watch(currentUserIdProvider),
);

final employeeOrganizationProvider = Provider<int?>(
  (ref) => ref.watch(currentOrganizationProvider) ?? ref.watch(offlineIdentityProvider).org,
);

bool mayChangeEmployeeAccount(APIUserResponse target, int? actor, PermissionSnapshot rights) =>
    _mayManageEmployee(target, actor, rights, PermissionKey.userUpdate);

bool mayDeleteEmployee(APIUserResponse target, int? actor, PermissionSnapshot rights) =>
    rights.allowsAction(PermissionKey.userRead) &&
    _mayManageEmployee(target, actor, rights, PermissionKey.userDelete);

bool _mayManageEmployee(
  APIUserResponse target,
  int? actor,
  PermissionSnapshot rights,
  String action,
) =>
    actor != null &&
    target.id != actor &&
    target.isDeleted != true &&
    rights.allowsAction(action) &&
    (target.role != UserRole.admin || rights.isAdmin) &&
    (rights.allowsAction(PermissionKey.userManagePermissions) ||
        (target.role != UserRole.admin && !target.requiresManagePermissions));

/// Убираем всю форму вместе с контроллерами при потере доступа.
/// Диалог в отдельном маршруте проходит ту же проверку, что и карточка.
class EmployeeGuard extends ConsumerStatefulWidget {
  const EmployeeGuard({
    super.key,
    required this.child,
    this.target,
    this.permission,
    this.additionalPermission,
    this.online = false,
    this.account = false,
  });

  final Widget child;
  final APIUserResponse? target;
  final String? permission;
  final String? additionalPermission;
  final bool online;
  final bool account;

  @override
  ConsumerState<EmployeeGuard> createState() => _EmployeeGuardState();
}

class _EmployeeGuardState extends ConsumerState<EmployeeGuard> {
  late final Object _session = ref.read(employeeSessionProvider);
  bool _expired = false;

  @override
  Widget build(BuildContext context) {
    final rights = ref.watch(permissionStateProvider);
    ref.listen(employeeActorProvider, (previous, next) {
      if (previous != null && previous != next) {
        setState(() => _expired = true);
      }
    });
    final actor = ref.watch(employeeActorProvider);
    final deleting = widget.permission == PermissionKey.userDelete;
    final target = widget.account || deleting
        ? ref
              .watch(usersWithPresenceProvider)
              .users
              .where((user) => user.id == widget.target?.id)
              .firstOrNull
        : widget.target;
    final org = ref.watch(employeeOrganizationProvider);
    final allowed =
        !_expired &&
        identical(_session, ref.watch(employeeSessionProvider)) &&
        (target?.organizationId == null || target!.organizationId == org) &&
        target?.isDeleted != true &&
        (rights.allowsAction(PermissionKey.userRead) || (target != null && target.id == actor)) &&
        (widget.permission == null || rights.allowsAction(widget.permission!)) &&
        (widget.additionalPermission == null ||
            rights.allowsAction(widget.additionalPermission!)) &&
        (!widget.account || (target != null && mayChangeEmployeeAccount(target, actor, rights))) &&
        (!deleting ||
            (target != null &&
                target.username == widget.target?.username &&
                mayDeleteEmployee(target, actor, rights))) &&
        (!widget.online || !ref.watch(isOfflineProvider));
    if (allowed) return KeyedSubtree(key: ValueKey(target?.id), child: widget.child);
    return Scaffold(
      appBar: AppBar(title: const Text('Пользователи')),
      body: const Center(child: Text('Проверьте организацию, подключение и права доступа.')),
    );
  }
}
