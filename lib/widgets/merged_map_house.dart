import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../management_registry/map_registry.dart';
import '../management_registry/merged_house.dart';
import '../models/incident_models.dart';
import '../models/location_directory.dart';
import '../models/location_models.dart';
import '../providers/map_providers.dart';
import '../services/location_service.dart';
import '../utils/heating_network_geometry.dart';

/// The directory can return only the secondary GIS number. Look up the
/// actual primary instead of attaching its ID to the other record's data.
final mergedPrimaryProvider = FutureProvider.autoDispose
    .family<SavedLocationResponse, int>((ref, id) async {
      final local = ref.watch(
        mapDataProvider.select(
          (s) => s.locations.where((row) => row.id == id).firstOrNull,
        ),
      );
      if (local != null) return local;
      return ref
          .watch(locationServiceProvider)
          .getSavedLocation(id)
          .timeout(const Duration(seconds: 10));
    }, retry: (_, _) => null);

class MergedPrimaryRow extends ConsumerWidget {
  const MergedPrimaryRow({
    super.key,
    required this.merge,
    required this.builder,
  });
  final MergedHouse merge;
  final Widget Function(BuildContext, SavedLocationResponse) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = mergedPrimaryProvider(merge.primaryId);
    final location = ref.watch(provider);
    final card = location.value;
    if (card != null && merge.accepts(card)) return builder(context, card);
    return ListTile(
      leading: const Icon(Icons.home_work_outlined),
      title: Text(merge.primaryAddress),
      subtitle: location.isLoading
          ? const LinearProgressIndicator()
          : TextButton(
              onPressed: () {
                ref.invalidate(provider);
                reloadRegistryMap(ref);
              },
              child: const Text('Загрузить данные дома повторно'),
            ),
    );
  }
}

List<IncidentResponse> combinedIncidents(
  List<IncidentResponse> first,
  List<IncidentResponse> second,
) {
  if (second.isEmpty) return first;
  if (first.isEmpty) return second;
  return {
    for (final inc in [...first, ...second]) inc.id: inc,
  }.values.toList();
}

/// A marker can have different coordinates. Never seed the editor with it.
SavedLocationResponse? originalMapHouse(
  MapDataState map,
  SavedLocationResponse marker,
) {
  for (final house in map.locations) {
    if (house.id == marker.id &&
        house.name == marker.name &&
        house.gisUniqueNumber == marker.gisUniqueNumber &&
        house.boilerHouseId == marker.boilerHouseId) {
      return house;
    }
  }
  return null;
}

SavedLocationResponse _atPoint(
  SavedLocationResponse source,
  double lat,
  double lon,
) {
  final json = source.toJson();
  json['latitude'] = lat;
  json['longitude'] = lon;
  json['photos'] = source.photos?.map((row) => row.toJson()).toList();
  json['accounts'] = source.accounts?.map((row) => row.toJson()).toList();
  // A distant manual footprint would pull the marker back to the old point
  // when zooming in. Keep it intact on the source and in the network editor.
  final ring = cachedBuildingPolygon(source.additionalData);
  if (ring != null && minDistanceToGeoRingM(LatLng(lat, lon), ring) > 20) {
    json['additional_data'] = {...?source.additionalData}
      ..remove(kBoilerBuildingPolygonKey);
  }
  return SavedLocationResponse.fromJson(json);
}

/// Only the visual layer is collapsed. Network editing, sync, individual GIS
/// documents and accounts still refer to the unmodified original IDs.
MapDataState mergedMapMarkers(MapDataState map, RegistryMapSnapshot? snapshot) {
  if (snapshot == null || snapshot.mergedHouses.isEmpty) return map;
  final cards = {
    for (final house in map.locations)
      if (snapshot.mergedHouses.containsKey(house.id)) house.id: house,
  };
  final omit = <int>{};
  final moved = <int, SavedLocationResponse>{};
  final statuses = {...map.locationColorStatuses};
  final incidents = {...map.locationIdsWithIncidents};
  for (final main in cards.values) {
    final pair = snapshot.mergeFor(main);
    if (pair == null) continue;
    // A paged map can have a single member. Position only cards that actually
    // exist on this map. A stale peer must never affect its neighbour.
    final primary = cards[pair.primaryId];
    final other = cards[pair.otherId];
    if (primary != null &&
        other != null &&
        (main.id != primary.id ||
            !pair.accepts(other) ||
            other.boilerHouseId != primary.boilerHouseId)) {
      continue;
    }
    if (pair.coordinates case final point?) {
      if (!hasHouseCoordinates(point.latitude, point.longitude)) {
        omit.add(main.id);
      } else if (point.latitude != main.latitude ||
          point.longitude != main.longitude) {
        moved[main.id] = _atPoint(main, point.latitude, point.longitude);
      }
    } else if (!hasHouseCoordinates(main.latitude, main.longitude) &&
        other != null &&
        hasHouseCoordinates(other.latitude, other.longitude)) {
      // Older decisions did not contain a coordinate selection.
      continue;
    }
    if (primary == null || other == null) continue;
    omit.add(other.id);
    if (incidents.contains(other.id)) incidents.add(main.id);
    if (statuses[other.id] == 'full' ||
        (statuses[other.id] == 'partial' && statuses[main.id] != 'full')) {
      statuses[main.id] = statuses[other.id]!;
    }
  }
  if (omit.isEmpty && moved.isEmpty) return map;
  return map.copyWith(
    locations: [
      for (final h in map.locations)
        if (!omit.contains(h.id)) moved[h.id] ?? h,
    ],
    locationColorStatuses: statuses,
    locationIdsWithIncidents: incidents,
  );
}
