import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/action_log_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/cashier_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_event_bus.dart';
import 'package:teploservice_flutter/services/realtime_scopes.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import '../offline/fake_adapter.dart';
import 'peer_device_database.dart';

const _base = 'https://in-memory.test/api/v1';
const _org = 5;
final _ref = Provider<Ref>((ref) => ref);

class _Permissions extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {PermissionKey.accountRead: true},
  );
}

/// Only the server is simulated. The adapter, the client transport, cache
/// interceptor, bus and projection writer are the production implementations.
class _Journal {
  int location = 10;
  bool hasDocument = true;
  int historySize = 0;
  final changes = <Frame>[];

  Frame handle(Frame request) {
    final path = request['path'];
    var status = 200;
    Object? body;
    switch ((request['method'], path)) {
      case ('PUT', '/api/v1/accounts/7'):
        location = jsonDecode(request['body'])['location_id'] as int;
        changes.add({
          'account': ['7'],
        });
        body = {'id': 7, 'location_id': location};
      case ('DELETE', '/api/v1/payment-documents/9'):
        hasDocument = false;
        changes.add({
          'payment_document': ['9'],
        });
        status = 204;
      case ('GET', '/api/v1/sync/status'):
        body = {'last_action_id': 301 + changes.length};
      case ('GET', '/api/v1/accounts/7'):
        body = {'id': 7, 'location_id': location};
      case ('GET', '/api/v1/payment-documents/9'):
        if (hasDocument) {
          body = {'id': 9, 'account_id': 7};
        } else {
          status = 404;
          body = {'detail': 'gone'};
        }
      case ('GET', '/api/v1/payment-documents/'):
        final params = Uri.splitQueryString(request['query']);
        if (historySize > 0) {
          expect(params['account_id'], '7');
          expect(params['latest_only'], 'false');
          expect(params['include_backfill'], 'true');
          expect(params['off_balance'], 'all');
          final offset = int.parse(params['skip']!);
          final limit = int.parse(params['limit']!);
          body = {
            'total': historySize,
            'items': [
              for (int i = offset; i < offset + limit && i < historySize; i++)
                {'id': i + 1, 'account_id': 7, 'location_id': location},
            ],
          };
          break;
        }
        if (params['account_id'] != '7' || params['latest_only'] != 'true') {
          throw StateError('Expected targeted query for last payment period');
        }
        body = {
          'items': [
            if (hasDocument)
              {'id': 9, 'account_id': 7, 'location_id': location},
          ],
        };
      default:
        throw StateError('Unexpected RPC $path');
    }
    return {
      'type': 'result',
      'v': 3,
      'request_id': request['request_id'],
      'status': status,
      'headers': {'content-type': 'application/json'},
      'body': body == null ? '' : jsonEncode(body),
    };
  }

  Frame page(int after, {bool recovery = false}) => {
    'type': 'changes',
    'v': 3,
    'organization_id': _org,
    'epoch': 'test',
    'after': after,
    'head': changes.length,
    'through': after + 1,
    'reset': false,
    'effects': changes[after],
    'recovery': recovery,
  };
}

class _Client {
  final AppDatabase db;
  final transport = RealtimeTransport(() => _org);
  final fallback = FakeAdapter();
  final outgoing = <Frame>[];
  final bus = <String>[];
  final dio = Dio(
    BaseOptions(baseUrl: _base, headers: {'Authorization': 'Bearer local'}),
  );
  final _Journal journal;
  final int user;
  late final ProviderContainer container;
  late final DataSyncService data;
  late final RealtimeService realtime;
  late final StreamSubscription<RealtimeDomainEvent> subscription;
  late Completer<Frame> _next;
  OfflineCacheStore get cache => container.read(offlineCacheStoreProvider);

  _Client(this.journal, this.user, {bool peer = false})
      : db = peer ? PeerDeviceDatabase() : AppDatabase.forTesting(NativeDatabase.memory()) {
    dio.httpClientAdapter = RealtimeAdapter(fallback, transport);
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        isOfflineProvider.overrideWithValue(false),
        dioProvider.overrideWithValue(dio),
        realtimeTransportProvider.overrideWithValue(transport),
        permissionStateProvider.overrideWith(_Permissions.new),
      ],
    );
    dio.interceptors.add(OfflineCacheInterceptor(() => cache, () => false));
    final device = DeviceIdService(SecureStorageService());
    realtime = RealtimeService(SecureStorageService(), device);
    data = DataSyncService(
      container.read(_ref),
      container.read(syncRepositoryProvider),
      realtime,
      device,
    );
    transport.bind(data.applyCommittedScopes);
    subscription = container
        .read(realtimeEventBusProvider)
        .all
        .listen((e) => bus.add(e.entityType));
  }

  Future<void> seed() async {
    await cache.markWarmed('accounts');
    await cache.markWarmed('payment_documents');
    await cache.putRecords('account', [
      const OfflineRecord('7', {'id': 7, 'location_id': 10}, parentId: 10),
    ]);
    await cache.putRecords('payment_document', [
      const OfflineRecord('9', {
        'id': 9,
        'account_id': 7,
        'location_id': 10,
      }, parentId: 7),
    ]);
  }

  void _send(Frame f) {
    outgoing.add(f);
    switch (f['type']) {
      case 'query' || 'command':
        final response = journal.handle(f);
        scheduleMicrotask(() => transport.handle(response));
      case 'resume' || 'applied':
        _next.complete(f);
    }
  }

  Future<Frame> connect() {
    _next = Completer();
    transport.open(_base, _send);
    transport.handle({
      'type': 'ready',
      'v': 3,
      'rpc': true,
      'replay': true,
      'user_id': user,
      'organization_id': _org,
    });
    return _next.future.timeout(const Duration(seconds: 3));
  }

  Future<Frame> deliver(Frame frame) {
    _next = Completer();
    transport.handle(frame);
    return _next.future.timeout(const Duration(seconds: 3));
  }

  Future<void> close() async {
    transport.detach();
    await subscription.cancel();
    data.dispose();
    realtime.dispose();
    dio.close();
    container.dispose();
    await db.close();
  }
}

class _QrJournal extends _Journal {
  bool paid = false;
  Map<String, dynamic> get document => {
    'id': 9,
    'account_id': 7,
    'location_id': 10,
    'period_date': '2027-01-01',
    'updated_at': paid ? '2027-01-02T00:02:03Z' : '2027-01-02T00:00:00Z',
    'total_charged': 375.19,
    'total_paid': paid ? 375.19 : 0,
    'total_debt_end': paid ? 0 : 375.19,
    'charged_heating': 375.19,
    'paid_heating': paid ? 375.19 : 0,
    'debt_heating_end': paid ? 0 : 375.19,
  };

  void confirmBankPayment() {
    paid = true;
    // v3 communicates changed rows, never amounts or a client /pay command.
    changes.add({
      'payment_document': ['9'],
      'cashier_operation': ['46'],
    });
  }

  @override
  Frame handle(Frame request) {
    final path = request['path'];
    if (path == '/api/v1/payment-documents/9/operations') {
      final rows = [
        if (paid)
          {
            'id': 46,
            'payment_document_id': 9,
            'operation_type': 'payment',
            'channel': 'bank_qr',
            'payment_method': 'bank',
            'amount': 375.19,
            'created_at': '2027-01-02T00:02:03Z',
            'payment_date': '2027-01-02',
          },
      ];
      return {
        'type': 'result',
        'v': 3,
        'request_id': request['request_id'],
        'status': 200,
        'headers': {'content-type': 'application/json'},
        'body': jsonEncode({
          'doc_id': 9,
          'operations': rows,
          'total': rows.length,
          'count': rows.length,
          'offset': 0,
          'limit': 200,
          'truncated': false,
        }),
      };
    }
    final result = super.handle(request);
    if (path == '/api/v1/payment-documents/9') {
      result['body'] = jsonEncode(document);
    }
    if (path == '/api/v1/payment-documents/') {
      result['body'] = jsonEncode({
        'items': [document],
        'total': 1,
      });
    }
    return result;
  }
}

void main() {
  test(
    'QR при потере сети: v3 восстанавливает ПД, кассу и долг ЛС один раз',
    () async {
      SharedPreferences.setMockInitialValues({});
      final bank = _QrJournal()
        ..changes.add({
          'payment_document': ['9'],
        });
      final client = _Client(bank, 42);
      addTearDown(client.close);
      await client.seed();
      final owned = OfflineCacheStore(
        client.db,
        organizationId: _org,
        identity: (org: _org, user: 42, suffix: '_qr', folder: 'qr'),
      );
      await owned.ensureOwner(42);
      final offline = Dio(BaseOptions(baseUrl: _base))
        ..httpClientAdapter = client.fallback
        ..interceptors.add(
          OfflineCacheInterceptor(() => owned, () => true),
        );
      addTearDown(offline.close);
      Future<void> checkBalance(int paid) async {
        final details = await CashierService(offline).getDetails(9);
        expect(details.servedFromCache, isTrue);
        final total = details.details.totals;
        expect((total.paid * 100).round(), paid);
        expect((total.debtEnd * 100).round(), 37519 - paid);
        final list = await offline.get(
          '/payment-documents/',
          queryParameters: {'account_id': 7},
        );
        final item = (list.data['items'] as List).single;
        expect(item['id'], 9);
        expect((item['total_paid'] * 100).round(), paid);
        final dossier = await offline.get('/accounts/7/dossier-360');
        final summary = dossier.data['payment_discipline'];
        expect((summary['current_debt'] * 100).round(), 37519 - paid);
        expect((summary['total_paid_12m'] * 100).round(), paid);
      }

      expect((await client.connect())['after'], 0);
      expect((await client.deliver(bank.page(0)))['applied_through'], 1);
      client.transport.detach();
      await checkBalance(0);
      bank.confirmBankPayment();
      await checkBalance(0);
      final resume = await client.connect();
      expect(resume['after'], 1);
      final missed = bank.page(1, recovery: true);
      final changed = client.container
          .read(realtimeEventBusProvider)
          .onEntitiesCoalesced({
            'payment_document',
            'cashier_operation',
          }, readsFromServer: true)
          .first;
      expect((await client.deliver(missed))['applied_through'], 2);
      final events = await changed.timeout(const Duration(seconds: 2));
      expect(
        events.map((e) => e.entityType),
        unorderedEquals(['payment_document', 'cashier_operation']),
      );
      expect(
        events
            .singleWhere((e) => e.entityType == 'payment_document')
            .affectsId(9),
        isTrue,
      );
      await checkBalance(37519);
      final operations = await CashierService(client.dio).getOperations(9);
      expect(operations.operations.single.id, 46);
      final reads = client.outgoing.where((f) => f['type'] == 'query');
      final count = reads.length;
      expect((await client.deliver(missed))['applied_through'], 2);
      expect(reads.length, count);
      client.transport.detach();
      await checkBalance(37519);
      final local = await CashierService(offline).getOperations(9);
      expect(local.operations.single.id, 46);
      final dossier = await offline.get('/accounts/7/dossier-360');
      final rows =
          dossier.data['payment_discipline']['recent_payments'] as List;
      expect(rows.single['id'], 46);
      expect((rows.single['amount'] * 100).round(), 37519);
      expect((await client.connect())['after'], 2);
      expect(client.outgoing.where((f) => f['type'] == 'command'), isEmpty);
      expect(client.fallback.calls, isEmpty);
    },
  );

  test('Сетевой экран ПД получает сигнал при занятом Drift, ACK ждёт удаления кэша', () async {
    SharedPreferences.setMockInitialValues({});
    final journal = _Journal()..changes.add({'payment_document': ['9']});
    final client = _Client(journal, 42);
    addTearDown(client.close);
    expect(client.container.read(isOfflineProvider), isFalse);
    await client.cache.putHttp('doc', '/payment-documents/9/details', 'old', 200);
    await client.connect();
    final remote = client.container.read(realtimeEventBusProvider)
        .onEntitiesCoalesced({'payment_document'}, readsFromServer: true).first;
    final busy = Completer<void>();
    final release = Completer<void>();
    final transaction = client.db.transaction(() async {
      await client.db.customSelect('SELECT 1').get();
      busy.complete();
      await release.future;
    });
    await busy.future;
    final delivery = client.deliver(journal.page(0));
    try {
      final batch = await remote.timeout(const Duration(seconds: 1));
      expect(batch.single.entityIdInt, 9);
      expect(client.outgoing.where((f) => f['type'] == 'applied'), isEmpty);
      expect(client.bus, isEmpty);
    } finally {
      release.complete();
      await transaction;
      expect((await delivery)['applied_through'], 1);
    }
    expect(await client.cache.getHttp('doc'), isNull);
    expect(client.bus, ['payment_document']);
    expect((await client.connect())['after'], 1);
  });

  test('Серии ПД при занятом Drift обходят прежний сигнал ЛС без повторов и раннего ACK', () async {
    SharedPreferences.setMockInitialValues({});
    final journal = _Journal()..changes.add({'action_log': ['1']});
    final client = _Client(journal, 42);
    addTearDown(client.close);
    client.transport.bind(client.data.applyCommittedScopes, onPriority: client.data.refreshPriority);
    expect(client.container.read(isOfflineProvider), isFalse);
    const path = '/payment-documents/9/details';
    await client.cache.putHttp('doc', path, 'old', 200);
    await client.cache.putHttp('billing', '/billing/periods', 'old', 200);
    await client.cache.putHttp('other', '/incidents/1', 'keep', 200);
    await client.connect();
    final remote = <RealtimeDomainEvent>[];
    final sub = client.container.read(realtimeEventBusProvider).remoteEvents.listen(remote.add);
    addTearDown(sub.cancel);
    final busy = Completer<void>();
    final release = Completer<void>();
    final transaction = client.db.transaction(() async {
      await client.db.customSelect('SELECT 1').get();
      busy.complete();
      await release.future;
    });
    await busy.future;
    final page = client.deliver(journal.page(0));
    void hint(int seq, String type, List<String>? ids, {int org = _org, int user = 42}) {
      client.transport.handle({
        ...journal.page(0),
        'type': 'priority',
        'organization_id': org,
        'user_id': user,
        'through': seq,
        'effects': {type: ids},
      });
    }
    try {
      hint(2, 'account', ['7']);
      await Future<void>.delayed(Duration.zero);
      expect(remote.single.entityType, 'account');
      final token = client.cache.version(path);
      hint(3, 'payment_document', ['999'], org: _org + 1);
      hint(3, 'payment_document', ['999'], user: 43);
      for (var seq = 3; seq <= 12; seq++) {
        hint(seq, 'payment_document', ['$seq']);
      }
      hint(12, 'payment_document', ['999']);
      await Future<void>.delayed(Duration.zero);
      expect(remote, hasLength(2));
      expect(remote.last.affectedIds, [for (var id = 3; id <= 12; id++) id]);
      expect(client.cache.version(path), isNot(token));
      hint(13, 'payment_document', ['13']);
      hint(14, 'payment_document', null);
      hint(15, 'payment_document', ['15']);
      await Future<void>.delayed(Duration.zero);
      expect(remote, hasLength(3));
      expect(remote.last.affectedIds, isNull);
      expect(remote.every((e) => e.entityData == null), isTrue);
      expect(client.outgoing.where((f) => f['type'] == 'applied'), isEmpty);
      expect(client.bus, isEmpty);
    } finally {
      release.complete();
      await transaction;
      expect((await page)['applied_through'], 1);
    }
    expect(await client.cache.getHttp('doc'), isNull);
    expect(await client.cache.getHttp('billing'), isNull, reason: 'добавлено только сигналом ПД');
    expect((await client.cache.getHttp('other'))?.body, 'keep');
    expect(client.bus, ['action_log']);
    expect(remote.map((e) => e.entityType), ['account', 'payment_document', 'payment_document', 'action_log']);
    expect((await client.connect())['after'], 1);
  });

  test('Снимок 84 областей SQLite v3 доходит до шины Flutter', () async {
    SharedPreferences.setMockInitialValues({});
    // Synthetic hub.allowed output for all capture tables, all three photo
    // kinds, parent/child notifications and external changes. Version a9aa8007.
    const effects = <String, List<String>?>{
      'account': ['42', '5'],
      'account_phone': ['5'],
      'action_log': ['5'],
      'address_matcher_rule': null,
      'address_matcher_session': null,
      'backup': null,
      'benefit': ['5'],
      'boiler_equipment_unit': ['42', '5'],
      'boiler_house': ['42', '5'],
      'boiler_house_photo': null,
      'boiler_telemetry_alert': ['5'],
      'cashier_operation': ['5'],
      'chat_read': null,
      'custom_report_preset': null,
      'debt_notice': ['5'],
      'equipment_boiler': ['42'],
      'equipment_change_log': null,
      'equipment_component': null,
      'equipment_document': null,
      'extra_service': ['5'],
      'extra_service_subscriber': ['5'],
      'gis_account_basis': ['5'],
      'gis_entrance': ['5'],
      'gis_executor': ['5'],
      'gis_lift': ['5'],
      'gis_parameter': ['5'],
      'gis_pd_debt': ['5'],
      'gis_pd_energy': ['5'],
      'gis_pd_payment_notice': ['5'],
      'gis_pd_penalty': ['5'],
      'gis_pd_requisite': ['5'],
      'gis_pd_service_status': ['5'],
      'gis_room': ['5'],
      'heating_network_photo': null,
      'house_document': ['5'],
      'house_work': ['5'],
      'incident': ['42', '5'],
      'incident_attachment': ['5'],
      'incident_comment': null,
      'incident_equipment_defect': null,
      'incident_photo': null,
      'legal_case': ['42', '5'],
      'maintenance_task': ['5'],
      'management_company': ['42'],
      'meter': null,
      'meter_gis_batch': null,
      'meter_reading': null,
      'meter_settings': null,
      'meter_value': ['5'],
      'network_node': ['5'],
      'operation_job': null,
      'org_requisites': ['5'],
      'organization': null,
      'payment_document': ['42', '5'],
      'payment_promise': ['5'],
      'pipe_inspection': ['5'],
      'pipe_segment': ['5'],
      'pulse_review': ['5'],
      'receipt_reconcile': null,
      'receipt_reconcile_batch': ['5'],
      'resident': ['5'],
      'resident_announcement': ['42', '5'],
      'resident_document': ['5'],
      'resident_profile': ['5'],
      'saved_location': ['42', '5'],
      'saved_location_photo': null,
      'session_event': null,
      'subsidy': ['5'],
      'tariff': null,
      'telemetry_benchmark': null,
      'telemetry_commissioning': null,
      'telemetry_config': null,
      'telemetry_device': null,
      'telemetry_verification': null,
      'user': ['44', '5'],
      'user_permission': null,
      'whatsapp_campaign': ['42', '5'],
      'whatsapp_dialog': ['42', '5'],
      'whatsapp_group': null,
      'whatsapp_proxy': null,
      'whatsapp_settings': null,
      'work_plan': ['5'],
      'work_report': ['5'],
      'xls_payment_detail': ['5'],
    };
    final journal = _Journal()..changes.add(effects);
    final client = _Client(journal, 44);
    addTearDown(client.close);
    final remote = <RealtimeDomainEvent>[];
    final events = client.container.read(realtimeEventBusProvider);
    final sub = events.remoteEvents.listen(remote.add);
    addTearDown(sub.cancel);
    expect((await client.connect())['after'], 0);
    final frame = {
      ...journal.page(0),
      'bootstrap_ids': true,
      'last_action_id': 77,
    };
    expect((await client.deliver(frame))['applied_through'], 1);
    await Future<void>.delayed(Duration.zero);
    for (final scope in effects.keys) {
      expect(realtimeHttpPrefixes(scope), isNotEmpty, reason: scope);
      expect(client.bus.where((e) => e == scope), hasLength(1), reason: scope);
      final one = remote.singleWhere((e) => e.entityType == scope);
      expect(one.isBulkReload, isTrue, reason: scope);
      expect(one.entityData, isNull, reason: scope);
      // A permissions change in the same page forces an authorised reload.
      expect(one.affectedIds, isNull, reason: scope);
    }
    expect(client.bus, contains('system'));
    // Exercise point delivery again without a concurrent access change.
    final next = Map.of(effects)..remove('user_permission');
    journal.changes.add(next);
    client.bus.clear();
    remote.clear();
    expect(
      (await client.deliver({
        ...journal.page(1),
        'bootstrap_ids': true,
        'last_action_id': 78,
      }))['applied_through'],
      2,
    );
    await Future<void>.delayed(Duration.zero);
    expect(client.bus, unorderedEquals(next.keys));
    expect(remote.map((e) => e.entityType), unorderedEquals(next.keys));
    for (final event in remote) {
      expect(
        event.affectedIds?.map((id) => id.toString()).toSet(),
        next[event.entityType]?.toSet(),
        reason: event.entityType,
      );
    }
    expect(client.fallback.calls, isEmpty);
  });

  test(
    'v3 QR не несёт ID и не повторяется из-за запоздалой страницы или потери ACK',
    () async {
      SharedPreferences.setMockInitialValues({});
      const qr = 'qr_payment_review';
      final journal = _Journal()
        ..changes.addAll([
          {qr: null},
          {
            'payment_document': ['9'],
          },
        ]);
      final client = _Client(journal, 44);
      addTearDown(client.close);
      final events = client.container.read(realtimeEventBusProvider);
      final remote = <RealtimeDomainEvent>[];
      final sub = events.remoteEvents.listen(remote.add);
      addTearDown(sub.cancel);
      await client.connect();
      expect((await client.deliver(journal.page(0)))['applied_through'], 1);
      expect((await client.deliver(journal.page(1)))['applied_through'], 2);
      final late = await client.deliver(journal.page(0));
      expect(late['type'], 'resume');
      expect(late['after'], 2);
      expect((await client.deliver(journal.page(1)))['applied_through'], 2);
      await Future<void>.delayed(Duration.zero);
      expect(client.bus, [qr, 'payment_document']);
      expect(remote.map((e) => e.entityType), client.bus);
      expect(remote.first.affectedIds, isNull);
      expect(remote.first.entityData, isNull);
      expect(remote.first.changes, isNull);
      expect(remote.last.affectedIds, [9]);
      expect(client.fallback.calls, isEmpty);
      expect(
        client.outgoing.map((e) => e['type']),
        everyElement(isNot('query')),
      );
    },
  );

  test(
    'Сигнал QR приходит во время задержки предыдущей страницы без раннего ACK',
    () async {
      SharedPreferences.setMockInitialValues({});
      const qr = 'qr_payment_review';
      final journal = _Journal()
        ..changes.addAll([
          {
            'account': ['7'],
          },
          {qr: null},
        ]);
      final client = _Client(journal, 44);
      addTearDown(client.close);
      final blocked = Completer<void>();
      client.transport.bind((
        scopes, {
        required recovery,
        required entityIds,
        required actionHead,
      }) async {
        await blocked.future;
        await client.data.applyCommittedScopes(
          scopes,
          recovery: recovery,
          entityIds: entityIds,
          actionHead: actionHead,
        );
      }, onPriority: client.data.refreshPriority);
      expect((await client.connect())['include_priority'], isTrue);
      final previous = client.deliver(journal.page(0));
      final events = client.container.read(realtimeEventBusProvider);
      final priority = events.remoteEvents.firstWhere(
        (e) => e.entityType == qr,
      );
      client.transport.handle({
        ...journal.page(1),
        'type': 'priority',
        'user_id': 44,
      });
      final hint = await priority.timeout(const Duration(seconds: 2));
      expect(hint.affectedIds, isNull);
      expect(hint.changes, isNull);
      expect(hint.entityData, isNull);
      expect(client.bus, isEmpty);
      expect(client.outgoing.last['type'], 'resume');
      blocked.complete();
      expect((await previous)['applied_through'], 1);
      expect((await client.deliver(journal.page(1)))['applied_through'], 2);
      await Future<void>.delayed(Duration.zero);
      expect(client.bus, ['account', qr]);
      expect(client.fallback.calls, isEmpty);
    },
  );

  test('Повторный импорт реестра УК обновляет только журнал', () async {
    final client = _Client(_Journal(), 44);
    addTearDown(client.close);
    final store = client.cache;
    for (final path in ['/action-logs/', '/management-companies/', '/locations/']) {
      await store.putHttp(path, path, '[]', 200);
    }
    final event = {
      'id': 241,
      'user_id': 44,
      'entity_type': 'registry_import',
      'action_type': 'duplicate',
      'entity_id': '23',
      'changes': {'source': 'gji', 'revision': 7},
    };
    expect(await client.data.processAction(event), isTrue);
    expect(await store.getHttp('/action-logs/'), isNull);
    expect(await store.getHttp('/management-companies/'), isNotNull);
    expect(await store.getHttp('/locations/'), isNotNull);
    expect(client.fallback.calls, isEmpty);
    expect(realtimeHttpPrefixes('registry_import'), {'/action-logs'});
    expect(ActionLogEntry.fromJson(event).displayDescription, 'Повторная загрузка реестра УК #23');
  });

  test('Выгрузка контактов сбрасывает только журнал, не меняя офлайн-телефоны', () async {
    final client = _Client(_Journal(), 44);
    addTearDown(client.close);
    final store = client.cache;
    for (final path in ['/action-logs/', '/accounts/7/phones', '/gis/executors']) {
      await store.putHttp(path, path, '[]', 200);
    }
    await store.putRecords('account_phone', [
      const OfflineRecord('1', {'id': 1, 'account_id': 7}, parentId: 7),
    ]);
    expect(await client.data.processAction({
      'id': 240,
      'entity_type': 'gis_contacts',
      'action_type': 'export',
      'entity_id': '0',
      'changes': {'exported': 1},
    }), isTrue);
    expect(await store.getHttp('/action-logs/'), isNull);
    expect(await store.getHttp('/accounts/7/phones'), isNotNull);
    expect(await store.getHttp('/gis/executors'), isNotNull);
    expect(await store.getRecord('account_phone', '1'), isNotNull);
    expect(client.fallback.calls, isEmpty);
  });

  for (final legacy in [true, false]) {
    test('Перенос телефонов обновляет даже пустой офлайн-справочник, legacy=$legacy', () async {
      SharedPreferences.setMockInitialValues({});
      final client = _Client(_Journal(), 44);
      addTearDown(client.close);
      final store = client.cache;
      await store.saveRevision('account_phones', {'watermark': 'old', 'count': 0});
      await store.putHttp('phones', '/accounts/7/phones', '[]', 200);
      client.fallback.on('GET', '/api/v1/sync/status', (_) => const FakeReply(200, {
        'last_action_id': 241,
        'bootstrap_ids': true,
        'sections': {'account_phones': {'watermark': 'new', 'count': 1}},
      }));
      client.fallback.on('GET', '/api/v1/sync/bootstrap', (request) {
        expect(request.queryParameters['section'], 'account_phones');
        return const FakeReply(200, {
          'section': 'account_phones',
          'items': [{'id': 11, 'account_id': 7, 'relation_type': 'gis_candidate'}],
          'has_more': false,
        });
      });
      final event = {
        'id': 241,
        'entity_type': 'account',
        'action_type': 'reload',
        'entity_id': '0',
        'changes': {
          'source': 'gis_contacts',
          'affected_scopes': ['account', if (!legacy) 'account_phone'],
        },
      };
      expect(await client.data.processAction(event), isTrue);
      expect(await store.getHttp('phones'), isNull);
      final phones = await store.getRecords('account_phone', parentId: 7);
      expect(phones.single['relation_type'], 'gis_candidate');
      expect(await client.data.processAction(event), isTrue);
      expect(client.fallback.calls, ['GET /api/v1/sync/status', 'GET /api/v1/sync/bootstrap']);
    });
  }

  test(
    'Даже пустой скачанный раздел получает первое изменение и связанные записи',
    () async {
      final client = _Client(_Journal(), 44);
      addTearDown(client.close);
      final store = client.cache;
      for (final section in [
        'account_phones',
        'benefits',
        'gis_bases',
        'whatsapp_conversations',
      ]) {
        await store.saveRevision(section, {'watermark': 'test', 'count': 0});
      }
      expect(
        await store.installedProjections({
          'account',
          'benefit',
          'gis_account_basis',
          'whatsapp_dialog',
          'meter',
        }, full: false),
        {'account_phone', 'benefit', 'gis_basis', 'whatsapp_conversation'},
      );
      expect(
        await store.installedProjections({'payment_document'}, full: false),
        isEmpty,
      );
      await store.invalidateRecords('benefit');
      expect(await store.installedProjections({'system'}, full: true), {
        'account_phone',
        'gis_basis',
        'whatsapp_conversation',
      });
    },
  );

  test(
    'При переносе ЛС обновляется весь скачанный архив из двух страниц',
    () async {
      SharedPreferences.setMockInitialValues({});
      final journal = _Journal()..historySize = 101;
      final client = _Client(journal, 43);
      addTearDown(client.close);
      await client.seed();
      await client.cache.markWarmed('payment_documents_full');
      await client.connect();
      journal.location = 20;
      journal.changes.add({
        'account': ['7'],
      });
      expect((await client.deliver(journal.page(0)))['applied_through'], 1);
      final history = await client.cache.getRecords(
        'payment_document',
        parentId: 7,
      );
      expect(history, hasLength(101));
      expect(history.every((d) => d['location_id'] == 20), isTrue);
      expect(client.fallback.calls, isEmpty);
    },
  );

  test(
    'Два клиента v3 — перенос ЛС онлайн и удаление последнего ПД во время разрыва связи',
    () async {
      SharedPreferences.setMockInitialValues({});
      final journal = _Journal();
      final a = _Client(journal, 41);
      addTearDown(a.close);
      final b = _Client(journal, 42, peer: true);
      addTearDown(b.close);
      expect(b.db.executor, isNot(same(a.db.executor)));
      await a.seed();
      await b.seed();
      expect((await a.connect())['after'], 0);
      expect((await b.connect())['after'], 0);

      await a.dio.put(
        '/accounts/7',
        data: {'location_id': 20},
        options: Options(headers: {'Idempotency-Key': 'move-7'}),
      );
      expect((await b.cache.getRecords('account', parentId: 10)).length, 1);
      final move = journal.page(0);
      expect((await b.deliver(move))['applied_through'], 1);
      expect(await b.cache.getRecords('account', parentId: 10), isEmpty);
      expect(
        (await b.cache.getRecords('account', parentId: 20)).single['id'],
        7,
      );
      expect(
        (await b.cache.getRecord('payment_document', '9'))?['location_id'],
        20,
      );
      expect((await a.cache.getRecord('account', '7'))?['location_id'], 10);
      final queries = b.outgoing.where((f) => f['type'] == 'query');
      expect(queries.length, 3);
      expect((await b.deliver(move))['applied_through'], 1);
      expect(queries.length, 3, reason: 'Lost ACK must not cause another read');

      b.transport.detach();
      await a.dio.delete(
        '/payment-documents/9',
        options: Options(headers: {'Idempotency-Key': 'delete-9'}),
      );
      expect(await b.cache.getRecord('payment_document', '9'), isNotNull);
      final resume = await b.connect();
      expect(resume['epoch'], 'test');
      expect(resume['after'], 1);
      final missed = journal.page(resume['after'], recovery: true);
      expect((await b.deliver(missed))['applied_through'], 2);
      expect(await b.cache.getRecords('payment_document'), isEmpty);
      expect(await b.cache.hasCollection('payment_document'), isTrue);
      expect(queries.length, 6);
      expect(b.bus, ['account', 'payment_document']);
      expect(a.outgoing.where((f) => f['type'] == 'command').length, 2);
      expect(b.outgoing.where((f) => f['type'] == 'command'), isEmpty);
      expect(journal.changes.length, 2);
      expect(a.fallback.calls, isEmpty);
      expect(b.fallback.calls, isEmpty);
      expect((await b.connect())['after'], 2);
    },
  );
}
