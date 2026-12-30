import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/journal/forms.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

import 'finance_journal_sync_support.dart';

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    version: 1,
    permissions: {
      'finance.read': true,
      'finance.post': true,
      'finance.correct': true,
      'finance.manage': true,
    },
  );
}

class _ScopedSync extends JournalTestSync {
  @override
  DateTime? snapshotFor(Iterable<String> keys) =>
      keys.contains('/journal/entries/8') ? snapshotTime : null;
}

class _Api extends FinanceApi {
  _Api([JournalTestSync? bound])
    : sync = bound ?? JournalTestSync(),
      super(Dio()) {
    bindFinanceSync(this, sync);
  }

  final JournalTestSync sync;
  bool missing = false;
  final reads = <String>[];
  final writes = <Map<String, dynamic>>[];
  int available = 100000;
  int refundable = 100000;
  bool empty = false;
  bool failOptions = false;
  bool failSubmit = false;
  String day = '2026-04-15';
  Completer<void>? optionsDelay;
  Completer<void>? postDelay;

  Map<String, dynamic> get account => {
    'id': 42,
    'name': 'Касса участка',
    'active': true,
    'kind': 'cash',
    'opening_date': '2026-04-01',
    'opening_cents': 0,
    'balance_cents': available,
    'available_cents': available,
    'restricted_cents': 0,
    'details': {},
    'assignee_ids': [],
    'version': 2,
  };

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    reads.add(path);
    if (path.startsWith('/journal/results/')) {
      if (missing) {
        final request = RequestOptions(path: path);
        throw DioException(
          requestOptions: request,
          response: Response(requestOptions: request, statusCode: 404),
        );
      }
      return {'entry_id': 51};
    }
    if (path == '/journal/options') {
      final current = account;
      final delay = optionsDelay;
      if (delay != null) await delay.future;
      if (failOptions) throw StateError('Ошибка справочника');
      return {
        'today': day,
        'staff': [],
        'houses': [],
        'accounts': [if (!empty) current],
      };
    }
    return switch (path) {
      '/context' => {'today': day},
      '/journal/accounts' => [account],
      '/staff' => [],
      '/journal/entries/7' => {
        'id': 7,
        'account_id': 42,
        'account_name': 'Касса участка',
        'kind': 'income',
        'category': 'Аренда',
        'description': 'Аренда офиса',
        'amount_cents': 100000,
        'delta_cents': 100000,
        'occurred_on': '2026-04-08',
        'can_refund': refundable > 0,
        'refundable_cents': refundable,
      },
      _ => throw StateError(path),
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    writes.add(data as Map<String, dynamic>);
    final delay = postDelay;
    if (delay != null) await delay.future;
    if (failSubmit) {
      throw DioException(
        requestOptions: RequestOptions(path: path, method: 'POST'),
      );
    }
    return {'entry_id': 51};
  }
}

Future<void> _open(
  WidgetTester t,
  _Api api, {
  Widget page = const JournalForm(action: 'expense'),
}) async {
  addTearDown(api.sync.dispose);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        financeApiProvider.overrideWithValue(api),
        permissionStateProvider.overrideWith(_Permissions.new),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push<int>(MaterialPageRoute<int>(builder: (_) => page)),
              child: const Text('Начать'),
            ),
          ),
        ),
      ),
    ),
  );
  await _tap(t, 'Начать');
}

Future<void> _tap(WidgetTester t, String label) async {
  final finder = find.text(label).first;
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

Future<void> _fill(WidgetTester t, {bool refund = false}) async {
  for (final item in {
    'amount': '750,50',
    'counterparty': 'Контрагент',
    'document': 'Документ № 42',
    if (!refund) 'description': 'Обслуживание',
    'reason': 'Введено вручную',
  }.entries) {
    final field = find.byKey(ValueKey(item.key));
    await t.ensureVisible(field);
    await t.enterText(field, item.value);
  }
  await t.pumpAndSettle();
}

bool _disabled(WidgetTester t, String label) =>
    t
        .widget<FilledButton>(find.widgetWithText(FilledButton, label))
        .onPressed ==
    null;

void main() {
  testWidgets(
    'Событие обновляет свободный остаток, но сохраняет сумму и выбранную дату',
    (t) async {
      final api = _Api();
      await _open(t, api);
      await _fill(t);
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      final listeners = api.sync.listeners;
      api.sync.update(pending: 2);
      await t.pumpAndSettle();
      expect(find.text('На проверке · 2'), findsOneWidget);
      expect(api.reads, ['/journal/options']);
      api.available = 70100;
      api.day = '2026-04-16';
      api.sync.changed();
      await t.pumpAndSettle();
      expect(find.textContaining('Данные могли измениться'), findsOneWidget);
      expect(find.text('Свободно ${formatMoney(70100)}'), findsOneWidget);
      expect(find.text('Дата факта · 15.04.2026'), findsOneWidget);
      expect(find.text('Введено вручную'), findsOneWidget);
      expect(find.text('750,50'), findsOneWidget);
      await _tap(t, 'Проверить');
      expect(find.textContaining('Доступно не более'), findsOneWidget);
      expect(api.reads, ['/journal/options', '/journal/options']);
      expect(api.sync.listeners, listeners);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets(
    'Изменения во время запроса догоняются один раз, подтверждение не сбрасывается',
    (t) async {
      final api = _Api();
      await _open(t, api);
      await _fill(t);
      await _tap(t, 'Проверить');
      final delay = Completer<void>();
      api.optionsDelay = delay;
      api.sync.changed();
      await t.pump();
      await t.pump();
      expect(api.reads.length, 2);
      api.available = 70000;
      api.sync.changed();
      api.sync.changed();
      await t.pump();
      expect(api.reads.length, 2);
      delay.complete();
      await t.pumpAndSettle();
      expect(api.reads.length, 3);
      expect(find.text('Проверьте данные'), findsOneWidget);
      expect(find.text('Документ № 42'), findsOneWidget);
      expect(_disabled(t, 'Провести операцию'), isTrue);
      api.available = 120000;
      api.sync.changed();
      await t.pumpAndSettle();
      expect(
        find.textContaining('${formatMoney(120000)} → ${formatMoney(44950)}'),
        findsOneWidget,
      );
      await _tap(t, 'Провести операцию');
      expect(api.writes.single['amount_cents'], 75050);
      expect(api.writes.single['account_id'], 42);
    },
  );

  testWidgets('Смена статуса возврата блокирует устаревшее подтверждение', (
    t,
  ) async {
    final api = _Api();
    await _open(
      t,
      api,
      page: const JournalForm(action: 'refund', entry: {'id': 7}),
    );
    await _fill(t, refund: true);
    await _tap(t, 'Проверить');
    api.refundable = 50000;
    api.sync.changed();
    await t.pumpAndSettle();
    expect(
      find.textContaining('Теперь можно вернуть не более'),
      findsOneWidget,
    );
    expect(_disabled(t, 'Провести возврат'), isTrue);
    api.refundable = 0;
    api.sync.changed();
    await t.pumpAndSettle();
    expect(find.textContaining('Действие больше недоступно'), findsOneWidget);
    expect(api.reads.where((path) => path == '/context').length, 1);
    expect(api.reads.where((path) => path == '/journal/entries/7').length, 3);
    expect(api.writes, isEmpty);
  });

  testWidgets(
    'Снимок другого движения не мешает проверить исходный номер без повтора POST',
    (t) async {
      final sync = _ScopedSync()..snapshotTime = DateTime(2026, 4, 12);
      final api = _Api(sync)
        ..failSubmit = true
        ..missing = true;
      await _open(t, api);
      expect(find.textContaining('Сохранённые данные'), findsNothing);
      await _fill(t);
      await _tap(t, 'Проверить');
      await _tap(t, 'Провести операцию');
      final key = api.writes.single['request_id'];
      await _tap(t, 'Проверить результат');
      expect(
        api.reads.where((p) => p == '/journal/results/$key'),
        hasLength(1),
      );
      expect(find.text('Повторить запрос'), findsNothing);
      expect(find.textContaining('Пока нет подтверждения'), findsOneWidget);
      api.missing = false;
      await _tap(t, 'Проверить результат');
      expect(api.writes, hasLength(1));
      expect(find.text('Начать'), findsOneWidget);
    },
  );

  testWidgets('Офлайн-ответ и снимок проверки не завершают денежную операцию', (
    t,
  ) async {
    final api = _Api();
    await _open(t, api);
    await _fill(t);
    await _tap(t, 'Проверить');
    api.sync.update(offline: true);
    await t.pumpAndSettle();
    await _tap(t, 'Сохранить на проверку');
    expect(find.textContaining('Подтверждения сервера нет'), findsOneWidget);
    final key = api.writes.single['request_id'];
    expect(_disabled(t, 'Проверить результат'), isTrue);
    api.sync.snapshotTime = DateTime(2026, 4, 12);
    api.sync.update(offline: false, pending: 1);
    await t.pumpAndSettle();
    expect(_disabled(t, 'Проверить результат'), isTrue);
    expect(
      api.reads.where((path) => path.startsWith('/journal/results/')),
      isEmpty,
    );
    api.sync.snapshotTime = null;
    api.sync.update();
    await t.pumpAndSettle();
    await _tap(t, 'Проверить результат');
    expect(api.reads.last, '/journal/results/$key');
    expect(api.writes.length, 1);
    expect(find.text('Начать'), findsOneWidget);
  });

  testWidgets(
    'Событие во время отправки ждёт ответа и сохраняет проверку исходного номера',
    (t) async {
      final api = _Api()..failSubmit = true;
      await _open(t, api);
      await _fill(t);
      await _tap(t, 'Проверить');
      final delay = Completer<void>();
      api.postDelay = delay;
      await t.tap(find.text('Провести операцию'));
      await t.pump();
      api.sync.changed();
      await t.pump();
      expect(api.reads.length, 1);
      delay.complete();
      await t.pumpAndSettle();
      expect(api.reads.length, 2);
      await _tap(t, 'Проверить результат');
      expect(
        api.reads.last,
        '/journal/results/${api.writes.single['request_id']}',
      );
    },
  );

  testWidgets('Одна панель на ошибке, пустом состоянии и при отзыве доступа', (
    t,
  ) async {
    final api = _Api()..failOptions = true;
    await _open(t, api);
    expect(find.byType(FinanceSyncBar), findsOneWidget);
    expect(find.textContaining('Не удалось получить данные'), findsOneWidget);
    api.failOptions = false;
    api.empty = true;
    api.sync.changed();
    await t.pumpAndSettle();
    expect(find.textContaining('Для операции нужны'), findsOneWidget);
    expect(find.byType(FinanceSyncBar), findsOneWidget);
    api.empty = false;
    api.sync.changed();
    await t.pumpAndSettle();
    await _fill(t);
    api.sync.update(denied: true);
    await t.pumpAndSettle();
    expect(find.text('Контрагент'), findsNothing);
    expect(find.text('750,50'), findsNothing);
    expect(find.byType(FinanceSyncBar), findsOneWidget);
    expect(find.textContaining('Доступ изменился'), findsOneWidget);
    final reads = api.reads.length;
    api.sync.changed();
    await t.pumpAndSettle();
    expect(api.reads.length, reads);
  });
}
