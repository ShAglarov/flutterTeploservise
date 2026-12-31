// Launched by tests/test_flutter_incident_realtime.py on an isolated database.
import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/incident_list_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/incident_service.dart';
import 'package:teploservice_flutter/services/location_service.dart';
import 'package:teploservice_flutter/widgets/paged_house_list.dart';
import 'package:teploservice_flutter/services/offline_cache_interceptor.dart';
import 'package:teploservice_flutter/services/offline_cache_store.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/request_priority.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/constants.dart';

import 'peer_device_database.dart';

class _LoopbackBinding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

class _Device extends DeviceIdService {
  _Device(super.storage, this.id);
  final String id;

  @override
  Future<String> getDeviceId() async => id;

  @override
  Future<DeviceInfoData> getDeviceInfo() async => DeviceInfoData(
    deviceType: id == 'reader' ? 'Phone' : 'Desktop',
    deviceOs: id == 'reader' ? 'iOS' : 'Windows',
    deviceModel: 'Test',
    deviceModelId: id,
  );
}

class _Rights extends PermissionStateNotifier {
  @override
  PermissionSnapshot build() => const PermissionSnapshot(
    isLoaded: true,
    permissions: {
      PermissionKey.incidentRead: true,
      PermissionKey.savedLocationRead: true,
      PermissionKey.boilerHouseRead: true,
      PermissionKey.accountRead: true,
    },
  );
}

void main() {
  final binding = _LoopbackBinding();
  testWidgets('Возобновление и импорт ГИС обновляют активные инциденты УК во втором сеансе', (tester) async {
    final env = Platform.environment;
    final port = int.parse(env['TEPLO_TEST_PORT']!);
    final boiler = int.parse(env['TEPLO_TEST_BOILER']!);
    AppConstants.baseUrl = 'http://127.0.0.1:$port/api/v1';
    AppConstants.wsBaseUrl = 'ws://127.0.0.1:$port/api/v1/sync/ws';
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({AppConstants.accessTokenKey: env['TEPLO_TEST_READER']!});
    await TenantService.setOrganization(
      int.parse(env['TEPLO_TEST_ORG']!),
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
    Dio client(String device) => Dio(
      BaseOptions(
        baseUrl: AppConstants.baseUrl,
        headers: {'Authorization': 'Bearer ${env['TEPLO_TEST_${device.toUpperCase()}']!}'},
        queryParameters: {'device_id': device},
      ),
    );
    final reader = client('reader');
    final writer = client('writer');
    final office = env['TEPLO_TEST_OFFICE'] == '1';
    final grants = office ? (await reader.get('/permissions/me')).data as Map : null;
    if (office) {
      expect(grants!['role'], 'OFFICE_WORKER');
      expect(grants['permissions']['incident.read'], isTrue);
      expect(grants['permissions']['incident.update'], isFalse);
    }
    final storage = SecureStorageService();
    final device = _Device(storage, 'reader');
    final writerDb = PeerDeviceDatabase();
    final incidents = IncidentService(writer, SyncRepository(writerDb), _Device(storage, 'writer'));
    final transport = RealtimeTransport(() => TenantService.currentOrganizationId);
    final service = RealtimeService(storage, device, transport: transport);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(reader),
        databaseProvider.overrideWithValue(db),
        realtimeTransportProvider.overrideWithValue(transport),
        realtimeServiceProvider.overrideWithValue(service),
        secureStorageServiceProvider.overrideWithValue(storage),
        deviceIdServiceProvider.overrideWithValue(device),
        currentUserIdProvider.overrideWithValue(int.parse(env['TEPLO_TEST_USER']!)),
        if (grants == null)
          permissionStateProvider.overrideWith(_Rights.new)
        else
          permissionStateProvider.overrideWithBuild((_, _) => PermissionSnapshot(
            isLoaded: true,
            permissions: Map<String, bool>.from(grants['permissions'] as Map),
          )),
      ],
    );
    reader.httpClientAdapter = RealtimeAdapter(reader.httpClientAdapter, transport,
        priority: container.read(requestPriorityProvider));
    final cache = container.read(offlineCacheStoreProvider);
    final sync = container.read(dataSyncServiceProvider);
    var uncertain = false;
    reader.interceptors.add(OfflineCacheInterceptor(() => cache, () => !service.isConnected,
        isUncertain: () => uncertain));
    final initial = Completer<void>();
    var incidentChanges = 0;
    var directoryChanges = 0;
    Completer<void>? holdHouseAck;
    final preview = Completer<void>();
    transport.bind((scopes, {required recovery, required entityIds, required actionHead}) async {
      await sync.applyCommittedScopes(
        scopes,
        recovery: recovery,
        entityIds: entityIds,
        actionHead: actionHead,
      );
      if (scopes.contains('account') && !initial.isCompleted) {
        initial.complete();
      }
      if (scopes.contains('incident')) incidentChanges++;
      if (scopes.contains('saved_location')) {
        directoryChanges++;
        if (holdHouseAck != null) await holdHouseAck!.future;
      }
    }, onPriority: (scopes, ids, active) async {
      await sync.refreshPriority(scopes, ids, active);
      if (scopes.contains('incident') && !preview.isCompleted) preview.complete();
    });

    try {
      await sync.start();
      for (final section in ['accounts', 'account_phones']) {
        await cache.saveRevision(section, {'count': 0, 'watermark': 'old'});
      }
      await service.connect();
      await initial.future.timeout(const Duration(seconds: 10));
      if (env['TEPLO_TEST_DIRECTORY'] == '1') {
        expect(grants!['permissions']['saved_location.read'], isTrue);
        expect(grants['permissions']['saved_location.delete'], isFalse);
        final gate = Completer<void>();
        addTearDown(() {
          if (!gate.isCompleted) gate.complete();
        });
        await _officeDirectory(tester, container, writer, () => uncertain = true, service,
            () => directoryChanges, () => holdHouseAck = gate, preview, gate, () => incidentChanges);
        return;
      }
      final account = env['TEPLO_TEST_ACCOUNT']!;
      expect(await cache.getRecord('account', account), isNotNull);
      // A device that has opened the payments tab retains a partial cache.
      final doc = env['TEPLO_TEST_DOC']!;
      await reader.get('/payment-documents/', queryParameters: {'account_id': account});
      expect(await cache.getRecord('payment_document', doc), isNotNull);
      final downloads = <String>[];
      final archiveStarted = Completer<void>();
      final releaseArchive = Completer<void>();
      var holdNextArchive = false;
      reader.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            final query = options.uri.queryParameters;
            final archive = OfflineCacheInterceptor.normalizePath(options) == '/payment-documents' &&
                query['account_id'] != account;
            if (archive && holdNextArchive) {
              holdNextArchive = false;
              archiveStarted.complete();
              await releaseArchive.future;
            } else if (archive || query['section'] == 'payment_documents') {
              downloads.add(options.path);
            }
            handler.next(options);
          },
        ),
      );
      Future<void> waitFor(int count, String expectedTitle) async {
        final timer = Stopwatch()..start();
        while (find.textContaining(expectedTitle).evaluate().isEmpty || incidentChanges < count) {
          expect(downloads, isEmpty);
          if (timer.elapsed > const Duration(seconds: 5)) {
            fail('Вторая сессия не показала «$expectedTitle» за 5 секунд');
          }
          await tester.pump(const Duration(milliseconds: 20));
        }
      }

      // Use the journal itself. A row in Drift alone does not establish that
      // the active segment in a management-only organization displays it.
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Future<void> openJournal() => tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: IncidentListScreen()),
        ),
      );
      final closedId = int.parse(env['TEPLO_TEST_CLOSED']!);
      final card = find.byKey(ValueKey('incident_card_$closedId'));
      await openJournal();
      await waitFor(0, 'Заверш. 1');
      expect(container.read(incidentFilterProvider).quickFilter, IncidentQuickFilter.active);
      expect(container.read(currentOrganizationFunctionProvider), OrganizationFunction.uk);
      expect(card, findsNothing);
      final original = container.read(allIncidentsProvider).requireValue.single;
      expect(original.id, closedId);
      expect(original.isClosedInApp, isTrue);
      expect(original.boilerHouseId, isNull);
      expect(original.gisAppealStatus, 'В работе');

      if (office) {
        final beforeCreate = incidentChanges;
        final createTimer = Stopwatch()..start();
        final created = await writer.post(
          '/incidents/',
          data: {
            'boiler_house_id': boiler,
            'title': 'Обычный инцидент',
            'created_at': DateTime.now().toUtc().add(const Duration(seconds: 45)).toIso8601String(),
            'start_explicit': false,
          },
        );
        expect(created.data['is_scheduled'], isFalse);
        final id = created.data['id'] as int;
        await waitFor(beforeCreate + 1, 'Обычный инцидент');
        stdout.writeln('Office journal created in ${createTimer.elapsedMilliseconds} ms');
        expect(container.read(filteredIncidentsProvider).requireValue.single.id, id);
        final beforeClose = incidentChanges;
        final elapsed = Stopwatch()..start();
        await incidents.updateIncident(
          id,
          IncidentUpdate(
            id: id,
            status: IncidentStatus.resolved,
            resolvedAt: DateTime.now().toUtc().toIso8601String(),
          ),
          ifUnmodifiedSince: created.data['updated_at'] as String?,
        );
        await waitFor(beforeClose + 1, 'Заверш. 2');
        expect(find.byKey(ValueKey('incident_card_$id')), findsNothing);
        expect(container.read(filteredIncidentsProvider).requireValue, isEmpty);
        expect(container.read(allIncidentsProvider).requireValue.singleWhere((r) => r.id == id).isClosedInApp, isTrue);
        stdout.writeln('Office journal closed in ${elapsed.elapsedMilliseconds} ms');

        final beforeResume = incidentChanges;
        final closed = await incidents.getIncident(id);
        final resumed = await incidents.resumeIncident(id, ifUnmodifiedSince: closed.updatedAt);
        await waitFor(beforeResume + 1, 'Обычный инцидент');
        expect(container.read(filteredIncidentsProvider).requireValue.single.id, id);
        service.disconnect();
        expect(service.isConnected, isFalse);
        final stalled = incidentChanges;
        await incidents.updateIncident(
          id,
          IncidentUpdate(
            id: id,
            status: IncidentStatus.resolved,
            resolvedAt: DateTime.now().toUtc().toIso8601String(),
          ),
          ifUnmodifiedSince: resumed.updatedAt,
        );
        await tester.pump(const Duration(milliseconds: 160));
        expect(container.read(filteredIncidentsProvider).requireValue.single.id, id);
        final viaPush = Stopwatch()..start();
        await sync.refreshNotifiedIncident(id, current: () => true);
        await waitFor(stalled, 'Заверш. 2');
        expect(service.isConnected, isFalse);
        expect(container.read(filteredIncidentsProvider).requireValue, isEmpty);
        stdout.writeln('Office journal catch-up after foreground signal in ${viaPush.elapsedMilliseconds} ms');
        await service.nudgedReconnect(reason: 'incident_push');
        await waitFor(stalled + 1, 'Заверш. 2');
        expect(container.read(incidentFilterProvider).quickFilter, IncidentQuickFilter.active);
        expect(container.read(filteredIncidentsProvider).requireValue, isEmpty);
        expect(container.read(allIncidentsProvider).requireValue, hasLength(2));
        return;
      }

      for (final reconnect in [false, true]) {
        final before = incidentChanges;
        if (reconnect) {
          service.disconnect();
          await tester.pumpWidget(const SizedBox.shrink());
        }
        final previous = await incidents.getIncident(closedId);
        Future<void>? financialRefresh;
        late final IncidentResponse resumed;
        try {
          if (!reconnect) {
            await cache.markWarmed('payment_documents');
            holdNextArchive = true;
            financialRefresh = sync.applyCommittedScopes({'payment_document'}, recovery: false);
            await archiveStarted.future.timeout(const Duration(seconds: 5));
          }
          resumed = await incidents.resumeIncident(closedId, ifUnmodifiedSince: previous.updatedAt);
          expect(resumed.status, IncidentStatus.open);
          if (reconnect) {
            await openJournal();
            expect(card, findsNothing);
            await service.nudgedReconnect(reason: 'short_mobile_resume');
          } else {
            // The active card must render while the payment request is still
            // blocked. A combined journal page can finish later.
            await waitFor(before, 'Активные 1');
            expect(card, findsOneWidget);
          }
        } finally {
          if (!releaseArchive.isCompleted) releaseArchive.complete();
          await financialRefresh;
        }
        await waitFor(before + 1, 'Активные 1');
        expect(card, findsOneWidget);
        final active = container.read(filteredIncidentsProvider).requireValue.single;
        expect(active.id, closedId);
        expect(active.status, IncidentStatus.open);
        expect(active.resolvedAt, isNull);

        final beforeClose = incidentChanges;
        await incidents.updateIncident(
          closedId,
          IncidentUpdate(
            id: closedId,
            status: IncidentStatus.resolved,
            resolvedAt: DateTime.now().toUtc().toIso8601String(),
          ),
          ifUnmodifiedSince: resumed.updatedAt,
        );
        await waitFor(beforeClose + 1, 'Заверш. 1');
        expect(card, findsNothing);
      }

      final beforeImport = incidentChanges;
      final imported = await writer.post(
        '/gis/import/appeals',
        queryParameters: {'boiler_house_id': boiler},
        data: FormData.fromMap({'file': await MultipartFile.fromFile(env['TEPLO_TEST_FILE']!)}),
      );
      expect(imported.data['created'], 1);
      expect(imported.data['accounts_enriched'], 1);
      await waitFor(beforeImport + 1, 'Проверка отопления');
      expect((await cache.getRecord('account', account))?['email'], 'qa@example.org');
      final beforeCreate = incidentChanges;
      final created = await writer.post(
        '/incidents/',
        data: {'boiler_house_id': boiler, 'title': 'Следующий инцидент'},
      );
      final id = created.data['id'];
      for (final title in ['Первая правка', 'Вторая правка']) {
        await writer.put('/incidents/$id', data: {'title': title});
      }
      await waitFor(beforeCreate + 1, 'Вторая правка');
      final rows = container.read(filteredIncidentsProvider).requireValue;
      expect(rows, hasLength(2));
      expect(rows.singleWhere((row) => row.id == id).title, 'Вторая правка');
      // The reader must recover edits made while its socket is gone, without
      // a user refreshing the journal or opening another screen.
      service.disconnect();
      expect(service.isConnected, isFalse);
      await writer.put('/incidents/$id', data: {'title': 'Во время разрыва'});
      final beforeReconnect = incidentChanges;
      await service.nudgedReconnect(reason: 'short_mobile_resume');
      await waitFor(beforeReconnect + 1, 'Во время разрыва');
      await service.nudgedReconnect(reason: 'short_mobile_resume');
      expect(service.isConnected, isTrue);
      expect(container.read(filteredIncidentsProvider).requireValue, hasLength(2));
      expect(downloads, isEmpty);
      expect(await cache.getRecord('payment_document', doc), isNotNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      service.dispose();
      container.dispose();
      reader.close();
      writer.close();
      await writerDb.close();
      await db.close();
    }
  });
}

Future<void> _officeDirectory(
  WidgetTester tester, ProviderContainer container, Dio writer, VoidCallback deferProbe,
  RealtimeService service, int Function() changes,
  VoidCallback blockAck, Completer<void> preview, Completer<void> gate, int Function() incidents,
) async {
  final locations = container.read(locationServiceProvider);
  await locations.refreshMapLocations();
  expect((await locations.directoryCounts())?.activeCount, 5001);
  // With the first reachability probe outstanding, Drift has one geocoded
  // point. It cannot answer a query for the entire house directory.
  deferProbe();
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Future<void> open(String query) => tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              PagedHouseList(
                boilerHouseId: null,
                query: query,
                itemBuilder: (_, house) => Text(house.name),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Future<void> waitFor(String name, {bool exact = false}) async {
    final elapsed = Stopwatch()..start();
    final target = exact ? find.text(name) : find.textContaining(name);
    while (target.evaluate().isEmpty) {
      if (elapsed.elapsed > const Duration(seconds: 6)) {
        fail('Каталог офисного сотрудника не показал «$name»');
      }
      await tester.pump(const Duration(milliseconds: 25));
    }
  }

  await open('');
  await waitFor('Архивный дом');
  await open('111');
  await waitFor('Архивный дом 111', exact: true);
  expect(find.text('111'), findsNothing);
  expect(service.isConnected, isTrue);
  // A freshly installed cache skipped this path. An existing office profile
  // can have >100 pages of contacts to fetch before it is usable offline.
  final cache = container.read(offlineCacheStoreProvider);
  const directory = OfflineCollections.whatsappDirectory;
  await cache.saveRevision(directory, {'count': 0, 'watermark': 'prior'});
  final entered = Completer<void>();
  final release = Completer<void>();
  addTearDown(() {
    if (!release.isCompleted) release.complete();
  });
  container.read(dioProvider).interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) async {
      if (options.queryParameters['section'] == directory) {
        if (!entered.isCompleted) entered.complete();
        await release.future;
      }
      handler.next(options);
    },
  ));
  final beforeCreate = changes();
  blockAck();
  final elapsed = Stopwatch()..start();
  final result = await writer.post(
    '/locations/',
    queryParameters: {'allow_unassigned': true},
    data: {'name': '111', 'latitude': 42.976, 'longitude': 47.487},
  );
  final id = result.data['id'] as int;
  await waitFor('111', exact: true);
  expect(find.text('111'), findsOneWidget);
  expect(changes(), greaterThan(beforeCreate));
  stdout.writeln('Office directory updated in ${elapsed.elapsedMilliseconds} ms');
  expect((await locations.directoryCounts())?.activeCount, 5002);
  expect((await locations.getSavedLocation(id, requireServer: true)).name, '111');
  var deletes = 0;
  container.read(dioProvider).interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    if (options.method == 'DELETE') deletes++;
    handler.next(options);
  }));
  await expectLater(locations.deleteSavedLocation(id),
      throwsA(isA<DioException>().having((e) => e.response?.statusCode, 'status', 403)));
  expect(deletes, 0);
  expect((await locations.getSavedLocation(id, requireServer: true)).name, '111');

  await entered.future.timeout(const Duration(seconds: 8));
  final beforeIncident = incidents();
  elapsed.reset();
  final incident = await writer.post('/incidents/', data: {
    'title': 'Осмотр нового дома', 'affected_house_ids': [id], 'start_explicit': false,
  });
  final incidentId = incident.data['id'] as int;
  final db = container.read(databaseProvider);
  while (await (db.select(db.incidents)..where((t) => t.backendId.equals(incidentId))).getSingleOrNull() == null) {
    if (elapsed.elapsed > const Duration(seconds: 5)) fail('Контакты заблокировали следующий инцидент');
    await tester.pump(const Duration(milliseconds: 20));
  }
  await preview.future.timeout(const Duration(seconds: 3));
  expect(incidents(), beforeIncident, reason: 'Приоритетное чтение не должно подтверждать страницу');
  stdout.writeln('Office incident during contacts download with ACK held in ${elapsed.elapsedMilliseconds} ms');
  gate.complete();
  for (var n = 0; incidents() == beforeIncident; n++) {
    if (n > 250) fail('После приоритетного чтения пропущена обычная страница журнала');
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(find.text('111'), findsOneWidget);
  release.complete();
  for (var n = 0; await cache.countServerRecords(directory) == 0; n++) {
    if (n > 250) fail('Фоновая загрузка справочника не завершилась');
    await tester.pump(const Duration(milliseconds: 20));
  }

  Future<void> rename(String name) async {
    await writer.put('/locations/$id', data: {'name': name, 'latitude': 42.976, 'longitude': 47.487});
  }
  final beforeRename = changes();
  elapsed.reset();
  await rename('111 корпус 1');
  await waitFor('111 корпус 1', exact: true);
  expect(changes(), greaterThan(beforeRename));
  expect(find.text('111'), findsNothing);
  stdout.writeln('Office directory renamed in ${elapsed.elapsedMilliseconds} ms');

  // The reader misses intermediate edits. Without leaving the search it must
  // recover the current address exactly once, with the older results intact.
  service.disconnect();
  final beforeReconnect = changes();
  await rename('111 корпус 2');
  await rename('111 корпус 3');
  expect(service.isConnected, isFalse);
  expect(find.text('111 корпус 3'), findsNothing);
  elapsed.reset();
  await service.nudgedReconnect(reason: 'short_mobile_resume');
  await waitFor('111 корпус 3', exact: true);
  expect(changes(), greaterThan(beforeReconnect));
  expect(find.text('111 корпус 1'), findsNothing);
  expect(find.text('111 корпус 2'), findsNothing);
  expect(find.text('111 корпус 3'), findsOneWidget);
  stdout.writeln('Office directory caught up in ${elapsed.elapsedMilliseconds} ms');

  await writer.delete('/incidents/$incidentId');
  final beforeDelete = changes();
  elapsed.reset();
  await writer.delete('/locations/$id');
  while (changes() == beforeDelete || find.text('111 корпус 3').evaluate().isNotEmpty ||
      find.text('Архивный дом 111').evaluate().isEmpty) {
    if (elapsed.elapsed > const Duration(seconds: 6)) fail('Удаление дома не дошло до открытого поиска');
    await tester.pump(const Duration(milliseconds: 25));
  }
  stdout.writeln('Office directory deleted in ${elapsed.elapsedMilliseconds} ms');
  expect((await locations.directoryCounts())?.activeCount, 5001);
  expect(find.text('Архивный дом 111'), findsOneWidget);
  await open('');
  await waitFor('Архивный дом');
  await tester.pumpWidget(const SizedBox.shrink());
}
