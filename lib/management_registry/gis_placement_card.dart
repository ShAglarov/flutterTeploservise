part of 'management_registry_screen.dart';

/// The housing row and its manager are separate observations. Keep the
/// management comparison below the status, or in details for an association.
class _GisPlacementCard extends ConsumerWidget {
  const _GisPlacementCard({
    required this.gis,
    required this.editId,
    required this.nameInHeader,
    required this.onMap,
    required this.showReport,
    required this.comparison,
  });

  final RegistryData gis;
  final int? editId;
  final bool nameInHeader, onMap, showReport;
  final Widget? comparison;

  Future<void> _change(
    BuildContext context,
    WidgetRef ref, {
    bool manager = false,
  }) async {
    final id = editId;
    if (id == null) return;
    final saved = await (manager
        ? showGisManualDialog(context, id)
        : showGisPlacementDialog(context, id, gis));
    if (!saved || !context.mounted) return;
    reloadRegistryMap(ref);
    ref.invalidate(registryGisReportProvider);
    ref.invalidate(registryPageProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          manager
              ? 'Сведения об организации обновлены'
              : 'Статус дома сохранён в вашей организации',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final placement = gisPlacement(gis);
    final absent = placement == 'absent';
    final association = gisAssociationOnly(gis);
    final original = _map(gis['gis_placement_original']);
    final origin = gisPlacementSource(gis);
    final manual = gisPlacementManual(gis);
    final canEdit = editId != null && gis['can_set_gis_placement'] == true;
    final accent = switch (placement) {
      'placed' => AppTheme.green(context),
      'absent' => AppTheme.red(context),
      _ => colors.onSurfaceVariant,
    };
    final compact =
        absent || (association && registryGisRecordLabel(gis) == null);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final details = <String>[
      if (!onMap && _text(gis['address']).isNotEmpty) _text(gis['address']),
      if (absent && !manual && _text(gis['reason']).isNotEmpty)
        _text(gis['reason']),
      if (absent &&
          !nameInHeader &&
          manual &&
          _text(original['gis_company_name']).isNotEmpty)
        'В прежних сведениях ГИС — ${original['gis_company_name']}',
      if (!absent && !nameInHeader && association)
        _text(gis['gis_company_name']),
      if (gis['gis_placement_new_export'] == true)
        'Загружены более свежие данные. Проверьте ручную отметку.',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: accent.withAlpha(
                theme.brightness == Brightness.dark ? 24 : 14,
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accent.withAlpha(55)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 11, 12, 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        switch (placement) {
                          'placed' => Icons.check_circle_rounded,
                          'absent' => Icons.cancel_outlined,
                          _ => Icons.help_outline_rounded,
                        },
                        size: 20,
                        color: accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              gisPlacementLabel(gis),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (origin.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(origin, style: style),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  for (final line in details)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(line, style: style),
                    ),
                  if (canEdit)
                    TextButton.icon(
                      key: Key('gis-placement-card-$editId'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        alignment: Alignment.centerLeft,
                      ),
                      onPressed: () => _change(context, ref),
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('Изменить статус дома'),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (!compact && comparison != null) ...[
          const SizedBox(height: 8),
          comparison!,
        ] else if (compact && (association || showReport || manual))
          ExpansionTile(
            key: ValueKey('gis-placement-details-${gis['location_id']}'),
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            collapsedShape: const Border(),
            dense: true,
            title: Text(
              association ? 'Сведения об организации' : 'Подробности сверки',
              style: theme.textTheme.labelLarge,
            ),
            expandedAlignment: Alignment.centerLeft,
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (association) ...[
                Text(
                  gis['gis_source'] == 'manual'
                      ? 'Организация указана вручную в вашей организации.'
                      : 'Сведения об управлении взяты из ГИС ЖКХ.',
                  style: style,
                ),
                if (_text(gis['gis_ogrn']).isNotEmpty)
                  SelectableText('ОГРН ${gis['gis_ogrn']}'),
                if (_text(gis['gis_inn']).isNotEmpty)
                  SelectableText('ИНН ${gis['gis_inn']}'),
                if (editId != null)
                  TextButton.icon(
                    onPressed: () => _change(context, ref, manager: true),
                    icon: const Icon(Icons.business_outlined, size: 18),
                    label: const Text('Изменить организацию'),
                  ),
              ],
              if (absent && manual)
                Text(
                  'При возврате к данным выгрузки ручная отметка будет снята. Сведения об управлении сохранятся.',
                  style: style,
                ),
              if (showReport &&
                  !ref.watch(isOfflineProvider) &&
                  !ref.exists(registryGisReportProvider))
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const RegistryGisReportScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.compare_arrows_rounded, size: 18),
                  label: const Text('Сверка по всем домам'),
                ),
            ],
          ),
      ],
    );
  }
}
