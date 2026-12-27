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
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final accent = AppTheme.accent(context);
    final actionBlue = isDark ? const Color(0xFF6CB8FF) : accent;
    final screenSize = MediaQuery.sizeOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final narrowLarge = screenSize.width < 460 && textScale > 1.15;
    final compactHeader = narrowLarge || screenSize.width < 380;
    final shortH = screenSize.height < 420;
    final hPad = narrowLarge ? 12.0 : 16.0;
    final dividerColor = onSurface.withAlpha(isDark ? 28 : 22);
    final buttonTextStyle = theme.textTheme.labelLarge?.copyWith(
      fontSize: compactHeader ? 14 : 15,
      fontWeight: FontWeight.w600,
    );

    return Container(
      constraints: BoxConstraints(
        maxHeight: screenSize.height * 0.9,
      ),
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
            if (compactHeader)
              _CompactFilterHeader(
                title: 'Фильтры',
                icon: Icons.filter_list_rounded,
                iconColor: accent,
                dividerColor: dividerColor,
                onClose: () => Navigator.pop(context),
              )
            else
              _WideFilterHeader(
                title: 'Фильтры',
                icon: Icons.filter_list_rounded,
                iconColor: accent,
                actionColor: actionBlue,
                dividerColor: dividerColor,
                onReset: () => filterNotifier.reset(showAll: true),
                onClose: () => Navigator.pop(context),
              ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  hPad,
                  shortH ? 10 : 12,
                  hPad,
                  shortH ? 12 : 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _FilterSectionHeader(
                      'Период',
                      color: secondary,
                      compact: narrowLarge,
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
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
                          fontWeight: FontWeight.w500,
                          color: onSurface,
                        ),
                      ),
                      value: filterState.overdueOnly,
                      onChanged: filterNotifier.setOverdueOnly,
                    ),
                    if (hasRso) ...[
                      const SizedBox(height: 14),
                      _FilterSectionHeader(
                        'Остановленные ресурсы',
                        color: secondary,
                        compact: narrowLarge,
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      ),
                      IosGroupedSection(
                        dividerIndent: narrowLarge ? 48 : 56,
                        children: [
                          SwitchListTile.adaptive(
                            contentPadding: narrowLarge
                                ? const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 2,
                                  )
                                : const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 2,
                                  ),
                            horizontalTitleGap: narrowLarge ? 10 : 12,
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
                                fontWeight: FontWeight.w500,
                                color: onSurface,
                              ),
                            ),
                            value: filterState.stoppedHotWater ?? false,
                            onChanged: (value) => filterNotifier
                                .setStoppedHotWater(value ? true : null),
                          ),
                          SwitchListTile.adaptive(
                            contentPadding: narrowLarge
                                ? const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 2,
                                  )
                                : const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 2,
                                  ),
                            horizontalTitleGap: narrowLarge ? 10 : 12,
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
                                fontWeight: FontWeight.w500,
                                color: onSurface,
                              ),
                            ),
                            value: filterState.stoppedHeating ?? false,
                            onChanged: (value) => filterNotifier
                                .setStoppedHeating(value ? true : null),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _FilterSectionHeader(
                        'Верификация телеметрией',
                        color: secondary,
                        compact: narrowLarge,
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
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
                              isDark
                                  ? AppTheme.red(context)
                                  : const Color(0xFFC62828),
                              Icons.sensors_rounded,
                            ),
                            (
                              IncidentTelemetryFilter.notConfirmed,
                              'Норма на кот.',
                              isDark
                                  ? AppTheme.green(context)
                                  : const Color(0xFF146C2E),
                              Icons.verified_outlined,
                            ),
                            (
                              IncidentTelemetryFilter.relapse,
                              'Рецидив!',
                              isDark
                                  ? AppTheme.red(context)
                                  : const Color(0xFFC62828),
                              Icons.warning_amber_rounded,
                            ),
                          ])
                            _TelemetryFilterPill(
                              label: item.$2,
                              color: item.$3,
                              icon: item.$4,
                              selected: filterState.telemetryFilter == item.$1,
                              onTap: () =>
                                  filterNotifier.setTelemetryFilter(item.$1),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Divider(height: 0.75, thickness: 0.75, color: dividerColor),
            Padding(
              padding: EdgeInsets.fromLTRB(
                hPad,
                shortH ? 8 : 10,
                hPad,
                shortH ? 10 : 14,
              ),
              child: compactHeader
                  ? Row(
                      children: [
                        OutlinedButton(
                          onPressed: () => filterNotifier.reset(showAll: true),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: actionBlue,
                            side: BorderSide(
                              color: actionBlue.withAlpha(isDark ? 125 : 95),
                              width: 1,
                            ),
                            backgroundColor:
                                actionBlue.withAlpha(isDark ? 24 : 14),
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            textStyle: buttonTextStyle,
                          ),
                          child: const Text('Сбросить'),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => Navigator.pop(context),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              textStyle: buttonTextStyle,
                            ),
                            child: const Text('Применить'),
                          ),
                        ),
                      ],
                    )
                  : FilledButton(
                      onPressed: () => Navigator.pop(context),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        textStyle: buttonTextStyle,
                      ),
                      child: const Text('Применить'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterSectionHeader extends StatelessWidget {
  const _FilterSectionHeader(
    this.title, {
    required this.color,
    required this.compact,
    required this.padding,
  });

  final String title;
  final Color color;
  final bool compact;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: compact ? 12.5 : 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.55,
          height: 1.25,
          color: color,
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryInk = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final labelInk = isDark
        ? const Color(0xFF93C5FD)
        : const Color(0xFF0055B3);
    final menuHeight = (MediaQuery.sizeOf(context).height * 0.55).clamp(
      220.0,
      360.0,
    );

    Widget selectedItem({
      required bool active,
      required String label,
      required bool bold,
    }) {
      if (!active) return const SizedBox.shrink();
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 24),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
                height: 1.28,
                color: onSurface,
              ),
              softWrap: true,
            ),
          ),
        ),
      );
    }

    Widget menuItemContent({
      required String label,
      required bool selected,
      bool showDivider = false,
    }) => Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: showDivider
          ? BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: AppTheme.glassBorder(context),
                  width: 0.75,
                ),
              ),
            )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                height: 1.3,
                color: selected ? labelInk : onSurface,
              ),
              softWrap: true,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 20,
            child: selected
                ? Icon(Icons.check_rounded, size: 19, color: labelInk)
                : null,
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Тема обращения',
          floatingLabelBehavior: FloatingLabelBehavior.always,
          floatingLabelStyle: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: labelInk,
          ),
          contentPadding: const EdgeInsets.fromLTRB(12, 12, 10, 10),
          isDense: true,
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            key: const Key('incident_topic_filter'),
            value: selectedKey,
            isExpanded: true,
            isDense: false,
            itemHeight: null,
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              color: secondaryInk,
            ),
            menuMaxHeight: menuHeight,
            borderRadius: BorderRadius.circular(14),
            selectedItemBuilder: (_) => [
              selectedItem(
                active: selectedKey.isEmpty,
                label: 'Все темы',
                bold: false,
              ),
              for (final key in keys)
                selectedItem(
                  active: selectedKey == key,
                  label: topics[key]!,
                  bold: true,
                ),
            ],
            items: [
              DropdownMenuItem(
                value: '',
                child: menuItemContent(
                  label: 'Все темы',
                  selected: selectedKey.isEmpty,
                ),
              ),
              for (int i = 0; i < keys.length; i++)
                DropdownMenuItem(
                  value: keys[i],
                  child: menuItemContent(
                    label: topics[keys[i]]!,
                    selected: selectedKey == keys[i],
                    showDivider:
                        selectedKey != keys[i] &&
                        (i == 0
                            ? selectedKey.isNotEmpty
                            : selectedKey != keys[i - 1]),
                  ),
                ),
            ],
            onChanged: (key) => ref
                .read(incidentFilterProvider.notifier)
                .setGisTopic(topics[key]),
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
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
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
                        ? onSurface.withValues(alpha: 0.82)
                        : const Color(0xFF3E4554)),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? color
                      : (isDark
                          ? onSurface.withValues(alpha: 0.92)
                          : const Color(0xFF1F2430)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WideFilterHeader extends StatelessWidget {
  const _WideFilterHeader({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.actionColor,
    required this.dividerColor,
    required this.onReset,
    required this.onClose,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final Color actionColor;
  final Color dividerColor;
  final VoidCallback onReset;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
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
          padding: const EdgeInsets.fromLTRB(16, 4, 12, 12),
          child: Row(
            children: [
              IosSquircleIcon(icon: icon, color: iconColor, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: onSurface,
                    fontSize: 17.5,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.25,
                  ),
                ),
              ),
              TextButton(
                onPressed: onReset,
                style: TextButton.styleFrom(
                  foregroundColor: actionColor,
                  textStyle: theme.textTheme.labelLarge?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Text('Сбросить'),
              ),
              const SizedBox(width: 4),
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
        Divider(height: 0.75, thickness: 0.75, color: dividerColor),
      ],
    );
  }
}

class _CompactFilterHeader extends StatelessWidget {
  const _CompactFilterHeader({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.dividerColor,
    required this.onClose,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final Color dividerColor;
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
            margin: const EdgeInsets.only(top: 8, bottom: 4),
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: onSurface.withAlpha(55),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 10, 8),
          child: Row(
            children: [
              IosSquircleIcon(icon: icon, color: iconColor, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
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
        Divider(height: 0.75, thickness: 0.75, color: dividerColor),
      ],
    );
  }
}
