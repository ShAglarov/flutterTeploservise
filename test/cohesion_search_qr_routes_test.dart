import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/finance/bank/screens.dart';
import 'package:teploservice_flutter/finance/finance_api.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/finance/journal/screens.dart';
import 'package:teploservice_flutter/finance/receipts/screens.dart';
import 'package:teploservice_flutter/models/ai_report.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/activity_providers.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/cashier_detail/cashier_detail_screen.dart';
import 'package:teploservice_flutter/screens/incident_detail_screen.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/screens/qr_payments/review_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/gis_executor_service.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/widgets/pulse_search/workspace.dart';

const _day = '2026-03-01';
const _title = 'Обращение ГИС об оплате';
const _item = {
  'title': _title,
  'ref': {'kind': 'incidents', 'id': 42},
  'fields': {'Тема': 'Учебное обращение'},
};
const _transfer = {
  'reference': 'INV-AB12345XYZ',
  'amount_kopecks': 300000,
  'booked_on': _day,
};
const _links = {
  ..._transfer,
  'bank_id': 'bank-1',
  'entry_id': 17,
  'statement_id': 58,
};
const _bank = {
  'id': 7,
  'name': 'Банк',
  'active': true,
  'opening_date': '2026-01-01',
  'balance_cents': 500000,
  'available_cents': 350000,
};

Object _response(String path) => switch (path) {
  '/ai-reports/search/catalog' => {
    'sources': [
      {'id': 'incidents', 'title': 'Инциденты'},
    ],
    'permissions': [PermissionKey.pulseSearchRead],
  },
  '/ai-reports/search/preview' => {
    'version': 2,
    'intent': 'lookup',
    'status': 'ok',
    'answer': 'Найдено одно обращение',
    'total': 1,
    'groups': [
      {
        'entity': 'incidents',
        'title': 'Инциденты',
        'total': 1,
        'items': [_item],
      },
    ],
    'warnings': [],
  },
  '/ai-reports/search/records/incidents/42' => _item,
  '/incidents/42/gis-pretrial/preview' => {
    'eligible': true,
    'account_summary': {'id': 10, 'account_number': '0010', 'fio': 'Тест'},
    'debt_amount': 3200,
    'notice_date': _day,
    'default_deadline': '2026-04-01',
    'period_date': _day,
  },
  '/payment-documents/periods' => [_day],
  '/payment-documents/' => {'items': [], 'total': 0},
  '/payment-documents/statistics' => <String, dynamic>{},
  '/qr-payments/reviews' => {
    'items': [
      {
        ..._transfer,
        'id': 22,
        'can_resolve': true,
        'reason': 'Суммы различаются',
        'purpose': 'Оплата',
      },
    ],
    'total': 1,
  },
  '/qr-payments/reviews/22/options' => {
    ..._links,
    'review_id': 22,
    'personal_account': '0010',
    'invoice_kopecks': 320000,
    'debt_kopecks': 320000,
    'payment_document_id': 9,
    'revision': 'a' * 64,
    'actions': ['partial', 'clarify'],
    'directions': ['uk'],
  },
  '/qr-payments/reviews/decisions' => {
    'items': [
      {
        ..._links,
        'action': 'partial',
        'reason': 'Сверено с выпиской',
        'decided_at': '2026-03-01T10:00:00Z',
        'actor_id': 1,
        'payment_id': 31,
      },
    ],
    'has_more': false,
  },
  '/finance/bank' => {
    'today': _day,
    'accounts': [_bank],
  },
  '/finance/bank/58' => {
    'id': 58,
    'account_id': 7,
    'account': _bank,
    'source': 'statement',
    'status': 'conflict',
    'occurred_on': _day,
    'amount_cents': 300000,
    'remaining_cents': 300000,
    'revision': 'statement-r1',
    'details': {'reference': '00058', 'purpose': 'Оплата'},
  },
  '/finance/journal/entries/17' => {
    'id': 17,
    'kind': 'income',
    'account_id': 7,
    'account_name': 'Банк',
    'delta_cents': 300000,
    'category': 'Оплата услуг',
    'source': 'bank',
    'status': 'posted',
    'direction': 'uk',
    'occurred_on': _day,
    'balance_before_cents': 200000,
    'balance_after_cents': 500000,
    'organization_name': 'Учебная УК',
    'created_at': '2026-03-01T04:30:25Z',
  },
  '/payment-documents/9/details' => {
    'id': 9,
    'account_id': 10,
    'account_number': '0010',
    'period_date': _day,
  },
  '/finance/receipts/payments/31' => {
    'id': 31,
    'amount_cents': 300000,
    'advance_cents': 0,
    'payment_date': _day,
    'payment_document_id': 9,
    'entry_id': 17,
    'channel': 'bank_qr',
    'method': 'bank',
    'status': 'bank',
    'account_number': '0010',
    'candidate_id': 58,
    'candidate_status': 'matched',
    'services': [
      {'label': 'Отопление', 'amount_cents': 300000},
    ],
  },
  _ => [],
};

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> _back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
}

void main() {
  for (final search in [false, true]) {
    final path = search ? 'Поиск → обращение ГИС → документы' : 'Корневой стек';
    testWidgets('$path → сверка QR → четыре финансовые карточки', (t) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1024, 1700);
      addTearDown(t.view.reset);
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(database.close);
      final requests = <RequestOptions>[];
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (r, h) {
              requests.add(r);
              h.resolve(
                Response(
                  requestOptions: r,
                  statusCode: 200,
                  data: _response(r.path),
                ),
              );
            },
          ),
        );
      addTearDown(dio.close);
      final api = FinanceApi(dio);
      addTearDown(api.close);
      final incident = IncidentResponse(
        id: 42,
        title: _title,
        status: IncidentStatus.open,
        updatedAt: '2026-03-01T04:30:25Z',
        accountId: 10,
        gisAppealGuid: '15122026-1512-4512-8512-000000000001',
        gisAppealNumber: 'ГИС-0042',
        gisAppealStatus: 'В работе',
        gisText: 'Учебное обращение',
        gisApplicantLastName: 'Тест',
      );
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(database),
            dioProvider.overrideWithValue(dio),
            financeApiProvider.overrideWithValue(api),
            tenantSessionProvider.overrideWithValue(1),
            currentOrganizationProvider.overrideWithBuild((_, _) => 1),
            currentOrganizationFunctionProvider.overrideWithBuild(
              (_, _) => OrganizationFunction.uk,
            ),
            permissionStateProvider.overrideWithBuild(
              (_, _) => const PermissionSnapshot(
                isLoaded: true,
                permissions: {
                  PermissionKey.accountCreate: true,
                  PermissionKey.accountRead: true,
                  PermissionKey.financeRead: true,
                  PermissionKey.financeReconcile: true,
                  PermissionKey.incidentRead: true,
                  PermissionKey.pulseSearchRead: true,
                },
              ),
            ),
            currentUserIdProvider.overrideWithValue(7),
            currentUserProvider.overrideWithValue(const AsyncLoading()),
            usersMapProvider.overrideWithValue(const AsyncData({})),
            gisExecutorsProvider.overrideWith((_) async => <GisExecutor>[]),
            singleIncidentProvider(
              42,
            ).overrideWith((_) => Stream.value(incident)),
            incidentActivityFeedProvider(
              42,
            ).overrideWithBuild((_, _) async => []),
            isOfflineProvider.overrideWithValue(false),
            serverReachabilityProvider.overrideWithBuild(
              (_, _) => ServerReachability.reachable,
            ),
            outboxSummaryProvider.overrideWith(
              (_) => Stream.value(const OutboxSummary()),
            ),
            outboxActiveItemsProvider.overrideWith(
              (_) => Stream.value(const []),
            ),
            outboxSyncActivityProvider.overrideWith(
              (_) => const Stream.empty(),
            ),
          ],
          child: MaterialApp(
            onGenerateRoute: financeRoute,
            home: search
                ? PulseSearchWorkspace(
                    onDenied: () => fail('Отказ поиска'),
                    compose: (_, _, _, open) => TextButton(
                      onPressed: () => open(
                        const AssistantTask(
                          'Найти обращение',
                          AssistantFormat.answer,
                        ),
                        'incidents',
                      ),
                      child: const Text('Найти обращение'),
                    ),
                  )
                : const QrReviewScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      if (search) {
        await _tap(t, find.text('Найти обращение'));
        await _tap(t, find.text(_title));
        await _tap(t, find.text('Открыть полную карточку'));
        expect(
          t
              .widget<IncidentDetailScreen>(find.byType(IncidentDetailScreen))
              .incidentId,
          42,
        );
        expect(
          requests.map((r) => r.path),
          contains('/incidents/42/gis-pretrial/preview'),
        );
        await _tap(t, find.byKey(const ValueKey('gis_pretrial_court_order')));
        if (find
            .byKey(const ValueKey('court_order_exclude_payers'))
            .evaluate()
            .isNotEmpty) {
          await _back(t);
        }
        expect(
          t
              .widget<PaymentDocumentsScreen>(
                find.byType(PaymentDocumentsScreen),
              )
              .accountId,
          10,
        );
        await _tap(t, find.byKey(const Key('payment_docs_qr_review')));
      }
      final review = find.byType(QrReviewScreen);
      expect(review, findsOneWidget);
      final stack = Navigator.of(t.element(review));
      await _tap(t, find.byKey(const Key('qr-transfer-22')));
      Future<void> check(String button, Type type, int id, String path) async {
        final before = requests.length;
        await _tap(t, find.text(button));
        final screen = find.byType(type);
        expect(screen, findsOneWidget);
        expect(Navigator.of(t.element(screen)), same(stack));
        final page = t.widget(screen);
        expect(switch (page) {
          BankScreen() => page.candidateId,
          JournalScreen() => page.entryId,
          CashReceiptScreen() => page.paymentId,
          CashierDetailScreen() => page.docId,
          _ => null,
        }, id);
        expect(requests.skip(before).map((r) => r.path), contains(path));
        await _back(t);
      }

      await check('Выписка', BankScreen, 58, '/finance/bank/58');
      await check(
        'Движение № 17',
        JournalScreen,
        17,
        '/finance/journal/entries/17',
      );
      await check(
        'Документ № 9',
        CashierDetailScreen,
        9,
        '/payment-documents/9/details',
      );
      await _back(t);
      await _tap(t, find.text('Принятые решения'));
      await check(
        'Оплата № 31',
        CashReceiptScreen,
        31,
        '/finance/receipts/payments/31',
      );
      if (search) {
        for (final page in [
          QrReviewScreen,
          PaymentDocumentsScreen,
          IncidentDetailScreen,
        ]) {
          expect(find.byType(page), findsOneWidget);
          await _back(t);
        }
        expect(find.text('Открыть полную карточку'), findsOneWidget);
        await _back(t);
        expect(find.text('Найдено одно обращение'), findsOneWidget);
        expect(find.text(_title), findsOneWidget);
        expect(
          requests.where((r) => r.path == '/ai-reports/search/preview'),
          hasLength(1),
        );
      }
    });
  }
}
