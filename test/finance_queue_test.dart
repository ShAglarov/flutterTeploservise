import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_queue.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Row = Map<String, dynamic>;

class _Queue extends FinanceSync {
  final api = FinanceApi(Dio());
  @override
  bool denied = false;
  @override
  bool offline = false;
  @override
  DateTime? get snapshotTime => null;
  @override
  int get pending => rows.length;

  final rows = <_Row>[
    {
      'key': 'local-key',
      'label': 'Внесение наличных',
      'time': '2026-03-15T12:31:00Z',
      'status': 'draft',
      'area': 'journal',
      'canSubmit': true,
      'attachments': 0,
      'data': {'amount_cents': 123401, 'account_id': 9},
    },
  ];
  final sent = <String>[];
  final deleted = <String>[];
  final routes = <String?>[];
  bool failLoad = false;
  bool failSend = false;
  Completer<void>? wait;
  late final ProviderContainer container;
  void update() => notifyListeners();

  Future<void> show(
    WidgetTester tester, {
    double scale = 1,
    bool allow = true,
  }) async {
    bindFinanceSync(api, this);
    container = ProviderContainer(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            permissions: {'finance.read': allow},
          ),
        ),
      ],
    );
    addTearDown(dispose);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          onGenerateRoute: (s) {
            routes.add(s.name);
            return MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Источник')),
            );
          },
          home: FinanceQueue(
            api: api,
            load: () async {
              if (failLoad) throw StateError('secret');
              return rows.toList();
            },
            submit: (key) async {
              sent.add(key);
              await wait?.future;
              if (failSend) {
                rows.single['status'] = 'unknown';
                throw StateError('hidden message');
              }
              rows.removeWhere((e) => e['key'] == key);
            },
            discard: (key) async {
              deleted.add(key);
              await wait?.future;
              rows.removeWhere((e) => e['key'] == key);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  @override
  void reconnect() => throw UnimplementedError();
  @override
  void openQueue(BuildContext context) => throw UnimplementedError();
  @override
  Future<_Row?> readDraft(String key) => throw UnimplementedError();
  @override
  Future<void> saveDraft(String key, _Row value) => throw UnimplementedError();
  @override
  Future<void> deleteDraft(String key) => throw UnimplementedError();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final button = find.text(label);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Only explicit confirmation sends once, including a double tap', (
    tester,
  ) async {
    final q = _Queue()..wait = Completer<void>();
    await q.show(tester);
    expect(find.text('Сумма · ${formatMoney(123401)}'), findsOneWidget);
    expect(find.text('Счёт № 9'), findsOneWidget);
    await _tap(tester, 'Отправить');
    await _tap(tester, 'Отмена');
    expect(q.sent, isEmpty);
    await _tap(tester, 'Отправить');
    final confirm = find.text('Подтвердить отправку');
    final confirmPosition = tester.getCenter(confirm);
    await tester.tap(confirm);
    await tester.tapAt(confirmPosition);
    await tester.pumpAndSettle();
    expect(q.sent, ['local-key']);
    await _tap(tester, 'Отправить');
    expect(find.byType(AlertDialog), findsNothing);
    q.wait!.complete();
    await tester.pumpAndSettle();
    expect(q.sent, ['local-key']);
    expect(q.deleted, isEmpty);
    expect(find.textContaining('нет черновиков'), findsOneWidget);
  });

  testWidgets(
    'Reconnect never triggers a write and offline invalidates the prompt',
    (tester) async {
      final q = _Queue()..offline = true;
      await q.show(tester);
      expect(find.text('Отправить'), findsNothing);
      q
        ..offline = false
        ..update();
      await tester.pumpAndSettle();
      await _tap(tester, 'Отправить');
      q
        ..offline = true
        ..update();
      await tester.pumpAndSettle();
      expect(find.text('Подтвердить отправку'), findsNothing);
      await _tap(tester, 'Отмена');
      q
        ..offline = false
        ..update();
      await tester.pumpAndSettle();
      expect(q.sent, isEmpty);
    },
  );

  testWidgets(
    'An unknown result must be checked, deletion is local and confirmed',
    (tester) async {
      final q = _Queue()..offline = true;
      q.rows.single['status'] = 'unknown';
      await q.show(tester);
      expect(
        find.textContaining('Не передавайте деньги повторно'),
        findsOneWidget,
      );
      expect(find.text('Отправить'), findsNothing);
      await _tap(tester, 'Открыть «Журнал»');
      expect(q.routes, ['/finance/journal']);
      Navigator.pop(tester.element(find.text('Источник')));
      await tester.pumpAndSettle();
      await _tap(tester, 'Удалить');
      await _tap(tester, 'Отмена');
      expect(q.deleted, isEmpty);
      await _tap(tester, 'Удалить');
      await _tap(tester, 'Подтвердить удаление');
      expect(q.deleted, ['local-key']);
      expect(q.sent, isEmpty);
    },
  );

  for (final changeSession in [false, true]) {
    testWidgets(
      'Closing access hides the list and the dialog (session=$changeSession)',
      (tester) async {
        final q = _Queue();
        await q.show(tester);
        await _tap(tester, 'Отправить');
        if (changeSession) {
          q.container.updateOverrides([
            financeApiProvider.overrideWithValue(FinanceApi(Dio())),
            permissionStateProvider.overrideWithBuild(
              (_, _) => const PermissionSnapshot(
                isLoaded: true,
                permissions: {'finance.read': true},
              ),
            ),
          ]);
        } else {
          q
            ..denied = true
            ..update();
        }
        await tester.pumpAndSettle();
        expect(find.textContaining('Внесение наличных'), findsNothing);
        expect(find.text('Подтвердить отправку'), findsNothing);
        await _tap(tester, 'Отмена');
        expect(find.textContaining('Сеанс или права'), findsOneWidget);
        expect(q.sent, isEmpty);
      },
    );
  }

  testWidgets(
    'A changed amount invalidates confirmation even with the same key',
    (tester) async {
      final q = _Queue();
      await q.show(tester);
      await _tap(tester, 'Отправить');
      q.rows.single['data']['amount_cents']++;
      await _tap(tester, 'Подтвердить отправку');
      expect(q.sent, isEmpty);
      expect(find.textContaining('Проверьте запись заново'), findsOneWidget);
      expect(find.text('Сумма · ${formatMoney(123402)}'), findsOneWidget);
    },
  );

  testWidgets('No raw error or automatic retry when the result is unknown', (
    tester,
  ) async {
    final q = _Queue()..failLoad = true;
    await q.show(tester);
    expect(find.textContaining('secret'), findsNothing);
    q
      ..failLoad = false
      ..failSend = true;
    await _tap(tester, 'Обновить список');
    await _tap(tester, 'Отправить');
    await _tap(tester, 'Подтвердить отправку');
    expect(find.textContaining('hidden message'), findsNothing);
    expect(find.textContaining('Не передавайте деньги повторно'), findsWidgets);
    expect(find.text('Отправить'), findsNothing);
    await _tap(tester, 'Обновить список');
    expect(q.sent, ['local-key']);
  });

  testWidgets(
    'No replay for conflict, restricted drafts, sending, or arbitrary route',
    (tester) async {
      final q = _Queue();
      q.rows.single['status'] = 'sending';
      q.rows.add({...q.rows.single, 'key': 'second', 'status': 'conflict'});
      await q.show(tester, allow: false);
      expect(find.text('Отправить'), findsNothing);
      expect(find.textContaining('Открыть «'), findsNothing);
      expect(find.text('Удалить'), findsOneWidget);
      q.rows
        ..removeLast()
        ..single.addAll({
          'status': 'draft',
          'canSubmit': false,
          'area': '/finance/private',
        });
      q.update();
      await tester.pumpAndSettle();
      expect(find.text('Отправить'), findsNothing);
      expect(find.textContaining('Открыть «'), findsNothing);
      expect(q.sent, isEmpty);
    },
  );

  testWidgets(
    'Redacts metadata and shows exact kopecks, including nested data',
    (tester) async {
      final q = _Queue();
      q.rows.single.addAll({
        'area': 'purchases',
        'attachments': 2,
        'data': {
          'token': 'sensitive',
          'description': '/var/tmp/secret.pdf',
          'comment': 'Bearer secret',
          'name': '550e8400-e29b-41d4-a716-446655440000',
          'supplier': 'Лифтсервис',
          'prices': [1, 200],
          'rows': [
            {'amount_cents': -10001},
          ],
          'items': [
            {
              'name': 'Кабина',
              'unit': 'м',
              'quantity_milli': 1250,
              'price_cents': 9007199254740991,
            },
          ],
        },
      });
      await q.show(tester);
      for (final secret in [
        'local-key',
        'sensitive',
        '550e8400',
        'secret',
        'Bearer',
      ]) {
        expect(find.textContaining(secret), findsNothing);
      }
      for (final piece in [
        'Вложений · 2',
        'Лифтсервис',
        'Кабина',
        '1,25 м',
        'Цена позиции № 1 · ${formatMoney(1)}',
        formatMoney(-10001),
        formatMoney(9007199254740991),
      ]) {
        expect(find.textContaining(piece), findsOneWidget);
      }
    },
  );

  testWidgets(
    'Annual forms use their own units on narrow phones with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final q = _Queue();
      q.rows.single.addAll({
        'area': 'annual',
        'label': 'Бухгалтерская отчётность',
        'data': {
          'year': 2026,
          'amounts': {
            '1600': [1234, null],
            '2900': [98],
          },
        },
      });
      await q.show(tester, scale: 2);
      expect(find.textContaining('1234 / — тыс. руб.'), findsOneWidget);
      expect(find.textContaining('98 коп. на акцию'), findsOneWidget);
      await _tap(tester, 'Отправить');
      await _tap(tester, 'Отмена');
      expect(q.sent, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Estimate rounds each price before discount and ignores injected routes',
    (tester) async {
      final q = _Queue();
      q.rows.single.addAll({
        'area': 'purchases',
        'canSubmit': false,
        'data': {
          'items': [
            {'kind': 'item', 'quantity_milli': 1500, 'price_cents': 101},
            {'kind': 'discount', 'quantity_milli': 1500, 'price_cents': 1},
          ],
        },
      });
      q.rows.add({
        ...q.rows.single,
        'key': 'bad-route',
        'area': '/finance/journal',
        'data': {},
      });
      await q.show(tester);
      expect(find.text('Итого по смете · ${formatMoney(150)}'), findsOneWidget);
      expect(find.textContaining('Открыть «'), findsNothing);
      expect(find.text('Отправить'), findsNothing);
    },
  );
}
