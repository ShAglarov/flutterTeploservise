import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/theme_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/screens/qr_payments/decision_screen.dart';
import 'package:teploservice_flutter/screens/qr_payments/review_screen.dart';
import 'package:teploservice_flutter/screens/settings_screen.dart';
import 'package:teploservice_flutter/services/action_log_service.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/installer_downloads.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/qr_payments_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

const _reviews = '/qr-payments/reviews';
const _decisions = '$_reviews/decisions';
const _options = '$_reviews/42/options';
const _reference = 'INV-AB12345XYZ';
const _day = '2026-12-01';
const _reason = 'Сверено с банковским документом';
const _field = Key('qr-decision-reason');
const _row = Key('qr-transfer-42');

class _Memory implements FinanceVault {
  final values = <String, Map<String, dynamic>>{};
  @override
  Future<void> clear() async => values.clear();
  @override
  Future<List<String>> keys(String prefix) async =>
      values.keys.where((key) => key.startsWith(prefix)).toList();
  @override
  Future<Map<String, dynamic>?> read(String key) async => values[key];
  @override
  Future<void> remove(String key) async => values.remove(key);
  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    values[key] = value;
  }
}

class _Logs extends Fake implements ActionLogService {
  @override
  Future<void> requestFlush() async {}
}

/// Run FinanceApi, its long poll, the HTTP QR service and the journal route together.
class _Bank {
  final dio = Dio();
  final requests = <RequestOptions>[];
  final waits = <Completer<String>>[];
  final history = <int>[];
  int changes = 0;
  bool edited = false;
  bool offline = false;
  bool review = true;
  bool hasTransfer = true;
  int session = 1;
  int? denial;
  Completer<void>? hold;
  late FinanceApi api;

  int count(String path) => requests.where((r) => r.path == path).length;

  Future<Object> _response(RequestOptions r) async {
    requests.add(r);
    switch (r.path) {
      case '/finance/changes':
        final reply = Completer<String>();
        waits.add(reply);
        final revision = await reply.future;
        return {
          'revision': revision,
          'changed': r.queryParameters['since'] != null,
        };
      case '/payment-documents/statistics':
        return {'total_charged': 0, 'total_paid': 0, 'total_debt': 0};
      case '/payment-documents/':
        return {'total': 0, 'items': []};
      case _reviews:
        final present = hasTransfer;
        await hold?.future;
        if (!present) return {'items': [], 'total': 0};
        return {
          'items': [
            {
              'id': 42,
              'amount_kopecks': 300000,
              'booked_on': _day,
              'reference': _reference,
              'reason': 'Суммы различаются',
              'purpose': _reference,
              'can_resolve': true,
            },
          ],
          'total': 1,
        };
      case _options:
        return {
          'review_id': 42,
          'bank_id': 'bank-1',
          'booked_on': _day,
          'invoice_kopecks': 320000,
          'amount_kopecks': 300000,
          'debt_kopecks': 320000,
          'personal_account': '000124',
          'reference': _reference,
          'payment_document_id': 9,
          'entry_id': 17,
          'statement_id': 58,
          'actions': ['partial', 'refund', 'clarify'],
          'directions': ['uk', 'common'],
          'revision': (edited ? 'b' : 'a') * 64,
        };
      case _decisions:
        final offset = r.queryParameters['offset'] as int;
        history.add(offset);
        final turn = history.length;
        await hold?.future;
        return {
          'items': [
            {
              'action': 'partial',
              'amount_kopecks': 300000,
              'bank_id': 'bank-1',
              'reference': _reference,
              'reason': 'Страница $offset · ответ $turn',
              'decided_at': '2026-12-01T10:00:00+00:00',
              'actor_id': 1,
              'reviewer_name': 'Тестовый сотрудник',
              'payment_id': 31,
              'entry_id': 17,
              'statement_id': 58,
            },
          ],
          'has_more': offset == 0,
        };
      case '/finance/journal/entries/17':
        return {
          'id': 17,
          'source': 'bank',
          'kind': 'income',
          'occurred_on': _day,
          'created_at': '2026-12-01T10:00:00Z',
          'category': 'Оплата по QR',
          'account_name': 'Расчётный счёт',
          'account_id': 11,
          'status': 'posted',
          'delta_cents': 300000,
          'amount_cents': 300000,
        };
      default:
        if (r.path.startsWith('/finance/') ||
            r.path.startsWith('/qr-payments/')) {
          throw StateError(r.path);
        }
        return [];
    }
  }

  Future<ProviderContainer> show(
    WidgetTester t,
    Widget home, {
    bool reconcile = true,
    OrganizationFunction mode = OrganizationFunction.uk,
  }) async {
    t.view.physicalSize = const Size(440, 960);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) async {
          final result = await _response(r);
          if (r.path == _reviews && denial != null) {
            h.reject(
              DioException(
                requestOptions: r,
                response: Response(requestOptions: r, statusCode: denial),
                type: DioExceptionType.badResponse,
              ),
            );
            return;
          }
          h.resolve(Response(requestOptions: r, data: result, statusCode: 200));
        },
      ),
    );
    api = FinanceApi(dio)
      ..enableOffline(
        _Memory(),
        org: 1,
        offline: false,
        checkRights: () async {
          changes++;
        },
      );
    addTearDown(api.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          financeApiProvider.overrideWithValue(api),
          isOfflineProvider.overrideWith((_) => offline),
          tenantSessionProvider.overrideWith((_) => session),
          currentOrganizationProvider.overrideWithBuild((_, _) => 1),
          currentOrganizationFunctionProvider.overrideWithBuild((_, _) => mode),
          permissionStateProvider.overrideWithBuild(
            (_, _) => PermissionSnapshot(
              isLoaded: true,
              permissions: {
                'account.read': true,
                'account.create': true,
                'qr_payments.reconcile': review,
                'finance.read': reconcile,
                'finance.reconcile': reconcile,
                'finance.post': reconcile,
              },
            ),
          ),
          actionLogServiceProvider.overrideWithValue(_Logs()),
          outboxSummaryProvider.overrideWith(
            (_) => Stream.value(const OutboxSummary()),
          ),
          outboxActiveItemsProvider.overrideWith((_) => Stream.value(const [])),
          outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
          serverReachabilityProvider.overrideWith(
            () => ServerReachabilityNotifier(() async => true),
          ),
          pendingCountsProvider.overrideWith(
            (_) => Stream.value(const PendingCounts()),
          ),
          serverStateProvider.overrideWith(
            (_) => Stream.value(const ServerManagerState()),
          ),
          currentUserProvider.overrideWith(
            (_) async => APIUserResponse(
              id: 1,
              username: 'operator',
              email: 'operator@example.invalid',
              lastName: 'Оператор',
              firstName: 'Тест',
              role: UserRole.admin,
              isActive: true,
              createdAt: '2026-12-01T00:00:00Z',
            ),
          ),
          themeControllerProvider.overrideWithBuild(
            (_, _) => ThemePreference.light,
          ),
          installerSupportedProvider.overrideWith((_) async => false),
          windowsStoreIdProvider.overrideWithValue(''),
          installerDownloadsProvider.overrideWith(
            (_) async => const InstallerDownloads(windows: null, android: null),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: home,
          onGenerateRoute: financeRoute,
        ),
      ),
    );
    await t.pumpAndSettle();
    return ProviderScope.containerOf(
      t.element(find.byType(MaterialApp)),
      listen: false,
    );
  }

  void signal() => financeSyncFor(api)!.changed();
}

void _hint(
  ProviderContainer scope, {
  String type = 'qr_payment_review',
  int org = 1,
}) {
  scope
      .read(realtimeEventBusProvider)
      .publishForRemoteReaders(
        RealtimeDomainEvent(
          entityType: type,
          action: RealtimeAction.reload,
          rawAction: 'reload',
          organizationId: org,
          receivedAt: DateTime.utc(2026, 12, 1),
        ),
      );
}

Future<void> _tap(WidgetTester t, Finder target) async {
  if (!target.tryEvaluate()) {
    await t.scrollUntilVisible(
      target,
      180,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> _history(WidgetTester t, _Bank bank) async {
  await _tap(t, find.text('Принятые решения'));
  await _tap(t, find.text('Дальше'));
  expect(bank.history, [0, 50]);
  expect(find.text('Страница 50 · ответ 2'), findsOneWidget);
}

Future<void> _holdRefresh(WidgetTester t, _Bank bank) async {
  bank.hold = Completer<void>();
  bank.signal();
  // Deliver the signal, the scheduled frame and Dio's queued interceptor.
  // pumpAndSettle cannot be used while this response is deliberately held.
  for (var i = 0; i < 10 && bank.history.length < 3; i++) {
    await t.pump(const Duration(milliseconds: 16));
  }
  expect(bank.history, [0, 50, 50]);
}

Future<void> _waitForReviewRequest(WidgetTester t, _Bank bank) async {
  for (var i = 0; i < 10 && bank.count(_reviews) < 2; i++) {
    await t.pump(const Duration(milliseconds: 16));
  }
  expect(bank.count(_reviews), 2);
}

void main() {
  testWidgets(
    'QR-only видит новый спор по WS, а без сигнала работает резервная сверка',
    (t) async {
      final bank = _Bank()..hasTransfer = false;
      final scope = await bank.show(
        t,
        const QrReviewScreen(),
        mode: OrganizationFunction.rso,
        reconcile: false,
      );
      expect(find.text('Ожидают сверки: 0'), findsOneWidget);
      bank.hasTransfer = true;
      _hint(scope, org: 2);
      _hint(scope, type: 'saved_location');
      await t.pump(const Duration(seconds: 29));
      await t.pumpAndSettle();
      expect(bank.count(_reviews), 1);
      _hint(scope);
      _hint(scope, type: 'payment_document');
      _hint(scope, type: 'cashier_operation');
      await t.pumpAndSettle();
      expect(bank.count(_reviews), 2);
      expect(find.byKey(_row), findsOneWidget);
      bank.hasTransfer = false;
      await t.pump(const Duration(seconds: 2));
      expect(bank.count(_reviews), 2);
      await t.pump(const Duration(seconds: 29));
      await t.pumpAndSettle();
      expect(bank.count(_reviews), 3);
      expect(find.text('Ожидают сверки: 0'), findsOneWidget);
      bank.hasTransfer = true;
      await t.pump(const Duration(seconds: 31));
      await t.pumpAndSettle();
      expect(find.byKey(_row), findsOneWidget);
      expect(bank.count(_reviews), 4);
      expect(bank.waits, isEmpty);
      expect(
        bank.requests.every((r) => r.method == 'GET' && r.path == _reviews),
        isTrue,
      );
    },
  );

  testWidgets(
    'Сверка ждёт единственный GET, после пачки WS и финансовых событий догоняет один раз',
    (t) async {
      final bank = _Bank();
      final scope = await bank.show(t, const QrReviewScreen());
      bank.hold = Completer<void>();
      bank.signal();
      _hint(scope);
      await _waitForReviewRequest(t, bank);
      bank.hasTransfer = false;
      for (var i = 0; i < 3; i++) {
        _hint(scope, type: 'cashier_operation');
        bank.signal();
        await t.pump(const Duration(seconds: 35));
      }
      expect(bank.count(_reviews), 2);
      bank.hold!.complete();
      await t.pumpAndSettle();
      expect(bank.count(_reviews), 3);
      expect(find.byKey(_row), findsNothing);
      await _history(t, bank);
      _hint(scope);
      await t.pump(const Duration(seconds: 60));
      await t.pumpAndSettle();
      expect(bank.history, [0, 50]);
      expect(bank.count(_reviews), 3);
    },
  );

  testWidgets(
    'Офлайн, пауза шлюза и фон останавливают очередь до возвращения',
    (t) async {
      final bank = _Bank()..offline = true;
      final scope = await bank.show(
        t,
        const QrReviewScreen(),
        reconcile: false,
      );
      final gate = scope.read(backgroundProcessGateProvider);
      Future<void> idle(int count) async {
        _hint(scope);
        await t.pump(const Duration(seconds: 60));
        expect(bank.count(_reviews), count);
      }

      await idle(0);
      bank.offline = false;
      scope.invalidate(isOfflineProvider);
      await t.pumpAndSettle();
      expect(bank.count(_reviews), 1);
      gate.transitionTo(BackgroundProcessMode.transitioning);
      await idle(1);
      gate.transitionTo(BackgroundProcessMode.active);
      await t.pumpAndSettle();
      expect(bank.count(_reviews), 2);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await idle(2);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(bank.count(_reviews), 3);
      bank.offline = true;
      scope.invalidate(isOfflineProvider);
      await t.pumpAndSettle();
      expect(find.byKey(_row), findsNothing);
      await idle(3);
      bank.offline = false;
      scope.invalidate(isOfflineProvider);
      _hint(scope);
      await t.pumpAndSettle();
      expect(bank.count(_reviews), 4);
    },
  );

  for (final logout in [true, false]) {
    testWidgets(
      'Запоздалая сверка не возвращается после ${logout ? "нового сеанса той же УК" : "отзыва права QR"}',
      (t) async {
        final bank = _Bank()..hasTransfer = false;
        final scope = await bank.show(
          t,
          const QrReviewScreen(),
          reconcile: false,
        );
        bank.hasTransfer = true;
        bank.hold = Completer<void>();
        _hint(scope);
        await _waitForReviewRequest(t, bank);
        _hint(scope);
        await t.pump();
        if (logout) {
          bank.session++;
          scope.invalidate(tenantSessionProvider);
        } else {
          bank.review = false;
          scope.invalidate(permissionStateProvider);
        }
        await t.pump();
        bank.hold!.complete();
        await t.pumpAndSettle();
        _hint(scope);
        await t.pump(const Duration(seconds: 60));
        await t.pumpAndSettle();
        expect(bank.count(_reviews), 2);
        expect(find.textContaining('нет права'), findsOneWidget);
        expect(find.byKey(_row), findsNothing);
      },
    );
  }

  testWidgets('Отказ сервера закрывает данные и останавливает автозапросы', (
    t,
  ) async {
    final bank = _Bank();
    final scope = await bank.show(t, const QrReviewScreen(), reconcile: false);
    bank.denial = 403;
    _hint(scope);
    await t.pumpAndSettle();
    expect(find.textContaining('Доступ к платежам закрыт'), findsOneWidget);
    expect(find.byKey(_row), findsNothing);
    _hint(scope);
    await t.pump(const Duration(seconds: 60));
    await t.pumpAndSettle();
    expect(bank.count(_reviews), 2);
  });

  for (final settings in [true, false]) {
    testWidgets(
      '2.15 ${settings ? "Настройки" : "ПД"} → сверка и решение используют один опрос',
      (t) async {
        final bank = _Bank();
        final scope = await bank.show(
          t,
          settings ? const SettingsScreen() : const PaymentDocumentsScreen(),
        );
        expect(bank.waits, isEmpty);
        if (settings) {
          await t.enterText(find.byType(TextField), 'QR');
          await t.pumpAndSettle();
          await _tap(
            t,
            find.text('Сверка переводов по QR', findRichText: true),
          );
        } else {
          await _tap(t, find.byKey(const Key('payment_docs_qr_review')));
        }
        expect(find.byType(QrReviewScreen), findsOneWidget);
        expect(bank.waits, hasLength(1));
        await _tap(t, find.byKey(_row));
        expect(bank.waits, hasLength(1));
        expect(bank.count(_options), 1);
        await _tap(t, find.text('Частичный зачёт'));
        await _tap(t, find.text('Управление домами'));
        await _tap(t, find.byKey(_field));
        await t.enterText(find.byKey(_field), _reason);
        await t.pumpAndSettle();
        await _tap(t, find.byType(CheckboxListTile));
        expect(find.text('Подтвердить · Частичный зачёт'), findsOneWidget);
        _hint(scope);
        await t.pump(const Duration(seconds: 35));
        expect(bank.count(_reviews), 1);
        expect(bank.count(_options), 1);
        expect(
          t.widget<TextField>(find.byKey(_field)).controller!.text,
          _reason,
        );
        bank.waits.first.complete('before');
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        expect(bank.waits, hasLength(2));
        bank.edited = true;
        bank.waits.last.complete('after');
        await t.pumpAndSettle();
        expect(bank.changes, 1);
        expect(bank.count(_options), 2);
        expect(bank.count(_reviews), 1);
        expect(
          t.widget<TextField>(find.byKey(_field)).controller!.text,
          _reason,
        );
        expect(
          t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          false,
        );
        expect(find.text('Направление зачёта'), findsNothing);
        expect(find.text('Сохранить решение'), findsOneWidget);
        await t.pageBack();
        await t.pumpAndSettle();
        expect(bank.count(_reviews), 2);
        expect(bank.requests.where((r) => r.method != 'GET'), isEmpty);
      },
    );
  }

  testWidgets(
    'История сохраняет страницу без событий и догоняет прерванный запрос один раз',
    (t) async {
      final bank = _Bank();
      await bank.show(t, const QrReviewScreen());
      await _history(t, bank);
      await _tap(t, find.text('Движение № 17'));
      await t.pageBack();
      await t.pumpAndSettle();
      expect(bank.history, [0, 50]);
      await _holdRefresh(t, bank);
      await _tap(t, find.text('Движение № 17'));
      bank.hold!.complete();
      await t.pumpAndSettle();
      expect(bank.history, [0, 50, 50]);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(bank.history, [0, 50, 50, 50]);
      expect(find.text('Страница 50 · ответ 4'), findsOneWidget);
    },
  );

  testWidgets(
    '2.15 Несколько изменений под проводкой обновляют ту же страницу истории один раз',
    (t) async {
      final bank = _Bank();
      await bank.show(t, const QrReviewScreen());
      await _history(t, bank);
      await _tap(t, find.text('Движение № 17'));
      expect(find.text('Операция № 17'), findsOneWidget);
      expect(bank.count('/finance/journal/entries/17'), 1);
      for (var i = 0; i < 3; i++) {
        bank.signal();
        await t.pumpAndSettle();
      }
      expect(bank.history, [0, 50]);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(bank.history, [0, 50, 50]);
      expect(find.text('Страница 50 · ответ 3'), findsOneWidget);
    },
  );

  testWidgets(
    '2.15 Форма сама запускает опрос, отзыв УК останавливает чтение',
    (t) async {
      final bank = _Bank();
      final scope = await bank.show(t, const Scaffold());
      final subscription = scope.listen(qrPaymentsProvider, (_, _) {});
      final api = subscription.read();
      final page = await t.runAsync(() => api.reviews(0));
      final row = page!.items.single;
      expect(bank.waits, isEmpty);
      unawaited(
        t
            .state<NavigatorState>(find.byType(Navigator))
            .push<void>(
              MaterialPageRoute(
                builder: (_) => QrDecisionScreen(api: api, row: row),
              ),
            ),
      );
      await t.pumpAndSettle();
      subscription.close();
      expect(bank.waits, hasLength(1));
      expect(bank.count(_options), 1);
      scope
          .read(currentOrganizationFunctionProvider.notifier)
          .set(OrganizationFunction.rso);
      await t.pumpAndSettle();
      bank.signal();
      await t.pumpAndSettle();
      expect(bank.count(_options), 1);
      expect(find.textContaining('нет права'), findsOneWidget);
      expect(find.text('Частичный зачёт'), findsNothing);
    },
  );

  for (final (mode, finance) in [
    (OrganizationFunction.uk, false),
    (OrganizationFunction.rso, true),
  ]) {
    testWidgets(
      '2.15 Только QR в ${mode.name} не включает финансовый опрос и решения',
      (t) async {
        final bank = _Bank();
        await bank.show(
          t,
          const QrReviewScreen(),
          mode: mode,
          reconcile: finance,
        );
        expect(find.byKey(_row), findsOneWidget);
        expect(find.text('Принятые решения'), findsNothing);
        expect(bank.waits, isEmpty);
        // Even if the server advertises resolution, the current mode and rights win.
        await _tap(t, find.byKey(_row));
        bank.signal();
        await t.pumpAndSettle();
        expect(bank.count(_options), 0);
        expect(bank.waits, isEmpty);
        expect(find.text('Частичный зачёт'), findsNothing);
        expect(bank.history, isEmpty);
      },
    );
  }

  testWidgets(
    '2.15 Занятый список объединяет события и повторно читает страницу один раз',
    (t) async {
      final bank = _Bank();
      await bank.show(t, const QrReviewScreen());
      await _history(t, bank);
      await _holdRefresh(t, bank);
      for (var i = 0; i < 3; i++) {
        bank.signal();
        await t.pump();
      }
      expect(bank.history, [0, 50, 50]);
      bank.hold!.complete();
      await t.pumpAndSettle();
      expect(bank.history, [0, 50, 50, 50]);
      expect(find.text('Страница 50 · ответ 4'), findsOneWidget);
    },
  );

  testWidgets(
    '2.15 Запоздалый ответ и ожидающее обновление не переходят к другой организации',
    (t) async {
      final bank = _Bank();
      final scope = await bank.show(t, const QrReviewScreen());
      await _history(t, bank);
      await _holdRefresh(t, bank);
      bank.signal();
      await t.pump();
      scope.read(currentOrganizationProvider.notifier).set(2);
      await t.pump();
      bank.hold!.complete();
      await t.pumpAndSettle();
      bank.signal();
      await t.pumpAndSettle();
      expect(bank.history, [0, 50, 50]);
      expect(find.textContaining('Страница 50'), findsNothing);
      expect(find.textContaining('нет права'), findsOneWidget);
    },
  );

  testWidgets(
    '2.15 Опрос не перечитывает скрытую форму до возврата из журнала',
    (t) async {
      final bank = _Bank();
      await bank.show(t, const QrReviewScreen());
      await _tap(t, find.byKey(_row));
      expect(bank.count(_options), 1);
      await _tap(t, find.text('Движение № 17'));
      expect(find.text('Операция № 17'), findsOneWidget);
      bank.edited = true;
      for (var i = 0; i < 3; i++) {
        bank.signal();
        await t.pumpAndSettle();
      }
      expect(bank.count(_options), 1);
      expect(bank.count(_reviews), 1);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(bank.count(_options), 2);
      expect(bank.count(_reviews), 1);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(bank.count(_reviews), 2);
      bank.signal();
      await t.pumpAndSettle();
      expect(bank.count(_options), 2);
      expect(bank.count(_reviews), 3);
    },
  );
}
