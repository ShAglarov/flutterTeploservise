import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/permission_editor_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';

import 'offline/fake_adapter.dart';
import 'support/action_rights.dart' as access;

void main() {
  const endpoint = '/api/v1/permissions/42';
  const purchase = ValueKey(PermissionKey.purchaseApprove);
  const payroll = ValueKey(PermissionKey.payrollPay);
  late FakeAdapter server;

  setUp(() {
    server = FakeAdapter()
      ..on(
        'GET',
        '/api/v1/permissions/registry',
        (_) => FakeReply(200, {
          'items': [
            for (final key in const [
              PermissionKey.financeRead,
              PermissionKey.purchaseApprove,
              PermissionKey.payrollPay,
              PermissionKey.accountRead,
              PermissionKey.qrPaymentsReconcile,
              ...PermissionKey.legacyOnly,
            ])
              {
                'category': key.split('.').first,
                'key': key,
                'description': 'Подсказка',
              },
          ],
        }),
      )
      ..on(
        'GET',
        endpoint,
        (_) => const FakeReply(200, {
          'role': 'ADMIN',
          'is_admin': true,
          'permissions': {'purchase.approve': true, 'account.read': false},
        }),
      )
      ..on('PUT', endpoint, (request) => FakeReply(200, request.data))
      ..on(
        'GET',
        '/api/v1/permissions/presets',
        (_) => const FakeReply(200, [
          {
            'role_key': 'ADMIN',
            'display_name': 'Администратор',
            'permissions': {'purchase.approve': false, 'account.read': true},
          },
        ]),
      );
  });

  Future<void> open(WidgetTester tester, OrganizationFunction mode) async {
    tester.view.physicalSize = const Size(375, 1120);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          access.permissionStateProvider.overrideWith(
            () => access.ActionRights({access.PermissionKey.userManagePermissions}),
          ),
          dioProvider.overrideWithValue(fakeDio(server)),
          currentUserIdProvider.overrideWithValue(1),
          isOfflineProvider.overrideWithValue(false),
          currentOrganizationFunctionProvider.overrideWithBuild((_, _) => mode),
        ],
        child: MaterialApp(
          home: const Scaffold(),
          initialRoute: '/permissions',
          routes: {
            '/permissions': (_) =>
                const PermissionEditorScreen(userId: 42, userName: 'Анна'),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final key in PermissionKey.legacyOnly) {
      expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
    }
  }

  test(
    'Все индивидуальные полномочия включены в общий каталог ровно один раз',
    () {
      expect(PermissionKey.financeKeys, hasLength(18));
      for (final key in PermissionKey.financeKeys) {
        expect(
          PermissionKey.allKeys.where((item) => item == key),
          hasLength(1),
        );
      }
    },
  );

  testWidgets('Отзыв управления правами во время подтверждения не вызывает PUT', (tester) async {
    await open(tester, OrganizationFunction.uk);
    final scope = ProviderScope.containerOf(tester.element(find.byType(PermissionEditorScreen)));
    await tester.tap(find.byKey(payroll));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)),
      'Основание',
    );
    (scope.read(access.permissionStateProvider.notifier) as access.ActionRights).change({});
    await tester.pumpAndSettle();
    expect(find.text('Применить права'), findsNothing);
    expect(find.text('Основание'), findsNothing);
    expect(server.requests.where((r) => r.method == 'PUT'), isEmpty);
    expect(find.text('Нет доступа к управлению правами'), findsOneWidget);
  });

  testWidgets('УК назначает только явно выбранное право из старой матрицы', (
    tester,
  ) async {
    await open(tester, OrganizationFunction.uk);
    expect(find.text('ДОХОДЫ И РАСХОДЫ'), findsOneWidget);
    expect(find.text('ЗАКУПКИ ПО ИНЦИДЕНТАМ'), findsOneWidget);
    expect(find.text('ЗАРПЛАТА И ГПХ'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byKey(purchase)).value, isTrue);
    expect(tester.widget<SwitchListTile>(find.byKey(payroll)).value, isFalse);
    await tester.tap(find.byKey(payroll));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(server.requests.where((r) => r.method == 'PUT'), isEmpty);
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Приказ №42',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Применить права'));
    await tester.pumpAndSettle();
    expect(server.requests.singleWhere((r) => r.method == 'PUT').data, {
      'reason': 'Приказ №42',
      'permissions': {'payroll.pay': true},
    });
  });

  testWidgets('Сброс и применение пресета УК + РСО сохраняют право директора', (
    tester,
  ) async {
    await open(tester, OrganizationFunction.both);
    await tester.tap(find.text('Сбросить'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Сохранённые права на финансы'), findsOneWidget);
    expect(find.text('Будет запрещено'), findsNothing);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Пресеты ролей'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Администратор'));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(find.byKey(purchase)).value, isTrue);
    expect(tester.widget<SwitchListTile>(find.byKey(payroll)).value, isFalse);
    expect(find.text('Сохранить'), findsOneWidget);
  });

  for (final mode in OrganizationFunction.values) {
    testWidgets('QR назначается отдельно от финансов в режиме ${mode.name}', (
      tester,
    ) async {
      await open(tester, mode);
      final toggle = find.byKey(
        const ValueKey(PermissionKey.qrPaymentsReconcile),
      );
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(find.text('ПЛАТЕЖИ ПО QR'), findsOneWidget);
      expect(find.text('Сверка переводов по QR'), findsOneWidget);
      expect(find.textContaining('Лицевые счета → Создание'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(server.requests.singleWhere((r) => r.method == 'PUT').data, {
        'permissions': {'qr_payments.reconcile': true},
      });
      expect(find.byType(PermissionEditorScreen), findsNothing);
    });
  }

  testWidgets('Только РСО видит прежние права без финансовых тумблеров', (
    tester,
  ) async {
    await open(tester, OrganizationFunction.rso);
    expect(find.byType(SwitchListTile), findsNWidgets(2));
    expect(
      find.byKey(const ValueKey(PermissionKey.qrPaymentsReconcile)),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey(PermissionKey.accountRead)),
      findsOneWidget,
    );
    expect(find.byKey(purchase), findsNothing);
    expect(find.byKey(payroll), findsNothing);
  });
}
