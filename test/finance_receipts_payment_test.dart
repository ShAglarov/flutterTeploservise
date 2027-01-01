import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/receipts/payment_reversal.dart';
import 'package:teploservice_flutter/models/cashier_detail_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/cashier_detail/cashier_operation_panel.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

class FakeSync extends FinanceSync {
  @override
  bool offline = false;
  @override
  bool denied = false;
  @override
  DateTime? get snapshotTime => null;
  @override
  int get pending => 0;
  @override
  Future<Map<String, dynamic>?> readDraft(String key) async => null;
  @override
  Future<void> saveDraft(String key, Map<String, dynamic> value) async {}
  @override
  Future<void> deleteDraft(String key) async {}
  @override
  void openQueue(BuildContext context) {}
  @override
  void reconnect() {}
}

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {'finance.cashier': true, 'finance.correct': true},
  );
}

const _scope = OutboxActorScope(organizationId: 7, userId: 3);

final _details = CashierDocumentDetails.fromJson({
  'id': 42,
  'account_id': 9,
  'updated_at': '2026-04-04T18:00:00Z',
  'services': [
    {'key': 'a', 'label': 'Жильё', 'debt_end': 990.90},
    {'key': 'b', 'label': 'Вода', 'debt_end': 9.10},
  ],
  'totals': {'debt_end': 1000},
  'undo_available': true,
  'redo_available': true,
  for (final which in ['undo', 'redo'])
    'last_${which}able_summary': {
      'operation_id': 15,
      'operation_type': 'payment',
      'total_amount': 650,
    },
});

class _Cashier {
  final dio = Dio();
  final sync = FakeSync();
  int version = 4;
  int operationLoads = 0;
  int balance = 350000;
  String bank = 'Зачисления УК';
  int shift = 12;
  String? register;
  int allocationVersion = 9;
  final writes = <RequestOptions>[];
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  late final repo = OfflineOutboxRepository(db);
  bool loseAnswer = false;
  String status = 'posted';
  String? responseStatus;
  bool allowOffline = false;
  int loads = 0;
  bool active = true;
  bool offline = false;
  bool allocation = false;
  Object? shiftId;

  Future<void> disconnect(WidgetTester tester) async {
    offline = true;
    final context = tester.element(find.byType(CashierOperationPanel));
    ProviderScope.containerOf(
      context,
      listen: false,
    ).invalidate(isOfflineProvider);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  Future<void> open(
    WidgetTester tester, {
    CashierPaySubMode mode = CashierPaySubMode.smart,
  }) async {
    addTearDown(sync.dispose);
    addTearDown(dio.close);
    addTearDown(db.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final Map<String, dynamic> result;
          if (request.path == '/finance/receipts/sources') {
            loads++;
            result = {
              'today': '2000-01-01',
              'cashier_name': 'Оператор 1',
              'shifts': [
                if (active)
                  {
                    'id': shift,
                    'account_id': 7,
                    'name': 'Касса №1',
                    'register': ?register,
                  },
              ],
              if (allocation)
                'transfers': [
                  {
                    'id': 44,
                    'version': allocationVersion,
                    'account_number': 'Л-30',
                    'payment_date': '2026-02-15',
                    'amount_cents': 65000,
                  },
                ],
              'banks': [
                {'id': 28, 'name': bank},
              ],
            };
          } else if (request.path == '/finance/receipts/operation/15') {
            operationLoads++;
            result = {
              'payment_id': 101,
              'method': 'cashier',
              'status': status,
              'entry_id': 51,
              'version': version,
              'amount_cents': 65000,
              'balance_cents': balance,
            };
          } else if (request.path.endsWith('/preview-operation')) {
            result = {'doc_id': 42, 'operation': request.data['operation']};
          } else {
            writes.add(request);
            if (loseAnswer) {
              handler.reject(
                DioException(
                  requestOptions: request,
                  type: DioExceptionType.receiveTimeout,
                ),
              );
              return;
            }
            result = {
              'tx_group_id': 'g',
              'operation_id': 15,
              'payment_id': 101,
              'needs_review': !active,
              'finance_status': ?responseStatus,
            };
          }
          handler.resolve(
            Response(requestOptions: request, statusCode: 200, data: result),
          );
        },
      ),
    );
    final api = FinanceApi(dio);
    bindFinanceSync(api, sync);
    addTearDown(api.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          financeApiProvider.overrideWithValue(api),
          isOfflineProvider.overrideWith((_) => offline),
          canEditOfflineProvider.overrideWithValue(allowOffline),
          offlineOutboxRepositoryProvider.overrideWithValue(repo),
          outboxActorScopeProvider.overrideWithValue(_scope),
          permissionStateProvider.overrideWith(_Permissions.new),
        ],
        child: MaterialApp(
          routes: {
            '/finance/shifts': (context) {
              shiftId = ModalRoute.of(context)!.settings.arguments;
              return const Scaffold(body: Text('Смены'));
            },
            '/finance/payment': (context) => Scaffold(
              body: Text(
                'Платёж ${ModalRoute.of(context)!.settings.arguments}',
              ),
            ),
          },
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 360,
                child: Column(
                  children: [
                    CashierOperationPanel(
                      details: _details,
                      initialPaySubMode: mode,
                      canCreate: true,
                      canUpdate: true,
                      onOperationSuccess: () {},
                    ),
                    const CashPaymentLink(paymentId: 101),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Finder _find(String id) => find.byKey(Key(id));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

// Во время подтверждения кнопка формы остаётся заблокирована с индикатором.
Future<void> _tapWhileBusy(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> _pay(WidgetTester tester, String amount) async {
  await tester.enterText(find.byType(TextField).first, amount);
  await tester.pump(const Duration(milliseconds: 330));
  await _tap(tester, _find('cashier_sheet_submit_btn'));
}

void main() {
  for (final (mode, status, message) in [
    (CashierPaySubMode.smart, 'cancelled', 'Оплата отменена'),
    (CashierPaySubMode.manual, 'refunded', 'Деньги уже возвращены'),
  ]) {
    testWidgets('Ответ $status обновляет смену и исключает повтор из очереди', (
      tester,
    ) async {
      final cashier = _Cashier()
        ..allowOffline = true
        ..responseStatus = status;
      await cashier.open(tester, mode: mode);
      await _pay(tester, '10,01');
      expect(find.textContaining(message), findsOneWidget);
      expect(find.textContaining('принята'), findsNothing);
      expect(cashier.loads, 2);
      final first = cashier.writes.single;
      expect(first.data['offline_accepted_cents'], 1001);
      expect(first.headers['Idempotency-Key'], first.data['client_tx_id']);
      final sync = OutboxSyncService(
        repository: cashier.repo,
        dio: cashier.dio,
        actorScope: () => _scope,
        isServerUnreachable: () => false,
      );
      addTearDown(sync.dispose);
      expect(await tester.runAsync(sync.syncNow), 0);
      expect(cashier.writes, hasLength(1));
      final unsynced = await tester.runAsync(
        () => cashier.repo.getUnsyncedForOrganization(
          7,
          userId: 3,
          cashierOnly: true,
        ),
      );
      expect(unsynced, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Имя кассира и аппарат до оплаты. Смена аппарата требует проверки, банк без кассира',
    (t) async {
      final cashier = _Cashier()..register = 'ККТ-31';
      await cashier.open(t);
      expect(find.text('Кассир · Оператор 1'), findsOneWidget);
      expect(find.text('Касса · Касса №1 · Аппарат ККТ-31'), findsOneWidget);
      await t.enterText(_find('cashier_smart_amount_field'), '11,55');
      await t.pump(const Duration(milliseconds: 330));
      cashier.register = 'ККТ-32';
      cashier.sync.changed();
      await t.pumpAndSettle();
      expect(find.text('Касса · Касса №1 · Аппарат ККТ-32'), findsOneWidget);
      expect(find.text('11,55'), findsOneWidget);
      expect(
        t.widget<FilledButton>(_find('cashier_sheet_submit_btn')).onPressed,
        isNull,
      );
      await _tap(t, _find('cashier_confirm_sources'));
      await _tap(t, find.text('Банк'));
      expect(find.textContaining('Оператор 1'), findsNothing);
      expect(find.textContaining('ККТ-32'), findsNothing);
      expect(cashier.writes, isEmpty);
    },
  );

  testWidgets('Смена обновляется только по событию, без повторного приёма', (
    tester,
  ) async {
    final cashier = _Cashier();
    await cashier.open(tester);
    await tester.enterText(_find('cashier_smart_amount_field'), '185,45');
    await tester.pump(const Duration(milliseconds: 330));
    cashier.sync.changed();
    await tester.pumpAndSettle();
    expect(cashier.loads, 2);
    expect(_find('cashier_confirm_sources'), findsNothing);
    cashier.shift = 20;
    cashier.sync.changed();
    await tester.pumpAndSettle();
    expect(cashier.loads, 3);
    expect(find.text('Касса №1 · №20'), findsOneWidget);
    expect(find.text('185,45'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(_find('cashier_sheet_submit_btn')).onPressed,
      isNull,
    );
    expect(cashier.writes, isEmpty);
    await _tap(tester, _find('cashier_confirm_sources'));
    await _tap(tester, _find('cashier_sheet_submit_btn'));
    expect(cashier.writes.single.data['shift_id'], 20);
    expect(cashier.writes.single.data['total_amount'], 185.45);
  });

  testWidgets('Новый счёт в банке. Проверка не блокирует следующую панель', (
    tester,
  ) async {
    final cashier = _Cashier();
    await cashier.open(tester);
    await _tap(tester, find.text('Банк'));
    await _tap(tester, find.byType(DropdownButtonFormField<int>));
    await _tap(tester, find.text('Зачисления УК · №28').last);
    cashier.bank = 'Получатель УК';
    cashier.sync.changed();
    await tester.pumpAndSettle();
    expect(find.text('Получатель УК · №28'), findsOneWidget);
    expect(_find('cashier_confirm_sources'), findsOneWidget);
    await _tap(tester, _find('cashier_mode_undoRedo'));
    await _tap(tester, _find('cashier_mode_pay'));
    expect(_find('cashier_confirm_sources'), findsNothing);
    expect(
      tester.widget<FilledButton>(_find('cashier_sheet_submit_btn')).onPressed,
      isNotNull,
    );
    expect(cashier.writes, isEmpty);
  });

  testWidgets('Новая версия чека для переноса не стирает ручные суммы', (
    tester,
  ) async {
    final cashier = _Cashier()..allocation = true;
    await cashier.open(tester, mode: CashierPaySubMode.manual);
    await _tap(tester, find.text('Новая оплата'));
    await _tap(tester, find.textContaining('№44 · ЛС Л-30').last);
    await tester.enterText(find.byType(TextField).first, '150');
    await tester.enterText(find.byType(TextField).at(1), '500');
    await tester.pump(const Duration(milliseconds: 330));
    cashier.allocationVersion++;
    cashier.sync.changed();
    await tester.pumpAndSettle();
    expect(find.text('150'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    expect(find.textContaining('Перенос недоступен'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(_find('cashier_sheet_submit_btn')).onPressed,
      isNull,
    );
    expect(cashier.writes, isEmpty);
  });

  testWidgets(
    'Возврат сохраняет получателя и причину при сверке остатка и версии',
    (tester) async {
      final cashier = _Cashier();
      await cashier.open(tester);
      await _tap(tester, _find('cashier_mode_undoRedo'));
      await _tapWhileBusy(tester, _find('cashier_undo_btn'));
      await _tapWhileBusy(tester, find.text('Возврат жильцу'));
      await tester.enterText(
        _find('cashier_refund_recipient'),
        'Получатель возврата 123',
      );
      await tester.enterText(
        _find('cashier_reversal_basis'),
        'Ошибка счёта 123',
      );
      Future<void> change() async {
        cashier.sync.changed();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }

      bool enabled() =>
          tester
              .widget<FilledButton>(_find('cashier_reversal_confirm'))
              .onPressed !=
          null;
      await change();
      expect(enabled(), isTrue);
      cashier.balance = 400000;
      await change();
      expect(enabled(), isFalse);
      expect(find.textContaining('Остаток кассы изменился'), findsOneWidget);
      await _tapWhileBusy(tester, _find('cashier_confirm_new_balance'));
      expect(enabled(), isTrue);
      cashier.version++;
      await change();
      expect(cashier.operationLoads, 4);
      expect(find.text('Получатель возврата 123'), findsOneWidget);
      expect(find.text('Ошибка счёта 123'), findsOneWidget);
      expect(find.textContaining('Оплата изменилась'), findsOneWidget);
      expect(enabled(), isFalse);
      expect(cashier.writes, isEmpty);
      await _tapWhileBusy(tester, find.text('Назад'));
    },
  );

  testWidgets(
    'Событие синхронизации не отправляет автономную оплату повторно',
    (tester) async {
      final cashier = _Cashier()..allowOffline = true;
      await cashier.open(tester);
      await cashier.disconnect(tester);
      await _pay(tester, '650');
      cashier.sync.offline = true;
      cashier.sync.changed();
      await tester.pumpAndSettle();
      expect(cashier.loads, 1);
      expect(cashier.writes, isEmpty);
      final queued = await tester.runAsync(
        () => cashier.repo.getDuePending(
          organizationId: 7,
          userId: 3,
          ignoreSchedule: true,
        ),
      );
      expect(queued, hasLength(1));
    },
  );

  testWidgets('Переходы к чеку и сменам. После закрытия касса обновляется', (
    tester,
  ) async {
    final cashier = _Cashier();
    await cashier.open(tester);
    expect(find.text('Касса №1 · №12'), findsOneWidget);
    expect(find.textContaining('будущая дата'), findsOneWidget);
    await _tap(tester, find.text('Кассовые смены'));
    expect(find.text('Смены'), findsOneWidget);
    expect(cashier.shiftId, 12);
    cashier.active = false;
    Navigator.of(tester.element(find.text('Смены'))).pop();
    await tester.pumpAndSettle();
    expect(cashier.loads, 2);
    expect(find.textContaining('Нет открытой смены'), findsOneWidget);
    expect(find.text('Карточка оплаты'), findsOneWidget);
    await _tap(tester, _find('finance_payment_101'));
    expect(find.text('Платёж 101'), findsOneWidget);
  });

  testWidgets('Явный выбор банковского счёта исключает привязку к смене', (
    tester,
  ) async {
    final cashier = _Cashier();
    await cashier.open(tester, mode: CashierPaySubMode.byService);
    await _tap(tester, find.text('Банк'));
    expect(find.textContaining('«Чек» → «Карточка оплаты»'), findsOneWidget);
    await _pay(tester, '650');
    expect(cashier.writes, isEmpty);
    expect(find.textContaining('Выберите счёт получателя'), findsOneWidget);
    await _tap(tester, find.byType(DropdownButtonFormField<int>));
    await _tap(tester, find.text('Зачисления УК · №28').last);
    await _tap(tester, find.text('Кассовые смены'));
    expect(find.text('Смены'), findsOneWidget);
    expect(cashier.shiftId, isNull);
    Navigator.of(tester.element(find.text('Смены'))).pop();
    await tester.pumpAndSettle();
    await _pay(tester, '650');
    final request = cashier.writes.single;
    expect(request.path, '/payment-documents/42/pay');
    expect(request.data['bank_account_id'], 28);
    expect(request.data['payment_method'], 'bank');
    expect(request.data, isNot(contains('shift_id')));
    expect(find.textContaining('ожидает сверки банка'), findsOneWidget);
  });

  testWidgets('Две услуги в одном чеке. Смена едина для обеих строк', (
    tester,
  ) async {
    final cashier = _Cashier()..allowOffline = true;
    await cashier.open(tester, mode: CashierPaySubMode.manual);
    await tester.enterText(find.byType(TextField).at(1), '9,10');
    await _pay(tester, '990,90');
    final request = cashier.writes.single;
    expect(request.data['paid_a'], 990.90);
    expect(request.data['paid_b'], 9.10);
    expect(request.data['shift_id'], 12);
    expect(request.data['offline_accepted_cents'], 100000);
    expect(request.data, isNot(contains('bank_account_id')));
  });

  for (final cap in [true, false]) {
    testWidgets('Синхронизация после обрыва. ${cap ? "Сдача" : "Аванс"}', (
      tester,
    ) async {
      final cashier = _Cashier()
        ..allowOffline = true
        ..loseAnswer = true;
      await cashier.open(tester);
      if (cap) await _tap(tester, _find('cashier_cap_to_debt_switch'));
      await _pay(tester, '1500');
      final first = cashier.writes.single;
      final queued = await tester.runAsync(
        () => cashier.repo.getDuePending(
          organizationId: 7,
          userId: 3,
          ignoreSchedule: true,
        ),
      );
      final accepted = cap ? 100000 : 150000;
      expect(queued!.single.amount, accepted / 100);
      expect(_details.withPendingOutbox(queued).totals.paid, accepted / 100);
      // Документ уже обновился, ответ на POST ещё не получен.
      final updated = CashierDocumentDetails.fromJson({
        ..._details.raw,
        'totals': {'paid': accepted / 100, 'debt_end': 1000 - accepted / 100},
        'ledger': [
          {
            'doc_id': _details.id,
            'client_tx_id': first.data['client_tx_id'],
            'kind': 'payment',
            'amount': -accepted / 100,
          },
        ],
      });
      final beforeReplay = updated.withPendingOutbox(queued);
      expect(beforeReplay.totals.paid, accepted / 100);
      expect(beforeReplay.totals.debtEnd, 1000 - accepted / 100);
      expect(beforeReplay.ledger, hasLength(1));
      expect(first.data['shift_id'], 12);
      expect(first.data['total_amount'], 1500);
      expect(first.data['offline_accepted_cents'], accepted);
      expect(
        first.data['offline_accepted_at'],
        first.data['client_created_at'],
      );
      expect(first.headers, isNot(contains('X-Offline-Write')));
      cashier.loseAnswer = false;
      final sync = OutboxSyncService(
        repository: cashier.repo,
        dio: cashier.dio,
        actorScope: () => _scope,
        isServerUnreachable: () => false,
      );
      addTearDown(sync.dispose);
      expect(await tester.runAsync(sync.syncNow), 1);
      expect(await tester.runAsync(sync.syncNow), 0);
      final replay = cashier.writes.last;
      expect(replay.headers['X-Offline-Write'], '1');
      expect(
        replay.headers['Idempotency-Key'],
        first.headers['Idempotency-Key'],
      );
      expect(replay.data, first.data);
    });
  }

  testWidgets('Первое подтверждение после восстановления связи относится к новой кнопке', (t) async {
    final cashier = _Cashier()..allowOffline = true;
    await cashier.open(t);
    await t.enterText(find.byType(TextField).first, '7,57');
    await t.pump(const Duration(milliseconds: 330));
    await t.pumpAndSettle();
    final button = _find('cashier_sheet_submit_btn');
    VoidCallback current() => t.widget<FilledButton>(button).onPressed!;
    final online = current();
    await cashier.disconnect(t);
    online();
    await t.pumpAndSettle();
    final offline = current();
    final context = t.element(find.byType(CashierOperationPanel));
    cashier.offline = false;
    ProviderScope.containerOf(context, listen: false).invalidate(isOfflineProvider);
    await t.pumpAndSettle();
    online();
    offline();
    await t.pumpAndSettle();
    expect(cashier.writes, isEmpty);
    expect(
      await t.runAsync(() => cashier.repo.getUnsyncedForOrganization(7, userId: 3)),
      isEmpty,
    );
    await _tap(t, button);
    expect(cashier.writes.single.data['shift_id'], 12);
    expect(cashier.writes.single.data['offline_accepted_cents'], 757);
  });

  testWidgets('Потеря сети после выбора смены сохраняет источник в очереди', (
    tester,
  ) async {
    final cashier = _Cashier()..allowOffline = true;
    await cashier.open(tester);
    await cashier.disconnect(tester);
    expect(find.textContaining('Смена №12'), findsOneWidget);
    await _pay(tester, '650');
    expect(cashier.writes, isEmpty);
    final queued = await tester.runAsync(
      () => cashier.repo.getDuePending(
        organizationId: 7,
        userId: 3,
        ignoreSchedule: true,
      ),
    );
    expect(queued!.single.payloadJson, contains('"shift_id":12'));
    expect(
      queued.single.payloadJson,
      contains('"offline_accepted_cents":65000'),
    );
  });

  testWidgets('Запрет возврата при потере связи в окне подтверждения', (
    tester,
  ) async {
    final cashier = _Cashier()..allowOffline = true;
    await cashier.open(tester);
    await _tap(tester, _find('cashier_mode_undoRedo'));
    await _tapWhileBusy(tester, _find('cashier_undo_btn'));
    await _tapWhileBusy(tester, find.text('Возврат жильцу'));
    await tester.enterText(_find('cashier_refund_recipient'), 'Получатель');
    await tester.enterText(_find('cashier_reversal_basis'), 'Проверка');
    await cashier.disconnect(tester);
    expect(
      tester.widget<FilledButton>(_find('cashier_reversal_confirm')).onPressed,
      isNull,
    );
    expect(cashier.writes, isEmpty);
    await _tapWhileBusy(tester, find.text('Назад'));
  });

  testWidgets('Техническая отмена оставляет сумму в кассе для переноса', (
    tester,
  ) async {
    final cashier = _Cashier();
    await cashier.open(tester);
    await _tap(tester, _find('cashier_mode_undoRedo'));
    await _tapWhileBusy(tester, _find('cashier_undo_btn'));
    await _tapWhileBusy(tester, find.text('Без движения денег'));
    expect(find.textContaining('→ ${formatMoney(350000)}'), findsOneWidget);
    await tester.enterText(
      _find('cashier_reversal_basis'),
      'Другой лицевой счёт',
    );
    await _tapWhileBusy(tester, _find('cashier_reversal_confirm'));
    await tester.pumpAndSettle();
    expect(cashier.writes.single.data['finance_action'], 'technical');
    expect(cashier.loads, 2);
    expect(find.textContaining('Перенос без нового приёма'), findsOneWidget);
  });

  for (final loseNetwork in [true, false]) {
    testWidgets(
      'Перенос только онлайн, без нового источника. Обрыв связи = $loseNetwork',
      (tester) async {
        final cashier = _Cashier()
          ..allocation = true
          ..allowOffline = true;
        await cashier.open(tester);
        await _tap(tester, find.text('Новая оплата'));
        await _tap(tester, find.textContaining('№44 · ЛС Л-30').last);
        expect(find.textContaining('Сумма должна совпасть'), findsOneWidget);
        await _pay(tester, '649,99');
        expect(cashier.writes, isEmpty);
        expect(find.textContaining('Сумма не совпадает'), findsWidgets);
        if (loseNetwork) {
          await cashier.disconnect(tester);
          expect(
            tester
                .widget<FilledButton>(_find('cashier_sheet_submit_btn'))
                .onPressed,
            isNull,
          );
          expect(cashier.writes, isEmpty);
        } else {
          await _pay(tester, '650');
          final data = cashier.writes.single.data;
          expect(data['allocation_payment_id'], 44);
          expect(data['allocation_version'], 9);
          expect(data['payment_date'], '2026-02-15');
          expect(data['payment_method'], 'cashier');
          expect(data, isNot(contains('shift_id')));
          expect(data, isNot(contains('bank_account_id')));
          expect(data, isNot(contains('offline_accepted_at')));
          expect(find.textContaining('Распределение изменено'), findsOneWidget);
          expect(cashier.loads, 2);
        }
        final queued = await tester.runAsync(
          () => cashier.repo.getDuePending(
            organizationId: 7,
            userId: 3,
            ignoreSchedule: true,
          ),
        );
        expect(queued, isEmpty);
      },
    );
  }

  for (final status in ['posted', 'cancelled', 'refunded']) {
    testWidgets('Изменение оплаты с проверкой остатка и версии ($status)', (
      tester,
    ) async {
      final cashier = _Cashier()..status = status;
      await cashier.open(tester);
      await _tap(tester, _find('cashier_mode_undoRedo'));
      final undo = status == 'posted';
      await _tapWhileBusy(
        tester,
        _find(undo ? 'cashier_undo_btn' : 'cashier_redo_btn'),
      );
      expect(cashier.writes, isEmpty);
      expect(find.textContaining('Оплата №101'), findsOneWidget);
      final after = undo
          ? 285000
          : status == 'refunded'
          ? 350000
          : 415000;
      expect(find.textContaining('→ ${formatMoney(after)}'), findsOneWidget);
      if (undo) {
        await _tapWhileBusy(tester, find.text('Возврат жильцу'));
        await tester.enterText(_find('cashier_refund_recipient'), 'Получатель');
      }
      if (status != 'cancelled') {
        expect(
          tester
              .widget<FilledButton>(_find('cashier_reversal_confirm'))
              .onPressed,
          isNull,
        );
      }
      await tester.enterText(_find('cashier_reversal_basis'), 'Проверка');
      await _tapWhileBusy(tester, _find('cashier_reversal_confirm'));
      await tester.pumpAndSettle();
      final request = cashier.writes.single;
      expect(request.data, {
        'expected_operation_id': 15,
        'receipt_version': 4,
        'reason': 'Проверка',
        'finance_action': undo
            ? 'refund'
            : status == 'refunded'
            ? 'technical'
            : 'restore',
        if (undo) 'recipient': 'Получатель',
      });
    });
  }
}
