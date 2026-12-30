import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/access.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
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
  const desk = '/api/v1/finance/advances/access/desk';
  const drawer = {
    'id': 42,
    'kind': 'cash',
    'name': 'Касса участка теплосетей',
    'version': 3,
    'assigned': true,
    'started': true,
  };
  final commands = <Map<String, dynamic>>[];
  late FakeAdapter server;
  late AdvanceApi api;

  setUp(() {
    commands.clear();
    server = FakeAdapter();
    api = AdvanceApi(fakeDio(server));
  });
  tearDown(() => api.close());

  Future<void> open(WidgetTester tester, String grant) async {
    final scope = AdvanceScope(
      api: api,
      contextData: {
        'rights': [grant],
        'user_id': 4,
        'organization_id': 1,
      },
      refresh: () async {},
      open: (_) async {},
      upload: (kind) async => kind == 'bank' ? 39 : null,
      command: (action, body, {requestId, purchaseId, version}) async {
        commands.add({'action': action, 'body': body});
        return {
          'result': {'account_id': 42},
        };
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData.fromView(
            tester.view,
          ).copyWith(textScaler: TextScaler.linear(1.35)),
          child: Scaffold(
            body: SingleChildScrollView(child: AccessSection(scope: scope)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  test(
    '№118 Совместимость с матрицами закупок только для УК и смешанного режима',
    () {
      const raw = {
        'purchase.create': true,
        'purchase.approve': true,
        'purchase.buy': true,
        'advance.approve': false,
        'advance.bank': true,
        'finance.cashier': true,
        'finance.read': true,
        'purchase.read': true,
        'finance.export': true,
      };
      expect(
        PermissionKey.advanceKeys.intersection(PermissionKey.financeKeys),
        isEmpty,
      );
      for (final key in PermissionKey.advanceKeys) {
        expect(PermissionKey.allKeys.where((k) => k == key), hasLength(1));
      }
      for (final mode in ['uk', 'both']) {
        expect(PermissionKey.effectiveAdvanceRights(raw, mode), {
          'advance.create',
          'advance.buy',
          'advance.bank',
        });
        expect(
          PermissionKey.effectiveAdvanceRights({
            ...raw,
            'finance.post': true,
          }, mode),
          contains('advance.cash'),
        );
      }
      expect(PermissionKey.effectiveAdvanceRights(raw, 'rso'), {
        'advance.bank',
      });
      expect(PermissionKey.effectiveAdvanceRights(raw, 'unknown'), isEmpty);
    },
  );

  for (final mode in OrganizationFunction.values) {
    testWidgets(
      '№118 Назначение и явный отзыв у сотрудника ${mode.shortLabel}',
      (tester) async {
        const endpoint = '/api/v1/permissions/42';
        server
          ..on(
            'GET',
            '/api/v1/permissions/registry',
            (_) => const FakeReply(200, {
              'items': [
                {
                  'key': 'advance.buy',
                  'category': 'advance',
                  'description': 'Только свои поручения',
                },
                {
                  'key': 'purchase.buy',
                  'category': 'purchase',
                  'description': 'Закупки УК',
                },
              ],
            }),
          )
          ..on(
            'GET',
            endpoint,
            (_) => const FakeReply(200, {
              'role': 'OPERATOR',
              'is_admin': false,
              'permissions': {'purchase.buy': true},
            }),
          )
          ..on('PUT', endpoint, (request) => FakeReply(200, request.data));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              access.permissionStateProvider.overrideWith(
                () => access.ActionRights({access.PermissionKey.userManagePermissions}),
              ),
              dioProvider.overrideWithValue(fakeDio(server)),
              currentUserIdProvider.overrideWithValue(1),
              isOfflineProvider.overrideWithValue(false),
              currentOrganizationFunctionProvider.overrideWithBuild(
                (_, _) => mode,
              ),
            ],
            child: MaterialApp(
              home: const Scaffold(),
              initialRoute: '/permissions',
              routes: {
                '/permissions': (_) =>
                    const PermissionEditorScreen(userId: 42, userName: 'Иван'),
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        final toggle = find.byKey(const ValueKey('advance.buy'));
        await tester.ensureVisible(toggle);
        expect(tester.widget<SwitchListTile>(toggle).value, mode.hasUk);
        if (!mode.hasUk) {
          expect(find.text('ЗАКУПКИ ПО ИНЦИДЕНТАМ'), findsNothing);
        }
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        await press(tester, 'Сохранить');
        expect(server.requests.where((r) => r.method == 'PUT'), isEmpty);
        await tester.enterText(find.byType(TextField), 'Приказ № 9');
        await tester.pumpAndSettle();
        await press(tester, 'Применить права');
        expect(server.requests.singleWhere((r) => r.method == 'PUT').data, {
          'reason': 'Приказ № 9',
          'permissions': {'advance.buy': !mode.hasUk},
        });
      },
    );
  }

  testWidgets('№118 Прямой вход мастера не запрашивает кассу', (tester) async {
    await open(tester, 'advance.buy');
    expect(server.calls, isEmpty);
    expect(find.text('Открыть смену'), findsNothing);
  });

  testWidgets(
    '№118 Кассир открывает только назначенную смену на узком экране',
    (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      server.on(
        'GET',
        desk,
        (_) => const FakeReply(200, {
          'accounts': [
            {...drawer, 'can_open': true},
          ],
        }),
      );
      await open(tester, 'advance.cash');
      expect(find.text('Добавить кассу или счёт'), findsNothing);
      expect(find.text('Назначить ответственных'), findsNothing);
      await press(tester, 'Открыть смену');
      expect(commands, isEmpty);
      await press(tester, 'Подтвердить');
      expect(commands.single, {
        'action': 'access.open',
        'body': {'account_id': 42},
      });
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('№118 При расхождении требуется сверка и повторный пересчёт', (
    tester,
  ) async {
    const expected = {
      'shift_id': 8,
      'version': 4,
      'last_entry_id': 523,
      'expected_cents': 10501,
    };
    server.on(
      'GET',
      desk,
      (_) => const FakeReply(200, {
        'accounts': [
          {...drawer, 'shift': expected},
        ],
      }),
    );
    await open(tester, 'advance.cash');
    await press(tester, 'Закрыть смену');
    await tester.enterText(find.byType(TextField), '105');
    await tester.pumpAndSettle();
    await press(tester, 'Подтвердить');
    expect(find.text('Выберите бухгалтера для сверки.'), findsOneWidget);
    expect(commands, isEmpty);
    await tester.enterText(find.byType(TextField).first, '105,01');
    await tester.pumpAndSettle();
    await press(tester, 'Подтвердить');
    expect(commands.single, {
      'action': 'access.close',
      'body': {...expected, 'account_id': 42, 'counted_cents': 10501},
    });
  });

  testWidgets('№118 Банковский старт требует выписку и сохраняет версию', (
    tester,
  ) async {
    server.on(
      'GET',
      desk,
      (_) => const FakeReply(200, {
        'accounts': [
          {
            'id': 7,
            'name': 'Счёт РСО',
            'kind': 'bank',
            'assigned': true,
            'can_count': true,
            'version': 2,
            'started': false,
          },
        ],
      }),
    );
    await open(tester, 'advance.bank');
    await press(tester, 'Указать начальный остаток');
    await tester.enterText(find.byType(TextField).first, '2500,30');
    await tester.enterText(
      find.byKey(const ValueKey('access-reason')),
      'Выписка № 15',
    );
    await tester.pumpAndSettle();
    await press(tester, 'Подтвердить');
    expect(find.text('Приложите выписку банка.'), findsOneWidget);
    expect(commands, isEmpty);
    await press(tester, 'Приложить выписку');
    await press(tester, 'Подтвердить');
    expect(commands.single, {
      'action': 'access.count',
      'body': {
        'account_id': 7,
        'version': 2,
        'file_id': 39,
        'opening_cents': 250030,
        'reason': 'Выписка № 15',
      },
    });
  });

  testWidgets('№118 Отзыв роли закрывает уже открытую форму кассира', (
    tester,
  ) async {
    server.on(
      'GET',
      desk,
      (_) => const FakeReply(200, {
        'accounts': [
          {...drawer, 'can_open': true},
        ],
      }),
    );
    await open(tester, 'advance.cash');
    await press(tester, 'Открыть смену');
    expect(find.byType(AlertDialog), findsOneWidget);
    await open(tester, 'advance.buy');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Касса участка теплосетей'), findsNothing);
    expect(commands, isEmpty);
  });

  testWidgets('№118 Назначение ответственного с основанием в подотчёте', (
    tester,
  ) async {
    server.on(
      'GET',
      desk,
      (_) => FakeReply(200, {
        'operators': {
          'cash': [
            {'id': 9, 'name': 'Мария Васильевна'},
          ],
        },
        'accounts': [
          {...drawer, 'assignee_ids': [], 'assigned': false},
        ],
      }),
    );
    await open(tester, 'advance.manage');
    expect(find.text('Открыть смену'), findsNothing);
    await press(tester, 'Назначить ответственных');
    await press(tester, 'Мария Васильевна');
    await press(tester, 'Подтвердить');
    expect(commands, isEmpty);
    await tester.enterText(
      find.byKey(const ValueKey('access-reason')),
      'Локальный приказ № 5',
    );
    await tester.pumpAndSettle();
    await press(tester, 'Подтвердить');
    expect(commands.single, {
      'action': 'access.assign',
      'body': {
        'account_id': 42,
        'version': 3,
        'assignee_ids': [9],
        'reason': 'Локальный приказ № 5',
      },
    });
  });
}
