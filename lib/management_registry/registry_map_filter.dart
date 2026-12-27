import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/offline_identity.dart';
import 'map_registry.dart';

const _bases = {
  'license_registry': 'Реестр лицензий',
  'competition': 'Конкурс',
  'temporary_order': 'Временное управление',
  'association': 'ТСЖ, ТСН или кооператив',
};

class RegistryPointFilter {
  const RegistryPointFilter({
    this.company,
    this.basis,
    this.discrepancies = false,
    this.gisUnconfirmed = false,
  });
  final int? company;
  final String? basis;
  final bool discrepancies;
  final bool gisUnconfirmed;

  bool get active =>
      company != null || basis != null || discrepancies || gisUnconfirmed;

  bool accepts(int id, RegistryMapSnapshot? map) {
    if (!active) return true;
    final row = map?.displayAssignment(id);
    return row != null &&
        (company == null || company == row['company_id']) &&
        (basis == null || basis == row['basis']) &&
        (!discrepancies || map!.discrepancy(id)) &&
        (!gisUnconfirmed || map!.gisUnconfirmed(id));
  }
}

class _Filter extends Notifier<RegistryPointFilter> {
  @override
  RegistryPointFilter build() {
    ref.watch(offlineIdentityProvider);
    ref.watch(registryMapProvider.select((map) => (map?.revision ?? 0) > 0));
    return const RegistryPointFilter();
  }

  void apply(RegistryPointFilter value) => state = value;
}

final registryPointFilterProvider =
    NotifierProvider.autoDispose<_Filter, RegistryPointFilter>(_Filter.new);

class RegistryPointFilterButton extends ConsumerWidget {
  const RegistryPointFilterButton({super.key, required this.onChanged});
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(registryPointFilterProvider);
    return IconButton.filledTonal(
      tooltip: filter.active
          ? 'Изменить фильтр по управлению'
          : 'Фильтр по управлению',
      isSelected: filter.active,
      icon: const Icon(Icons.filter_list),
      selectedIcon: const Icon(Icons.filter_alt),
      onPressed: () async {
        final identity = ref.read(offlineIdentityProvider);
        final result = await showDialog<RegistryPointFilter>(
          context: context,
          builder: (_) => _FilterDialog(initial: filter, identity: identity),
        );
        if (!context.mounted ||
            result == null ||
            ref.read(offlineIdentityProvider) != identity) {
          return;
        }
        ref.read(registryPointFilterProvider.notifier).apply(result);
        onChanged();
      },
    );
  }
}

class _FilterDialog extends ConsumerStatefulWidget {
  const _FilterDialog({required this.initial, required this.identity});
  final RegistryPointFilter initial;
  final OfflineIdentity identity;
  @override
  ConsumerState<_FilterDialog> createState() => _FilterDialogState();
}

class _FilterDialogState extends ConsumerState<_FilterDialog> {
  late int? company = widget.initial.company;
  late String? basis = widget.initial.basis;
  late bool discrepancies = widget.initial.discrepancies;
  late bool gisUnconfirmed = widget.initial.gisUnconfirmed;

  @override
  Widget build(BuildContext context) {
    final map = ref.watch(registryMapProvider);
    if (map == null ||
        map.revision == 0 ||
        ref.watch(offlineIdentityProvider) != widget.identity) {
      return AlertDialog(
        title: const Text('Данные карты изменились'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Закрыть'),
          ),
        ],
      );
    }
    final companies = <int, String>{
      for (final item in map.byLocation.values)
        if (item['company_id'] is int && item['company_name'] is String)
          item['company_id']: item['company_name'],
    };
    final options = companies.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final next = RegistryPointFilter(
      company: company,
      basis: basis,
      discrepancies: discrepancies,
      gisUnconfirmed: gisUnconfirmed,
    );
    final count = map.byLocation.keys.where((id) {
      if (!next.accepts(id, map)) return false;
      final primary = map.mergedHouses[id]?.primaryId;
      return primary == null || primary == id || !next.accepts(primary, map);
    }).length;
    return AlertDialog(
      scrollable: true,
      title: const Text('Управление домами'),
      content: SizedBox(
        width: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButton<int>(
              value: company ?? 0,
              isExpanded: true,
              items: [
                const DropdownMenuItem(
                  value: 0,
                  child: Text('Все организации'),
                ),
                if (company != null && !companies.containsKey(company))
                  DropdownMenuItem(
                    value: company,
                    child: const Text('УО выбыла'),
                  ),
                for (final option in options)
                  DropdownMenuItem(
                    value: option.key,
                    child: Text(option.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: gisUnconfirmed
                  ? null
                  : (v) => setState(() => company = v == 0 ? null : v),
            ),
            DropdownButton<String>(
              value: basis ?? '',
              isExpanded: true,
              items: [
                const DropdownMenuItem(value: '', child: Text('Все основания')),
                for (final option in _bases.entries)
                  DropdownMenuItem(
                    value: option.key,
                    child: Text(option.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: gisUnconfirmed
                  ? null
                  : (v) => setState(() => basis = v == '' ? null : v),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: discrepancies,
              onChanged: (v) => setState(() {
                discrepancies = v ?? false;
                if (discrepancies) gisUnconfirmed = false;
              }),
              title: const Text(gisIssuesLabel),
              subtitle: const Text(
                'Дом отсутствует, УК не указана или отличается от указанной в документах.',
              ),
            ),
            if (gisUnconfirmed || map.byLocation.keys.any(map.gisUnconfirmed))
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: gisUnconfirmed,
                onChanged: (v) => setState(() {
                  gisUnconfirmed = v ?? false;
                  if (gisUnconfirmed) {
                    discrepancies = false;
                    company = null;
                    basis = null;
                  }
                }),
                title: const Text(gisUnconfirmedLabel),
              ),
            Text(
              next.active
                  ? 'Домов по данным вашей организации — $count'
                  : 'Вся карта вашей организации',
            ),
            if (map.cached)
              Text('Сохранено на ${map.day.split("-").reversed.join(".")}'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, const RegistryPointFilter()),
          child: const Text('Сбросить'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, next),
          child: const Text('Применить'),
        ),
      ],
    );
  }
}
