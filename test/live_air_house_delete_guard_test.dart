import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/models/incident_models.dart';
import 'package:teploservice_flutter/models/location_models.dart';
import 'package:teploservice_flutter/models/organization_models.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/cached_tile_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/repositories/sync_repository.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/base_api_service.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/server_reachability_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/services/tenant_service.dart';
import 'package:teploservice_flutter/services/user_service.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';
import 'package:teploservice_flutter/widgets/ios_ui.dart';

import 'support/action_rights.dart';

class _Repository extends Fake implements SyncRepository {
  final checked = <int>[];
  final reply = Completer<List<IncidentResponse>>();

  @override
  Future<List<IncidentResponse>> getIncidentsForLocation(
    int locationBackendId,
  ) {
    checked.add(locationBackendId);
    return reply.future;
  }
}

class _Map extends MapData {
  _Map(this.incidents);
  final List<IncidentResponse> incidents;

  @override
  MapDataState build() => MapDataState(
    incidents: incidents,
    locations: [
      SavedLocationResponse(
        id: 8,
        name: 'Учебная, 8',
        latitude: 42.9849,
        longitude: 47.5047,
        createdAt: '2026-01-01',
      ),
    ],
  );
}

class _Unread extends UnreadCountsNotifier {
  @override
  Map<int, int> build() => const {};
  @override
  Future<void> fetchAll() async {}
}

class _Users extends UsersNotifier {
  @override
  UsersState build() => UsersState();
}

class _Schedule extends Fake implements IncidentScheduleManager {}

Future<void> _open(
  WidgetTester tester,
  _Repository repo, {
  List<IncidentResponse> incidents = const [],
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1280, 900);
  addTearDown(tester.view.reset);
  final tiles =
      CachedTileProviderManager.instance.tileProvider as CachedTileProvider;
  final blank = InterceptorsWrapper(
    onRequest: (req, handler) => handler.resolve(
      Response<List<int>>(
        requestOptions: req,
        data: TileProvider.transparentImage,
        statusCode: 200,
      ),
    ),
  );
  tiles.dio.interceptors.add(blank);
  addTearDown(() => tiles.dio.interceptors.remove(blank));
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (req, handler) => handler.resolve(
          Response(requestOptions: req, statusCode: 200, data: const []),
        ),
      ),
    );
  addTearDown(dio.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        syncRepositoryProvider.overrideWithValue(repo),
        serverReachabilityProvider.overrideWithBuild(
          (_, _) => ServerReachability.unreachable,
        ),
        isOfflineProvider.overrideWithValue(false),
        resolvedMapTileSourceProvider.overrideWithValue(
          const MapTileConfig(
            urlTemplate: 'https://example.invalid/{z}/{x}/{y}.png',
          ),
        ),
        currentOrganizationFunctionProvider.overrideWithBuild(
          (_, _) => OrganizationFunction.uk,
        ),
        mapDataProvider.overrideWith(() => _Map(incidents)),
        appUpdateVersionProvider.overrideWithValue(null),
        unreadCountsProvider.overrideWith(_Unread.new),
        permissionStateProvider.overrideWith(
          () => ActionRights({
            PermissionKey.savedLocationRead,
            PermissionKey.savedLocationDelete,
            PermissionKey.incidentRead,
          }),
        ),
        usersWithPresenceProvider.overrideWith(_Users.new),
        usersMapProvider.overrideWithValue(const AsyncData({})),
        housePhotosProvider.overrideWith((ref, id) => Stream.value(const [])),
        incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
        allIncidentsProvider.overrideWith((ref) => Stream.value(incidents)),
        pendingCountsProvider.overrideWith(
          (ref) => Stream.value(const PendingCounts()),
        ),
        syncActivityProvider.overrideWith(
          (ref) => Stream.value(const SyncActivity(isSyncing: false)),
        ),
      ],
      child: MaterialApp(theme: AppTheme.lightTheme, home: const MapScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _delete(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Действия'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Удалить'));
  await tester.pump();
}

void main() {
  final confirmation = find.text('Удалить дом?', skipOffstage: false);
  final warning = find.text('Дом привязан к инцидентам', skipOffstage: false);

  testWidgets(
    'Карта подтверждает удаление один раз без ожидания Drift и позволяет повторить после отмены',
    (tester) async {
      final repo = _Repository();
      await _open(tester, repo);
      final menu = tester.widget<IosCirclePopupMenuButton<String>>(
        find.byWidgetPredicate(
          (w) =>
              w is IosCirclePopupMenuButton<String> && w.tooltip == 'Действия',
        ),
      );
      await _delete(tester);
      // Вторая команда того же меню, пока первое касание ещё закрывает popup.
      menu.onSelected!('delete');
      await tester.pump(const Duration(milliseconds: 50));
      expect(confirmation, findsOneWidget);
      expect(repo.checked, isEmpty);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(confirmation, findsNothing);
      await _delete(tester);
      await tester.pumpAndSettle();
      expect(confirmation, findsOneWidget);
      expect(repo.checked, isEmpty);
      await tester.tap(find.text('Отмена'));
      repo.reply.complete(const []);
      await tester.pumpAndSettle();
      expect(confirmation, findsNothing);
      expect(warning, findsNothing);
    },
  );

  testWidgets(
    'Связи из списка домов и деталей инцидента требуют предупреждения сразу',
    (tester) async {
      final repo = _Repository();
      await _open(
        tester,
        repo,
        incidents: [
          IncidentResponse(id: 1, title: 'Порыв', affectedHouseIds: [8]),
          IncidentResponse(
            id: 2,
            title: 'Остановка',
            affectedHouseDetails: [AffectedHouseDetail(savedLocationId: 8)],
          ),
          IncidentResponse(
            id: 3,
            title: 'Инцидент соседа',
            affectedHouseIds: [9],
          ),
        ],
      );
      await _delete(tester);
      await tester.pumpAndSettle();
      expect(repo.checked, isEmpty);
      expect(confirmation, findsNothing);
      expect(warning, findsOneWidget);
      final dialog = find.byType(AlertDialog);
      Finder inDialog(String text) =>
          find.descendant(of: dialog, matching: find.textContaining(text));
      expect(inDialog('Порыв'), findsOneWidget);
      expect(inDialog('Остановка'), findsOneWidget);
      expect(inDialog('Инцидент соседа'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Удалить дом'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(warning, findsNothing);
    },
  );
}
