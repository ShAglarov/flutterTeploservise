import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/organization_models.dart';
import '../providers/organization_providers.dart';
import '../services/registry_access_service.dart';
import '../services/tenant_service.dart';
import '../utils/app_theme.dart';
import '../utils/error_message_mapper.dart';
import '../utils/network_errors.dart';
import '../widgets/ios_ui.dart';
import '../widgets/offline_guard.dart';
import '../widgets/organization_function_selector.dart';
import 'backups_screen.dart';
import 'organization_form_screen.dart';

enum _OrganizationFilter { all, active, inactive }

/// Список организаций системы — экран владельца сервиса (суперадмина).
class OrganizationsScreen extends ConsumerStatefulWidget {
  const OrganizationsScreen({super.key});

  @override
  ConsumerState<OrganizationsScreen> createState() =>
      _OrganizationsScreenState();
}

class _OrganizationsScreenState extends ConsumerState<OrganizationsScreen> {
  final TextEditingController _searchController = TextEditingController();
  _OrganizationFilter _filter = _OrganizationFilter.all;
  bool _onlyRegistryEditors = false;

  void _refresh() {
    ref.invalidate(organizationsProvider);
    if (TenantService.isSuperadmin) ref.invalidate(registryAccessSummaryProvider);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Color _secondaryTextColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFFD1D1D6)
          : const Color(0xFF44444C);

  Color _readablePillColor(BuildContext context, Color color) {
    if (Theme.of(context).brightness == Brightness.dark) return color;
    return Color.lerp(color, Colors.black, 0.42)!;
  }

  Widget _scrollableState(Widget child) => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: child,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final organizations = ref.watch(organizationsProvider);
    final access = TenantService.isSuperadmin
        ? ref.watch(registryAccessSummaryProvider)
        : null;
    String? registryStatus(int id) {
      final states = access?.value;
      return states == null ? null : states['$id'] ?? 'revoked';
    }
    final currentOrgId = TenantService.currentOrganizationId;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 840;
    final showHeaderAdd = screenWidth >= 540;
    final secondaryColor = _secondaryTextColor(context);

    return Scaffold(
      appBar: AppBar(
        centerTitle: showHeaderAdd && !isWide ? false : null,
        title: const Text('Организации'),
        actions: [
          if (showHeaderAdd) ...[
            FilledButton.icon(
              onPressed: () => _openForm(context, ref),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Организация'),
            ),
            const SizedBox(width: 8),
          ],
          IosCircleIconButton(
            icon: Icons.refresh_rounded,
            tooltip: 'Обновить',
            onPressed: _refresh,
          ),
          const SizedBox(width: 12),
        ],
      ),
      bottomNavigationBar: showHeaderAdd
          ? null
          : Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(
                    color: AppTheme.glassBorder(context),
                    width: 0.75,
                  ),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: FilledButton.icon(
                    onPressed: () => _openForm(context, ref),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 46),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.add_business_rounded),
                    label: const Text('Организация'),
                  ),
                ),
              ),
            ),
      body: organizations.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _scrollableState(
          IosEmptyState(
            icon: Icons.error_outline_rounded,
            iconColor: AppTheme.red(context),
            title: 'Не удалось загрузить организации',
            subtitle: isNetworkError(e)
                ? 'На устройстве ещё нет списка организаций. Обновите его при подключении.'
                : ErrorMessageMapper.map(e),
            subtitleColor: secondaryColor,
            action: FilledButton(
              onPressed: () => ref.invalidate(organizationsProvider),
              child: const Text('Повторить'),
            ),
          ),
        ),
        data: (list) {
          if (list.isEmpty) {
            return _scrollableState(
              IosEmptyState(
                icon: Icons.apartment_rounded,
                title: 'Организаций пока нет',
                subtitle: 'Создайте первую управляющую компанию',
                subtitleColor: secondaryColor,
                action: FilledButton.icon(
                  onPressed: () => _openForm(context, ref),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Добавить организацию'),
                ),
              ),
            );
          }

          final activeCount = list.where((o) => o.isActive).length;
          final inactiveCount = list.length - activeCount;
          final effectiveFilter =
              inactiveCount == 0 ? _OrganizationFilter.all : _filter;
          final query = _searchController.text.trim().toLowerCase();

          final filtered = list.where((org) {
            if (access?.value != null && _onlyRegistryEditors &&
                registryStatus(org.id) != 'active') {
              return false;
            }
            switch (effectiveFilter) {
              case _OrganizationFilter.all:
                break;
              case _OrganizationFilter.active:
                if (!org.isActive) return false;
              case _OrganizationFilter.inactive:
                if (org.isActive) return false;
            }
            if (query.isEmpty) return true;
            final nameMatch = org.name.toLowerCase().contains(query);
            final innMatch = (org.inn ?? '').toLowerCase().contains(query);
            return nameMatch || innMatch;
          }).toList();

          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: IosAdaptiveBody(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final hPad = AppTheme.pageHorizontalPadding(width);
                  final columns = width >= 1360
                      ? 3
                      : width >= 880
                          ? 2
                          : 1;
                  final sectionHeader = filtered.length == list.length
                      ? 'Управляющие компании'
                      : 'Управляющие компании (${filtered.length} из ${list.length})';

                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      12,
                      hPad,
                      isWide ? 36 : 24,
                    ),
                    children: [
                      _buildSummaryCard(
                        context,
                        total: list.length,
                        activeCount: activeCount,
                        inactiveCount: inactiveCount,
                        compact: width < 460,
                      ),
                      const SizedBox(height: 14),
                      _buildSearchAndFilterBar(
                        context,
                        width: width,
                        isWide: isWide,
                        hasInactive: inactiveCount > 0,
                        effectiveFilter: effectiveFilter,
                      ),
                      if (access?.value != null) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FilterChip(
                            label: Text(
                              'Могут вести реестр УК',
                              softWrap: true,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                            selected: _onlyRegistryEditors,
                            onSelected: (value) => setState(() {
                              _onlyRegistryEditors = value;
                            }),
                          ),
                        ),
                      ] else if (access?.hasError == true) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Статус доступа к реестру УК не загружен',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: secondaryColor,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      if (filtered.isEmpty)
                        IosGlassCard(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: IosEmptyState(
                            icon: Icons.search_off_rounded,
                            iconColor:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            title: 'Организации не найдены',
                            subtitle:
                                'Попробуйте изменить запрос или сбросить фильтр',
                            subtitleColor: secondaryColor,
                            action: OutlinedButton(
                              onPressed: () => setState(() {
                                _searchController.clear();
                                _filter = _OrganizationFilter.all;
                                _onlyRegistryEditors = false;
                              }),
                              child: const Text('Сбросить'),
                            ),
                          ),
                        )
                      else if (columns == 1)
                        IosGroupedSection(
                          header: sectionHeader,
                          dividerIndent: width < 460 ? 14 : 64,
                          children: [
                            for (final org in filtered)
                              _OrganizationTile(
                                org: org,
                                registryStatus: registryStatus(org.id),
                                isCurrent: org.id == currentOrgId,
                                onTap: () => _openForm(context, ref, org: org),
                                onBackups: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => OfflineGuard(
                                      feature: 'Резервные копии',
                                      child: BackupsScreen(organization: org),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        )
                      else ...[
                        IosSectionHeader(sectionHeader),
                        for (int row = 0;
                            row < (filtered.length / columns).ceil();
                            row++) ...[
                          if (row > 0) const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (int col = 0; col < columns; col++) ...[
                                if (col > 0) const SizedBox(width: 12),
                                Expanded(
                                  child: (row * columns + col) < filtered.length
                                      ? IosGlassCard(
                                          tintColor: filtered[row * columns + col]
                                                      .id ==
                                                  currentOrgId
                                              ? AppTheme.green(context)
                                              : null,
                                          child: _OrganizationTile(
                                            org: filtered[row * columns + col],
                                            registryStatus: registryStatus(
                                              filtered[row * columns + col].id,
                                            ),
                                            isCurrent:
                                                filtered[row * columns + col]
                                                        .id ==
                                                    currentOrgId,
                                            onTap: () => _openForm(
                                              context,
                                              ref,
                                              org: filtered[row * columns + col],
                                            ),
                                            onBackups: () => Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) => OfflineGuard(
                                                  feature: 'Резервные копии',
                                                  child: BackupsScreen(
                                                    organization: filtered[
                                                        row * columns + col],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryCard(
    BuildContext context, {
    required int total,
    required int activeCount,
    required int inactiveCount,
    required bool compact,
  }) {
    final cs = Theme.of(context).colorScheme;
    final green = AppTheme.green(context);
    final orange = AppTheme.orange(context);
    final secondaryColor = _secondaryTextColor(context);
    final titleWidget = Text(
      'Всего организаций:\u00A0$total',
      style: TextStyle(
        color: cs.onSurface,
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
    );
    final pills = <Widget>[
      IosStatusPill(
        label: 'Активных: $activeCount',
        color: _readablePillColor(context, green),
        showDot: true,
        maxLines: null,
      ),
      if (inactiveCount > 0)
        IosStatusPill(
          label: 'Отключено: $inactiveCount',
          color: _readablePillColor(context, orange),
          showDot: true,
          maxLines: null,
        ),
    ];
    final description = Text(
      'Характеристики домов хранятся отдельно у каждой организации. Реестр УК общий.',
      style: TextStyle(
        fontSize: 12.5,
        height: 1.35,
        color: secondaryColor,
      ),
    );

    if (compact) {
      return IosGlassCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IosSquircleIcon(
                  icon: Icons.apartment_rounded,
                  color: green,
                  size: 36,
                ),
                const SizedBox(width: 10),
                Expanded(child: titleWidget),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: pills,
            ),
            const SizedBox(height: 8),
            description,
          ],
        ),
      );
    }

    return IosGlassCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IosSquircleIcon(
            icon: Icons.apartment_rounded,
            color: green,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    titleWidget,
                    ...pills,
                  ],
                ),
                const SizedBox(height: 5),
                description,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilterBar(
    BuildContext context, {
    required double width,
    required bool isWide,
    required bool hasInactive,
    required _OrganizationFilter effectiveFilter,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final segmentColumns =
        (width < 420 && textScale > 1.15) || width < 320 ? 2 : 3;

    final searchBar = IosSearchBar(
      controller: _searchController,
      hintText: 'Поиск по названию или ИНН',
      hintColor: _secondaryTextColor(context),
      onChanged: (_) => setState(() {}),
      onClear: () => setState(() {}),
    );

    if (!hasInactive) return searchBar;

    final segmented = IosSegmentedControl<_OrganizationFilter>(
      segments: const {
        _OrganizationFilter.all: 'Все',
        _OrganizationFilter.active: 'Активные',
        _OrganizationFilter.inactive: 'Отключённые',
      },
      selected: effectiveFilter,
      columns: segmentColumns,
      unselectedTextColor: _secondaryTextColor(context),
      onChanged: (value) => setState(() => _filter = value),
    );

    if (isWide) {
      return Row(
        children: [
          Expanded(flex: 5, child: searchBar),
          const SizedBox(width: 12),
          Expanded(flex: 4, child: segmented),
        ],
      );
    }

    return Column(
      children: [
        searchBar,
        const SizedBox(height: 10),
        segmented,
      ],
    );
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref, {
    OrganizationResponse? org,
  }) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => OrganizationFormScreen(organization: org),
      ),
    );
    if (changed == true) ref.invalidate(organizationsProvider);
  }
}

class _OrganizationTile extends StatelessWidget {
  final OrganizationResponse org;
  final String? registryStatus;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback onBackups;

  const _OrganizationTile({
    required this.org,
    required this.registryStatus,
    required this.isCurrent,
    required this.onTap,
    required this.onBackups,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final green = AppTheme.green(context);
    final orange = AppTheme.orange(context);
    final muted = isDark ? const Color(0xFFD1D1D6) : const Color(0xFF44444C);
    Color pillColor(Color c) =>
        isDark ? c : Color.lerp(c, Colors.black, 0.42)!;

    final pills = <Widget>[
      if (isCurrent)
        IosStatusPill(
          label: 'Ваша',
          color: pillColor(green),
          showDot: true,
          maxLines: null,
        ),
      IosStatusPill(
        label: org.organizationFunction.shortLabel,
        color: pillColor(
          organizationFunctionColor(
            context,
            org.organizationFunction,
          ),
        ),
        icon: organizationFunctionIcon(
          org.organizationFunction,
        ),
        maxLines: null,
      ),
      if (!org.isActive)
        IosStatusPill(
          label: 'Отключена',
          color: pillColor(orange),
          showDot: true,
          maxLines: null,
        ),
      if (registryStatus != null)
        IosStatusPill(
          label: 'Реестр УК · ${registryStatusLabel(registryStatus!)}',
          color: registryStatus == 'active' ? pillColor(green) : muted,
          maxLines: null,
        ),
      if (org.inn != null && org.inn!.isNotEmpty)
        IosStatusPill(
          label: 'ИНН ${org.inn}',
          color: muted,
          maxLines: null,
        ),
      IosStatusPill(
        label: '${org.usersCount} сотр.',
        color: muted,
        icon: Icons.people_outline_rounded,
        maxLines: null,
      ),
    ];

    final nameWidget = Text(
      org.name,
      softWrap: true,
      style: TextStyle(
        color: org.isActive ? cs.onSurface : muted,
        fontSize: 15.5,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
      ),
    );

    final backupsBtn = IosCircleIconButton(
      icon: Icons.backup_outlined,
      tooltip: 'Резервные копии',
      size: 34,
      iconSize: 18,
      onPressed: onBackups,
    );

    final chevron = Icon(
      Icons.chevron_right_rounded,
      color: muted,
      size: 20,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compactTile = constraints.maxWidth < 400;
            if (compactTile) {
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IosSquircleIcon(
                          icon: org.isActive
                              ? Icons.apartment_rounded
                              : Icons.block_rounded,
                          color: org.isActive ? accent : muted,
                          size: 34,
                        ),
                        const Spacer(),
                        backupsBtn,
                        const SizedBox(width: 4),
                        chevron,
                      ],
                    ),
                    const SizedBox(height: 8),
                    nameWidget,
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: pills,
                    ),
                  ],
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IosSquircleIcon(
                    icon: org.isActive
                        ? Icons.apartment_rounded
                        : Icons.block_rounded,
                    color: org.isActive ? accent : muted,
                    size: 36,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        nameWidget,
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: pills,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  backupsBtn,
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: chevron,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
