import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/management_company_models.dart';
import '../models/permission_key.dart';
import '../providers/management_company_providers.dart';
import '../services/management_company_service.dart';
import '../services/permission_service.dart';
import '../utils/app_theme.dart';
import '../widgets/ios_ui.dart';
import 'management_company_detail_screen.dart';
import 'management_company_form_screen.dart';

/// Isolated legacy directory for offline and realtime tests. The production
/// settings entry opens ManagementRegistryScreen, with its own API and roles.
class ManagementCompanyListScreen extends ConsumerStatefulWidget {
  const ManagementCompanyListScreen({super.key});

  @override
  ConsumerState<ManagementCompanyListScreen> createState() =>
      _ManagementCompanyListScreenState();
}

class _ManagementCompanyListScreenState
    extends ConsumerState<ManagementCompanyListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _deleteCompany(ManagementCompanyResponse company) async {
    if (!ref.read(permissionStateProvider).allowsAction(PermissionKey.managementCompanyDelete)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Нет прав на удаление управляющих компаний'),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
      return;
    }
    final confirmed = await showIosConfirmDialog(
      context,
      title: 'Удалить УК',
      message: 'Удалить управляющую компанию «${company.name}»?',
      confirmLabel: 'Удалить',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );

    if (confirmed && mounted && !isLocalCompany(company.id) &&
        ref.read(permissionStateProvider).allowsAction(PermissionKey.managementCompanyDelete)) {
      try {
        final service = ref.read(managementCompanyServiceProvider);
        await service.deleteManagementCompany(company.id);
        if (!mounted) return;
        ref.invalidate(managementCompaniesProvider);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('«${company.name}» удалена'),
              backgroundColor: AppTheme.green(context),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Ошибка удаления: $e'),
              backgroundColor: AppTheme.red(context),
            ),
          );
        }
      }
    }
  }

  void _openDetail(ManagementCompanyResponse company) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ManagementCompanyDetailScreen(company: company),
      ),
    );
  }

  void _openCreateForm() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => const ManagementCompanyFormScreen(),
      ),
    );
    if (mounted && created == true) {
      ref.invalidate(managementCompaniesProvider);
    }
  }

  Widget _scrollableEmpty(Widget child) => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight:
                  constraints.hasBoundedHeight ? constraints.maxHeight : 0,
            ),
            child: child,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor =
        dark ? const Color(0xFFD1D1D6) : const Color(0xFF44444C);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Управляющие компании',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (ref.watch(permissionStateProvider).allowsAction(PermissionKey.managementCompanyCreate)) ...[
            IosCircleIconButton(
              icon: Icons.add_rounded,
              iconColor: AppTheme.accent(context),
              onPressed: _openCreateForm,
              tooltip: 'Добавить УК',
            ),
            const SizedBox(width: 12),
          ],
        ],
      ),
      body: Center(
        child: IosAdaptiveBody(
          child: Column(
            children: [
              // Search bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: IosSearchBar(
                  controller: _searchController,
                  hintText: 'Поиск УК…',
                  hintColor: secondaryColor,
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),

              // List
              Expanded(
                child: Consumer(
                  builder: (context, ref, _) => ref.watch(managementCompaniesProvider).when(
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (err, _) => _scrollableEmpty(
                      IosEmptyState(
                        icon: Icons.error_outline_rounded,
                        iconColor: AppTheme.red(context),
                        title: 'Ошибка загрузки',
                        subtitle: '$err',
                        subtitleColor: secondaryColor,
                        action: FilledButton.icon(
                          onPressed: () => ref.invalidate(managementCompaniesProvider),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Повторить'),
                        ),
                      ),
                    ),
                    data: (companies) {
                      // Apply search filter
                      final filtered = _searchQuery.isEmpty
                          ? companies
                          : companies
                              .where((c) => c.name
                                  .toLowerCase()
                                  .contains(_searchQuery.toLowerCase()))
                              .toList();

                      if (filtered.isEmpty) {
                        return _buildEmptyState();
                      }

                      return RefreshIndicator(
                        onRefresh: () async {
                          ref.invalidate(managementCompaniesProvider);
                        },
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final company = filtered[index];
                            return _buildCompanyCard(company);
                          },
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompanyCard(ManagementCompanyResponse company) {
    final rights = ref.read(permissionStateProvider);
    final canEdit = rights.allowsAction(PermissionKey.managementCompanyUpdate);
    final canDelete = !isLocalCompany(company.id) &&
        rights.allowsAction(PermissionKey.managementCompanyDelete);
    final housesCount = company.locationUUIDs.length;
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor =
        dark ? const Color(0xFFD1D1D6) : const Color(0xFF44444C);

    return IosGlassCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      onTap: () => _openDetail(company),
      child: Row(
        children: [
          IosSquircleIcon(
            icon: Icons.business_rounded,
            color: AppTheme.accent(context),
            size: 42,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  company.name,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.home_outlined, color: secondaryColor, size: 14),
                    const SizedBox(width: 4),
                    Text(
                      'Домов: $housesCount',
                      style: TextStyle(
                        color: secondaryColor,
                        fontSize: 12.5,
                      ),
                    ),
                    if (company.phone != null &&
                        company.phone!.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      Icon(Icons.phone_outlined, color: secondaryColor, size: 14),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          company.phone!,
                          style: TextStyle(
                            color: secondaryColor,
                            fontSize: 12.5,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (canEdit || canDelete)
            PopupMenuButton<String>(
              icon: Icon(Icons.more_horiz_rounded, color: secondaryColor, size: 22),
              onSelected: (value) {
                if (!mounted) return;
                if (value == 'edit' && ref.read(permissionStateProvider).allowsAction(PermissionKey.managementCompanyUpdate)) {
                  Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          ManagementCompanyFormScreen(company: company),
                    ),
                  ).then((updated) {
                    if (mounted && updated == true) {
                      ref.invalidate(managementCompaniesProvider);
                    }
                  });
                } else if (value == 'delete') {
                  _deleteCompany(company);
                }
              },
              itemBuilder: (ctx) => [
                if (canEdit)
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined,
                            color: AppTheme.orange(ctx), size: 18),
                        const SizedBox(width: 10),
                        const Text('Редактировать'),
                      ],
                    ),
                  ),
                if (canDelete)
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline,
                            color: AppTheme.red(ctx), size: 18),
                        const SizedBox(width: 10),
                        Text('Удалить',
                            style: TextStyle(color: AppTheme.red(ctx))),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor =
        dark ? const Color(0xFFD1D1D6) : const Color(0xFF44444C);
    final canCreate = ref
        .watch(permissionStateProvider)
        .allowsAction(PermissionKey.managementCompanyCreate);
    return _scrollableEmpty(
      IosEmptyState(
        icon: Icons.business_rounded,
        iconColor: AppTheme.accent(context),
        title: _searchQuery.isNotEmpty
            ? 'Ничего не найдено'
            : 'Нет управляющих компаний',
        subtitle: _searchQuery.isNotEmpty
            ? 'Попробуйте изменить запрос'
            : canCreate
                ? 'Добавьте управляющую компанию для работы с домами'
                : null,
        subtitleColor: secondaryColor,
        action: _searchQuery.isNotEmpty
            ? OutlinedButton(
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                child: const Text('Сбросить поиск'),
              )
            : canCreate
                ? FilledButton.icon(
                    onPressed: _openCreateForm,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Добавить УК'),
                  )
                : null,
      ),
    );
  }
}
