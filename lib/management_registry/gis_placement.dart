import 'registry_service.dart';

/// Presence of a housing record and comparison of its manager are independent.
/// Only use explicit evidence with old API responses, never a failed address link.
String gisPlacement(RegistryData row) {
  final state = row['gis_placement'];
  if (state == 'placed' || state == 'absent' || state == 'unknown') {
    return state as String;
  }
  if (row['status'] == 'absent') return 'absent';
  final source = row['gis_source'];
  if (source == 'invalid' || source == 'none') return 'unknown';
  if (source == 'manual' && row['manual_action'] == 'company') return 'placed';
  if (const {'export', 'direct', 'snapshot'}.contains(source) &&
      (row['gis_missing'] == true ||
          (row['gis_company_name'] ?? '').toString().trim().isNotEmpty ||
          (row['gis_number'] ?? '').toString().trim().isNotEmpty)) {
    return 'placed';
  }
  return 'unknown';
}

bool gisPlacementManual(RegistryData row) =>
    row['gis_placement_source'] == 'manual';

String gisPlacementLabel(RegistryData row) => switch (gisPlacement(row)) {
  'placed' => 'Дом размещён в ГИС ЖКХ',
  'absent' => 'Дом не размещён в ГИС ЖКХ',
  _ => 'Размещение дома не проверено',
};

String gisPlacementSource(RegistryData row) {
  final value =
      row['gis_placement_date'] ??
      (row.containsKey('gis_placement')
          ? null
          : row['gis_imported_on'] ?? row['gis_date']);
  final parsed = DateTime.tryParse(value?.toString() ?? '');
  final date = parsed == null
      ? ''
      : parsed.toIso8601String().substring(0, 10).split('-').reversed.join('.');
  final source = switch (row['gis_placement_source']) {
    'manual' => 'Уточнено вручную',
    'company' => 'По ручной проверке организации',
    'none' => '',
    'snapshot' => 'Данные ГИС ЖКХ',
    _ when row['gis_source'] == 'manual' && !row.containsKey('gis_placement') =>
      'По ручной проверке организации',
    _ when gisPlacement(row) == 'unknown' => '',
    _ => 'Выгрузка ГИС ЖКХ',
  };
  return [source, date].where((s) => s.isNotEmpty).join(' · ');
}

bool gisAssociationOnly(RegistryData row) =>
    row['gis_only_association'] == true &&
    row['registry_status'] != 'confirmed' &&
    gisPlacement(row) != 'absent';
