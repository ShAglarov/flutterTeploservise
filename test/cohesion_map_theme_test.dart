import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teploservice_flutter/providers/app_update_provider.dart';
import 'package:teploservice_flutter/providers/cached_tile_provider.dart';
import 'package:teploservice_flutter/providers/connectivity_provider.dart';
import 'package:teploservice_flutter/providers/incident_providers.dart';
import 'package:teploservice_flutter/providers/map_providers.dart';
import 'package:teploservice_flutter/providers/map_tile_provider.dart';
import 'package:teploservice_flutter/providers/pending_count_provider.dart';
import 'package:teploservice_flutter/providers/theme_provider.dart';
import 'package:teploservice_flutter/providers/user_presence_provider.dart';
import 'package:teploservice_flutter/screens/map_screen.dart';
import 'package:teploservice_flutter/services/chat_read_service.dart';
import 'package:teploservice_flutter/services/incident_schedule_manager.dart';
import 'package:teploservice_flutter/services/permission_service.dart';
import 'package:teploservice_flutter/services/sync_worker.dart';
import 'package:teploservice_flutter/utils/app_theme.dart';

class _Unread extends UnreadCountsNotifier {
  @override
  Map<int, int> build() => const {};
  @override
  Future<void> fetchAll() async {}
}

class _Schedule extends Fake implements IncidentScheduleManager {}

class _Source extends MapTileSourceNotifier {
  @override
  MapTileSource build() => MapTileSource.openStreetMap;

  @override
  Future<void> setSource(MapTileSource source) async => state = source;
}

void main() {
  testWidgets(
    'На открытой офлайн-карте смена темы ОС сохраняет камеру и слой',
    (t) async {
      final system = t.platformDispatcher;
      system.platformBrightnessTestValue = Brightness.light;
      addTearDown(system.clearPlatformBrightnessTestValue);
      final scope = ProviderContainer.test(
        overrides: [
          themeControllerProvider.overrideWithValue(ThemePreference.system),
          mapTileSourceProvider.overrideWith(_Source.new),
          permissionStateProvider.overrideWithBuild(
            (_, _) => const PermissionSnapshot(),
          ),
          isOfflineProvider.overrideWithValue(true),
          appUpdateVersionProvider.overrideWithValue(null),
          mapDataProvider.overrideWithBuild((_, _) => MapDataState()),
          allIncidentsProvider.overrideWith((_) => Stream.value(const [])),
          unreadCountsProvider.overrideWith(_Unread.new),
          usersWithPresenceProvider.overrideWithBuild((_, _) => UsersState()),
          pendingCountsProvider.overrideWith(
            (_) => Stream.value(const PendingCounts()),
          ),
          syncActivityProvider.overrideWith(
            (_) => Stream.value(const SyncActivity(isSyncing: false)),
          ),
          incidentScheduleManagerProvider.overrideWithValue(_Schedule()),
        ],
      );
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.system,
            home: const MapScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      // Первое измерение FlutterMap запускает штатное восстановление слоя
      // при изменении размера окна с задержкой 260 мс.
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpAndSettle();
      final finder = find.byType(TileLayer);
      final layer = t.state(finder);
      final map = t.widget<FlutterMap>(find.byType(FlutterMap)).mapController!;
      final center = map.camera.center;
      final zoom = map.camera.zoom;
      for (final source in MapTileSource.values) {
        await scope.read(mapTileSourceProvider.notifier).setSource(source);
        await t.pumpAndSettle();
        final light = t.widget<TileLayer>(finder);
        expect(light.tileProvider, isA<OfflineTileProvider>());
        system.platformBrightnessTestValue = Brightness.dark;
        await t.pumpAndSettle();
        final dark = t.widget<TileLayer>(finder);
        expect(dark.tileProvider, same(light.tileProvider));
        expect(t.state(finder), same(layer));
        expect(map.camera.center, center);
        expect(map.camera.zoom, zoom);
        if (source == MapTileSource.cartoPositron) {
          expect(light.urlTemplate, contains('World_Light_Gray_Base'));
          expect(dark.urlTemplate, contains('World_Dark_Gray_Base'));
          expect(dark.tileBuilder, isNull);
        } else {
          expect(dark.urlTemplate, light.urlTemplate);
          if (source == MapTileSource.esriSatellite) {
            expect(light.tileBuilder, isNull);
            expect(dark.tileBuilder, isNull);
          } else {
            expect(light.tileBuilder, isNotNull);
            expect(dark.tileBuilder, isNotNull);
            expect(dark.tileBuilder, isNot(light.tileBuilder));
          }
        }
        system.platformBrightnessTestValue = Brightness.light;
        await t.pumpAndSettle();
        expect(t.widget<TileLayer>(finder).urlTemplate, light.urlTemplate);
        expect(t.widget<TileLayer>(finder).tileBuilder, light.tileBuilder);
      }
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );
}
