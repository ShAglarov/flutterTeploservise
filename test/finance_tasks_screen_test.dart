import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/tasks/reminder.dart';
import 'package:teploservice_flutter/finance/tasks/screens.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

typedef _Row = Map<String, dynamic>;
const _approval = {
  'id': 'purchase-47-approve-2',
  'owner_id': 3,
  'source': 'purchase',
  'source_id': 47,
  'title': 'Заявление № 47 · Лифт',
  'action': 'Открыть заявление',
  'note': 'Нужно решение',
  'due_on': '2026-04-02',
  'urgent': true,
};
const _receipt = {
  'id': 'receipt-4-review-2',
  'owner_id': 3,
  'source': 'receipt',
  'source_id': 4,
  'title': 'Операция № 72',
  'action': 'Проверить результат',
  'note': 'Нужна сверка',
  'due_on': '2026-04-03',
  'urgent': false,
};
const _hint = 'Требуется ваше решение в Teploservis';

class _Api extends FinanceApi {
  _Api() : super(Dio());
  int org = 1;
  bool cashier = false;
  bool denied = false;
  bool cacheMiss = false;
  bool inHours = true;
  String? decision;
  List<_Row> rows = [_approval];
  String reminder = _hint;
  _Row settings = {
    'start': '09:00',
    'end': '18:00',
    'summary_at': '10:00',
    'days': [1, 2, 3, 4, 5],
    'enabled': true,
  };
  final checks = <String?>[];
  final routes = <RouteSettings>[];
  final writes = <String>[];
  final review = <String, dynamic>{
    'id': 12,
    'payment_id': 43,
    'sheet_id': 9,
    'version': 3,
    'request_key': '4dd4b671-db1e-49cd-a047-5dfc00ad9544',
    'checked_at': '2026-06-02T12:15:00Z',
    'found': false,
  };
  Completer<void>? delay;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '/receipts/operation/72') return {'payment_id': 4};
    if (path == '/payroll/payment-reviews/12') return review;
    expect(path, '/tasks');
    checks.add(query?['check']);
    if (delay != null) await delay!.future;
    if (cacheMiss) throw TimeoutException('No snapshot');
    if (denied) {
      final options = RequestOptions(path: path);
      throw DioException(
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 403),
      );
    }
    return {
      'organization_id': org,
      'owner_id': 3,
      'items': rows,
      'today': '2026-04-03',
      'cashier': cashier,
      'decision': decision,
      'timezone': 'Europe/Moscow',
      'checked_at': '2026-04-03T11:10:00+03:00',
      'in_hours': inHours,
      'daily': inHours,
      'summary': {
        'total': rows.length,
        'overdue': rows.where((r) => r['due_on'] == '2026-04-02').length,
        'today': rows.where((r) => r['due_on'] == '2026-04-03').length,
        'tomorrow': 0,
      },
      'settings': settings,
      'reminder': rows.isEmpty ? null : reminder,
    };
  }

  @override
  Future<dynamic> post(String path, [Object? data]) async {
    writes.add(path);
    expect(path, '/payroll/payment-reviews/12/resolve');
    expect(data, {
      'version': 3,
      'outcome': 'handed',
      'checked_documents': true,
    });
    rows = [];
    return {
      ...review,
      'outcome': 'handed',
      'closed_at': '2026-06-02T12:16:00Z',
    };
  }

  @override
  Future<dynamic> put(String path, [Object? data]) async {
    writes.add(path);
    settings = data as _Row;
    inHours = settings['enabled'] as bool;
    return data;
  }
}

OfflineOutboxDb _local(
  int id, {
  int org = 1,
  int user = 3,
  String type = OutboxOperationType.cashierPayment,
}) => OfflineOutboxDb(
  id: id,
  organizationId: org,
  userId: user,
  idempotencyKey: '$id',
  operationType: type,
  title: 'Иванова 12 300 ₽',
  endpoint: '',
  method: 'POST',
  payloadJson: '{}',
  status: OutboxStatus.pending,
  retryCount: 0,
  clientCreatedAt: DateTime(2026, 4),
  updatedAt: DateTime(2026, 4),
);

Future<void> _show(
  WidgetTester tester,
  _Api api, {
  List<OfflineOutboxDb> local = const [],
  double scale = 1,
  double width = 550,
}) async {
  tester.view.physicalSize = Size(width, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: ObjectKey(api),
      overrides: [
        financeApiProvider.overrideWithValue(api),
        outboxActorScopeProvider.overrideWithValue(
          const OutboxActorScope(organizationId: 1, userId: 3),
        ),
        outboxActiveItemsProvider.overrideWith((_) => Stream.value(local)),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            permissions: {
              'purchase.approve': true,
              'finance.reconcile': true,
              'finance.cashier': api.cashier,
              'payroll.manage': true,
            },
            isLoaded: true,
          ),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        home: const FinanceTasksScreen(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        onGenerateRoute: (settings) {
          api.routes.add(settings);
          return MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              appBar: AppBar(),
              body: Text('Источник ${settings.arguments}'),
            ),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

class _Sync extends FinanceSync {
  _Sync(_Api api) {
    bindFinanceSync(api, this);
    addTearDown(dispose);
  }

  @override
  bool offline = false;
  @override
  DateTime? snapshotTime;
  @override
  bool denied = false;
  @override
  int pending = 0;
  bool failSave = false;
  int queueOpened = 0;
  final drafts = <String, _Row>{};

  void status() => notifyListeners();

  @override
  Future<_Row?> readDraft(String key) async => drafts[key];
  @override
  Future<void> saveDraft(String key, _Row value) async {
    if (failSave) throw StateError('storage unavailable');
    drafts[key] = value;
  }

  @override
  Future<void> deleteDraft(String key) async {
    drafts.remove(key);
  }

  @override
  void openQueue(BuildContext context) {
    queueOpened++;
  }

  @override
  void reconnect() {
    offline = false;
    snapshotTime = null;
    status();
    changed();
  }
}

void main() {
  testWidgets(
    'Сигнал обновляет очередь и часы, сохраняет фильтр и не плодит подписки',
    (tester) async {
      final api = _Api()..rows = [_approval, _receipt];
      final sync = _Sync(api);
      await _show(tester, api);
      await _tap(tester, 'Сегодня · 1');
      api
        ..rows = [_approval]
        ..inHours = false;
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.text('Сегодня · 0'), findsOneWidget);
      expect(find.text('Нет задач за выбранный срок'), findsOneWidget);
      expect(find.text(_hint), findsNothing);
      expect(api.checks.length, 2);
      sync
        ..pending = 1
        ..status();
      await tester.pumpAndSettle();
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      await _tap(tester, 'На проверке · 1');
      expect(sync.queueOpened, 1);
      expect(api.checks.length, 2);
      api
        ..rows = [_receipt]
        ..inHours = true;
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.checks.length, 3);
      expect(find.text('Операция № 72'), findsOneWidget);
      expect(find.text(_hint), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      sync.changed();
      await tester.pumpAndSettle();
      expect(api.checks.length, 3);
    },
  );

  testWidgets(
    'Сигналы во время проверки объединяются, устаревший переход не выполняется',
    (tester) async {
      final api = _Api();
      final sync = _Sync(api);
      await _show(tester, api);
      api.delay = Completer<void>();
      await tester.tap(find.text('Открыть заявление'));
      await tester.pump();
      sync
        ..changed()
        ..changed()
        ..changed();
      await tester.pump();
      expect(api.checks.length, 2);
      api.delay!.complete();
      await tester.pumpAndSettle();
      expect(api.routes, isEmpty);
      expect(api.checks, [null, _approval['id'], null]);
      sync
        ..denied = true
        ..status()
        ..changed();
      await tester.pumpAndSettle();
      expect(find.text('Открыть заявление'), findsNothing);
      expect(find.textContaining('Доступ изменился'), findsOneWidget);
      expect(find.byType(FinanceSyncBar), findsOneWidget);
      expect(api.checks.length, 3);
    },
  );

  testWidgets(
    'Снимок без сети показывает личную кассу, переходы и проверка напоминания требуют сервера',
    (tester) async {
      final api = _Api()..cashier = true;
      final sync = _Sync(api)
        ..offline = true
        ..snapshotTime = DateTime(2026, 4, 3);
      await _show(
        tester,
        api,
        local: [_local(1), _local(2, user: 7)],
        width: 340,
      );
      expect(find.textContaining('Без сети'), findsOneWidget);
      expect(find.text('На этом устройстве · 1'), findsOneWidget);
      expect(find.text('Все · 2'), findsOneWidget);
      expect(find.text(_hint), findsNothing);
      await _tap(tester, 'Открыть заявление');
      expect(find.textContaining('Для проверки прав'), findsOneWidget);
      expect(api.routes, isEmpty);
      expect(api.checks, [null]);
      expect(
        await financeReminderTarget(
          {
            'type': financeReminderType,
            'ticket': 'abcdef0123456789abcdef0123456789',
          },
          current: () => true,
          permissions: () async => const PermissionSnapshot(
            permissions: {'finance.cashier': true},
            isLoaded: true,
          ),
          api: () => api,
        ),
        isNull,
      );
      expect(api.writes, isEmpty);
      sync.reconnect();
      await tester.pumpAndSettle();
      expect(find.text(_hint), findsOneWidget);
      expect(api.checks.length, 2);
      expect(api.routes, isEmpty);
      await _tap(tester, 'Открыть заявление');
      expect(api.routes.single.arguments, 47);
    },
  );

  testWidgets(
    'Без снимка видна только своя локальная очередь до восстановления связи',
    (tester) async {
      final api = _Api()
        ..cashier = true
        ..cacheMiss = true;
      final sync = _Sync(api)..offline = true;
      await _show(
        tester,
        api,
        local: [_local(1), _local(2, org: 2), _local(3, user: 9)],
      );
      expect(find.textContaining('пока нет сводки'), findsOneWidget);
      expect(find.text('На этом устройстве · 1'), findsOneWidget);
      expect(find.textContaining('Иванова'), findsNothing);
      expect(find.text(_hint), findsNothing);
      expect(find.text('Открытых задач нет'), findsNothing);
      api.cacheMiss = false;
      sync.reconnect();
      await tester.pumpAndSettle();
      expect(find.text('Все · 2'), findsOneWidget);
      expect(api.checks.length, 2);
    },
  );

  testWidgets(
    'Обрыв связи во время перехода исключает открытие документа по снимку',
    (tester) async {
      final api = _Api();
      final sync = _Sync(api);
      await _show(tester, api);
      api.delay = Completer<void>();
      await tester.tap(find.text('Открыть заявление'));
      await tester.pump();
      sync
        ..offline = true
        ..snapshotTime = DateTime(2026, 4, 3)
        ..status();
      api.delay!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Для проверки прав'), findsOneWidget);
      expect(find.text('Открыть заявление'), findsOneWidget);
      expect(api.routes, isEmpty);
      expect(api.writes, isEmpty);
      expect(find.text(_hint), findsNothing);
    },
  );

  testWidgets(
    'При отзыве прав открытое расписание блокируется без сохранения',
    (tester) async {
      final api = _Api();
      final sync = _Sync(api);
      await _show(tester, api);
      await tester.tap(find.byTooltip('Рабочие часы'));
      await tester.pumpAndSettle();
      await _tap(tester, 'Сб');
      sync
        ..denied = true
        ..status()
        ..changed();
      await tester.pumpAndSettle();
      expect(find.text('Сохранить'), findsNothing);
      await _tap(tester, 'Закрыть');
      expect(find.textContaining('Доступ изменился'), findsOneWidget);
      expect(find.text('Открыть заявление'), findsNothing);
      expect(api.writes, isEmpty);
      expect(sync.drafts, isEmpty);
    },
  );

  testWidgets(
    'Событие за диалогом не сбрасывает номер или расписание, после закрытия данные обновлены',
    (tester) async {
      final api = _Api();
      final sync = _Sync(api);
      await _show(tester, api);
      await tester.tap(find.byTooltip('Проверить операцию по номеру'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '72');
      api.rows = [];
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Данные изменились'), findsOneWidget);
      expect(find.text('72'), findsOneWidget);
      expect(api.checks.length, 1);
      await _tap(tester, 'Отмена');
      expect(find.text('Открытых задач нет'), findsOneWidget);
      expect(api.checks.length, 2);
      await tester.tap(find.byTooltip('Рабочие часы'));
      await tester.pumpAndSettle();
      await _tap(tester, 'Сб');
      sync.changed();
      await tester.pumpAndSettle();
      expect(find.textContaining('Данные изменились'), findsOneWidget);
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'Сб'))
            .selected,
        isTrue,
      );
      await _tap(tester, 'Сохранить');
      expect(api.settings['days'], contains(6));
      expect(api.checks.length, 3);
    },
  );

  testWidgets(
    'Расписание без сети сохраняется вручную. Ошибка видна, переподключение ничего не отправляет',
    (tester) async {
      final api = _Api();
      final sync = _Sync(api)
        ..offline = true
        ..failSave = true;
      await _show(tester, api);
      await tester.tap(find.byTooltip('Рабочие часы'));
      await tester.pumpAndSettle();
      await _tap(tester, 'Сб');
      await _tap(tester, 'Сохранить черновик');
      expect(
        find.textContaining('Не удалось сохранить черновик'),
        findsOneWidget,
      );
      expect(api.writes, isEmpty);
      sync.failSave = false;
      await _tap(tester, 'Сохранить черновик');
      expect(sync.drafts['ui/tasks/schedule']!['days'], contains(6));
      sync.reconnect();
      await tester.pumpAndSettle();
      expect(api.writes, isEmpty);
      await _tap(tester, 'Проверить черновик расписания');
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'Сб'))
            .selected,
        isTrue,
      );
      await _tap(tester, 'Сохранить');
      expect(api.writes, ['/tasks/settings']);
      expect(sync.drafts, isEmpty);
      expect(api.settings['days'], contains(6));
    },
  );

  testWidgets(
    'Бухгалтер сверяет выдачу без платежа, после проверки задача исчезает',
    (tester) async {
      final api = _Api()
        ..rows = [
          {
            ..._approval,
            'source': 'payment_review',
            'source_id': 12,
            'id': 'payment_review-12-verify-1',
            'title': 'Результат выдачи пока неизвестен',
            'action': 'Проверить результат',
            'note': 'Сверка № 12',
          },
        ];
      await _show(tester, api);
      expect(find.textContaining('Код запроса'), findsNothing);
      await _tap(tester, 'Проверить результат');
      expect(api.checks.last, 'payment_review-12-verify-1');
      expect(find.textContaining('Код запроса'), findsOneWidget);
      expect(find.textContaining('Последняя проверка ·'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Завершить сверку'),
            )
            .onPressed,
        isNull,
      );
      await _tap(tester, 'Проверить результат');
      await _tap(tester, 'Деньги уже переданы');
      await _tap(tester, 'Факт передачи проверен по документам');
      await _tap(tester, 'Завершить сверку');
      expect(find.textContaining('Сверка завершена'), findsOneWidget);
      expect(find.text('Завершить сверку'), findsNothing);
      await _tap(tester, 'К задачам');
      expect(find.text('Результат выдачи пока неизвестен'), findsNothing);
      expect(api.writes, ['/payroll/payment-reviews/12/resolve']);
    },
  );

  testWidgets(
    'Возврат из фона заново проверяет права и очищает прежнюю очередь',
    (tester) async {
      final api = _Api();
      await _show(tester, api);
      expect(find.text('Сводка за 03.04.2026'), findsOneWidget);
      // Flutter can still render the privacy screen on inactive. While paused
      // frames are suspended until the next resume.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.text('Нужно решение'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      api.denied = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(api.checks.length, 2);
      expect(find.text('Нужно решение'), findsNothing);
      expect(find.textContaining('Недостаточно прав'), findsOneWidget);
    },
  );

  testWidgets('Переходы к операциям банка, расхождениям и сменам', (
    tester,
  ) async {
    for (final (source, candidate, route, target) in [
      ('issue', 181, '/finance/bank', 181),
      ('issue', null, '/finance/bank', null),
      ('bank', null, '/finance/bank', 47),
      ('shift', null, '/finance/shifts', 47),
    ]) {
      final api = _Api()
        ..rows = [
          {
            ..._approval,
            'source': source,
            'candidate_id': candidate,
            'action': 'Открыть источник',
          },
        ];
      await _show(tester, api);
      await _tap(tester, 'Открыть источник');
      expect(api.routes.single.name, route);
      expect(api.routes.single.arguments, target);
      expect(api.checks.length, 2);
    }
  });

  testWidgets(
    'Проверяет версию перед входом и обновляет очередь при возврате',
    (tester) async {
      final api = _Api()..rows = [_approval, _receipt];
      await _show(tester, api);
      expect(find.text('Просрочено · 1'), findsOneWidget);
      await _tap(tester, 'Сегодня · 1');
      expect(find.text('Открыть заявление'), findsNothing);
      await _tap(tester, 'Все · 2');
      await _tap(tester, 'Открыть заявление');
      expect(api.checks, [null, _approval['id']]);
      expect(api.routes.single.name, '/finance/purchase');
      expect(api.routes.single.arguments, 47);
      api.rows = [_receipt];
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Открыть заявление'), findsNothing);
      await _tap(tester, 'Проверить результат');
      expect(api.routes.last.name, '/finance/payment');
      expect(api.routes.last.arguments, 4);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets('2.12. Задачи с одинаковым номером ведут на чек и выплату', (
    t,
  ) async {
    final api = _Api()
      ..rows = [
        _receipt,
        {
          ..._receipt,
          'source': 'payment',
          'id': 'payment-4-review-2',
          'action': 'Открыть выплату',
        },
      ];
    await _show(t, api);
    await _tap(t, 'Проверить результат');
    expect(api.routes.single.name, '/finance/payment');
    expect(api.routes.single.arguments, 4);
    await t.pageBack();
    await t.pumpAndSettle();
    await _tap(t, 'Открыть выплату');
    expect(api.routes.last.name, '/finance/payout');
    expect(api.routes.last.arguments, 4);
  });

  testWidgets('Устаревшее решение показывается без повторного подтверждения', (
    tester,
  ) async {
    final api = _Api();
    await _show(tester, api);
    api.rows = [];
    api.decision = 'Заявление № 47 · Поручено';
    await _tap(tester, 'Открыть заявление');
    expect(find.text(api.decision!), findsOneWidget);
    expect(api.routes, isEmpty);
    expect(api.writes, isEmpty);
    expect(find.text('Открытых задач нет'), findsOneWidget);
  });

  testWidgets(
    '№56. Нейтральная подсказка, URL после отзыва прав не открывается',
    (tester) async {
      final api = _Api()
        ..reminder = 'Иванова · зарплата · 12 300 ₽ · акт.pdf'
        ..rows = [
          {
            ..._approval,
            'source': 'payment',
            'title': 'Ведомость № 11',
            'action': 'Открыть ведомость',
          },
        ];
      await _show(tester, api);
      expect(find.text(_hint), findsOneWidget);
      expect(find.textContaining('Иванова'), findsNothing);
      api.denied = true;
      await _tap(tester, 'Открыть ведомость');
      expect(api.routes, isEmpty);
      expect(find.text('Ведомость № 11'), findsNothing);
      expect(find.text(_hint), findsNothing);
      expect(find.textContaining('Недостаточно прав'), findsOneWidget);
    },
  );

  testWidgets('Уведомления на телефоне требуют отдельного включения', (
    tester,
  ) async {
    final api = _Api();
    await _show(tester, api);
    await tester.tap(find.byTooltip('Рабочие часы'));
    await tester.pumpAndSettle();
    final button = find.widgetWithText(
      SwitchListTile,
      'Напоминать на телефоне',
    );
    expect(tester.widget<SwitchListTile>(button).value, isFalse);
    expect(api.writes, isEmpty);
    await _tap(tester, 'Напоминать на телефоне');
    await _tap(tester, 'Сохранить');
    expect(api.settings['push_enabled'], isTrue);
    await tester.tap(find.byTooltip('Рабочие часы'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Напоминать в приложении');
    await _tap(tester, 'Сохранить');
    expect(api.settings['push_enabled'], isFalse);
  });

  testWidgets('Рабочие часы управляют подсказкой и не закрывают очередь', (
    tester,
  ) async {
    final api = _Api()..inHours = false;
    await _show(tester, api);
    expect(find.text(_hint), findsNothing);
    api.inHours = true;
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text(_hint), findsOneWidget);
    await tester.tap(find.byTooltip('Рабочие часы'));
    await tester.pumpAndSettle();
    await _tap(tester, 'Сб');
    await _tap(tester, 'Напоминать в приложении');
    await _tap(tester, 'Сохранить');
    expect(api.writes, ['/tasks/settings']);
    expect(api.settings['days'], [1, 2, 3, 4, 5, 6]);
    expect(api.settings['enabled'], false);
    expect(find.text('Напоминания выключены'), findsOneWidget);
    expect(find.text(_hint), findsNothing);
    expect(find.text('Открыть заявление'), findsOneWidget);
  });

  testWidgets(
    'Автономные платежи только своего сеанса. Проверка по номеру не повторяет POST',
    (tester) async {
      final api = _Api()
        ..cashier = true
        ..rows = [];
      await _show(
        tester,
        api,
        local: [
          _local(1),
          _local(2, org: 2),
          _local(3, user: 5),
          _local(4, type: OutboxOperationType.incidentChatMessage),
        ],
      );
      expect(find.text('На этом устройстве · 1'), findsOneWidget);
      expect(find.text('Сегодня · 1'), findsOneWidget);
      expect(find.textContaining('Иванова'), findsNothing);
      await tester.tap(find.byTooltip('Проверить операцию по номеру'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '72');
      await tester.pump();
      await _tap(tester, 'Проверить');
      expect(api.routes.single.arguments, 4);
      expect(api.writes, isEmpty);
    },
  );

  testWidgets('Смена УК во время проверки отбрасывает старый ответ', (
    tester,
  ) async {
    final api = _Api();
    await _show(tester, api);
    api.delay = Completer<void>();
    await tester.tap(find.text('Открыть заявление'));
    await tester.pump();
    await _show(
      tester,
      _Api()
        ..org = 2
        ..rows = [],
    );
    api.delay!.complete();
    await tester.pumpAndSettle();
    expect(api.routes, isEmpty);
    expect(find.text('Открытых задач нет'), findsOneWidget);
  });

  testWidgets('Узкий экран, тёмная тема, крупный текст и длинная заявка', (
    tester,
  ) async {
    final api = _Api()
      ..rows = [
        {..._approval, 'title': 'Очень длинное название закупки ' * 10},
      ];
    await _show(tester, api, width: 320, scale: 1.9);
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
