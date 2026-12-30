import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/permission_key.dart';
import '../services/permission_service.dart';
import 'offline_edit_permission.dart';

extension IncidentAccess on PermissionSnapshot {
  bool get canReadIncidents =>
      isLoaded && hasPermission(PermissionKey.incidentRead);

  bool get canReadIncidentChat =>
      canReadIncidents && hasPermission(PermissionKey.incidentCommentRead);

  bool get canPostIncidentComment =>
      canReadIncidentChat && hasPermission(PermissionKey.incidentCommentCreate);
}

final canReadIncidentsProvider = permissionStateProvider.select(
  (rights) => rights.canReadIncidents,
);
final canReadIncidentChatProvider = permissionStateProvider.select(
  (rights) => rights.canReadIncidentChat,
);

final canCreateIncidentProvider = Provider<bool>((ref) {
  final rights = ref.watch(permissionStateProvider);
  return rights.isLoaded &&
      rights.hasPermission(PermissionKey.incidentCreate) &&
      ref.watch(writeAccessProvider);
});
