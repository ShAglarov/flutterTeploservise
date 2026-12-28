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
    final isNoPointState = allowed && point == null && !waiting;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

    final titleInk = dark ? const Color(0xFFF1F5F9) : const Color(0xFF111827);
    final roleBg = dark ? const Color(0xFF232D42) : const Color(0xFFEFF3F8);
    final roleBorder = dark
        ? Colors.white.withAlpha(32)
        : const Color(0xFFCBD5E1);
    final roleInk = dark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final statusBg = dark ? const Color(0xFF1F293B) : const Color(0xFFF1F5F9);
    final statusBorder = dark
        ? Colors.white.withAlpha(38)
        : const Color(0xFFCBD5E1);
    final statusIconInk = dark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF475569);
    final actionAccent = dark
        ? const Color(0xFF81C9FF)
        : const Color(0xFF005FCC);
    final requestBtnBg = dark
        ? const Color(0xFF1B2B44)
        : const Color(0xFFF0F6FF);
    final closeBtnBg = dark ? const Color(0xFF1D4ED8) : const Color(0xFF005FCC);

    Widget buildNoPointHeader() {
      final fio = [
        target!.lastName?.trim() ?? '',
        target.firstName?.trim() ?? '',
        target.middleName?.trim() ?? '',
      ].where((s) => s.isNotEmpty).join(' ');
      final namePart = fio.isNotEmpty
          ? fio
          : (target.fullName?.trim().isNotEmpty == true
                ? target.fullName!.trim()
                : target.username);
      final pos = target.position?.trim() ?? '';
      final rolePart = pos.isNotEmpty ? pos : target.role.title;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            namePart,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.25,
              color: titleInk,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: roleBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: roleBorder),
            ),
            child: Text(
              rolePart,
              style: theme.textTheme.labelMedium?.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: roleInk,
              ),
            ),
          ),
        ],
      );
    }

    final noPointRequestStyle = OutlinedButton.styleFrom(
      foregroundColor: actionAccent,
      backgroundColor: requestBtnBg,
      side: BorderSide(color: actionAccent.withAlpha(dark ? 155 : 130)),
      minimumSize: const Size(double.infinity, 48),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: theme.textTheme.labelLarge?.copyWith(
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
      ),
    );

    final noPointCloseStyle = FilledButton.styleFrom(
      backgroundColor: closeBtnBg,
      foregroundColor: Colors.white,
      minimumSize: const Size(double.infinity, 48),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: theme.textTheme.labelLarge?.copyWith(
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
      ),
    );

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
              if (isNoPointState)
                buildNoPointHeader()
              else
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
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: statusBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.location_off_outlined,
                          size: 19,
                          color: statusIconInk,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          request?.message ??
                              'Срок показа истёк или передача остановлена.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                            color: titleInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (!waiting)
                OutlinedButton.icon(
                  style: isNoPointState ? noPointRequestStyle : null,
                  onPressed: () => ref
                      .read(workLocationRequestsProvider.notifier)
                      .request(userId),
                  icon: const Icon(Icons.my_location_rounded),
                  label: Text(
                    point == null
                        ? 'Запросить координаты'
                        : 'Запросить новую точку',
                    textAlign: TextAlign.center,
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
              style: isNoPointState ? noPointCloseStyle : null,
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
