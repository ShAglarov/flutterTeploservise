import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/offline_cache_store.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/tenant_service.dart';
import 'registry_service.dart';
import 'merged_house.dart';

// Only the server can distinguish a verified absence of an appointment
// from an unresolved address, old data or a homeowners' association.
const gisUnconfirmedStatus = 'gis_unconfirmed';
const gisPossibleLabel = 'УК найдена в другой записи ГИС ЖКХ';
const gisIssuesLabel = 'Расхождения с ГИС ЖКХ';
const gisIssueLabels = {
  'absent': 'не размещен в ГИС ЖКХ',
  'missing': 'В ГИС не указана УК',
  'mismatch': 'В ГИС указана другая УК',
};

bool registryGisPossible(RegistryData? gis) =>
    gis?['status'] == 'unchecked' && gis?['possible_gis_match'] == true;

/// A second GIS record is evidence for review, not a document assigning a UK.
/// Keep the existing address-link workflow and explicit manual choices separate.
String? registryGisRecordLabel(RegistryData? row) {
  if (row == null ||
      row['gis_source'] == 'manual' ||
      registryGisPossible(row) ||
      row['other_record_note'] is! String ||
      (row['other_record_note'] as String).trim().isEmpty) {
    return null;
  }
  return switch (row['other_record_kind']) {
    'candidate' => 'УК у похожего дома · проверьте адрес',
    'conflict' => 'УК по другому адресу · проверьте район',
    'identified' => 'УК найдена во второй записи дома',
    _ => null,
  };
}

const gisUnconfirmedLabel = 'В ГИС указана УК без действующего основания';
const gisUnconfirmedReason =
    'Дом указан за этой УК в выгрузке ГИС ЖКХ. В реестре нет действующего назначения по лицензии, конкурсу или постановлению о временном управлении.';

bool registryGisUnconfirmed(RegistryData? gis) =>
    gis != null &&
    gis['status'] == gisUnconfirmedStatus &&
    gis['gis_only_association'] != true;

/// Read-only projection. Never part of a SavedLocation or an outbox payload.
class RegistryMapSnapshot {
  RegistryMapSnapshot(RegistryData data, {this.cached = false})
    : day = data['date'] as String,
      revision = data['revision'] as int,
      byLocation = {
        for (final item in (data['items'] as List).cast<RegistryData>())
          item['location_id'] as int: item,
      };
  final String day;
  final int revision;
  final bool cached;
  final Map<int, RegistryData> byLocation;
  late final mergedHouses = MergedHouse.index(
    byLocation,
    regional: revision > 0,
  );

  MergedHouse? mergeFor(SavedLocationResponse card) {
    final pair = mergedHouses[card.id];
    return pair != null && pair.accepts(card) ? pair : null;
  }

  late final confirmedPairIds = <int>{
    for (final item in byLocation.values)
      if (item['gis'] case {
        'same_house_confirmed': true,
        'candidate_location_id': int peerId,
        'location_id': int aliasId,
      }) ...[
        peerId,
        aliasId,
      ],
  };

  String? company(SavedLocationResponse loc) =>
      revision == 0 || const {"BLOCK", "ZHD"}.contains(loc.gisHouseKind)
      ? loc.managementCompanyName
      : byLocation[loc.id]?['company_name'] as String?;

  // This is the tenant's observation, never a regional assignment.
  String? gisCompanyFallback(SavedLocationResponse loc) {
    if (const {'BLOCK', 'ZHD'}.contains(loc.gisHouseKind)) return null;
    if (revision > 0 && (company(loc)?.trim().isNotEmpty ?? false)) return null;
    final gis = byLocation[loc.id]?['gis'];
    if (gis == null || gis['gis_source'] == 'invalid') return null;
    final name = (gis['gis_company_name'] as String?)?.trim();
    return name == null || name.isEmpty ? null : name;
  }

  String? gisRecordLabel(int id) =>
      registryGisRecordLabel(byLocation[id]?['gis']);

  String? discrepancyLabel(int id) {
    final gis = byLocation[id]?['gis'];
    if (gis?['gis_source'] == 'manual' && gis?['manual_action'] == 'missing') {
      return gisIssueLabels['missing'];
    }
    if (gis?['status'] == 'missing' && gisRecordLabel(id) != null) {
      return null;
    }
    return gisIssueLabels[gis?['status']];
  }

  bool discrepancy(int id) => discrepancyLabel(id) != null;

  bool gisUnconfirmed(int id) => registryGisUnconfirmed(byLocation[id]?['gis']);
}

String? registryCompanyLabel(
  SavedLocationResponse house,
  RegistryMapSnapshot? snapshot,
) {
  final gis = snapshot?.gisCompanyFallback(house);
  String? name;
  if (gis != null) {
    final manual =
        snapshot!.byLocation[house.id]?['gis']?['gis_source'] == 'manual';
    if (snapshot.gisUnconfirmed(house.id)) {
      final source = manual ? 'по ручной проверке ГИС' : 'по ГИС ЖКХ';
      name = '$gis · $source, в реестре нет действующего основания';
    } else {
      name = manual
          ? '$gis · по ручной проверке ГИС ЖКХ'
          : '$gis · по выгрузке ГИС ЖКХ';
    }
  } else {
    name = snapshot == null
        ? house.managementCompanyName
        : snapshot.company(house);
  }
  if (name == null ||
      name.trim().isEmpty ||
      const {'BLOCK', 'ZHD'}.contains(house.gisHouseKind)) {
    return name;
  }
  if (snapshot == null || snapshot.revision == 0 && gis == null) {
    return '$name · локальные сведения';
  }
  if (!snapshot.cached) return name;
  final day = snapshot.day.split('-').reversed.join('.');
  return '$name · на $day';
}

/// Only expose the new version after every page has arrived. A changing
/// cursor forces a single retry from a clean snapshot, never a partial merge.
Future<RegistryData> loadRegistryChanges(
  RegistryData? saved,
  Future<RegistryData> Function(RegistryData query) fetch,
) async {
  for (var attempt = 0; ; attempt++) {
    final prior = attempt == 0 ? saved : null;
    final since = prior?['cursor'];
    try {
      final rows = <int, RegistryData>{};
      final seen = <int>{};
      var offset = 0;
      RegistryData? first;
      for (;;) {
        final page = await fetch({
          'paged': true,
          'limit': 500,
          'offset': offset,
          'since': ?since,
          if (first != null) 'until': first['cursor'],
          if (first != null) 'base': first['mode'],
        });
        if (first == null && !page.containsKey('mode')) return page;
        final mode = page['mode'];
        if (!const {'snapshot', 'delta'}.contains(mode) ||
            page['offset'] != offset ||
            page['cursor'] is! String ||
            page['total'] is! int ||
            (mode == 'delta' && since == null)) {
          throw const FormatException('Некорректная страница карты');
        }
        if (first == null) {
          first = page;
          if (mode == 'delta') {
            for (final row in (prior!['items'] as List).cast<RegistryData>()) {
              rows[row['location_id'] as int] = row;
            }
            for (final id in (page['deleted_ids'] as List).cast<int>()) {
              rows.remove(id);
            }
          }
        } else {
          for (final field in [
            'cursor',
            'date',
            'revision',
            'local_revision',
            'mode',
            'total',
          ]) {
            if (page[field] != first[field]) {
              throw const FormatException('Версия карты изменилась');
            }
          }
        }
        final items = (page['items'] as List).cast<RegistryData>();
        for (final item in items) {
          final id = item['location_id'] as int;
          if (!seen.add(id)) throw const FormatException('Повтор дома');
          rows[id] = item;
        }
        offset += items.length;
        if (page['has_more'] == true &&
            items.isNotEmpty &&
            offset < page['total']) {
          continue;
        }
        if (page['has_more'] != false || offset != page['total']) {
          throw const FormatException('Неполная загрузка карты');
        }
        return {
          for (final key in [
            'date',
            'revision',
            'local_revision',
            'cursor',
            'unchanged',
          ])
            key: first[key],
          'items': [
            for (final item in rows.values)
              if (item.containsKey('revision'))
                {...item, 'revision': first['revision']}
              else
                item,
          ],
        };
      }
    } on DioException catch (error) {
      if (attempt != 0 || error.response?.statusCode != 409) rethrow;
    }
  }
}

bool readsRegistryMap(PermissionSnapshot p) =>
    p.hasPermission(PermissionKey.savedLocationRead) &&
    p.hasPermission(PermissionKey.managementCompanyRead);

const _collection = 'registry_map_v1';

/// A family isolates even the previous AsyncValue while a new login is loading.
final _stream = StreamProvider.autoDispose
    .family<RegistryMapSnapshot?, OfflineIdentity>((ref, identity) async* {
      final cache = ref.watch(offlineCacheStoreProvider);
      final offline = ref.watch(isOfflineProvider);
      final service = ref.watch(registryServiceProvider);
      final token = CancelToken();
      ref.onDispose(token.cancel);
      final id = identity.folder;
      RegistryData? saved;
      try {
        saved = await cache.getRecord(_collection, id);
        if (!ref.mounted) return;
        if (saved != null) yield RegistryMapSnapshot(saved, cached: true);
      } catch (_) {
        saved = null;
      }
      if (!ref.mounted || offline) return;

      // Serialize refreshes. An event received during a download schedules one
      // follow-up, and cannot overwrite a newer response with an older one.
      final wake = StreamController<void>();
      bool pending = false;
      void refresh() {
        if (pending || !ref.mounted) return;
        pending = true;
        wake.add(null);
      }

      final events = ref
          .read(realtimeEventBusProvider)
          .onEntitiesCoalesced(
            const {'management_company', 'saved_location', 'user_permission'},
            readsFromServer: true,
            window: const Duration(milliseconds: 350),
          )
          .listen((_) => refresh());
      ref.listen(registryRevisionProvider, (prev, next) {
        final version = next.value;
        if (!next.isLoading &&
            version != null &&
            saved != null &&
            ((version['revision'] != null &&
                    version['revision'] != saved['revision']) ||
                (version['date'] != null &&
                    version['date'] != saved['date']))) {
          refresh();
        }
      });
      final timer = Timer.periodic(
        const Duration(minutes: 5),
        (_) => refresh(),
      );
      ref.onDispose(() {
        timer.cancel();
        events.cancel();
        wake.close();
      });
      refresh();
      await for (final _ in wake.stream) {
        if (!ref.mounted) return;
        pending = false;
        try {
          final result = await loadRegistryChanges(
            saved,
            (query) => service.get('/changes', query: query, token: token),
          );
          if (!ref.mounted) return;
          if (result['unchanged'] == true && saved != null) {
            yield RegistryMapSnapshot(saved);
          } else {
            final next = RegistryMapSnapshot(result);
            saved = result;
            yield next;
            if (!ref.mounted) return;
            try {
              await cache.putRecords(_collection, [OfflineRecord(id, result)]);
            } catch (_) {
              // A full disk should not hide a successful online result.
            }
          }
        } on DioException catch (error) {
          if (!ref.mounted) return;
          if (const {401, 403}.contains(error.response?.statusCode)) {
            saved = null;
            yield null;
            try {
              await cache.deleteRecord(_collection, id);
            } catch (_) {}
          } else {
            yield saved == null
                ? null
                : RegistryMapSnapshot(saved, cached: true);
          }
        } catch (_) {
          if (ref.mounted) {
            yield saved == null
                ? null
                : RegistryMapSnapshot(saved, cached: true);
          }
        }
      }
    });

final registryMapProvider = Provider.autoDispose<RegistryMapSnapshot?>((ref) {
  if (!ref.watch(permissionStateProvider.select(readsRegistryMap))) return null;
  final identity = ref.watch(offlineIdentityProvider);
  if (identity.user == null ||
      identity.org == null ||
      identity.org != ref.watch(currentOrganizationProvider)) {
    return null;
  }
  return ref.watch(_stream(identity)).value;
});

void reloadRegistryMap(WidgetRef ref) {
  ref.invalidate(_stream(ref.read(offlineIdentityProvider)));
}
