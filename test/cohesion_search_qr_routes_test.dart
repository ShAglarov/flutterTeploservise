import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/finance/bank/screens.dart';
import 'package:teploservice_flutter/finance/finance_home.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/finance/journal/screens.dart';
import 'package:teploservice_flutter/finance/receipts/screens.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/screens/ai_analytics_screen.dart';
import 'package:teploservice_flutter/screens/cashier_detail/cashier_detail_screen.dart';
import 'package:teploservice_flutter/screens/incident_detail_screen.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/screens/qr_payments/review_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/offline_auth_vault_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_cache_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/constants.dart';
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
  '/ai-reports/catalog' => {
    'today': _day,
    'organization_function': 'uk',
    'search_v2': true,
    'record_search': false,
    'reports': [],
  },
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
  '/incidents/42/attachments' ||
  '/gis/executors' ||
  '/users/' ||
  '/action-logs/' ||
  '/payment-documents/locations' ||
  '/org-requisites/' ||
  '/import/xls-details/10' => [],
  _ => throw StateError('Неожиданный запрос $path'),
};

const _reviews = '/qr-payments/reviews';
const _decisions = '$_reviews/decisions';
const _options = '$_reviews/22/options';
const _resolve = '$_reviews/22/resolve';
const _changes = '/finance/changes';
const _entry = '/finance/journal/entries/17';
const _permissions = '/permissions/me';
const _reason = 'Назначение и получатель сверены с выпиской';
const _field = Key('qr-decision-reason');
const _row = Key('qr-transfer-22');
const _submit = 'Подтвердить · Частичный зачёт';
const _url = 'https://qr.example.invalid/api/v1';

enum _Start { search, documents, direct }

/// Отвечает на HTTP, включая отдельный запрос обновления токена.
/// Событие приходит ответом на уже начатый длинный опрос.
class _Server implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final waits = <Completer<String>>[];
  final offsets = <int>[];
  int polling = 0;
  int peak = 0;
  bool unauthorized = false;
  bool edited = false;
  bool qrOnly = false;
  bool disconnected = false;
  int org = 1;
  int user = 7;
  String historyNote = 'Сверено с выпиской';
  Completer<void>? delayedHistory;

  Iterable<RequestOptions> calls(String path) =>
      requests.where((r) => r.path == path);
  int count(String path) => calls(path).length;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions r,
    Stream<List<int>>? data,
    Future<void>? cancelFuture,
  ) async {
    requests.add(r);
    final path = r.path;
    ResponseBody json(Object data, {int status = 200}) =>
        ResponseBody.fromString(
          jsonEncode(data),
          status,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
    switch (path) {
      case _permissions:
        return json({
          'version': 4,
          'permissions': {
            PermissionKey.accountCreate: true,
            PermissionKey.heatingNetworkRead: false,
            if (qrOnly) PermissionKey.qrPaymentsReconcile: true,
            if (!qrOnly) ...{
              PermissionKey.accountRead: true,
              PermissionKey.financeRead: true,
              PermissionKey.financeReconcile: true,
              PermissionKey.financePost: true,
              PermissionKey.incidentRead: true,
              PermissionKey.pulseSearchRead: true,
            },
          },
        });
      case '/users/me':
        return json({
          'id': user,
          'username': 'demo',
          'email': 'demo@example.invalid',
          'last_name': 'Тест',
          'first_name': 'Сотрудник',
          'role': 'operator',
          'is_active': true,
          'organization_id': org,
          'created_at': '2026-03-01T04:30:25Z',
        });
      case '/incidents/42':
        return json({
          'id': 42,
          'title': _title,
          'status': 'open',
          'updated_at': '2026-03-01T04:30:25Z',
          'account_id': 10,
          'gis_appeal_guid': '15122026-1512-4512-8512-000000000001',
          'gis_appeal_number': 'ГИС-0042',
          'gis_appeal_status': 'В работе',
          'gis_text': 'Учебное обращение',
          'gis_applicant_last_name': 'Тест',
        });
      case _changes:
        polling++;
        if (peak < polling) peak = polling;
        final wait = Completer<String>();
        waits.add(wait);
        try {
          final revision = await Future.any([
            wait.future,
            if (cancelFuture != null) cancelFuture.then((_) => 'cancelled'),
          ]);
          return json({
            'revision': revision,
            'changed': r.queryParameters.containsKey('since'),
          });
        } finally {
          polling--;
        }
      case _options:
        return json({
          ..._response(path) as Map,
          if (edited) 'revision': 'b' * 64,
        });
      case _decisions:
        final offset = r.queryParameters['offset'] as int;
        offsets.add(offset);
        final note = historyNote;
        await delayedHistory?.future;
        return json({
          'items': [
            {
              ..._links,
              'action': 'partial',
              'reason': note,
              'decided_at': '2026-03-01T10:00:00Z',
              'actor_id': 1,
              'reviewer_name': 'Сотрудник 1',
              'payment_id': 31,
            },
          ],
          'has_more': offset == 0,
        });
      case _resolve:
        if (unauthorized) return json({'detail': 'Сеанс истёк'}, status: 401);
        return json({
          ..._links,
          'review_id': 22,
          'action': 'partial',
          'reason': _reason,
          'payment_id': 31,
        });
      case AppConstants.refresh:
        if (disconnected) {
          throw DioException(
            requestOptions: r,
            type: DioExceptionType.connectionError,
          );
        }
        return json({'access_token': 'renewed', 'refresh_token': 'rotated'});
      default:
        return json(_response(path));
    }
  }
}

class _Flow {
  final _Server server = _Server();
  late final ProviderContainer ref;
  late final Directory folder;
  final _openDatabases = <AppDatabase>{};

  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await _settle(t);
    ref.dispose();
    await _waitFor(t, () => _openDatabases.isEmpty);
    // Обе последовательные очереди хранилища статические. Следующий тест
    // не должен зависеть от таймеров завершённого fakeAsync.
    var ready = false;
    await t.runAsync(() async {
      unawaited(
        FinanceVault(scope: 'f07-drain').keys('').then((_) async {
          await SecureStorageService.synchronized(() async {});
          ready = true;
        }),
      );
    });
    await _waitFor(t, () => ready);
    final polls = server.count(_changes);
    await t.pump(const Duration(seconds: 2));
    expect(server.polling, 0);
    expect(server.count(_changes), polls);
  }

  Future<void> signal(WidgetTester t, String revision) async {
    final prior = server.count(_changes);
    final rights = server.count(_permissions);
    expect(server.polling, 1);
    expect(server.peak, 1);
    server.waits.last.complete(revision);
    await _settle(t);
    await t.pump(const Duration(seconds: 1));
    await _settle(t);
    expect(server.count(_changes), prior + 1);
    expect(server.count(_permissions), rights + (prior == 1 ? 0 : 1));
    expect(server.calls(_changes).last.queryParameters['since'], revision);
    expect(server.calls(_changes).last.queryParameters['wait'], 20);
    expect(server.polling, 1);
    expect(server.peak, 1);
  }

  Future<void> selectPartial(WidgetTester t, {bool retained = false}) async {
    await _tap(t, find.text('Частичный зачёт'));
    await _tap(t, find.text('Управление домами'));
    if (!retained) {
      await t.enterText(find.byKey(_field), _reason);
      await _settle(t);
    }
    await _tap(t, find.byType(CheckboxListTile));
    expect(find.text(_submit), findsOneWidget);
  }

  Future<void> history(WidgetTester t) async {
    await _tap(t, find.text('Принятые решения'));
    await _tap(t, find.text('Дальше'));
    expect(server.offsets, [0, 50]);
    expect(find.text(server.historyNote), findsOneWidget);
    await _tap(t, find.text('Движение № 17'));
    expect(find.text('Операция № 17'), findsOneWidget);
  }

  Future<void> start(WidgetTester t, _Start start) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1024, 1700);
    addTearDown(t.view.reset);
    folder = Directory.systemTemp.createTempSync('pulse-f07-');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    const connection = MethodChannel('dev.fluttercommunity.plus/connectivity');
    const events = MethodChannel(
      'dev.fluttercommunity.plus/connectivity_status',
    );
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(connection, (_) async => ['wifi']);
    messenger.setMockMethodCallHandler(events, (_) async => null);
    messenger.setMockMethodCallHandler(channel, (_) async => folder.path);
    final original = AppConstants.baseUrl;
    AppConstants.baseUrl = _url;
    final manager = ServerManagerNotifier(
      read: SecureStorageService.readRaw,
      write: SecureStorageService.writeRaw,
      onServerSwitch: () async {},
    );
    final refresh = Dio(BaseOptions(baseUrl: _url))..httpClientAdapter = server;
    ref = ProviderContainer(
      overrides: [
        databaseProvider.overrideWith((ref) {
          ref.watch(offlineIdentityProvider);
          final database = AppDatabase.forTesting(NativeDatabase.memory());
          _openDatabases.add(database);
          ref.onDispose(() async {
            await database.close();
            _openDatabases.remove(database);
          });
          return database;
        }),
        serverManagerProvider.overrideWithValue(manager),
        serverReachabilityProvider.overrideWith(
          () => ServerReachabilityNotifier(() async => true),
        ),
        tokenRefreshCoordinatorProvider.overrideWith((ref) {
          final vault = ref.watch(offlineAuthVaultProvider);
          final auth = TokenRefreshCoordinator(
            ref.watch(secureStorageServiceProvider),
            refreshDio: refresh,
            onTokensRefreshed: (access, token) =>
                vault.updateTokens(accessToken: access, refreshToken: token),
          );
          ref.onDispose(auth.invalidateSession);
          return auth;
        }),
      ],
    );
    addTearDown(() async {
      refresh.close();
      manager.dispose();
      await UserCacheService.clear();
      await TenantService.clear();
      AppConstants.baseUrl = original;
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(connection, null);
      messenger.setMockMethodCallHandler(events, null);
      folder.deleteSync(recursive: true);
    });
    Future<void> startSession() async {
      await manager.addServer('Учебный', _url);
      await TenantService.setOrganization(
        1,
        organizationFunction: OrganizationFunction.uk,
      );
      await ref.read(offlineIdentityProvider.notifier).activate(7);
      final storage = ref.read(secureStorageServiceProvider);
      await storage.saveAccessToken('original');
      await storage.saveRefreshToken('refresh');
    }

    await t.runAsync(() => startSession().timeout(const Duration(seconds: 10)));
    ref.read(dioProvider).httpClientAdapter = server;
    var ready = false;
    final initial = () async {
      final verified = await ref
          .read(permissionStateProvider.notifier)
          .verifyFromServer();
      final user = await ref.read(currentUserProvider.future);
      ready = true;
      return (verified, user.id);
    }();
    await _waitFor(t, () => ready);
    expect(await initial, (true, 7));
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: ref,
        child: MaterialApp(
          onGenerateRoute: financeRoute,
          home: switch (start) {
            _Start.search => const AiAnalyticsScreen(),
            _Start.documents => const PaymentDocumentsScreen(accountId: 10),
            _Start.direct => const QrReviewScreen(),
          },
        ),
      ),
    );
    await _settle(t);
    if (start == _Start.search) {
      await _tap(t, find.text('Pulse AI'));
      expect(find.byType(PulseSearchWorkspace), findsOneWidget);
      await t.enterText(
        find.byKey(const Key('pulse_question')),
        'Найти обращение',
      );
      await _settle(t);
      await _tap(t, find.text('Найти в базе'));
      expect(
        server.calls('/ai-reports/search/preview').single.data['question'],
        'Найти обращение',
      );
      await _tap(t, find.text(_title));
      await _tap(t, find.text('Открыть полную карточку'));
      expect(
        t
            .widget<IncidentDetailScreen>(find.byType(IncidentDetailScreen))
            .incidentId,
        42,
      );
      expect(server.count('/incidents/42'), 1);
      final db = ref.read(databaseProvider);
      final saved = await db.select(db.incidents).getSingle();
      expect(saved.backendId, 42);
      expect(saved.accountId, 10);
      expect(server.count('/incidents/42/gis-pretrial/preview'), 1);
      await _tap(t, find.byKey(const ValueKey('gis_pretrial_court_order')));
      if (find
          .byKey(const ValueKey('court_order_exclude_payers'))
          .evaluate()
          .isNotEmpty) {
        await _back(t);
      }
    }
    if (start != _Start.direct) {
      expect(
        t
            .widget<PaymentDocumentsScreen>(find.byType(PaymentDocumentsScreen))
            .accountId,
        10,
      );
      expect(
        server.requests.where((r) => r.path.startsWith('/finance/')),
        isEmpty,
      );
      await _tap(t, find.byKey(const Key('payment_docs_qr_review')));
    }
    expect(find.byType(QrReviewScreen), findsOneWidget);
    expect(server.count(_reviews), 1);
    expect(server.count(_changes), server.qrOnly ? 0 : 1);
  }
}

Future<void> _waitFor(WidgetTester t, bool Function() ready) async {
  for (var i = 0; i < 300 && !ready(); i++) {
    await t.pump(const Duration(milliseconds: 25));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(ready(), isTrue);
}

/// Настоящее файловое хранилище финансов выполняет часть работы вне fakeAsync.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 300; i++) {
    await t.pump(const Duration(milliseconds: 50));
    if (i == 1 || i > 8) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 6)),
      );
    }
    if (!t.binding.hasScheduledFrame && i >= 3) return;
  }
  fail('Экран не завершил загрузку');
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await _settle(t);
  await t.tap(target);
  await _settle(t);
}

Future<void> _back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await _settle(t);
}

void main() {
  for (final start in _Start.values) {
    final path = switch (start) {
      _Start.direct => 'Корневой стек',
      _Start.search => 'Поиск → обращение ГИС → документы',
      _Start.documents => 'Корневые ПД',
    };
    testWidgets('F07 · $path → сверка QR → четыре финансовые карточки', (
      t,
    ) async {
      final app = _Flow();
      final bank = app.server;
      try {
        await app.start(t, start);
        final review = find.byType(QrReviewScreen);
        final stack = Navigator.of(t.element(review));
        expect(
          Navigator.of(t.element(review), rootNavigator: true) == stack,
          start != _Start.search,
        );
        expect(bank.calls(_changes).single.queryParameters['wait'], 0);
        expect(
          bank.calls(_changes).single.queryParameters.containsKey('since'),
          isFalse,
        );
        await _tap(t, find.byKey(_row));
        expect(bank.count(_options), 1);
        await app.selectPartial(t);
        await app.signal(t, 'initial');
        expect(bank.count(_options), 1);

        // Другая версия должна аннулировать согласие, сохранив основание.
        bank.edited = true;
        await app.signal(t, 'edited');
        expect(bank.count(_options), 2);
        expect(bank.count(_reviews), 1);
        expect(
          t.widget<TextField>(find.byKey(_field)).controller!.text,
          _reason,
        );
        expect(
          t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          isFalse,
        );
        expect(find.text('Направление зачёта'), findsNothing);
        expect(find.text(_submit), findsNothing);

        Future<void> check(
          String button,
          Type type,
          int id,
          String path,
        ) async {
          final before = bank.count(path);
          final options = bank.count(_options);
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
          expect(bank.count(path), before + 1, reason: path);
          await _back(t);
          expect(
            bank.count(_options),
            options + (type == CashReceiptScreen ? 0 : 1),
          );
        }

        await check('Выписка', BankScreen, 58, '/finance/bank/58');
        await check('Движение № 17', JournalScreen, 17, _entry);
        await check(
          'Документ № 9',
          CashierDetailScreen,
          9,
          '/payment-documents/9/details',
        );
        expect(bank.count(_reviews), 1);
        expect(bank.count(_options), 5);
        await app.selectPartial(t, retained: true);
        await _tap(t, find.text(_submit));
        final written = bank.calls(_resolve).single;
        expect(written.method, 'POST');
        expect(written.data, {
          'action': 'partial',
          'direction': 'uk',
          'reason': _reason,
          'revision': 'b' * 64,
        });
        expect(find.textContaining('Решение сохранено'), findsOneWidget);
        await check(
          'Оплата № 31',
          CashReceiptScreen,
          31,
          '/finance/receipts/payments/31',
        );
        await _tap(t, find.text('К списку переводов'));
        expect(bank.count(_reviews), 2);

        // Из истории доступны те же платёж и движение. События приходят
        // только по длинному опросу, без ручного вызова FinanceSync.changed.
        await _tap(t, find.text('Принятые решения'));
        await _tap(t, find.text('Дальше'));
        expect(bank.offsets, [0, 50]);
        await check(
          'Оплата № 31',
          CashReceiptScreen,
          31,
          '/finance/receipts/payments/31',
        );
        expect(bank.offsets, [0, 50]);
        await _tap(t, find.text('Движение № 17'));
        expect(find.text('Операция № 17'), findsOneWidget);
        expect(bank.count(_entry), 2);
        final oldNote = bank.historyNote;
        bank.historyNote = 'Уточнено другим сотрудником';
        await app.signal(t, 'revision-3');
        await app.signal(t, 'revision-4');
        expect(bank.offsets, [0, 50]);
        expect(bank.count(_entry), 4);
        await _back(t);
        expect(bank.offsets, [0, 50, 50]);
        expect(find.text(oldNote), findsNothing);
        expect(find.text(bank.historyNote), findsOneWidget);
        expect(
          bank.calls(_decisions).every((r) => r.queryParameters['limit'] == 50),
          isTrue,
        );
        expect(bank.count(_reviews), 2);
        expect(bank.count(_resolve), 1);
        expect(bank.count(_changes), 5);
        expect(bank.peak, 1);
        expect(
          bank.requests.where(
            (r) => r.path.startsWith('/finance/') && r.method != 'GET',
          ),
          isEmpty,
        );
        expect(
          app.folder.listSync(recursive: true).whereType<File>(),
          isNotEmpty,
        );

        if (start != _Start.direct) {
          expect(find.byType(QrReviewScreen), findsOneWidget);
          final documents = bank.count('/payment-documents/');
          await _back(t);
          expect(find.byType(PaymentDocumentsScreen), findsOneWidget);
          expect(bank.count('/payment-documents/'), documents + 1);
        }
        if (start == _Start.search) {
          await _back(t);
          expect(find.byType(IncidentDetailScreen), findsOneWidget);
          await _back(t);
          expect(find.text('Открыть полную карточку'), findsOneWidget);
          await _back(t);
          expect(find.text('Найдено одно обращение'), findsOneWidget);
          expect(find.text(_title), findsOneWidget);
          expect(bank.count('/ai-reports/search/preview'), 1);
        }
      } finally {
        await app.finish(t);
      }
    });
  }

  for (final outage in [false, true]) {
    testWidgets(
      'F07 · 401 при зачёте и ${outage ? 'обрыв обновления токена' : 'восстановление сеанса'} без повторной записи',
      (t) async {
        final app = _Flow();
        final bank = app.server
          ..unauthorized = true
          ..disconnected = outage;
        try {
          await app.start(t, outage ? _Start.documents : _Start.search);
          await _tap(t, find.byKey(_row));
          await app.selectPartial(t);
          await _tap(t, find.text(_submit));
          expect(bank.calls(_resolve).single.method, 'POST');
          expect(
            bank.calls(_resolve).single.headers['Authorization'],
            'Bearer original',
          );
          expect(bank.calls(AppConstants.refresh).single.data, {
            'refresh_token': 'refresh',
          });
          expect(
            find.textContaining(
              outage
                  ? 'Нет связи для обновления сеанса'
                  : 'Сеанс обновлён. Операция не повторялась',
            ),
            findsOneWidget,
          );
          expect(find.textContaining('Доступ к платежам закрыт'), findsNothing);
          expect(find.text(_submit), findsNothing);
          expect(find.byTooltip('Обновить сверку'), findsNothing);
          expect(find.text('Оплата № 31'), findsNothing);
          await app.signal(t, 'initial');
          await app.signal(t, 'after-401');
          expect(bank.count(_options), 1);
          expect(bank.count(_reviews), 1);
          expect(find.text(_submit), findsNothing);
          await _tap(t, find.text('Вернуться к сверке'));
          expect(bank.count(_reviews), 2);
          expect(
            bank.calls(_reviews).last.headers['Authorization'],
            outage ? 'Bearer original' : 'Bearer renewed',
          );
          expect(bank.count(_resolve), 1);
          expect(bank.count(AppConstants.refresh), 1);
        } finally {
          await app.finish(t);
        }
      },
    );
  }

  testWidgets(
    'F07 · смена организации при догрузке скрытой истории отклоняет старый ответ',
    (t) async {
      final app = _Flow();
      final bank = app.server;
      try {
        await app.start(t, _Start.direct);
        await app.signal(t, 'initial');
        await app.history(t);
        bank.historyNote = 'Ответ для прежней организации';
        await app.signal(t, 'new-history');
        expect(bank.offsets, [0, 50]);
        final hold = bank.delayedHistory = Completer<void>();
        await t.binding.handlePopRoute();
        await _waitFor(t, () => bank.offsets.length > 2);
        expect(bank.offsets, [0, 50, 50]);
        bank.org = 2;
        bank.user = 8;
        await TenantService.setOrganization(
          2,
          organizationFunction: OrganizationFunction.uk,
        );
        app.ref.read(currentOrganizationProvider.notifier).set(2);
        await app.ref
            .read(offlineIdentityProvider.notifier)
            .activate(bank.user);
        await _settle(t);
        expect(bank.polling, 0);
        hold.complete();
        await _settle(t);
        expect(find.text(bank.historyNote), findsNothing);
        expect(find.text('Сверено с выпиской'), findsNothing);
        expect(find.text('Принятые решения'), findsNothing);
        expect(find.textContaining('Сеанс изменился'), findsOneWidget);
        expect(bank.offsets, [0, 50, 50]);
        expect(bank.count(_resolve), 0);
      } finally {
        await app.finish(t);
      }
    },
  );

  testWidgets(
    'F07 · право сверки QR открывает переводы без финансовых страниц и опроса',
    (t) async {
      final app = _Flow();
      final bank = app.server..qrOnly = true;
      try {
        await app.start(t, _Start.direct);
        expect(find.byKey(_row), findsOneWidget);
        expect(find.text('Принятые решения'), findsNothing);
        await _tap(t, find.byKey(_row));
        expect(find.text('Проверка перевода'), findsOneWidget);
        expect(find.textContaining('Перевод № 22'), findsOneWidget);
        expect(
          find.textContaining('Ручная привязка недоступна'),
          findsOneWidget,
        );
        expect(find.text('Спорный перевод'), findsNothing);
        expect(find.text('Выписка'), findsNothing);
        expect(find.text('Частичный зачёт'), findsNothing);
        expect(find.text('Движение № 17'), findsNothing);
        expect(find.text('Документ № 9'), findsNothing);
        await _back(t);
        expect(bank.count(_reviews), 2);
        final stack = Navigator.of(t.element(find.byType(QrReviewScreen)));
        unawaited(stack.pushNamed<void>('/finance/entry', arguments: 17));
        await _settle(t);
        expect(find.textContaining('Раздел недоступен'), findsOneWidget);
        expect(find.byType(JournalScreen), findsNothing);
        expect(
          bank.requests.where((r) => r.path.startsWith('/finance/')),
          isEmpty,
        );
        expect(
          bank.requests
              .where((r) => r.path.startsWith('/qr-payments/'))
              .map((r) => r.path),
          [_reviews, _reviews],
        );
      } finally {
        await app.finish(t);
      }
    },
  );
}
