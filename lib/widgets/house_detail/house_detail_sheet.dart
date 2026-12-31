import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/incident_access.dart';
import '../../utils/offline_write.dart';
import '../../finance/advances/assist_links.dart';
import '../../models/api_models.dart';
import '../../models/boiler_house_models.dart';
import '../../models/incident_models.dart';
import '../../models/location_models.dart';
import '../../models/permission_key.dart';
import '../house_action_access.dart';
import '../../providers/map_providers.dart';
import '../../screens/accounts_list_screen.dart';
import '../../screens/announcement_editor_screen.dart';
import '../../screens/house_structure_screen.dart';
import '../../screens/off_balance_screen.dart';
import '../../services/location_service.dart';
import '../../services/permission_service.dart';
import '../../services/realtime_event_bus.dart';
import '../../services/tenant_service.dart';
import '../../services/user_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/record_route.dart';
import '../../utils/error_message_mapper.dart';
import '../house_incident_form_dialog.dart';
import '../ios_ui.dart';
import 'house_boiler_card.dart';
import 'house_incidents_card.dart';
import 'house_incidents_pdf_sheet.dart';
import 'house_info_card.dart';
import '../../management_registry/house_management.dart';
import '../../management_registry/house_merge_dialog.dart';
import '../../management_registry/merged_house.dart';
import '../../providers/connectivity_provider.dart';
import '../../management_registry/map_registry.dart';
import 'house_media_docs.dart';

/// Открывает карточку дома (Bottom Sheet) в стиле iOS 27.2.1 Liquid Glass.
Future<void> showHouseDetailSheet(
  BuildContext context, {
  required SavedLocationResponse initialLocation,
  required void Function(SavedLocationResponse loc) onEditLocation,
  ValueChanged<SavedLocationResponse>? onDraw3DBuilding,
  required void Function(SavedLocationResponse loc) onDeleteLocation,
  required void Function(BoilerHouseResponse bh) onOpenBoilerIncidents,
  required void Function(SavedLocationResponse loc) onOpenLocationIncidents,
  void Function(BoilerHouseResponse bh)? onEditBoilerHouse,
  Future<void> Function(SavedLocationResponse loc)? onCreateIncident,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: 1120),
    builder: (sheetCtx) => _HouseDetailSheet(
      initialLocation: initialLocation,
      onEditLocation: onEditLocation,
      onDraw3DBuilding: onDraw3DBuilding,
      onDeleteLocation: onDeleteLocation,
      onOpenBoilerIncidents: onOpenBoilerIncidents,
      onOpenLocationIncidents: onOpenLocationIncidents,
      onEditBoilerHouse: onEditBoilerHouse,
      onCreateIncident: onCreateIncident,
    ),
  );
}

class _HouseDetailSheet extends ConsumerStatefulWidget {
  final SavedLocationResponse initialLocation;
  final bool sourceOnly;
  final ValueChanged<SavedLocationResponse>? onDraw3DBuilding;
  final void Function(SavedLocationResponse loc) onEditLocation;
  final void Function(SavedLocationResponse loc) onDeleteLocation;
  final void Function(BoilerHouseResponse bh) onOpenBoilerIncidents;
  final void Function(SavedLocationResponse loc) onOpenLocationIncidents;
  final void Function(BoilerHouseResponse bh)? onEditBoilerHouse;
  final Future<void> Function(SavedLocationResponse loc)? onCreateIncident;

  const _HouseDetailSheet({
    required this.initialLocation,
    this.sourceOnly = false,
    this.onDraw3DBuilding,
    required this.onEditLocation,
    required this.onDeleteLocation,
    required this.onOpenBoilerIncidents,
    required this.onOpenLocationIncidents,
    this.onEditBoilerHouse,
    this.onCreateIncident,
  });

  @override
  ConsumerState<_HouseDetailSheet> createState() => _HouseDetailSheetState();
}

class _HouseDetailSheetState extends ConsumerState<_HouseDetailSheet>
    with RecordRoute<_HouseDetailSheet> {
  bool _togglingOffBalance = false;
  StreamSubscription<RealtimeDomainEvent>? _rtDeleteSub;

  SavedLocationResponse get initialLocation => widget.initialLocation;
  void Function(SavedLocationResponse loc) get onEditLocation => widget.onEditLocation;
  void Function(SavedLocationResponse loc) get onDeleteLocation => widget.onDeleteLocation;
  void Function(BoilerHouseResponse bh) get onOpenBoilerIncidents => widget.onOpenBoilerIncidents;
  void Function(SavedLocationResponse loc) get onOpenLocationIncidents => widget.onOpenLocationIncidents;
  void Function(BoilerHouseResponse bh)? get onEditBoilerHouse => widget.onEditBoilerHouse;
  Future<void> Function(SavedLocationResponse loc)? get onCreateIncident => widget.onCreateIncident;

  @override
  void initState() {
    super.initState();
    _rtDeleteSub = ref
        .read(realtimeEventBusProvider)
        .onEntity('saved_location', entityId: widget.initialLocation.id)
        .listen((event) {
      if (!canUseRecord || event.entityType != 'saved_location' ||
          !event.affectsId(initialLocation.id)) {
        return;
      }
      if (event.action == RealtimeAction.delete) {
        _closeDeletedHouse();
      } else if (event.action == RealtimeAction.update &&
          event.entityData?['is_off_balance'] == true &&
          widget.initialLocation.isOffBalance != true) {
        _closeMovedOffBalance();
      }
    });
  }

  @override
  void dispose() {
    _rtDeleteSub?.cancel();
    super.dispose();
  }

  void _closeDeletedHouse() {
    closeRecord('Дом был удалён на другом устройстве');
  }

  void _closeMovedOffBalance() {
    closeRecord('Дом перенесён в «Снятые с баланса»');
  }

  Future<void> _confirmAndToggleOffBalance(
    BuildContext sheetCtx,
    SavedLocationResponse loc,
  ) async {
    if (_togglingOffBalance || !canUseRecord || loc.id != initialLocation.id ||
        !ref.read(houseActionsProvider).manage) {
      return;
    }
    final currentlyOff = loc.isOffBalance == true;
    final targetOff = !currentlyOff;
    final reasonCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: sheetCtx,
      builder: (dlgCtx) {
        final narrowDlg = MediaQuery.sizeOf(dlgCtx).width < 380;
        final isDarkDlg = Theme.of(dlgCtx).brightness == Brightness.dark;
        final confirmBg = targetOff
            ? (isDarkDlg ? AppTheme.orange(dlgCtx) : const Color(0xFFD96B00))
            : AppTheme.green(dlgCtx);
        return AlertDialog(
          scrollable: true,
          insetPadding: EdgeInsets.symmetric(
            horizontal: narrowDlg ? 14 : 24,
            vertical: 16,
          ),
          titlePadding: EdgeInsets.fromLTRB(
            narrowDlg ? 18 : 24,
            20,
            narrowDlg ? 18 : 24,
            0,
          ),
          contentPadding: EdgeInsets.fromLTRB(
            narrowDlg ? 18 : 24,
            12,
            narrowDlg ? 18 : 24,
            8,
          ),
          actionsPadding: EdgeInsets.fromLTRB(
            narrowDlg ? 14 : 20,
            6,
            narrowDlg ? 14 : 20,
            14,
          ),
          title: Text(
            targetOff ? 'Снять дом с баланса?' : 'Вернуть дом на баланс?',
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  targetOff
                      ? 'Дом «${loc.name}» будет перенесён в раздел «Снятые с баланса» и исключён из:\n'
                          '• главного экрана и карты;\n'
                          '• обычных платёжных документов, ЛС и автоначислений;\n'
                          '• всех отчётов, реестров, аналитики и конструктора отчётов;\n'
                          '• интеграции и выгрузок ГИС ЖКХ.\n\n'
                          'Просмотр и приём оплаты по старым долгам останутся доступны в разделе «Снятые с баланса».'
                      : 'Дом «${loc.name}» снова появится на главном экране, в обычных платёжных документах, лицевых счетах, начислениях, отчётах и выгрузках ГИС ЖКХ.',
                ),
                if (targetOff) ...[
                  const SizedBox(height: 14),
                  TextField(
                    controller: reasonCtrl,
                    maxLength: 60,
                    decoration: const InputDecoration(
                      labelText: 'Причина (необязательно)',
                      hintText: 'Например: дом снесён или передан в другую УК',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlgCtx, false),
              style: narrowDlg
                  ? TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    )
                  : null,
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: confirmBg,
                padding: EdgeInsets.symmetric(
                  horizontal: narrowDlg ? 14 : 18,
                  vertical: 11,
                ),
              ),
              onPressed: () => Navigator.pop(dlgCtx, true),
              child: Text(targetOff ? 'Снять с баланса' : 'Вернуть на баланс'),
            ),
          ],
        );
      },
    );

    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();

    if (!mounted || confirmed != true || !canUseRecord || loc.id != initialLocation.id ||
        !ref.read(houseActionsProvider).manage) {
      return;
    }

    setState(() => _togglingOffBalance = true);
    final session = TenantService.sessionGeneration;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(locationServiceProvider).setOffBalance(
            loc.id,
            isOffBalance: targetOff,
            reason: targetOff && reason.isNotEmpty ? reason : null,
          );
      if (!canUseRecord || loc.id != initialLocation.id) return;
      final message = targetOff
          ? 'Дом «${loc.name}» снят с баланса и исключён из отчётов и ГИС ЖКХ'
          : 'Дом «${loc.name}» возвращён на баланс';
      closeRecord(
        message,
        notice: SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 5),
          action: targetOff
              ? SnackBarAction(
                  label: 'Открыть',
                  onPressed: () {
                    if (!navigator.mounted || session != TenantService.sessionGeneration) return;
                    navigator.push(
                      MaterialPageRoute(
                        builder: (_) => const OffBalanceScreen(),
                      ),
                    );
                  },
                )
              : null,
        ),
      );
    } catch (e) {
      if (!mounted || !canUseRecord) return;
      setState(() => _togglingOffBalance = false);
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Не удалось изменить статус: ${ErrorMessageMapper.map(e)}'),
          backgroundColor: AppTheme.red(context),
        ),
      );
    }
  }

  String _buildSubtitle(SavedLocationResponse loc, RegistryMapSnapshot? registry) {
    final parts = <String>[];
    if (loc.floors != null && loc.floors! > 0) {
      parts.add('${loc.floors} эт.');
    }
    if (loc.residentsCount != null && loc.residentsCount! > 0) {
      parts.add('${loc.residentsCount} жил.');
    }
    final uk = registryCompanyLabel(loc, registry)?.trim() ?? '';
    if (uk.isNotEmpty) {
      parts.add(uk);
    }
    return parts.join(' • ');
  }

  Future<void> _handleCreateIncident(
    BuildContext sheetCtx,
    SavedLocationResponse loc,
  ) async {
    if (!ref.read(canCreateIncidentProvider)) return;
    final session = TenantService.sessionGeneration;
    if (onCreateIncident != null) {
      await onCreateIncident!(loc);
      return;
    }
    final result = await showDialog<WriteOutcome>(
      context: sheetCtx,
      builder: (dlgCtx) => HouseIncidentFormDialog(
        house: loc,
        canSubmit: () => canUseRecord && initialLocation.id == loc.id,
      ),
    );
    if (result != null && sheetCtx.mounted && session == TenantService.sessionGeneration) {
      ScaffoldMessenger.of(sheetCtx).showSnackBar(
        SnackBar(content: Text(result == WriteOutcome.queued ? offlineSavedMessage : 'Инцидент создан')),
      );
    }
  }

  void _copyAddress(BuildContext sheetCtx, String address) {
    Clipboard.setData(ClipboardData(text: address));
    ScaffoldMessenger.of(sheetCtx).showSnackBar(
      const SnackBar(
        content: Text('Адрес скопирован'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _openSource(int id, MergedHouse pair) async {
    final session = TenantService.sessionGeneration;
    try {
      final source = ref.read(mapDataProvider).locations
          .where((h) => h.id == id).firstOrNull ??
          await ref.read(locationServiceProvider).getSavedLocation(id)
              .timeout(const Duration(seconds: 10));
      if (!mounted || session != TenantService.sessionGeneration ||
          !pair.accepts(source) ||
          ref.read(registryMapProvider)?.mergeFor(source)?.primaryId != pair.primaryId) {
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(maxWidth: 1120),
        builder: (_) => _HouseDetailSheet(
          initialLocation: source,
          sourceOnly: true,
          onEditLocation: onEditLocation,
          onDeleteLocation: onDeleteLocation,
          onOpenBoilerIncidents: onOpenBoilerIncidents,
          onOpenLocationIncidents: onOpenLocationIncidents,
          onEditBoilerHouse: onEditBoilerHouse,
          onCreateIncident: onCreateIncident,
        ),
      );
    } catch (_) {
      if (mounted && session == TenantService.sessionGeneration) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось открыть исходную запись ГИС.')),
        );
      }
    }
  }

  Widget _management(SavedLocationResponse loc, MergedHouse? pair, bool canMerge) {
    if (widget.sourceOnly) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Исходная запись ГИС № ${loc.gisUniqueNumber}. Здесь показаны её собственные данные.'),
        const SizedBox(height: 8),
        HouseManagement(loc, sourceOnly: true),
      ]);
    }
    if (pair == null && !canMerge) return HouseManagement(loc);
    final colors = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (pair != null) ...[
        Text(pair.needsReview
            ? 'Данные ГИС изменились. Проверьте выбранные характеристики.'
            : 'Дом объединён из двух записей ГИС',
            style: TextStyle(fontWeight: FontWeight.w600,
                color: pair.needsReview ? AppTheme.orange(context) : colors.primary)),
        if (pair.localOnly) ...[
          const SizedBox(height: 4),
          const Text('Объединение действует только в вашей организации.'),
        ],
        const SizedBox(height: 4),
        Text('Лицевые счета и документы открываются по основной записи № ${pair.primaryNumber}. Данные каждой записи доступны отдельно.',
            style: Theme.of(context).textTheme.bodySmall),
        PopupMenuButton<int>(
          tooltip: 'Открыть исходную запись',
          onSelected: (id) => _openSource(id, pair),
          itemBuilder: (_) => [
            PopupMenuItem(value: pair.primaryId, child: Text('ГИС № ${pair.primaryNumber} · основная')),
            PopupMenuItem(value: pair.otherId, child: Text('ГИС № ${pair.otherNumber}')),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('Исходные записи ГИС  ▾', style: TextStyle(color: colors.primary)),
          ),
        ),
      ],
      if (canMerge)
        FilledButton.tonalIcon(
          icon: const Icon(Icons.merge_rounded, size: 18),
          label: Text(pair == null ? 'Объединить в один дом' : 'Изменить выбор данных'),
          onPressed: () async {
            if (await showHouseMergeDialog(context, loc.id,
                peerId: pair != null && pair.localOnly
                    ? (loc.id == pair.primaryId ? pair.otherId : pair.primaryId)
                    : null) && mounted) {
              // The user may have picked a different primary ID.
              if (ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context);
            }
          },
        ),
      const SizedBox(height: 8),
      HouseManagement(loc),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (removedPage case final page?) return page;
    final data = ref.watch(mapDataProvider);

    SavedLocationResponse? liveLoc;
    for (final item in data.locations) {
      if (item.id == initialLocation.id) {
        liveLoc = item;
        break;
      }
    }
    if (liveLoc == null &&
        data.directory == null &&
        initialLocation.isOffBalance != true &&
        !data.isLoading &&
        !recordRemoved && !_togglingOffBalance) {
      final id = initialLocation.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!canUseRecord || initialLocation.id != id || _togglingOffBalance) return;
        final latest = ref.read(mapDataProvider);
        if (latest.isLoading || latest.directory != null ||
            latest.locations.any((item) => item.id == id)) {
          return;
        }
        _closeDeletedHouse();
      });
    }
    final loc = liveLoc ?? initialLocation;
    final map = ref.watch(registryMapProvider);
    final registry = widget.sourceOnly ? map?.sources : map;
    final pair = registry?.mergeFor(loc);
    final shown = pair?.display(loc) ?? loc;
    final ids = {loc.id, if (pair != null) ...[pair.primaryId, pair.otherId]};

    final hasRso = ref.watch(currentOrganizationFunctionProvider).hasRso;
    BoilerHouseResponse? linkedBH;
    if (hasRso && loc.boilerHouseId != null &&
        ref.watch(permissionStateProvider).hasPermission(PermissionKey.boilerHouseRead)) {
      for (final bh in data.boilerHouses) {
        if (bh.id == loc.boilerHouseId) {
          linkedBH = bh;
          break;
        }
      }
    }

    final canRead = ref.watch(canReadIncidentsProvider);
    final canCreate = ref.watch(canCreateIncidentProvider);
    final boilerActiveIncidents = !canRead || linkedBH == null
        ? const <IncidentResponse>[]
        : data.incidents
            .where((inc) => inc.boilerHouseId == linkedBH!.id && inc.isActiveNow)
            .toList();

    final houseAllIncidents = !canRead ? const <IncidentResponse>[] : data.incidents
        .where((inc) =>
            (inc.affectedHouseIds?.any(ids.contains) ?? false) ||
            (inc.affectedHouseDetails
                    ?.any((d) => ids.contains(d.savedLocationId)) ??
                false))
        .toList();

    final houseActiveIncidents = houseAllIncidents.where((inc) => inc.isActiveNow).toList();

    final hasCriticalActiveIncident = houseActiveIncidents.any((inc) =>
        inc.severity?.trim() == '1' ||
        inc.supplyFullyStopped == true ||
        inc.resourceHotWaterStopped == 1 ||
        inc.resourceHeatingStopped == 1);

    final usersMap =
        ref.watch(usersMapProvider).value ?? const <int, APIUserResponse>{};
    final userNamesMap = <int, String>{
      for (final entry in usersMap.entries)
        entry.key: entry.value.formattedDisplayName,
    };

    final accountsCount = loc.accountsCount ?? loc.accounts?.length ?? 0;
    final perms = ref.watch(permissionStateProvider);
    final canCreateAnnouncement =
        perms.hasPermission(PermissionKey.announcementCreate);
    final actions = ref.watch(houseActionsProvider);
    final canUpdateLocation = actions.edit;
    bool currentHouse() => canUseRecord && loc.id == initialLocation.id;
    final canMerge = !widget.sourceOnly && canUpdateLocation &&
        registry != null && !registry.cached &&
        (pair?.localOnly == true || registry.confirmedPairIds.contains(loc.id)) &&
        registry.byLocation[loc.id]?['gis']?['house_merge_blocked_reason'] == null &&
        !ref.watch(isOfflineProvider);
    final isOffBalance = loc.isOffBalance == true;

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (sheetCtx, scrollController) {
        final glassBorder = AppTheme.glassBorder(sheetCtx);
        final narrow = MediaQuery.sizeOf(sheetCtx).width < 480;
        final subtitle = _buildSubtitle(shown, registry);

        final houseIconColor = houseActiveIncidents.isNotEmpty
            ? (hasCriticalActiveIncident
                ? AppTheme.red(sheetCtx)
                : AppTheme.orange(sheetCtx))
            : AppTheme.green(sheetCtx);

        final infoCard = HouseInfoCard(
          management: _management(loc, pair, canMerge),
          location: shown,
          commissioningYear: pair?.values['gis_commissioning_year'] as int?,
          showThermalServices: hasRso,
          onEdit: !canUpdateLocation ? null : () {
            if (!currentHouse() || !ref.read(houseActionsProvider).edit) return;
            Navigator.pop(sheetCtx);
            onEditLocation(loc);
          },
        );

        final incidentsCard = HouseIncidentsCard(
          location: loc,
          incidents: houseAllIncidents,
          boilerHouse: linkedBH,
          onCreateIncident: canCreate ? () => _handleCreateIncident(sheetCtx, loc) : null,
          onOpenJournal: !canRead ? null : () {
            Navigator.pop(sheetCtx);
            onOpenLocationIncidents(loc);
          },
        );

        final quickActions = _buildQuickActions(
          sheetCtx,
          loc: loc,
          accountsCount: accountsCount,
          houseActiveIncidentsCount: houseActiveIncidents.length,
          houseTotalIncidentsCount: houseAllIncidents.length,
          canReadIncidents: canRead,
          canCreateAnnouncement: canCreateAnnouncement,
          canUpdateLocation: canUpdateLocation,
          canManage: actions.manage,
        );

        final boilerCard = linkedBH != null
            ? HouseBoilerCard(
                boilerHouse: linkedBH,
                location: loc,
                activeIncidents: boilerActiveIncidents,
                houseActiveIncidents: houseActiveIncidents,
                onOpenIncidents: !canRead ? null : () {
                  Navigator.pop(sheetCtx);
                  onOpenBoilerIncidents(linkedBH!);
                },
                onOpenHouseIncidents: !canRead ? null : () {
                  Navigator.pop(sheetCtx);
                  onOpenLocationIncidents(loc);
                },
                onEditBoilerHouse: onEditBoilerHouse != null
                    ? () {
                        Navigator.pop(sheetCtx);
                        onEditBoilerHouse!(linkedBH!);
                      }
                    : null,
              )
            : null;

        final photosCard = HousePhotosCard(location: loc);

        return Container(
          decoration: BoxDecoration(
            color: Theme.of(sheetCtx).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppTheme.sheetCornerRadius),
            ),
            border: Border(
              top: BorderSide(color: glassBorder, width: 0.8),
              left: BorderSide(color: glassBorder, width: 0.6),
              right: BorderSide(color: glassBorder, width: 0.6),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              IosSheetHeader(
                title: loc.name,
                titleMaxLines: narrow ? 3 : 2,
                subtitle: subtitle.isNotEmpty ? subtitle : null,
                icon: narrow ? null : Icons.home_rounded,
                iconColor: houseIconColor,
                onClose: () => Navigator.pop(sheetCtx),
                actions: [
                  if (canCreate) IosCircleIconButton(
                    icon: Icons.add_alert_outlined,
                    tooltip: 'Создать инцидент',
                    iconColor: Theme.of(sheetCtx).colorScheme.primary,
                    size: 32,
                    iconSize: 18,
                    onPressed: () => _handleCreateIncident(sheetCtx, loc),
                  ),
                  const SizedBox(width: 6),
                  IosCirclePopupMenuButton<String>(
                    icon: Icons.more_horiz_rounded,
                    tooltip: 'Действия',
                    size: 32,
                    iconSize: 18,
                    onSelected: (value) {
                      switch (value) {
                        case 'edit':
                          if (!currentHouse() || !ref.read(houseActionsProvider).edit) return;
                          Navigator.pop(sheetCtx);
                          onEditLocation(loc);
                          break;
                        case 'copy_address':
                          _copyAddress(sheetCtx, loc.name);
                          break;
                        case 'incidents':
                          if (!ref.read(canReadIncidentsProvider)) return;
                          Navigator.pop(sheetCtx);
                          onOpenLocationIncidents(loc);
                          break;
                        case 'export_pdf':
                          if (!ref.read(canReadIncidentsProvider)) return;
                          showHouseIncidentsPdfSheet(
                            sheetCtx,
                            location: loc,
                            incidents: houseAllIncidents,
                            boilerHouse: linkedBH,
                            userNames: userNamesMap,
                          );
                          break;
                        case 'toggle_off_balance':
                          _confirmAndToggleOffBalance(sheetCtx, loc);
                          break;
                        case 'delete':
                          if (!currentHouse() || !ref.read(houseActionsProvider).delete) return;
                          Navigator.pop(sheetCtx);
                          onDeleteLocation(loc);
                          break;
                      }
                    },
                    itemBuilder: (menuCtx) => [
                      if (canUpdateLocation) const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_rounded, size: 19),
                            SizedBox(width: 10),
                            Flexible(child: Text('Редактировать дом')),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'copy_address',
                        child: Row(
                          children: [
                            Icon(Icons.copy_rounded, size: 19),
                            SizedBox(width: 10),
                            Flexible(child: Text('Скопировать адрес')),
                          ],
                        ),
                      ),
                      if (canRead) const PopupMenuItem(
                        value: 'incidents',
                        child: Row(
                          children: [
                            Icon(Icons.warning_amber_rounded, size: 19),
                            SizedBox(width: 10),
                            Flexible(child: Text('Инциденты по дому')),
                          ],
                        ),
                      ),
                      if (houseAllIncidents.isNotEmpty)
                        const PopupMenuItem(
                          value: 'export_pdf',
                          child: Row(
                            children: [
                              Icon(Icons.picture_as_pdf_rounded, size: 19),
                              SizedBox(width: 10),
                              Flexible(child: Text('Экспорт инцидентов в PDF')),
                            ],
                          ),
                        ),
                      if (actions.manage || actions.delete) const PopupMenuDivider(),
                      if (actions.manage)
                        PopupMenuItem(
                          value: 'toggle_off_balance',
                          child: Builder(
                            builder: (itemCtx) {
                              final isDarkMenu =
                                  Theme.of(itemCtx).brightness ==
                                      Brightness.dark;
                              final itemColor = isOffBalance
                                  ? (isDarkMenu
                                      ? AppTheme.green(itemCtx)
                                      : const Color(0xFF1B7F3A))
                                  : (isDarkMenu
                                      ? AppTheme.orange(itemCtx)
                                      : const Color(0xFFB25900));
                              return Row(
                                children: [
                                  Icon(
                                    isOffBalance
                                        ? Icons.unarchive_outlined
                                        : Icons.domain_disabled_rounded,
                                    size: 19,
                                    color: itemColor,
                                  ),
                                  const SizedBox(width: 10),
                                  Flexible(child: Text(
                                    isOffBalance
                                        ? 'Вернуть на баланс'
                                        : 'Снять с баланса',
                                    style: TextStyle(color: itemColor),
                                  )),
                                ],
                              );
                            },
                          ),
                        ),
                      if (actions.delete) PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline_rounded,
                              size: 19,
                              color: AppTheme.red(menuCtx),
                            ),
                            const SizedBox(width: 10),
                            Flexible(child: Text(
                              'Удалить дом',
                              style: TextStyle(color: AppTheme.red(menuCtx)),
                            )),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (ctx, constraints) {
                    final bottomSafe = MediaQuery.paddingOf(ctx).bottom;
                    final isWide = constraints.maxWidth >= 780;
                    if (isWide) {
                      return ListView(
                        controller: scrollController,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.fromLTRB(
                          20,
                          16,
                          20,
                          32 + bottomSafe,
                        ),
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 11,
                                child: Column(
                                  children: [
                                    infoCard,
                                    const SizedBox(height: 16),
                                    quickActions,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 10,
                                child: Column(
                                  children: [
                                    if (canRead) incidentsCard,
                                    if (boilerCard != null) ...[
                                      const SizedBox(height: 16),
                                      boilerCard,
                                    ],
                                    const SizedBox(height: 16),
                                    photosCard,
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    }

                    final hPad = constraints.maxWidth >= 600
                        ? 24.0
                        : (constraints.maxWidth < 360 ? 12.0 : 16.0);
                    return ListView(
                      controller: scrollController,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        hPad,
                        14,
                        hPad,
                        32 + bottomSafe,
                      ),
                      children: [
                        infoCard,
                        const SizedBox(height: 14),
                        if (canRead) incidentsCard,
                        const SizedBox(height: 14),
                        quickActions,
                        if (boilerCard != null) ...[
                          const SizedBox(height: 14),
                          boilerCard,
                        ],
                        const SizedBox(height: 14),
                        photosCard,
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildQuickActions(
    BuildContext sheetCtx, {
    required SavedLocationResponse loc,
    required int accountsCount,
    required int houseActiveIncidentsCount,
    required int houseTotalIncidentsCount,
    required bool canReadIncidents,
    required bool canCreateAnnouncement,
    required bool canUpdateLocation,
    required bool canManage,
  }) {
    final accent = AppTheme.accent(sheetCtx);
    final green = AppTheme.green(sheetCtx);
    final orange = AppTheme.orange(sheetCtx);
    final red = AppTheme.red(sheetCtx);
    final isOffBalance = loc.isOffBalance == true;

    return IosGroupedSection(
      header: 'Разделы',
      children: [
        IosNavTile(
          icon: Icons.people_rounded,
          iconColor: accent,
          title: 'Лицевые счета',
          trailing: IosStatusPill(
            label: '$accountsCount',
            color: accent,
          ),
          onTap: () {
            final navigator = Navigator.of(sheetCtx);
            navigator.pop();
            navigator.push(
              MaterialPageRoute(
                builder: (_) => AccountsListScreen(locationId: loc.id),
              ),
            );
          },
        ),
        IosNavTile(
          icon: Icons.folder_rounded,
          iconColor: AppTheme.systemIndigo,
          title: 'Документы дома',
          onTap: () => showHouseDocumentsSheet(
            sheetCtx,
            locationId: loc.id,
            houseName: loc.name,
          ),
        ),
        if (canSearchAdvances(advanceMenu(ref)))
          IosNavTile(
            icon: Icons.request_quote_outlined,
            iconColor: AppTheme.systemTeal,
            title: 'Заявки по дому',
            subtitle: advanceTitle,
            onTap: () => Navigator.pushNamed(sheetCtx, advancePath,
                arguments: {'house_id': loc.id}),
          ),
        if (advanceMenu(ref).contains('advance.records'))
          IosNavTile(
            icon: Icons.description_outlined,
            iconColor: AppTheme.systemIndigo,
            title: 'Акты и письма по дому',
            onTap: () => Navigator.pushNamed(sheetCtx, advancePath,
                arguments: {'section': 'records', 'house_id': loc.id}),
          ),
        IosNavTile(
          icon: Icons.door_front_door_rounded,
          iconColor: AppTheme.systemTeal,
          title: 'Подъезды и лифты',
          trailingText:
              (loc.entrancesCount != null && loc.entrancesCount! > 0)
                  ? '${loc.entrancesCount}'
                  : null,
          onTap: () {
            final navigator = Navigator.of(sheetCtx);
            navigator.pop();
            navigator.push(
              MaterialPageRoute(
                builder: (_) => HouseStructureScreen(
                  locationId: loc.id,
                  houseName: loc.name,
                  houseFloors: loc.floors,
                  houseYearBuilt: loc.yearBuilt,
                ),
              ),
            );
          },
        ),
        if (canCreateAnnouncement)
          IosNavTile(
            icon: Icons.campaign_rounded,
            iconColor: orange,
            title: 'Объявление по дому',
            subtitle: 'Срочное уведомление всем жильцам этого дома',
            onTap: () {
              final navigator = Navigator.of(sheetCtx);
              navigator.pop();
              navigator.push(
                MaterialPageRoute(
                  builder: (_) => AnnouncementEditorScreen(
                    initialTargetType: 'location',
                    initialLocationId: loc.id,
                    initialLocationName: loc.name,
                  ),
                ),
              );
            },
          ),
        if (canReadIncidents) IosNavTile(
          icon: Icons.warning_amber_rounded,
          iconColor: houseActiveIncidentsCount > 0 ? red : orange,
          title: 'Инциденты по дому',
          trailing: houseActiveIncidentsCount > 0
              ? IosStatusPill(
                  label: houseTotalIncidentsCount > houseActiveIncidentsCount
                      ? '$houseActiveIncidentsCount / $houseTotalIncidentsCount'
                      : '$houseActiveIncidentsCount',
                  color: red,
                  showDot: true,
                )
              : houseTotalIncidentsCount > 0
                  ? IosStatusPill(
                      label: '$houseTotalIncidentsCount',
                      color: orange,
                    )
                  : null,
          onTap: () {
            Navigator.pop(sheetCtx);
            onOpenLocationIncidents(loc);
          },
        ),
        if (canUpdateLocation && widget.onDraw3DBuilding != null)
          IosNavTile(
            icon: Icons.view_in_ar_rounded,
            iconColor: accent,
            title: 'Изменить 3D-контур',
            subtitle: 'Стены, высота и этажность на карте',
            onTap: () {
              if (!canUseRecord || loc.id != initialLocation.id ||
                  !ref.read(houseActionsProvider).edit) {
                return;
              }
              Navigator.pop(sheetCtx);
              widget.onDraw3DBuilding!(loc);
            },
          ),
        if (canManage)
          IosNavTile(
            icon: isOffBalance
                ? Icons.unarchive_outlined
                : Icons.domain_disabled_rounded,
            iconColor: isOffBalance ? green : orange,
            title: isOffBalance ? 'Вернуть дом на баланс' : 'Снять дом с баланса',
            subtitle: isOffBalance
                ? 'Восстановить в отчётах, ПД, ЛС и ГИС ЖКХ'
                : 'Исключить из отчётов, ПД, ЛС и ГИС ЖКХ',
            trailing: _togglingOffBalance
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
            onTap: _togglingOffBalance
                ? null
                : () => _confirmAndToggleOffBalance(sheetCtx, loc),
          ),
      ],
    );
  }
}
