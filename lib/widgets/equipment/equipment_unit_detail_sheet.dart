/// Расширенная карточка котла / общекотельной группы (4 вкладки):
/// 1) Паспорт и характеристики;
/// 2) Схема котла (PNG/JPG/WEBP/PDF, InteractiveViewer 5× + интерактивные пины 0..1);
/// 3) Узлы и запчасти (редактирование, замена «Было → Стало», счётчик отказов за год);
/// 4) История замен и модернизаций.
///
/// Кроссплатформенный (Web/Mobile, загрузка файлов строго через байты).
library;

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../models/equipment_models.dart';
import '../../models/permission_key.dart';
import '../../services/equipment_service.dart';
import '../../services/permission_service.dart';
import '../../services/realtime_event_bus.dart';
import '../../utils/realtime_screen_mixin.dart';
import '../../utils/app_theme.dart';
import '../ios_ui.dart';
import 'component_replace_dialog.dart';

/// Открывает 4-вкладочную карточку котла / общекотельной группы.
Future<void> showEquipmentUnitDetailSheet(
  BuildContext context, {
  required int unitId,
  required int boilerHouseId,
  VoidCallback? onChanged,
  EquipmentUnitDetailModel? initialDetail,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: 1080),
    builder: (_) => EquipmentUnitDetailSheet(
      unitId: unitId,
      boilerHouseId: boilerHouseId,
      onChanged: onChanged,
      initialDetail: initialDetail,
    ),
  );
}

/// Диалог создания нового котла или общекотельной группы.
Future<BoilerEquipmentUnitModel?> showCreateEquipmentUnitDialog(
  BuildContext context, {
  required int boilerHouseId,
}) {
  return showDialog<BoilerEquipmentUnitModel>(
    context: context,
    builder: (_) => _CreateEquipmentUnitDialog(boilerHouseId: boilerHouseId),
  );
}

class EquipmentUnitDetailSheet extends ConsumerStatefulWidget {
  final int unitId;
  final int boilerHouseId;
  final VoidCallback? onChanged;
  final EquipmentUnitDetailModel? initialDetail;

  const EquipmentUnitDetailSheet({
    super.key,
    required this.unitId,
    required this.boilerHouseId,
    this.onChanged,
    this.initialDetail,
  });

  @override
  ConsumerState<EquipmentUnitDetailSheet> createState() =>
      _EquipmentUnitDetailSheetState();
}

class _EquipmentUnitDetailSheetState
    extends ConsumerState<EquipmentUnitDetailSheet>
    with SingleTickerProviderStateMixin, RealtimeScreenMixin<EquipmentUnitDetailSheet> {
  int _request = 0;
  bool _closed = false;
  late final TabController _tabController;
  EquipmentUnitDetailModel? _detail;
  bool _loading = true;
  bool _includeArchived = false;
  bool _uploadingDoc = false;
  String? _error;
  bool _tabsCanScrollLeft = false;
  bool _tabsCanScrollRight = false;
  bool _pendingTabsLeft = false;
  bool _pendingTabsRight = false;
  bool _tabHintUpdateScheduled = false;

  // Режим расстановки пина на схеме
  EquipmentComponentModel? _pinPlacementComponent;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    if (widget.initialDetail != null) {
      _detail = widget.initialDetail;
      _loading = false;
    } else {
      _loadDetail();
      subscribeRealtime(
        const {...equipmentEvents, 'boiler_house'},
        where: (event) => affectsEquipmentUnit(event, widget.unitId, widget.boilerHouseId),
        onEvents: (events) {
          if (events.any((e) => e.action == RealtimeAction.delete &&
              ((e.entityType == 'boiler_equipment_unit' && e.affectsId(widget.unitId)) ||
               (e.entityType == 'boiler_house' && e.affectsId(widget.boilerHouseId))))) {
            _closeRemoved();
            return;
          }
          _loadDetail();
        },
      );
    }
  }

  void _closeRemoved() {
    if (!mounted || _closed) return;
    _closed = true;
    ++_request;
    final route = ModalRoute.of(context);
    if (route != null && !route.isFirst && route.isActive) {
      Navigator.of(context).removeRoute(route);
    } else {
      setState(() {
        _detail = null;
        _loading = false;
        _error = 'Карточка оборудования больше недоступна';
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    if (!mounted || _closed) return;
    final request = ++_request;
    setState(() {
      _loading = _detail == null;
      _error = null;
    });
    try {
      final d = await ref.read(equipmentServiceProvider).getUnitDetail(
            widget.unitId,
            includeArchived: _includeArchived,
          );
      if (mounted && request == _request) {
        setState(() {
          // Keep the version the user selected even if realtime refreshes the sheet.
          if (_pinPlacementComponent != null &&
              !d.components.any((c) => c.id == _pinPlacementComponent?.id)) {
            _pinPlacementComponent = null;
          }
          _detail = d;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted && request == _request) {
        if (e is DioException && const [403, 404, 410].contains(e.response?.statusCode)) {
          _closeRemoved();
          return;
        }
        setState(() {
          _loading = false;
          _error = 'Не удалось загрузить карточку: $e';
        });
      }
    }
  }

  void _notifyChanged() {
    if (!mounted || _closed) return;
    ref.invalidate(boilerHouseEquipmentSummaryProvider(widget.boilerHouseId));
    widget.onChanged?.call();
  }

  Future<void> _uploadDocument() async {
    final picked = await FilePicker.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp', 'pdf'],
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) return;
    if (!mounted) return;

    final isPdf = file.name.toLowerCase().endsWith('.pdf');
    String selectedType = isPdf ? 'passport' : 'schematic';
    bool isPrimary = !isPdf && (_detail?.primarySchematic == null);
    String docTitle = file.name;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Загрузка схемы / документа'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: docTitle,
                decoration: const InputDecoration(
                  labelText: 'Название документа',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => docTitle = v,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: selectedType,
                decoration: const InputDecoration(
                  labelText: 'Тип документа',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: EquipmentCatalogs.documentTypeLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => selectedType = v);
                },
              ),
              if (!isPdf) ...[
                const SizedBox(height: 6),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: isPrimary,
                  title: const Text('Сделать основной интерактивной схемой'),
                  onChanged: (v) => setDlg(() => isPrimary = v ?? false),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Загрузить'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _uploadingDoc = true);
    try {
      await ref.read(equipmentServiceProvider).uploadUnitDocumentBytes(
            unitId: widget.unitId,
            bytes: bytes,
            filename: file.name,
            documentType: selectedType,
            title: docTitle.trim().isEmpty ? file.name : docTitle.trim(),
            isPrimarySchematic: isPrimary,
          );
      await _loadDetail();
      _notifyChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Схема / документ загружен')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка загрузки: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingDoc = false);
    }
  }

  Future<void> _openComponentForm({EquipmentComponentModel? existing}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ComponentFormDialog(
        boilerHouseId: widget.boilerHouseId,
        unitId: widget.unitId,
        existing: existing,
      ),
    );
    if (saved == true) {
      await _loadDetail();
      _notifyChanged();
    }
  }

  Future<void> _openReplaceWizard(EquipmentComponentModel comp) async {
    final res = await showComponentReplaceDialog(context, component: comp);
    if (res != null) {
      await _loadDetail();
      _notifyChanged();
      if (mounted) {
        final impact = res.changeLog.powerImpactSummary;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              impact != null && impact.isNotEmpty
                  ? 'Запчасть заменена. $impact'
                  : 'Запчасть заменена и записана в журнал',
            ),
          ),
        );
      }
    }
  }

  Future<void> _editUnitPassport(BoilerEquipmentUnitModel unit) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _EditUnitPassportDialog(unit: unit),
    );
    if (saved == true) {
      await _loadDetail();
      _notifyChanged();
    }
  }

  Future<void> _deleteUnit(BoilerEquipmentUnitModel unit) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить агрегат?'),
        content: Text('«${unit.name}» будет переведён в архив (soft-delete).'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true || unit.id == null) return;
    await ref.read(equipmentServiceProvider).deleteUnit(unit.id!);
    _notifyChanged();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _saveSchematicChange(
    Future<Object> Function(EquipmentService) save, {
    String? confirmation,
  }) async {
    if (!mounted || _closed) return;
    try {
      await save(ref.read(equipmentServiceProvider));
    } catch (e) {
      if (!mounted || _closed) return;
      final conflict = e is DioException && e.response?.statusCode == 409;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(conflict
            ? 'Другой пользователь изменил данные. Проверьте схему и повторите действие.'
            : 'Не удалось сохранить изменения схемы. Повторите попытку.')),
      );
      if (conflict) {
        setState(() => _pinPlacementComponent = null);
        await _loadDetail();
      }
      return;
    }
    if (!mounted || _closed) return;
    setState(() => _pinPlacementComponent = null);
    await _loadDetail();
    _notifyChanged();
    if (mounted && !_closed && confirmation != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(confirmation)));
    }
  }

  Future<void> _placePinOnSchematic(
    EquipmentDocumentModel doc,
    double nx,
    double ny,
  ) async {
    final comp = _pinPlacementComponent;
    if (comp == null || comp.id == null) return;
    await _saveSchematicChange(
      (service) => service.updateSchematicPin(
        comp.id!,
        schematicDocumentId: doc.id,
        schematicX: nx.clamp(0.0, 1.0),
        schematicY: ny.clamp(0.0, 1.0),
        ifUnmodifiedSince: comp.updatedAt,
      ),
      confirmation: 'Пин «${comp.slotName}» сохранён на схеме',
    );
  }

  void _updateTabScrollHints(ScrollMetrics metrics) {
    if (metrics.axis != Axis.horizontal) return;
    final left = metrics.pixels > 2;
    final right = metrics.pixels < metrics.maxScrollExtent - 2;
    _pendingTabsLeft = left;
    _pendingTabsRight = right;
    if (left == _tabsCanScrollLeft && right == _tabsCanScrollRight) return;
    if (_tabHintUpdateScheduled) return;
    _tabHintUpdateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tabHintUpdateScheduled = false;
      if (!mounted) return;
      if (_tabsCanScrollLeft != _pendingTabsLeft ||
          _tabsCanScrollRight != _pendingTabsRight) {
        setState(() {
          _tabsCanScrollLeft = _pendingTabsLeft;
          _tabsCanScrollRight = _pendingTabsRight;
        });
      }
    });
  }

  Color _statusBadgeColor(String status, bool isDark) {
    switch (status) {
      case 'active':
        return isDark ? const Color(0xFF5EEAD4) : const Color(0xFF115E59);
      case 'standby':
        return isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);
      case 'maintenance':
        return isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309);
      case 'faulty':
        return isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
      case 'decommissioned':
        return isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
      default:
        return isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    }
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(permissionStateProvider);
    final canWrite = perms.hasPermission(PermissionKey.equipmentWrite);
    final canDelete = perms.hasPermission(PermissionKey.equipmentDelete);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final stackHeaderStatus = screenWidth < 460 * textScale;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final tabActiveInk =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF005FCC);
    final dividerInk =
        isDark ? const Color(0xFF364159) : const Color(0xFFCBD5E1);
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;
    final baseTitle = theme.textTheme.titleMedium ?? baseLabel;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.55,
      maxChildSize: 0.96,
      expand: false,
      builder: (_, _) {
        final unit = _detail?.unit;
        final statusColor = unit != null
            ? EquipmentCatalogs.unitStatusColor(unit.status)
            : const Color(0xFF0D9488);
        final statusBadgeColor = unit != null
            ? _statusBadgeColor(unit.status, isDark)
            : _statusBadgeColor('active', isDark);
        final unitTitle = unit?.name ?? 'Оборудование #${widget.unitId}';
        final subtitleText = unit == null
            ? ''
            : [
                if (unit.model != null && unit.model!.isNotEmpty) unit.model!,
                if (unit.effectivePowerMw > 0)
                  '${unit.effectivePowerMw.toStringAsFixed(2)} МВт (${unit.effectivePowerGcalH.toStringAsFixed(2)} Гкал/ч)',
              ].join(' • ');

        final statusPill = unit == null
            ? null
            : IosStatusPill(
                label:
                    EquipmentCatalogs.unitStatusLabels[unit.status] ?? unit.status,
                color: statusBadgeColor,
              );

        final subtitleWidget = subtitleText.isEmpty
            ? null
            : Text(
                subtitleText,
                softWrap: true,
                style: baseBodySmall.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                  color: secondaryInk,
                ),
              );

        Widget buildTabScrollHint({required bool isRight}) {
          final bg = theme.scaffoldBackgroundColor;
          final badgeBg = Color.alphaBlend(
            tabActiveInk.withAlpha(isDark ? 38 : 24),
            bg,
          );
          return Positioned(
            left: isRight ? null : 0,
            right: isRight ? 0 : null,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Container(
                  width: 52,
                  alignment:
                      isRight ? Alignment.centerRight : Alignment.centerLeft,
                  padding: EdgeInsets.only(
                    left: isRight ? 0 : 4,
                    right: isRight ? 4 : 0,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      stops: isRight
                          ? const [0.0, 0.42, 0.62, 1.0]
                          : const [0.0, 0.38, 0.58, 1.0],
                      colors: isRight
                          ? [bg.withAlpha(0), bg.withAlpha(235), bg, bg]
                          : [bg, bg, bg.withAlpha(235), bg.withAlpha(0)],
                    ),
                  ),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: badgeBg,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: tabActiveInk.withAlpha(isDark ? 105 : 85),
                        width: 0.9,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      isRight
                          ? Icons.chevron_right_rounded
                          : Icons.chevron_left_rounded,
                      size: 16,
                      color: tabActiveInk,
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return Container(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppTheme.sheetCornerRadius),
            ),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Container(
                  width: 38,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: cs.onSurface.withAlpha(75),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  isNarrow ? 12 : 16,
                  4,
                  isNarrow ? 10 : 12,
                  8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: IosSquircleIcon(
                            icon: EquipmentCatalogs.unitTypeIcon(
                              unit?.unitType ?? 'boiler',
                            ),
                            color: statusColor,
                            size: isNarrow ? 34 : 38,
                          ),
                        ),
                        SizedBox(width: isNarrow ? 10 : 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (stackHeaderStatus)
                                Text(
                                  unitTitle,
                                  softWrap: true,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: baseTitle.copyWith(
                                    fontSize: isNarrow ? 15 : 16,
                                    fontWeight: FontWeight.w800,
                                    height: 1.22,
                                    color: titleInk,
                                  ),
                                )
                              else
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        unitTitle,
                                        softWrap: true,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: baseTitle.copyWith(
                                          fontWeight: FontWeight.w800,
                                          height: 1.22,
                                          color: titleInk,
                                        ),
                                      ),
                                    ),
                                    if (statusPill != null) ...[
                                      const SizedBox(width: 8),
                                      statusPill,
                                    ],
                                  ],
                                ),
                              if (!stackHeaderStatus &&
                                  subtitleWidget != null) ...[
                                const SizedBox(height: 3),
                                subtitleWidget,
                              ],
                            ],
                          ),
                        ),
                        if (canWrite && unit != null) ...[
                          const SizedBox(width: 6),
                          IosCircleIconButton(
                            icon: Icons.edit_rounded,
                            tooltip: 'Редактировать паспорт',
                            onPressed: () => _editUnitPassport(unit),
                          ),
                        ],
                        const SizedBox(width: 6),
                        IosCircleIconButton(
                          icon: Icons.close_rounded,
                          tooltip: 'Закрыть',
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    if (stackHeaderStatus &&
                        (statusPill != null || subtitleWidget != null)) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ?statusPill,
                          ?subtitleWidget,
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              NotificationListener<ScrollMetricsNotification>(
                onNotification: (n) {
                  _updateTabScrollHints(n.metrics);
                  return false;
                },
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    _updateTabScrollHints(n.metrics);
                    return false;
                  },
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      TabBar(
                        controller: _tabController,
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        dividerColor: Colors.transparent,
                        labelColor: tabActiveInk,
                        unselectedLabelColor: secondaryInk,
                        indicatorColor: tabActiveInk,
                        indicatorWeight: 2.5,
                        labelPadding: EdgeInsets.symmetric(
                          horizontal: isNarrow ? 12 : 16,
                        ),
                        labelStyle: baseLabel.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                        unselectedLabelStyle: baseLabel.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                        tabs: [
                          const Tab(text: 'Паспорт'),
                          Tab(text: 'Схема (${_detail?.documents.length ?? 0})'),
                          Tab(
                            text: 'Запчасти (${_detail?.components.length ?? 0})',
                          ),
                          Tab(
                            text: 'История (${_detail?.changeLogs.length ?? 0})',
                          ),
                        ],
                      ),
                      if (_tabsCanScrollLeft)
                        buildTabScrollHint(isRight: false),
                      if (_tabsCanScrollRight)
                        buildTabScrollHint(isRight: true),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: dividerInk),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_error!, textAlign: TextAlign.center),
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  onPressed: _loadDetail,
                                  child: const Text('Повторить'),
                                ),
                              ],
                            ),
                          )
                        : TabBarView(
                            controller: _tabController,
                            children: [
                              _buildPassportTab(
                                context,
                                _detail!.unit,
                                canWrite,
                                canDelete,
                              ),
                              _buildSchematicTab(
                                context,
                                _detail!,
                                canWrite,
                                canDelete,
                              ),
                              _buildComponentsTab(
                                context,
                                _detail!,
                                canWrite,
                                canDelete,
                              ),
                              _buildHistoryTab(context, _detail!.changeLogs),
                            ],
                          ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPassportTab(
    BuildContext context,
    BoilerEquipmentUnitModel unit,
    bool canWrite,
    bool canDelete,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final isNarrow = media.size.width < 380;

    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final valueInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final cardBorder =
        isDark ? const Color(0xFF364159) : const Color(0xFFCBD5E1);
    final rowDivider =
        isDark ? const Color(0xFF2D364A) : const Color(0xFFE2E8F0);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF005FCC);
    final dangerInk =
        isDark ? const Color(0xFFFF8A80) : const Color(0xFFB91C1C);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final rows = <(String, String)>[
      ('Тип агрегата', EquipmentCatalogs.unitTypeLabels[unit.unitType] ?? unit.unitType),
      if (unit.boilerNumber != null) ('Номер котла', '№${unit.boilerNumber}'),
      ('Статус', EquipmentCatalogs.unitStatusLabels[unit.status] ?? unit.status),
      ('Производитель', unit.manufacturer ?? '—'),
      ('Модель', unit.model ?? '—'),
      ('Серийный №', unit.serialNumber ?? '—'),
      if (unit.fuelType != null)
        ('Топливо', EquipmentCatalogs.fuelTypeLabels[unit.fuelType!] ?? unit.fuelType!),
      (
        'Паспортная мощность',
        unit.ratedThermalPowerMw != null
            ? '${unit.ratedThermalPowerMw!.toStringAsFixed(2)} МВт (${(unit.ratedThermalPowerGcalH ?? mwToGcalH(unit.ratedThermalPowerMw!)).toStringAsFixed(2)} Гкал/ч)'
            : '—',
      ),
      (
        'Фактическая мощность',
        unit.actualThermalPowerMw != null
            ? '${unit.actualThermalPowerMw!.toStringAsFixed(2)} МВт (${(unit.actualThermalPowerGcalH ?? mwToGcalH(unit.actualThermalPowerMw!)).toStringAsFixed(2)} Гкал/ч)'
            : '—',
      ),
      if (unit.actualElectricPowerKw != null)
        ('Эл. мощность агрегатов', '${unit.actualElectricPowerKw!.toStringAsFixed(1)} кВт'),
      if (unit.efficiencyPercent != null)
        ('КПД', '${unit.efficiencyPercent!.toStringAsFixed(1)} %'),
      if (unit.workingPressureMpa != null)
        ('Рабочее давление', '${unit.workingPressureMpa!.toStringAsFixed(2)} МПа'),
      if (unit.sectionsCount != null) ('Число секций', '${unit.sectionsCount} шт.'),
      if (unit.operatingHours != null) ('Наработка', '${unit.operatingHours} ч'),
      if (unit.notes != null && unit.notes!.isNotEmpty) ('Примечания', unit.notes!),
    ];

    final hPad = isNarrow ? 12.0 : 16.0;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        hPad,
        12,
        hPad,
        16 + media.padding.bottom,
      ),
      children: [
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: cs.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < rows.length; i++) ...[
                Semantics(
                  container: true,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: isNarrow ? 12 : 16,
                      vertical: isNarrow ? 9 : 11,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rows[i].$1,
                          softWrap: true,
                          style: baseBodySmall.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            height: 1.25,
                            color: labelInk,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          rows[i].$2,
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                            color: rows[i].$2 == '—' ? labelInk : valueInk,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (i < rows.length - 1)
                  Divider(height: 1, thickness: 1, color: rowDivider),
              ],
            ],
          ),
        ),
        if (canWrite || canDelete) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (canWrite)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryBtnBg,
                    foregroundColor: Colors.white,
                    textStyle: baseLabel.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: () => _editUnitPassport(unit),
                  icon: const Icon(Icons.edit_rounded, size: 17),
                  label: const Text('Редактировать паспорт'),
                ),
              if (canDelete)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: dangerInk,
                    side: BorderSide(color: dangerInk),
                    textStyle: baseLabel.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: () => _deleteUnit(unit),
                  icon: const Icon(Icons.delete_outline_rounded, size: 17),
                  label: const Text('Удалить агрегат'),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildSchematicTab(
    BuildContext context,
    EquipmentUnitDetailModel detail,
    bool canWrite,
    bool canDelete,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final isNarrow = media.size.width < 380;
    final hPad = isNarrow ? 12.0 : 16.0;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final iconMutedInk =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final cardBorder =
        isDark ? const Color(0xFF364159) : const Color(0xFFCBD5E1);
    final pdfIconColor =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
    final imageIconColor =
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);
    final dangerInk =
        isDark ? const Color(0xFFFF8A80) : const Color(0xFFB91C1C);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;
    final baseTitleSmall = theme.textTheme.titleSmall ?? baseLabel;

    final primary = detail.primarySchematic;
    final hasDocs = detail.documents.isNotEmpty;
    final activeComps = detail.components.where((c) => !c.isArchived).toList();
    final pinnedComps = primary == null
        ? const <EquipmentComponentModel>[]
        : activeComps
            .where((c) =>
                c.schematicDocumentId == primary.id &&
                c.schematicX != null &&
                c.schematicY != null)
            .toList();

    final emptyTitle = hasDocs
        ? 'Нет изображения схемы для меток'
        : 'Схема котла пока не загружена';
    final emptyDescription = hasDocs
        ? (canWrite
            ? 'Интерактивные метки запчастей доступны только на изображении схемы (PNG/JPG/WEBP). Загрузите изображение кнопкой выше или откройте документы ниже.'
            : 'Интерактивные метки запчастей доступны только на изображении схемы (PNG/JPG/WEBP). Загруженные документы доступны в списке ниже.')
        : (canWrite
            ? 'Загрузите технологическую или электрическую схему (PNG/JPG/WEBP), чтобы расставлять кликабельные пины запчастей.'
            : 'Изображение схемы (PNG/JPG/WEBP) и документы ещё не добавлены.');

    return ListView(
      padding: EdgeInsets.fromLTRB(
        hPad,
        12,
        hPad,
        16 + media.padding.bottom,
      ),
      children: [
        if (canWrite) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                key: const ValueKey('unit_upload_schematic_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                ),
                onPressed: _uploadingDoc ? null : _uploadDocument,
                icon: _uploadingDoc
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.upload_file_rounded, size: 18),
                label: const Text('Загрузить схему / PDF'),
              ),
              if (primary != null && activeComps.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () async {
                    if (_pinPlacementComponent != null) {
                      setState(() => _pinPlacementComponent = null);
                      return;
                    }
                    final picked = await showDialog<EquipmentComponentModel>(
                      context: context,
                      builder: (ctx) => SimpleDialog(
                        title: const Text('Выберите запчасть для пина'),
                        children: activeComps
                            .map(
                              (c) => SimpleDialogOption(
                                onPressed: () => Navigator.of(ctx).pop(c),
                                child: Text(c.slotName),
                              ),
                            )
                            .toList(),
                      ),
                    );
                    if (picked != null && mounted) {
                      setState(() => _pinPlacementComponent = picked);
                    }
                  },
                  icon: Icon(
                    _pinPlacementComponent != null
                        ? Icons.close_rounded
                        : Icons.push_pin_outlined,
                    size: 17,
                  ),
                  label: Text(
                    _pinPlacementComponent != null
                        ? 'Отменить пин'
                        : 'Поставить пин запчасти',
                  ),
                ),
            ],
          ),
          if (_pinPlacementComponent != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0D9488).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF0D9488)),
              ),
              child: Text(
                'Кликните в нужную точку схемы, чтобы закрепить «${_pinPlacementComponent!.slotName}»',
                style: baseBodySmall.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: titleInk,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
        ],

        if (primary == null)
          Container(
            padding: hasDocs
                ? EdgeInsets.symmetric(
                    horizontal: isNarrow ? 12 : 14,
                    vertical: isNarrow ? 10 : 12,
                  )
                : EdgeInsets.symmetric(
                    horizontal: isNarrow ? 14 : 20,
                    vertical: isNarrow ? 14 : 18,
                  ),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: cardBorder),
            ),
            child: hasDocs
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.schema_outlined,
                          size: 20,
                          color: iconMutedInk,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              emptyTitle,
                              softWrap: true,
                              style: baseTitleSmall.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                height: 1.25,
                                color: titleInk,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              emptyDescription,
                              softWrap: true,
                              style: baseBodySmall.copyWith(
                                fontSize: 12.5,
                                height: 1.35,
                                color: secondaryInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      Icon(
                        Icons.schema_outlined,
                        size: isNarrow ? 30 : 34,
                        color: iconMutedInk,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        emptyTitle,
                        textAlign: TextAlign.center,
                        softWrap: true,
                        style: baseTitleSmall.copyWith(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: titleInk,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        emptyDescription,
                        textAlign: TextAlign.center,
                        softWrap: true,
                        style: baseBodySmall.copyWith(
                          fontSize: 12.5,
                          height: 1.38,
                          color: secondaryInk,
                        ),
                      ),
                    ],
                  ),
          )
        else
          Container(
            height: 340,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.glassBorder(context)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: InteractiveViewer(
                minScale: 1.0,
                maxScale: 5.0,
                child: LayoutBuilder(
                  builder: (ctx, constraints) {
                    final w = constraints.maxWidth;
                    final h = constraints.maxHeight;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: _pinPlacementComponent == null
                          ? null
                          : (details) {
                              if (w <= 0 || h <= 0) return;
                              final nx = details.localPosition.dx / w;
                              final ny = details.localPosition.dy / h;
                              _placePinOnSchematic(primary, nx, ny);
                            },
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.network(
                            primary.url,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const Center(
                              child: Icon(Icons.broken_image_outlined, size: 40),
                            ),
                          ),
                          for (final comp in pinnedComps)
                            Positioned(
                              left: (comp.schematicX! * w - 16).clamp(0.0, w - 32),
                              top: (comp.schematicY! * h - 16).clamp(0.0, h - 32),
                              child: Tooltip(
                                message:
                                    '${comp.slotName}${comp.model != null ? ' (${comp.model})' : ''}',
                                child: GestureDetector(
                                  onTap: () => _showPinQuickSheet(comp, canWrite),
                                  child: Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: EquipmentCatalogs.componentStatusColor(
                                        comp.status,
                                      ),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2.2,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.35),
                                          blurRadius: 6,
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      EquipmentCatalogs.componentCategoryIcon(
                                        comp.category,
                                      ),
                                      size: 16,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),

        if (detail.documents.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Все схемы и документы (${detail.documents.length})',
            style: baseTitleSmall.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              height: 1.25,
              color: titleInk,
            ),
          ),
          const SizedBox(height: 8),
          for (final doc in detail.documents) ...[
            Builder(
              builder: (_) {
                final docTitle =
                    doc.title ?? doc.fileName ?? 'Документ #${doc.id}';
                final docSubtitle =
                    '${EquipmentCatalogs.documentTypeLabels[doc.documentType] ?? doc.documentType}'
                    '${doc.isPrimarySchematic ? ' • Основная схема' : ''}';
                final actionButtons = <Widget>[
                  if (canWrite && doc.isImage && !doc.isPrimarySchematic)
                    IconButton(
                      tooltip: 'Сделать основной',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      icon: Icon(
                        Icons.star_outline_rounded,
                        size: 19,
                        color: secondaryInk,
                      ),
                      onPressed: () => _saveSchematicChange(
                        (service) => service.setPrimarySchematic(
                          doc.id,
                          ifUnmodifiedSince: doc.equipmentUnitId == null
                              ? doc.updatedAt
                              : detail.unit.updatedAt,
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Открыть файл',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    icon: Icon(
                      Icons.open_in_new_rounded,
                      size: 19,
                      color: secondaryInk,
                    ),
                    onPressed: () {
                      final uri = Uri.tryParse(doc.url);
                      if (uri != null) {
                        launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    },
                  ),
                  if (canDelete)
                    IconButton(
                      tooltip: 'Удалить',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 19,
                        color: dangerInk,
                      ),
                      onPressed: () async {
                        await ref
                            .read(equipmentServiceProvider)
                            .deleteDocument(doc.id);
                        await _loadDetail();
                        _notifyChanged();
                      },
                    ),
                ];
                final stackDocActions = isNarrow && actionButtons.length > 1;

                return Card(
                  elevation: 0,
                  color: cs.surface,
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: doc.isPrimarySchematic
                          ? imageIconColor
                          : cardBorder,
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      isNarrow ? 10 : 12,
                      10,
                      isNarrow ? 6 : 8,
                      10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                doc.isPdf
                                    ? Icons.picture_as_pdf_rounded
                                    : Icons.image_rounded,
                                size: 22,
                                color: doc.isPdf
                                    ? pdfIconColor
                                    : imageIconColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    docTitle,
                                    softWrap: true,
                                    style: baseLabel.copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      height: 1.3,
                                      color: titleInk,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    docSubtitle,
                                    softWrap: true,
                                    style: baseBodySmall.copyWith(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      height: 1.3,
                                      color: secondaryInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!stackDocActions) ...[
                              const SizedBox(width: 4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: actionButtons,
                              ),
                            ],
                          ],
                        ),
                        if (stackDocActions) ...[
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: actionButtons,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ],
    );
  }

  void _showPinQuickSheet(EquipmentComponentModel comp, bool canWrite) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                comp.slotName,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              if (comp.model != null || comp.articleSku != null)
                Text(
                  [
                    if (comp.manufacturer != null) comp.manufacturer!,
                    if (comp.model != null) comp.model!,
                    if (comp.articleSku != null) 'SKU: ${comp.articleSku}',
                  ].join(' • '),
                ),
              if (comp.specsSummaryLine.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(comp.specsSummaryLine),
              ],
              const SizedBox(height: 12),
              if (canWrite)
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _openReplaceWizard(comp);
                      },
                      icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                      label: const Text('Заменить / модернизировать'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        if (comp.id != null) {
                          await _saveSchematicChange(
                            (service) => service.updateSchematicPin(
                              comp.id!,
                              ifUnmodifiedSince: comp.updatedAt,
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.location_off_outlined, size: 17),
                      label: const Text('Снять пин'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Color _componentStatusBadgeColor(String status, bool isDark) {
    switch (status) {
      case 'installed':
        return isDark ? const Color(0xFF5EEAD4) : const Color(0xFF115E59);
      case 'faulty':
        return isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
      case 'in_repair':
        return isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E);
      case 'replaced':
      case 'decommissioned':
        return isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
      default:
        return isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    }
  }

  Widget _buildComponentsTab(
    BuildContext context,
    EquipmentUnitDetailModel detail,
    bool canWrite,
    bool canDelete,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final isNarrow = media.size.width < 380;
    final hPad = isNarrow ? 12.0 : 16.0;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final chipSelectedBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
    final chipSelectedInk =
        isDark ? const Color(0xFFE0F2FE) : const Color(0xFF0C4A6E);
    final chipSelectedBorder =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    final chipUnselectedBg =
        isDark ? const Color(0xFF1F2636) : const Color(0xFFF8FAFC);
    final chipUnselectedBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final primaryBtnBg =
        isDark ? const Color(0xFF0F766E) : const Color(0xFF0F766E);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final archiveChip = FilterChip(
      label: Text(
        'Архив',
        style: baseLabel.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: _includeArchived ? chipSelectedInk : titleInk,
        ),
      ),
      selected: _includeArchived,
      checkmarkColor: chipSelectedInk,
      selectedColor: chipSelectedBg,
      backgroundColor: chipUnselectedBg,
      side: BorderSide(
        color: _includeArchived ? chipSelectedBorder : chipUnselectedBorder,
        width: _includeArchived ? 1.2 : 0.9,
      ),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      onSelected: (v) {
        setState(() => _includeArchived = v);
        _loadDetail();
      },
    );

    final comps = detail.components;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        hPad,
        10,
        hPad,
        16 + media.padding.bottom,
      ),
      children: [
        if (canWrite)
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  key: const ValueKey('unit_add_component_btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryBtnBg,
                    foregroundColor: Colors.white,
                    textStyle: baseLabel.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: () => _openComponentForm(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Добавить запчасть'),
                ),
                archiveChip,
              ],
            ),
          )
        else
          Align(
            alignment: Alignment.centerRight,
            child: archiveChip,
          ),
        const SizedBox(height: 10),
        if (comps.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: Text(
                'Узлы и запчасти ещё не добавлены.',
                textAlign: TextAlign.center,
                style: baseBody.copyWith(
                  fontSize: 13.5,
                  color: secondaryInk,
                ),
              ),
            ),
          )
        else
          for (final c in comps)
            _buildComponentCard(context, c, canWrite, canDelete),
      ],
    );
  }

  Widget _buildComponentCard(
    BuildContext context,
    EquipmentComponentModel c,
    bool canWrite,
    bool canDelete,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final stackStatus = screenWidth < 430 * textScale;

    final stBadgeColor = _componentStatusBadgeColor(c.status, isDark);
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final cardBorder =
        isDark ? const Color(0xFF364159) : const Color(0xFFCBD5E1);
    final faultyBorder =
        isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    final metaChipBg =
        isDark ? const Color(0xFF252D3F) : const Color(0xFFF1F5F9);
    final metaChipBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1);
    final amberTagInk =
        isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E);
    final redTagInk =
        isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
    final tealTagInk =
        isDark ? const Color(0xFF5EEAD4) : const Color(0xFF115E59);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final statusPill = IosStatusPill(
      label: EquipmentCatalogs.componentStatusLabels[c.status] ?? c.status,
      color: stBadgeColor,
    );

    final categoryLabel =
        EquipmentCatalogs.componentCategoryLabels[c.category] ?? c.category;
    final manufacturerStr = c.manufacturer?.trim() ?? '';
    final modelStr = c.model?.trim() ?? '';
    final skuStr = c.articleSku?.trim() ?? '';

    final hasTags = c.failuresCount1y > 0 ||
        c.isVerificationOverdue ||
        c.isVerificationDueSoon ||
        c.hasSchematicPin;

    return Card(
      elevation: 0,
      color: cs.surface,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: c.status == 'faulty' ? faultyBorder : cardBorder,
          width: c.status == 'faulty' ? 1.2 : 0.9,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(isNarrow ? 11 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    EquipmentCatalogs.componentCategoryIcon(c.category),
                    size: 19,
                    color: stBadgeColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    c.slotName,
                    softWrap: true,
                    style: baseLabel.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      height: 1.28,
                      color: titleInk,
                    ),
                  ),
                ),
                if (!stackStatus) ...[
                  const SizedBox(width: 8),
                  statusPill,
                ],
              ],
            ),
            if (stackStatus) ...[
              const SizedBox(height: 6),
              statusPill,
            ],
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  categoryLabel,
                  softWrap: true,
                  style: baseBodySmall.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: secondaryInk,
                  ),
                ),
                if (manufacturerStr.isNotEmpty)
                  Text(
                    manufacturerStr,
                    softWrap: true,
                    style: baseBodySmall.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                      color: secondaryInk,
                    ),
                  ),
                if (modelStr.isNotEmpty)
                  Text(
                    modelStr,
                    softWrap: true,
                    style: baseBodySmall.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      color: secondaryInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                if (skuStr.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: metaChipBg,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: metaChipBorder,
                        width: 0.7,
                      ),
                    ),
                    child: Text(
                      'SKU: $skuStr',
                      softWrap: true,
                      style: baseBodySmall.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        color: secondaryInk,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
            if (c.specsSummaryLine.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                c.specsSummaryLine,
                softWrap: true,
                style: baseBodySmall.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                  color: titleInk,
                ),
              ),
            ],
            if (hasTags) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (c.failuresCount1y > 0)
                    _SmallTag(
                      label: 'Отказов за год: ${c.failuresCount1y}',
                      color: amberTagInk,
                    ),
                  if (c.isVerificationOverdue)
                    _SmallTag(
                      label: 'Поверка просрочена',
                      color: redTagInk,
                    )
                  else if (c.isVerificationDueSoon)
                    _SmallTag(
                      label: 'Скоро поверка (≤30д)',
                      color: amberTagInk,
                    ),
                  if (c.hasSchematicPin)
                    _SmallTag(
                      label: 'Есть пин на схеме',
                      color: tealTagInk,
                    ),
                ],
              ),
            ],
            if (canWrite && !c.isArchived) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton.tonalIcon(
                    key: ValueKey('replace_comp_btn_${c.id ?? c.localUuid}'),
                    onPressed: () => _openReplaceWizard(c),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                    label: const Text('Заменить / модернизировать'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _openComponentForm(existing: c),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: const Text('Правка'),
                  ),
                  if (canDelete && c.id != null)
                    IconButton(
                      tooltip: 'Удалить',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: redTagInk,
                      ),
                      onPressed: () async {
                        await ref
                            .read(equipmentServiceProvider)
                            .deleteComponent(c.id!);
                        await _loadDetail();
                        _notifyChanged();
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _eventTypeBadgeColor(String eventType, bool isDark) {
    switch (eventType) {
      case 'upgraded':
        return isDark ? const Color(0xFF4ADE80) : const Color(0xFF166534);
      case 'downgraded':
        return isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E);
      case 'replaced':
        return isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);
      case 'maintenance':
      case 'verified':
        return isDark ? const Color(0xFF5EEAD4) : const Color(0xFF115E59);
      case 'specs_updated':
        return isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9);
      default:
        return isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    }
  }

  Widget _buildHistoryTab(
    BuildContext context,
    List<EquipmentChangeLogModel> logs,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final isNarrow = media.size.width < 380;
    final hPad = isNarrow ? 12.0 : 16.0;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final cardBorder =
        isDark ? const Color(0xFF364159) : const Color(0xFFCBD5E1);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    if (logs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'История замен и модернизаций пуста.',
            textAlign: TextAlign.center,
            style: baseBody.copyWith(
              fontSize: 13.5,
              color: secondaryInk,
            ),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        hPad,
        12,
        hPad,
        16 + media.padding.bottom,
      ),
      itemCount: logs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final l = logs[i];
        final col = _eventTypeBadgeColor(l.eventType, isDark);
        final dt = DateTime.tryParse(l.performedAt)?.toLocal();
        final dateStr = dt != null
            ? '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year} '
                '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
            : l.performedAt;

        final metaItems = <String>[
          if (l.reason != null)
            'Причина: ${EquipmentCatalogs.changeReasonLabels[l.reason!] ?? l.reason}',
          if (l.oldPartDisposition != null)
            'Старая: ${EquipmentCatalogs.dispositionLabels[l.oldPartDisposition!] ?? l.oldPartDisposition}',
          if (l.incidentId != null) 'Инцидент #${l.incidentId}',
          if (l.performedByName != null && l.performedByName!.isNotEmpty)
            l.performedByName!,
        ];

        final diffBg = Color.alphaBlend(
          col.withAlpha(isDark ? 34 : 20),
          cs.surface,
        );
        final diffBorder = col.withAlpha(isDark ? 95 : 75);

        return Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: cs.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: cardBorder),
          ),
          child: Padding(
            padding: EdgeInsets.all(isNarrow ? 11 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      IosStatusPill(
                        label: EquipmentCatalogs.changeEventLabels[l.eventType] ??
                            l.eventType,
                        color: col,
                      ),
                      Text(
                        dateStr,
                        style: baseBodySmall.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          color: secondaryInk,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  l.componentSlotName ?? l.equipmentUnitName ?? 'Событие',
                  softWrap: true,
                  style: baseLabel.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.28,
                    color: titleInk,
                  ),
                ),
                if (l.changesDiff.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final d in l.changesDiff)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: diffBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: diffBorder, width: 0.8),
                          ),
                          child: Text(
                            d.formatText(),
                            softWrap: true,
                            style: baseBodySmall.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                              color: col,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (l.powerImpactSummary != null &&
                    l.powerImpactSummary!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    l.powerImpactSummary!,
                    softWrap: true,
                    style: baseBodySmall.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                      color: col,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
                if (l.notes != null && l.notes!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    l.notes!,
                    softWrap: true,
                    style: baseBody.copyWith(
                      fontSize: 13,
                      height: 1.35,
                      color: titleInk,
                    ),
                  ),
                ],
                if (metaItems.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 3,
                    children: [
                      for (final item in metaItems)
                        Text(
                          item,
                          softWrap: true,
                          style: baseBodySmall.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            height: 1.3,
                            color: secondaryInk,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SmallTag extends StatelessWidget {
  final String label;
  final Color color;

  const _SmallTag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _CreateEquipmentUnitDialog extends ConsumerStatefulWidget {
  final int boilerHouseId;

  const _CreateEquipmentUnitDialog({required this.boilerHouseId});

  @override
  ConsumerState<_CreateEquipmentUnitDialog> createState() =>
      _CreateEquipmentUnitDialogState();
}

class _CreateEquipmentUnitDialogState
    extends ConsumerState<_CreateEquipmentUnitDialog> {
  final _nameCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  final _ratedMwCtrl = TextEditingController();
  String _unitType = 'boiler';
  String _status = 'active';
  String _fuelType = 'natural_gas';
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _modelCtrl.dispose();
    _ratedMwCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    try {
      final mw = double.tryParse(_ratedMwCtrl.text.trim().replaceAll(',', '.'));
      final unit = BoilerEquipmentUnitModel(
        localUuid: const Uuid().v4(),
        boilerHouseId: widget.boilerHouseId,
        unitType: _unitType,
        name: name,
        model: _modelCtrl.text.trim().isEmpty ? null : _modelCtrl.text.trim(),
        status: _status,
        fuelType: _unitType == 'boiler' ? _fuelType : null,
        ratedThermalPowerMw: mw,
        actualThermalPowerMw: mw,
      );
      final created = await ref.read(equipmentServiceProvider).createUnit(unit);
      if (mounted) Navigator.of(context).pop(created);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка создания: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final stackButtons = screenWidth < 230 * textScale;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final hintInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final dividerInk =
        isDark ? const Color(0xFF2D364A) : const Color(0xFFE2E8F0);
    final actionInk =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF005FCC);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF005FCC);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;
    final baseTitle = theme.textTheme.titleLarge ?? baseLabel;

    final fieldTextStyle = baseBody.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 1.25,
      color: titleInk,
    );

    InputDecoration fieldDecoration({String? hintText}) {
      return InputDecoration(
        isDense: true,
        filled: true,
        fillColor: fieldFill,
        hintText: hintText,
        hintStyle: baseBody.copyWith(
          fontSize: 13.5,
          color: hintInk,
        ),
        contentPadding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 10 : 12,
          vertical: isNarrow ? 10 : 11,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: fieldBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: fieldBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: actionInk, width: 1.5),
        ),
      );
    }

    Widget labeledField(String label, Widget field) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            softWrap: true,
            style: baseBodySmall.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: labelInk,
            ),
          ),
          const SizedBox(height: 4),
          field,
        ],
      );
    }

    Widget buildDropdown({
      required String label,
      required String value,
      required Map<String, String> entries,
      required ValueChanged<String?> onChanged,
    }) {
      final list = entries.entries.toList();
      return labeledField(
        label,
        DropdownButtonFormField<String>(
          initialValue: value,
          isExpanded: true,
          dropdownColor: cs.surface,
          iconEnabledColor: labelInk,
          style: fieldTextStyle,
          decoration: fieldDecoration(),
          selectedItemBuilder: (_) => list
              .map(
                (e) => Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    e.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: fieldTextStyle,
                  ),
                ),
              )
              .toList(),
          items: list
              .map(
                (e) => DropdownMenuItem<String>(
                  value: e.key,
                  child: Text(
                    e.value,
                    softWrap: true,
                    style: fieldTextStyle,
                  ),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      );
    }

    final cancelBtn = OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: actionInk,
        side: BorderSide(color: fieldBorder),
        minimumSize: const Size(0, 44),
        padding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 10 : 14,
          vertical: 10,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: _saving ? null : () => Navigator.of(context).pop(),
      child: const Text('Отмена'),
    );

    final createBtn = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: primaryBtnBg,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        padding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 10 : 16,
          vertical: 10,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
      onPressed: _saving ? null : _save,
      child: const Text('Создать'),
    );

    final hPad = isNarrow ? 16.0 : 22.0;

    return Dialog(
      backgroundColor: cs.surface,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 24,
        vertical: isNarrow ? 12 : 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: dividerInk),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 12),
              child: Text(
                'Новый котёл / группа оборудования',
                softWrap: true,
                style: baseTitle.copyWith(
                  fontSize: isNarrow ? 16.5 : 18.5,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  color: titleInk,
                ),
              ),
            ),
            Divider(height: 1, color: dividerInk),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    buildDropdown(
                      label: 'Тип агрегата',
                      value: _unitType,
                      entries: EquipmentCatalogs.unitTypeLabels,
                      onChanged: (v) {
                        if (v != null) setState(() => _unitType = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    labeledField(
                      'Название *',
                      TextField(
                        controller: _nameCtrl,
                        style: fieldTextStyle,
                        decoration: fieldDecoration(
                          hintText: _unitType == 'boiler'
                              ? 'Котёл №3'
                              : 'Насосная группа',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    labeledField(
                      'Марка / модель',
                      TextField(
                        controller: _modelCtrl,
                        style: fieldTextStyle,
                        decoration: fieldDecoration(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    buildDropdown(
                      label: 'Статус',
                      value: _status,
                      entries: EquipmentCatalogs.unitStatusLabels,
                      onChanged: (v) {
                        if (v != null) setState(() => _status = v);
                      },
                    ),
                    if (_unitType == 'boiler') ...[
                      const SizedBox(height: 12),
                      buildDropdown(
                        label: 'Вид топлива',
                        value: _fuelType,
                        entries: EquipmentCatalogs.fuelTypeLabels,
                        onChanged: (v) {
                          if (v != null) setState(() => _fuelType = v);
                        },
                      ),
                      const SizedBox(height: 12),
                      labeledField(
                        'Тепловая мощность (МВт)',
                        TextField(
                          controller: _ratedMwCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: fieldTextStyle.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                          decoration: fieldDecoration(),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: dividerInk),
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 14),
              child: stackButtons
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        cancelBtn,
                        const SizedBox(height: 8),
                        createBtn,
                      ],
                    )
                  : isNarrow
                      ? Row(
                          children: [
                            Expanded(child: cancelBtn),
                            const SizedBox(width: 10),
                            Expanded(child: createBtn),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            cancelBtn,
                            const SizedBox(width: 10),
                            createBtn,
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditUnitPassportDialog extends ConsumerStatefulWidget {
  final BoilerEquipmentUnitModel unit;

  const _EditUnitPassportDialog({required this.unit});

  @override
  ConsumerState<_EditUnitPassportDialog> createState() =>
      _EditUnitPassportDialogState();
}

class _EditUnitPassportDialogState
    extends ConsumerState<_EditUnitPassportDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _manufacturerCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _serialCtrl;
  late final TextEditingController _ratedMwCtrl;
  late final TextEditingController _actualMwCtrl;
  late final TextEditingController _effCtrl;
  late final TextEditingController _pressCtrl;
  late final TextEditingController _notesCtrl;
  late String _status;
  String? _fuelType;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final u = widget.unit;
    _nameCtrl = TextEditingController(text: u.name);
    _manufacturerCtrl = TextEditingController(text: u.manufacturer ?? '');
    _modelCtrl = TextEditingController(text: u.model ?? '');
    _serialCtrl = TextEditingController(text: u.serialNumber ?? '');
    _ratedMwCtrl = TextEditingController(
      text: u.ratedThermalPowerMw?.toString() ?? '',
    );
    _actualMwCtrl = TextEditingController(
      text: u.actualThermalPowerMw?.toString() ?? '',
    );
    _effCtrl = TextEditingController(
      text: u.efficiencyPercent?.toString() ?? '',
    );
    _pressCtrl = TextEditingController(
      text: u.workingPressureMpa?.toString() ?? '',
    );
    _notesCtrl = TextEditingController(text: u.notes ?? '');
    _status = u.status;
    _fuelType = u.fuelType;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _manufacturerCtrl.dispose();
    _modelCtrl.dispose();
    _serialCtrl.dispose();
    _ratedMwCtrl.dispose();
    _actualMwCtrl.dispose();
    _effCtrl.dispose();
    _pressCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (widget.unit.id == null) return;
    setState(() => _saving = true);
    try {
      double? p(TextEditingController c) =>
          double.tryParse(c.text.trim().replaceAll(',', '.'));
      await ref.read(equipmentServiceProvider).updateUnit(
            widget.unit.id!,
            {
              'name': _nameCtrl.text.trim(),
              'manufacturer': _manufacturerCtrl.text.trim(),
              'model': _modelCtrl.text.trim(),
              'serial_number': _serialCtrl.text.trim(),
              'status': _status,
              if (_fuelType != null) 'fuel_type': _fuelType,
              if (p(_ratedMwCtrl) != null) 'rated_thermal_power_mw': p(_ratedMwCtrl),
              if (p(_actualMwCtrl) != null)
                'actual_thermal_power_mw': p(_actualMwCtrl),
              if (p(_effCtrl) != null) 'efficiency_percent': p(_effCtrl),
              if (p(_pressCtrl) != null) 'working_pressure_mpa': p(_pressCtrl),
              'notes': _notesCtrl.text.trim(),
            },
            ifUnmodifiedSince: widget.unit.updatedAt,
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка сохранения: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Редактировать паспорт агрегата'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Название',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(
                  labelText: 'Статус',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: EquipmentCatalogs.unitStatusLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _status = v);
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _manufacturerCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Производитель',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _modelCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Модель',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _serialCtrl,
                decoration: const InputDecoration(
                  labelText: 'Серийный №',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              if (widget.unit.isBoiler) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _fuelType,
                  decoration: const InputDecoration(
                    labelText: 'Вид топлива',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: EquipmentCatalogs.fuelTypeLabels.entries
                      .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) => setState(() => _fuelType = v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ratedMwCtrl,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Паспорт (МВт)',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _actualMwCtrl,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Факт (МВт)',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _effCtrl,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'КПД (%)',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _pressCtrl,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Давление (МПа)',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Примечания',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}

class _ComponentFormDialog extends ConsumerStatefulWidget {
  final int boilerHouseId;
  final int unitId;
  final EquipmentComponentModel? existing;

  const _ComponentFormDialog({
    required this.boilerHouseId,
    required this.unitId,
    this.existing,
  });

  @override
  ConsumerState<_ComponentFormDialog> createState() =>
      _ComponentFormDialogState();
}

class _ComponentFormDialogState extends ConsumerState<_ComponentFormDialog> {
  late final TextEditingController _slotCtrl;
  late final TextEditingController _manufacturerCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _skuCtrl;
  late final TextEditingController _serialCtrl;
  late final TextEditingController _thermalKwCtrl;
  late final TextEditingController _electricKwCtrl;
  late final TextEditingController _flowCtrl;
  late final TextEditingController _headCtrl;
  late final TextEditingController _dnCtrl;
  late final TextEditingController _notesCtrl;
  late String _category;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _category = e?.category ?? 'burner';
    _slotCtrl = TextEditingController(text: e?.slotName ?? '');
    _manufacturerCtrl = TextEditingController(text: e?.manufacturer ?? '');
    _modelCtrl = TextEditingController(text: e?.model ?? '');
    _skuCtrl = TextEditingController(text: e?.articleSku ?? '');
    _serialCtrl = TextEditingController(text: e?.serialNumber ?? '');
    _thermalKwCtrl =
        TextEditingController(text: e?.thermalPowerKw?.toString() ?? '');
    _electricKwCtrl =
        TextEditingController(text: e?.electricPowerKw?.toString() ?? '');
    _flowCtrl = TextEditingController(text: e?.flowRateM3H?.toString() ?? '');
    _headCtrl = TextEditingController(text: e?.headM?.toString() ?? '');
    _dnCtrl = TextEditingController(text: e?.dnMm?.toString() ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
  }

  @override
  void dispose() {
    _slotCtrl.dispose();
    _manufacturerCtrl.dispose();
    _modelCtrl.dispose();
    _skuCtrl.dispose();
    _serialCtrl.dispose();
    _thermalKwCtrl.dispose();
    _electricKwCtrl.dispose();
    _flowCtrl.dispose();
    _headCtrl.dispose();
    _dnCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final slot = _slotCtrl.text.trim();
    if (slot.isEmpty) return;
    setState(() => _saving = true);
    double? pd(TextEditingController c) =>
        double.tryParse(c.text.trim().replaceAll(',', '.'));
    int? pi(TextEditingController c) => int.tryParse(c.text.trim());

    try {
      final svc = ref.read(equipmentServiceProvider);
      if (widget.existing != null && widget.existing!.id != null) {
        await svc.updateComponent(
          widget.existing!.id!,
          {
            'slot_name': slot,
            'category': _category,
            'manufacturer': _manufacturerCtrl.text.trim(),
            'model': _modelCtrl.text.trim(),
            'article_sku': _skuCtrl.text.trim(),
            'serial_number': _serialCtrl.text.trim(),
            if (pd(_thermalKwCtrl) != null) 'thermal_power_kw': pd(_thermalKwCtrl),
            if (pd(_electricKwCtrl) != null)
              'electric_power_kw': pd(_electricKwCtrl),
            if (pd(_flowCtrl) != null) 'flow_rate_m3_h': pd(_flowCtrl),
            if (pd(_headCtrl) != null) 'head_m': pd(_headCtrl),
            if (pi(_dnCtrl) != null) 'dn_mm': pi(_dnCtrl),
            'notes': _notesCtrl.text.trim(),
          },
          ifUnmodifiedSince: widget.existing!.updatedAt,
        );
      } else {
        await svc.createComponent(
          EquipmentComponentModel(
            localUuid: const Uuid().v4(),
            boilerHouseId: widget.boilerHouseId,
            equipmentUnitId: widget.unitId,
            slotName: slot,
            category: _category,
            manufacturer: _manufacturerCtrl.text.trim().isEmpty
                ? null
                : _manufacturerCtrl.text.trim(),
            model: _modelCtrl.text.trim().isEmpty ? null : _modelCtrl.text.trim(),
            articleSku:
                _skuCtrl.text.trim().isEmpty ? null : _skuCtrl.text.trim(),
            serialNumber: _serialCtrl.text.trim().isEmpty
                ? null
                : _serialCtrl.text.trim(),
            thermalPowerKw: pd(_thermalKwCtrl),
            electricPowerKw: pd(_electricKwCtrl),
            flowRateM3H: pd(_flowCtrl),
            headM: pd(_headCtrl),
            dnMm: pi(_dnCtrl),
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          ),
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка сохранения запчасти: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Правка характеристик детали' : 'Новая запчасть / узел'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _slotCtrl,
                decoration: const InputDecoration(
                  labelText: 'Позиция / слот * (напр. Основная горелка)',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(
                  labelText: 'Категория',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: EquipmentCatalogs.componentCategoryLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _manufacturerCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Производитель',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _modelCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Модель',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _skuCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Артикул (SKU)',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _serialCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Серийный №',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _thermalKwCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Тепл. кВт',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _electricKwCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Эл. кВт',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _flowCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Подача м³/ч',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _headCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Напор м',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _dnCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Ду мм',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Примечания',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}
