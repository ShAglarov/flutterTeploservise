import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/journal/forms.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'finance_journal_sync_support.dart';

typedef _Row = Map<String, dynamic>;
const _transfer = '/journal/transfers/cash-balance';
const _action = 'Передать весь остаток';
const _confirm = 'Подтвердить передачу';

_Row _drawer(int id, int amount) => {
  'id': id,
  'name': 'Касса № $id',
  'kind': 'cash',
  'active': true,
  'version': 3,
  'opening_date': '2025-03-01',
  'opening_cents': 100,
  'balance_cents': amount,
  'available_cents': amount,
  'restricted_cents': 0,
  'last_entry_id': 20 + id,
  'assignee_ids': [id],
  'details': {'cash_register': 'ККТ-$id'},
};

class _Rights extends PermissionStateNotifier {
  _Rights(this.post);
  final bool post;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    version: 1,
    permissions: {
      'finance.read': true,
      'finance.post': post,
      'finance.manage': true,
    },
  );

  void revoke() => state = const PermissionSnapshot(isLoaded: true, version: 2);
}

class _Api extends FinanceApi {
  _Api() : super(Dio());

  final sync = JournalTestSync();
  final accounts = [_drawer(2, 12345), _drawer(1, 20000)];
  final reads = <String>[];
  final posts = <String>[];
  final bodies = <_Row>[];
  String? issue;
  bool loseAnswer = false;
  static const staff = [
    {'id': 1, 'name': 'Ирина'},
    {'id': 2, 'name': 'Тамара'},
  ];

  @override
  Future<dynamic> get(String path, {_Row? query}) async {
    reads.add(path);
    switch (path) {
      case '/journal/accounts':
        return accounts;
      case '/staff':
        return staff;
      case '/context':
        return {'today': '2026-03-02'};
      case _transfer:
        return {
          'today': '2026-03-02',
          'staff': staff,
          'accounts': [
            for (final row in accounts)
              {
                ...row,
                'cash_register': row['details']['cash_register'],
                'issue': row['id'] == 1 ? issue : null,
              },
          ],
        };
      default:
        if (path.startsWith('/journal/results/')) {
          return {'entry_id': 100, 'transfer_id': 30};
        }
        throw StateError(path);
    }
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    posts.add(path);
    bodies.add(data! as _Row);
    if (path == '/journal/accounts') return {'id': 3};
    if (loseAnswer) {
      throw DioException(requestOptions: RequestOptions(path: path));
    }
    return {'entry_id': 100, 'transfer_id': 30};
  }
}

Future<_Rights> _open(WidgetTester t, _Api api, {bool post = true}) async {
  final rights = _Rights(post);
  t.view.physicalSize = const Size(840, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  bindFinanceSync(api, api.sync);
  addTearDown(api.sync.dispose);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWith(() => rights),
      ],
      child: const MaterialApp(home: AccountsScreen()),
    ),
  );
  await t.pumpAndSettle();
  await _tap(t, 'Касса № 2');
  return rights;
}

Future<void> _tap(WidgetTester t, String label) async {
  final finder = find.text(label).first;
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

Future<void> _review(WidgetTester t) async {
  await _tap(t, _action);
  await t.enterText(find.byKey(const ValueKey('document')), 'Акт № 42');
  await _tap(t, 'Проверить');
}

void main() {
  testWidgets('Кассиры, аппараты и обе суммы проверяются до подтверждения', (
    t,
  ) async {
    final api = _Api();
    await _open(t, api);
    expect(find.text('Кассовый аппарат · ККТ-2'), findsOneWidget);
    await _review(t);
    expect(api.posts, isEmpty);
    expect(
      find.text(
        'Из кассы · Касса № 2 · ККТ-2 · ${formatMoney(12345)} → ${formatMoney(0)}',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'В кассу · Касса № 1 · ККТ-1 · ${formatMoney(20000)} → ${formatMoney(32345)}',
      ),
      findsOneWidget,
    );
    expect(find.text('Передал · Тамара'), findsOneWidget);
    expect(find.text('Принял · Ирина'), findsOneWidget);
    await _tap(t, _confirm);
    expect(api.posts, [_transfer]);
    expect(api.bodies.single, {
      'request_id': isNotEmpty,
      'occurred_on': '2026-03-02',
      'source_id': 2,
      'destination_id': 1,
      'source_name': 'Касса № 2',
      'destination_name': 'Касса № 1',
      'source_last_entry_id': 22,
      'destination_last_entry_id': 21,
      'source_version': 3,
      'destination_version': 3,
      'amount_cents': 12345,
      'destination_balance_cents': 20000,
      'sender_id': 2,
      'recipient_id': 1,
      'document': 'Акт № 42',
    });
    expect(find.textContaining('Остаток передан.'), findsOneWidget);
    expect(api.reads.where((e) => e == '/journal/accounts'), hasLength(2));
  });

  testWidgets('Без права провести перевод действие скрыто', (t) async {
    final api = _Api();
    await _open(t, api, post: false);
    expect(find.text(_action), findsNothing);
    expect(api.reads, isNot(contains(_transfer)));
  });

  testWidgets('Банк не подходит как вторая физическая касса', (t) async {
    final api = _Api();
    api.accounts.last['kind'] = 'bank';
    await _open(t, api);
    expect(find.text(_action), findsNothing);
  });

  testWidgets('Открытая смена в принимающей кассе требует обновления', (
    t,
  ) async {
    final api = _Api()..issue = 'Сначала закройте смену кассира.';
    await _open(t, api);
    await _tap(t, _action);
    expect(
      find.text('Касса № 1. Сначала закройте смену кассира.'),
      findsOneWidget,
    );
    expect(find.text('Проверить'), findsNothing);
    api.issue = null;
    await _tap(t, 'Обновить остатки');
    expect(find.text('Проверить'), findsOneWidget);
    expect(api.posts, isEmpty);
  });

  testWidgets(
    'После движения даже при прежней сумме нужно новое подтверждение',
    (t) async {
      final api = _Api();
      await _open(t, api);
      await _review(t);
      api.accounts.last['last_entry_id'] = 51;
      api.sync.changed();
      await t.pumpAndSettle();
      expect(find.textContaining('заново проверьте передачу'), findsOneWidget);
      await _tap(t, _confirm);
      expect(api.posts, isEmpty);
      await _tap(t, 'Изменить');
      expect(find.text('Акт № 42'), findsOneWidget);
      await _tap(t, 'Проверить');
      await _tap(t, _confirm);
      expect(api.bodies.single['destination_last_entry_id'], 51);
    },
  );

  testWidgets('Потеря сети и отзыв права исключают отложенное проведение', (
    t,
  ) async {
    final api = _Api()..sync.update(offline: true);
    final rights = await _open(t, api);
    await _tap(t, _action);
    expect(api.reads, isNot(contains(_transfer)));
    api.sync.update(offline: false);
    await t.pumpAndSettle();
    await _review(t);
    api.sync.update(offline: true);
    await t.pumpAndSettle();
    expect(find.text('Сохранить на проверку'), findsNothing);
    await _tap(t, _confirm);
    expect(api.posts, isEmpty);
    rights.revoke();
    await t.pumpAndSettle();
    expect(find.text(_confirm), findsNothing);
    expect(find.textContaining('ККТ-2'), findsNothing);
  });

  testWidgets('После обрыва проверяем исходный номер без повтора POST', (
    t,
  ) async {
    final api = _Api()..loseAnswer = true;
    await _open(t, api);
    await _review(t);
    await _tap(t, _confirm);
    expect(find.text(_confirm), findsNothing);
    await _tap(t, 'Проверить результат');
    expect(api.posts, [_transfer]);
    expect(
      api.reads,
      contains('/journal/results/${api.bodies.single['request_id']}'),
    );
    expect(find.textContaining('Остаток передан.'), findsOneWidget);
  });

  testWidgets('Для новой кассы можно указать собственный аппарат', (t) async {
    final api = _Api();
    await _open(t, api);
    await _tap(t, 'Добавить кассу или счёт');
    await t.enterText(find.byKey(const ValueKey('name')), 'Запасная');
    await t.enterText(find.byKey(const ValueKey('cash_register')), 'ККТ-3');
    await _tap(t, 'Проверить');
    expect(find.text('Кассовый аппарат · ККТ-3'), findsOneWidget);
    await _tap(t, 'Подтвердить');
    expect(api.posts, ['/journal/accounts']);
    expect(api.bodies.single['details']['cash_register'], 'ККТ-3');
  });
}
