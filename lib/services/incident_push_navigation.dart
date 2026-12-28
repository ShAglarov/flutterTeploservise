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

enum PushDestination { incident, chat, residentRequests, boilerJournal }

typedef PushTarget = ({PushDestination destination, int id});

/// У настольного клиента есть ещё два вида адресных уведомлений.
/// Проверяем одинаковые права перед показом баннера и по нажатию.
Future<PushTarget?> pushTarget(
  Map<String, dynamic> payload, {
  required bool desktop,
  required MobilePushSession session,
  required bool Function() current,
  required Future<PermissionSnapshot> Function() permissions,
}) async {
  final type = payload['type'];
  final registration = type == 'resident_registration_request';
  final telemetry =
      type == 'boiler_telemetry_alert' || type == 'boiler_telemetry_escalation';
  if (!desktop || (!registration && !telemetry)) {
    final incident = await incidentPushTarget(
      payload,
      session: session,
      current: current,
      permissions: permissions,
    );
    if (incident == null) return null;
    return (
      destination: incident.chat
          ? PushDestination.chat
          : PushDestination.incident,
      id: incident.incidentId,
    );
  }
  final id = payload[registration ? 'resident_id' : 'boiler_house_id'];
  if (!current() ||
      session.organization == null ||
      payload['organization_id'] != session.organization ||
      payload['recipient_ids'] == null ||
      !acceptsForegroundPush(payload, session) ||
      id is! int ||
      id <= 0) {
    return null;
  }
  final rights = await permissions();
  if (!current() || !rights.isLoaded) return null;
  if (registration && rights.hasPermission(PermissionKey.residentRead)) {
    return (destination: PushDestination.residentRequests, id: id);
  }
  if (telemetry &&
      (rights.hasPermission(PermissionKey.equipmentRead) ||
          rights.hasPermission(PermissionKey.boilerHouseRead))) {
    return (destination: PushDestination.boilerJournal, id: id);
  }
  return null;
}
