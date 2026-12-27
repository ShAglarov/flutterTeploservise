import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/incident_models.dart';
import '../providers/incident_providers.dart';
import '../services/tenant_service.dart';
import '../utils/app_theme.dart';
import '../utils/incident_search.dart';
import 'ios_ui.dart';

class IncidentFilterSheet extends ConsumerWidget {
  const IncidentFilterSheet({super.key, this.matchesScope});

  final bool Function(IncidentResponse)? matchesScope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filterState = ref.watch(incidentFilterProvider);
    final filterNotifier = ref.read(incidentFilterProvider.notifier);
    final hasRso = ref.watch(currentOrganizationFunctionProvider).hasRso;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondary = isDark
        ? const Color(0xFFD1D1D6)
        : const Color(0xFF484852);
    final accent = AppTheme.accent(context);
    final screenSize = MediaQuery.sizeOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final narrowLarge = screenSize.width < 460 && textScale > 1.15;
    final shortH = screenSize.height < 420;
    final hPad = narrowLarge ? 12.0 : 16.0;

    return Container(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (narrowLarge || screenSize.width < 360)
              _CompactFilterHeader(
                title: 'Фильтры',
                icon: Icons.filter_list_rounded,
                iconColor: accent,
                onReset: () => filterNotifier.reset(showAll: true),
                onClose: () => Navigator.pop(context),
              )
            else
              IosSheetHeader(
                title: 'Фильтры',
                icon: Icons.filter_list_rounded,
                iconColor: accent,
                actions: [
                  TextButton(
                    onPressed: () => filterNotifier.reset(showAll: true),
                    child: const Text('Сбросить'),
                  ),
                ],
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  hPad,
                  shortH ? 10 : 14,
                  hPad,
                  shortH ? 14 : 20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const IosSectionHeader(
                      'Период',
                      padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
                    ),
                    IosSegmentedControl<IncidentPeriod>(
                      segments: const {
                        IncidentPeriod.allTime: 'Всё время',
                        IncidentPeriod.today: 'Сегодня',
                        IncidentPeriod.thisWeek: 'Неделя',
                      },
                      selected: filterState.period,
                      unselectedTextColor: secondary,
                      onChanged: filterNotifier.setPeriod,
                    ),
                    _TopicFilter(matchesScope: matchesScope),
                    const SizedBox(height: 12),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: narrowLarge ? 2 : 6,
                      ),
                      horizontalTitleGap: narrowLarge ? 10 : null,
                      secondary: IosSquircleIcon(
                        icon: Icons.schedule_rounded,
                        color: AppTheme.red(context),
                        size: narrowLarge ? 28 : 30,
                      ),
                      title: Text(
                        'Только просроченные',
                        style: TextStyle(
                          fontSize: narrowLarge ? 14.5 : 15,
                          height: 1.25,
                          color: onSurface,
                        ),
                      ),
                      value: filterState.overdueOnly,
                      onChanged: filterNotifier.setOverdueOnly,
                    ),
                    if (hasRso) ...[
                      const SizedBox(height: 16),
                      IosGroupedSection(
                        header: 'Остановленные ресурсы',
                        dividerIndent: narrowLarge ? 48 : 56,
                        children: [
                          SwitchListTile.adaptive(
                            contentPadding: narrowLarge
                                ? const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 2,
                                  )
                                : null,
                            horizontalTitleGap: narrowLarge ? 10 : null,
                            secondary: IosSquircleIcon(
                              icon: Icons.water_drop_rounded,
                              color: accent,
                              size: narrowLarge ? 28 : 30,
                            ),
                            title: Text(
                              'Горячая вода (ГВС)',
                              style: TextStyle(
                                fontSize: narrowLarge ? 14.5 : 15,
                                height: 1.25,
                                color: onSurface,
                              ),
                            ),
                            value: filterState.stoppedHotWater ?? false,
                            onChanged: (value) =>
                                filterNotifier.setStoppedHotWater(value ? true : null),
                          ),
                          SwitchListTile.adaptive(
                            contentPadding: narrowLarge
                                ? const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 2,
                                  )
                                : null,
                            horizontalTitleGap: narrowLarge ? 10 : null,
                            secondary: IosSquircleIcon(
                              icon: Icons.local_fire_department_rounded,
                              color: AppTheme.red(context),
                              size: narrowLarge ? 28 : 30,
                            ),
                            title: Text(
                              'Отопление',
                              style: TextStyle(
                                fontSize: narrowLarge ? 14.5 : 15,
                                height: 1.25,
                                color: onSurface,
                              ),
                            ),
                            value: filterState.stoppedHeating ?? false,
                            onChanged: (value) =>
                                filterNotifier.setStoppedHeating(value ? true : null),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const IosSectionHeader(
                        'Верификация телеметрией',
                        padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final item in [
                            (
                              IncidentTelemetryFilter.all,
                              'Все',
                              accent,
                              Icons.all_inclusive_rounded,
                            ),
                            (
                              IncidentTelemetryFilter.confirmed,
                              'Подтверждено',
                              isDark ? AppTheme.red(context) : const Color(0xFFC62828),
                              Icons.sensors_rounded,
                            ),
                            (
                              IncidentTelemetryFilter.notConfirmed,
                              'Норма на кот.',
                              isDark ? AppTheme.green(context) : const Color(0xFF146C2E),
                              Icons.verified_outlined,
                            ),
                            (
                              IncidentTelemetryFilter.relapse,
                              'Рецидив!',
                              isDark ? AppTheme.red(context) : const Color(0xFFC62828),
                              Icons.warning_amber_rounded,
                            ),
                          ])
                            _TelemetryFilterPill(
                              label: item.$2,
                              color: item.$3,
                              icon: item.$4,
                              selected: filterState.telemetryFilter == item.$1,
                              onTap: () => filterNotifier.setTelemetryFilter(item.$1),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Применить'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopicFilter extends ConsumerWidget {
  const _TopicFilter({this.matchesScope});

  final bool Function(IncidentResponse)? matchesScope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(incidentFilterProvider.select((s) => s.gisTopic));
    final records = ref.watch(allIncidentsProvider).asData?.value ?? const [];
    final topics = <String, String>{};
    for (final item in records) {
      if (matchesScope?.call(item) == false) continue;
      final key = incidentTopicKey(item.gisTopic);
      if (key.isNotEmpty) {
        topics.putIfAbsent(key, () => incidentTopicLabel(item.gisTopic));
      }
    }
    if (selected.isEmpty && topics.length < 2) return const SizedBox.shrink();
    // Активный фильтр можно снять, даже если его последнее обращение удалено.
    final selectedKey = incidentTopicKey(selected);
    if (selectedKey.isNotEmpty) topics[selectedKey] = selected;
    final keys = topics.keys.toList()..sort();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: InputDecorator(
        decoration: const InputDecoration(labelText: 'Тема обращения'),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            key: const Key('incident_topic_filter'),
            value: selectedKey,
            isExpanded: true,
            isDense: true,
            menuMaxHeight: 360,
            borderRadius: BorderRadius.circular(14),
            items: [
              const DropdownMenuItem(value: '', child: Text('Все темы')),
              for (final key in keys)
                DropdownMenuItem(
                  value: key,
                  child: Text(topics[key]!, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (key) =>
                ref.read(incidentFilterProvider.notifier).setGisTopic(topics[key]),
          ),
        ),
      ),
    );
  }
}

class _TelemetryFilterPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _TelemetryFilterPill({
    required this.label,
    required this.color,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Material(
      color: selected
          ? color.withAlpha(isDark ? 48 : 28)
          : (isDark ? Colors.white.withAlpha(14) : Colors.black.withAlpha(9)),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? color.withAlpha(isDark ? 120 : 95)
                  : AppTheme.glassBorder(context),
              width: selected ? 1.0 : 0.75,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: selected
                    ? color
                    : (isDark
                        ? onSurface.withValues(alpha: 0.78)
                        : const Color(0xFF484852)),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? color
                      : (isDark
                          ? onSurface.withValues(alpha: 0.9)
                          : const Color(0xFF2C2C32)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactFilterHeader extends StatelessWidget {
  const _CompactFilterHeader({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.onReset,
    required this.onClose,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onReset;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: onSurface.withAlpha(55),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 12, 4),
          child: Row(
            children: [
              IosSquircleIcon(icon: icon, color: iconColor, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: onSurface,
                    fontSize: 17,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IosCircleIconButton(
                icon: Icons.close_rounded,
                tooltip: 'Закрыть',
                size: 32,
                iconSize: 18,
                onPressed: onClose,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 12, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onReset,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Сбросить'),
            ),
          ),
        ),
        Divider(height: 0.75, thickness: 0.75, color: onSurface.withAlpha(18)),
      ],
    );
  }
}
