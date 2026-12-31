import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/screens/org_requisites_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

class _Rights extends Notifier<PermissionSnapshot> {
  @override
  PermissionSnapshot build() => const PermissionSnapshot();

  void grant({required bool read, bool manage = false}) {
    state = PermissionSnapshot(
      isLoaded: true,
      permissions: {
        PermissionKey.accountRead: read,
        PermissionKey.userManagePermissions: manage,
      },
    );
  }
}

void main() {
  testWidgets('Права на реквизиты меняются и в открытой форме', (t) async {
    SharedPreferences.setMockInitialValues({});
    final requests = <RequestOptions>[];
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            handler.resolve(
              Response(
                requestOptions: request,
                statusCode: 200,
                data: [
                  {
                    'id': 12,
                    'org_name': 'Учебная организация',
                    'is_default': true,
                  },
                ],
              ),
            );
          },
        ),
      );
    addTearDown(dio.close);
    final access = NotifierProvider<_Rights, PermissionSnapshot>(_Rights.new);
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        permissionStateProvider.overrideWithBuild(
          (ref, _) => ref.watch(access),
        ),
      ],
    );
    addTearDown(container.dispose);
    final rights = container.read(access.notifier);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: OrgRequisitesScreen()),
      ),
    );
    await t.pumpAndSettle();
    expect(requests, isEmpty);
    rights.grant(read: true);
    await t.pumpAndSettle();
    expect(find.text('Учебная организация'), findsOneWidget);
    expect(find.byTooltip('Добавить реквизиты'), findsNothing);
    expect(find.text('Добавить'), findsNothing);
    await t.tap(find.text('Учебная организация'));
    await t.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
    rights.grant(read: true, manage: true);
    await t.pumpAndSettle();
    await t.tap(find.text('Учебная организация'));
    await t.pumpAndSettle();
    expect(find.byType(TextFormField), findsWidgets);
    rights.grant(read: true);
    await t.pumpAndSettle();
    expect(find.text('Доступ изменился'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    await t.tap(find.text('Закрыть'));
    await t.pumpAndSettle();
    rights.grant(read: false);
    await t.pumpAndSettle();
    expect(find.text('Учебная организация'), findsNothing);
    expect(find.text('Нет доступа к реквизитам'), findsOneWidget);
    expect(requests.map((request) => request.method), ['GET']);
  });
}
