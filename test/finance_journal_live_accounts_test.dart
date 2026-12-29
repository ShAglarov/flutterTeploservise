import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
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

const _accounts = '/journal/accounts';
const _counts = '/journal/counts';
const _periods = '/journal/periods';
const _history = '/journal/accounts/1/history';
const _banks = '/journal/bank-requisites';

_Row _cash(int id, {int cents = 100, String? name, _Row? proof}) => {
  'id': id,
  'name': name ?? 'Касса № $id',
  'kind': 'cash',
  'active': true,
  'version': 1,
  'opening_date': '2026-03-01',
  'opening_cents': 100,
  'balance_cents': cents,
  'available_cents': cents,
  'restricted_cents': 0,
  'assignee_ids': [1],
  'details': {'opening_proof': ?proof},
};

_Row _record(int id, String reason) => {
  'id': id,
  'created_at': '2026-03-01T10:00:00Z',
  'actor_id': 1,
  'active': true,
  'through': '2026-03-31',
  'action': 'account.count',
  'details': {
    'from': '2026-03-01',
    'reason': reason,
    'accounts': [],
    'total_cents': 100,
  },
};

class _Rights extends PermissionStateNotifier {
  _Rights(this.cashier);
  final bool cashier;

  @override
  PermissionSnapshot build() => PermissionSnapshot(
    isLoaded: true,
    version: 1,
    permissions: cashier
        ? {'finance.cashier': true}
        : {'finance.read': true, 'finance.manage': true, 'finance.close': true},
  );

  void revoke() => state = const PermissionSnapshot(isLoaded: true, version: 2);
}

class _Api extends FinanceApi {
  _Api() : super(Dio());

  final sync = JournalTestSync();
  final calls = <String>[];
  int count(String path) => calls.where((item) => item == path).length;
  final rows = <String, List<_Row>>{
    _accounts: [_cash(1)],
    _counts: [],
    _periods: [_record(1, 'Первый итог')],
    _history: [_record(1, 'Первый акт')],
    _banks: [],
    '/staff': [
      {'id': 1, 'name': 'Кассир'},
    ],
  };
  Completer<List<_Row>>? delayed;
  bool forbidden = false;
  bool failDownload = false;
  static final image = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  @override
  Future<dynamic> get(String path, {_Row? query}) async {
    calls.add(path);
    if (forbidden) {
      final options = RequestOptions(path: path);
      throw DioException(
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 403),
      );
    }
    if (path == '/context') return {'today': '2026-03-31'};
    if (path == _accounts && delayed != null) {
      final first = delayed!;
      delayed = null;
      return first.future;
    }
    return rows[path]!;
  }

  @override
  Future<Uint8List> bytes(String path, {_Row? query}) async {
    calls.add(path);
    if (failDownload) throw const FormatException();
    return image;
  }
}

Future<_Rights> _open(
  WidgetTester t,
  _Api api, {
  bool cashier = false,
  bool periods = false,
}) async {
  final rights = _Rights(cashier);
  bindFinanceSync(api, api.sync);
  addTearDown(api.sync.dispose);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWith(() => rights),
      ],
      child: MaterialApp(
        home: periods ? const PeriodsScreen() : const AccountsScreen(),
      ),
    ),
  );
  await t.pump();
  return rights;
}

Future<void> _tap(WidgetTester t, String label) async {
  final finder = find.text(label).first;
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'События во время первой загрузки объединяются, статус не запускает запрос',
    (t) async {
      final initial = Completer<List<_Row>>();
      final api = _Api()..delayed = initial;
      await _open(t, api);
      api.sync.update(pending: 3);
      await t.pump();
      expect(find.text('На проверке · 3'), findsOneWidget);
      expect(api.count(_accounts), 1);
      api.sync.changed();
      api.sync.changed();
      await t.pump();
      expect(api.count(_accounts), 1);
      initial.complete([_cash(9)]);
      await t.pumpAndSettle();
      expect(api.count(_accounts), 2);
      expect(find.text('Касса № 1'), findsOneWidget);
      expect(find.text('Касса № 9'), findsNothing);
      api.sync.update(offline: true, pending: 0);
      await t.pumpAndSettle();
      expect(find.text('Без сети'), findsOneWidget);
      expect(api.count(_accounts), 2);
      await t.pumpWidget(const SizedBox.shrink());
      expect(api.sync.listeners, 0);
      api.sync.changed();
      await t.pump();
      expect(api.count(_accounts), 2);
    },
  );

  testWidgets('Возврат доступа не показывает старые кассы и запоздалый ответ', (
    t,
  ) async {
    final api = _Api();
    await _open(t, api);
    final old = Completer<List<_Row>>();
    api.delayed = old;
    api.sync.changed();
    await t.pump();
    expect(api.count(_accounts), 2);
    api.sync.update(denied: true);
    await t.pump();
    expect(find.text('Касса № 1'), findsNothing);
    final fresh = Completer<List<_Row>>();
    api.delayed = fresh;
    api.sync.update(denied: false);
    await t.pump();
    expect(api.count(_accounts), 3);
    expect(find.text('Касса № 1'), findsNothing);
    old.complete([_cash(2)]);
    await t.pump();
    expect(find.text('Касса № 2'), findsNothing);
    fresh.complete([_cash(3)]);
    await t.pumpAndSettle();
    expect(find.text('Касса № 3'), findsOneWidget);
    expect(api.count(_accounts), 3);
  });

  testWidgets('Баланс и ответственный обновляются в раскрытой кассе на месте', (
    t,
  ) async {
    final api = _Api();
    api.rows[_accounts] = List.generate(30, (i) => _cash(i + 1));
    await _open(t, api);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Касса № 12'), 300);
    await _tap(t, 'Касса № 12');
    final scroll = t.state<ScrollableState>(find.byType(Scrollable).first);
    final offset = scroll.position.pixels;
    expect(offset, greaterThan(0));
    api.rows[_accounts] = List.generate(30, (i) => _cash(i + 1, cents: 245));
    api.rows['/staff'] = [
      {'id': 1, 'name': 'Ольга'},
    ];
    api.sync.changed();
    await t.pumpAndSettle();
    expect(find.text('Свободно · ${formatMoney(245)}'), findsOneWidget);
    expect(find.text('Ответственные · Ольга'), findsOneWidget);
    expect(
      t.state<ScrollableState>(find.byType(Scrollable).first),
      same(scroll),
    );
    expect(scroll.position.pixels, closeTo(offset, 0.1));
    expect(api.count(_accounts), 2);
  });

  testWidgets(
    'Новая строка истории не перехватывает раскрытие, возврат обновляет список',
    (t) async {
      final api = _Api();
      api.sync.update(pending: 1);
      await _open(t, api);
      await _tap(t, 'Касса № 1');
      await _tap(t, 'История изменений');
      await _tap(t, 'Пересчитаны наличные');
      api.rows[_history] = [_record(2, 'Второй акт'), _record(1, 'Первый акт')];
      api.rows[_accounts] = [_cash(1, name: 'Основная касса')];
      api.sync.changed();
      await t.pumpAndSettle();
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      expect(find.text('На проверке · 1'), findsOneWidget);
      expect(find.text('Пересчитаны наличные'), findsNWidgets(2));
      expect(find.text('Основание · Первый акт'), findsOneWidget);
      expect(find.text('Основание · Второй акт'), findsNothing);
      expect(api.count(_accounts), 1);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Основная касса'), findsOneWidget);
      expect(find.text('История изменений'), findsOneWidget);
      expect(api.count(_accounts), 2);
    },
  );

  testWidgets(
    'Изменение закрытого периода и отзыв доступа при открытой карточке',
    (t) async {
      final api = _Api();
      final access = await _open(t, api, periods: true);
      await _tap(t, '01.03.2026 — 31.03.2026');
      api.rows[_periods] = [
        {..._record(1, 'Уточнено'), 'active': false},
      ];
      api.sync.changed();
      await t.pumpAndSettle();
      expect(find.text('Основание · Уточнено'), findsOneWidget);
      expect(find.textContaining('Открыт повторно'), findsOneWidget);
      access.revoke();
      await t.pumpAndSettle();
      expect(find.textContaining('Сеанс или права изменились'), findsOneWidget);
      expect(find.text('Основание · Уточнено'), findsNothing);
      api.sync.changed();
      await t.pumpAndSettle();
      expect(api.count(_periods), 2);
    },
  );

  testWidgets(
    'Кассир получает только назначения и видит синхронизацию при ошибке',
    (t) async {
      final api = _Api();
      api.sync.update(offline: true);
      await _open(t, api, cashier: true);
      expect(find.textContaining('Нет назначенных касс'), findsOneWidget);
      expect(find.text('Без сети'), findsOneWidget);
      api.sync.update(offline: false, pending: 1);
      api.rows[_counts] = [
        {'id': 9, 'name': 'Участок', 'details': {}, 'version': 1},
      ];
      api.sync.changed();
      await t.pumpAndSettle();
      expect(find.text('Участок'), findsOneWidget);
      api.forbidden = true;
      api.sync.changed();
      await t.pumpAndSettle();
      expect(find.text('Участок'), findsNothing);
      expect(find.text('На проверке · 1'), findsOneWidget);
      expect(find.textContaining('Недостаточно прав'), findsOneWidget);
      expect(api.calls, [_counts, _counts, _counts]);
    },
  );

  testWidgets('Обновление реквизитов УК не заменяет введённое название банка', (
    t,
  ) async {
    final api = _Api();
    await _open(t, api);
    await _tap(t, 'Добавить кассу или счёт');
    await _tap(t, 'Касса');
    await _tap(t, 'Расчётный счёт');
    expect(api.count(_banks), 0);
    await _tap(t, 'Заполнить из реквизитов УК');
    final input = find.byKey(const ValueKey('bank_name'));
    await t.ensureVisible(input);
    await t.enterText(input, 'Моё название');
    api.rows[_banks] = [
      {
        'id': 5,
        'bank_name': 'Банк УК',
        'bank_account': '12345678',
        'exists': false,
      },
    ];
    api.sync.changed();
    await t.pumpAndSettle();
    expect(find.text('Моё название'), findsOneWidget);
    expect(find.text('Банк УК · •••• 5678'), findsOneWidget);
    expect(api.count(_banks), 2);
    expect(find.byType(FinanceSyncBar), findsOneWidget);
  });

  testWidgets(
    'Копия повторяет неудачную загрузку и не запрашивается после открытия',
    (t) async {
      final api = _Api()..failDownload = true;
      api.sync.update(pending: 1);
      api.rows[_accounts] = [
        _cash(
          1,
          proof: {
            'type': 'png',
            'sha256': sha256.convert(_Api.image).toString(),
          },
        ),
      ];
      await _open(t, api);
      await _tap(t, 'Касса № 1');
      await _tap(t, 'Открыть копию основания');
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      expect(find.text('На проверке · 1'), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsNothing);
      api.failDownload = false;
      api.sync.changed();
      await t.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      api.sync.changed();
      await t.pumpAndSettle();
      expect(api.count('/journal/accounts/1/proof'), 2);
      api.sync.update(denied: true);
      await t.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(find.textContaining('Доступ изменился'), findsOneWidget);
    },
  );
}
