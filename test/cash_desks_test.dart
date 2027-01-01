import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/cash_desks.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'finance_journal_sync_support.dart';

typedef _Row = Map<String, dynamic>;
const _desk = 'Касса на первом этаже · ККТ-123';
const _bank = {'bank_income_cents': 5102, 'bank_refund_cents': 1};

class _Api extends FinanceApi {
  _Api() : super(Dio()) {
    bindFinanceSync(this, sync);
  }
  final sync = JournalTestSync();
  int revision = 0;
  int? desk;
  int income = 3020;
  int reversed = 0;
  _Row? movements;
  bool useSeparateBank = false;
  final gets = <_Row?>[];
  final puts = <_Row>[];
  Completer<void>? paused;

  _Row get options => {
    'revision': revision,
    'organization_id': 9,
    'accounts': <_Row>[
      {
        'id': 42,
        'name': 'Касса на первом этаже',
        'register': 'ККТ-123',
        'kind': 'cash',
        'ready': true,
      },
      {
        'id': 43,
        'name': 'Без начального остатка',
        'kind': 'cash',
        'ready': false,
      },
      {
        'id': 44,
        'name': 'Расчётный счёт',
        'desk_id': desk,
        'ready': true,
        'kind': 'bank',
      },
    ],
  };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    gets.add(query);
    if (path == '/cash-desks/routing') return options;
    expect(path, '/cash-desks/summary');
    final snapshot = income;
    final reversedSnapshot = reversed;
    final breakdown = movements;
    final net = snapshot - reversedSnapshot;
    const empty = {'bank_income_cents': 0, 'bank_refund_cents': 0};
    final wait = paused;
    paused = null;
    await wait?.future;
    return <String, dynamic>{
      'today': '2026-03-25',
      'from_date': query?['from_date'] ?? '2026-03-01',
      'to_date': query?['to_date'] ?? '2026-03-25',
      'desks': <_Row>[
        {
          'id': 42,
          'active': true,
          'name': 'Касса на первом этаже',
          'register': 'ККТ-123',
          'since': '2026-02-01',
          'opening_cents': 10,
          'closing_cents': net + 5,
          'income_cents': snapshot,
          'expense_cents': 5,
          'refund_income_cents': reversedSnapshot,
          'cash_movements': ?breakdown,
          'refund_expense_cents': 0,
          'transfer_in_cents': 0,
          'transfer_out_cents': 0,
          ...(useSeparateBank ? empty : _bank),
          'cashiers': [
            {'id': 1, 'name': 'Первый кассир', 'amount_cents': net},
          ],
        },
      ],
      'separate_bank': <String, dynamic>{...(useSeparateBank ? _bank : empty)},
      'bank_total': <String, dynamic>{..._bank},
    };
  }

  @override
  Future<dynamic> put(String path, [Object? data]) async {
    expect(path, '/cash-desks/routing');
    final body = data as _Row;
    puts.add(body);
    expect(body['revision'], revision);
    revision++;
    desk = body['desk_id'];
    return options;
  }
}

Future<_Api> _mount(
  WidgetTester t, {
  bool settings = false,
  bool manage = true,
  bool narrow = false,
}) async {
  final api = _Api();
  addTearDown(api.sync.dispose);
  t.view.physicalSize = narrow ? const Size(320, 640) : const Size(800, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            isAdmin: false,
            permissions: {'finance.read': true, 'finance.manage': manage},
          ),
        ),
      ],
      child: MaterialApp(
        theme: narrow ? ThemeData.dark() : ThemeData.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(narrow ? 1.65 : 1)),
          child: child!,
        ),
        routes: {
          '/finance/journal': (context) {
            final target =
                ModalRoute.of(context)!.settings.arguments as CashJournalTarget;
            return Scaffold(
              body: Text(
                '${target.desk} ${target.period.start} ${target.period.end}',
              ),
            );
          },
        },
        home: CashDesksScreen(settings: settings),
      ),
    ),
  );
  await t.pumpAndSettle();
  return api;
}

Future<void> reveal(WidgetTester t, String label) async {
  final finder = find.text(label);
  if (finder.evaluate().isEmpty) {
    await t.scrollUntilVisible(finder, 240);
  }
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, String label) async {
  await reveal(t, label);
  await t.tap(find.text(label));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Кассы и кассиры · восстановление сети обходит старый ответ', (
    t,
  ) async {
    final api = await _mount(t, manage: false);
    final old = api.paused = Completer<void>();
    api.sync.changed();
    await t.pump();
    expect(api.gets, hasLength(2));
    api.sync.update(offline: true);
    await t.pump();
    api.income = 24101;
    api.reversed = 100;
    api.sync.update(offline: false);
    api.sync.changed();
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text(formatMoney(24006)), findsOneWidget);
    old.complete();
    await t.pumpAndSettle();
    expect(api.gets, hasLength(3));
    expect(find.text(formatMoney(24006)), findsOneWidget);
    expect(find.text(formatMoney(24001)), findsOneWidget);
    expect(find.text(formatMoney(29102)), findsOneWidget);
    expect(api.puts, isEmpty);
  });

  testWidgets('Отмена и восстановление чека не создают выдачу и новый приход', (
    t,
  ) async {
    final api = await _mount(t, manage: false);
    void line(String label, int cents) {
      final row = find.ancestor(
        of: find.text(label),
        matching: find.byType(Wrap),
      );
      expect(
        find.descendant(of: row, matching: find.text(formatMoney(cents))),
        findsOneWidget,
      );
    }

    Future<void> refresh(
      int gross,
      int reversed,
      int correction,
      int refund,
    ) async {
      api.income = gross;
      api.reversed = reversed;
      api.movements = {
        'income_cents': 21453,
        'correction_cents': correction,
        'refund_income_cents': refund,
      };
      api.sync.changed();
      await t.pumpAndSettle();
      line('Наличные поступления', 21453);
      line('Первый кассир', gross - reversed);
      line('Наличные на конец', gross - reversed + 5);
      line(
        'Все поступления кассы за вычетом возвратов',
        gross - reversed + 5101,
      );
    }

    await refresh(21453, 21453, -21453, 0);
    line('Исправления без выдачи', -21453);
    expect(find.text('Возврат поступлений'), findsNothing);
    await refresh(42906, 21453, 0, 0);
    expect(find.text('Исправления без выдачи'), findsNothing);
    expect(find.text('Возврат поступлений'), findsNothing);
    await refresh(42906, 42906, 0, 21453);
    line('Возврат поступлений', 21453);
    expect(find.text('Исправления без выдачи'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Старый снимок и восстановление за другой день на узком экране', (
    t,
  ) async {
    final api = await _mount(t, narrow: true);
    api.reversed = 100;
    api.sync.changed();
    await t.pumpAndSettle();
    await reveal(t, 'Поступления и восстановления');
    await reveal(t, 'Возвраты и отмены');
    expect(find.text(formatMoney(100)), findsOneWidget);
    api.reversed = 0;
    api.movements = {
      'income_cents': 0,
      'correction_cents': 3020,
      'refund_income_cents': 0,
    };
    api.sync.changed();
    await t.pumpAndSettle();
    await reveal(t, 'Исправления без выдачи');
    expect(find.text('Возвраты и отмены'), findsNothing);
    await reveal(t, 'Все поступления кассы за вычетом возвратов');
    expect(find.text(formatMoney(8121)), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'День, кассир и банк разделены. Обновление догоняет запрос и сохраняет день',
    (t) async {
      final api = await _mount(t, manage: false);
      expect(find.text('Первый кассир'), findsOneWidget);
      expect(find.text(formatMoney(3025)), findsOneWidget);
      expect(find.text(formatMoney(8121)), findsOneWidget);
      await tap(t, 'Сегодня');
      final wait = api.paused = Completer<void>();
      api.sync.changed();
      await t.pump();
      api.income = 6000;
      api.sync.changed();
      await t.pump();
      wait.complete();
      await t.pumpAndSettle();
      expect(api.gets, hasLength(4));
      expect(api.gets.last, {
        'from_date': '2026-03-25',
        'to_date': '2026-03-25',
      });
      expect(find.text(formatMoney(6005)), findsOneWidget);
      expect(find.text('Настроить поступления банка'), findsNothing);
      await tap(t, 'Журнал наличных за период');
      expect(find.text('42 2026-03-25 2026-03-25'), findsOneWidget);
    },
  );

  testWidgets(
    'Остаток при открытии внутри периода и отдельный банк показаны один раз',
    (t) async {
      final api = await _mount(t, manage: false);
      expect(find.text('На начало'), findsOneWidget);
      api.useSeparateBank = true;
      await tap(t, 'С начала года');
      expect(api.gets.last?['from_date'], '2026-01-01');
      expect(find.text('При открытии'), findsOneWidget);
      expect(find.text('На начало'), findsNothing);
      await reveal(t, 'Банковская касса');
      expect(find.text(formatMoney(5101)), findsOneWidget);
      expect(
        find.text('Всего по банку, включая суммы в отчётах касс'),
        findsNothing,
      );
      expect(find.text('Безналично в отчёте кассы'), findsNothing);
    },
  );

  testWidgets('Привязка только после подтверждения. Отвязка передаёт null', (
    t,
  ) async {
    final api = await _mount(t, settings: true);
    expect(find.text('Без начального остатка'), findsNothing);
    await tap(t, _desk);
    expect(api.puts, isEmpty);
    await tap(t, 'Сохранить выбор');
    expect(api.puts.single, {
      'organization_id': 9,
      'bank_id': 44,
      'desk_id': 42,
      'revision': 0,
    });
    expect(find.text('Сейчас · $_desk'), findsOneWidget);
    await tap(t, 'Банковская касса');
    await tap(t, 'Сохранить выбор');
    expect(api.puts.last, {
      'organization_id': 9,
      'bank_id': 44,
      'desk_id': null,
      'revision': 1,
    });
  });

  testWidgets(
    'Вне сети выбор не отправляется. Чужая правка требует повторного выбора',
    (t) async {
      final api = await _mount(t, settings: true);
      await tap(t, _desk);
      api.sync.update(offline: true);
      await t.pumpAndSettle();
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Сохранить выбор'),
            )
            .onPressed,
        isNull,
      );
      api.sync.update(offline: false);
      api.revision++;
      api.sync.changed();
      await t.pumpAndSettle();
      expect(find.text('Сохранить выбор'), findsNothing);
      expect(
        find.textContaining('Счета или настройки изменились'),
        findsOneWidget,
      );
      await tap(t, 'Сбросить выбор');
      await tap(t, _desk);
      await tap(t, 'Сохранить выбор');
      expect(api.puts.single['revision'], 1);
    },
  );

  testWidgets('Сводка наличных и банка на экране 320 с крупным шрифтом', (
    t,
  ) async {
    await _mount(t, narrow: true);
    await reveal(t, 'Первый кассир');
    await reveal(t, 'Безналично в отчёте кассы');
    await reveal(t, 'Кассы и счета');
    expect(t.takeException(), isNull);
  });

  testWidgets('Настройки банка на экране 320 с крупным шрифтом', (t) async {
    final api = await _mount(t, settings: true, narrow: true);
    await tap(t, _desk);
    await tap(t, 'Сохранить выбор');
    expect(api.desk, 42);
    expect(t.takeException(), isNull);
  });
}
