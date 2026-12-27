import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/incident_card_settings.dart';
import '../services/tenant_service.dart';
import '../utils/app_theme.dart';
import 'ios_ui.dart';

/// Тумблеры «какие поля показывать в карточке инцидента».
///
/// Стиль повторяет [IncidentFilterSheet]: та же ручка, тот же заголовок со
/// «Сбросить», та же кнопка внизу — чтобы два листа с соседних кнопок в
/// AppBar не выглядели из разных приложений.
class IncidentCardSettingsSheet extends ConsumerWidget {
  const IncidentCardSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visibility = ref.watch(incidentCardSettingsProvider);
    final notifier = ref.read(incidentCardSettingsProvider.notifier);
    final hasRso = ref.watch(currentOrganizationFunctionProvider).hasRso;
    const rsoOnlyKeys = {
      'location',
      'stoppedServices',
      'boilerChips',
      'population',
      'telemetryVerification',
    };
    final visibleFields = hasRso
        ? kIncidentCardFields
        : kIncidentCardFields
            .where((f) => !rsoOnlyKeys.contains(f.key))
            .toList(growable: false);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final secondary = isDark
        ? const Color(0xFFD1D1D6)
        : const Color(0xFF44444C);
    final accent = AppTheme.accent(context);
    final screenSize = MediaQuery.sizeOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final narrowLarge = screenSize.width < 460 && textScale > 1.15;
    final compactHeader = narrowLarge || screenSize.width < 380;
    final shortH = screenSize.height < 420;
    final hPad = narrowLarge ? 12.0 : 16.0;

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
              _CompactFieldsHeader(
                title: 'Поля карточки',
                subtitle: 'Заголовок и статус показываются всегда',
                subtitleColor: secondary,
                icon: Icons.tune_rounded,
                iconColor: accent,
                onReset: notifier.resetToDefaults,
                onClose: () => Navigator.pop(context),
              )
            else
              IosSheetHeader(
                title: 'Поля карточки',
                subtitle: 'Заголовок и статус показываются всегда',
                subtitleMaxLines: 2,
                icon: Icons.tune_rounded,
                iconColor: accent,
                actions: [
                  TextButton(
                    onPressed: notifier.resetToDefaults,
                    child: const Text('Сбросить'),
                  ),
                ],
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(
                  hPad,
                  shortH ? 8 : 12,
                  hPad,
                  shortH ? 8 : 12,
                ),
                children: [
                  IosGroupedSection(
                    dividerIndent: narrowLarge ? 48 : 56,
                    children: [
                      for (final field in visibleFields)
                        SwitchListTile.adaptive(
                          contentPadding: narrowLarge
                              ? const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                )
                              : null,
                          horizontalTitleGap: narrowLarge ? 10 : null,
                          value: visibility[field.key] ?? true,
                          onChanged: (value) => notifier.toggle(field.key, value),
                          title: Text(
                            field.label,
                            style: TextStyle(
                              color: onSurface,
                              fontSize: narrowLarge ? 14.5 : 15,
                              height: 1.25,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              field.description,
                              style: TextStyle(
                                color: secondary,
                                fontSize: 12.5,
                                height: 1.32,
                              ),
                            ),
                          ),
                          secondary: IosSquircleIcon(
                            icon: field.icon,
                            color: accent,
                            size: narrowLarge ? 28 : 30,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                hPad,
                shortH ? 6 : 4,
                hPad,
                shortH ? 10 : 16,
              ),
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Готово'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactFieldsHeader extends StatelessWidget {
  const _CompactFieldsHeader({
    required this.title,
    required this.subtitle,
    required this.subtitleColor,
    required this.icon,
    required this.iconColor,
    required this.onReset,
    required this.onClose,
  });

  final String title;
  final String subtitle;
  final Color subtitleColor;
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
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
          child: Text(
            subtitle,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: subtitleColor,
              fontSize: 12.5,
              height: 1.3,
            ),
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
