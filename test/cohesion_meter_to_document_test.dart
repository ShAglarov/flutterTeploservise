import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pdf;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/api_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/models/user_role.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/theme_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/screens/billing_screen.dart';
import 'package:teploservice_flutter/screens/cashier_detail_screen.dart';
import 'package:teploservice_flutter/screens/charge_preview_screen.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/screens/receipt_generation_screen.dart';
import 'package:teploservice_flutter/screens/settings_screen.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/installer_downloads.dart';
import 'package:teploservice_flutter/services/offline_billing.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/offline_mutation_router.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/print_service.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/server_manager.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/services/write_receipt.dart';
import 'package:teploservice_flutter/utils/money_format.dart';
import 'package:teploservice_flutter/utils/web_print.dart';

import 'offline/fake_adapter.dart';

const _reading = '/meters/101/values';
const _apply = '/tariffs/mass-charge';
const _preview = '$_apply/preview';
const _summary = '$_apply/summary';
const _details = '/payment-documents/77/details';
const _documents = '/payment-documents/';
const _batch = '/receipts/batch-data';
const _house = 'Учебная 10';
const _resident = 'Учебный абонент';
const _account = '0077-1';
const _resource = 'hot_water';

/// Готовые ответы стенда. Сам расчёт выполняет сервер. Квитанция в PDF
/// передаётся по сети как файл, без внешнего принтера или диалога сохранения.
class _Server extends FakeAdapter {
  final today = DateTime.now().toIso8601String().substring(0, 10);
  String get period => '${today.substring(0, 7)}-01';
  String get month => period.substring(0, 7);
  final printed = <List<int>>[];
  late Uint8List invoice;
  bool secondMeter = false;
  bool accepted = false;
  bool charged = false;
  String revision = 'a' * 64;
  bool priorTariff = false;
  double get amount => charged ? 485.5 : 0;

  List<RequestOptions> callsTo(String path, {String? method}) => requests
      .where((r) => r.path == path && (method == null || r.method == method))
      .toList();

  Map<String, dynamic> get reading => {
    'id': 1199,
    'status': 'active',
    'meter_id': 101,
    'meter_resource_id': 1010,
    'account_id': 12,
    'period': period,
    'reading_date': today,
    'resource': _resource,
    'value_t1': '110',
    'delta_t1': '10',
  };

  Map<String, dynamic> get document => {
    'id': 77,
    'account_id': 12,
    'account_number': _account,
    'location_id': 10,
    'address': _house,
    'fio': _resident,
    'period_date': period,
    'total_debt_end': amount,
    'total_charged': amount,
    'total_paid': 0,
    'is_latest_period': true,
    'latest_doc_id': 77,
    'latest_period_date': period,
  };

  Map<String, dynamic> get line => {
    'service': _resource,
    'mode': 'meter',
    'amount': priorTariff ? '450.00' : '485.50',
    'volume': '10',
    'unit': 'м³',
    'rate': priorTariff ? '45.00' : '48.55',
    'formula': priorTariff
        ? '10 м³ × 45,00 = 450,00 ₽'
        : '10 м³ × 48,55 = 485,50 ₽',
    'account_id': 12,
    'account_number': _account,
    'location_id': 10,
    'meters': [
      {
        'meter_id': 101,
        'serial': 'GW-101',
        'prev': ['100'],
        'curr': ['110'],
        'unit_code': '113',
        'coeff': '1',
        'reading_type': 'current',
      },
    ],
  };

  void reply(
    String method,
    String path,
    FakeReply Function(RequestOptions) handler,
  ) => on(method, '/api/v1$path', handler);

  void get(String path, Object data) =>
      reply('GET', path, (_) => FakeReply(200, data));

  void allowCharge() {
    reply('POST', _apply, (_) {
      charged = true;
      return const FakeReply(200, {
        'docs_processed': 1,
        'charges_made': 1,
        'total_exact': '485.50',
      });
    });
  }

  _Server() {
    get('/users/work-location', {});
    get('/locations/', [
      {'id': 10, 'name': _house},
    ]);
    get('/payment-documents/locations', [
      {'id': 10, 'name': _house},
    ]);
    get('/payment-documents/periods', [period]);
    get('/payment-documents/statistics', {});
    get('/import/xls-details/12', []);
    get('/payment-documents/77/operations', {
      'doc_id': 77,
      'total': 0,
      'offset': 0,
      'truncated': false,
      'operations': [],
    });
    reply(
      'GET',
      _documents,
      (_) => FakeReply(200, {
        'items': [document],
        'total': 1,
      }),
    );
    reply(
      'GET',
      _details,
      (_) => FakeReply(200, {
        ...document,
        'services': [
          {
            'key': _resource,
            'label': 'Горячая вода',
            'charged': amount,
            'debt_end': amount,
            if (charged) 'breakdown': line,
          },
        ],
        'totals': {
          'charged': amount,
          'paid': 0,
          'recalc': 0,
          'debt_end': amount,
        },
      }),
    );
    reply('GET', '/meters/by-account/12', (_) {
      final meter = {
        'id': 101,
        'organization_id': 1,
        'meter_kind': 'individual',
        'location_id': 10,
        'serial_number': 'GW-101',
        'brand': 'Учебный',
        'status': 'active',
        'tariff_count': 1,
        'verification_status': 'ok',
        'resources': [
          {
            'id': 1010,
            'resource': _resource,
            'unit_code': '113',
            'effective_unit_code': '113',
            'is_primary': true,
            'base_value_t1': '100',
            'base_reading_date': '2020-01-01',
            if (accepted) 'latest_value': reading,
          },
        ],
        'accounts': [
          {'id': 1, 'account_id': 12, 'account_number': _account},
        ],
      };
      return FakeReply(200, {
        'total': secondMeter ? 2 : 1,
        'account_id': 12,
        'items': [
          meter,
          if (secondMeter)
            {
              ...meter,
              'id': 102,
              'serial_number': 'GW-102',
              'resources': [
                {
                  'id': 1020,
                  'resource': _resource,
                  'unit_code': '113',
                  'is_primary': true,
                  'base_value_t1': '50',
                  'base_reading_date': '2020-01-01',
                },
              ],
            },
        ],
      });
    });
    get(_reading, []);
    reply('POST', _reading, (_) {
      accepted = true;
      return FakeReply(201, reading);
    });
    get('/extra-services/', {'items': []});
    get('/tariffs/billing-periods', []);
    reply(
      'POST',
      _preview,
      (_) => FakeReply(200, {
        'revision': revision,
        'total_exact': line['amount'],
        'prior_total_exact': '0.00',
        'accounts_processed': 1,
        'charges_made': 1,
        'errors': [],
        'lines': [line],
      }),
    );
    allowCharge();
    get('/org-requisites/', [
      {'id': 23, 'org_name': 'Учебная УК'},
    ]);
    get('/receipts/templates', [
      {'key': 'standard', 'label': 'Подробная'},
    ]);
    get('/receipts/stats', {'total_accounts': 1, 'total_debt': 485.5});
    reply(
      'GET',
      _batch,
      (_) => FakeReply(200, {
        'items': [
          {
            ...document,
            'period_label': formatPeriodRu(period),
            'total_debt': amount,
            'services': [
              if (charged)
                {
                  'label': 'Горячая вода',
                  'breakdown': {
                    ...line,
                    'summary': '10 м³',
                    'reading_summary': 'GW-101: 100 → 110 м³',
                  },
                },
            ],
          },
        ],
      }),
    );
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method == 'GET' &&
        {
          '/receipts/by-account/$_account',
          '/receipts/by-location/10',
        }.contains(options.path)) {
      requests.add(options);
      return ResponseBody.fromBytes(
        invoice,
        200,
        headers: {
          Headers.contentTypeHeader: ['application/pdf'],
        },
      );
    }
    return super.fetch(options, requestStream, cancelFuture);
  }
}

class _Flow {
  _Flow(this.t);
  final WidgetTester t;
  final server = _Server();
  late final ProviderContainer scope;
  bool offline = false;

  OfflineOutboxRepository get repo =>
      scope.read(offlineOutboxRepositoryProvider);
  OfflineCacheStore get store => scope.read(offlineCacheStoreProvider);
  Future<List<OfflineOutboxDb>> pending() =>
      repo.getUnsyncedForOrganization(1, userId: 7);

  Future<void> start({bool queue = false}) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1280, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final dio = fakeDio(server)..transformer = SyncTransformer();
    addTearDown(dio.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          offlineIdentityProvider.overrideWithBuild(
            (_, _) =>
                (org: 1, user: 7, folder: 'training', suffix: '_training'),
          ),
          currentOrganizationProvider.overrideWithBuild((_, _) => 1),
          currentUserProvider.overrideWith(
            (_) async => APIUserResponse(
              id: 7,
              username: 'operator',
              email: 'operator@example.invalid',
              lastName: 'Оператор',
              firstName: 'Тест',
              role: UserRole.admin,
              isActive: true,
              createdAt: '2026-01-01T00:00:00Z',
            ),
          ),
          isOfflineProvider.overrideWith((_) => offline),
          canReadOfflineProvider.overrideWithValue(true),
          canEditOfflineProvider.overrideWithValue(queue),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(
              isLoaded: true,
              permissions: {
                PermissionKey.accountRead: true,
                PermissionKey.accountCreate: true,
                PermissionKey.meterRead: true,
                PermissionKey.meterReadings: true,
              },
            ),
          ),
          serverReachabilityProvider.overrideWith(
            () => ServerReachabilityNotifier(() async => true),
          ),
          queueAuthorizationProvider.overrideWith(
            (ref) => QueueAuthorization(
              gate: ref.watch(backgroundProcessGateProvider),
              isCurrent: () => !offline,
              verified: () => true,
              refresh: () async => true,
            ),
          ),
          dioProvider.overrideWith((ref) {
            dio.interceptors.addAll([
              OfflineMutationInterceptor.fromRef(ref),
              WriteReceiptInterceptor.fromRef(ref),
              OfflineCacheInterceptor(
                () => ref.read(offlineCacheStoreProvider),
                () => offline,
              ),
            ]);
            return dio;
          }),
          syncActivityProvider.overrideWith((_) => const Stream.empty()),
          pendingCountsProvider.overrideWith(
            (_) => Stream.value(const PendingCounts()),
          ),
          themeControllerProvider.overrideWithBuild(
            (_, _) => ThemePreference.light,
          ),
          serverStateProvider.overrideWith(
            (_) => Stream.value(const ServerManagerState()),
          ),
          installerSupportedProvider.overrideWith((_) async => false),
          windowsStoreIdProvider.overrideWithValue(''),
          installerDownloadsProvider.overrideWith(
            (_) async => const InstallerDownloads(windows: null, android: null),
          ),
          printServiceProvider.overrideWithValue(
            PrintService(
              isWebOverride: true,
              isDesktopOverride: false,
              webPrinter: ({required bytes, required fileName}) async {
                server.printed.add(bytes);
                return WebPrintOutcome.printed;
              },
            ),
          ),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    scope = ProviderScope.containerOf(
      t.element(find.byType(MaterialApp)),
      listen: false,
    );
    await t.pumpAndSettle();
  }

  Future<void> close() async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(Duration.zero);
  }

  Future<void> tap(Finder target) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> section(String title) async {
    await t.enterText(find.byType(TextField), title);
    await t.pumpAndSettle();
    await tap(find.text(title, findRichText: true).last);
  }

  Future<void> back() async {
    await t.pageBack();
    await t.pumpAndSettle();
  }

  Future<void> connect(bool online) async {
    offline = !online;
    scope.invalidate(isOfflineProvider);
    await t.pumpAndSettle();
  }

  Future<void> openDocument() async {
    await section('Платёжные документы');
    expect(find.byType(PaymentDocumentsScreen), findsOneWidget);
    await tap(find.text(_resident));
    expect(find.byType(CashierDetailScreen), findsOneWidget);
    expect(find.textContaining('GW-101'), findsWidgets);
  }

  Future<void> addReading() async {
    await tap(find.byKey(const Key('cashier_meter_add_reading_101')));
    await t.enterText(find.byKey(const Key('meter_reading_t1_field')), '110');
    await t.pumpAndSettle();
    await tap(find.byKey(const Key('meter_reading_submit_btn')));
  }

  void checkReading() {
    final request = server.callsTo(_reading, method: 'POST').single;
    expect(request.data, containsPair('source', 'cashier'));
    expect(request.data, containsPair('value_t1', '110'));
    expect(request.data, containsPair('meter_resource_id', 1010));
    expect(request.data, containsPair('resource', _resource));
    expect(request.data, containsPair('reading_date', server.today));
    expect(request.headers['Idempotency-Key'], isNotEmpty);
  }

  Map<String, Object> get accountSelection => {
    'period_date': server.period,
    'account_id': 12,
    'resource': _resource,
    'resource_only': true,
  };

  void checkPreview(Map<String, Object> selection, {String total = '485,50'}) {
    expect(find.byType(ChargePreviewScreen), findsOneWidget);
    expect(server.callsTo(_preview).last.data, selection);
    expect(find.textContaining('100 → 110 м³'), findsOneWidget);
    expect(find.textContaining('Станет $total ₽'), findsOneWidget);
  }

  Future<void> printInvoice({bool house = false}) async {
    final doc = pdf.Document();
    doc.addPage(
      pdf.Page(
        build: (_) => pdf.Text(
          '$_account ${server.month} hot_water GW-101 100-110 m3 485.50 RUB',
        ),
      ),
    );
    server.invoice = await doc.save();
    server.get('/payment-documents/periods', ['2020-01-01', server.period]);
    await section('Квитанции');
    expect(find.byType(ReceiptGenerationScreen), findsOneWidget);
    await tap(find.byKey(const Key('receipts_period_2020-01-01')));
    await tap(find.text(formatPeriodRu(server.period)).last);
    if (house) {
      await tap(find.byKey(const Key('receipts_select_house_btn')));
      await tap(find.text(_house));
    } else {
      await tap(find.text('По Л/С'));
      await t.enterText(
        find.byKey(const Key('receipts_account_field')),
        _account,
      );
      await tap(find.text('Показать'));
    }
    final preview = server.callsTo(_batch).single;
    expect(
      preview.queryParameters,
      containsPair(house ? 'location_id' : 'account_id', house ? 10 : _account),
    );
    expect(
      find.text('${formatPeriodRu(server.period)} · Л/С $_account'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Горячая вода · начислено 485,50 ₽'),
      findsOneWidget,
    );
    expect(find.textContaining('GW-101: 100 → 110 м³'), findsOneWidget);
    expect(find.text('К ОПЛАТЕ: 485,50 ₽'), findsOneWidget);
    final endpoint = house
        ? '/receipts/by-location/10'
        : '/receipts/by-account/$_account';
    expect(server.callsTo(endpoint), isEmpty);
    await tap(find.byKey(const Key('receipts_print_btn')));
    final job = server.callsTo(endpoint).single;
    expect(job.responseType, ResponseType.bytes);
    expect(job.method, 'GET');
    for (final params in [preview.queryParameters, job.queryParameters]) {
      expect(params, containsPair('period', server.month));
      expect(params, containsPair('org_id', 23));
      expect(params, containsPair('template', 'standard'));
    }
    expect(
      job.queryParameters['per_page'],
      preview.queryParameters['per_page'],
    );
    expect(server.printed.single, orderedEquals(server.invoice));
    expect(find.text('Открыт диалог печати браузера'), findsOneWidget);
  }

  Future<void> confirmAccount({int conflicts = 0}) async {
    checkReading();
    checkPreview(accountSelection);
    expect(server.callsTo(_apply), hasLength(conflicts));
    final before = server.callsTo(_details).length;
    await tap(find.text('Обновить начисление ЛС'));
    expect(server.callsTo(_apply), hasLength(conflicts + 1));
    final write = server.callsTo(_apply).last;
    expect(write.data, {
      ...accountSelection,
      'preview_revision': server.revision,
    });
    expect(write.headers['Idempotency-Key'], isNotEmpty);
    expect(server.callsTo(_details).length, greaterThan(before));
    expect(find.byType(CashierDetailScreen), findsOneWidget);
    expect(find.textContaining('110 м³'), findsWidgets);
    expect(find.textContaining('485,50'), findsWidgets);
    expect(await pending(), isEmpty);
    final lists = server.callsTo(_documents).length;
    await back();
    expect(server.callsTo(_documents).length, greaterThan(lists));
    expect(find.text(_resident), findsOneWidget);
    expect(find.textContaining('485,50'), findsWidgets);
    await back();
  }
}

void _testFlow(String title, Future<void> Function(WidgetTester, _Flow) run) {
  testWidgets(title, (t) async {
    final flow = _Flow(t);
    try {
      await run(t, flow);
    } finally {
      // Закрываем подписки Drift до завершения теста и при ошибке проверки.
      await flow.close();
    }
  });
}

void main() {
  _testFlow('F04. Касса → показание → расчёт по ЛС → обновление ПД', (
    t,
    flow,
  ) async {
    await flow.start();
    await flow.openDocument();
    await flow.addReading();
    await flow.confirmAccount();
    await flow.printInvoice();
  });

  for (final offline in [true, false]) {
    _testFlow(
      'F04. Показание через очередь, offline=$offline → явная сверка → ПД',
      (t, flow) async {
        final api = flow.server;
        await flow.start(queue: true);
        await flow.openDocument();
        if (offline) await flow.connect(false);
        await flow.addReading();
        final row = (await flow.pending()).single;
        expect(row.operationType, 'mutation:meter_value');
        expect(row.docId, isNegative);
        final local = await flow.store.getRecord(
          OfflineCollections.meterValue,
          '${row.docId}',
        );
        expect(local, containsPair('_local_pending', true));
        expect(local, containsPair('value_t1', '110'));
        final prompt = find.text('Проверить начисление');
        expect(find.textContaining('Ожидает отправки'), findsOneWidget);
        expect(prompt, findsNothing);
        expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
        final worker = flow.scope.read(outboxSyncServiceProvider);
        if (offline) {
          expect(await worker.syncNow(), 0);
          expect(api.callsTo(_reading, method: 'POST'), isEmpty);
          await flow.connect(true);
        }
        final before = api.callsTo(_details).length;
        final delivery = worker.syncNow();
        await t.pumpAndSettle();
        expect(await delivery, 1);
        expect(api.callsTo(_details).length, greaterThan(before));
        expect(
          api
              .callsTo(_reading, method: 'POST')
              .single
              .headers['Idempotency-Key'],
          row.idempotencyKey,
        );
        expect(await flow.pending(), isEmpty);
        expect(
          await flow.store.getRecord(
            OfflineCollections.meterValue,
            '${row.docId}',
          ),
          isNull,
        );
        final saved = await flow.store.getRecord(
          OfflineCollections.meterValue,
          '1199',
        );
        expect(saved, containsPair('value_t1', '110'));
        expect(find.textContaining('Ожидает отправки'), findsNothing);
        expect(api.callsTo(_preview), isEmpty);
        expect(api.callsTo(_apply), isEmpty);
        await flow.tap(prompt);
        await flow.confirmAccount();
        if (offline) await flow.printInvoice(house: true);
      },
    );
  }

  _testFlow(
    'F04. Показание изменилось после сверки, затем 409 при подтверждении',
    (t, flow) async {
      final api = flow.server;
      await flow.start();
      await flow.openDocument();
      await flow.addReading();
      flow.checkPreview(flow.accountSelection);
      final submit = find.text('Обновить начисление ЛС');
      expect(submit, findsOneWidget);
      // Первая фаза DataSyncService — сервер уже поменял данные, Drift ещё обновляется.
      flow.scope
          .read(realtimeEventBusProvider)
          .publishForRemoteReaders(
            RealtimeDomainEvent.fromActionMap({
              'entity_type': 'meter_value',
              'entity_id': '1199',
              'action_type': 'update',
              'entity_data': api.reading,
            }),
          );
      await t.pumpAndSettle();
      expect(submit, findsNothing);
      expect(find.textContaining('Исходные данные изменились'), findsOneWidget);
      expect(api.callsTo(_apply), isEmpty);
      api.revision = 'b' * 64;
      api.priorTariff = true;
      await flow.tap(find.text('Обновить расчёт'));
      flow.checkPreview(flow.accountSelection, total: '450,00');
      api.reply(
        'POST',
        _apply,
        (_) => const FakeReply(409, {'detail': 'Другая ревизия показаний'}),
      );
      await flow.tap(submit);
      final rejected = api.callsTo(_apply).single;
      expect(rejected.data, {
        ...flow.accountSelection,
        'preview_revision': api.revision,
      });
      expect(find.text('Другая ревизия показаний'), findsOneWidget);
      expect(submit, findsNothing);
      expect(api.charged, isFalse);
      expect(await flow.pending(), isEmpty);
      api.revision = 'c' * 64;
      api.priorTariff = false;
      api.allowCharge();
      await flow.tap(find.text('Обновить расчёт'));
      expect(api.callsTo(_preview), hasLength(3));
      await flow.confirmAccount(conflicts: 1);
      expect(
        api.callsTo(_apply).last.headers['Idempotency-Key'],
        isNot(rejected.headers['Idempotency-Key']),
      );
    },
  );

  _testFlow('F04. Вручную по дому и услуге — 404, 405, обрыв и полная сверка', (
    t,
    flow,
  ) async {
    final api = flow.server;
    await flow.start();
    await flow.openDocument();
    await flow.addReading();
    flow.checkReading();
    flow.checkPreview(flow.accountSelection);
    await flow.back(); // Отказ от расчёта одного счёта.
    await flow.back(); // Список ПД.
    await flow.back(); // Настройки.
    await flow.section('Начисления');
    expect(find.byType(BillingScreen), findsOneWidget);
    await flow.tap(find.text('Все дома'));
    await flow.tap(find.text(_house));
    await flow.tap(find.text('Все услуги'));
    await flow.tap(find.text('Горячая вода'));
    final selection = {
      'location_id': 10,
      'period_date': api.period,
      'services': [_resource],
    };
    var trigger = find.textContaining('Запустить начисление');
    for (final (index, error) in const [
      FakeReply(404),
      FakeReply(405),
      FakeReply.offline(),
    ].indexed) {
      api.reply('GET', _summary, (_) => error);
      await flow.tap(trigger);
      expect(api.callsTo(_summary), hasLength(index + 1));
      expect(api.callsTo(_summary).last.queryParameters, selection);
      expect(find.text('Начислить'), findsNothing);
      expect(api.callsTo(_apply), isEmpty);
      expect(await flow.pending(), isEmpty);
      trigger = find.text('Повторить сверку');
      expect(trigger, findsOneWidget);
    }
    api.get(_summary, {
      'prior_total_exact': '0.00',
      'total_exact': '485.50',
      'charges_made': 1,
      'requires_review': true,
      'revision': 'd' * 64,
    });
    api.revision = 'e' * 64;
    await flow.tap(trigger);
    flow.checkPreview(selection);
    expect(api.callsTo(_summary).last.queryParameters, selection);
    expect(api.callsTo(_apply), isEmpty);
    expect(find.text('ЛС $_account'), findsOneWidget);
    final periods = api.callsTo('/tariffs/billing-periods').length;
    await flow.tap(find.text('Подтвердить начисление'));
    expect(api.callsTo(_apply).single.data, {
      ...selection,
      'preview_revision': api.revision,
    });
    expect(find.text('Начисление завершено'), findsOneWidget);
    final reloads = api.callsTo('/tariffs/billing-periods');
    expect(reloads.length, greaterThan(periods));
    expect(reloads.last.queryParameters['location_id'], 10);
    await flow.back();
    await flow.openDocument();
    expect(find.textContaining('485,50'), findsWidgets);
    expect(find.textContaining('110 м³'), findsWidgets);
    await flow.back();
    await flow.back();
    await flow.printInvoice(house: true);
  });

  _testFlow('F04. Ожидающее показание не позволяет отложить начисление', (
    t,
    flow,
  ) async {
    await flow.start(queue: true);
    await flow.openDocument();
    await flow.store.putRecords(OfflineBilling.revisionKey, [
      const OfflineRecord('complete', {
        'revision': 'local-snapshot',
        'billing_resource_scopes': [
          {'location_id': 10, 'service': _resource},
        ],
      }),
    ]);
    await flow.store.putRecords(OfflineCollections.account, [
      const OfflineRecord('12', {
        'id': 12,
        'account_number': _account,
        'location_id': 10,
        'is_off_balance': false,
      }),
    ]);
    await flow.connect(false);
    await flow.addReading();
    final pending = (await flow.pending()).single;
    await flow.back();
    await flow.back();
    await flow.section('Начисления');
    // Пока открыт диалог, основная кнопка показывает индикатор ожидания.
    final command = find.text('Предпросмотр начисления без сети');
    await t.ensureVisible(command);
    await t.tap(command);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(
      find.textContaining('Лицевых счетов в домах на балансе — 1'),
      findsOneWidget,
    );
    await t.tap(find.text('Выполнить при подключении'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('Сначала отправьте предыдущие изменения'),
      findsOneWidget,
    );
    expect((await flow.pending()).single.id, pending.id);
    expect(flow.server.requests.where((r) => r.method == 'POST'), isEmpty);
  });

  _testFlow('F04. Сбой периода и реквизитов не отправляет PDF при повторе', (
    t,
    flow,
  ) async {
    final api = flow.server;
    await flow.start();
    await flow.openDocument();
    await flow.addReading();
    await flow.confirmAccount();
    const periods = '/payment-documents/periods';
    const orgs = '/org-requisites/';
    api.reply('GET', periods, (_) => const FakeReply(405));
    api.reply('GET', orgs, (_) => const FakeReply(404));
    await flow.section('Квитанции');
    for (final name in ['Периоды', 'Реквизиты']) {
      expect(find.text('$name · не удалось загрузить'), findsOneWidget);
    }
    await flow.tap(find.text('По Л/С'));
    await t.enterText(
      find.byKey(const Key('receipts_account_field')),
      _account,
    );
    await flow.tap(find.text('Показать'));
    const pdfPath = '/receipts/by-account/$_account';
    final button = find.byKey(const Key('receipts_print_btn'));
    await flow.tap(button);
    expect(api.callsTo(pdfPath), isEmpty);
    expect(api.printed, isEmpty);
    api.get(periods, [api.period]);
    api.get(orgs, [
      {'id': 23, 'org_name': 'Учебная УК'},
    ]);
    final before = api.requests.length;
    await flow.tap(find.text('Повторить загрузку'));
    final retried = api.requests.skip(before);
    expect(
      retried
          .where((r) => r.path == periods || r.path == orgs)
          .map((r) => r.path),
      unorderedEquals([periods, orgs]),
    );
    expect(api.callsTo(pdfPath), isEmpty);
    expect(api.callsTo(_apply), hasLength(1));
    expect(api.printed, isEmpty);
    final refreshed = api.callsTo(_batch).last;
    expect(refreshed.queryParameters, containsPair('account_id', _account));
    expect(refreshed.queryParameters, containsPair('period', api.month));
    expect(refreshed.queryParameters, containsPair('org_id', 23));
  });

  _testFlow(
    'F04. Ответ с другим прибором того же ЛС нельзя принять за исходное показание',
    (t, flow) async {
      final api = flow.server;
      api.secondMeter = true;
      api.reply(
        'POST',
        _reading,
        (_) => FakeReply(201, {
          ...api.reading,
          'meter_id': 102,
          'meter_resource_id': 1020,
        }),
      );
      await flow.start();
      await flow.openDocument();
      await flow.addReading();
      flow.checkReading();
      expect(api.callsTo(_preview), isEmpty);
      expect(api.callsTo(_apply), isEmpty);
      expect(find.textContaining('GW-101 сохранено'), findsNothing);
      expect(find.textContaining('Проверьте показание'), findsOneWidget);
      expect(await flow.pending(), isEmpty);
    },
  );
}
