// Run from the isolated PostgreSQL test tests/test_flutter_billing_lists.py.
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
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/screens/accounts_list_screen.dart';
import 'package:teploservice_flutter/screens/payment_documents_screen.dart';
import 'package:teploservice_flutter/services/auth_service.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/constants.dart';
import 'package:teploservice_flutter/widgets/house_selection_dialog.dart';
import 'package:teploservice_flutter/widgets/money_label.dart';
import '../offline/fake_adapter.dart';

class _Binding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

// Count completed list queries on the actual socket, excluding HTTP
// fallbacks, point reads, and pages resolved via the offline interceptor.
class _ReaderTransport extends RealtimeTransport {
  _ReaderTransport() : super(() => TenantService.currentOrganizationId);

  final pages = <String, int>{};

  @override
  Future<Frame> request(
    Frame frame,
    Duration timeout,
    Future<void>? cancel,
  ) async {
    final response = await super.request(frame, timeout, cancel);
    if (frame['type'] == 'query' && response['status'] == 200) {
      final path = frame['path'] as String;
      pages[path] = (pages[path] ?? 0) + 1;
    }
    return response;
  }
}

class _Device extends DeviceIdService {
  _Device(super.storage);
  @override
  Future<String> getDeviceId() async => 'reader';
  @override
  Future<DeviceInfoData> getDeviceInfo() async => DeviceInfoData(
    deviceType: 'Phone',
    deviceOs: 'iOS',
    deviceModel: 'Test',
    deviceModelId: 'reader',
  );
}

void main() {
  final binding = _Binding();
  Dio client(String device, String token) => Dio(
    BaseOptions(
      baseUrl: AppConstants.baseUrl,
      headers: {'Authorization': 'Bearer $token'},
      queryParameters: {'device_id': device},
    ),
  );
  testWidgets(
    'Изменения ЛС и ПД по WS видны на открытых экранах офисного сотрудника',
    (tester) async {
      final env = Platform.environment;
      int number(String key) => int.parse(env['TEPLO_TEST_$key']!);
      final port = number('PORT');
      final org = number('ORG');
      expect(number('READER_ID'), isNot(number('WRITER_ID')));
      AppConstants.baseUrl = 'http://127.0.0.1:$port/api/v1';
      AppConstants.wsBaseUrl = 'ws://127.0.0.1:$port/api/v1/sync/ws';
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({
        AppConstants.accessTokenKey: env['TEPLO_TEST_READER']!,
      });
      await TenantService.setOrganization(
        org,
        organizationFunction: OrganizationFunction.uk,
      );
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
        (_) async => null,
      );
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/geolocator'),
        (_) async => 0,
      );
      final reader = client('reader', env['TEPLO_TEST_READER']!);
      final grants = (await reader.get('/permissions/me')).data as Map;
      expect(grants['role'], 'OFFICE_WORKER');
      expect(grants['permissions']['account.read'], isTrue);
      final storage = SecureStorageService();
      final device = _Device(storage);
      final profile = await AuthService(
        reader,
        storage,
        device,
      ).getCurrentUser();
      expect(profile.id, number('READER_ID'));
      expect(profile.organizationId, org);
      final transport = _ReaderTransport();
      final service = RealtimeService(storage, device, transport: transport);
      reader.httpClientAdapter = RealtimeAdapter(
        reader.httpClientAdapter,
        transport,
      );
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(reader),
          databaseProvider.overrideWithValue(db),
          realtimeTransportProvider.overrideWithValue(transport),
          realtimeServiceProvider.overrideWithValue(service),
          secureStorageServiceProvider.overrideWithValue(storage),
          deviceIdServiceProvider.overrideWithValue(device),
          currentUserIdProvider.overrideWithValue(number('READER_ID')),
          currentUserProvider.overrideWithValue(AsyncData(profile)),
          offlineIdentityProvider.overrideWithBuild(
            (_, _) => (
              user: number('READER_ID'),
              org: org,
              folder: 'reader',
              suffix: '_reader',
            ),
          ),
          isOfflineProvider.overrideWithValue(false),
          serverReachabilityProvider.overrideWithBuild(
            (_, _) => ServerReachability.reachable,
          ),
          syncActivityProvider.overrideWith((_) => const Stream.empty()),
          outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
          permissionStateProvider.overrideWithBuild(
            (_, _) => PermissionSnapshot(
              isLoaded: true,
              permissions: Map<String, bool>.from(grants['permissions'] as Map),
            ),
          ),
        ],
      );
      final cache = container.read(offlineCacheStoreProvider);
      final sync = container.read(dataSyncServiceProvider);
      var uncertain = false;
      reader.interceptors.add(
        OfflineCacheInterceptor(
          () => cache,
          () => !service.isConnected,
          requireListOwner: true,
          isUncertain: () => uncertain,
          revalidate: (options) async {
            await reader.fetch<dynamic>(options);
          },
        ),
      );
      var applying = 0;
      final changes = <String, int>{};
      transport.bind((
        scopes, {
        required recovery,
        required entityIds,
        required actionHead,
      }) async {
        for (final scope in scopes) {
          changes[scope] = (changes[scope] ?? 0) + 1;
        }
        applying++;
        try {
          await sync.applyCommittedScopes(
            scopes,
            recovery: recovery,
            entityIds: entityIds,
            actionHead: actionHead,
          );
        } finally {
          applying--;
        }
      });

      // No HTTP fallback for mutations. Count actual command envelopes on the wire.
      final token = env['TEPLO_TEST_WRITER']!;
      final writer = client('writer', token);
      final sender = RealtimeTransport(() => org);
      final http = FakeAdapter();
      writer.httpClientAdapter = RealtimeAdapter(http, sender);
      sender.bind(
        (
          _, {
          required recovery,
          required entityIds,
          required actionHead,
        }) async {},
      );
      final socket = await WebSocket.connect(
        '${AppConstants.wsBaseUrl}/writer?token=$token',
      );
      final attached = Completer<void>();
      int commands = 0;
      socket.listen((data) {
        final msg = jsonDecode(data as String) as Map<String, dynamic>;
        if (msg['type'] == 'ping') {
          socket.add(jsonEncode({'type': 'pong'}));
        } else {
          sender.handle(msg);
        }
      });
      sender.open(writer.options.baseUrl, (frame) {
        if (frame['type'] == 'command') commands++;
        socket.add(jsonEncode(frame));
        if (frame['type'] == 'resume' && !attached.isCompleted) {
          attached.complete();
        }
      });

      tester.view.physicalSize = const Size(1800, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final oldPolicy = binding.framePolicy;
      try {
        await attached.future.timeout(const Duration(seconds: 6));
        await sync.start();
        await service.connect();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Row(
                children: [
                  Expanded(child: AccountsListScreen()),
                  Expanded(child: PaymentDocumentsScreen()),
                ],
              ),
            ),
          ),
        );
        final accounts = find.byType(AccountsListScreen);
        final bills = find.byType(PaymentDocumentsScreen);
        final accountState = tester.state(accounts);
        final billState = tester.state(bills);
        bool shown(Finder screen, Finder row) =>
            find.descendant(of: screen, matching: row).evaluate().length == 1;
        bool account(String name) => shown(accounts, find.text(name));
        bool emptyAccounts() => account('Лицевые счета не найдены');
        bool emptyBills() => shown(bills, find.text('Документы не найдены'));
        String code = 'TEST-42';
        bool bill() => shown(bills, find.textContaining(code));
        bool charged(String value) =>
            bill() &&
            shown(
              bills,
              find.byWidgetPredicate(
                (w) =>
                    w is MoneyLabel &&
                    w.label == 'Начислено:' &&
                    w.amount.startsWith(value),
              ),
            );
        final start = Stopwatch()..start();
        while (!(emptyAccounts() && emptyBills() && service.isConnected)) {
          if (start.elapsed.inSeconds >= 10) {
            fail(
              'Старт списков ЛС=${emptyAccounts()}, ПД=${emptyBills()}, WS=${service.isConnected}',
            );
          }
          await tester.pump(const Duration(milliseconds: 20));
        }
        binding.framePolicy =
            LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
        Future<void> settle() async {
          // A frame can precede the Drift write and the remaining dependent
          // reads. Keep those outside the next command's measurement.
          final wait = Stopwatch()..start();
          do {
            await tester.pump(const Duration(milliseconds: 100));
            if (wait.elapsed.inSeconds > 8) fail('WS sync did not finish');
          } while (applying > 0);
        }

        await settle();
        Future<Response> measure(
          String scope,
          String verb,
          Future<Response> Function() send,
          bool Function() visible,
        ) async {
          expect(visible(), isFalse);
          final before = changes[scope] ?? 0;
          final path = scope == 'account'
              ? '/api/v1/accounts/'
              : '/api/v1/payment-documents/';
          final pages = transport.pages[path] ?? 0;
          final count = commands;
          final painted = Completer<int>();
          final watch = Stopwatch()..start();
          void check(Duration _) {
            if (!watch.isRunning) return;
            final us = watch.elapsedMicroseconds;
            if (visible()) {
              painted.complete(us);
            } else {
              binding.addPostFrameCallback(check);
            }
          }

          binding.addPostFrameCallback(check);
          try {
            final response = await send();
            final us = await painted.future.timeout(
              const Duration(seconds: 8),
              onTimeout: () => throw TimeoutException(
                '$scope $verb, received ${changes[scope]} (was $before)',
              ),
            );
            await settle();
            expect(visible(), isTrue, reason: 'Lost after sync: $scope $verb');
            expect(commands, count + 1);
            expect(changes[scope], greaterThan(before), reason: '$scope $verb');
            expect(
              transport.pages[path],
              greaterThan(pages),
              reason: 'Missing WS GET $path after $verb',
            );
            expect(tester.state(accounts), same(accountState));
            expect(tester.state(bills), same(billState));
            debugPrint(
              'billing WS uncertain=$uncertain $scope $verb -> frame ${(us / 1000).toStringAsFixed(1)} ms',
            );
            return response;
          } finally {
            watch.stop();
          }
        }

        const first = 'Учебный абонент';
        const next = 'Новая редакция';
        for (final degraded in [false, true]) {
          if (degraded) {
            // After a complete sync even an empty local collection is a
            // valid offline result. A new WS commit must still reach the UI.
            await cache.markWarmed('accounts');
            await cache.markWarmed('payment_documents_full');
          }
          uncertain = degraded;
          code = degraded ? 'TEST-43' : 'TEST-42';
          final created = await measure(
            'account',
            'create',
            () => writer.post(
              '/accounts/',
              data: {
                'location_id': number('HOUSE'),
                'account_number': code,
                'fio': first,
              },
            ),
            () => account(first),
          );
          final id = created.data['id'];
          await measure(
            'account',
            'update',
            () => writer.put('/accounts/$id', data: {'fio': next}),
            () => account(next) && !account(first),
          );
          final doc = await measure(
            'payment_document',
            'create',
            () => writer.post(
              '/payment-documents/',
              data: {
                'account_id': id,
                'period_date': '2026-10-01',
                'charged_heating': 120.0,
              },
            ),
            () => charged('120'),
          );
          final billId = doc.data['id'];
          await measure(
            'payment_document',
            'update',
            () => writer.put(
              '/payment-documents/$billId',
              data: {'charged_heating': 345.0},
            ),
            () => charged('345') && !charged('120'),
          );
          await measure(
            'payment_document',
            'delete',
            () => writer.delete('/payment-documents/$billId'),
            () => emptyBills() && !bill(),
          );
          await measure(
            'account',
            'delete',
            () => writer.delete('/accounts/$id'),
            () => emptyAccounts() && !account(next),
          );
          expect(emptyAccounts() && emptyBills(), isTrue);
        }
        expect(http.calls, isEmpty);
      } finally {
        binding.framePolicy = oldPolicy;
        await tester.pumpWidget(const SizedBox.shrink());
        service.dispose();
        sender.detach();
        await socket.close();
        container.dispose();
        reader.close();
        writer.close();
        await db.close();
      }
    },
  );

  testWidgets('Первый ПД в активном доме за пределами фильтра документов', (
    tester,
  ) async {
    final env = Platform.environment;
    int number(String key) => int.parse(env['TEPLO_TEST_$key']!);
    final org = number('ORG');
    final port = number('PORT');
    AppConstants.baseUrl = 'http://127.0.0.1:$port/api/v1';
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await TenantService.setOrganization(
      org,
      organizationFunction: OrganizationFunction.uk,
    );
    final api = client('writer', env['TEPLO_TEST_WRITER']!);
    addTearDown(api.close);
    final grants = (await api.get('/permissions/me')).data as Map;
    final permissions = Map<String, bool>.from(grants['permissions'] as Map);
    expect(permissions['account.create'], isTrue);
    expect(permissions['saved_location.read'], isTrue);

    Future<int> create(String path, Map<String, dynamic> data) async {
      final response = await api.post(
        path,
        data: data,
        queryParameters: {if (path == '/locations/') 'allow_unassigned': true},
      );
      return response.data['id'] as int;
    }

    const active = 'Учебный дом 36280';
    const archived = 'Учебный дом 36281';
    final home = await create('/locations/', {
      'name': active,
      'latitude': 49.1,
      'longitude': 39.1,
    });
    final hidden = await create('/locations/', {
      'name': archived,
      'latitude': 49.2,
      'longitude': 39.2,
    });
    await api.post(
      '/locations/$hidden/off-balance',
      data: {'is_off_balance': true},
    );
    final old = await create('/accounts/', {
      'location_id': number('HOUSE'),
      'account_number': 'DOC-OLD',
    });
    final account = await create('/accounts/', {
      'location_id': home,
      'account_number': 'DOC-NEW',
    });
    await create('/payment-documents/', {
      'account_id': old,
      'period_date': '2026-10-01',
    });
    final filter = await api.get('/payment-documents/locations');
    expect((filter.data as List).single['id'], number('HOUSE'));

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final submitted = <int>[];
    final matches = <({Object? balance, List ids})>[];
    api.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) {
          final request = response.requestOptions;
          if (request.path == '/locations/' &&
              request.queryParameters['q'] == active) {
            matches.add((
              balance: request.queryParameters['off_balance'],
              ids: (response.data as List).map((row) => row['id']).toList(),
            ));
          }
          if (request.path == '/payment-documents/' &&
              request.method == 'POST') {
            submitted.add(response.data['id'] as int);
          }
          handler.next(response);
        },
      ),
    );
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(api),
          databaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(number('WRITER_ID')),
          isOfflineProvider.overrideWithValue(false),
          canEditOfflineProvider.overrideWithValue(false),
          serverReachabilityProvider.overrideWithBuild(
            (_, _) => ServerReachability.reachable,
          ),
          syncActivityProvider.overrideWith((_) => const Stream.empty()),
          outboxSyncActivityProvider.overrideWith((_) => const Stream.empty()),
          permissionStateProvider.overrideWithBuild(
            (_, _) =>
                PermissionSnapshot(isLoaded: true, permissions: permissions),
          ),
        ],
        child: const MaterialApp(home: PaymentDocumentsScreen()),
      ),
    );
    Future<void> waitFor(String what, bool Function() ready) async {
      final elapsed = Stopwatch()..start();
      while (!ready()) {
        if (elapsed.elapsed.inSeconds >= 8) fail('Не дождались: $what');
        await tester.pump(const Duration(milliseconds: 25));
      }
      await tester.pump(const Duration(milliseconds: 350));
    }

    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pump(const Duration(milliseconds: 350));
    }

    await waitFor(
      'ПД первого дома',
      () => find.textContaining('DOC-OLD').evaluate().isNotEmpty,
    );
    await tap(find.byTooltip('Создать платёжный документ'));
    await tap(find.text('Выберите дом'));
    await waitFor('справочник', () => find.text(active).evaluate().isNotEmpty);
    expect(find.text(archived), findsNothing);
    await tester.enterText(
      find.descendant(
        of: find.byType(HouseSelectionDialog),
        matching: find.byType(TextField),
      ),
      active,
    );
    await waitFor('поиск по адресу', () => matches.isNotEmpty);
    for (final page in matches) {
      expect(page.balance, 'exclude');
      expect(page.ids, [home]);
    }
    // Такой же адрес есть в поле поиска. Нажимаем именно на найденный дом.
    final row = find.byWidgetPredicate(
      (w) => w is Text && w.semanticsLabel == active,
    );
    await waitFor('результат поиска', () => row.evaluate().isNotEmpty);
    await tap(row);
    final picker = find.byType(DropdownButtonFormField<int>);
    await waitFor('выбор ЛС', () => picker.evaluate().isNotEmpty);
    await tap(picker);
    await tap(find.textContaining('DOC-NEW').last);
    await tap(find.text('Создать'));
    await waitFor('создание ПД', () => submitted.isNotEmpty);
    final saved = await api.get('/payment-documents/${submitted.single}');
    expect(saved.data['account_id'], account);
    final result = await api.get('/payment-documents/locations');
    final counts = {
      for (final row in result.data as List) row['id']: row['docs_count'],
    };
    expect(counts, {number('HOUSE'): 1, home: 1});
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
