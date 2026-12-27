import '../models/permission_key.dart';
import 'mobile_push_service.dart';
import 'permission_service.dart';

/// События от APNs содержат числа, от FCM — их строковые представления.
/// Открываем только карточку/чат из текущей организации и с текущими правами.
typedef IncidentPushTarget = ({int incidentId, bool chat});

Future<IncidentPushTarget?> incidentPushTarget(
  Map<String, dynamic> payload, {
  required MobilePushSession session,
  required bool Function() current,
  required Future<PermissionSnapshot> Function() permissions,
}) async {
  if (!current() || !acceptsForegroundPush(payload, session)) return null;
  final type = payload['type'];
  const events = {
    'new_comment',
    'incident_created',
    'incident_updated',
    'incident_resolved',
  };
  final id = int.tryParse('${payload['incident_id']}');
  if (id == null || id < 1 || !events.contains(type)) return null;
  final chat = type == 'new_comment';
  final rights = await permissions();
  if (!current() ||
      !rights.isLoaded ||
      !rights.hasPermission(PermissionKey.incidentRead) ||
      (chat && !rights.hasPermission(PermissionKey.incidentCommentRead))) {
    return null;
  }
  return (incidentId: id, chat: chat);
}
