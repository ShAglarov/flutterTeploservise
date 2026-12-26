import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../utils/app_theme.dart';
import 'settings_catalog.dart';
import 'settings_ios_widgets.dart';
import '../../widgets/ios_ui.dart';

/// Экран выбранной категории настроек (для мобильного push-перехода).
///
/// Принимает [categoryBuilder] с [WidgetRef], чтобы реактивные виджеты
/// (тема, подложка карты, очередь синхронизации, права) мгновенно
/// перерисовывались прямо на экране категории.
class SettingsCategoryScreen extends ConsumerWidget {
  final SettingsCategory Function(BuildContext context, WidgetRef ref)
      categoryBuilder;
  final String? highlightedEntryId;

  const SettingsCategoryScreen({
    super.key,
    required this.categoryBuilder,
    this.highlightedEntryId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final category = categoryBuilder(context, ref);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final scaledTitle = MediaQuery.textScalerOf(context).scale(16.5);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: scaledTitle > 19.5 ? 68 : null,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: onSurface, size: 20),
          tooltip: 'Назад',
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          category.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: onSurface,
            fontWeight: FontWeight.w600,
            fontSize: 16.5,
            height: 1.15,
          ),
        ),
        centerTitle: true,
      ),
      body: SettingsCategoryBody(
        category: category,
        highlightedEntryId: highlightedEntryId,
        showIntroTitle: false,
      ),
    );
  }
}

/// Тело категории с вводной карточкой и сгруппированными подкатегориями.
///
/// Используется как на отдельном [SettingsCategoryScreen] (мобильные),
/// так и в правой панели двухколоночного Split View на широких экранах.
class SettingsCategoryBody extends StatefulWidget {
  final SettingsCategory category;
  final String? highlightedEntryId;
  final EdgeInsetsGeometry padding;
  final bool showIntroTitle;

  const SettingsCategoryBody({
    super.key,
    required this.category,
    this.highlightedEntryId,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 36),
    this.showIntroTitle = true,
  });

  @override
  State<SettingsCategoryBody> createState() => _SettingsCategoryBodyState();
}

class _SettingsCategoryBodyState extends State<SettingsCategoryBody> {
  String? _activeHighlightId;
  Timer? _highlightTimer;
  final Map<String, GlobalKey> _entryKeys = {};

  @override
  void initState() {
    super.initState();
    _triggerHighlightIfNeeded(widget.highlightedEntryId);
  }

  @override
  void didUpdateWidget(covariant SettingsCategoryBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.highlightedEntryId != oldWidget.highlightedEntryId ||
        widget.category.id != oldWidget.category.id) {
      _triggerHighlightIfNeeded(widget.highlightedEntryId);
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    super.dispose();
  }

  void _triggerHighlightIfNeeded(String? entryId) {
    _highlightTimer?.cancel();
    _activeHighlightId = entryId;
    if (entryId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _activeHighlightId != entryId) return;
      final ctx = _entryKeys[entryId]?.currentContext;
      if (ctx != null && mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: 0.25,
        );
      }
      _highlightTimer = Timer(const Duration(milliseconds: 1400), () {
        if (mounted && _activeHighlightId == entryId) {
          setState(() => _activeHighlightId = null);
        }
      });
    });
  }

  Widget _buildEntryTile(
    BuildContext context, {
    required SettingsEntry entry,
    required Color accent,
    required bool isDark,
  }) {
    Color? statusColor;
    var splitStatusDesc = false;
    if (entry.id == 'sync_queue') {
      if (entry.subtitle.startsWith('Всё отправлено')) {
        statusColor =
            isDark ? const Color(0xFF6EE794) : const Color(0xFF156E31);
        splitStatusDesc = true;
      } else if (entry.badgeIsError ||
          entry.subtitle.startsWith('Не удалось')) {
        statusColor =
            isDark ? const Color(0xFFFF6961) : const Color(0xFFB42318);
      } else if (entry.subtitle.startsWith('Не отправлено:') ||
          entry.subtitle.startsWith('Проверяем')) {
        statusColor =
            isDark ? const Color(0xFF6CB8FF) : const Color(0xFF0052AD);
      }
    }

    return _wrapHighlight(
      entry: entry,
      isHighlighted: _activeHighlightId == entry.id,
      accent: accent,
      isDark: isDark,
      child: entry.customBuilder != null
          ? entry.customBuilder!(context)
          : SettingsNavTile(
              icon: entry.icon,
              iconColor: entry.iconColor,
              title: entry.title,
              subtitle: entry.subtitle,
              trailingText: entry.trailingText,
              badgeCount: entry.badgeCount,
              badgeIsError: entry.badgeIsError,
              showChevron: entry.showChevron,
              isDestructive: entry.isDestructive,
              relaxed: true,
              subtitleStatusColor: statusColor,
              splitStatusDescription: splitStatusDesc,
              onTap: entry.action(context),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final visibleSubgroups =
        widget.category.subgroups.where((g) => g.hasVisibleEntries).toList();

    return Align(
      alignment: Alignment.topCenter,
      child: IosAdaptiveBody(
        child: ListView(
          padding: widget.padding,
          children: [
            SettingsCategoryIntroCard(
              category: widget.category,
              showTitle: widget.showIntroTitle,
            ),
            SizedBox(height: widget.showIntroTitle ? 20 : 18),
            for (int gIdx = 0; gIdx < visibleSubgroups.length; gIdx++) ...[
              if (visibleSubgroups[gIdx].title != null &&
                  visibleSubgroups[gIdx].title!.isNotEmpty)
                SettingsSectionLabel(visibleSubgroups[gIdx].title!),
              ..._buildSubgroupCards(
                context,
                subgroup: visibleSubgroups[gIdx],
                accent: accent,
                isDark: isDark,
              ),
              if (gIdx < visibleSubgroups.length - 1)
                SizedBox(
                  height: (visibleSubgroups[gIdx].footer != null &&
                          visibleSubgroups[gIdx].footer!.isNotEmpty)
                      ? 24
                      : 20,
                ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildSubgroupCards(
    BuildContext context, {
    required SettingsSubgroup subgroup,
    required Color accent,
    required bool isDark,
  }) {
    final entries = subgroup.visibleEntries;
    final dividerIndent = entries.any((e) => e.isInlineWidget) ? 16.0 : 60.0;
    final footer = subgroup.footer;
    final hasFooter = footer != null && footer.isNotEmpty;
    final isStandaloneFooter =
        hasFooter && footer.startsWith('Версия приложения:');

    // В «Данные и офлайн» пояснение относится к полной пересинхронизации,
    // поэтому визуально отделяем выгрузку локальной БД ниже карточки с примечанием.
    if (widget.category.id == 'sync_network' && hasFooter && !isStandaloneFooter) {
      final dumpIdx = entries.indexWhere((e) => e.id == 'local_db_dump');
      if (dumpIdx > 0) {
        final primaryEntries = entries.sublist(0, dumpIdx);
        final secondaryEntries = entries.sublist(dumpIdx);
        return [
          SettingsGlassGroup(
            dividerIndent: dividerIndent,
            footer: footer,
            children: [
              for (final entry in primaryEntries)
                _buildEntryTile(
                  context,
                  entry: entry,
                  accent: accent,
                  isDark: isDark,
                ),
            ],
          ),
          const SizedBox(height: 12),
          SettingsGlassGroup(
            dividerIndent: dividerIndent,
            children: [
              for (final entry in secondaryEntries)
                _buildEntryTile(
                  context,
                  entry: entry,
                  accent: accent,
                  isDark: isDark,
                ),
            ],
          ),
        ];
      }
    }

    return [
      SettingsGlassGroup(
        dividerIndent: dividerIndent,
        footer: hasFooter && !isStandaloneFooter ? footer : null,
        children: [
          for (final entry in entries)
            _buildEntryTile(
              context,
              entry: entry,
              accent: accent,
              isDark: isDark,
            ),
        ],
      ),
      if (isStandaloneFooter) SettingsSectionFooter(footer),
    ];
  }

  Widget _wrapHighlight({
    required SettingsEntry entry,
    required bool isHighlighted,
    required Color accent,
    required bool isDark,
    required Widget child,
  }) {
    final key = _entryKeys.putIfAbsent(entry.id, () => GlobalKey());
    return AnimatedContainer(
      key: key,
      duration: const Duration(milliseconds: 350),
      color: isHighlighted
          ? accent.withAlpha(isDark ? 45 : 28)
          : Colors.transparent,
      child: child,
    );
  }
}
