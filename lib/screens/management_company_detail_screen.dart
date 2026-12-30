import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/management_company_models.dart';
import '../providers/management_company_providers.dart';
import '../services/management_company_service.dart';
import '../services/realtime_event_bus.dart';
import '../utils/app_theme.dart';
import '../utils/record_route.dart';
import '../widgets/ios_ui.dart';
import 'management_company_form_screen.dart';

class ManagementCompanyDetailScreen extends ConsumerStatefulWidget {
  final ManagementCompanyResponse company;

  const ManagementCompanyDetailScreen({super.key, required this.company});

  @override
  ConsumerState<ManagementCompanyDetailScreen> createState() =>
      _ManagementCompanyDetailScreenState();
}

class _ManagementCompanyDetailScreenState
    extends ConsumerState<ManagementCompanyDetailScreen>
    with RecordRoute<ManagementCompanyDetailScreen> {
  late ManagementCompanyResponse _company;
  StreamSubscription<List<RealtimeDomainEvent>>? _rtSub;

  void _closeDeletedCompany() {
    closeRecord('Управляющая компания удалена на другом устройстве');
  }

  @override
  void didUpdateWidget(ManagementCompanyDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company.id != widget.company.id) _company = widget.company;
  }

  @override
  void initState() {
    super.initState();
    _company = widget.company;
    _rtSub = ref
        .read(realtimeEventBusProvider)
        .onEntitiesCoalesced(
          const {'management_company', 'saved_location'},
          where: (e) =>
              e.isBulkReload ||
              e.entityType == 'saved_location' ||
              e.affectsId(_company.id),
        )
        .listen((events) {
      if (!mounted) return;
      final deleted = events.any(
        (e) =>
            e.entityType == 'management_company' &&
            e.action == RealtimeAction.delete &&
            e.affectsId(_company.id),
      );
      if (deleted) {
        _closeDeletedCompany();
        return;
      }
      _refresh(silent: true);
    });
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    final id = _company.id;
    if (!canUseRecord) return;
    try {
      final service = ref.read(managementCompanyServiceProvider);
      final updated = await service.getManagementCompany(id);
      if (canUseRecord && id == _company.id && updated.id == id) {
        setState(() => _company = updated);
      }
    } on DioException catch (e) {
      if (!canUseRecord || id != _company.id) return;
      if (e.response?.statusCode == 404) {
        _closeDeletedCompany();
        return;
      }
      if (mounted && !silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка обновления: $e'),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
    } catch (e) {
      if (mounted && !silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка обновления: $e'),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
    }
  }

  Future<void> _openEditForm() async {
    final company = _company;
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ManagementCompanyFormScreen(
          company: company,
          canSubmit: () => canUseRecord && company.id == _company.id,
        ),
      ),
    );
    if (updated == true && canUseRecord && company.id == _company.id) {
      ref.invalidate(managementCompaniesProvider);
      await _refresh();
    }
  }

  Future<void> _deleteCompany() async {
    final id = _company.id;
    final confirmed = await showIosConfirmDialog(
      context,
      title: 'Удалить УК',
      message: 'Удалить управляющую компанию «${_company.name}»?',
      confirmLabel: 'Удалить',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );

    if (confirmed && canUseRecord && id == _company.id) {
      try {
        final service = ref.read(managementCompanyServiceProvider);
        await service.deleteManagementCompany(id);
        if (!canUseRecord || id != _company.id) return;
        ref.invalidate(managementCompaniesProvider);
        closeRecord('«${_company.name}» удалена');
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

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label скопировано'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Color _secondaryTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFC7C7CC) : const Color(0xFF45454D);
  }

  @override
  Widget build(BuildContext context) {
    if (removedPage case final page?) return page;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenSize = MediaQuery.sizeOf(context);
    final isShort = screenSize.height < 460;
    final hPad = screenSize.width < 360 ? 12.0 : 16.0;
    final dangerColor = isDark ? AppTheme.red(context) : const Color(0xFFC81E1E);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _company.name,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IosCircleIconButton(
            icon: Icons.edit_outlined,
            iconColor: AppTheme.accent(context),
            onPressed: _openEditForm,
            tooltip: 'Редактировать',
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SizedBox.expand(
        child: IosAmbientBackdrop(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                hPad,
                isShort ? 8 : 10,
                hPad,
                isShort ? 20 : 40,
              ),
              child: IosAdaptiveBody(
                maxWidth: 780,
                useAmbientBackdrop: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header card with icon and name
                    _buildHeaderCard(),

                    SizedBox(height: isShort ? 14 : 20),

                    // Contact info
                    _buildSectionHeader('Контактная информация'),
                    _buildInfoCard([
                      if (_company.phone != null && _company.phone!.isNotEmpty)
                        _buildInfoRow(
                          icon: Icons.phone_rounded,
                          iconColor: AppTheme.green(context),
                          label: 'Телефон',
                          value: _company.phone!,
                          onTap: () =>
                              _copyToClipboard(_company.phone!, 'Телефон'),
                        ),
                      if (_company.email != null && _company.email!.isNotEmpty)
                        _buildInfoRow(
                          icon: Icons.email_rounded,
                          iconColor: AppTheme.accent(context),
                          label: 'Email',
                          value: _company.email!,
                          onTap: () => _copyToClipboard(_company.email!, 'Email'),
                        ),
                      if (_company.address != null &&
                          _company.address!.isNotEmpty)
                        _buildInfoRow(
                          icon: Icons.location_on_rounded,
                          iconColor: AppTheme.red(context),
                          label: 'Адрес',
                          value: _company.address!,
                          onTap: () =>
                              _copyToClipboard(_company.address!, 'Адрес'),
                        ),
                      if (_company.director != null &&
                          _company.director!.isNotEmpty)
                        _buildInfoRow(
                          icon: Icons.person_rounded,
                          iconColor: AppTheme.systemIndigo,
                          label: 'Директор',
                          value: _company.director!,
                        ),
                    ]),

                    SizedBox(height: isShort ? 14 : 20),

                    // Statistics
                    _buildSectionHeader('Статистика'),
                    _buildStatsRow(),

                    // Notes
                    if (_company.notes != null &&
                        _company.notes!.isNotEmpty) ...[
                      SizedBox(height: isShort ? 14 : 20),
                      _buildSectionHeader('Заметки'),
                      IosGlassCard(
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(
                          width: double.infinity,
                          child: Text(
                            _company.notes!,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withAlpha(isDark ? 235 : 225),
                              fontSize: 15,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ),
                    ],

                    SizedBox(height: isShort ? 20 : 32),

                    // Delete button
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: double.infinity,
                        minHeight: 50,
                      ),
                      child: OutlinedButton.icon(
                        onPressed: _deleteCompany,
                        icon: const Icon(Icons.delete_outline_rounded, size: 20),
                        label: const Text(
                          'Удалить компанию',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: dangerColor,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          side: BorderSide(
                            color: dangerColor.withAlpha(isDark ? 150 : 135),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCard() {
    return IosGlassCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          IosSquircleIcon(
            icon: Icons.business_rounded,
            color: AppTheme.accent(context),
            size: 54,
            iconSize: 28,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _company.name,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  'ID: ${_company.id}',
                  style: TextStyle(
                    color: _secondaryTextColor(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: _secondaryTextColor(context),
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _buildInfoCard(List<Widget> children) {
    if (children.isEmpty) {
      return IosGlassCard(
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: double.infinity,
          child: Text(
            'Нет контактной информации',
            style: TextStyle(
              color: _secondaryTextColor(context),
              fontSize: 14.5,
              height: 1.35,
            ),
          ),
        ),
      );
    }

    return IosGroupedSection(
      dividerIndent: 58,
      children: children,
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    VoidCallback? onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              IosSquircleIcon(icon: icon, color: iconColor, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: _secondaryTextColor(context),
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                Icon(Icons.copy_rounded,
                    color: _secondaryTextColor(context), size: 17),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatsRow() {
    final housesCount = _company.locationUUIDs.length;

    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            icon: Icons.home_rounded,
            label: 'Домов',
            value: '$housesCount',
            color: AppTheme.green(context),
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return IosGlassCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IosSquircleIcon(icon: icon, color: color, size: 42),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(
                    color: _secondaryTextColor(context),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
