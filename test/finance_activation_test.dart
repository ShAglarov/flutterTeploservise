import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/receipts/payment_sources.dart';
import 'package:teploservice_flutter/finance/receipts/screens.dart';
import 'package:teploservice_flutter/models/cashier_detail_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/cashier_detail/cashier_operation_panel.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';

class _Terminal extends FinanceApi {
  _Terminal(super.dio);

  bool enabled = true;
  bool started = false;
  bool offline = false;
  int reads = 0;
  late ProviderContainer container;

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path != '/receipts/sources' && path != '/receipts/shifts') {
      throw StateError('Неожиданный запрос $path');
    }
    reads++;
    return <String, dynamic>{
      'enabled': enabled,
      'cashier_started': started,
      'shifts': [],
      'banks': [],
      'accounts': [
        {'id': 42, 'name': 'Касса участка', 'opening_date': '2020-01-01'},
      ],
    };
  }

  Future<void> connect(WidgetTester tester, bool online) async {
    offline = !online;
    container.invalidate(isOfflineProvider);
    await tester.pump();
    expect(container.read(isOfflineProvider), offline);
    await tester.pumpAndSettle();
  }
}

Future<_Terminal> _show(
  WidgetTester tester, {
  bool shifts = false,
  bool cashier = true,
  bool paused = false,
}) async {
  final dio = Dio();
  addTearDown(dio.close);
  final api = _Terminal(dio)..enabled = !paused;
  addTearDown(api.close);
  final panel = CashierOperationPanel(
    details: CashierDocumentDetails.fromJson({
      'id': 1,
      'account_id': 2,
      'services': [
        {'key': 'heating', 'label': 'Отопление', 'debt_end': 650},
      ],
      'totals': {'debt_end': 650},
    }),
    canCreate: true,
    canUpdate: false,
    onOperationSuccess: () {},
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        financeApiProvider.overrideWithValue(api),
        isOfflineProvider.overrideWith((_) => api.offline),
        canEditOfflineProvider.overrideWithValue(true),
        outboxActorScopeProvider.overrideWithValue(
          const OutboxActorScope(organizationId: 7, userId: 4),
        ),
        outboxActiveItemsProvider.overrideWith((_) => Stream.value([])),
        permissionStateProvider.overrideWithBuild(
          (_, _) => PermissionSnapshot(
            isLoaded: true,
            permissions: {
              'account.read': true,
              'account.create': true,
              'finance.cashier': cashier,
            },
          ),
        ),
      ],
      child: MaterialApp(
        home: shifts
            ? const CashShiftsScreen()
            : Scaffold(body: SingleChildScrollView(child: panel)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  api.container = ProviderScope.containerOf(
    tester.element(find.byType(MaterialApp)),
    listen: false,
  );
  return api;
}

bool _accepts(WidgetTester tester) =>
    tester
        .widget<FilledButton>(find.byKey(const Key('cashier_sheet_submit_btn')))
        .onPressed !=
    null;

void main() {
  testWidgets('Касса без финансовых прав работает без обращения к модулю', (
    tester,
  ) async {
    final api = await _show(tester, cashier: false);
    expect(api.reads, 0);
    expect(_accepts(tester), isTrue);
    expect(find.byType(PaymentSourcePicker), findsNothing);
  });

  testWidgets('До первого приёма показываем последствия запуска для всей УК', (
    tester,
  ) async {
    final api = await _show(tester);
    expect(find.textContaining(cashierStartNotice), findsOneWidget);
    api.started = true;
    api.container.invalidate(paymentSourcesProvider);
    await tester.pumpAndSettle();
    expect(find.textContaining(cashierStartNotice), findsNothing);
    expect(_accepts(tester), isTrue);
  });

  testWidgets('Пауза сохраняется при обрыве связи до подтверждения сервера', (
    tester,
  ) async {
    final api = await _show(tester, paused: true);
    expect(find.text(cashierPauseNotice), findsOneWidget);
    expect(_accepts(tester), isFalse);
    await api.connect(tester, false);
    expect(_accepts(tester), isFalse);
    expect(find.text(cashierPauseNotice), findsOneWidget);
    expect(find.text('Проверить возобновление'), findsNothing);
    expect(api.reads, 1);
    api.enabled = true;
    await api.connect(tester, true);
    expect(api.reads, 2);
    expect(_accepts(tester), isTrue);
    expect(find.text(cashierPauseNotice), findsNothing);
  });

  testWidgets(
    'Пауза блокирует первую смену, после обновления требуется подтверждение',
    (tester) async {
      final api = await _show(tester, shifts: true, paused: true);
      expect(find.text(cashierPauseNotice), findsOneWidget);
      expect(find.text('Открыть смену'), findsNothing);
      api.enabled = true;
      await tester.tap(find.byTooltip('Обновить'));
      await tester.pumpAndSettle();
      expect(find.textContaining(cashierStartNotice), findsOneWidget);
      await tester.tap(find.text('Касса участка'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Открыть смену'));
      await tester.tap(find.text('Открыть смену'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining(cashierStartNotice),
        ),
        findsOneWidget,
      );
    },
  );
}
