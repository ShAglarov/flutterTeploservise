import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../management_registry/map_registry.dart';
import '../management_registry/merged_house.dart';
import '../models/incident_models.dart';
import '../models/location_models.dart';
import '../providers/map_providers.dart';
import '../services/location_service.dart';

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

/// Only the visual layer is collapsed. Network editing, sync, individual GIS
/// documents and accounts still refer to the unmodified original IDs.
MapDataState mergedMapMarkers(MapDataState map, RegistryMapSnapshot? snapshot) {
  if (snapshot == null || snapshot.mergedHouses.isEmpty) return map;
  final cards = {
    for (final house in map.locations)
      if (snapshot.mergeFor(house) != null) house.id: house,
  };
  final omit = <int>{};
  final statuses = {...map.locationColorStatuses};
  final incidents = {...map.locationIdsWithIncidents};
  for (final main in cards.values) {
    final pair = snapshot.mergedHouses[main.id]!;
    if (main.id != pair.primaryId) continue;
    final other = cards[pair.otherId];
    if (other == null || other.boilerHouseId != main.boilerHouseId) continue;
    omit.add(other.id);
    if (incidents.contains(other.id)) incidents.add(main.id);
    if (statuses[other.id] == 'full' ||
        (statuses[other.id] == 'partial' && statuses[main.id] != 'full')) {
      statuses[main.id] = statuses[other.id]!;
    }
  }
  if (omit.isEmpty) return map;
  return map.copyWith(
    locations: map.locations.where((h) => !omit.contains(h.id)).toList(),
    locationColorStatuses: statuses,
    locationIdsWithIncidents: incidents,
  );
}
