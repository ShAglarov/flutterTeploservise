import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/models/cashier_outbox.dart';
import 'package:teploservice_flutter/providers/cashier_outbox_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/account_dossier_360_screen.dart';
import 'package:teploservice_flutter/screens/cashier_detail_screen.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';

import '../offline/fake_adapter.dart';
import '../support/action_rights.dart';

class _Device extends Fake implements DeviceIdService {}

class _Socket extends Fake implements RealtimeService {
  final reconnect = StreamController<void>.broadcast();
  @override
  Stream<void> get onReconnect => reconnect.stream;
}

class _Reach extends ServerReachabilityNotifier {
  @override
  ServerReachability build() => initial;
  ServerReachability initial = ServerReachability.reachable;
  void publish(ServerReachability status) => state = status;
}

final _ref = Provider<Ref>((ref) => ref);
const _details = '/payment-documents/9/details';
const _pd = '/payment-documents/';
const _dossier = '/accounts/7/dossier-360';
const _history = '/payment-documents/9/operations';
const _views = {_details, _pd, _dossier};

/// The page is real (v3 → Drift → readers), transport and responses stay local.
class _Client {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final transport = RealtimeTransport(() => 5, currentUser: () => 42);
  final frames = <Frame>[];
  final socket = _Socket();
  final reach = _Reach();
  final rights = ActionRights({PermissionKey.accountRead});
  final api = FakeAdapter();
  final held = <String>{};
  final release = Completer<void>();
  late final dio = fakeDio(api);
  late final scope = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      offlineIdentityProvider.overrideWithBuild(
        (_, _) => (user: 42, org: 5, suffix: '_qa', folder: 'qa'),
      ),
      currentOrganizationProvider.overrideWithBuild((_, _) => 5),
      realtimeServiceProvider.overrideWithValue(socket),
      realtimeTransportProvider.overrideWithValue(transport),
      dioProvider.overrideWithValue(dio),
      financeApiProvider.overrideWithValue(FinanceApi(dio)),
      permissionStateProvider.overrideWith(() => rights),
      cashierOutboxProvider.overrideWith((_, _) => const CashierOutbox()),
      outboxActorScopeProvider.overrideWithValue(
        const OutboxActorScope(organizationId: 5, userId: 42),
      ),
      outboxSummaryProvider.overrideWith(
        (_) => Stream.value(const OutboxSummary()),
      ),
      outboxActiveItemsProvider.overrideWith((_) => Stream.value(const [])),
      outboxDocItemsProvider(9).overrideWith((_) => Stream.value(const [])),
      outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
      serverReachabilityProvider.overrideWith(() => reach),
      if (fixedNetwork) isOfflineProvider.overrideWithValue(false),
      noNetworkInterfaceProvider.overrideWith((_) => noInterface),
      canEditOfflineProvider.overrideWithValue(false),
    ],
  );
  late final sync = DataSyncService(
    scope.read(_ref),
    scope.read(syncRepositoryProvider),
    socket,
    _Device(),
  );
  bool fixedNetwork = false;
  bool paid = false, noInterface = false, hold = false, fail = false;

  int count(String path) => api.requests.where((r) => r.path == path).length;
  Object reply(String path) {
    final amounts = {
      'charged': 422.4,
      'paid': paid ? 422.4 : 47.21,
      'debt_end': paid ? 0 : 375.19,
    };
    const identity = {
      'id': 9,
      'period_date': '2027-01-01',
      'account_id': 7,
      'account_number': 'ЛС-7',
    };
    return switch (path) {
      _details => {
        ...identity,
        'updated_at': paid ? '2027-01-02T00:02:03Z' : '2027-01-02T00:00:00Z',
        'is_latest_period': true,
        'document_status': paid ? 'paid' : 'partial',
        'totals': amounts,
        'services': [
          {'key': 'heating', 'label': 'Отопление', ...amounts},
        ],
      },
      _pd => {
        'items': [
          {
            ...identity,
            for (final entry in amounts.entries)
              'total_${entry.key}': entry.value,
          },
        ],
        'total': 1,
      },
      _dossier => {
        'account': {...identity, 'id': 7},
        'payment_discipline': {
          'status_label': paid ? 'Без задолженности' : 'Есть задолженность',
          'current_debt': amounts['debt_end'],
          'total_paid_12m': amounts['paid'],
        },
      },
      _history => {
        'doc_id': 9,
        'total': paid ? 1 : 0,
        'operations': [
          if (paid)
            {
              'id': 46,
              'operation_type': 'payment',
              'channel': 'bank_qr',
              'payment_method': 'bank',
              'amount': 375.19,
            },
        ],
      },
      '/payment-documents/statistics' => {
        'total_paid': amounts['paid'],
        'total_debt': amounts['debt_end'],
        'total_charged': 422.4,
        'debtors_count': paid ? 0 : 1,
      },
      _ => [],
    };
  }

  Future<void> start(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1410, 1550);
    addTearDown(t.view.reset);
    addTearDown(() async {
      if (!release.isCompleted) release.complete();
      transport.detach();
      sync.dispose();
      scope.dispose();
      dio.close();
      await socket.reconnect.close();
      await db.close();
    });
    for (final path in {
      ..._views,
      _history,
      '/payment-documents/statistics',
      '/payment-documents/locations',
      '/payment-documents/periods',
      '/import/xls-details/7',
    }) {
      api.on('GET', '/api/v1$path', (_) => FakeReply(200, reply(path)));
    }
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (r, h) async {
          final path = r.requestOptions.path;
          if (hold && _views.contains(path) && held.add(path)) {
            await release.future;
            if (fail) {
              h.reject(
                DioException(
                  requestOptions: r.requestOptions,
                  type: DioExceptionType.connectionError,
                ),
              );
              return;
            }
          }
          h.next(r);
        },
      ),
    );
    transport.bind(sync.applyCommittedScopes);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: scope,
        child: const MaterialApp(
          home: Row(
            children: [
              Expanded(child: CashierDetailScreen(docId: 9)),
              Expanded(child: PaymentDocumentsScreen()),
              Expanded(child: AccountDossier360Screen(accountId: 7)),
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('375,19', findRichText: true), findsWidgets);
    await connect(t, 0);
  }

  Future<void> connect(WidgetTester t, int after) async {
    transport.open(dio.options.baseUrl, frames.add);
    transport.handle({
      'type': 'ready',
      'v': 3,
      'replay': true,
      'organization_id': 5,
      'user_id': 42,
    });
    await t.pump(Duration.zero);
    await t.pump(const Duration(milliseconds: 16));
    expect(frames.last['type'], 'resume');
    expect(frames.last['after'], after);
  }

  Future<void> page(WidgetTester t, int through) async {
    transport.handle({
      'type': 'changes',
      'v': 3,
      'epoch': 'test',
      'organization_id': 5,
      'after': through - 1,
      'through': through,
      'head': through,
      'recovery': true,
      'effects': {
        'payment_document': ['9'],
        'cashier_operation': ['46'],
      },
    });
    await t.pump(Duration.zero);
    await t.pump(const Duration(milliseconds: 16));
    await t.pump(Duration.zero);
    expect(frames.last['applied_through'], through);
  }

  void checkSettled(WidgetTester t) {
    final debt = t.widget<Text>(
      find.byKey(const Key('cashier_debt_badge_amount')),
    );
    expect(debt.data, '0\u00a0₽');
    expect(
      find.descendant(
        of: find.byType(PaymentDocumentsScreen),
        matching: find.textContaining('422,40', findRichText: true),
      ),
      findsWidgets,
    );
    expect(
      find.textContaining('Без задолженности', findRichText: true),
      findsWidgets,
    );
    expect(find.textContaining('375,19', findRichText: true), findsNothing);
    expect(api.requests.map((r) => r.method), everyElement('GET'));
  }
}

void main() {
  for (final scenario in [
    'cached',
    'stale',
    'twice',
    '499',
    '403',
    'offline',
    'revoked',
    'event',
    'persistent',
  ]) {
    testWidgets('Касса после восстановления · $scenario', (t) async {
      final c = _Client();
      await c.start(t);
      final state = t.state(find.byType(CashierDetailScreen));
      final previous = c.reply(_details);
      c.paid = true;
      if (scenario == 'stale') {
        await c.page(t, 1);
        await t.pumpAndSettle();
        c.checkSettled(t);
      }
      final history = c.count(_history);
      var attempts = 0;
      c.dio.interceptors.add(
        InterceptorsWrapper(
          onResponse: (r, h) {
            if (r.requestOptions.path == _details) {
              attempts++;
              final code = int.tryParse(scenario);
              if (attempts == 1 && code != null) {
                r.statusCode = code;
                h.reject(DioException.badResponse(
                  statusCode: code,
                  requestOptions: r.requestOptions,
                  response: r,
                ));
                return;
              }
              if (attempts == 1 || scenario == 'persistent' ||
                  (scenario == 'twice' && attempts == 2)) {
                r.extra[offlineCacheExtraKey] = true;
                r.data = previous;
              }
            }
            h.next(r);
          },
        ),
      );
      c.socket.reconnect.add(null);
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      expect(attempts, 1);
      expect(c.count(_history), history);
      const notice = 'Есть изменения. Пока доступна только сохранённая версия.';
      if (scenario == 'cached') expect(find.text(notice), findsOneWidget);
      if (scenario == 'offline') c.reach.publish(ServerReachability.unreachable);
      if (scenario == 'revoked') c.rights.change({});
      if (scenario == 'event') await c.page(t, 1);
      await t.pump();
      for (final seconds in [1, 3, 8, 60]) {
        await t.pump(Duration(seconds: seconds));
        await t.pumpAndSettle();
      }
      if (const {'offline', 'revoked', '403'}.contains(scenario)) {
        expect(attempts, 1);
        expect(c.count(_history), history);
      } else if (scenario == 'persistent') {
        expect(attempts, 4);
        expect(c.count(_history), history);
        expect(find.text(notice), findsOneWidget);
      } else {
        expect(attempts, scenario == 'twice' ? 3 : 2);
        expect(c.count(_history), history + 1);
        expect(find.text(notice), findsNothing);
        expect(t.state(find.byType(CashierDetailScreen)), same(state));
        c.checkSettled(t);
      }
      expect(c.api.requests.map((r) => r.method), everyElement('GET'));
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('QR. Старая страница не задерживает оплату после смены сети', (
    t,
  ) async {
    final c = _Client();
    await c.start(t);
    c.hold = true;
    await c.page(t, 1);
    expect(c.held, containsAll(_views));
    c.hold = false;
    c.transport.detach();
    c.noInterface = true;
    c.scope.invalidate(noNetworkInterfaceProvider);
    await t.pump();
    expect(c.scope.read(isOfflineProvider), isTrue);
    c.paid = true;
    c.noInterface = false;
    c.scope.invalidate(noNetworkInterfaceProvider);
    await c.connect(t, 1);
    await c.page(t, 2);
    await c.page(t, 2);
    expect(c.transport.diagnostics.applied, 1);
    expect(c.transport.diagnostics.acknowledged, 2);
    await t.pump(const Duration(milliseconds: 350));
    c.checkSettled(t);
    c.release.complete();
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 7));
    c.checkSettled(t);
    for (final path in _views) {
      expect(c.count(path), 3, reason: path);
    }
    expect(c.count(_history), 1);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'QR. Второй обрыв после ACK, курсор актуален, открытые экраны сами перечитывают долг',
    (t) async {
      final c = _Client();
      await c.start(t);
      c.transport.detach();
      c.reach.publish(ServerReachability.unreachable);
      await t.pump();
      c.paid = true;
      c.hold = true;
      c.reach.publish(ServerReachability.reachable);
      await c.connect(t, 0);
      await c.page(t, 1);
      expect(c.held, containsAll(_views));
      c.transport.detach();
      c.reach.publish(ServerReachability.unreachable);
      c.hold = false;
      c.fail = true;
      c.release.complete();
      await t.pump(Duration.zero);
      c.reach.publish(ServerReachability.reconnecting);
      await t.pump(const Duration(seconds: 1));
      expect(c.count(_details), 2);
      c.reach.publish(ServerReachability.reachable);
      await c.connect(t, 1);
      c.socket.reconnect.add(null);
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      c.checkSettled(t);
      for (final path in _views) {
        expect(c.count(path), 3, reason: path);
      }
      expect(c.count(_history), 1);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'QR. Сокет без пропущенных страниц, повторный вход после отзыва прав не читает данные',
    (t) async {
      final c = _Client();
      await c.start(t);
      c.paid = true;
      c.socket.reconnect.add(null);
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      c.checkSettled(t);
      c.socket.reconnect.add(null);
      await t.pump();
      c.rights.change({});
      await t.pump(const Duration(seconds: 1));
      for (final path in _views) {
        expect(c.count(path), 2, reason: path);
      }
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'QR. После отзыва account.read ни реконнект, ни поздняя страница не открывают долг',
    (t) async {
      final c = _Client();
      await c.start(t);
      c.transport.detach();
      c.reach.publish(ServerReachability.unreachable);
      await t.pump();
      c.rights.change({});
      await t.pump();
      c.paid = true;
      c.reach.publish(ServerReachability.reachable);
      await c.connect(t, 0);
      c.socket.reconnect.add(null);
      await c.page(t, 1);
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      for (final path in _views) {
        expect(c.count(path), 1, reason: path);
      }
      expect(find.textContaining('375,19', findRichText: true), findsNothing);
      expect(
        find.textContaining('Без задолженности', findRichText: true),
        findsNothing,
      );
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'QR. Начало при недоступном сервере, возврат без события WS и без смены интерфейса',
    (t) async {
      final c = _Client()..fixedNetwork = true;
      c.reach.initial = ServerReachability.unreachable;
      await c.start(t);
      c.paid = true;
      c.reach.publish(ServerReachability.reconnecting);
      await t.pump(const Duration(seconds: 1));
      expect(c.count(_pd), 1);
      c.reach.publish(ServerReachability.reachable);
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      c.checkSettled(t);
      for (final path in _views) {
        expect(c.count(path), 2, reason: path);
      }
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'QR. При смене организации ответ старого сеанса не меняет ни один экран',
    (t) async {
      final c = _Client();
      await c.start(t);
      c.paid = true;
      c.hold = true;
      c.socket.reconnect.add(null);
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
      await t.pump(Duration.zero);
      expect(c.held, containsAll(_views));
      addTearDown(TenantService.clear);
      await TenantService.setOrganization(9);
      await t.pump();
      c.release.complete();
      c.socket.reconnect.add(null);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(find.textContaining('375,19', findRichText: true), findsNothing);
      expect(find.textContaining('422,40', findRichText: true), findsNothing);
      expect(
        find.textContaining('Без задолженности', findRichText: true),
        findsNothing,
      );
      for (final path in _views) {
        expect(c.count(path), 2, reason: path);
      }
      expect(c.count(_history), 0);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
