import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/database/database.dart';
import 'package:teploservice_flutter/database/offline_identity.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/chat_providers.dart';
import 'package:teploservice_flutter/providers/cached_tile_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/incident_identity.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/offline_edit_permission.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/repositories/offline_outbox_repository.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/incident_chat_screen.dart';
import 'package:teploservice_flutter/screens/incident_detail_screen.dart';
import 'package:teploservice_flutter/screens/incident_list_screen.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/background_process_gate.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/device_id_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/outbox_sync_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/queue_authorization.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/reconnect_sync.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/secure_storage_service.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/offline_write.dart';
import 'package:teploservice_flutter/widgets/house_detail/house_incidents_card.dart';
import 'package:teploservice_flutter/widgets/house_incident_form_dialog.dart';
import 'package:teploservice_flutter/widgets/incident_detail/incident_chat_card.dart';
import 'package:teploservice_flutter/widgets/sync_center_sheet.dart';

import 'offline/fake_adapter.dart';

const _house = 'Пробная, 2';
const _title = 'Инцидент по дому: $_house';
const _text = 'Нужен осмотр';
const _draft = 'Незавершённое уточнение';
const _fixed = 'Осмотр на втором этаже';
const _caption = 'Акт осмотра';
final _bytes = Uint8List.fromList([37, 80, 68, 70, 10]);
const _parent = '/api/v1/incidents/';
const _comments = '${_parent}500/comments/';
const _file = '${_comments}with-attachment';

class _Rights extends PermissionStateNotifier {
  PermissionSnapshot _grants({bool create = true, bool post = true}) =>
      PermissionSnapshot(
        isLoaded: true,
        permissions: {
          PermissionKey.savedLocationRead: true,
          PermissionKey.incidentRead: true,
          PermissionKey.incidentCreate: create,
          PermissionKey.incidentCommentRead: true,
          PermissionKey.incidentCommentCreate: post,
        },
      );

  @override
  PermissionSnapshot build() => _grants();

  void grant({bool create = true, bool post = true}) {
    state = _grants(create: create, post: post);
  }
}

class _Network extends Notifier<bool> {
  @override
  bool build() => false;

  void connect() => state = true;
}

final _online = NotifierProvider<_Network, bool>(_Network.new);

class _Device extends Fake implements DeviceIdService {
  @override
  Future<String> getDeviceId() async => 'test-device';
}

class _Socket extends RealtimeService {
  _Socket(_Device device) : super(SecureStorageService(), device);

  final input = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  final received = <String>[];

  @override
  Stream<Map<String, dynamic>> get messages => input.stream;

  @override
  Future<void> connect() async {}

  @override
  void ackMessage(String? msgId) => received.add(msgId!);
}

class _Schedule extends Fake implements IncidentScheduleManager {}

class _NetworkProbe extends ServerReachabilityNotifier {
  @override
  ServerReachability build() => ServerReachability.reachable;
  @override
  Future<bool> probeNow({bool force = false}) async => false;
}

class _Presence extends UsersNotifier {
  @override
  UsersState build() => UsersState();
}

class _Flow {
  _Flow(this.t);
  final WidgetTester t;
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  late final repo = SyncRepository(db);
  DateTime now = DateTime.utc(2026, 12, 30, 9);
  late final outbox = OfflineOutboxRepository(db, clock: () => now);
  final nav = GlobalKey<NavigatorState>();
  final device = _Device();
  late final socket = _Socket(device);
  final server = FakeAdapter();
  late final dio = fakeDio(server);
  final gate = BackgroundProcessGate(initialMode: BackgroundProcessMode.active);
  late final ProviderContainer c;
  late final int temp;
  late final int localComment;
  late final PendingChangeDb create;
  late final PendingChangeDb text;
  late final OfflineOutboxDb attachment;
  final history = <Map<String, dynamic>>[];
  final responses = <(Response, ResponseInterceptorHandler)>[];

  Map<String, dynamic> get parent => {
    'id': 500,
    'title': _title,
    'status': 'open',
    'affected_house_ids': [8],
    'local_uuid': SyncRepository.decodePayload(create)['local_uuid'],
    'created_at': '2026-12-30T08:00:00Z',
  };

  Map<String, dynamic> comment(RequestOptions request, {bool file = false}) {
    final data = request.data;
    final fields = data is FormData
        ? Map.fromEntries(data.fields)
        : data as Map;
    return {
      'id': file ? 78 : 77,
      'incident_id': 500,
      'text': fields['text'],
      'user_id': 7,
      'client_message_id': fields['client_message_id'],
      'created_at': file ? '2026-12-30T09:00:01Z' : '2026-12-30T09:00:00Z',
      if (file) ...{
        'attachment_url': '${_comments}78/attachment',
        'attachment_name': 'act.pdf',
        'attachment_content_type': 'application/pdf',
      },
    };
  }

  _Rights get rights => c.read(permissionStateProvider.notifier) as _Rights;

  Iterable<RequestOptions> get writes => server.requests.where(
    (r) =>
        r.method == 'POST' && {_parent, _comments, _file}.contains(r.uri.path),
  );

  Future<void> settle() async {
    // The map and the send indicator may continue animating.
    await t.pump();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> tap(Finder target) async {
    expect(target, findsOneWidget);
    await t.ensureVisible(target);
    await settle();
    await t.tap(target);
    await settle();
  }

  Future<void> start({bool canCreate = true}) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1250, 1150);
    addTearDown(t.view.reset);
    final tiles =
        CachedTileProviderManager.instance.tileProvider as CachedTileProvider;
    final blank = InterceptorsWrapper(
      onRequest: (req, handler) {
        handler.resolve(
          Response<List<int>>(
            requestOptions: req,
            data: TileProvider.transparentImage,
            statusCode: 200,
          ),
        );
      },
    );
    tiles.dio.interceptors.add(blank);
    addTearDown(() => tiles.dio.interceptors.remove(blank));
    bool connected() => c.read(_online);
    c = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        syncRepositoryProvider.overrideWithValue(repo),
        offlineOutboxRepositoryProvider.overrideWithValue(outbox),
        dioProvider.overrideWithValue(dio),
        deviceIdServiceProvider.overrideWithValue(device),
        realtimeServiceProvider.overrideWithValue(socket),
        permissionStateProvider.overrideWith(_Rights.new),
        currentOrganizationProvider.overrideWithBuild((_, _) => 10),
        currentOrganizationFunctionProvider.overrideWithBuild(
          (_, _) => OrganizationFunction.uk,
        ),
        offlineIdentityProvider.overrideWithBuild(
          (_, _) => (org: 10, user: 7, suffix: '_u7', folder: 'f02'),
        ),
        outboxActorScopeProvider.overrideWithValue(
          const OutboxActorScope(organizationId: 10, userId: 7),
        ),
        isOfflineProvider.overrideWith((ref) => !ref.watch(_online)),
        serverReachabilityProvider.overrideWith(_NetworkProbe.new),
        effectiveConnectionStatusProvider.overrideWith(
          (ref) => ref.watch(_online)
              ? ConnectionStatus.online
              : ConnectionStatus.offline,
        ),
        canEditOfflineProvider.overrideWithValue(true),
        canReadOfflineProvider.overrideWithValue(true),
        queueAuthorizationProvider.overrideWithValue(
          QueueAuthorization(
            gate: gate,
            isCurrent: connected,
            verified: connected,
            refresh: () async => connected(),
          ),
        ),
        currentUserIdProvider.overrideWithValue(7),
        currentUserProvider.overrideWithValue(const AsyncLoading()),
        usersProvider.overrideWithValue(const AsyncData([])),
        usersMapProvider.overrideWithValue(const AsyncData({})),
        usersWithPresenceProvider.overrideWith(_Presence.new),
        incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
        resolvedMapTileSourceProvider.overrideWithValue(
          const MapTileConfig(
            urlTemplate: 'https://example.invalid/{z}/{x}/{y}.png',
          ),
        ),
      ],
    );
    addTearDown(() async {
      if (!disposed) c.dispose();
      await socket.input.close();
      socket.dispose();
      gate.dispose();
      dio.close();
      await db.close();
    });
    rights.grant(create: canCreate);
    server.on(
      'GET',
      '/api/v1/chat/unread-counts',
      (_) => const FakeReply(200, []),
    );
    server.on('GET', '/api/v1/action-logs/', (_) => const FakeReply(200, []));
    server.on(
      'GET',
      '${_parent}500/attachments',
      (_) => const FakeReply(200, []),
    );
    server.on(
      'GET',
      '${_parent}500/attachments/',
      (_) => const FakeReply(200, []),
    );
    server.on(
      'POST',
      '${_parent}500/chat/mark-read',
      (_) => const FakeReply(200, {}),
    );
    server.on('GET', '${_parent}500', (_) => FakeReply(200, parent));
    server.on(
      'GET',
      _parent,
      (_) => FakeReply(200, writes.isEmpty ? [] : [parent]),
    );
    server.on(
      'GET',
      '/api/v1/locations/count',
      (_) => const FakeReply(200, {'count': 1}),
    );
    server.on(
      'GET',
      '/api/v1/locations/',
      (_) => const FakeReply(200, [
        {
          'id': 8,
          'name': _house,
          'latitude': 42.98,
          'longitude': 47.45,
          'created_at': '2026-01-01',
          'gis_house_kind': 'MKD',
        },
      ]),
    );
    server.on('GET', _comments, (_) => FakeReply(200, [...history]));
    server.on('POST', _parent, (_) => FakeReply(201, parent));
    server.on('POST', _comments, (r) => FakeReply(201, comment(r)));
    server.on('POST', _file, (r) => FakeReply(201, comment(r, file: true)));
    await repo.upsertSavedLocations([
      SavedLocationResponse(
        id: 8,
        name: _house,
        latitude: 42.98,
        longitude: 47.45,
        createdAt: '2026-01-01',
        gisHouseKind: 'MKD',
      ),
    ]);
    await c.read(dataSyncServiceProvider).start();
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(navigatorKey: nav, home: const MapScreen()),
      ),
    );
    await settle();
    expect(c.read(mapDataProvider).locations.single.id, 8);
    await tap(find.text(_house).first);
    expect(find.byType(HouseIncidentsCard), findsOneWidget);
  }

  Future<void> openCard() async {
    await tap(find.byTooltip('Создать инцидент').first);
    expect(find.byType(HouseIncidentFormDialog), findsOneWidget);
    await tap(find.text('Сохранить'));
    expect(find.byType(HouseIncidentFormDialog), findsNothing);
    expect(find.text(offlineSavedMessage), findsOneWidget);
    create = (await repo.getPendingChanges()).single;
    expect(create.entityType, 'incident');
    temp = create.entityId!;
    expect(temp, isNegative);
    expect((await db.select(db.incidents).getSingle()).localPendingAck, isTrue);
    expect(c.read(mapDataProvider).incidents.single.id, temp);
    expect(c.read(allIncidentsProvider).requireValue.single.affectedHouseIds, [
      8,
    ]);
    expect(writes, isEmpty);
    await tap(find.text('Открыть в журнале инцидентов'));
    expect(
      t.widget<IncidentListScreen>(find.byType(IncidentListScreen)).locationId,
      8,
    );
    await tap(find.text(_title).first);
    expect(
      t
          .widget<IncidentDetailScreen>(find.byType(IncidentDetailScreen))
          .incidentId,
      temp,
    );
    expect(
      t.widget<IncidentChatCard>(find.byType(IncidentChatCard)).incidentId,
      temp,
    );
  }

  Finder get card => find.byType(IncidentChatCard);
  Finder get inCard =>
      find.descendant(of: card, matching: find.byType(TextField));
  Finder get inFull => find.byKey(const Key('chat_message_input'));

  Future<void> openFull() async {
    await tap(find.descendant(of: card, matching: find.text('Открыть')));
    expect(find.byType(IncidentChatScreen), findsOneWidget);
  }

  Future<void> sendText() async {
    await t.ensureVisible(inCard);
    await t.enterText(inCard, _text);
    await settle();
    await openFull();
    expect(t.widget<TextField>(inFull).controller!.text, _text);
    await tap(find.byKey(const Key('chat_send_btn')));
    expect(t.widget<TextField>(inFull).controller!.text, isEmpty);
    text = (await repo.getPendingChanges()).singleWhere(
      (r) => r.entityType == 'incident_comment',
    );
    expect(text.entityId, temp);
    localComment = SyncRepository.decodePayload(text)['temp_comment_id'] as int;
    expect(localComment, isNegative);
    expect(
      (await db.select(db.incidentComments).getSingle()).backendId,
      localComment,
    );
    expect(await outbox.getUnsyncedForOrganization(10, userId: 7), isEmpty);
    expect(find.byKey(const Key('chat_pending_clock_icon')), findsOneWidget);
    expect(writes, isEmpty);
    await t.enterText(inFull, _draft);
    await settle();
  }

  Future<void> sendFile() async {
    const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => [
        {'name': 'act.pdf', 'size': _bytes.length, 'bytes': _bytes},
      ],
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await t.enterText(inFull, _caption);
    await tap(find.byKey(const Key('chat_attach_btn')));
    await tap(find.text('Документ или файл'));
    expect(find.text('act.pdf'), findsOneWidget);
    await tap(find.byKey(const Key('chat_send_btn')));
    attachment = (await outbox.getUnsyncedForOrganization(
      10,
      userId: 7,
    )).single;
    expect(attachment.docId, temp);
    expect(attachment.endpoint, '/incidents/$temp/comments/with-attachment');
    expect(
      (await outbox.blobs.get('chat:${attachment.idempotencyKey}'))?.bytes,
      _bytes,
    );
    expect(find.byKey(const Key('chat_pending_clock_icon')), findsNWidgets(2));
    expect(writes, isEmpty);
    await t.enterText(inFull, _draft);
    await settle();
  }

  Future<void> event(
    int action,
    Map<String, dynamic> data, {
    String entity = 'incident_comment',
    String kind = 'create',
  }) async {
    final token = 'f02-$action-${socket.received.length}';
    socket.input.add({
      'type': 'action_sync',
      'msg_id': token,
      'data': {
        'id': action,
        'entity_type': entity,
        'entity_id': data['id'].toString(),
        'action_type': kind,
        'entity_data': data,
      },
    });
    await settle();
    expect(socket.received.lastOrNull, token);
  }

  Future<void> deliver({required bool eventFirst}) async {
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (r, handler) {
          if (writes.contains(r.requestOptions)) {
            responses.add((r, handler));
          } else {
            handler.next(r);
          }
        },
      ),
    );
    c.read(_online.notifier).connect();
    await settle();
    final done = syncAfterReconnect(
      worker: c.read(syncWorkerProvider),
      sender: c.read(outboxSyncServiceProvider),
      isCurrent: () => c.read(_online),
    );
    await settle();
    for (final (index, path) in [_parent, _comments, _file].indexed) {
      expect(
        writes.map((r) => r.uri.path),
        [_parent, _comments, _file].take(index + 1),
      );
      final (response, handler) = responses.single;
      responses.clear();
      final request = response.requestOptions;
      final key = request.headers['Idempotency-Key'];
      final data = response.data as Map<String, dynamic>;
      if (index == 0) {
        expect(request.data['affected_house_ids'], [8]);
        expect(
          key,
          SyncRepository.decodePayload(create)[SyncRepository.idempotencyField],
        );
      } else {
        expect((await outbox.getById(attachment.id))!.docId, 500);
        expect(data['client_message_id'], key);
        expect(
          key,
          index == 1
              ? SyncRepository.decodePayload(
                  text,
                )[SyncRepository.idempotencyField]
              : attachment.idempotencyKey,
        );
        if (index == 2) {
          final file = (request.data as FormData).files.single.value;
          expect(file.filename, 'act.pdf');
          expect(file.length, _bytes.length);
        }
        history.add(data);
      }
      final entity = index == 0 ? 'incident' : 'incident_comment';
      if (eventFirst) {
        await event(21 + index, data, entity: entity);
        expect(c.read(mapDataProvider).incidents, hasLength(1));
        if (index > 0) {
          final rows = c.read(incidentChatProvider(500)).requireValue;
          expect(
            rows.map((r) => r.text),
            unorderedEquals([_text, _caption]),
            reason: 'WS delivery before HTTP $path',
          );
          expect(
            rows.singleWhere((r) => r.id == data['id']).isPendingLocal,
            isFalse,
          );
        }
      }
      handler.next(response);
      await settle();
      if (!eventFirst) await event(21 + index, data, entity: entity);
      await event(21 + index, data, entity: entity);
      expect(find.textContaining('Инцидент #500'), findsOneWidget);
      expect(t.widget<TextField>(inFull).controller!.text, _draft);
    }
    expect(await done, 3);
    expect(writes, hasLength(3));
    expect(c.read(resolvedIncidentIdProvider(temp)), 500);
    expect((await db.select(db.incidents).getSingle()).backendId, 500);
    final link = await db.select(db.affectedHouses).getSingle();
    expect((link.incidentId, link.savedLocationId), (500, 8));
    expect(await repo.getPendingChanges(), isEmpty);
    expect(await outbox.getUnsyncedForOrganization(10, userId: 7), isEmpty);
    expect(await outbox.blobs.get('chat:${attachment.idempotencyKey}'), isNull);
    final confirmed = await db.select(db.incidentComments).get();
    expect(
      confirmed.map((r) => (r.incidentId, r.backendId)),
      unorderedEquals([(500, 77), (500, 78)]),
    );
    expect(
      confirmed.singleWhere((r) => r.backendId == 78).attachmentName,
      'act.pdf',
    );
    for (final full in [true, false]) {
      final root = full ? find.byType(IncidentChatScreen) : card;
      if (!full) {
        nav.currentState!.pop();
        await settle();
        expect(t.widget<IncidentChatCard>(card).incidentId, 500);
        await t.ensureVisible(inCard);
        await settle();
      }
      expect(
        t.widget<TextField>(full ? inFull : inCard).controller!.text,
        _draft,
      );
      expect(
        find.descendant(of: root, matching: find.text(_text)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: root, matching: find.text(_caption)),
        findsOneWidget,
      );
      expect(find.byKey(const Key('chat_attachment_78')), findsOneWidget);
      final rows = c.read(incidentChatProvider(500)).requireValue;
      expect(rows.map((r) => r.id), unorderedEquals([77, 78]));
      expect(rows.any((r) => r.isPendingLocal || r.isFailedLocal), isFalse);
    }
    // Riverpod pauses hidden routes. Verify their actual state on return.
    nav.currentState!.pop();
    await settle();
    expect(find.byType(IncidentListScreen), findsOneWidget);
    expect(find.text(_title), findsOneWidget);
    expect(c.read(allIncidentsProvider).requireValue.single.id, 500);
    nav.currentState!.pop();
    await settle();
    expect(find.byType(MapScreen), findsOneWidget);
    expect(c.read(mapDataProvider).incidents.single.id, 500);
  }

  Future<void> replay() async {
    c.read(_online.notifier).connect();
    await settle();
    var done = false;
    final delivery = syncAfterReconnect(
      worker: c.read(syncWorkerProvider),
      sender: c.read(outboxSyncServiceProvider),
      isCurrent: () => c.read(_online),
    ).then((_) => done = true);
    await settle();
    expect(done, isTrue, reason: 'transport: ${server.calls}');
    await delivery;
  }

  Future<void> cover() async {
    nav.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: TextField(key: Key('other_page'))),
      ),
    );
    await settle();
    await t.enterText(find.byKey(const Key('other_page')), 'Другая форма');
    await settle();
    expect(c.read(unreadCountsProvider.notifier).isIncidentOpen(500), isFalse);
  }

  int get reads => server.requests
      .where(
        (r) =>
            r.method == 'POST' && r.uri.path == '${_parent}500/chat/mark-read',
      )
      .length;

  Future<void> receiveWhileCovered(int id) async {
    await cover();
    final before = reads;
    final other = {
      'id': id,
      'incident_id': 500,
      'text': 'Уточнение $id',
      'user_id': 19,
      'created_at': '2026-12-30T10:00:00Z',
    };
    history.add(other);
    await event(id, other);
    await event(id, other);
    expect(c.read(unreadCountsProvider)[500], 1);
    expect(reads, before);
    expect(find.text('Другая форма'), findsOneWidget);
    nav.currentState!.pop();
    await settle();
    expect(c.read(unreadCountsProvider)[500] ?? 0, 0);
    expect(reads, before + 1);
    expect(find.text('Уточнение $id'), findsOneWidget);
  }

  bool disposed = false;
  Future<void> close() async {
    await t.pumpWidget(const SizedBox.shrink());
    c.dispose();
    disposed = true;
    await settle();
    await t.pump(const Duration(seconds: 10));
    expect(t.takeException(), isNull);
  }
}

void main() {
  for (final eventFirst in [true, false]) {
    testWidgets(
      'F02. Создание, чат и файл. Первым приходит ${eventFirst ? 'WS' : 'HTTP'}',
      (t) async {
        final flow = _Flow(t);
        await flow.start();
        await flow.openCard();
        await flow.sendText();
        await flow.sendFile();
        await flow.deliver(eventFirst: eventFirst);
        await flow.close();
      },
    );
  }

  testWidgets('F02. Создание из дома без права недоступно', (t) async {
    final flow = _Flow(t);
    await flow.start(canCreate: false);
    expect(find.byTooltip('Создать инцидент'), findsNothing);
    expect(
      t
          .widget<HouseIncidentsCard>(find.byType(HouseIncidentsCard))
          .onCreateIncident,
      isNull,
    );
    expect(await flow.db.select(flow.db.incidents).get(), isEmpty);
    expect(await flow.repo.getPendingChanges(), isEmpty);
    expect(flow.writes, isEmpty);
    await flow.close();
  });

  testWidgets('F02. Отзыв отправки в пути блокирует обе очереди', (t) async {
    final flow = _Flow(t);
    await flow.start();
    await flow.openCard();
    await flow.sendText();
    await flow.sendFile();
    flow.dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (r, handler) {
          if (r.requestOptions.method == 'POST' &&
              r.requestOptions.uri.path == _parent) {
            flow.rights.grant(post: false);
          }
          handler.next(r);
        },
      ),
    );
    await flow.replay();
    expect(flow.writes.map((r) => r.uri.path), [_parent]);
    expect(find.byKey(const Key('chat_send_btn')), findsNothing);
    expect(find.byKey(const Key('chat_attach_btn')), findsNothing);
    expect(find.text('Повторить'), findsNothing);
    final held = (await flow.repo.getPendingChangeById(flow.text.id))!;
    expect((held.syncStatus, held.entityId), ('failed', 500));
    expect(SyncRepository.decodePayload(held)['text'], _text);
    final file = (await flow.outbox.getById(flow.attachment.id))!;
    expect((file.status, file.docId), (OutboxStatus.failedNeedsReview, 500));
    expect(
      (await flow.outbox.blobs.get('chat:${file.idempotencyKey}'))?.bytes,
      _bytes,
    );
    flow.nav.currentState!.pop();
    await flow.settle();
    expect(find.byKey(const Key('chat_card_send_btn')), findsNothing);
    expect(find.byKey(const Key('chat_card_attach_btn')), findsNothing);
    expect(flow.card, findsOneWidget);
    expect(
      find.byKey(const Key('chat_card_failed_error_icon')),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: flow.card, matching: find.text('Повторить')),
      findsNothing,
    );
    expect(
      find.descendant(of: flow.card, matching: find.text('Удалить')),
      findsNothing,
    );
    expect(
      find.text('Повторить'),
      findsNothing,
      reason: 'HTTP: ${flow.server.calls}',
    );
    expect(find.text('Исправить'), findsNothing);
    flow.rights.grant();
    await flow.settle();
    expect(t.widget<TextField>(flow.inCard).controller!.text, _draft);
    expect(flow.writes, hasLength(1));
    await flow.close();
  });

  testWidgets('F02. Отложенная отправка файла по Retry-After без эха WS', (
    t,
  ) async {
    final flow = _Flow(t);
    await flow.start();
    await flow.openCard();
    await flow.sendText();
    await flow.sendFile();
    flow.server.on(
      'POST',
      _file,
      (_) => const FakeReply(409, {'detail': 'busy'}),
    );
    flow.dio.interceptors.add(
      InterceptorsWrapper(
        onError: (e, handler) {
          if (e.requestOptions.uri.path == _file) {
            e.response!.headers.set('Retry-After', '60');
          }
          handler.next(e);
        },
      ),
    );
    final waits = <Duration>[];
    flow.dio.interceptors.add(
      RetryInterceptor(
        dio: flow.dio,
        delayFn: (duration) async => waits.add(duration),
      ),
    );
    await flow.replay();
    expect(flow.writes.map((r) => r.uri.path), [_parent, _comments, _file]);
    final first = flow.writes.last;
    final item = (await flow.outbox.getById(flow.attachment.id))!;
    expect(item.nextRetryAt!.toUtc(), flow.now.add(const Duration(minutes: 1)));
    expect(item.retryCount, 1);
    expect(item.status, OutboxStatus.pending);
    expect(
      (await flow.outbox.blobs.get('chat:${item.idempotencyKey}'))?.bytes,
      _bytes,
    );
    expect(find.byKey(const Key('chat_pending_clock_icon')), findsOneWidget);
    expect(find.text(_caption), findsOneWidget);
    flow.server.on(
      'POST',
      _file,
      (r) => FakeReply(201, flow.comment(r, file: true)),
    );
    flow.now = flow.now.add(const Duration(milliseconds: 59999));
    await flow.replay();
    expect(flow.writes, hasLength(3));
    flow.now = flow.now.add(const Duration(milliseconds: 1));
    await flow.replay();
    expect(waits, isEmpty);
    expect(flow.writes.map((r) => r.uri.path), [
      _parent,
      _comments,
      _file,
      _file,
    ]);
    expect(
      first.headers['Idempotency-Key'],
      flow.writes.last.headers['Idempotency-Key'],
    );
    expect(first.data, isNot(same(flow.writes.last.data)));
    expect(await flow.outbox.blobs.get('chat:${item.idempotencyKey}'), isNull);
    expect(find.byKey(const Key('chat_pending_clock_icon')), findsNothing);
    expect(find.text(_caption), findsOneWidget);
    flow.nav.currentState!.pop();
    await flow.settle();
    expect(find.text(_caption), findsOneWidget);
    expect(t.widget<TextField>(flow.inCard).controller!.text, _draft);
    await flow.close();
  });

  testWidgets(
    'F02. Под чужим маршрутом оба чата невидимы, удаляется только карточка',
    (t) async {
      final flow = _Flow(t);
      await flow.start();
      await flow.openCard();
      await flow.sendText();
      await flow.replay();
      expect(find.textContaining('Инцидент #500'), findsOneWidget);
      await flow.receiveWhileCovered(91);
      expect(t.widget<TextField>(flow.inFull).controller!.text, _draft);
      flow.nav.currentState!.pop();
      await flow.settle();
      await t.ensureVisible(flow.inCard);
      await flow.settle();
      await flow.receiveWhileCovered(92);
      expect(t.widget<TextField>(flow.inCard).controller!.text, _draft);
      await flow.cover();
      for (var i = 0; i < 2; i++) {
        await flow.event(93, {'id': 500}, entity: 'incident', kind: 'delete');
      }
      expect(find.text('Другая форма'), findsOneWidget);
      expect(
        find.byType(IncidentDetailScreen, skipOffstage: false),
        findsNothing,
      );
      flow.nav.currentState!.pop();
      await flow.settle();
      expect(find.byType(IncidentListScreen), findsOneWidget);
      expect(await flow.db.select(flow.db.incidents).get(), isEmpty);
      await flow.close();
    },
  );

  Future<_Flow> rejected(WidgetTester t) async {
    final flow = _Flow(t);
    await flow.start();
    await flow.openCard();
    await flow.sendText();
    flow.server.on(
      'POST',
      _comments,
      (_) => const FakeReply(422, {'detail': 'Уточните этаж'}),
    );
    await flow.replay();
    expect(flow.writes.map((r) => r.uri.path), [_parent, _comments]);
    expect(find.textContaining('Инцидент #500'), findsOneWidget);
    expect(find.byKey(const Key('chat_failed_error_icon')), findsOneWidget);
    expect(find.byKey(const Key('chat_pending_clock_icon')), findsNothing);
    expect(
      (await flow.repo.getPendingChangeById(flow.text.id))!.syncStatus,
      'failed',
    );
    expect(find.text('Исправить'), findsOneWidget);
    return flow;
  }

  for (final mismatch in <String, Object>{
    'incident_id': 501,
    'client_message_id': 'other-message',
    'id': 0,
  }.entries) {
    testWidgets(
      'F02. Чужое подтверждение 2xx (${mismatch.key}) сохраняет команду',
      (t) async {
        final flow = _Flow(t);
        await flow.start();
        await flow.openCard();
        await flow.sendText();
        flow.server.on(
          'POST',
          _comments,
          (r) => FakeReply(201, {
            ...flow.comment(r),
            mismatch.key: mismatch.value,
          }),
        );
        await flow.replay();
        final key = flow.writes.last.headers['Idempotency-Key'];
        expect(key, isNotEmpty);
        final failed = await flow.repo.getPendingChangeById(flow.text.id);
        expect(failed?.syncStatus, 'failed');
        expect(
          SyncRepository.decodePayload(
            failed!,
          )[SyncRepository.idempotencyField],
          key,
        );
        final local = await flow.db
            .select(flow.db.incidentComments)
            .getSingle();
        expect(
          (local.backendId, local.incidentId, local.commentText),
          (flow.localComment, 500, _text),
        );
        expect(find.byKey(const Key('chat_failed_error_icon')), findsOneWidget);
        expect(find.text('Исправить'), findsNothing);
        await flow.replay();
        expect(flow.writes.map((r) => r.uri.path), [_parent, _comments]);
        // Older servers omitted the client key. An explicit replay uses the
        // original body/key and stores that key alongside the confirmation.
        flow.server.on(
          'POST',
          _comments,
          (r) => FakeReply(201, flow.comment(r)..remove('client_message_id')),
        );
        await flow.tap(find.byKey(Key('chat_retry_change_${flow.text.id}')));
        final sent = flow.writes.where((r) => r.uri.path == _comments);
        expect(sent.map((r) => r.headers['Idempotency-Key']), [key, key]);
        expect(sent.map((r) => r.data['text']), [_text, _text]);
        expect(await flow.repo.getPendingChangeById(flow.text.id), isNull);
        final saved = await flow.db
            .select(flow.db.incidentComments)
            .getSingle();
        expect(
          (saved.backendId, saved.incidentId, saved.clientMessageId),
          (77, 500, key),
        );
        expect(find.text(_text), findsOneWidget);
        expect(t.widget<TextField>(flow.inFull).controller!.text, _draft);
        await flow.close();
      },
    );
  }

  testWidgets(
    'F02. Старый повтор после 422 с другим исходом не разрешает правку',
    (t) async {
      final flow = await rejected(t);
      final row = (await flow.repo.getPendingChangeById(flow.text.id))!;
      final stale = flow.c.read(incidentChatProvider(500)).requireValue.single;
      expect(stale.canCorrectLocalText, isTrue);
      // The old application kept payload verbatim when requeuing. Reuse its
      // bytes and change only the attempt metadata that it would write.
      for (final changed in [
        row.copyWith(
          lastAttemptAt: Value(
            row.lastAttemptAt!.add(const Duration(seconds: 1)),
          ),
        ),
        row.copyWith(retryCount: Value(row.retryCount! + 1)),
        row.copyWith(lastError: const Value('Ошибка чтения ответа')),
      ]) {
        expect(SyncRepository.chatDelivery(changed).canCorrect, isFalse);
      }
      await flow.repo.updatePendingStatus(row.id, 'pending', retryCount: 0);
      await flow.repo.updatePendingStatus(row.id, 'syncing');
      await flow.repo.updatePendingStatus(
        row.id,
        'failed',
        retryCount: 1,
        attemptedAt: row.lastAttemptAt,
        lastError: 'Ошибка чтения ответа',
      );
      await flow.settle();
      expect(find.text('Исправить'), findsNothing);
      await expectLater(
        flow.c
            .read(incidentChatProvider(500).notifier)
            .correctRejectedText(stale, _fixed),
        throwsStateError,
      );
      expect(flow.writes.map((r) => r.uri.path), [_parent, _comments]);
      expect(
        (await flow.repo.getPendingChangeById(row.id))!.payload,
        row.payload,
      );
      expect(
        (await flow.db.select(flow.db.incidentComments).getSingle())
            .commentText,
        _text,
      );
      await flow.close();
    },
  );

  testWidgets('F02. Отзыв отправки в открытой правке 422 и возврат права', (
    t,
  ) async {
    final flow = await rejected(t);
    await flow.tap(find.text('Исправить'));
    final editor = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await t.enterText(editor, _fixed);
    await flow.settle();
    flow.rights.grant(post: false);
    await flow.settle();
    expect(editor, findsNothing);
    expect(find.text('Отправить исправление'), findsNothing);
    expect(find.byKey(const Key('chat_send_btn')), findsNothing);
    flow.rights.grant();
    await flow.settle();
    expect(find.text('Отправить исправление'), findsNothing);
    expect(find.text(_fixed), findsNothing);
    await flow.tap(find.text('Закрыть'));
    await flow.tap(find.text('Исправить'));
    expect(t.widget<TextField>(editor).controller!.text, _text);
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Отправить исправление'),
          )
          .onPressed,
      isNull,
    );
    await flow.tap(find.text('Отмена'));
    expect(t.widget<TextField>(flow.inFull).controller!.text, _draft);
    expect(flow.writes, hasLength(2));
    await flow.close();
  });

  testWidgets('F02. После 422 и таймаута повтора текст менять нельзя', (
    t,
  ) async {
    final flow = await rejected(t);
    flow.dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (r, handler) {
          if (r.requestOptions.method == 'POST' &&
              r.requestOptions.uri.path == _comments) {
            handler.reject(
              DioException(
                requestOptions: r.requestOptions,
                type: DioExceptionType.receiveTimeout,
              ),
            );
          } else {
            handler.next(r);
          }
        },
      ),
    );
    flow.server.on('POST', _comments, (r) => FakeReply(201, flow.comment(r)));
    await flow.tap(find.byKey(Key('chat_retry_change_${flow.text.id}')));
    final sent = flow.writes.where((r) => r.uri.path == _comments).toList();
    expect(sent.map((r) => r.data['text']), [_text, _text]);
    expect(
      sent.first.headers['Idempotency-Key'],
      sent.last.headers['Idempotency-Key'],
    );
    final current = (await flow.repo.getPendingChangeById(flow.text.id))!;
    expect(current.syncStatus, 'pending');
    expect(SyncRepository.chatDelivery(current).canCorrect, isFalse);
    expect(find.text('Исправить'), findsNothing);
    expect(find.byKey(const Key('chat_pending_clock_icon')), findsOneWidget);
    expect(t.widget<TextField>(flow.inFull).controller!.text, _draft);
    await flow.close();
  });

  testWidgets('F02. Исправление отклонённого текста', (t) async {
    final flow = await rejected(t);
    flow.nav.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: SyncCenterSheet()),
      ),
    );
    await flow.settle();
    expect(find.text('Сервер отклонил'), findsOneWidget);
    expect(find.text(_text), findsOneWidget);
    flow.nav.currentState!.pop();
    await flow.settle();
    flow.nav.currentState!.pop();
    await flow.settle();
    expect(
      find.byKey(const Key('chat_card_failed_error_icon')),
      findsOneWidget,
    );
    expect(t.widget<TextField>(flow.inCard).controller!.text, _draft);
    await flow.tap(find.text('Исправить'));
    final editor = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    expect(t.widget<TextField>(editor).controller!.text, _text);
    await t.enterText(editor, _fixed);
    await flow.settle();
    flow.server.on('POST', _comments, (r) => FakeReply(201, flow.comment(r)));
    await flow.tap(find.text('Отправить исправление'));
    final sent = flow.writes.where((r) => r.uri.path == _comments).toList();
    expect(sent.map((r) => r.data['text']), [_text, _fixed]);
    expect(
      sent.last.headers['Idempotency-Key'],
      isNot(sent.first.headers['Idempotency-Key']),
    );
    expect(
      sent.last.data['client_message_id'],
      sent.last.headers['Idempotency-Key'],
    );
    expect(await flow.repo.getPendingChangeById(flow.text.id), isNull);
    expect(
      await flow.outbox.getUnsyncedForOrganization(10, userId: 7),
      isEmpty,
    );
    final saved = await flow.db.select(flow.db.incidentComments).getSingle();
    expect(
      (saved.backendId, saved.incidentId, saved.commentText),
      (77, 500, _fixed),
    );
    expect(t.widget<TextField>(flow.inCard).controller!.text, _draft);
    expect(find.byKey(const Key('chat_card_failed_error_icon')), findsNothing);
    await flow.openFull();
    expect(t.widget<TextField>(flow.inFull).controller!.text, _draft);
    expect(find.text(_fixed), findsOneWidget);
    expect(find.text(_text), findsNothing);
    expect(find.text('Исправить'), findsNothing);
    await flow.close();
  });
}
