import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/finance/finance_vault_memory.dart';
import 'package:teploservice_flutter/finance/journal/forms.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

class _Vault extends VaultStore implements FinanceVault {
  _Vault() : super(UniqueKey().toString());
}

class _Grants extends PermissionStateNotifier {
  _Grants(this.cashier);
  final bool cashier;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    version: 1,
    permissions: cashier
        ? {'finance.cashier': true}
        : {'finance.read': true, 'finance.manage': true},
  );
  void revoke() => state = const PermissionSnapshot(isLoaded: true, version: 2);
}

class _Server {
  _Server(this.cashier);
  final bool cashier;
  final vault = _Vault();
  final checks = Completer<void>();
  final live = Completer<void>();
  final delayed = Completer<void>();
  Completer<void>? retry;
  DioExceptionType? retryError;
  bool invalidateAgain = false;
  final requests = <RequestOptions>[];
  int polls = 0;
  int reads = 0;
  int rights = 0;
  int get writes => requests.where((r) => r.method != 'GET').length;
  String get path => cashier ? '/journal/counts' : '/journal/accounts';
  late final grants = _Grants(cashier);
  late final api =
      FinanceApi(
        Dio()
          ..interceptors.add(
            InterceptorsWrapper(
              onRequest: (r, handler) async {
                final result = await respond(r);
                final error = retryError;
                if (error != null && r.path == '/finance$path' && reads == 3) {
                  handler.reject(
                    DioException(
                      requestOptions: r,
                      type: error,
                      response: error == DioExceptionType.badResponse
                          ? Response(requestOptions: r, statusCode: 403)
                          : null,
                    ),
                  );
                  return;
                }
                handler.resolve(
                  Response(requestOptions: r, statusCode: 200, data: result),
                );
              },
            ),
          ),
      )..enableOffline(
        vault,
        org: 1,
        offline: false,
        checkRights: () {
          rights++;
          return checks.future;
        },
      );

  Future<Object> respond(RequestOptions r) async {
    requests.add(r);
    switch (r.path) {
      case '/finance/changes':
        polls++;
        if (polls == 1) return {'revision': 'one', 'changed': false};
        await live.future;
        return {
          'revision': invalidateAgain ? 'three' : 'two',
          'changed': polls == 2,
        };
      case '/finance/context':
        return {'today': '2027-01-01'};
      case '/finance/staff':
        expect(cashier, isFalse);
        return [
          {'id': 42, 'name': 'Кассир'},
        ];
      case '/finance/journal/accounts/4/count':
        expect(r.method, 'POST');
        expect(r.data['opening_cents'], 0);
        return {'id': 4, 'version': 2};
    }
    expect(r.path, '/finance$path');
    reads++;
    final firstAfterSave = reads == 2;
    if (firstAfterSave) await delayed.future;
    if (reads == 3) await retry?.future;
    return [
      {
        'id': 4,
        'name': 'Касса №4',
        'kind': 'cash',
        'active': true,
        'balance_cents': 0,
        'opening_date': null,
        'assignee_ids': [42],
        'version': writes == 0 ? 1 : 2,
        'details': {
          if (writes > 0)
            'opening_count': {
              'opening_date': '2027-01-01',
              'opening_cents': 0,
              'opening_document': firstAfterSave
                  ? 'Запоздалая копия'
                  : 'Акт №4',
              'actor_id': 42,
              'created_at': '2027-01-01T10:00:00Z',
            },
        },
      },
    ];
  }
}

Future<void> _tap(WidgetTester t, String label) async {
  final target = find.text(label).first;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Widget _app(_Server server, {FinanceApi? replacement}) => ProviderScope(
  overrides: [
    financeApiProvider.overrideWithValue(replacement ?? server.api),
    permissionStateProvider.overrideWith(() => server.grants),
  ],
  child: const MaterialApp(home: AccountsScreen()),
);

Future<_Server> _race(WidgetTester t, {bool cashier = false}) async {
  final server = _Server(cashier);
  addTearDown(server.api.close);
  addTearDown(server.vault.clear);
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(1024, 1500);
  addTearDown(t.view.reset);
  await t.pumpWidget(_app(server));
  await t.pumpAndSettle();
  await _tap(t, 'Касса №4');
  await _tap(t, 'Пересчитать наличные');
  for (final item in {'opening': '0', 'opening_document': 'Акт №4'}.entries) {
    final field = find.byKey(ValueKey(item.key));
    await t.ensureVisible(field);
    await t.enterText(field, item.value);
  }
  await _tap(t, 'Проверить');
  await _tap(t, 'Сохранить пересчёт');
  await t.pump(const Duration(seconds: 1));
  expect(server.writes, 1);
  expect(server.reads, 2);
  expect(server.polls, 2);
  server.live.complete();
  await t.pump();
  expect(server.rights, 1);
  return server;
}

void main() {
  for (final cashier in [false, true]) {
    testWidgets(
      'Сигнал /changes во время GET после пересчёта 0 ₽, кассир=$cashier',
      (t) async {
        final server = await _race(t, cashier: cashier);
        server.delayed.complete();
        await t.pumpAndSettle();
        expect(find.textContaining('Пересчёт сохранён.'), findsOneWidget);
        expect(find.textContaining('Данные изменились.'), findsNothing);
        expect(find.textContaining('Запоздалая копия'), findsNothing);
        expect(find.text('Документ пересчёта · Акт №4'), findsOneWidget);
        expect(find.text('Пересчитать повторно'), findsOneWidget);
        expect(server.reads, 3);
        expect(server.writes, 1);
        expect(financeSyncFor(server.api)!.snapshotFor([server.path]), isNull);
        final cached = await server.vault.read(financeReadKey(server.path));
        expect(cached.toString(), contains('Акт №4'));
        expect(cached.toString(), isNot(contains('Запоздалая копия')));
        server.checks.complete();
        await t.pumpAndSettle();
        final reads = server.reads;
        await t.pump(const Duration(seconds: 20));
        await t.pumpAndSettle();
        expect(server.reads, reads);
        expect(server.writes, 1);
        server.api.close();
      },
    );
  }

  testWidgets('Отзыв прав во время смены версии исключает повтор', (t) async {
    final server = await _race(t);
    server.grants.revoke();
    await t.pump();
    server.delayed.complete();
    server.checks.complete();
    await t.pumpAndSettle();
    expect(find.textContaining('Сеанс или права изменились'), findsOneWidget);
    expect(find.textContaining('Касса №4'), findsNothing);
    expect(server.reads, 2);
    expect(server.writes, 1);
    server.api.close();
  });

  testWidgets('403 при повторном чтении скрывает счёт и удаляет снимок', (
    t,
  ) async {
    final server = await _race(t);
    server.retryError = DioExceptionType.badResponse;
    server.delayed.complete();
    await t.pumpAndSettle();
    expect(find.text('Недостаточно прав для этой операции.'), findsOneWidget);
    expect(find.textContaining('Касса №4'), findsNothing);
    expect(server.reads, 3);
    expect(server.writes, 1);
    expect(await server.vault.read(financeReadKey(server.path)), isNull);
    server.api.close();
  });

  testWidgets('Смена сеанса блокирует догоняющее чтение обоих клиентов', (
    t,
  ) async {
    final server = await _race(t);
    final replacement = _Server(false);
    addTearDown(replacement.api.close);
    addTearDown(replacement.vault.clear);
    await t.pumpWidget(_app(server, replacement: replacement.api));
    server.delayed.complete();
    server.checks.complete();
    await t.pumpAndSettle();
    expect(find.textContaining('Сеанс или права изменились'), findsOneWidget);
    expect(find.textContaining('Касса №4'), findsNothing);
    expect(server.reads, 2);
    expect(server.writes, 1);
    expect(replacement.requests, isEmpty);
    server.api.close();
  });

  testWidgets('Потеря сети после пересчёта не возвращает предыдущий остаток', (
    t,
  ) async {
    final server = await _race(t, cashier: true);
    server.retryError = DioExceptionType.connectionError;
    server.delayed.complete();
    await t.pumpAndSettle();
    expect(find.textContaining('Нет свежей копии'), findsOneWidget);
    expect(find.textContaining('Пересчёт сохранён.'), findsOneWidget);
    expect(find.textContaining('Касса №4'), findsNothing);
    expect(server.reads, 3);
    expect(server.writes, 1);
    expect(financeIsOffline(server.api), isTrue);
    expect(financeSyncFor(server.api)!.pending, 0);
    server.api.close();
  });

  testWidgets('Две смены версии требуют ручного чтения без повторной записи', (
    t,
  ) async {
    final server = await _race(t, cashier: true);
    server.retry = Completer<void>();
    server.delayed.complete();
    await t.pumpAndSettle();
    expect(server.reads, 3);
    server.invalidateAgain = true;
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(server.rights, 2);
    server.retry!.complete();
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 20));
    await t.pumpAndSettle();
    expect(server.reads, 3);
    expect(server.writes, 1);
    expect(
      find.textContaining('Список счетов снова изменился.'),
      findsOneWidget,
    );
    expect(find.textContaining('Касса №4'), findsNothing);
    await _tap(t, 'Обновить');
    expect(server.reads, 4);
    expect(server.writes, 1);
    expect(find.text('Касса №4'), findsOneWidget);
    expect(find.textContaining('Список счетов снова изменился.'), findsNothing);
    server.api.close();
  });
}
