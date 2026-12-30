import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../models/permission_key.dart';
import '../../services/permission_service.dart';
import 'form_status.dart';

const advancePushType = 'advance_tasks';
const advancePushBody = 'Есть обновление по вашей задаче. Откройте Pulse.';

bool advanceAudience(PermissionSnapshot access, String function) =>
    access.isLoaded &&
    PermissionKey.effectiveAdvanceRights(
      access.permissions,
      function,
    ).isNotEmpty;

/// FCM sends string values. Reject mixed recipients and strip every field
/// other than the private envelope before passing it on to desktop or mobile.
Map<String, dynamic>? advanceEnvelope(
  Map<String, dynamic> data, {
  required int user,
  required int? organization,
}) {
  final ticket = data['ticket'];
  final org = data['organization_id'];
  if (user < 1 ||
      organization == null ||
      organization < 1 ||
      (org is! int && org is! String) ||
      '$org' != '$organization' ||
      data['type'] != advancePushType ||
      ticket is! String ||
      !RegExp(r'^[a-f0-9]{32}$').hasMatch(ticket) ||
      data['event_id'] != 'advance-$ticket') {
    return null;
  }
  dynamic recipients = data['recipient_ids'];
  if (recipients is String) {
    try {
      recipients = jsonDecode(recipients);
    } on FormatException {
      return null;
    }
  }
  if (recipients is! List ||
      recipients.length != 1 ||
      recipients.single is! int ||
      recipients.single != user) {
    return null;
  }
  return {
    'type': advancePushType,
    'ticket': ticket,
    'event_id': 'advance-$ticket',
    'organization_id': organization,
    'recipient_ids': [user],
  };
}

/// Routes are derived only from a new server response. No URL from a push
/// message or a local copy of a task is ever passed to the navigator.
RouteSettings? advanceTaskRoute(Map data) {
  final section = data['section'];
  final id = data['purchase_id'];
  final record = data['record_id'];
  if (!const {
        'purchases',
        'expense',
        'cash',
        'bank',
        'records',
        'activity',
        'export',
      }.contains(section) ||
      (id != null && (id is! int || id <= 0)) ||
      (id == null && section != 'records' && section != 'export') ||
      (record != null &&
          (section != 'records' || record is! int || record <= 0))) {
    return null;
  }
  return AdvanceTaskSettings(
    name: id == null ? '/finance/advances' : '/finance/advances/$id',
    arguments: <String, dynamic>{'section': section, 'record_id': ?record},
  );
}

Future<RouteSettings?> checkedAdvanceDestination(
  Map<String, dynamic> data, {
  required int user,
  required int? organization,
  required bool Function() current,
  required Future<bool> Function() refresh,
  required Future<dynamic> Function(String ticket) check,
}) async {
  final envelope = advanceEnvelope(
    data,
    user: user,
    organization: organization,
  );
  if (envelope == null || !current() || !await refresh() || !current()) {
    return null;
  }
  final result = await check(envelope['ticket'] as String);
  if (!current() ||
      result is! Map ||
      result['available'] != true ||
      result['owner_id'] != user ||
      result['organization_id'] != organization) {
    return null;
  }
  return advanceTaskRoute(result);
}
