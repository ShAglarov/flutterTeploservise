import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/advances/access.dart';
import 'package:teploservice_flutter/finance/advances/api.dart';
import 'package:teploservice_flutter/finance/advances/cash.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'finance_journal_sync_support.dart';

class _Api extends AdvanceApi {
  _Api(FinanceApi events) : super(Dio(), deskUpdates: events);
  int reads = 0, cents = 0;
  final orders = <Map<String, dynamic>>[];
  bool open = false, reject = false;
  Completer<void>? barrier;
  final days = <int>[];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '/cash/book') {
      days.add(query!['account_id']);
      return {
        'title': 'Учебный журнал',
        'orders': [...orders],
        'day': '2027-01-01',
        'complete': true,
      };
    }
    reads++;
    final old = cents;
    final wait = barrier;
    barrier = null;
    if (wait != null) await wait.future;
    if (reject) throw const AdvanceException('Нет доступа', statusCode: 403);
    if (path == '/access/desk') {
      return {
        'accounts': [
          {
            'kind': 'cash',
            'name': 'Учебная Б',
            'started': true,
            'assigned': true,
            'shift': {'shift_id': 14, 'expected_cents': old},
          },
        ],
      };
    }
    if (path != '/cash/desk') throw StateError(path);
    return {
      'today': '2027-01-01',
      'accounts': [
        for (final id in [4, 5])
          {
            'account_id': id,
            'name': id == 4 ? 'Учебная А' : 'Учебная Б',
            'physical_cents': id == 4 ? 66563 : old,
            'available_cents': 0,
            'shift_status': id == 5 && open ? 'busy' : 'closed',
            'can_view_book': true,
          },
      ],
    };
  }
}

class _Fixture {
  final sync = JournalTestSync();
  final eventSource = FinanceApi(Dio());
  late final api = _Api(eventSource);
  late final scope = AdvanceScope(
    api: api,
    contextData: {
      'organization_id': 16,
      'user_id': 47,
      'rights': ['advance.cash'],
    },
    command: (action, body, {requestId, purchaseId, version}) async =>
        throw StateError(action),
    refresh: () async {},
    open: (_) async {},
    upload: (_) async => null,
  );
  Future<void> start(
    WidgetTester t, {
    bool access = false,
    bool bound = true,
  }) async {
    if (bound) bindFinanceSync(eventSource, sync);
    addTearDown(() {
      api.close();
      eventSource.close();
      sync.dispose();
    });
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: access
                ? AccessSection(scope: scope)
                : CashSection(scope: scope),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> choose(WidgetTester t) async {
    await t.tap(find.text('Учебная Б').first);
    await t.pumpAndSettle();
    expect(api.days, [4, 5]);
  }
}

void main() {
  for (final access in [false, true]) {
    testWidgets(
      'Подотчёт · после восстановления сети обновляет открытую кассу без таймаута, доступ $access',
      (t) async {
        final f = _Fixture();
        await f.start(t, access: access);
        if (!access) await f.choose(t);
        final before = f.api.reads;
        final blocked = f.api.barrier = Completer<void>();
        f.sync.changed();
        await t.pump();
        expect(f.api.reads, before + 1);
        f.sync.update(offline: true);
        await t.pump();
        f.api.orders.addAll([
          {
            'series': 'ПКО',
            'number': '2',
            'amount_cents': 8001,
            'status': 'executed',
          },
          {
            'series': 'РКО',
            'number': '3',
            'amount_cents': 809,
            'status': 'executed',
          },
        ]);
        f.api.cents = 7192;
        f.sync.update(offline: false);
        f.sync.changed();
        await t.pump();
        await t.pump(const Duration(milliseconds: 200));
        expect(f.api.reads, before + 2);
        await t.pump();
        expect(find.textContaining(formatMoney(7192)), findsOneWidget);
        blocked.complete();
        await t.pumpAndSettle();
        expect(f.api.reads, before + 2);
        expect(find.textContaining(formatMoney(7192)), findsOneWidget);
        if (!access) {
          expect(f.api.days, [4, 5, 5]);
          expect(find.textContaining('ПКО № 2 · Исполнен'), findsOneWidget);
          expect(find.textContaining('РКО № 3 · Исполнен'), findsOneWidget);
          expect(find.text(formatMoney(8001)), findsOneWidget);
          expect(find.text(formatMoney(809)), findsOneWidget);
        }
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'Смена и приход коллеги обновляют экран подотчёта и сохраняют вторую кассу',
    (t) async {
      final f = _Fixture();
      await f.start(t);
      await f.choose(t);
      expect(find.text('Смена закрыта'), findsOneWidget);
      f.api.open = true;
      f.sync.changed();
      await t.pumpAndSettle();
      expect(find.text('Смена другого кассира'), findsOneWidget);
      f.api.cents = 7192;
      f.sync.changed();
      await t.pumpAndSettle();
      expect(find.text(formatMoney(7192)), findsOneWidget);
      expect(f.api.days, [4, 5, 5, 5]);
      f.sync.update();
      await t.pumpAndSettle();
      expect(f.api.reads, 4);
      f.api.open = false;
      f.api.cents = 0;
      f.sync.changed();
      await t.pumpAndSettle();
      expect(find.text('Смена закрыта'), findsOneWidget);
      expect(find.text(formatMoney(7192)), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
      f.sync.changed();
      await t.pump(const Duration(seconds: 40));
      expect(f.api.reads, 5);
    },
  );
  testWidgets(
    'Сигналы во время чтения объединяются, снятие прав скрывает суммы',
    (t) async {
      final f = _Fixture();
      await f.start(t);
      await f.choose(t);
      final blocked = Completer<void>();
      f.api.barrier = blocked;
      f.sync.changed();
      await t.pump();
      await t.pump();
      f.api.cents = 243;
      for (int i = 0; i < 8; i++) {
        f.sync.changed();
      }
      await t.pump();
      blocked.complete();
      await t.pumpAndSettle();
      expect(f.api.reads, 4);
      expect(find.text(formatMoney(243)), findsOneWidget);
      f.api.reject = true;
      f.sync.changed();
      await t.pumpAndSettle();
      expect(find.text(formatMoney(243)), findsNothing);
      expect(find.textContaining('Нет доступа'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Кассы, счета и смены обновляют ожидаемый остаток без закрытия карточки',
    (t) async {
      final f = _Fixture();
      await f.start(t, access: true);
      f.api.cents = 7192;
      f.sync.changed();
      await t.pumpAndSettle();
      expect(f.api.reads, 2);
      expect(find.textContaining(formatMoney(7192)), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Только подотчёт проверяет собственный desk без доступа к финансовой подписке',
    (t) async {
      final f = _Fixture();
      await f.start(t, bound: false);
      await f.choose(t);
      f.api.cents = 7192;
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      expect(find.text(formatMoney(7192)), findsOneWidget);
      expect(f.api.reads, 3);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 40));
      expect(f.api.reads, 3);
    },
  );

  testWidgets(
    'Скрытый раздел не читает кассу, после возврата догоняет один раз',
    (t) async {
      final f = _Fixture();
      await f.start(t);
      await f.choose(t);
      final nav = Navigator.of(t.element(find.byType(CashSection)));
      unawaited(
        nav.push<void>(MaterialPageRoute(builder: (_) => const Scaffold())),
      );
      await t.pumpAndSettle();
      f.api.cents = 7192;
      f.sync.changed();
      await t.pump(const Duration(seconds: 33));
      expect(f.api.reads, 2);
      nav.pop();
      await t.pumpAndSettle();
      await t.pump();
      await t.pumpAndSettle();
      expect(f.api.reads, 3);
      expect(find.text(formatMoney(7192)), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('После паузы приложение перепроверяет кассу даже без сигнала', (
    t,
  ) async {
    final f = _Fixture();
    await f.start(t);
    await f.choose(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    f.api.cents = 7192;
    await t.pump(const Duration(seconds: 45));
    expect(f.api.reads, 2);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    await t.pumpAndSettle();
    expect(find.text(formatMoney(7192)), findsOneWidget);
    expect(f.api.days, [4, 5, 5]);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
