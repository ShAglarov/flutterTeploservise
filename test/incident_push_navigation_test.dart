import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/services/incident_push_navigation.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

void main() {
  const identity = (user: 8, organization: 17, generation: 1);
  const rights = PermissionSnapshot(
    isLoaded: true,
    permissions: {'incident.read': true, 'incident_comment.read': true},
  );
  const event = {
    'type': 'new_comment',
    'organization_id': 17,
    'incident_id': 55,
    'action_user_id': 3,
    'recipient_ids': [8],
  };

  Future<IncidentPushTarget?> tap(
    Map<String, dynamic> data, [
    PermissionSnapshot snapshot = rights,
  ]) => incidentPushTarget(
    data,
    session: identity,
    current: () => true,
    permissions: () async => snapshot,
  );

  test('APNs открывает чат, FCM с числами в строках — тот же чат', () async {
    const target = (incidentId: 55, chat: true);
    expect(await tap(event), target);
    expect(
      await tap(event.map((key, value) => MapEntry(key, '$value'))),
      target,
    );
  });

  for (final type in [
    'incident_created',
    'incident_updated',
    'incident_resolved',
  ]) {
    test('$type открывает карточку и без доступа к чату', () async {
      const read = PermissionSnapshot(
        isLoaded: true,
        permissions: {'incident.read': true},
      );
      expect(await tap({...event, 'type': type}, read), (
        incidentId: 55,
        chat: false,
      ));
      expect(await tap(event, read), isNull);
    });
  }

  test(
    'чужие, свои, просроченные и некорректные уведомления отклоняются',
    () async {
      for (final change in [
        {'organization_id': 18},
        {'organization_id': null},
        {'incident_id': 'null'},
        {'incident_id': -1},
        {'action_user_id': '8'},
        {
          'recipient_ids': [3],
        },
        {'recipient_ids': null},
        {'recipient_ids': 'broken'},
        {'type': 'other'},
      ]) {
        expect(await tap({...event, ...change}), isNull, reason: '$change');
      }
      expect(await tap(event, const PermissionSnapshot()), isNull);
      expect(
        await tap(event, const PermissionSnapshot(isLoaded: true)),
        isNull,
      );
    },
  );

  test('смена профиля в процессе загрузки прав прерывает переход', () async {
    var current = true;
    final response = Completer<PermissionSnapshot>();
    final open = incidentPushTarget(
      event,
      session: identity,
      current: () => current,
      permissions: () => response.future,
    );
    current = false;
    response.complete(rights);
    expect(await open, isNull);
  });
}
