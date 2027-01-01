import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/finance/finance_vault_memory.dart';
import 'package:teploservice_flutter/finance/receipts/screens.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

const _path = '/receipts/shifts';
const _reopen = 'Обновить карточку';
const _denied = 'Проверьте выбранную организацию и права доступа.';
const _baseRights = [
  'finance.read',
  'finance.cashier',
  'finance.post',
  'finance.export',
  'finance.reconcile',
];
const _moreRights = [
  ..._baseRights,
  'finance.manage',
  'finance.close',
  'finance.reopen',
  'finance.correct',
];

class _Vault extends VaultStore implements FinanceVault {
  _Vault() : super(UniqueKey().toString());
}

class _Api extends FinanceApi {
  _Api(this.version, [Dio? dio]) : super(dio ?? Dio());
  final int version;
  final reads = <String>[];
  final writes = <String>[];
  final gate = Completer<void>();
  bool wait = false;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    reads.add(path);
    final shift = {
      'id': 33,
      'account_id': 3,
      'name': 'Точка',
      'cashier_name': 'Сотрудник',
      'status': 'open',
      'opened_at': '2027-01-01',
      'opening_cents': 100,
      'income_cents': 100 * version,
      'expense_cents': 0,
      'expected_cents': 100 * (version + 1),
      'comment': 'Сведения v$version',
      'pending_count': 0,
      'can_close': true,
    };
    if (path == _path) {
      return <String, dynamic>{
        'shifts': [shift],
      };
    }
    if (path != '$_path/33') throw StateError(path);
    if (wait) await gate.future;
    return shift;
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    writes.add(path);
    throw StateError('Запись запрещена');
  }
}

class _Screen {
  int session = 1, user = 7, org = 14;
  void Function(_Api, Dio)? configure;
  var version = 1;
  var grants = _baseRights;
  final apis = <_Api>[];
  late final container = ProviderContainer(
    overrides: [
      outboxActorScopeProvider.overrideWithValue(
        const OutboxActorScope(organizationId: 14, userId: 7),
      ),
      outboxActiveItemsProvider.overrideWith((_) => Stream.value(const [])),
      currentOrganizationProvider.overrideWithBuild((_, _) => org),
      tenantSessionProvider.overrideWith((_) => session),
      offlineIdentityProvider.overrideWithBuild(
        (_, _) => (
          user: user,
          org: org,
          folder: 'local_${org}_$user',
          suffix: '_test',
        ),
      ),
      permissionStateProvider.overrideWithBuild(
        (_, _) => PermissionSnapshot(
          version: version,
          isLoaded: true,
          permissions: {for (final key in grants) key: true},
        ),
      ),
      financeApiProvider.overrideWith((ref) {
        final dio = Dio();
        final api = _Api(ref.watch(permissionStateProvider).version, dio);
        configure?.call(api, dio);
        apis.add(api);
        ref.onDispose(api.close);
        return api;
      }),
    ],
  );

  Future<void> open(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(395, 900);
    addTearDown(t.view.reset);
    addTearDown(container.dispose);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: CashShiftsScreen()),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Точка · № 33'));
    await t.pumpAndSettle();
    expect(find.text('Сведения v1'), findsOneWidget);
  }

  Future<_Api> change(WidgetTester t, List<String> rights) async {
    grants = rights;
    version++;
    container.invalidate(permissionStateProvider);
    await t.pumpAndSettle();
    expect(find.text('Сведения v1'), findsNothing);
    expect(apis.last.reads, isNot(contains('$_path/33')));
    return apis.last;
  }
}

void main() {
  testWidgets('№33 после расширения прав открывается только по явной команде', (
    t,
  ) async {
    final screen = _Screen();
    await screen.open(t);
    final api = await screen.change(t, _moreRights);
    expect(find.text(_reopen), findsOneWidget);
    api.wait = true;
    await t.tap(find.text(_reopen));
    await t.pump();
    expect(find.text('Сведения v1'), findsNothing);
    expect(find.text('Сведения v2'), findsNothing);
    api.gate.complete();
    await t.pumpAndSettle();
    expect(find.text('Сведения v2'), findsOneWidget);
    expect(api.reads.where((e) => e == '$_path/33'), hasLength(1));
    expect(screen.apis.expand((a) => a.writes), isEmpty);
  });

  testWidgets('№33 закрыта после отзыва прав', (t) async {
    final screen = _Screen();
    await screen.open(t);
    await screen.change(t, []);
    expect(find.text(_denied), findsOneWidget);
    expect(find.text(_reopen), findsNothing);
  });

  for (final boundary in [
    'организация',
    'пользователь',
    'сеанс',
    'повторный вход',
  ]) {
    testWidgets(
      '№33 не переходит в новый контекст при расширении прав · $boundary',
      (t) async {
        final screen = _Screen();
        await screen.open(t);
        final container = screen.container;
        switch (boundary) {
          case 'организация':
            screen.org++;
            container.invalidate(currentOrganizationProvider);
            container.invalidate(offlineIdentityProvider);
          case 'пользователь':
            screen.user++;
            container.invalidate(offlineIdentityProvider);
          case 'сеанс':
            screen.session++;
            container.invalidate(tenantSessionProvider);
          case 'повторный вход':
            container.read(tokenRefreshCoordinatorProvider)
              ..invalidateSession()
              ..activateSession();
        }
        await screen.change(t, _moreRights);
        expect(find.text(_denied), findsOneWidget);
        expect(find.text(_reopen), findsNothing);
      },
    );
  }

  testWidgets('№33 частичный отзыв с выдачей других прав закрывает карточку', (
    t,
  ) async {
    final screen = _Screen();
    await screen.open(t);
    await screen.change(t, ['finance.read', 'finance.manage']);
    expect(find.text(_denied), findsOneWidget);
    expect(find.text(_reopen), findsNothing);
  });

  testWidgets('№33 поздний ответ после отзыва не возвращает данные', (t) async {
    final screen = _Screen();
    await screen.open(t);
    final api = await screen.change(t, _moreRights);
    api.wait = true;
    await t.tap(find.text(_reopen));
    await t.pump();
    expect(api.reads, contains('$_path/33'));
    await screen.change(t, []);
    api.gate.complete();
    await t.pumpAndSettle();
    expect(find.text(_denied), findsOneWidget);
    expect(find.text('Сведения v2'), findsNothing);
    expect(screen.apis.expand((a) => a.writes), isEmpty);
  });

  testWidgets('№33 расширение прав не возобновляет подтверждение закрытия', (
    t,
  ) async {
    final screen = _Screen();
    await screen.open(t);
    await t.tap(find.text('Закрыть смену'));
    await t.pumpAndSettle();
    final count = find.byKey(const ValueKey('counted'));
    await t.enterText(count, '2');
    await t.pumpAndSettle();
    await t.tap(find.byType(FilledButton));
    await t.pumpAndSettle();
    expect(find.text('Подтвердить'), findsOneWidget);
    await screen.change(t, _moreRights);
    expect(find.text('Подтвердить'), findsNothing);
    expect(find.text(_reopen), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(count, findsNothing);
    expect(find.text(_reopen), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text(_reopen));
    await t.pumpAndSettle();
    expect(find.text('Сведения v2'), findsOneWidget);
    expect(count, findsNothing);
    expect(screen.apis.expand((a) => a.writes), isEmpty);
  });

  for (final offline in [true, false]) {
    testWidgets(
      offline
          ? '№33 без сети карточка после расширения прав остаётся скрытой'
          : '№33 повторно читает смену и справочник с сервера, минуя снимок',
      (t) async {
        final screen = _Screen();
        await screen.open(t);
        final vault = _Vault();
        final server = _Api(3);
        addTearDown(vault.clear);
        addTearDown(server.close);
        // Обычный get вернул бы версию 2. Только getFresh доходит до
        // транспорта, где тест выдаёт отличающуюся версию 3.
        screen.configure = (api, dio) {
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (r, handler) async {
                final path = r.path.substring('/finance'.length);
                final data = path == '/changes'
                    ? {'revision': 'one', 'changed': false}
                    : r.method == 'GET'
                    ? await server.get(path)
                    : await server.post(path, r.data);
                handler.resolve(
                  Response(requestOptions: r, statusCode: 200, data: data),
                );
              },
            ),
          );
          api.enableOffline(
            vault,
            org: screen.org,
            offline: offline,
            checkRights: () async {},
          );
        };
        final api = await screen.change(t, _moreRights);
        expect(server.reads, isEmpty);
        if (offline) {
          expect(
            t
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, _reopen),
                )
                .onPressed,
            isNull,
          );
          expect(
            find.text('Для обновления нужно подключение к сети.'),
            findsOneWidget,
          );
        } else {
          await t.tap(find.text(_reopen));
          await t.pumpAndSettle();
          expect(find.text('Сведения v2'), findsNothing);
          expect(find.text('Сведения v3'), findsOneWidget);
          expect(server.reads, unorderedEquals([_path, '$_path/33']));
        }
        expect(api.reads, isNot(contains('$_path/33')));
        expect(server.writes, isEmpty);
        expect(api.writes, isEmpty);
        await t.pumpWidget(const SizedBox.shrink());
        api.close();
      },
    );
  }
}
