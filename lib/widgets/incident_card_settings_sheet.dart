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
              _CompactFieldsHeader(
                title: 'Поля карточки',
                icon: Icons.tune_rounded,
                iconColor: accent,
                dividerColor: dividerColor,
                onClose: () => Navigator.pop(context),
              )
            else
              _WideFieldsHeader(
                title: 'Поля карточки',
                subtitle: 'Заголовок и статус показываются всегда',
                subtitleColor: secondary,
                icon: Icons.tune_rounded,
                iconColor: accent,
                actionColor: actionBlue,
                dividerColor: dividerColor,
                onReset: notifier.resetToDefaults,
                onClose: () => Navigator.pop(context),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(
                  hPad,
                  shortH ? 8 : 10,
                  hPad,
                  shortH ? 8 : 12,
                ),
                children: [
                  if (compactHeader)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                      child: Text(
                        'Заголовок и статус показываются всегда',
                        style: TextStyle(
                          color: secondary,
                          fontSize: 12.5,
                          height: 1.32,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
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
                              : const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                          horizontalTitleGap: narrowLarge ? 10 : 12,
                          value: visibility[field.key] ?? true,
                          onChanged: (value) => notifier.toggle(field.key, value),
                          title: Text(
                            field.label,
                            style: TextStyle(
                              color: onSurface,
                              fontSize: narrowLarge ? 14.5 : 15.5,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              field.description,
                              style: TextStyle(
                                color: secondary,
                                fontSize: narrowLarge ? 12.5 : 13.5,
                                height: 1.34,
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
                          onPressed: notifier.resetToDefaults,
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
                            child: const Text('Готово'),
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
                      child: const Text('Готово'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WideFieldsHeader extends StatelessWidget {
  const _WideFieldsHeader({
    required this.title,
    required this.subtitle,
    required this.subtitleColor,
    required this.icon,
    required this.iconColor,
    required this.actionColor,
    required this.dividerColor,
    required this.onReset,
    required this.onClose,
  });

  final String title;
  final String subtitle;
  final Color subtitleColor;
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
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
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: subtitleColor,
                        fontSize: 13.5,
                        height: 1.32,
                      ),
                    ),
                  ],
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

class _CompactFieldsHeader extends StatelessWidget {
  const _CompactFieldsHeader({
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
