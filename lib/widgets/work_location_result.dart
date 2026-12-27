import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../providers/cached_tile_provider.dart';
import '../providers/map_tile_provider.dart';
import '../providers/user_presence_provider.dart';
import '../providers/work_location_requests.dart';
import '../screens/work_location_settings.dart';
import '../utils/app_theme.dart';

/// Не передаём координаты в URL, параметры маршрута и историю навигации.
void showWorkLocation(BuildContext context, int userId) {
  showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => WorkLocationResult(userId: userId),
  );
}

class WorkLocationResult extends ConsumerWidget {
  const WorkLocationResult({super.key, required this.userId});
  final int userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewer = ref.watch(workLocationViewerProvider);
    final target = ref.watch(
      usersWithPresenceProvider.select(
        (state) => state.users.where((user) => user.id == userId).firstOrNull,
      ),
    );
    final allowed =
        viewer != null &&
        viewer != userId &&
        target != null &&
        canLocateStaffMember(target);
    final request = allowed
        ? ref.watch(
            workLocationRequestsProvider.select((state) => state[userId]),
          )
        : null;
    final point = request?.visiblePoint;
    final waiting = request?.waiting == true;
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            if (!allowed)
              const Text('Геопозиция недоступна.')
            else ...[
              Text(
                target.formattedDisplayName,
                style: theme.textTheme.titleLarge,
              ),
              if (point != null) ...[
                Text(
                  'Замер ${workLocationTime(point.timestamp)} · ±${point.accuracy.ceil()} м',
                ),
                SizedBox(
                  height: (MediaQuery.sizeOf(context).height * 0.4)
                      .clamp(170, 400)
                      .toDouble(),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: _LocationMap(
                      key: ValueKey(point.requestId),
                      position: LatLng(point.latitude, point.longitude),
                      accuracy: point.accuracy,
                    ),
                  ),
                ),
                Text(
                  '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}',
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  'Точка доступна до ${workLocationTime(point.expiresAt)} по местному времени.',
                ),
              ] else if (waiting) ...[
                const LinearProgressIndicator(),
                const Text(
                  'Ждём ответ телефона до 90 секунд. Если телефон недоступен, координаты не появятся.',
                ),
              ] else
                Text(
                  request?.message ??
                      'Срок показа истёк или передача остановлена.',
                ),
              if (!waiting)
                OutlinedButton.icon(
                  onPressed: () => ref
                      .read(workLocationRequestsProvider.notifier)
                      .request(userId),
                  icon: const Icon(Icons.my_location_rounded),
                  label: Text(
                    point == null
                        ? 'Запросить координаты'
                        : 'Запросить новую точку',
                  ),
                ),
              if (point != null)
                TextButton(
                  onPressed: () {
                    ref
                        .read(workLocationRequestsProvider.notifier)
                        .clear(userId);
                    Navigator.maybePop(context);
                  },
                  child: const Text('Скрыть точку'),
                ),
            ],
            FilledButton(
              onPressed: () => Navigator.maybePop(context),
              child: const Text('Закрыть'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocationMap extends ConsumerWidget {
  const _LocationMap({
    super.key,
    required this.position,
    required this.accuracy,
  });
  final LatLng position;
  final double accuracy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tiles = ref.watch(resolvedMapTileSourceProvider);
    final accent = AppTheme.accent(context);
    return FlutterMap(
      options: MapOptions(
        initialCenter: position,
        initialZoom: accuracy > 1000
            ? 11
            : accuracy > 200
            ? 13
            : 16,
        minZoom: 3,
        maxZoom: 20,
      ),
      children: [
        TileLayer(
          urlTemplate: tiles.urlTemplate,
          subdomains: tiles.subdomains,
          maxNativeZoom: tiles.maxNativeZoom,
          tileProvider: CachedTileProviderManager.instance.tileProvider,
          userAgentPackageName: 'com.example.teploservice',
        ),
        CircleLayer(
          circles: [
            CircleMarker(
              point: position,
              radius: accuracy,
              useRadiusInMeter: true,
              color: accent.withAlpha(35),
              borderColor: accent.withAlpha(110),
              borderStrokeWidth: 1,
            ),
          ],
        ),
        MarkerLayer(
          markers: [
            Marker(
              point: position,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(Icons.person, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
