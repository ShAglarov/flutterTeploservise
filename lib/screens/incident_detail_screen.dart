import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/incident_access.dart';
import '../providers/incident_identity.dart';
import '../widgets/incident_read_gate.dart';
import '../models/heating_network_models.dart';
import '../finance/purchases/incident_block.dart';
import '../models/incident_models.dart';
import '../models/permission_key.dart';
import '../providers/boiler_digital_twin_provider.dart';
import '../providers/incident_providers.dart';
import '../providers/offline_edit_permission.dart';
import '../services/chat_read_service.dart';
import '../providers/incident_writes.dart';
import '../services/incident_schedule_manager.dart';
import '../services/incident_service.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart';
import '../services/tenant_service.dart';
import '../utils/app_theme.dart';
import '../utils/record_route.dart';
import '../utils/chat_route_visibility.dart';
import '../utils/appeal_brief.dart';
import '../utils/offline_write.dart';
import '../widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart';
import '../widgets/boiler_house/digital_twin/twin_appeals_tab.dart';
import '../widgets/boiler_house/digital_twin/twin_shell_sections.dart';
import '../widgets/equipment/incident_equipment_defects_card.dart';
import '../widgets/gis_appeal_deadline.dart';
import '../widgets/gis_appeal_sync.dart';
import '../widgets/incident_detail/affected_houses_card.dart';
import '../widgets/incident_detail/appeal_brief_button.dart';
import '../widgets/incident_detail/boiler_house_info_card.dart';
import '../widgets/incident_detail/gis_appeal_card.dart';
import '../widgets/incident_detail/incident_activity_card.dart';
import '../widgets/incident_detail/incident_attachments_card.dart';
import '../widgets/incident_detail/incident_chat_card.dart';
import '../widgets/incident_detail/incident_dark_action_theme.dart';
import '../widgets/incident_detail/incident_description_card.dart';
import '../widgets/incident_detail/incident_header_card.dart';
import '../widgets/incident_detail/incident_photos_card.dart';
import '../widgets/incident_print_sheet.dart';
import '../widgets/ios_ui.dart';
import 'boiler_digital_twin_screen.dart';
import 'incident_chat_screen.dart';
import 'incident_form_screen.dart';
import '../utils/directory_search.dart';

class _SheetHouseItem {
  final String name;
  final int? residentsCount;

  const _SheetHouseItem({required this.name, this.residentsCount});
}

class IncidentDetailScreen extends StatelessWidget {
  final int incidentId;

  const IncidentDetailScreen({super.key, required this.incidentId});

  @override
  Widget build(BuildContext context) => IncidentReadGate(
    child: Consumer(
      key: ValueKey(incidentId),
      builder: (_, ref, _) => _IncidentDetailBody(
        incidentId,
        ref.watch(resolvedIncidentIdProvider(incidentId)),
      ),
    ),
  );
}

class _IncidentDetailBody extends ConsumerStatefulWidget {
  const _IncidentDetailBody(this.originalId, this.incidentId);
  final int originalId;
  final int incidentId;

  @override
  ConsumerState<_IncidentDetailBody> createState() => _IncidentDetailScreenState();
}

class _IncidentDetailScreenState extends ConsumerState<_IncidentDetailBody>
    with RecordRoute<_IncidentDetailBody>, ChatRouteVisibility<_IncidentDetailBody> {
  bool _refreshing = false;
  bool _togglingStatus = false;
  bool _resolvingTempRepair = false;
  bool _hadIncident = false;
  bool get _closedOnDelete => recordRemoved;
  int _verifRefreshToken = 0;
  late final UnreadCountsNotifier _unreadNotifier;
  StreamSubscription<RealtimeDomainEvent>? _rtDeleteSub;
  final ScrollController _detailScrollController = ScrollController();
  final GlobalKey _chatSectionKey = GlobalKey();
  final GlobalKey _gisSectionKey = GlobalKey();
  final GlobalKey _gisTextKey = GlobalKey();
  final GlobalKey _gisAnswerKey = GlobalKey();
  bool _chatEntered = false;
  bool _emptyHousesExpanded = false;
  bool _noBoilerExpanded = false;

  void _openGisSection(GlobalKey section) {
    final target = section.currentContext ?? _gisSectionKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _setChatVisible(bool visible) {
    if (visible == _chatEntered) return;
    _chatEntered = visible;
    if (visible) {
      _unreadNotifier.enterIncident(widget.incidentId);
    } else {
      _unreadNotifier.leaveIncident(widget.incidentId);
    }
  }

  @override
  void chatHidden() => _setChatVisible(false);

  @override
  void checkVisibleChat() => _checkChatVisibility();

  void _checkChatVisibility() {
    if (!mounted) return;
    if (!chatRouteVisible || recordRemoved || !ref.read(canReadIncidentChatProvider)) {
      chatHidden();
      return;
    }
    // Both columns share one scroll view, including the wide layout.
    final chatCtx = _chatSectionKey.currentContext;
    final box = chatCtx?.findRenderObject();
    if (chatCtx == null || box is! RenderBox || !box.attached || !box.hasSize) {
      chatHidden();
      return;
    }
    final topY = box.localToGlobal(Offset.zero).dy;
    final bottomY = topY + box.size.height;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    _setChatVisible(topY < viewportHeight - 60 && bottomY > 60);
  }

  void _scheduleChatVisibilityCheck() => scheduleChatCheck();

  void _closeDeletedIncident([String message = 'Инцидент был удалён на другом устройстве']) {
    if (!canUseRecord) return;
    _setChatVisible(false);
    closeRecord(message);
  }

  @override
  void initState() {
    super.initState();
    _unreadNotifier = ref.read(unreadCountsProvider.notifier);
    _detailScrollController.addListener(_checkChatVisibility);
    _watchDeletion();
  }

  void _watchDeletion() {
    final id = widget.incidentId;
    _rtDeleteSub?.cancel();
    if (id <= 0) return;
    _rtDeleteSub = ref
        .read(realtimeEventBusProvider)
        .onEntity('incident', entityId: id)
        .listen((event) {
      if (!mounted || id != widget.incidentId) return;
      if (event.entityType == 'incident' && event.action == RealtimeAction.delete) {
        _closeDeletedIncident();
      }
    });
  }

  @override
  void didUpdateWidget(covariant _IncidentDetailBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.incidentId != widget.incidentId) {
      if (_chatEntered) {
        _unreadNotifier.leaveIncident(oldWidget.incidentId);
        _chatEntered = false;
      }
      _watchDeletion();
      _scheduleChatVisibilityCheck();
    }
  }

  @override
  void dispose() {
    _rtDeleteSub?.cancel();
    _detailScrollController.removeListener(_checkChatVisibility);
    _detailScrollController.dispose();
    if (_chatEntered) {
      _unreadNotifier.leaveIncident(widget.incidentId);
      _chatEntered = false;
    }
    super.dispose();
  }

  void _syncDigitalTwinAndVerification(int? boilerHouseId) {
    if (mounted) {
      setState(() => _verifRefreshToken++);
    }
    try {
      ref.read(incidentVerificationsSummaryProvider.notifier).refresh();
    } catch (_) {}
    try {
      ref.read(telemetryOverviewProvider.notifier).refresh();
    } catch (_) {}
    if (boilerHouseId != null && boilerHouseId > 0) {
      try {
        ref.invalidate(boilerDigitalTwinProvider(boilerHouseId));
      } catch (_) {}
    }
  }

  void _openDigitalTwin(
    int boilerHouseId, {
    String? title,
    TwinSection section = TwinSection.overview,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BoilerDigitalTwinScreen(
          boilerHouseId: boilerHouseId,
          initialTitle: title,
          initialSection: section,
        ),
      ),
    );
  }

  Future<void> _refresh() async {
    if (!mounted || _refreshing || widget.incidentId < 0 || !ref.read(canReadIncidentsProvider)) return;
    setState(() => _refreshing = true);
    try {
      final service = ref.read(incidentServiceProvider);
      final updated = await service.getIncident(widget.incidentId);
      if (mounted && ref.read(canReadIncidentsProvider)) _syncDigitalTwinAndVerification(updated.boilerHouseId);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _openEdit(IncidentResponse incident) async {
    if (!ref.read(permissionStateProvider).hasPermission(PermissionKey.incidentUpdate)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Нет прав на редактирование инцидентов'),
          backgroundColor: AppTheme.red(context),
        ),
      );
      return;
    }
    final oldBhId = incident.boilerHouseId;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => IncidentFormScreen(initialIncident: incident),
      ),
    );
    if (!mounted) return;
    await _refresh();
    if (oldBhId != null && oldBhId > 0) {
      try {
        ref.invalidate(boilerDigitalTwinProvider(oldBhId));
      } catch (_) {}
    }
  }

  void _openFullScreenChat() {
    if (!ref.read(canReadIncidentChatProvider)) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => IncidentChatScreen(incidentId: widget.incidentId),
      ),
    );
  }

  void _copyIncidentSummary(IncidentResponse? incident) {
    final title = incident?.title?.trim();
    final text = (title != null && title.isNotEmpty)
        ? 'Инцидент #${widget.incidentId}: $title'
        : 'Инцидент #${widget.incidentId}';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Номер и заголовок скопированы'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _toggleStatus(IncidentResponse incident) async {
    if (_togglingStatus) return;
    if (!ref.read(permissionStateProvider).hasPermission(PermissionKey.incidentUpdate)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Нет прав на редактирование инцидентов'),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
      return;
    }
    final canWrite = ref.read(writeAccessProvider);
    if (!canWrite) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(offlineNotPermittedMessage),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
      return;
    }
    setState(() => _togglingStatus = true);
    try {
      if (!incident.isClosedInApp &&
          !await reviewIncidentPurchases(context, ref, incident.id)) {
        if (mounted) setState(() => _verifRefreshToken++);
        return;
      }
      if (!mounted) return;
      final outcome = await setIncidentClosed(ref, incident, closed: !incident.isClosedInApp);
      if (!mounted) return;
      if (outcome == WriteOutcome.queued && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(offlineSavedMessage),
            backgroundColor: AppTheme.orange(context),
          ),
        );
      } else if (outcome == WriteOutcome.sent) {
        _syncDigitalTwinAndVerification(incident.boilerHouseId);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка обновления статуса: $e'),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _togglingStatus = false);
    }
  }

  void _showAllAffectedHouses(IncidentResponse incident) {
    final items = <_SheetHouseItem>[
      if (incident.affectedHouseDetails != null &&
          incident.affectedHouseDetails!.isNotEmpty)
        ...incident.affectedHouseDetails!.map(
          (d) => _SheetHouseItem(
            name: d.savedLocation?.name ?? 'Дом ID ${d.savedLocationId}',
            residentsCount: d.residentsCount ?? d.savedLocation?.residentsCount,
          ),
        )
      else if (incident.affectedHouseIds != null)
        ...incident.affectedHouseIds!
            .map((id) => _SheetHouseItem(name: 'Дом ID $id')),
    ];
    if (items.isEmpty) return;

    final searchCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.sheetCornerRadius),
        ),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final q = searchCtrl.text.trim().toLowerCase();
          final filtered = q.isEmpty
              ? items
              : AddressSearchQuery(q).ranked(items, (item) => item.name);
          final accent = AppTheme.accent(ctx);
          final cs = Theme.of(ctx).colorScheme;

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            maxChildSize: 0.92,
            builder: (_, scrollController) => Column(
              children: [
                IosSheetHeader(
                  title: 'Затронутые дома',
                  subtitle: 'Всего: ${items.length}',
                  icon: Icons.apartment_rounded,
                  iconColor: accent,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: IosSearchBar(
                    controller: searchCtrl,
                    hintText: 'Поиск по адресу дома...',
                    onChanged: (_) => setSheet(() {}),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const IosEmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'Ничего не найдено',
                        )
                      : ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final item = filtered[idx];
                            final residents = item.residentsCount;
                            return IosGlassCard(
                              borderRadius: 16,
                              onTap: () {
                                Clipboard.setData(ClipboardData(text: item.name));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Адрес скопирован: ${item.name}'),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              },
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  IosSquircleIcon(
                                    icon: Icons.home_rounded,
                                    color: accent,
                                    size: 30,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          item.name,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w500,
                                            color: cs.onSurface,
                                          ),
                                        ),
                                        if (residents != null && residents > 0) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            'Жильцов: $residents',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: cs.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(
                                    Icons.copy_rounded,
                                    size: 16,
                                    color: cs.onSurface.withAlpha(95),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    ).whenComplete(searchCtrl.dispose);
  }

  (String, Color) _statusBadgeFor(BuildContext context, IncidentResponse incident) {
    final gisBadge = gisJournalBadge(context, incident);
    if (gisBadge != null) return gisBadge;
    if (incident.isScheduledLocal) {
      return ('Запланирован', AppTheme.systemIndigo);
    }
    if (incident.isClosedInApp) {
      return (
        incident.status == IncidentStatus.closed ? 'Закрыт' : 'Решён',
        AppTheme.green(context),
      );
    }
    if (incident.isOverdue) {
      return ('Просрочен', AppTheme.orange(context));
    }
    if (incident.status == IncidentStatus.inProgress) {
      return ('В работе', AppTheme.red(context));
    }
    return ('Активен', AppTheme.red(context));
  }

  Widget _buildRefreshAction(BuildContext context) {
    if (!_refreshing) {
      return IosCircleIconButton(
        icon: Icons.refresh_rounded,
        tooltip: 'Обновить',
        onPressed: _refresh,
      );
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Tooltip(
      message: 'Обновление...',
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withAlpha(18) : Colors.black.withAlpha(12),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: onSurface.withAlpha(205),
          ),
        ),
      ),
    );
  }

  Widget _buildNoBoilerHouseCard(
    BuildContext context, {
    required bool manualUnset,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final onSurface = theme.colorScheme.onSurface;
    final secondaryInk = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF474E5D);
    final expanded = _noBoilerExpanded;

    final title = manualUnset
        ? 'Котельная не указана вручную'
        : 'Без котельной (УК / общедомовой)';
    final explanation = manualUnset
        ? 'Привязка к источнику выполняется по адресу дома или заявка относится к УК'
        : 'Инцидент не связан с котельной и теплосетью';

    void toggle() {
      setState(() => _noBoilerExpanded = !_noBoilerExpanded);
    }

    Widget buildToggleIndicator({required bool wide}) {
      final bg = isDark
          ? Colors.white.withAlpha(14)
          : Colors.black.withAlpha(8);
      final border = isDark
          ? Colors.white.withAlpha(52)
          : Colors.black.withAlpha(34);
      final icon = expanded
          ? Icons.keyboard_arrow_up_rounded
          : Icons.keyboard_arrow_down_rounded;
      if (wide) {
        return Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border, width: 0.85),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                expanded ? 'Свернуть' : 'Развернуть',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  color: onSurface,
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, size: 18, color: onSurface),
            ],
          ),
        );
      }
      return Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border, width: 0.85),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 22, color: onSurface),
      );
    }

    return IosGlassCard(
      padding: expanded
          ? const EdgeInsets.all(16)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 420;
              return Semantics(
                button: true,
                expanded: expanded,
                hint: expanded ? 'Свернуть пояснение' : 'Развернуть пояснение',
                child: Tooltip(
                  message: expanded ? 'Свернуть' : 'Развернуть',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: toggle,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            IosSquircleIcon(
                              icon: Icons.apartment_rounded,
                              color: accent,
                              size: 32,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                title,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                  color: onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            buildToggleIndicator(wide: wide),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (expanded) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppTheme.subtleFill(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppTheme.glassBorder(context),
                  width: AppTheme.cardBorderWidth,
                ),
              ),
              child: Text(
                explanation,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.38,
                  color: secondaryInk,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAddAffectedHousesCard(
    BuildContext context,
    IncidentResponse incident,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final actionBlue = IncidentDarkActions.actionBlue(context);
    final onSurface = theme.colorScheme.onSurface;
    final secondaryInk = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF474E5D);
    final expanded = _emptyHousesExpanded;

    void toggleEmpty() {
      setState(() => _emptyHousesExpanded = !_emptyHousesExpanded);
    }

    Widget buildToggleIndicator({required bool wide}) {
      final bg = isDark
          ? Colors.white.withAlpha(14)
          : Colors.black.withAlpha(8);
      final border = isDark
          ? Colors.white.withAlpha(52)
          : Colors.black.withAlpha(34);
      final icon = expanded
          ? Icons.keyboard_arrow_up_rounded
          : Icons.keyboard_arrow_down_rounded;
      if (wide) {
        return Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border, width: 0.85),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                expanded ? 'Свернуть' : 'Развернуть',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  color: onSurface,
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, size: 18, color: onSurface),
            ],
          ),
        );
      }
      return Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border, width: 0.85),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 22, color: onSurface),
      );
    }

    final hintText = incident.boilerHouseId != null
        ? 'Нажмите, чтобы указать дома по котельной'
        : 'Нажмите, чтобы указать затронутые дома';

    return IosGlassCard(
      padding: expanded
          ? const EdgeInsets.all(16)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 420;
              return Semantics(
                button: true,
                expanded: expanded,
                hint: expanded ? 'Свернуть раздел' : 'Развернуть раздел',
                child: Tooltip(
                  message: expanded ? 'Свернуть' : 'Развернуть',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: toggleEmpty,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          crossAxisAlignment: expanded
                              ? CrossAxisAlignment.center
                              : CrossAxisAlignment.start,
                          children: [
                            IosSquircleIcon(
                              icon: Icons.apartment_rounded,
                              color: accent,
                              size: 32,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Затронутые дома',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          height: 1.25,
                                        ),
                                  ),
                                  if (!expanded) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      'Не указаны',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        height: 1.3,
                                        color: secondaryInk,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            buildToggleIndicator(wide: wide),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (expanded) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              decoration: BoxDecoration(
                color: AppTheme.subtleFill(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppTheme.glassBorder(context),
                  width: AppTheme.cardBorderWidth,
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    children: [
                      Text(
                        hintText,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: secondaryInk,
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.tonalIcon(
                        onPressed: () => _openEdit(incident),
                        style: FilledButton.styleFrom(
                          backgroundColor: isDark
                              ? IncidentDarkActions.darkBlue.withAlpha(34)
                              : accent.withAlpha(26),
                          foregroundColor: actionBlue,
                          elevation: 0,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          textStyle: theme.textTheme.labelLarge?.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ).copyWith(
                          side: isDark
                              ? WidgetStatePropertyAll(
                                  BorderSide(
                                    color: IncidentDarkActions.darkBlue
                                        .withAlpha(115),
                                    width: 0.9,
                                  ),
                                )
                              : null,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Указать дома'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _resolveTemporaryRepair(IncidentResponse incident) async {
    if (_resolvingTempRepair) return;
    setState(() => _resolvingTempRepair = true);
    try {
      final outcome = await resolveIncidentRepair(ref, incident.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(outcome == WriteOutcome.queued ? offlineSavedMessage : 'Хомут снят / перекладка участка отмечена')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Не удалось снять хомут: $e'),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _resolvingTempRepair = false);
    }
  }

  Widget _buildTemporaryRepairCard(
    BuildContext context,
    IncidentResponse incident, {
    required bool canResolve,
  }) {
    final cs = Theme.of(context).colorScheme;
    final repairType = TemporaryRepairType.fromWire(incident.temporaryRepairType);
    final isActive = incident.hasActiveTemporaryRepair;
    const amber = Color(0xFFF59E0B);
    const amberText = Color(0xFFB45309);

    String fmtDate(String? raw) {
      if (raw == null || raw.isEmpty) return '—';
      final dt = DateTime.tryParse(raw)?.toLocal();
      if (dt == null) return raw;
      return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year}';
    }

    return IosGlassCard(
      key: const ValueKey('incident_detail_temp_repair_card'),
      tintColor: isActive ? amber : const Color(0xFF10B981),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IosSquircleIcon(
                icon: isActive ? Icons.build_rounded : Icons.check_circle_rounded,
                color: isActive ? amber : const Color(0xFF10B981),
                size: 30,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isActive
                          ? 'Временный ремонт: ${repairType.title} (план ОЗП)'
                          : 'Временный ремонт снят (${repairType.title})',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isActive ? amberText : const Color(0xFF047857),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isActive
                          ? 'Установлен: ${fmtDate(incident.createdAt)} • требуется плановая перекладка'
                          : 'Участок переложен / снят: ${fmtDate(incident.temporaryRepairResolvedAt)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isActive && canResolve) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const ValueKey('incident_detail_resolve_clamp_btn'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
              ),
              onPressed: _resolvingTempRepair ? null : () => _resolveTemporaryRepair(incident),
              icon: _resolvingTempRepair
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check_circle_outline_rounded, size: 17),
              label: const Text('Хомут снят / участок переложен'),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (removedPage case final page?) return page;
    final canChat = ref.watch(canReadIncidentChatProvider);
    if (!canChat) _setChatVisible(false);
    final card = singleIncidentProvider(widget.originalId);
    final incidentAsync = ref.watch(card);
    final currentIncident = incidentAsync.asData?.value;
    if (currentIncident != null) {
      if (preparingAppealBrief(currentIncident.gisBriefSource)) {
        ref.watch(appealBriefRefreshProvider(currentIncident.id));
      }
      final deadline = currentIncident.gisReplyDeadline;
      if (currentIncident.needsGisReply && deadline != null) {
        ref.watch(gisDeadlinePassedProvider(deadline));
      }
      _hadIncident = true;
    } else if (_hadIncident && incidentAsync.asData != null && !_closedOnDelete) {
      final id = widget.incidentId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.incidentId != id || !ref.read(canReadIncidentsProvider)) return;
        final latest = ref.read(card).asData;
        if (latest == null || latest.value != null) return;
        _closeDeletedIncident(id < 0
            ? 'Временная запись недоступна. Обновите журнал инцидентов.'
            : 'Инцидент был удалён');
      });
    }
    final perms = ref.watch(permissionStateProvider);
    final hasRso = ref.watch(currentOrganizationFunctionProvider).hasRso;
    final canEdit = perms.hasPermission(PermissionKey.incidentUpdate);
    final canReadBoilerHouse = hasRso &&
        (perms.hasPermission(PermissionKey.boilerHouseRead) ||
            perms.hasPermission(PermissionKey.equipmentRead));
    final verifSummary = hasRso
        ? ref.watch(incidentVerificationsSummaryProvider)[widget.incidentId]
        : null;
    final resolvedBhId = hasRso
        ? (currentIncident?.boilerHouseId ?? verifSummary?.boilerHouseId)
        : null;
    final resolvedBhAddress = hasRso
        ? (currentIncident?.boilerHouse?.address ?? verifSummary?.boilerHouseAddress)
        : null;
    final statusBadge = currentIncident != null
        ? _statusBadgeFor(context, currentIncident)
        : null;
    final isOfflineTemp = widget.incidentId < 0;
    final compactHeader = MediaQuery.sizeOf(context).width < 570;
    final canPrint = canPrintIncidents(perms);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        titleSpacing: 8,
        title: compactHeader
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Инцидент #${widget.incidentId}'),
                    if (statusBadge != null)
                      Text(
                        [statusBadge.$1, if (isOfflineTemp) 'Офлайн'].join(' · '),
                        style: TextStyle(
                          color: statusBadge.$2,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      'Инцидент #${widget.incidentId}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (statusBadge != null) ...[
                    const SizedBox(width: 8),
                    IosStatusPill(
                      label: statusBadge.$1,
                      color: statusBadge.$2,
                      showDot: true,
                    ),
                  ],
                  if (isOfflineTemp) ...[
                    const SizedBox(width: 6),
                    IosStatusPill(
                      label: 'Офлайн',
                      color: AppTheme.orange(context),
                      icon: Icons.cloud_upload_outlined,
                    ),
                  ],
                ],
              ),
        actions: [
          if (currentIncident != null && canPrint) ...[
            IosCircleIconButton(
              key: const Key('incident_detail_print'),
              icon: Icons.print_rounded,
              tooltip: 'Печать и PDF',
              iconColor: IncidentDarkActions.actionBlue(context),
              onPressed: () => showIncidentPrintSheet(
                context,
                ref,
                incidents: [currentIncident],
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (currentIncident != null && canEdit) ...[
            IosCircleIconButton(
              icon: Icons.edit_rounded,
              tooltip: 'Редактировать инцидент',
              iconColor: IncidentDarkActions.actionBlue(context),
              onPressed: () => _openEdit(currentIncident),
            ),
            const SizedBox(width: 6),
          ],
          if (!compactHeader || !canPrint || currentIncident == null) ...[
            _buildRefreshAction(context),
            const SizedBox(width: 6),
          ],
          IosCirclePopupMenuButton<String>(
            icon: Icons.more_horiz_rounded,
            tooltip: 'Ещё',
            onSelected: (action) {
              switch (action) {
                case 'digital_twin':
                  if (resolvedBhId != null && resolvedBhId > 0) {
                    _openDigitalTwin(
                      resolvedBhId,
                      title: resolvedBhAddress,
                    );
                  }
                case 'copy':
                  _copyIncidentSummary(currentIncident);
                case 'chat':
                  _openFullScreenChat();
                case 'refresh':
                  _refresh();
              }
            },
            itemBuilder: (ctx) {
              final onSurface = Theme.of(ctx).colorScheme.onSurface;
              return [
                if (resolvedBhId != null &&
                    resolvedBhId > 0 &&
                    canReadBoilerHouse)
                  PopupMenuItem<String>(
                    value: 'digital_twin',
                    child: Row(
                      children: [
                        Icon(
                          Icons.view_in_ar_rounded,
                          size: 18,
                          color: IncidentDarkActions.actionBlue(ctx),
                        ),
                        const SizedBox(width: 10),
                        const Flexible(
                          child: Text(
                            'Цифровой двойник котельной',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                PopupMenuItem<String>(
                  value: 'copy',
                  child: Row(
                    children: [
                      Icon(Icons.copy_rounded, size: 18, color: onSurface),
                      const SizedBox(width: 10),
                      const Flexible(
                        child: Text(
                          'Копировать номер и заголовок',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                if (canChat) PopupMenuItem<String>(
                  value: 'chat',
                  child: Row(
                    children: [
                      Icon(
                        Icons.forum_outlined,
                        size: 18,
                        color: IncidentDarkActions.actionBlue(ctx),
                      ),
                      const SizedBox(width: 10),
                      const Flexible(
                        child: Text(
                          'Открыть чат на весь экран',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'refresh',
                  enabled: !_refreshing,
                  child: Row(
                    children: [
                      Icon(Icons.refresh_rounded, size: 18, color: onSurface),
                      const SizedBox(width: 10),
                      const Flexible(
                        child: Text(
                          'Обновить',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ];
            },
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: IncidentDarkActions.wrapTheme(
        context: context,
        child: IosAmbientBackdrop(
        child: incidentAsync.when(
        skipLoadingOnReload: widget.originalId != widget.incidentId,
        data: (incident) => RefreshIndicator(
          onRefresh: _refresh,
          child: incident == null
              ? LayoutBuilder(
                  builder: (context, constraints) {
                    final isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    final secondaryColor = isDark
                        ? const Color(0xFFD1D1D6)
                        : const Color(0xFF3D3D45);
                    final compact = constraints.maxHeight < 260;
                    return SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: Center(
                          child: compact
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 14,
                                  ),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 400,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IosSquircleIcon(
                                          icon: Icons.warning_amber_rounded,
                                          color: AppTheme.orange(context),
                                          size: 44,
                                          iconSize: 22,
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          'Инцидент не найден',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.25,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Возможно, он был удалён или ещё не синхронизирован.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: secondaryColor,
                                            fontSize: 13.5,
                                            height: 1.4,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : IosEmptyState(
                                  icon: Icons.warning_amber_rounded,
                                  iconColor: AppTheme.orange(context),
                                  title: 'Инцидент не найден',
                                  subtitle:
                                      'Возможно, он был удалён или ещё не синхронизирован.',
                                  subtitleColor: secondaryColor,
                                ),
                        ),
                      ),
                    );
                  },
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 1020;
                    final gisOnRight = isWide && incident.isGisAppeal;
                    _scheduleChatVisibilityCheck();
                    final hPad =
                        AppTheme.pageHorizontalPadding(constraints.maxWidth);

                    final hasAffectedHouses =
                        (incident.affectedHouseDetails != null &&
                            incident.affectedHouseDetails!.isNotEmpty) ||
                        (incident.affectedHouseIds != null &&
                            incident.affectedHouseIds!.isNotEmpty);

                    final headerCard = IncidentHeaderCard(
                      incident: incident,
                      showRsoDetails: hasRso,
                      gisOnRight: gisOnRight,
                      onOpenGisAppeal: incident.isGisAppeal
                          ? () => _openGisSection(_gisAnswerKey)
                          : null,
                      onStatusToggle:
                          canEdit ? () => _toggleStatus(incident) : null,
                      onEdit: canEdit ? () => _openEdit(incident) : null,
                      isTogglingStatus: _togglingStatus,
                    );

                    final canResolveClamp = hasRso &&
                        (canEdit ||
                            ref
                                .watch(permissionStateProvider)
                                .hasPermission(PermissionKey.heatingNetworkWrite));

                    final chatCard = KeyedSubtree(
                      key: _chatSectionKey,
                      child: IncidentChatCard(incidentId: widget.incidentId),
                    );
                    GisAppealCard gisCard() => GisAppealCard(
                      key: _gisSectionKey,
                      incident: incident,
                      showRegistration: gisOnRight,
                      originalTextKey: _gisTextKey,
                      answerKey: _gisAnswerKey,
                    );

                    final leftCards = <Widget>[
                      headerCard,
                      if (hasRso && incident.isTemporaryRepair) ...[
                        const SizedBox(height: 14),
                        _buildTemporaryRepairCard(
                          context,
                          incident,
                          canResolve: canResolveClamp,
                        ),
                      ],
                      if (incident.isGisAppeal ||
                          (incident.description?.trim().isNotEmpty ?? false) ||
                          incident.gisSummary != null || incident.gisTopic != null) ...[
                        const SizedBox(height: 14),
                        IncidentDescriptionCard(
                          description: incident.description,
                          topic: incident.gisTopic,
                          summary: incident.gisSummary,
                          source: incident.gisBriefSource,
                          original: incident.isGisAppeal ? incident.gisText ?? '' : null,
                          onOpenOriginal: incident.isGisAppeal &&
                                  (incident.gisText?.trim().isNotEmpty ?? false)
                              ? () => _openGisSection(_gisTextKey)
                              : null,
                          action: incident.isGisAppeal
                              ? AppealBriefButton(incident: incident)
                              : null,
                        ),
                      ],
                      if (hasRso && incident.boilerHouse != null) ...[
                        const SizedBox(height: 14),
                        BoilerHouseInfoCard(
                          boilerHouse: incident.boilerHouse!,
                          inactiveBoilerNumbers: incident.inactiveBoilerNumbers,
                          highlightedUnitId: incident.equipmentUnitId,
                          canReadEquipment: perms.hasPermission(
                            PermissionKey.equipmentRead,
                          ),
                          canOpenDigitalTwin: canReadBoilerHouse,
                          onEquipmentChanged: _refresh,
                        ),
                      ] else if (hasRso && incident.boilerHouseId == null) ...[
                        const SizedBox(height: 14),
                        if (verifSummary?.boilerHouseId != null &&
                            verifSummary!.boilerHouseId! > 0)
                          IosGlassCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    IosSquircleIcon(
                                      icon: Icons.factory_rounded,
                                      color: AppTheme.orange(context),
                                      size: 30,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            verifSummary.boilerHouseAddress ??
                                                'Котельная #${verifSummary.boilerHouseId}',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurface,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Определена автоматически по адресу дома',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurface
                                                  .withAlpha(150),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                BoilerLiveTelemetryBanner(
                                  boilerHouseId: verifSummary.boilerHouseId!,
                                  boilerHouseAddress:
                                      verifSummary.boilerHouseAddress,
                                  canOpenDigitalTwin: canReadBoilerHouse,
                                  compact: true,
                                ),
                              ],
                            ),
                          )
                        else
                          _buildNoBoilerHouseCard(
                            context,
                            manualUnset:
                                incident.isGisAppeal || hasAffectedHouses,
                          ),
                      ],
                      if (hasRso &&
                          incident.id > 0 &&
                          (incident.boilerHouseId != null ||
                              incident.isGisAppeal ||
                              (incident.affectedHouseIds?.isNotEmpty ?? false) ||
                              (incident.affectedHouseDetails?.isNotEmpty ?? false))) ...[
                        const SizedBox(height: 14),
                        IncidentTelemetryVerificationCard(
                          incidentId: incident.id,
                          isGisAppeal: incident.isGisAppeal,
                          isGisWithdrawn: incident.isGisWithdrawn,
                          canEdit: canEdit,
                          incidentStatus: incident.effectiveStatus?.name,
                          refreshToken: _verifRefreshToken,
                          onAppliedToGis: _refresh,
                          onOpenDigitalTwin: canReadBoilerHouse
                              ? (bhId, bhAddr) => _openDigitalTwin(
                                    bhId,
                                    title: bhAddr,
                                    section: TwinSection.appeals,
                                  )
                              : null,
                        ),
                      ],
                      if (hasRso &&
                          (incident.boilerStopped ||
                              incident.equipmentUnit != null ||
                              incident.equipmentUnitImpacts.isNotEmpty ||
                              incident.equipmentDefects.isNotEmpty ||
                              (incident.powerLossPercent != null &&
                                  incident.powerLossPercent! > 0) ||
                              (incident.powerLossMw != null &&
                                  incident.powerLossMw! > 0) ||
                              (incident.boilerOperatingMode ?? '').isNotEmpty ||
                              (incident.rootCauseSummary ?? '').isNotEmpty)) ...[
                        const SizedBox(height: 14),
                        IncidentEquipmentDefectsCard(
                          incident: incident,
                          canAct: canEdit ||
                              ref
                                  .watch(permissionStateProvider)
                                  .hasPermission(PermissionKey.equipmentWrite),
                          onUpdated: _refresh,
                        ),
                      ],
                      if (hasAffectedHouses) ...[
                        const SizedBox(height: 14),
                        AffectedHousesCard(
                          houseIds: incident.affectedHouseIds,
                          houseDetails: incident.affectedHouseDetails,
                          onEdit: canEdit ? () => _openEdit(incident) : null,
                          onShowAll: () => _showAllAffectedHouses(incident),
                        ),
                      ] else if (canEdit) ...[
                        const SizedBox(height: 14),
                        _buildAddAffectedHousesCard(context, incident),
                      ],
                      IncidentPurchaseBlock(
                        incidentId: incident.id,
                        closed: incident.isClosedInApp || incident.isGisWithdrawn,
                        refreshToken: _verifRefreshToken,
                        onComplete: canEdit && !_togglingStatus ? () => _toggleStatus(incident) : null,
                      ),
                      if (incident.isGisAppeal && (!gisOnRight || canChat)) ...[
                        const SizedBox(height: 14),
                        gisOnRight ? chatCard : gisCard(),
                      ],
                      const SizedBox(height: 14),
                      IncidentAttachmentsCard(
                        incidentId: widget.incidentId,
                        gisPretrialAttachmentId: incident.gisAnswerPretrialAttachmentId,
                        gisPretrialPdfSha256: incident.gisAnswerPretrialPdfSha256,
                        gisPretrialStatus: incident.gisAnswerPretrialStatus,
                      ),
                      const SizedBox(height: 14),
                      IncidentPhotosCard(
                        incidentId: widget.incidentId,
                        photos: incident.photos ?? [],
                      ),
                    ];

                    final rightCards = <Widget>[
                      if (gisOnRight || canChat) ...[
                        gisOnRight ? gisCard() : chatCard,
                        const SizedBox(height: 14),
                      ],
                      IncidentActivityCard(incidentId: widget.incidentId),
                    ];

                    return SingleChildScrollView(
                      controller: _detailScrollController,
                      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 32),
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: isWide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 6,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: leftCards,
                                  ),
                                ),
                                const SizedBox(width: 18),
                                Expanded(
                                  flex: 5,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: rightCards,
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ...leftCards,
                                const SizedBox(height: 14),
                                ...rightCards,
                              ],
                            ),
                    );
                  },
                ),
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => LayoutBuilder(
          builder: (context, constraints) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final secondaryColor = isDark
                ? const Color(0xFFD1D1D6)
                : const Color(0xFF3D3D45);
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: IosEmptyState(
                    icon: Icons.error_outline_rounded,
                    iconColor: AppTheme.red(context),
                    title: 'Ошибка загрузки',
                    subtitle: '$err',
                    subtitleColor: secondaryColor,
                    action: FilledButton.icon(
                      onPressed: () =>
                          ref.refresh(card),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Повторить'),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        ),
      ),
      ),
    );
  }
}
