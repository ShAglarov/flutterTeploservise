import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/screens/organizations_screen.dart';
import 'package:teploservice_flutter/screens/registry_access_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import 'offline/fake_adapter.dart';

const _path = '/api/v1/organizations/12/registry-access';

Map<String, dynamic> _detail(String status, int version) => {
  'organization_name': 'test',
  'organization_id': 12,
  'organization_active': true,
  'status': status,
  'effective_status': status,
  'version': version,
  'actions': status == 'active' ? ['gji', 'publish'] : [],
  'operators': [
    if (status == 'active')
      {
        'user_id': 17,
        'actions': ['gji', 'publish'],
        'territories': [],
        'active': true,
      },
  ],
  'territories': [],
  'employees': [
    {'user_id': 17, 'name': 'Оператор', 'username': 'office'},
  ],
  'history': [],
};

Future<void> _open(
  WidgetTester t,
  FakeAdapter api,
  Widget widget,
  Size size,
) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  final dio = fakeDio(api)..transformer = SyncTransformer();
  addTearDown(dio.close);
  await t.pumpWidget(
    ProviderScope(
      overrides: [dioProvider.overrideWithValue(dio)],
      child: MaterialApp(home: widget),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, Finder target) async {
  if (target.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      target,
      240,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await TenantService.setOrganization(1, isSuperadmin: true);
  });
  tearDown(TenantService.clear);

  testWidgets(
    'Only a superadmin opens grants and the server request is online-only',
    (t) async {
      final api = FakeAdapter();
      await TenantService.setOrganization(1);
      await _open(
        t,
        api,
        const RegistryAccessScreen(organizationId: 12),
        const Size(360, 640),
      );
      expect(find.text('Нужны права суперадмина'), findsOneWidget);
      expect(api.requests, isEmpty);
    },
  );

  testWidgets('Filter the organization list by active registry access', (
    t,
  ) async {
    final api = FakeAdapter()
      ..on(
        'GET',
        '/api/v1/organizations/',
        (_) => const FakeReply(200, [
          {'id': 12, 'name': 'test', 'is_active': true},
          {'id': 13, 'name': 'Читатель', 'is_active': true},
        ]),
      )
      ..on(
        'GET',
        '/api/v1/organizations/registry-access/summary',
        (_) => const FakeReply(200, {'12': 'active'}),
      );
    await _open(t, api, const OrganizationsScreen(), const Size(920, 820));
    expect(find.text('Читатель'), findsOneWidget);
    await _tap(t, find.text('Могут вести реестр УК'));
    expect(find.text('Читатель'), findsNothing);
    expect(find.text('test'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Grant and revoke an operator with explicit confirmation', (
    t,
  ) async {
    final api = FakeAdapter();
    final changes = <Map<String, dynamic>>[];
    api.on('GET', _path, (_) => FakeReply(200, _detail('revoked', 0)));
    api.on('PUT', _path, (request) {
      final body = request.data as Map<String, dynamic>;
      changes.add(body);
      return FakeReply(200, _detail(body['status'], changes.length));
    });
    await _open(
      t,
      api,
      const RegistryAccessScreen(organizationId: 12),
      const Size(360, 720),
    );
    await _tap(t, find.byKey(const Key('registry-grant-switch')));
    await _tap(t, find.text('ГЖИ'));
    await _tap(t, find.text('Публикация'));
    expect(
      find.textContaining('Для назначения УО дайте организации и сотруднику'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Для добавления УО вручную нужны'),
      findsOneWidget,
    );
    await _tap(t, find.byKey(const Key('registry-operator-17')));
    await _tap(t, find.byKey(const Key('registry-review')));
    expect(changes, isEmpty);
    await t.enterText(find.byKey(const Key('registry-reason')), 'Назначение');
    await t.pumpAndSettle();
    await _tap(t, find.text('Подтвердить'));
    expect(changes.single['expected_version'], 0);
    expect(changes.single['operators'], [
      {
        'user_id': 17,
        'actions': ['gji', 'publish'],
        'territories': [],
      },
    ]);
    await t.drag(find.byType(ListView), const Offset(0, 1700));
    await t.pumpAndSettle();
    await _tap(t, find.text('Отозвать допуск'));
    await t.enterText(find.byKey(const Key('registry-reason')), 'Отзыв');
    await t.pumpAndSettle();
    await _tap(t, find.text('Подтвердить'));
    expect(changes.last, {
      'expected_version': 1,
      'status': 'revoked',
      'reason': 'Отзыв',
    });
    for (final request in api.requests) {
      expect(request.extra[offlineNoStoreExtraKey], isTrue);
      expect(request.extra[offlineSkipFallbackExtraKey], isTrue);
      expect(request.extra[retrySkipExtraKey], isTrue);
    }
    expect(t.takeException(), isNull);
  });
}
