import 'package:flutter/foundation.dart' show mapEquals;

import '../models/location_directory.dart';
import '../models/location_models.dart';
import 'registry_service.dart';

/// An explicit tenant decision. Source IDs remain the units of storage,
/// accounting, editing and sync. No matching by street or house number here.
class MergedHouse {
  MergedHouse._(RegistryData row)
    : localOnly = row['local_only'] == true,
      primaryId = row['primary_id'],
      otherId = row['other_id'],
      primaryNumber = row['primary_number'],
      otherNumber = row['other_number'],
      primaryAddress = row['primary_address'],
      otherAddress = row['other_address'],
      needsReview = row['needs_review'] == true,
      values = Map.unmodifiable(row['values'] as RegistryData);

  final int primaryId, otherId;
  final String primaryNumber, otherNumber, primaryAddress, otherAddress;
  final bool needsReview, localOnly;
  final RegistryData values;

  bool accepts(SavedLocationResponse card) =>
      card.gisHouseKind == 'MKD' &&
      card.isOffBalance != true &&
      ((card.id == primaryId &&
              card.gisUniqueNumber == primaryNumber &&
              card.name == primaryAddress) ||
          (card.id == otherId &&
              card.gisUniqueNumber == otherNumber &&
              card.name == otherAddress));

  // A selected FIAS or cadastre is a display value only. Never override the
  // row ID, GIS number, UUID, relationships, accounting or arbitrary metadata.
  static const _characteristics = {
    'floors',
    'rooms',
    'total_area',
    'residents_count',
    'entrances_count',
    'nonliving_count',
    'nonliving_area',
    'year_built',
    'commissioning_date',
    'housing_type',
    'stove_type',
    'provides_heating',
    'provides_hot_water',
    'heat_load_heating_gcal_h',
    'heat_load_dhw_gcal_h',
    'gis_state',
    'gis_lifecycle_stage',
    'underground_floors',
    'gis_cultural_heritage',
    'gis_federal_property',
    'gis_municipal_property',
    'gis_hostel_type',
    'gis_status',
    'fias_house_guid',
    'fias_ao_guid',
    'cadastral_number',
    'gis_oktmo',
    'gis_timezone',
  };

  /// Older decisions have no coordinate field. An explicit blank uses the
  /// map's no-point sentinel. Never combine axes from different sources.
  late final coordinates = _readCoordinates();

  ({double latitude, double longitude})? _readCoordinates() {
    if (!values.containsKey('coordinates')) return null;
    final raw = values['coordinates'];
    const blank = (latitude: 0.0, longitude: 0.0);
    if (raw == null) return blank;
    if (raw is! String || raw.length > 80) return null;
    final parts = raw.split(',');
    if (parts.length != 2) return null;
    final lat = double.tryParse(parts.first.trim());
    final lon = double.tryParse(parts.last.trim());
    if (lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 90 ||
        lon.abs() > 180) {
      return null;
    }
    if (!hasHouseCoordinates(lat, lon)) return blank;
    return (latitude: lat, longitude: lon);
  }

  /// A view for summaries and the details panel only, never for writes.
  SavedLocationResponse display(SavedLocationResponse primary) {
    if (primary.id != primaryId || !accepts(primary)) return primary;
    final json = primary.toJson();
    for (final entry in values.entries) {
      // A present null is a deliberate choice to leave this field empty.
      if (_characteristics.contains(entry.key)) {
        json[entry.key] = entry.value;
      }
    }
    if (coordinates case final point?) {
      json['latitude'] = point.latitude;
      json['longitude'] = point.longitude;
    }
    json['photos'] = primary.photos?.map((row) => row.toJson()).toList();
    json['accounts'] = primary.accounts?.map((row) => row.toJson()).toList();
    return SavedLocationResponse.fromJson(json);
  }

  /// Index both IDs only when the two sides agree in the same map snapshot.
  static Map<int, MergedHouse> index(
    Map<int, RegistryData> rows, {
    bool regional = true,
  }) {
    final result = <int, MergedHouse>{};
    for (final entry in rows.entries) {
      // A local decision never fabricates a common registry address or a
      // confirmed appointment. Require both copies in this tenant snapshot.
      final local = entry.value['local_house_merge'];
      if (local is RegistryData && local['local_only'] == true) {
        final a = local['primary_id'], b = local['other_id'];
        if (a is! int ||
            b is! int ||
            a != entry.key ||
            a == b ||
            b <= 0 ||
            a <= 0 ||
            !rows.containsKey(b)) {
          continue;
        }
        final secondary = rows[b]!;
        final twin = secondary['local_house_merge'];
        if (twin is! RegistryData ||
            local['values'] is! RegistryData ||
            twin['values'] is! RegistryData ||
            !mapEquals(
              local['values'] as RegistryData,
              twin['values'] as RegistryData,
            ) ||
            const [
              'primary_id',
              'other_id',
              'primary_number',
              'other_number',
              'primary_address',
              'other_address',
              'local_only',
              'needs_review',
            ].any((key) => local[key] != twin[key]) ||
            const [
              'primary_number',
              'other_number',
              'primary_address',
              'other_address',
            ].any((key) => local[key] is! String || local[key].isEmpty) ||
            local['primary_number'] == local['other_number'] ||
            entry.value['location_id'] != a ||
            secondary['location_id'] != b ||
            entry.value['gis']?['address'] != local['primary_address'] ||
            secondary['gis']?['address'] != local['other_address'] ||
            entry.value['id'] != null &&
                secondary['id'] != null &&
                entry.value['id'] != secondary['id'] ||
            entry.value['gis']?['house_merge'] != null ||
            secondary['gis']?['house_merge'] != null) {
          continue;
        }
        result[a] = result[b] = MergedHouse._(local);
        continue;
      }
      if (!regional) continue;
      final left = entry.value['gis'];
      if (left is! RegistryData || left['same_house_confirmed'] != true) {
        continue;
      }
      final data = left['house_merge'];
      if (data is! RegistryData || data['values'] is! RegistryData) continue;
      final peerId = left['candidate_location_id'];
      if (peerId is! int || peerId == entry.key) continue;
      final peer = rows[peerId];
      final right = peer?['gis'];
      if (right is! RegistryData ||
          left['location_id'] != entry.key ||
          right['location_id'] != peerId ||
          left['link_status'] != 'manual' ||
          !const {'manual', 'matched'}.contains(right['link_status']) ||
          entry.value['id'] is! int ||
          entry.value['id'] != peer?['id'] ||
          left['house_id'] != entry.value['id'] ||
          right['house_id'] != peer?['id']) {
        continue;
      }
      final other = right['house_merge'];
      if (other is! RegistryData ||
          other['values'] is! RegistryData ||
          !mapEquals(
            data['values'] as RegistryData,
            other['values'] as RegistryData,
          )) {
        continue;
      }
      final mainId = data['primary_id'], aliasId = data['other_id'];
      if (!((mainId == entry.key && aliasId == peerId) ||
          (mainId == peerId && aliasId == entry.key))) {
        continue;
      }
      if (const [
        'primary_id',
        'other_id',
        'primary_number',
        'other_number',
        'primary_address',
        'other_address',
      ].any((key) => data[key] != other[key])) {
        continue;
      }
      if (const [
        'primary_number',
        'other_number',
        'primary_address',
        'other_address',
      ].any((key) => data[key] is! String || data[key].isEmpty)) {
        continue;
      }
      final pair = MergedHouse._(data);
      if (pair.primaryNumber == pair.otherNumber ||
          rows[mainId]!['gis']['address'] != pair.primaryAddress ||
          rows[aliasId]!['gis']['address'] != pair.otherAddress ||
          left['candidate_gis_number'] !=
              (peerId == mainId ? pair.primaryNumber : pair.otherNumber)) {
        continue;
      }
      result[mainId] = result[aliasId] = pair;
    }
    return result;
  }
}
