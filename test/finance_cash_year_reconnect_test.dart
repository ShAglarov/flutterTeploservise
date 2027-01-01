import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/receipts/screens.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'finance_journal_sync_support.dart';

class _YearApi extends FinanceApi {
  _YearApi() : super(Dio()) {
    bindFinanceSync(this, sync);
  }

  final sync = JournalTestSync();
  Completer<void>? pendingDirectory;
  final queries = <(int, int?)>[];
  Map<int, String> drawers = {5: 'Касса Б'};

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '/receipts/shifts') {
      final rows = [
        for (final item in drawers.entries)
          {'id': item.key, 'name': item.value},
      ];
      final waiting = pendingDirectory;
      pendingDirectory = null;
      if (waiting != null) await waiting.future;
      return {'year_accounts': rows, 'accounts': [], 'shifts': []};
    }
    if (path != '/receipts/cash-year') throw StateError(path);
    final id = query!['account_id'] as int;
    final year = query['year'] as int?;
    queries.add((id, year));
    if (!drawers.containsKey(id)) throw StateError('Касса не найдена');
    return <String, dynamic>{
      'name': drawers[id],
      'year': year ?? 2027,
      'current_year': 2027,
      'first_year': 2026,
      'from_date': '${year ?? 2027}-01-01',
      'to_date': '${year ?? 2027}-01-01',
      'account_id': id,
      'closing_cents': id == 5 ? 700 : 168991,
    };
  }
}

Future<void> _open(
  WidgetTester t,
  _YearApi api, {
  bool fromShifts = false,
}) async {
  addTearDown(api.sync.dispose);
  addTearDown(api.close);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        outboxActorScopeProvider.overrideWithValue(
          const OutboxActorScope(organizationId: 1, userId: 2),
        ),
        outboxActiveItemsProvider.overrideWith((_) => Stream.value(const [])),
        permissionStateProvider.overrideWithBuild(
          (_, _) => const PermissionSnapshot(
            isLoaded: true,
            permissions: {'finance.cashier': true},
          ),
        ),
      ],
      child: MaterialApp(
        home: fromShifts ? const CashShiftsScreen() : const CashYearScreen(),
      ),
    ),
  );
  await t.pumpAndSettle();
  if (fromShifts) {
    final label = find.text('Касса за год');
    await t.ensureVisible(label);
    await t.tap(label);
    await t.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'Справочник до обрыва не запускает второе чтение отозванной кассы',
    (t) async {
      final api = _YearApi();
      await _open(t, api);
      final old = Completer<void>();
      api.pendingDirectory = old;
      api.sync.changed();
      await t.pump();
      expect(api.pendingDirectory, isNull);
      api.sync.update(offline: true);
      await t.pump();
      api.drawers = {};
      api.sync.update(offline: false);
      api.sync.changed();
      await t.pumpAndSettle();
      expect(find.textContaining('Нет доступных касс'), findsOneWidget);
      expect(find.text(formatMoney(700)), findsNothing);
      old.complete();
      await t.pumpAndSettle();
      expect(api.queries, [(5, null)]);
      expect(find.textContaining('Нет доступных касс'), findsOneWidget);
      api.drawers = {5: 'Касса Б'};
      api.sync.changed();
      await t.pumpAndSettle();
      expect(api.queries, [(5, null), (5, null)]);
      expect(find.text(formatMoney(700)), findsOneWidget);
    },
  );
  for (final fromShifts in [false, true]) {
    final origin = fromShifts ? 'из смен' : 'из поиска';
    testWidgets(
      'Касса за год $origin сохраняет кассу и год при добавлении более ранней по алфавиту',
      (t) async {
        final api = _YearApi();
        await _open(t, api, fromShifts: fromShifts);
        expect(api.queries.single, (5, null));
        await t.tap(find.text('2026 год'));
        await t.pumpAndSettle();
        expect(api.queries.last, (5, 2026));
        api.sync.update(offline: true);
        await t.pump();
        api.drawers = {4: 'Касса А', 5: 'Касса Б, север'};
        api.sync.update(offline: false);
        api.sync.changed();
        await t.pumpAndSettle();
        expect(api.queries.last, (5, 2026));
        expect(find.text('Касса Б, север'), findsOneWidget);
        expect(find.text(formatMoney(700)), findsOneWidget);
        expect(find.text(formatMoney(168991)), findsNothing);
        await t.tap(find.text('Касса Б, север'));
        await t.pumpAndSettle();
        await t.tap(find.text('Касса А').last);
        await t.pumpAndSettle();
        expect(api.queries.last, (4, null));
        expect(find.text(formatMoney(168991)), findsOneWidget);
      },
    );
    testWidgets(
      'Касса за год $origin не запрашивает исключённую кассу и позволяет выбрать другую',
      (t) async {
        final api = _YearApi()..drawers = {4: 'Касса А', 5: 'Касса Б'};
        await _open(t, api, fromShifts: fromShifts);
        await t.tap(find.text('Касса А'));
        await t.pumpAndSettle();
        await t.tap(find.text('Касса Б').last);
        await t.pumpAndSettle();
        expect(api.queries.last, (5, null));
        final before = api.queries.length;
        api.drawers = {4: 'Касса А'};
        api.sync.changed();
        await t.pumpAndSettle();
        expect(api.queries, hasLength(before));
        expect(find.text('Касса Б'), findsNothing);
        expect(find.text(formatMoney(700)), findsNothing);
        expect(find.text('Касса А'), findsOneWidget);
        await t.tap(find.text('Касса А'));
        await t.pumpAndSettle();
        expect(api.queries.last, (4, null));
        expect(find.text(formatMoney(168991)), findsOneWidget);
      },
    );
  }
}
