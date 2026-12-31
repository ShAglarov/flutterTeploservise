import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teploservice_flutter/models/import_policy_models.dart';
import 'package:teploservice_flutter/models/permission_key.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/screens/import_center/import_center_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/data_sync_service.dart';
import 'package:teploservice_flutter/services/gis_service.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/realtime_service.dart';
import 'package:teploservice_flutter/services/realtime_transport.dart';
import 'package:teploservice_flutter/services/retry_interceptor.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/utils/upload_file.dart';
import 'package:teploservice_flutter/widgets/gis_appeal_sync.dart';

class _Replay extends Fake implements RealtimeTransport {
  @override
  bool replayActive = true;
}

class _Socket extends Fake implements RealtimeService {
  @override
  final _Replay transport = _Replay();
  @override
  bool isConnected = false;
}

class _Sync extends Fake implements DataSyncService {
  final calls = <Set<String>>[];
  final batches = <Set<String>>[];
  @override
  Future<void> applyCommittedScopes(
    Set<String> scopes, {
    required bool recovery,
    Map<String, Set<String>> entityIds = const {},
    int? actionHead,
    bool gisAppealImport = false,
    bool Function()? liveSession,
  }) async {
    if (scopes.contains('account')) expect(gisAppealImport, isTrue);
    if (recovery) calls.add(scopes);
    if (entityIds['incident'] case final ids?) batches.add(ids);
  }
}

class _Harness {
  final sync = _Sync();
  final socket = _Socket();
  late WidgetRef ref;

  Future<GisAppealSync> open(
    WidgetTester tester, {
    Widget? child,
    Dio? dio,
    bool incident = true,
    bool account = true,
    bool offline = false,
    bool canImport = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (dio != null) dioProvider.overrideWithValue(dio),
          dataSyncServiceProvider.overrideWithValue(sync),
          realtimeServiceProvider.overrideWithValue(socket),
          isOfflineProvider.overrideWithValue(offline),
          permissionStateProvider.overrideWithBuild(
            (_, _) => PermissionSnapshot(
              isLoaded: true,
              permissions: {
                PermissionKey.incidentRead: incident,
                PermissionKey.accountRead: account,
                PermissionKey.dataImport: canImport,
                PermissionKey.dataExport: true,
              },
            ),
          ),
        ],
        child: Consumer(
          builder: (_, widgetRef, _) {
            ref = widgetRef;
            return MaterialApp(home: child ?? const SizedBox());
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return GisAppealSync(ref);
  }
}

class _JournalImport {
  final harness = _Harness();
  final visible = ValueNotifier(true);
  final requests = <RequestOptions>[];
  Iterable<RequestOptions> get uploads =>
      requests.where((r) => r.method == 'POST');

  Future<void> open(
    WidgetTester tester, {
    int? selected,
    List<int> boilers = const [17],
    bool offline = false,
    bool canImport = true,
    bool interrupted = false,
    Completer<void>? response,
  }) async {
    final dio = Dio();
    addTearDown(visible.dispose);
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          requests.add(options);
          if (options.method == 'POST') await response?.future;
          if (interrupted && options.method == 'POST') {
            return handler.reject(
              DioException.receiveTimeout(
                timeout: const Duration(minutes: 10),
                requestOptions: options,
              ),
            );
          }
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: options.path == '/boiler-houses/'
                  ? [
                      for (final id in boilers)
                        {'id': id, 'address': 'Котельная $id'},
                    ]
                  : {
                      'created': 0,
                      'updated': 0,
                      'briefs_ready': 4,
                      'briefs_pending': 2,
                    },
            ),
          );
        },
      ),
    );
    await harness.open(
      tester,
      canImport: canImport,
      offline: offline,
      dio: dio,
      child: Consumer(
        builder: (_, ref, _) => ValueListenableBuilder<bool>(
          valueListenable: visible,
          builder: (_, show, child) => show ? child! : const SizedBox(),
          child: ImportCenterScreen(
            initialScenario: ImportScenario.gisExtraTemplates,
            initialGisExtraKind: 'appeals',
            initialBoilerHouseId: selected,
            lockedSingleScenario: true,
            journalAppealsImport: GisAppealSync(ref),
            initialFiles: [
              UploadFile(name: 'gis-demo.xlsx', bytes: Uint8List(4)),
            ],
          ),
        ),
      ),
    );
  }

  void expectUpload(int boiler) {
    final request = uploads.single;
    expect(request.path, '/gis/import/appeals');
    expect(request.queryParameters['prepare_briefs'], isTrue);
    expect(request.queryParameters['fill_empty_only'], isTrue);
    expect(request.queryParameters['boiler_house_id'], boiler);
    expect(request.extra[retrySkipExtraKey], isTrue);
    expect(request.extra[skipAuthReplayExtraKey], isTrue);
    final form = request.data as FormData;
    expect(form.files.single.value.filename, 'gis-demo.xlsx');
    expect(Map.fromEntries(form.fields)['boiler_house_id'], '$boiler');
    expect(find.text('Суть сформирована: 4'), findsOneWidget);
    expect(find.text('Pulse AI уточняет: 2'), findsOneWidget);
    expect(find.text('Применить загрузку'), findsNothing);
    expect(find.textContaining('выбранному файлу'), findsOneWidget);
    expect(harness.sync.calls, [
      {'incident'},
    ]);
  }
}

GisExportResult _export(int count) => GisExportResult(
  bytes: Uint8List(1),
  fileName: 'responses.xlsx',
  exported: count,
  skipped: 0,
  warnings: const [],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Файл из журнала с выбранной котельной уходит одним запросом', (
    tester,
  ) async {
    final journal = _JournalImport();
    await journal.open(tester, selected: 32);
    expect(journal.requests, hasLength(1));
    journal.expectUpload(32);
  });

  testWidgets('Единственная доступная котельная запускает разбор без нажатий', (
    tester,
  ) async {
    final journal = _JournalImport();
    await journal.open(tester);
    expect(journal.requests.first.path, '/boiler-houses/');
    journal.expectUpload(17);
  });

  testWidgets('Несколько котельных требуют выбора, повторный тап безопасен', (
    tester,
  ) async {
    final journal = _JournalImport();
    await journal.open(tester, boilers: [11, 22]);
    expect(journal.uploads, isEmpty);
    final house = find.byKey(const ValueKey('journal_appeals_boiler_22'));
    await tester.tap(house);
    await tester.tap(house);
    await tester.pumpAndSettle();
    journal.expectUpload(22);
  });

  for (final reason in ['нет прав', 'нет сети', 'нет котельных']) {
    testWidgets('Из журнала файл не уходит, если $reason', (tester) async {
      final journal = _JournalImport();
      await journal.open(
        tester,
        selected: reason == 'нет котельных' ? null : 10,
        boilers: const [],
        offline: reason == 'нет сети',
        canImport: reason != 'нет прав',
      );
      expect(journal.uploads, isEmpty);
      if (reason != 'нет котельных') expect(journal.requests, isEmpty);
    });
  }

  testWidgets('Смена организации отменяет выбор старого файла', (tester) async {
    final journal = _JournalImport();
    await journal.open(tester, boilers: [11, 22]);
    journal.harness.ref.read(currentOrganizationProvider.notifier).set(10);
    await tester.pumpAndSettle();
    expect(find.text('gis-demo.xlsx'), findsNothing);
    expect(journal.uploads, isEmpty);
  });

  testWidgets('При потере ответа нет повторной отправки файла', (tester) async {
    final journal = _JournalImport();
    await journal.open(tester, selected: 8, interrupted: true);
    expect(find.textContaining('проверьте журнал'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    expect(journal.uploads, hasLength(1));
    expect(journal.harness.sync.calls, isEmpty);
  });

  for (final leaveJournal in [false, true]) {
    testWidgets(
      'Окно загрузки закрыто до ответа, журнал закрыт $leaveJournal',
      (tester) async {
        final journal = _JournalImport();
        final response = Completer<void>();
        await journal.open(tester, boilers: [11, 22], response: response);
        await tester.tap(
          find.byKey(const ValueKey('journal_appeals_boiler_22')),
        );
        for (var i = 0; i < 10 && journal.uploads.isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(journal.uploads, hasLength(1));
        journal.visible.value = false;
        await tester.pump();
        if (leaveJournal) await tester.pumpWidget(const SizedBox());
        response.complete();
        await tester.pumpAndSettle();
        expect(journal.harness.sync.calls, [
          if (!leaveJournal) {'incident'},
        ]);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Журнал и детали делят резервную синхронизацию до готовности', (
    tester,
  ) async {
    final harness = _Harness();
    final pending = ValueNotifier(true);
    addTearDown(pending.dispose);
    Widget screen(int id) => Consumer(
      builder: (_, ref, _) {
        ref.watch(appealBriefRefreshProvider(id));
        return const SizedBox();
      },
    );
    await harness.open(
      tester,
      child: ValueListenableBuilder<bool>(
        valueListenable: pending,
        builder: (_, active, _) => active
            ? Column(
                children: [
                  for (var i = 1; i <= 16; ++i) screen(i),
                  screen(1),
                  screen(-10),
                ],
              )
            : const SizedBox(),
      ),
    );
    await tester.pump(const Duration(seconds: 10));
    expect(harness.sync.batches.single, {for (var i = 1; i <= 12; ++i) '$i'});
    harness.socket.isConnected = true;
    await tester.pump(const Duration(seconds: 10));
    expect(harness.sync.calls, hasLength(1));
    harness.socket.transport.replayActive = false;
    await tester.pump(const Duration(seconds: 10));
    expect(harness.sync.batches, hasLength(2));
    expect(harness.sync.batches.last, {
      for (var i = 13; i <= 16; ++i) '$i',
      for (var i = 1; i <= 8; ++i) '$i',
    });
    pending.value = false;
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 30));
    expect(harness.sync.calls, hasLength(2));
  });

  for (final connected in [false, true]) {
    testWidgets('Импорт из центра загрузки, WebSocket подключён — $connected', (
      tester,
    ) async {
      final harness = _Harness()..socket.isConnected = connected;
      final dio = Dio();
      addTearDown(dio.close);
      var uploaded = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final path = options.path;
            if (path == '/gis/import/appeals') {
              expect(
                options.queryParameters.containsKey('prepare_briefs'),
                isFalse,
              );
              uploaded++;
            }
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: switch (path) {
                  '/boiler-houses/' => [
                    {'id': 1, 'address': 'Котельная 1'},
                  ],
                  '/import/status-overview' => {'houses_total': 1},
                  '/gis/import/appeals' => {'created': 1, 'updated': 0},
                  _ => <String, dynamic>{},
                },
              ),
            );
          },
        ),
      );
      await harness.open(
        tester,
        dio: dio,
        child: ImportCenterScreen(
          initialScenario: ImportScenario.gisExtraTemplates,
          initialGisExtraKind: 'appeals',
          initialBoilerHouseId: 1,
          lockedSingleScenario: true,
          initialFiles: [
            UploadFile(name: 'gis-demo.xlsx', bytes: Uint8List(4)),
          ],
        ),
      );
      final button = find.text('Применить загрузку');
      expect(uploaded, 0);
      await tester.scrollUntilVisible(
        button,
        100,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(uploaded, 0);
      await tester.tap(find.widgetWithText(FilledButton, 'Загрузить'));
      await tester.pumpAndSettle();
      expect(uploaded, 1);
      expect(harness.sync.calls, [
        if (!connected) {'incident'},
      ]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Без WS после выгрузки нужна только реальная отметка сервера', (
    tester,
  ) async {
    final h = _Harness();
    final sync = await h.open(tester);
    sync.afterExport(_export(1), marked: false);
    sync.afterExport(_export(0), marked: true);
    sync.afterImport(const ImportExecutionResult(dryRun: true, created: 1));
    sync.afterImport(const ImportExecutionResult(dryRun: false, skipped: 2));
    expect(h.sync.calls, isEmpty);
    sync.afterExport(_export(1), marked: true);
    h.socket.isConnected = true;
    sync.afterExport(_export(1), marked: true);
    expect(h.sync.calls, [
      {'incident'},
    ]);
  });

  const enriched = ImportExecutionResult(
    dryRun: false,
    updated: 1,
    raw: {'accounts_enriched': 1},
  );
  testWidgets('Открытый WS без активного v3 требует сверки после импорта', (
    tester,
  ) async {
    final h = _Harness();
    h.socket.isConnected = true;
    h.socket.transport.replayActive = false;
    final sync = await h.open(tester);
    sync.afterImport(enriched);
    expect(h.sync.calls, [
      {'incident', 'account'},
    ]);
  });
  for (final readIncidents in [true, false]) {
    testWidgets(
      'Соблюдение прав после обогащения ЛС, incident.read=$readIncidents',
      (tester) async {
        final h = _Harness();
        final sync = await h.open(
          tester,
          incident: readIncidents,
          account: !readIncidents,
        );
        sync.afterImport(enriched);
        expect(h.sync.calls, [
          {if (readIncidents) 'incident' else 'account'},
        ]);
      },
    );
  }

  testWidgets('После смены организации и повторного входа ответ устарел', (
    tester,
  ) async {
    final h = _Harness();
    final sync = await h.open(tester);
    final org = h.ref.read(currentOrganizationProvider.notifier);
    org.set(10);
    sync.afterImport(enriched);
    org.set(null);
    await TenantService.clear();
    sync.afterExport(_export(1), marked: true);
    expect(h.sync.calls, isEmpty);
  });

  testWidgets('Без сети не запрашиваем журнал повторно', (tester) async {
    final h = _Harness();
    final sync = await h.open(tester, offline: true);
    sync.afterImport(enriched);
    sync.afterExport(_export(1), marked: true);
    expect(h.sync.calls, isEmpty);
  });
}
