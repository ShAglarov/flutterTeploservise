import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/screens/residents_management_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/incident_push_navigation.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'offline/fake_adapter.dart';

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

  testWidgets(
    '2.12. Выделяется только адресат, для следующей заявки вне списка доступен поиск',
    (t) async {
      t.view.physicalSize = const Size(360, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      const grant = PermissionSnapshot(
        isLoaded: true,
        permissions: {'resident.read': true},
      );
      Map<String, Object> row(int id) => {
        'id': id,
        'full_name': 'Житель $id',
        'approval_status': 'PENDING',
      };
      final server = FakeAdapter()
        ..on(
          'GET',
          '/api/v1/residents/pending-count',
          (_) => const FakeReply(200, {'count': 501}),
        )
        ..on(
          'GET',
          '/api/v1/residents',
          (request) => FakeReply(
            200,
            request.queryParameters['search'] == 'Житель 501'
                ? [row(501)]
                : List.generate(500, (index) => row(index + 1)),
          ),
        );
      final dio = fakeDio(server);
      addTearDown(dio.close);
      Future<void> open(int id) async {
        final target = await pushTarget(
          {
            'organization_id': 17,
            'recipient_ids': [8],
            'type': 'resident_registration_request',
            'resident_id': id,
          },
          desktop: true,
          session: identity,
          current: () => true,
          permissions: () async => grant,
        );
        expect(target?.destination, PushDestination.residentRequests);
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              dioProvider.overrideWithValue(dio),
              permissionStateProvider.overrideWithBuild((_, _) => grant),
            ],
            child: MaterialApp(
              home: ResidentsManagementScreen(
                initialStatusFilter: 'PENDING',
                residentId: target!.id,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(
          server.requests
              .where((r) => r.path.endsWith('/residents'))
              .last
              .queryParameters,
          containsPair('status', 'PENDING'),
        );
      }

      await open(500);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('resident-push-500')),
          matching: find.text('Житель 500'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('из уведомления'), findsOneWidget);
      expect(find.text('Найти заявку'), findsNothing);
      await open(501);
      expect(find.textContaining('из уведомления'), findsNothing);
      expect(find.textContaining('Заявка №501 не найдена'), findsOneWidget);
      await t.tap(find.text('Найти заявку'));
      await t.pumpAndSettle();
      expect(
        t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
        isTrue,
      );
      await t.enterText(find.byType(EditableText), 'Житель 501');
      await t.pump(const Duration(milliseconds: 450));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('resident-push-501')), findsOneWidget);
      expect(find.text('Найти заявку'), findsNothing);
    },
  );

  Future<IncidentPushTarget?> tap(
    Map<String, dynamic> data, [
    PermissionSnapshot snapshot = rights,
  ]) => incidentPushTarget(
    data,
    session: identity,
    current: () => true,
    permissions: () async => snapshot,
  );

  test(
    'Только Windows открывает журнал котельной и заявки по адресным событиям с актуальными правами',
    () async {
      const payload = {
        'organization_id': 17,
        'recipient_ids': [8],
        'type': 'boiler_telemetry_alert',
        'boiler_house_id': 19,
      };
      const grant = PermissionSnapshot(
        isLoaded: true,
        permissions: {'boiler_house.read': true, 'resident.read': true},
      );
      Future<PushTarget?> open(
        Map<String, dynamic> data, {
        bool desktop = true,
        PermissionSnapshot permissions = grant,
      }) => pushTarget(
        data,
        desktop: desktop,
        session: identity,
        current: () => true,
        permissions: () async => permissions,
      );
      expect(await open(payload), (
        destination: PushDestination.boilerJournal,
        id: 19,
      ));
      expect(await open(payload, desktop: false), isNull);
      expect(await open(payload, permissions: rights), isNull);
      expect(await open({...payload, 'action_user_id': 8}), isNull);
      expect(await open({...payload, 'organization_id': 18}), isNull);
      expect(await open({...payload, 'recipient_ids': null}), isNull);
      final request = {
        ...payload,
        'type': 'resident_registration_request',
        'resident_id': 75,
      };
      expect(await open(request), (
        destination: PushDestination.residentRequests,
        id: 75,
      ));
      expect(await open(request, permissions: rights), isNull);
      expect(await open(event, desktop: false, permissions: rights), (
        destination: PushDestination.chat,
        id: 55,
      ));
    },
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

  test('Чату нужны оба права чтения из загруженного снимка', () async {
    for (final snapshot in const [
      PermissionSnapshot(
        isLoaded: true,
        permissions: {'incident_comment.read': true},
      ),
      PermissionSnapshot(isLoaded: true, permissions: {'incident.read': true}),
      PermissionSnapshot(isLoaded: true, isAdmin: true),
      PermissionSnapshot(
        permissions: {'incident.read': true, 'incident_comment.read': true},
      ),
    ]) {
      expect(await tap(event, snapshot), isNull);
    }
  });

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
