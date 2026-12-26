import 'package:latlong2/latlong.dart';

import 'api_json.dart';
import 'heating_network_geometry.dart';

/// Контур и исходная точка должны принадлежать одной версии карточки.
/// Изменения адреса, примечаний и этажности не передвигают ручной контур.
Map<String, dynamic> buildingDataForForm({
  required Map<String, dynamic>? initialData,
  required Map<String, dynamic>? serverData,
  required Map<String, dynamic>? incoming,
  required LatLng? initialCenter,
  required double? latitude,
  required double? longitude,
  int? initialFloors,
  int? floors,
}) {
  final existing =
      serverData != null && serverData.containsKey('additional_data')
      ? serverData['additional_data']
      : initialData;
  final merged = <String, dynamic>{
    if (existing is Map) ...existing.cast<String, dynamic>(),
    ...?incoming,
  };
  // Контур из редактора уже расположен пользователем на карте.
  if (incoming != null && incoming.containsKey(kBoilerBuildingPolygonKey)) {
    // У старого ручного чертежа нет источника. Не наследуем метку OSM.
    if (!incoming.containsKey('building_footprint_source')) {
      merged.remove('building_footprint_source');
    }
    return merged;
  }

  final osm = isOsmBuildingFootprint(merged);
  final previousFloors = serverData != null && serverData.containsKey('floors')
      ? asIntOrNull(serverData['floors'])
      : initialFloors;
  if (osm &&
      merged.containsKey(kBoilerBuildingPolygonKey) &&
      floors != null &&
      floors > 0 &&
      floors <= 25 &&
      floors != previousFloors) {
    merged[kBoilerBuildingHeightMKey] = floors * 3.0;
  }
  if (initialCenter == null || latitude == null || longitude == null) {
    return merged;
  }

  final previous = LatLng(
    asDoubleOrNull(serverData?['latitude']) ?? initialCenter.latitude,
    asDoubleOrNull(serverData?['longitude']) ?? initialCenter.longitude,
  );
  final center = LatLng(latitude, longitude);
  final moved = haversineDistanceM(previous, center) >= 1;
  if (!moved && !osm) return merged;
  final ring = parseBoilerBuildingPolygon(merged);
  if (ring == null) {
    if (moved) merged.remove('building_footprint_checked');
    return merged;
  }
  final detached = minDistanceToGeoRingM(center, ring) > 20;
  if (osm) {
    if (moved || detached) {
      merged.remove(kBoilerBuildingPolygonKey);
      merged.remove(kBoilerBuildingHeightMKey);
      merged.remove('building_footprint_source');
      merged.remove('building_footprint_checked');
    }
    return merged;
  }

  final origin = detached ? polygonCentroid(ring) : previous;
  final dLat = latitude - origin.latitude;
  final dLon = longitude - origin.longitude;
  merged[kBoilerBuildingPolygonKey] = serializeBoilerBuildingPolygon([
    for (final p in ring) LatLng(p.latitude + dLat, p.longitude + dLon),
  ]);
  return merged;
}
