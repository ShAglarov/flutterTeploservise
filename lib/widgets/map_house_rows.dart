import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../management_registry/map_registry.dart';
import '../management_registry/house_merge_dialog.dart';
import '../models/location_models.dart';
import '../models/permission_key.dart';
import '../providers/connectivity_provider.dart';
import '../services/permission_service.dart';

/// Directory totals and pagination count local cards, including both members
/// of a pair. Keep the label stable as those cards arrive on different pages.
final mapHasGisPairsProvider = Provider.autoDispose<bool>((ref) {
  final map = ref.watch(registryMapProvider);
  if (map == null) return false;
  if (map.mergedHouses.isNotEmpty) return true;
  if (map.revision == 0) return false;
  return map.byLocation.values.any((item) {
    final gis = item['gis'];
    return gis is Map<String, dynamic> &&
        (registryGisPossible(gis) || gis['same_house_confirmed'] == true);
  });
});

typedef MapHouseCardBuilder =
    Widget Function(BuildContext, SavedLocationResponse);
typedef _Pair = ({
  SavedLocationResponse primary,
  SavedLocationResponse other,
  bool confirmed,
  String? blocked,
});

/// A presentation of the already filtered cards. Never use these rows as
/// pagination cursors, counts, incident targets or a source for editing.
class MapHouseRows {
  MapHouseRows(List<SavedLocationResponse> cards, RegistryMapSnapshot? snapshot)
    : _rows = cards {
    if (cards.length < 2 || snapshot == null) {
      return;
    }
    // Only the explicit, persisted decision collapses the address into a
    // normal row. Keep the highest ranked position even across page breaks.
    // The original list remains the source of the next pagination cursor.
    if (snapshot.mergedHouses.isNotEmpty) {
      final members = {
        for (final card in cards)
          if (snapshot.mergeFor(card) != null) card.id: card,
      };
      final seen = <int>{};
      _rows = [];
      for (final card in cards) {
        final pair = snapshot.mergeFor(card);
        final main = members[pair?.primaryId];
        final other = members[pair?.otherId];
        if (pair == null ||
            main == null ||
            other == null ||
            main.boilerHouseId != other.boilerHouseId) {
          _rows.add(card);
        } else if (seen.add(main.id)) {
          _rows.add(main);
        }
      }
      cards = _rows;
    }
    if (snapshot.cached || snapshot.revision == 0) return;
    Map<int, SavedLocationResponse>? visible;
    final pairs = <int, _Pair>{};
    final conflicts = <int>{};
    for (final card in cards) {
      if (snapshot.mergeFor(card) != null) continue;
      final gis = snapshot.byLocation[card.id]?['gis'];
      if (gis is! Map<String, dynamic>) continue;
      final confirmed = gis['same_house_confirmed'] == true;
      if (!confirmed && !registryGisPossible(gis)) continue;
      final peerId =
          gis[confirmed ? 'candidate_location_id' : 'possible_location_id'];
      if (peerId is! int || peerId == card.id) continue;
      // Most maps have no pairs. Build a lookup only when we encounter one.
      visible ??= {for (final item in cards) item.id: item};
      final peer = visible[peerId];
      if (peer == null) continue;
      final pair = (
        primary: confirmed ? peer : card,
        other: confirmed ? card : peer,
        confirmed: confirmed,
        blocked: gis['house_merge_blocked_reason'] as String?,
      );
      if (!_consistent(pair, snapshot)) continue;
      for (final id in [card.id, peerId]) {
        if (pairs.containsKey(id)) conflicts.add(id);
        pairs[id] = pair;
      }
    }
    if (pairs.isEmpty) return;
    // Keep the higher ranked position, even when the second card came first
    // or arrived on an earlier page. A conflict leaves all cards separate.
    final grouped = <SavedLocationResponse>[];
    for (final card in cards) {
      final pair = pairs[card.id];
      if (pair == null ||
          conflicts.contains(pair.primary.id) ||
          conflicts.contains(pair.other.id)) {
        grouped.add(card);
      } else if (!_byPrimary.containsKey(pair.primary.id)) {
        _byPrimary[pair.primary.id] = pair;
        grouped.add(pair.primary);
      }
    }
    _rows = grouped;
  }

  List<SavedLocationResponse> _rows;
  final _byPrimary = <int, _Pair>{};

  int get length => _rows.length;

  static bool _consistent(_Pair pair, RegistryMapSnapshot snapshot) {
    final a = pair.primary, b = pair.other;
    if (a.gisHouseKind != 'MKD' ||
        b.gisHouseKind != 'MKD' ||
        a.boilerHouseId != b.boilerHouseId ||
        (a.gisUniqueNumber ?? '').isEmpty ||
        (b.gisUniqueNumber ?? '').isEmpty ||
        a.gisUniqueNumber == b.gisUniqueNumber ||
        ((a.cadastralNumber ?? '').isNotEmpty &&
            (b.cadastralNumber ?? '').isNotEmpty &&
            a.cadastralNumber != b.cadastralNumber)) {
      return false;
    }
    final first = snapshot.byLocation[a.id], second = snapshot.byLocation[b.id];
    final left = first?['gis'], right = second?['gis'];
    if (left is! Map ||
        right is! Map ||
        left['location_id'] != a.id ||
        right['location_id'] != b.id ||
        left['address'] != a.name ||
        right['address'] != b.name ||
        left['house_id'] is! int ||
        left['house_id'] != first?['id'] ||
        !const {'manual', 'matched'}.contains(left['link_status']) ||
        right['candidate_gis_number'] != a.gisUniqueNumber ||
        right['candidate_location_id'] != a.id) {
      return false;
    }
    if (pair.confirmed) {
      // After confirmation both rows carry the GIS number from the source
      // of the company. It is not necessarily the number on this card.
      return right['link_status'] == 'manual' &&
          right['house_id'] == left['house_id'] &&
          second?['id'] == first?['id'];
    }
    return left['can_confirm_same_house'] == true &&
        left['gis_number'] == a.gisUniqueNumber &&
        left['possible_gis_number'] == b.gisUniqueNumber &&
        left['possible_gis_address'] == b.name &&
        right['link_status'] == 'unmatched' &&
        right['house_id'] == null &&
        right['gis_number'] == b.gisUniqueNumber &&
        right['candidate_house_id'] == left['house_id'];
  }

  Widget buildItem(
    BuildContext context,
    int index,
    MapHouseCardBuilder builder, {
    bool Function(int id)? hasIncident,
  }) {
    final card = _rows[index];
    final pair = _byPrimary[card.id];
    if (pair == null) return builder(context, card);
    return _HousePair(
      key: ValueKey((card.id, pair.other.id, pair.confirmed)),
      pair: pair,
      builder: builder,
      showIncident: hasIncident?.call(pair.other.id) ?? false,
    );
  }
}

class _HousePair extends ConsumerStatefulWidget {
  const _HousePair({
    super.key,
    required this.pair,
    required this.builder,
    required this.showIncident,
  });
  final _Pair pair;
  final MapHouseCardBuilder builder;
  final bool showIncident;

  @override
  ConsumerState<_HousePair> createState() => _HousePairState();
}

class _HousePairState extends ConsumerState<_HousePair> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final pair = widget.pair;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final showBoth = expanded || widget.showIncident;
    final canEdit =
        pair.blocked == null &&
        (showBoth || pair.confirmed) &&
        ref.watch(
          permissionStateProvider.select(
            (p) =>
                readsRegistryMap(p) &&
                p.hasPermission(PermissionKey.savedLocationUpdate),
          ),
        ) &&
        !ref.watch(isOfflineProvider);
    final canConfirm = canEdit && !pair.confirmed;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: colors.primary.withValues(alpha: .06),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Text(
                  pair.confirmed
                      ? 'Один дом · 2 записи ГИС'
                      : 'Возможно, один дом · 2 записи ГИС',
                  style: theme.textTheme.titleSmall,
                ),
                if (pair.confirmed && canEdit)
                  FilledButton.tonalIcon(
                    onPressed: () =>
                        showHouseMergeDialog(context, pair.primary.id),
                    icon: const Icon(Icons.merge_rounded, size: 18),
                    label: const Text('Объединить в один дом'),
                  ),
                if (!widget.showIncident)
                  TextButton.icon(
                    onPressed: () => setState(() => expanded = !expanded),
                    icon: Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                    ),
                    label: Text(
                      expanded
                          ? 'Свернуть'
                          : pair.confirmed
                          ? 'Показать обе'
                          : 'Сравнить',
                    ),
                  ),
              ],
            ),
          ),
          if (showBoth)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(
                pair.blocked ??
                    (pair.confirmed
                        ? canEdit
                              ? 'Адреса связаны. Выберите основной адрес и верные характеристики, чтобы оставить в поиске один дом.'
                              : 'Адреса связаны. Характеристики ещё не объединены.'
                        : canConfirm
                        ? 'Коды ФИАС разные. Для подтверждения откройте первую карточку и нажмите «Сравнить записи».'
                        : 'Коды ФИАС разные. С реестром связана первая карточка.'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          widget.builder(context, pair.primary),
          if (showBoth) ...[
            const SizedBox(height: 4),
            widget.builder(context, pair.other),
          ],
        ],
      ),
    );
  }
}
