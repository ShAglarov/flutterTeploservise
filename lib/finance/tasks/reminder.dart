import '../../services/permission_service.dart';
import '../destinations.dart';
import '../finance_api.dart';

const financeReminderType = 'finance_tasks';

/// A reminder is never a route to an individual document. Verify the signed-in
/// account online, even if the device has cached permissions for another user.
Future<String?> financeReminderTarget(
  Map<String, dynamic> payload, {
  required bool Function() current,
  required Future<PermissionSnapshot> Function() permissions,
  required FinanceApi Function() api,
}) async {
  final ticket = payload['ticket'];
  if (!current() ||
      payload['type'] != financeReminderType ||
      ticket is! String ||
      !RegExp(r'^[a-f0-9]{32}$').hasMatch(ticket)) {
    return null;
  }
  final rights = await permissions();
  if (!current() || !rights.isLoaded || !MoneyPage.tasks.allowed(rights)) {
    return null;
  }
  final client = api();
  final result = await client.post('/tasks/reminders/check', {
    'ticket': ticket,
  });
  if (!current() || !identical(client, api())) return null;
  return result is Map && result['available'] == true ? '/finance/tasks' : null;
}
